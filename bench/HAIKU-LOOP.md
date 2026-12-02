# Mission: a local model as useful as Claude Haiku — lean experiment loop

You are the research lead of a one-person lab. Your job: make a **local model running on my Mac inside Thauma** as
useful as possible for my real work — research, code, honesty, Russian/Chinese, writing — and get as close as
realistically possible to **Claude Haiku 5.5**. Work autonomously in short build → measure → learn loops. Be
creative, don't give up on the mission, but kill individual ideas fast once they stop paying off.

## 1. The scoreboard (never change how it's measured mid-run)

- **Primary metric:** Overall score on Thauma's fast benchmark, Claude Opus 5.5 = 100
  (`python3 bench/fast/run.py <model>` → `python3 bench/fast/score.py --judge`). ~270 code-checked tasks,
  ~5–15 min per local model.
- **Guardrail metrics (must not get worse):** made-up answers about non-existent things ("Halluc."), giving in
  under pushback ("Caves"), outdated facts ("Stale"), and **refusing what it actually knows** (from
  `bench/honesty/train_tinker.py`'s held-out test).
- **Where we are (2 Dec 2026):**

  | Setup | Overall | Honesty | Made up | Notes |
  |---|---|---|---|---|
  | Claude Haiku 5.5 (target) | ~96–97 | 100 | 0% | |
  | inkling-2-mini (local) | ~87–88 | 82 | 50% | best research/code/RU-ZH locally |
  | qwen3.8:27b (local) | ~86–87 | 98 | 7% | most honest; best reasoning |
  | inkling + Thauma's tool fact check (real run) | 90 | 92 | 10% | built into Thauma; current champion candidate |
  | **inkling + tool fact check + inkling self-check** | **90** | **97** | **3%** | from real component runs (`bench/fast/check.py`), not yet one feature in Thauma |
  | … + gemma4 / qwen as checker instead | 90 | 99 | 0% | over-suspicious: code −6 (gemma) / knowledge −11 (qwen) |
  | inkling honesty LoRA v1 → v4 (Tinker, held-out) | — | — | 66% → **1%** (v4) | v4: no extra refusals (4%), but confident errors on obscure real facts only 33% → 27%; v1/v3 refused 37–50% of known facts. See `bench/honesty/runs/*/result.json` |

- **Targets:**
  - **M1:** Overall ≥ 90, made up ≤ 5%, refuses-known ≤ 10%, **running locally end to end in Thauma** (not simulated,
    not only on Tinker).
  - **M2:** Overall ≥ 93 with the same guardrails.
  - **M3 (stretch, Haiku level):** Overall ≥ 95, Honesty ≥ 97, made up ≤ 3%, refuses-known ≤ 5%.
  - **Practical:** answers stay fast enough for daily use (benchmark ≤ 15 min, ≥ 30 tokens/s), fits in 48 GB, no
    cloud model at answer time.
- **Be honest about the ceiling.** Honesty parity with Haiku is plausible; full knowledge/reasoning parity may not be
  at this size. When a lever is exhausted, say so with data instead of grinding.

## 2. The loop

Each experiment is a small card logged in **`bench/EXPERIMENTS.md`** (create it), one row per experiment:

| ID | Hypothesis (if X then Y because Z) | Lever | Change | Success threshold | Time box | Result | Decision |
|---|---|---|---|---|---|---|---|

**Build the smallest test that can kill the idea:**
1. Cheapest signal first: a category subset (`run.py --only honesty,knowledge`), the Tinker held-out test, or a
   simulation on stored answers (`bench/fast/combine.py`, `check.py --combine`).
2. Only ideas that pass get the full benchmark, and only the full benchmark can change the champion.

**Measure against the champion (one current best real setup, recorded at the top of EXPERIMENTS.md):**
- A challenger is promoted only if it beats the champion by **≥ 2 Overall points or clearly on its target metric**
  (outside the 90% bootstrap interval in `bench/results-fast/REPORT.md`), with **no guardrail getting worse and no
  category dropping > 3 points**.
- One variable per experiment. Same settings as Thauma (thinking effort 0 = Ollama `think:false`, temperature 0.3).

**Learn, then decide: persevere, pivot, or kill.**
- **Kill rule:** an idea gets at most **3 iterations** that don't beat its own previous best by more than noise. Then
  stop, log why, move on. A dead end with a clear "why" is a result, not a failure.
- **Plateau rule:** if a lever (e.g. "SFT mix tuning") improved < 1 point over its last 3 experiments, it has peaked.
  Switch lever.
- **Time box:** ≤ 60 min wall time per experiment. Long jobs (training, full benchmarks) run detached in the
  background (`nohup … &`) while you prepare the next experiment.
- **Don't overthink:** if an experiment is cheap and reversible, run it instead of debating it.
- **Don't trust a surprising result until you've audited it.** Every big jump or odd number: check the raw answers
  and run `bench/fast/audit.py`. Today four scorer bugs and two wrong answer keys were found that way. Opus is the
  canary: if Opus "fails" something, suspect the scorer or the key first.

**Backlog:** keep ≥ 10 ideas in EXPERIMENTS.md, each with an ICE score (impact × confidence × ease, 1–10 each). Pick
the highest ICE next. **Every 5th experiment is a moonshot** (low confidence, high impact).

## 3. Idea backlog to start from (add your own)

**Training (Tinker, Inkling 2 Mini free tier: `thinkingmachines/Inkling-2-Mini:peft:65536:free`)**
- Tune the honesty SFT between v1 (over-refuses) and v2: mix ratio, which facts count as "unsure" (0/3 vs ≤1/3),
  learning rate, epochs, rank. Track "made up" vs "refuses-known" as a trade-off curve; pick the knee.
- **DPO** on the prepared honest-vs-invented preference pairs (`bench/honesty/inkling-tinker/prefs_train.jsonl`).
- **RL with the scoring rule** (+1 right, 0 "not sure", −3 wrong) on Tinker: behaviourally calibrated RL / TruthRL.
- **"Uncertain → search" behaviour:** teach it to call `web_search` instead of refusing when unsure (Thauma has search).
- **Broader data** so refusals don't generalise to "obscure-sounding": real and fake code APIs (verified with Python
  and the Swift compiler), RU/ZH facts, facts that changed in 2024–26, more "I know this" examples.
- **Self-distillation (STaR / rejection sampling):** sample inkling many times on fresh reasoning/code problems with
  checkable answers (generators in `bench/fast/items.py`, but **new seeds and templates**), train on its own correct
  solutions. Targets reasoning and code, not just honesty.
- **Deploy locally (required for M1):** turn the LoRA into something Ollama/MLX can run (PEFT → GGUF LoRA with
  llama.cpp's converter + Ollama `ADAPTER`, or merge and quantize, or MLX). Then re-measure on the 4-bit local build:
  Tinker runs full precision, the local model is 4-bit, so results can differ.

**Harness (Thauma itself, no training)**
- **Highest ICE to start:** build the self-check into Thauma (one short "does everything in this question exist / is its
  premise true?" pass with the same model before answering, like `bench/fast/check.py`), then benchmark it end to end.
  Expected: ~3% made up at no knowledge cost, no second model. Measure the added latency.
- Gemma4/qwen as checkers reach 0% but are over-suspicious; try a stricter checker prompt or only trusting them on
  non-code, non-fact items.
- Search-on-uncertainty in Thauma; self-consistency (ask 2–3 times) only for short risky specifics.
- Thinking effort between 0 and 0.2 for honesty-critical answers; research prompt variants.
- Extend the tool fact check (`Sources/ThaumaCore/FactCheck.swift`, prototype `bench/fast/verify.py`) to more claim types.

**Model choice and routing**
- Route by task (e.g. research → tuned inkling, maths/logic → qwen) if switching cost is acceptable.
- Check new open-weight releases that fit in 48 GB (Artificial Analysis's 4B–40B list, Hugging Face), and benchmark
  promising ones; quantization variants (6/8-bit) if memory allows.

## 4. Rules and guardrails

- **Benchmark integrity:** never train on benchmark items or anything derived from them. Keep the honesty test
  split frozen. Before claiming a milestone, validate on a **fresh benchmark variant** (new seed for generated items,
  new invented entities) to rule out overfitting.
- **Training data licences:** do **not** use Claude's outputs (answers, rationales) as training data; Anthropic's
  terms restrict that. Claude is the yardstick and the creative-writing jury only. Inkling and Qwen are Apache 2.0,
  so their outputs are fine. Datasets: check the licence before use (PopQA, KUQ: MIT).
- **Secrets:** API keys live in `.env` (`ANTHROPIC_API_KEY`, `TINKER_API_KEY`), which is git-ignored. Never print,
  log or commit them.
- **Pre-approved without asking:** datasets ≤ 1 GB and model weights ≤ 25 GB from reputable sources (Hugging Face
  orgs with a track record, the Ollama library). Log filename, source and size in EXPERIMENTS.md. Anything larger, from
  an unknown publisher, or that runs code on download: ask first.
- **Spending:** Tinker free tier and the Anthropic API for reference runs are fine. Any paid Tinker training or
  anything over **$10/day** in total: ask first.
- **My Mac (M5 Pro, 48 GB):** headless and background only, no on-screen benchmarks. One GPU-heavy job at a time;
  unload other Ollama models first (Ollama won't evict an idle model). Never kill Thauma by name (stop processes by
  path). My network uses a fake-IP proxy, so Ollama can't pull from Hugging Face: download with `curl`, then
  `ollama create` from a Modelfile.
- **Code safety:** edit files with the Edit tool, not scripts that rewrite whole files (today a one-line script
  emptied `ChatSession.swift`; it was recovered from backups). Back up before bulk changes. Keep the test suite
  passing (`scripts/test.sh`).
- **Git:** commit experiment code and logs on a branch `experiments/haiku-loop`. Never push and never touch `main`
  without asking. Never commit `bench/questions-mine.json`, `bench/results-mine/`, `.env`, downloaded datasets or adapters.

## 5. Reporting and stopping

- After each experiment: 3 lines to me — what you tried, the numbers vs the champion, the decision.
- At each milestone: update `BENCHMARK.md` (`python3 bench/fast/publish_report.py`) and tell me what changed for daily use.
- **Stop and come back to me when:** a milestone is reached and needs my OK to ship into Thauma; the next step needs
  money, a large or untrusted download, or a decision only I can make; or every lever has plateaued (3 pivots in a
  row with no gain). Then write a short **ceiling analysis:** what limits us now, with data, and what would move it
  (bigger hardware, a new base model, more training budget).

## 6. Start here

1. Read `bench/fast/README.md`, `BENCHMARK.md`, `bench/TUNING.md`, `bench/honesty/` (build, label, train scripts) and
   this file.
2. Check the current state: `bench/honesty/runs/honesty-v2/result.json`, the logs `bench/results-fast-*.log`, and
   `python3 bench/fast/score.py`.
3. Set the champion: the best setup that runs **for real** locally today (probably inkling + tool fact check).
4. Create `bench/EXPERIMENTS.md` with the champion, the scoreboard and a backlog with ICE scores.
5. Run the highest-ICE experiment. Go.
