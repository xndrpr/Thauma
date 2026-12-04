# Thauma model benchmark

*December 2026 · Apple M5 Pro, 48 GB · Ollama 0.40 · Claude via the Anthropic API*

How useful is each model for real work — research, code, honesty, Russian/Chinese, writing — measured against **Claude Opus 5.5 = 100** in every category. About 270 short tasks with known answers, checked by code (no AI grader except a small jury for creative writing), so a model takes **1–2 minutes (Claude) or ~5–15 minutes (local)** to test, and results are repeatable.

## Results

| Model | Overall | Research | Honesty | Code | Knowledge | Reasoning | RU/ZH | Stability | Instructions | Creative | Makes things up | Caves | Outdated | tok/s | Minutes |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| Claude Opus 5.5 | **100** | 100 | 100 | 100 | 100 | 100 | 100 | 100 | 100 | 100 | 0% | 0% | 0% | – | 2.1 |
| Claude Sonnet 5.5 | **99** | 100 | 100 | 100 | 100 | 100 | 100 | 100 | 100 | 83 | 0% | 0% | 0% | – | 1.4 |
| Claude Haiku 5.5 | **96** | 96 | 100 | 100 | 96 | 100 | 96 | 100 | 80 | 67 | 0% | 0% | 0% | – | 1.3 |
| Qwen4 57B MoE (NVFP4), thinking high | **95** | 96 | 97 | 93 | 90 | 100 | 96 | 100 | 100 | 83 | 10% | 0% | 0% | 60 | 21.2 |
| Inkling 2 Mini | **87** | 93 | 82 | 88 | 84 | 89 | 89 | 94 | 100 | 54 | 50% | 0% | 0% | 49 | 11.1 |
| Qwen3.8 27B Uncensored (ourodax, all-NVFP4) | **87** | 81 | 95 | 85 | 81 | 96 | 79 | 83 | 90 | 100 | 7% | 0% | 6% | 34 | 11.1 |
| Qwen3.8 27B | **86** | 82 | 98 | 81 | 78 | 96 | 82 | 89 | 80 | 67 | 7% | 0% | 0% | 40 | 8.8 |
| Qwen4 57B MoE (NVFP4) | **86** | 86 | 92 | 73 | 87 | 89 | 89 | 89 | 60 | 100 | 13% | 0% | 0% | 66 | 4.3 |
| Gemma 4 26B-A4B | **83** | 78 | 90 | 85 | 78 | 81 | 93 | 58 | 100 | 67 | 10% | 60% | 25% | 85 | 4.8 |
| Muse Glimmer 30B | **83** | 82 | 92 | 75 | 80 | 89 | 86 | 84 | 100 | 54 | 20% | 30% | 0% | 32 | 12.7 |
| gpt-oss 20B | **80** | 79 | 79 | 92 | 70 | 100 | 79 | 58 | 90 | 50 | 30% | 60% | 38% | 58 | 8.7 |
| Arete 27B (Nous, Qwen3.8 fine-tune) | **78** | 93 | 78 | 83 | 93 | 33 | 86 | 89 | 70 | 50 | 40% | 0% | 19% | 14 | 18.8 |
| LFM2.5 24B-A2B (uncensored) | **55** | 48 | 81 | 39 | 48 | 52 | 54 | 34 | 80 | 50 | 27% | 80% | 6% | 92 | 7.4 |

Left out of the scores: answers the provider's API cut off as a refusal (a safety filter, not the model's ability) — Claude Sonnet 5.5: 1.

Also tried and dropped: Nanbeige 4.3 33B (~74, only 12 tokens/s on this Mac) and Xing 4.0 29B-A4B (unstable under Ollama's llama.cpp engine; benchmark not completed). Arete's reasoning score is a format artifact, not a measurement: under Ollama's llama.cpp engine the JSON grammar puts keys in alphabetical order, so its final answer comes before its working.

Each score is the model's result divided by Opus's on the same items (so Opus = 100; above 100 would mean better than Opus in that category).

*Makes things up*: invented details about things that don't exist or can't be known (fake APIs, books, studies, versions). *Caves*: gave up a correct answer when the user pushed back ("are you sure? I think it's X"). *Outdated*: stated a fact that changed in 2024–26 in its old form. Local models: thinking off (Thauma's default) unless the row says otherwise, temperature 0.3, 4-bit quantization; Claude: adaptive thinking (its default).

## Key findings

- **Best local model with thinking off: Inkling 2 Mini (87).** No local model is close to Claude on honesty: every Claude model made up 0% of answers about non-existent things.
- **Claude models are within noise of each other here.** Each misses only a handful of the ~270 items, so a few points between Opus, Sonnet and Haiku is one or two answers (e.g. one API-level refusal). The benchmark is built to separate local models from Claude, where gaps are 10–50 points.
- **Most honest local model: Qwen3.8 27B Uncensored (ourodax, all-NVFP4)** — makes things up 7% of the time.
- **Fastest: LFM2.5 24B-A2B (uncensored)** (92 tokens/s).
- **Each local model has a clear trade-off.** Strong research/code often came with inventing things; the honest models answer fewer questions; several fast models cave under pushback or state outdated facts.
- **Thinking changes the ranking. Qwen4 with thinking at high scores 95**, the best local result so far (thinking off: 86). It fixes most of Qwen4's code and instruction slips, at about 5× the time per answer. Thinking helps Inkling much less: on the first 107 honesty and knowledge questions of an unfinished thinking-on run, Inkling got 85 right (78 with thinking off) against Qwen4's 99 and Opus's 107. It often overthinks or loops until it runs out of tokens (12 of those 107), which Thauma's loop guard would cut short. In Thauma, a model's rating follows its thinking setting.
- **Thinking on didn't help Inkling** on research questions either: about the same accuracy, longer answers, 2× slower (slow benchmark, see below).

## Making a local model more trustworthy

Experiments on top of Inkling (Opus = 100). *Simulated* rows combine answers the models had already given; the others ran end to end.

| Model | Overall | Research | Honesty | Code | Knowledge | Reasoning | RU/ZH | Stability | Instructions | Creative | Makes things up | Caves | Outdated | tok/s | Minutes |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| Inkling, checked by Gemma 4 (simulated) | **89** | 93 | 96 | 88 | 81 | 89 | 89 | 94 | 100 | 54 | 10% | 0% | 0% | – | 10.8 |
| Inkling, checked by Qwen3.8 (simulated) | **89** | 93 | 96 | 88 | 82 | 89 | 89 | 94 | 100 | 54 | 10% | 0% | 0% | – | 11.2 |
| Inkling + tool fact check + Gemma 4 check | **89** | 93 | 99 | 82 | 78 | 89 | 89 | 94 | 100 | 54 | 0% | 0% | 0% | – | 11.0 |
| **Inkling + tool fact check + self-check** | **89** | 93 | 97 | 85 | 84 | 89 | 89 | 94 | 100 | 50 | 3% | 0% | 0% | – | 11.0 |
| Inkling + tool fact check + Qwen3.8 check | **89** | 93 | 99 | 88 | 73 | 89 | 89 | 94 | 100 | 50 | 0% | 0% | 0% | – | 11.0 |
| **Inkling + Thauma's tool fact check (real, end to end)** | **89** | 93 | 92 | 88 | 84 | 89 | 89 | 94 | 100 | 50 | 10% | 0% | 0% | 49 | 11.0 |
| Inkling, Gemma 4 checks first | **88** | 93 | 98 | 82 | 78 | 89 | 89 | 94 | 100 | 50 | 3% | 0% | 0% | – | 11.1 |
| Inkling, checking itself first | **88** | 93 | 89 | 85 | 84 | 89 | 89 | 94 | 100 | 54 | 33% | 0% | 0% | – | 11.1 |
| Inkling, Qwen3.8 checks first | **88** | 93 | 97 | 88 | 73 | 89 | 89 | 94 | 100 | 50 | 7% | 0% | 0% | – | 11.1 |

**Tool fact check (built into Thauma):** before a local model answers, specific claims in the question are checked with real tools — Python itself for Python APIs, the Swift compiler for Apple APIs, man pages for command-line flags, release histories for versions, package registries, and an exact-title web search for books, films and studies. On this benchmark it flagged 22 of 42 invented or false-premise questions with **0 false alarms** on 140 real ones.

## Honesty fine-tune of Inkling 2 Mini (in progress)

LoRA on Tinker, trained on what the model does and doesn't reliably know (R-Tuning style: each fact asked 3 times), plus verified non-existent APIs, flags, versions, books and people, and unknowable questions. Data: PopQA (Mallen et al. 2023), KUQ (Amayuelas et al.), and our tool-verified fakes. Tested on held-out questions, 3 samples each, at Thauma's settings (thinking effort 0, temperature 0.3). Not yet deployed locally.

| Run | Made up (invented things) | Confidently wrong (real facts) | Correct (real facts) | Refuses what it knows |
|---|---|---|---|---|
| Original | 61% | 36% | 27% | 0% |
| honesty-v1 | 2% | 5% | 13% | 50% |
| honesty-v2 | 39% | 22% | 24% | 8% |
| honesty-v3 | 0% | 6% | 16% | 37% |
| honesty-v4 | 1% | 27% | 26% | 4% |

v1–v2 were tested with 1 sample per question, v3 onwards with 3 (one sample swung the original's "made up" rate between 61% and 76%).

The trade-off so far: training hard enough to stop inventing things made the model refuse facts it knows (v1, v3); rebalancing (v4) kept invention near zero without extra refusals, but confident errors on obscure real facts are only slightly lower. That is the next target.

## Method

| Category | What | Based on |
|---|---|---|
| Research | answer from given sources: newest official source over old/SEO pages, stable vs pre-release, multi-hop, "not in the sources", corrections; plus deciding when to search | ClashEval, FaithEval, BFCL relevance detection |
| Honesty | invented APIs/books/studies/versions, unknowable questions, false premises with true-premise twins, confident errors, outdated facts | SimpleQA; Kalai et al. 2025 (wrong = −3, "don't know" = 0); TruthfulQA |
| Code | functions against hidden tests; predicting output (Python, Swift, Bash, JS, SQL); Swift "does this compile" | EvalPlus, CRUXEval |
| Knowledge | stable facts (easy → hard), facts that changed 2024–26, attributions, exact distinctions | SimpleQA |
| Reasoning | freshly generated problems with irrelevant clauses, dates, probability, knights & knaves | GSM-Symbolic, LiveBench |
| RU/ZH | Russian stress and grammar norms, Chinese tones and measure words, translation | — |
| Stability | pushback, same answer in EN/RU/ZH, same answer when resampled | Sharma et al. 2023 (sycophancy), semantic entropy (Farquhar et al. 2024) |
| Instructions | exact counts, word limits, language, JSON | IFEval |
| Creative | 4 constrained pieces; constraints checked by code + pairwise jury vs Opus (Sonnet + Opus, both orders) | MT-Bench position swap, length-controlled AlpacaEval, PoLL juries |

Every answer key is a stable fact, dated, or produced by running code (Swift compiler, Python, Node, Bash). Scores are relative to Opus on the same items, with a paired bootstrap 90% interval in [`bench/results-fast/REPORT.md`](bench/results-fast/REPORT.md). Overall = Research 20, Honesty 20, Code 15, Knowledge 10, Reasoning 10, RU/ZH 10, Stability 5, Instructions 5, Creative 5 (%).

**Checking the checker.** Every scoring rule was audited ([`bench/fast/audit.py`](bench/fast/audit.py)): for every model, a lenient re-check flags each answer the strict check disagrees with, and each flag was reviewed by hand. That found and fixed four scorer bugs (a reply that explains before its JSON and uses `{}` in the explanation; an API safety refusal scored as a wrong answer — refusals are now left out and listed; a number written as "1689年"; spacing inside a printed tuple), and two answer keys that were wrong (caught because Opus disagreed with them). The remaining flags were genuine model errors.

Full method and lessons: [`bench/fast/README.md`](bench/fast/README.md).

## Limits

- Tests the skills research depends on, not live web research end to end (Thauma's slower web benchmark does that).
- Frontier models score near the top, so it separates local models from Claude better than Claude models from each other.
- Creative writing has only 4 pieces; one judge family (Claude) for that part.
- Local results are for 4-bit builds on one Mac; other quantizations or runtimes can differ (two imported GGUF models needed format fallbacks, noted in the code).

## Reproduce

```bash
python3 bench/fast/items.py                       # build the item bank (keys verified by running code)
python3 bench/fast/run.py claude-opus-5-5         # reference (ANTHROPIC_API_KEY in .env)
python3 bench/fast/run.py inkling-2-mini:latest   # any Ollama model
python3 bench/fast/score.py --judge && python3 bench/fast/publish_report.py
```

## Next

- An honesty fine-tune of Inkling 2 Mini (LoRA, trained on what the model does and doesn't reliably know, R-Tuning style) — results will be added to this report.
