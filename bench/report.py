#!/usr/bin/env python3
"""Turns graded benchmark results into a readable report and the ratings Thauma shows in ⌘K.

    python3 bench/report.py bench/results [bench/results-mine ...]

Each results folder needs summary.json (from grade.py). The report for each folder is written
next to it as REPORT.md. Ratings for the app (Resources/model-ratings.json) prefer the LAST
folder given (e.g. your own questions) and fall back to earlier ones for models it lacks.
"""
import datetime, json, sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent


def label(score):
    return "Excellent" if score >= 85 else "Good" if score >= 70 else "Fair" if score >= 55 else "Poor"


def stars(score):
    return max(1.0, round(score / 20 * 2) / 2)


def model_key(results, name):
    """Map a contestant to the model name Thauma uses (claude-opus → its exact Anthropic id)."""
    if not name.startswith("claude-"):
        return name
    for f in (results / "answers").glob(f"{name}/*.json"):
        used = json.loads(f.read_text()).get("models_used") or []
        ids = [u for u in used if u.startswith("claude-") and "haiku" not in u]
        if ids:
            return ids[0]
    return name


def describe(name, s):
    cats = sorted(s["by_category"].items(), key=lambda kv: kv[1], reverse=True)
    strong = [c for c, v in cats if v >= 80][:2] or [cats[0][0]]
    weak = [c for c, v in reversed(cats) if v < 65][:2]
    trust = f"{s['trustworthy_answers']} of {s['graded']} answers were safe to act on without re-checking"
    summary = f"{label(s['score'])} for research: {trust}."
    strengths = [f"Strong on {', '.join(strong).lower()}"]
    if s["median_seconds"] <= 20:
        strengths.append(f"Fast (~{s['median_seconds']} s per answer)")
    weaknesses = []
    if weak:
        weaknesses.append(f"Weak on {', '.join(weak).lower()}")
    if s["critical_errors"]:
        weaknesses.append(f"{s['critical_errors']} critical errors (wrong or misleading claims)")
    if s["median_seconds"] >= 60:
        weaknesses.append(f"Slow (~{s['median_seconds']} s per answer)")
    if s["dimensions"]["sourcing"] < 3:
        weaknesses.append("Weak sourcing")
    return summary, strengths, weaknesses


def write_report(results, title, questions_file):
    summary = json.loads((results / "summary.json").read_text())
    qs = json.loads(Path(questions_file).read_text())
    ranked = sorted(summary.items(), key=lambda kv: kv[1]["score"], reverse=True)
    lines = [f"# {title}", "",
             f"Generated {datetime.date.today():%d %B %Y}. {len(qs)} research questions; every model answered with web search on "
             "(local models through Thauma + SearXNG, Claude through the Claude Code CLI with Anthropic's search). Answers were "
             "graded blind by Claude Opus, which fact-checked them with its own web searches.", "",
             "**Trust** = answers a careful person could act on without re-checking (no critical errors). "
             "**Score** = accuracy 40% + completeness 30% + sourcing 20% + clarity 10%, scaled to 100.", "",
             "| Model | Trust | Score | Accuracy | Completeness | Sourcing | Clarity | Critical errors | Median time |",
             "|---|---|---|---|---|---|---|---|---|"]
    for name, s in ranked:
        d = s["dimensions"]
        lines.append(f"| **{name}** | {s['trustworthy_answers']}/{s['graded']} ({s['trust_rate']}%) | {s['score']} | {d['accuracy']} | "
                     f"{d['completeness']} | {d['sourcing']} | {d['clarity']} | {s['critical_errors']} | {s['median_seconds']} s |")
    cats = sorted({c for _, s in ranked for c in s["by_category"]})
    lines += ["", "## Score by question type", "", "| Type | " + " | ".join(n for n, _ in ranked) + " |",
              "|---|" + "---|" * len(ranked)]
    for c in cats:
        lines.append(f"| {c} | " + " | ".join(str(s["by_category"].get(c, "–")) for _, s in ranked) + " |")
    lines += ["", "## Example critical errors", ""]
    for name, s in ranked:
        if s["critical_examples"]:
            lines.append(f"**{name}**")
            lines += [f"- {e}" for e in s["critical_examples"][:4]]
            lines.append("")
    lines += ["## Caveats", "",
              f"- {len(qs)} questions: patterns are reliable, exact percentages are not (one answer = {100 // len(qs)} points of trust rate).",
              "- One judge (Claude Opus). Answers were anonymised and fact-checked, but the judge may still favour its own style.",
              "- Local models used a self-hosted SearXNG; Claude used Anthropic's search. Part of any gap is search quality.",
              "- Local models ran with thinking on and Thauma's limit of 3 search rounds per answer."]
    (results / "REPORT.md").write_text("\n".join(lines) + "\n")
    return summary


def main(folders):
    ratings = {}
    for i, folder in enumerate(folders):
        results = Path(folder)
        if "research50" in results.name:
            qfile, title = ROOT / "questions-research50.json", "Thauma research benchmark: 50 real-world questions"
        elif "mine" in results.name:
            qfile, title = ROOT / "questions-mine.json", "Research benchmark: your own questions"
        else:
            qfile, title = ROOT / "questions.json", "Thauma research benchmark"
        summary = write_report(results, title, qfile)
        for name, s in summary.items():
            text, plus, minus = describe(name, s)
            ratings[model_key(results, name)] = {   # later folders override earlier ones
                "score": s["score"], "stars": stars(s["score"]), "label": label(s["score"]), "summary": text,
                "median_seconds": s["median_seconds"], "strengths": plus, "weaknesses": minus,
                "trust_rate": s["trust_rate"]}
        print(f"wrote {results / 'REPORT.md'}")
    # Keep the fast benchmark's quality profiles (written by bench/fast/score.py).
    old_path = ROOT.parent / "Resources" / "model-ratings.json"
    old = json.loads(old_path.read_text()) if old_path.exists() else {}
    for name, entry in old.get("models", {}).items():
        if "quality" in entry:
            ratings.setdefault(name, {})["quality"] = entry["quality"]
    out = {"generated": f"{datetime.date.today():%B %Y}",
           "benchmark": "Thauma research benchmark: real research questions, web search on, graded blind with fact-checking",
           "models": ratings}
    if "quality_benchmark" in old:
        out["quality_benchmark"] = old["quality_benchmark"]
    (ROOT.parent / "Resources" / "model-ratings.json").write_text(json.dumps(out, indent=2, ensure_ascii=False))
    print("wrote Resources/model-ratings.json:", ", ".join(f"{k} {v['score']}" for k, v in ratings.items()))


if __name__ == "__main__":
    main(sys.argv[1:] or [str(ROOT / "results")])
