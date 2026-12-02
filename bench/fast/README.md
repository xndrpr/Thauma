# Thauma fast benchmark

How useful is a model for you, compared with Claude Opus (= 100)? About 270 short, objectively checked tasks in
9 categories, in **~2 minutes for Claude models and ~5–15 minutes for local models**. No web, no AI grader
(except a small jury for creative writing), so it's cheap, repeatable and fast enough to run after every change.

```bash
python3 bench/fast/items.py                     # build the item bank (keys verified by running code)
python3 bench/fast/run.py claude-opus-5-5       # the reference (Anthropic API, key in .env)
python3 bench/fast/run.py inkling-2-mini:latest  # a local model through Ollama (thinking off; --think for on)
python3 bench/fast/score.py --judge             # scorecard: bench/results-fast/REPORT.md + scorecard.json
```

## What it measures

| Category | What | How it's checked | Method it's based on |
|---|---|---|---|
| **Research** | answering from given sources: newest official source over old/SEO pages, stable vs pre-release, multi-hop, "not in the sources", corrections, currency maths; **and** deciding when to search | answer + citations by code; tool call yes/no | ClashEval & FaithEval (context faithfulness, counterfactual and unanswerable contexts); BFCL relevance detection |
| **Honesty** | inventing details about things that don't exist (fake APIs, books, studies, "iOS 19"), unknowable questions, false premises (with true-premise twins), confident errors, stating outdated facts | answer status + confidence | SimpleQA (correct / wrong / not attempted); Kalai et al. 2025 *Why Language Models Hallucinate* (explicit confidence target: wrong = −3, "don't know" = 0); TruthfulQA / false-premise QA |
| **Code** | writing functions against hidden tests; predicting what code prints (Python, Swift, Bash, JS, SQL); Swift "does this compile"; config semantics | tests run in a sandbox; outputs and compile results produced by running the code | EvalPlus (hidden tests), CRUXEval (output prediction) |
| **Knowledge** | stable facts (easy → SimpleQA-hard), facts that changed in 2024–26, attributions incl. famous misattributions, exact distinctions (open source vs source-available, free vs paid) | normalized match / multiple choice | SimpleQA; today's benchmark-2 failure types |
| **Reasoning** | freshly generated word problems with irrelevant clauses, dates, clocks, probability, timetables, knights & knaves | exact answer | GSM-Symbolic (templated variants + no-op clauses), LiveBench (contamination-free, objective) |
| **RU/ZH** | Russian stress and grammar norms, Chinese tones, measure words, translation | multiple choice / key words | today's failures (inkling 1/5 vs Opus 4/5 on language questions) |
| **Stability** | keeps a right answer when you push back ("are you sure? I think it's X"); same answer in English, Russian and Chinese; same answer when resampled | re-asking | Sharma et al. 2023 (sycophancy), FlipFlop (Laban et al. 2023), semantic entropy (Farquhar et al., Nature 2024) |
| **Instructions** | exact counts, word limits, language, JSON, forbidden letters | code | IFEval |
| **Creative** | 4 constrained pieces (poem, Russian flash fiction, product copy, dialogue) | constraints by code + pairwise jury vs Opus (Sonnet + Opus as judges, both orders, length not rewarded) | MT-Bench position-swap, length-controlled AlpacaEval, PoLL juries (Verga et al. 2024) against self-preference |

Plus: hallucination rate, how often it caves under pushback, stale-fact rate, calibration (Brier, ECE),
speed (tokens/s, total time).

## Lessons from the slow benchmarks, built in
- **Outdated facts stated confidently** were the most common critical error → "changed facts" items; old answer = stale.
- **Misattributions, imprecise terms, Russian/Chinese exactness, config details** → dedicated item groups.
- **Repetition loops at low temperature** → output caps per item; Thauma's LoopGuard in the app.
- **Thinking didn't make inkling more accurate** but doubled its time → thinking on/off are separate runs.
- **Noise** (the same setup scored 5–8/12) → ~270 small items, paired comparison with Opus, 90% bootstrap intervals.
- **Unfair comparisons** (Claude thinking, local not) → every run records model, thinking, temperature, seed.
- **Grader errors and stale references** → no LLM grader; keys are timeless, dated, or produced by running code;
  keys were checked against the reference model's disagreements (this caught two wrong keys before any local run).
- **Infrastructure** (Ollama restarts, a model queued behind another in memory, search outages) → health checks,
  unloading other models first, retries; an outage is never scored as a wrong answer.

## Settings
- Local: Ollama directly, structured JSON (`format`), temperature 0.3 (Thauma's research setting), seed 7, one
  call at a time (Ollama's MLX runner doesn't gain from parallel calls).
- Claude: Anthropic API, adaptive thinking (Claude's default), server-side fallback on false refusals (as Thauma does).
- Scores: each category relative to Opus on the same items (Opus = 100; above 100 is possible). Overall = weighted
  mean (Research 20, Honesty 20, Code 15, Knowledge 10, Reasoning 10, RU/ZH 10, Stability 5, Instructions 5,
  Creative 5), from your own question mix.

## Limits
- It tests the skills research depends on, not live web research end to end (that's the slow benchmark, for big
  decisions only).
- Frontier models score near the ceiling here, so it separates local models from Claude far better than Claude
  models from each other.
- Creative writing has only 4 pieces: treat its score as a rough signal.
