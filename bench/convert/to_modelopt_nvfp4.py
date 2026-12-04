"""Quantize a BF16 safetensors checkpoint to ModelOpt-style NVFP4 for `ollama create`.

Why: `ollama create --quantize nvfp4` keeps sensitive tensors (down_proj, k/v_proj,
lm_head) at 8-bit MXFP8, which makes the model larger and slower than the official
all-NVFP4 builds. Ollama imports ModelOpt NVFP4 checkpoints as-is, so we quantize
exactly the tensors a reference model has at NVFP4 and let Ollama import them.

Output per quantized tensor (ModelOpt layout, weight-only):
  <base>.weight          uint8  [out, in/2]   two E2M1 codes per byte, even index in low nibble
  <base>.weight_scale    f8e4m3 [out, in/16]  per-16 block scale
  <base>.weight_scale_2  f32    []            per-tensor global scale
Everything else is copied at source precision.

Usage:
  python to_modelopt_nvfp4.py SRC_DIR OUT_DIR --targets targets.json --ref-config REF_DIR
"""
import argparse, json, os, shutil, sys, time

import ml_dtypes
import numpy as np
from safetensors import safe_open
from safetensors.numpy import save_file

FP4_MAX, FP8_MAX = 6.0, 448.0
# E2M1 magnitudes, code = index (sign is bit 3)
FP4_VALUES = np.array([0.0, 0.5, 1.0, 1.5, 2.0, 3.0, 4.0, 6.0], dtype=np.float32)
# midpoints between consecutive magnitudes, for round-to-nearest
FP4_EDGES = (FP4_VALUES[1:] + FP4_VALUES[:-1]) / 2


def quantize_nvfp4(w: np.ndarray, rows_per_chunk: int = 4096):
    """w: [out, in] -> (packed uint8 [out, in/2], scale f8 [out, in/16], global f32).
    Works in row chunks so huge tensors (lm_head, embeddings) stay within a few GB."""
    out_f, in_f = w.shape
    assert in_f % 16 == 0, f"in_features {in_f} not divisible by 16"
    amax = float(np.abs(w).max())
    g = np.float32(amax / (FP4_MAX * FP8_MAX)) if amax > 0 else np.float32(1.0)
    packed = np.empty((out_f, in_f // 2), dtype=np.uint8)
    scale_f8 = np.empty((out_f, in_f // 16), dtype=ml_dtypes.float8_e4m3fn)
    for r in range(0, out_f, rows_per_chunk):
        p, s = _quantize_rows(w[r:r + rows_per_chunk].astype(np.float32), g)
        packed[r:r + rows_per_chunk], scale_f8[r:r + rows_per_chunk] = p, s
    return packed, scale_f8, np.array(g, dtype=np.float32)


def _quantize_rows(w: np.ndarray, g: np.float32):
    out_f, in_f = w.shape
    blocks = w.reshape(out_f, in_f // 16, 16)
    block_amax = np.abs(blocks).max(axis=-1)                      # [out, in/16]
    scale_f8 = (block_amax / FP4_MAX / g).astype(ml_dtypes.float8_e4m3fn)
    scale = scale_f8.astype(np.float32) * g                       # effective per-block scale
    scale = np.where(scale == 0, np.float32(1.0), scale)

    x = blocks / scale[..., None]
    mag = np.minimum(np.abs(x), FP4_MAX)
    code = np.searchsorted(FP4_EDGES, mag, side="left").astype(np.uint8)  # 0..7
    code |= (np.signbit(x) & (code > 0)).astype(np.uint8) << 3
    code = code.reshape(out_f, in_f)
    packed = (code[:, 0::2] | (code[:, 1::2] << 4)).astype(np.uint8)
    return packed, scale_f8


def dequantize_nvfp4(packed, scale_f8, g):
    lo, hi = packed & 0xF, packed >> 4
    code = np.stack([lo, hi], axis=-1).reshape(packed.shape[0], -1)
    val = FP4_VALUES[code & 7] * np.where(code & 8, -1.0, 1.0).astype(np.float32)
    s = scale_f8.astype(np.float32) * g
    return (val.reshape(s.shape[0], s.shape[1], 16) * s[..., None]).reshape(val.shape)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("src"); ap.add_argument("out")
    ap.add_argument("--targets", required=True, help="JSON list of tensor names to quantize")
    ap.add_argument("--ref-config", required=True, help="dir with reference config.json + hf_quant_config.json")
    ap.add_argument("--shard-gb", type=float, default=5.0)
    a = ap.parse_args()

    targets = set(json.load(open(a.targets)))
    os.makedirs(a.out, exist_ok=True)
    index = json.load(open(os.path.join(a.src, "model.safetensors.index.json")))["weight_map"]
    missing = targets - set(index)
    if missing:
        sys.exit(f"{len(missing)} target tensors not in source, e.g. {sorted(missing)[:3]}")

    by_file = {}
    for name, f in index.items():
        by_file.setdefault(f, []).append(name)

    shard, shard_bytes, shard_no, new_map = {}, 0, 0, {}
    worst = 0.0
    t0 = time.time()

    def flush():
        nonlocal shard, shard_bytes, shard_no
        if not shard:
            return
        shard_no += 1
        fname = f"model-{shard_no:05d}.safetensors"
        save_file(shard, os.path.join(a.out, fname), metadata={"format": "pt"})
        for k in shard:
            new_map[k] = fname
        shard, shard_bytes = {}, 0

    done = 0
    for f in sorted(by_file):
        with safe_open(os.path.join(a.src, f), framework="numpy") as sf:
            for name in sorted(by_file[f]):
                t = sf.get_tensor(name)
                if name in targets:
                    packed, s8, g = quantize_nvfp4(t)
                    if done % 40 == 0 and t.shape[0] <= 32768:  # spot-check round trip
                        w = t.astype(np.float32)
                        err = np.abs(dequantize_nvfp4(packed, s8, g) - w).mean() / (np.abs(w).mean() + 1e-12)
                        worst = max(worst, float(err))
                        del w
                    base = name[: -len(".weight")]
                    out = {name: packed, base + ".weight_scale": s8, base + ".weight_scale_2": g}
                    done += 1
                else:
                    out = {name: t}
                for k, v in out.items():
                    shard[k] = np.ascontiguousarray(v)
                    shard_bytes += v.nbytes
                if shard_bytes >= a.shard_gb * 1e9:
                    flush()
        print(f"  {f}: {done}/{len(targets)} quantized, {time.time()-t0:.0f}s", flush=True)
    flush()

    json.dump({"metadata": {}, "weight_map": new_map},
              open(os.path.join(a.out, "model.safetensors.index.json"), "w"), indent=2)

    # config: source config + reference quantization_config; reference hf_quant_config
    cfg = json.load(open(os.path.join(a.src, "config.json")))
    ref = json.load(open(os.path.join(a.ref_config, "config.json")))
    cfg["quantization_config"] = ref["quantization_config"]
    json.dump(cfg, open(os.path.join(a.out, "config.json"), "w"), indent=2)
    shutil.copy(os.path.join(a.ref_config, "hf_quant_config.json"), a.out)
    for fn in os.listdir(a.src):
        if fn.endswith((".json", ".jinja", ".txt")) and fn not in ("config.json", "model.safetensors.index.json") \
                or fn in ("LICENSE", "README.md"):
            shutil.copy(os.path.join(a.src, fn), a.out)

    print(f"done: {done} tensors quantized in {time.time()-t0:.0f}s; "
          f"worst spot-check relative error {worst:.3f}")


if __name__ == "__main__":
    main()
