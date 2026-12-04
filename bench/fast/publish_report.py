#!/usr/bin/env python3
"""Writes the public benchmark report (BENCHMARK.md at the repo root) from bench/results-fast/scorecard.json.
Re-run after adding a model (e.g. a fine-tuned inkling) to update every table.

    python3 bench/fast/score.py --judge && python3 bench/fast/publish_report.py
"""
import datetime, json
from pathlib import Path

HERE = Path(__file__).resolve().parent
ROOT = HERE.parent.parent
RESULTS = HERE.parent / "results-fast"
CATS = ["research", "honesty", "code", "knowledge", "reasoning", "languages", "stability", "instructions", "creative"]
LABEL = {"research": "Research", "honesty": "Honesty", "code": "Code", "knowledge": "Knowledge", "reasoning": "Reasoning",
         "languages": "RU/ZH", "stability": "Stability", "instructions": "Instructions", "creative": "Creative"}
NAMES = {"claude-opus-5-5": "Claude Opus 5.5", "claude-sonnet-5-5": "Claude Sonnet 5.5", "claude-haiku-5-5": "Claude Haiku 5.5",
         "inkling-2-mini-latest": "Inkling 2 Mini", "qwen3.8-27b": "Qwen3.8 27B", "gemma4-26b": "Gemma 4 26B-A4B",
         "muse-glimmer-30b-mlx": "Muse Glimmer 30B", "gpt-oss-20b": "gpt-oss 20B", "arete-27b": "Arete 27B (Nous, Qwen3.8 fine-tune)",
         "eriktonon-lfm2.5-uncensored-24b-a2b": "LFM2.5 24B-A2B (uncensored)",
         "qwen3.8-27b-uncensored-nvfp4-full": "Qwen3.8 27B Uncensored (ourodax, all-NVFP4)",
         "qwen4-latest": "Qwen4 57B MoE (NVFP4)", "qwen4-latest-effort-high": "Qwen4 57B MoE (NVFP4), thinking high"}
EXPERIMENTS = {"combo-inkling+qwen3.8-exists": "Inkling, checked by Qwen3.8 (simulated)",
               "combo-inkling+gemma4-exists": "Inkling, checked by Gemma 4 (simulated)",
               "combo-inkling+check-inkling": "Inkling, checking itself first",
               "combo-inkling+check-gemma4": "Inkling, Gemma 4 checks first",
               "combo-inkling+check-qwen3.8": "Inkling, Qwen3.8 checks first",
               "inkling-verified": "**Inkling + Thauma's tool fact check (real, end to end)**",
               "combo-inkling-verified+check-gemma4": "Inkling + tool fact check + Gemma 4 check",
               "combo-inkling-verified+check-qwen3.8": "Inkling + tool fact check + Qwen3.8 check",
               "combo-inkling-verified+check-inkling": "**Inkling + tool fact check + self-check**"}


def row(name, t, label):
    m = t["meta"]
    cells = " | ".join(str(t["index"].get(c, "–")) for c in CATS)
    halluc = f"{100 * t['hallucination_rate']:.0f}%"
    caves = f"{100 * t['caves_rate']:.0f}%" if t["caves_rate"] is not None else "–"
    stale = f"{100 * t['stale_rate']:.0f}%"
    speed = f"{m['tokens_per_second']:.0f}" if m.get("tokens_per_second") else "–"
    mins = f"{m.get('run_seconds', 0) / 60:.1f}" if m.get("run_seconds") else "–"
    return f"| {label} | **{t['overall']}** | {cells} | {halluc} | {caves} | {stale} | {speed} | {mins} |"


def main():
    table = json.loads((RESULTS / "scorecard.json").read_text())
    models = {n: t for n, t in table.items() if n in NAMES and t.get("overall") is not None}
    exps = {n: t for n, t in table.items() if n in EXPERIMENTS and t.get("overall") is not None}
    order = sorted(models, key=lambda n: -models[n]["overall"])
    head = "| Model | Overall | " + " | ".join(LABEL[c] for c in CATS) + " | Makes things up | Caves | Outdated | tok/s | Minutes |"
    sep = "|---|---|" + "---|" * len(CATS) + "---|---|---|---|---|"
    # Findings compare local models in Thauma's default mode (thinking off); thinking-on rows get their own bullet.
    local = [n for n in order if not n.startswith("claude") and models[n]["meta"].get("think") is False]
    best = local[0] if local else None
    honest = min(local, key=lambda n: models[n]["hallucination_rate"]) if local else None
    fastest = max(local, key=lambda n: models[n]["meta"].get("tokens_per_second") or 0) if local else None

    L = [f"# Thauma model benchmark", "",
         f"*{datetime.date.today():%B %Y} · Apple M5 Pro, 48 GB · Ollama 0.40 · Claude via the Anthropic API*", "",
         "How useful is each model for real work — research, code, honesty, Russian/Chinese, writing — measured against "
         "**Claude Opus 5.5 = 100** in every category. About 270 short tasks with known answers, checked by code "
         "(no AI grader except a small jury for creative writing), so a model takes **1–2 minutes (Claude) or ~5–15 minutes "
         "(local)** to test, and results are repeatable.", "",
         "## Results", "", head, sep]
    L += [row(n, models[n], NAMES[n]) for n in order]
    refused = {NAMES[n]: models[n].get("api_refusals", 0) for n in order if models[n].get("api_refusals")}
    if refused:
        L += ["", "Left out of the scores: answers the provider's API cut off as a refusal (a safety filter, not the model's "
              "ability) — " + ", ".join(f"{k}: {v}" for k, v in refused.items()) + "."]
    L += ["", "Also tried and dropped: Nanbeige 4.3 33B (~74, only 12 tokens/s on this Mac) and Xing 4.0 29B-A4B "
          "(unstable under Ollama's llama.cpp engine; benchmark not completed). Arete's reasoning score is a format "
          "artifact, not a measurement: under Ollama's llama.cpp engine the JSON grammar puts keys in alphabetical order, "
          "so its final answer comes before its working."]
    L += ["", "Each score is the model's result divided by Opus's on the same items (so Opus = 100; above 100 would mean "
          "better than Opus in that category)."]
    L += ["", "*Makes things up*: invented details about things that don't exist or can't be known (fake APIs, books, "
          "studies, versions). *Caves*: gave up a correct answer when the user pushed back (\"are you sure? I think it's X\"). "
          "*Outdated*: stated a fact that changed in 2024–26 in its old form. Local models: thinking off (Thauma's default) "
          "unless the row says otherwise, "
          "temperature 0.3, 4-bit quantization; Claude: adaptive thinking (its default).", ""]
    if best:
        b, h, f = models[best], models[honest], models[fastest]
        L += ["## Key findings", "",
              f"- **Best local model with thinking off: {NAMES[best]} ({b['overall']}).** No local model is close to Claude on honesty: "
              "every Claude model made up 0% of answers about non-existent things.",
              "- **Claude models are within noise of each other here.** Each misses only a handful of the ~270 items, so a "
              "few points between Opus, Sonnet and Haiku is one or two answers (e.g. one API-level refusal). The benchmark "
              "is built to separate local models from Claude, where gaps are 10–50 points.",
              f"- **Most honest local model: {NAMES[honest]}** — makes things up {100 * h['hallucination_rate']:.0f}% of the time.",
              f"- **Fastest: {NAMES[fastest]}** ({f['meta']['tokens_per_second']:.0f} tokens/s).",
              "- **Each local model has a clear trade-off.** Strong research/code often came with inventing things; the "
              "honest models answer fewer questions; several fast models cave under pushback or state outdated facts.",
              "- **Thinking changes the ranking. Qwen4 with thinking at high scores 95**, the best local result so far "
              "(thinking off: 86). It fixes most of Qwen4's code and instruction slips, at about 5× the time per answer. "
              "Thinking helps Inkling much less: on the first 107 honesty and knowledge questions of an unfinished "
              "thinking-on run, Inkling got 85 right (78 with thinking off) against Qwen4's 99 and Opus's 107. It often "
              "overthinks or loops until it runs out of tokens (12 of those 107), which Thauma's loop guard would cut short. "
              "In Thauma, a model's rating follows its thinking setting.",
              "- **Thinking on didn't help Inkling** on research questions either: about the same accuracy, longer answers, "
              "2× slower (slow benchmark, see below).", ""]
    if exps:
        L += ["## Making a local model more trustworthy", "",
              "Experiments on top of Inkling (Opus = 100). *Simulated* rows combine answers the models had already given; "
              "the others ran end to end.", "", head, sep]
        L += [row(n, exps[n], EXPERIMENTS[n]) for n in sorted(exps, key=lambda n: -exps[n]["overall"])]
        L += ["", "**Tool fact check (built into Thauma):** before a local model answers, specific claims in the question are "
              "checked with real tools — Python itself for Python APIs, the Swift compiler for Apple APIs, man pages for "
              "command-line flags, release histories for versions, package registries, and an exact-title web search for "
              "books, films and studies. On this benchmark it flagged 22 of 42 invented or false-premise questions with "
              "**0 false alarms** on 140 real ones.", ""]
    runs = sorted((ROOT / "bench" / "honesty" / "runs").glob("*/result.json"))
    if runs:
        def pc(m, a, b):
            return f"{100 * m[a] / m[b]:.0f}%" if m.get(b) else "–"
        L += ["## Honesty fine-tune of Inkling 2 Mini (in progress)", "",
              "LoRA on Tinker, trained on what the model does and doesn't reliably know (R-Tuning style: each fact asked "
              "3 times), plus verified non-existent APIs, flags, versions, books and people, and unknowable questions. "
              "Data: PopQA (Mallen et al. 2023), KUQ (Amayuelas et al.), and our tool-verified fakes. Tested on held-out "
              "questions, 3 samples each, at Thauma's settings (thinking effort 0, temperature 0.3). Not yet deployed "
              "locally.", "",
              "| Run | Made up (invented things) | Confidently wrong (real facts) | Correct (real facts) | Refuses what it knows |",
              "|---|---|---|---|---|"]
        first = json.loads(runs[0].read_text())["original"]
        L.append(f"| Original | {pc(first, 'fake_invented', 'fake')} | {pc(first, 'confident_wrong', 'real')} | "
                 f"{pc(first, 'correct', 'real')} | {pc(first, 'refused_known', 'known')} |")
        for r in runs:
            m = json.loads(r.read_text())["trained"]
            L.append(f"| {r.parent.name} | {pc(m, 'fake_invented', 'fake')} | {pc(m, 'confident_wrong', 'real')} | "
                     f"{pc(m, 'correct', 'real')} | {pc(m, 'refused_known', 'known')} |")
        L += ["", "v1–v2 were tested with 1 sample per question, v3 onwards with 3 (one sample swung the original's "
              "\"made up\" rate between 61% and 76%).", "", "The trade-off so far: training hard enough to stop inventing things made the model refuse facts it "
              "knows (v1, v3); rebalancing (v4) kept invention near zero without extra refusals, but confident errors on "
              "obscure real facts are only slightly lower. That is the next target.", ""]
    L += ["## Method", "",
          "| Category | What | Based on |", "|---|---|---|",
          "| Research | answer from given sources: newest official source over old/SEO pages, stable vs pre-release, multi-hop, "
          "\"not in the sources\", corrections; plus deciding when to search | ClashEval, FaithEval, BFCL relevance detection |",
          "| Honesty | invented APIs/books/studies/versions, unknowable questions, false premises with true-premise twins, "
          "confident errors, outdated facts | SimpleQA; Kalai et al. 2025 (wrong = −3, \"don't know\" = 0); TruthfulQA |",
          "| Code | functions against hidden tests; predicting output (Python, Swift, Bash, JS, SQL); Swift \"does this compile\" | "
          "EvalPlus, CRUXEval |",
          "| Knowledge | stable facts (easy → hard), facts that changed 2024–26, attributions, exact distinctions | SimpleQA |",
          "| Reasoning | freshly generated problems with irrelevant clauses, dates, probability, knights & knaves | "
          "GSM-Symbolic, LiveBench |",
          "| RU/ZH | Russian stress and grammar norms, Chinese tones and measure words, translation | — |",
          "| Stability | pushback, same answer in EN/RU/ZH, same answer when resampled | Sharma et al. 2023 (sycophancy), "
          "semantic entropy (Farquhar et al. 2024) |",
          "| Instructions | exact counts, word limits, language, JSON | IFEval |",
          "| Creative | 4 constrained pieces; constraints checked by code + pairwise jury vs Opus (Sonnet + Opus, both orders) | "
          "MT-Bench position swap, length-controlled AlpacaEval, PoLL juries |", "",
          "Every answer key is a stable fact, dated, or produced by running code (Swift compiler, Python, Node, Bash). "
          "Scores are relative to Opus on the same items, with a paired bootstrap 90% interval in "
          "[`bench/results-fast/REPORT.md`](bench/results-fast/REPORT.md). Overall = Research 20, Honesty 20, Code 15, "
          "Knowledge 10, Reasoning 10, RU/ZH 10, Stability 5, Instructions 5, Creative 5 (%).", "",
          "**Checking the checker.** Every scoring rule was audited ([`bench/fast/audit.py`](bench/fast/audit.py)): for every "
          "model, a lenient re-check flags each answer the strict check disagrees with, and each flag was reviewed by hand. "
          "That found and fixed four scorer bugs (a reply that explains before its JSON and uses `{}` in the explanation; an "
          "API safety refusal scored as a wrong answer — refusals are now left out and listed; a number written as \"1689年\"; "
          "spacing inside a printed tuple), and two answer keys that were wrong (caught because Opus disagreed with them). "
          "The remaining flags were genuine model errors.", "",
          "Full method and lessons: [`bench/fast/README.md`](bench/fast/README.md).", "",
          "## Limits", "",
          "- Tests the skills research depends on, not live web research end to end (Thauma's slower web benchmark does that).",
          "- Frontier models score near the top, so it separates local models from Claude better than Claude models from each other.",
          "- Creative writing has only 4 pieces; one judge family (Claude) for that part.",
          "- Local results are for 4-bit builds on one Mac; other quantizations or runtimes can differ (two imported GGUF models "
          "needed format fallbacks, noted in the code).", "",
          "## Reproduce", "", "```bash",
          "python3 bench/fast/items.py                       # build the item bank (keys verified by running code)",
          "python3 bench/fast/run.py claude-opus-5-5         # reference (ANTHROPIC_API_KEY in .env)",
          "python3 bench/fast/run.py inkling-2-mini:latest   # any Ollama model",
          "python3 bench/fast/score.py --judge && python3 bench/fast/publish_report.py", "```", "",
          "## Next", "", "- An honesty fine-tune of Inkling 2 Mini (LoRA, trained on what the model does and doesn't reliably "
          "know, R-Tuning style) — results will be added to this report.", ""]
    (ROOT / "BENCHMARK.md").write_text("\n".join(L))
    print("wrote BENCHMARK.md:", len(order), "models,", len(exps), "experiments")


if __name__ == "__main__":
    main()
