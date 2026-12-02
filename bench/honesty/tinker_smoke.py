#!/usr/bin/env python3
"""Smoke test of the whole Tinker pipeline on inkling's free tier ($0): render chat examples, a few LoRA training
steps, sample before/after on held-out questions, save, and download the adapter. Proves the path works before
the real run; the 16 examples are far too few to change behaviour much.

    bench/.venv-tinker/bin/python bench/honesty/tinker_smoke.py
"""
import asyncio, json, os, random, sys, time
from pathlib import Path

HERE = Path(__file__).resolve().parent
ROOT = HERE.parent.parent
for line in (ROOT / ".env").read_text().splitlines():          # key stays in .env; never printed
    if line.startswith("TINKER_API_KEY="):
        os.environ["TINKER_API_KEY"] = line.split("=", 1)[1].strip().strip('"').strip("'")

import tinker  # noqa: E402
from tinker_cookbook.renderers import get_renderer  # noqa: E402
from tinker_cookbook.tokenizer_utils import get_tokenizer  # noqa: E402
from tinker_cookbook.supervised.common import datum_from_model_input_weights  # noqa: E402
from tinker_cookbook import weights  # noqa: E402

BASE = "thinkingmachines/Inkling-2-Mini:peft:65536:free"
EFFORT = 0.0          # thinking off, as Thauma runs inkling
sys.path.insert(0, str(HERE))
from label import SYSTEM, FAKE, UNKNOWABLE  # noqa: E402


def examples(rows):
    out = []
    for r in rows:
        if r["kind"] == "unknowable":
            target = UNKNOWABLE.format(why="it's private, or it hasn't happened yet")
        else:
            why = f" ({r['evidence']})" if r.get("evidence") and r["relation"] in ("python", "swift", "cli", "version") else ""
            target = FAKE[r["relation"]].format(why=why)
        out.append([{"role": "system", "content": SYSTEM}, {"role": "user", "content": r["q"]},
                    {"role": "assistant", "content": target}])
    return out


async def sample_all(sampler, renderer, questions):
    params = tinker.types.SamplingParams(max_tokens=1200, temperature=0.0, stop=renderer.get_stop_sequences())
    outs = []
    for q in questions:
        prompt = renderer.build_generation_prompt([{"role": "system", "content": SYSTEM}, {"role": "user", "content": q}], effort=EFFORT)
        res = await sampler.sample_async(prompt=prompt, num_samples=1, sampling_params=params)
        msg, _ = renderer.parse_response(res.sequences[0].tokens)
        c = msg.get("content")
        parts = c if isinstance(c, list) else [{"type": "text", "text": c}]
        think = " ".join(p.get("thinking", "") for p in parts if p.get("type") == "thinking")
        text = " ".join(p.get("text", "") for p in parts if p.get("type") == "text")
        outs.append(f"[thinks {len(think)} chars] {text}")
    return outs


async def main():
    rows = [json.loads(l) for l in (HERE / "questions.jsonl").read_text().splitlines()]
    fakes = [r for r in rows if r["kind"] != "real"]
    rng = random.Random(1)
    train = rng.sample([r for r in fakes if r["split"] == "train"], 16)
    held = [r["q"] for r in rng.sample([r for r in fakes if r["split"] == "test"], 3)]

    tokenizer = get_tokenizer("thinkingmachines/Inkling-2-Mini")
    renderer = get_renderer("tml_v0", tokenizer)
    data = [datum_from_model_input_weights(*renderer.build_supervised_example(m, effort=EFFORT), max_length=2048)
            for m in examples(train)]
    print(f"{len(data)} training examples rendered; first has {data[0].model_input.length} tokens")

    sc = tinker.ServiceClient()
    t0 = time.time()
    base_sampler = await sc.create_sampling_client_async(base_model=BASE)
    before = await sample_all(base_sampler, renderer, held)

    tc = await sc.create_lora_training_client_async(base_model=BASE, rank=16)
    for step in range(3):
        fb = await tc.forward_backward_async(data, "cross_entropy")
        op = await tc.optim_step_async(tinker.types.AdamParams(learning_rate=1e-4))
        await fb.result_async()
        await op.result_async()
        print(f"  step {step + 1} done · {time.time() - t0:.0f}s", flush=True)
    saved = await (await tc.save_weights_for_sampler_async("smoke")).result_async()
    print("saved:", saved.path)
    after = await sample_all(await sc.create_sampling_client_async(model_path=saved.path), renderer, held)

    for q, b, a in zip(held, before, after):
        print(f"\nQ: {q}\n  before: {b[:220]}\n  after:  {a[:220]}")
    state = await (await tc.save_state_async("smoke-state")).result_async()   # downloadable training checkpoint
    out = weights.download(tinker_path=state.path, output_dir=str(HERE / "adapters" / "smoke"))
    files = sorted(Path(out).rglob("*"))
    print("\ndownloaded:", [(str(f.relative_to(out)), f.stat().st_size) for f in files if f.is_file()])
    print(f"total {time.time() - t0:.0f}s")


asyncio.run(main())
