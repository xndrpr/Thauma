# Qwen3.8-27B Uncensored · NVFP4 (full speed on Apple silicon)

An abliterated (refusal-removed) Qwen3.8-27B, quantized so it runs **as fast as the official `qwen3.8:27b`** in Ollama on Apple silicon.

```
ollama run ourodax/qwen3.8-27b-uncensored
```

## Why this build

Other uncensored Qwen3.8-27B builds on Ollama (GGUF, MLX int4, or `ollama create --quantize nvfp4`) run at about half the speed of the official model on a Mac. The official build uses an all-NVFP4 ModelOpt checkpoint with the MTP head. `ollama create --quantize nvfp4` keeps ~100 sensitive tensors (`down_proj`, `k_proj`/`v_proj`, `lm_head`) at 8-bit MXFP8, which makes the model 21 GB instead of 18 GB and slower.

This build quantizes **exactly the same 409 tensors to NVFP4** that the official model has at NVFP4 (group size 16, FP8-E4M3 block scales, FP32 global scale, ModelOpt layout). Everything else stays BF16, including the vision tower and the MTP head. Ollama imports the result as-is.

## Speed (Apple M5 Pro, 48 GB, Ollama 0.40, 400-token answers, thinking off)

| Build | Size | Generation |
|---|---|---|
| Official `qwen3.8:27b` | 18 GB | 27–30 tok/s |
| **This build** | **18 GB** | **30–34 tok/s** |
| `ollama create --quantize nvfp4` from the same weights | 21 GB | 24 tok/s |
| Uncensored GGUF Q4_K_M / MLX int4 builds | 16–18 GB | 15–18 tok/s |

## Quality

Measured on a private ~270-task benchmark (research, honesty, code, knowledge, reasoning, RU/ZH, stability, instruction following, creative writing). The answer keys are checked by running code. Scores are relative to Claude Opus = 100, with thinking off and temperature 0.3.

| | Official qwen3.8:27b | This build |
|---|---|---|
| Overall | 86 | **87** |
| Honesty | 98 | 95 |
| Hallucination rate | 7% | 7% |
| Code / Knowledge / Reasoning | 81 / 78 / 96 | 85 / 81 / 96 |
| Instructions / Creative | 80 / 67 | 90 / 100 |
| Refusals | 0 | 0 |

Most differences are within the benchmark's noise. Treat this as "same quality as the official model" rather than as better.

## Details

- **Base:** [Qwen/Qwen3.8-27B](https://huggingface.co/Qwen/Qwen3.8-27B)
- **Abliteration:** [orcarouter/Qwen3.8-27B-Uncensored](https://huggingface.co/orcarouter/Qwen3.8-27B-Uncensored) (BF16). All credit for removing the refusals goes to them.
- **This build changes only the quantization.** The weights are orcarouter's, unmodified before quantization.
- Vision, tools, thinking (off / low / medium / xhigh), 262K context and the MTP head are kept.
- Default parameters match the official model: temperature 1, top_k 20, top_p 0.95.

## License and use

Apache 2.0, the same as the base model and orcarouter's release. The license is included in the model.

The model will comply with requests the official model refuses. You are responsible for how you use it and for complying with the law where you live.
