#!/usr/bin/env python3
"""Plain-language view of the harness tuning loop. Run through bench/progress.sh (refreshes every 10 s)."""
import json, re, subprocess, time
from pathlib import Path

ROOT = Path(__file__).resolve().parent
DEV = ROOT / "results-dev"
GOAL, OPUS, TOTAL = 9, 10, 12
QUEUE_SCRIPTS = ["round1.sh", "round1-next.sh", "round1-inkling.sh", "loop2.sh", "loop3.sh", "loop4.sh", "loop5.sh", "loop6.sh", "bench2.sh"]


def describe(flags):
    f = flags or ""
    prompt = re.search(r"--prompt (\w+)", f)
    parts = [f"prompt {prompt.group(1)}" if prompt else "original prompt"]
    if "--sources" in f:
        parts.append("sources-first and dates")
    t = re.search(r"--temperature ([\d.]+)", f)
    if t:
        parts.append(f"temperature {t.group(1)}")
    if "--selfcheck" in f:
        parts.append("self-check")
    return " + ".join(parts)


def model_name(m):
    return "inkling" if "inkling" in m else "qwen" if "qwen" in m else m.split(":")[0]


def running():
    out = subprocess.run(["ps", "-axo", "command"], capture_output=True, text=True).stdout
    return {m.group(1) for m in re.finditer(r"bench/dev\.py run (\S+)", out)}, out


def queued_runs(active_scripts):
    """Runs listed in queue scripts that are still running, in order: (name, model, flags, failing_base)."""
    runs = []
    for s in QUEUE_SCRIPTS:
        if s not in active_scripts:
            continue
        text = (ROOT / s).read_text()
        model = re.search(r"^M=(\S+)", text, re.M)
        for line in text.splitlines():
            m = re.search(r"dev\.py run (\S+)(.*)", line)
            if not m or not line.lstrip().startswith("python"):
                continue
            rest = m.group(2)
            flags = re.search(r'--flags "([^"]*)"', rest)
            failing = re.search(r"--failing (\S+)", rest)
            runs.append((m.group(1), model.group(1) if model else "", flags.group(1) if flags else "",
                         failing.group(1) if failing else None))
    return runs


def load(name):
    d = DEV / name / "answers"
    return [json.loads(f.read_text()) for f in d.glob("*.json")] if d.exists() else []


def main():
    active, ps = running()
    active_scripts = {s for s in QUEUE_SCRIPTS if f"bench/{s}" in ps}
    names = sorted((p for p in DEV.iterdir() if (p / "config.json").exists()), key=lambda p: (p / "config.json").stat().st_mtime)
    rows, best = [], (0, None)
    seen = set()
    for p in names:
        cfg = json.loads((p / "config.json").read_text())
        answers = load(p.name)
        graded = [a for a in answers if "grade" in a]
        safe = sum(1 for a in graded if a["grade"].get("trustworthy"))
        total = max(len(answers), len(cfg.get("qids", [])) + len([a for a in answers if a["question_id"] not in cfg.get("qids", [])]))
        full = total >= TOTAL
        times = sorted(a.get("total_s", 0) for a in answers if a.get("answer"))
        median = f"{times[len(times) // 2]:.0f} s" if times else ""
        if p.name in active:
            state = f"RUNNING  answered {len(answers)}/{total}, checked {len(graded)}/{total}"
        elif len(graded) < len(answers) or not answers:
            state = "stopped early"
        else:
            state = f"{safe}/{len(graded)} safe"
        if full and len(graded) == TOTAL and safe > best[0]:
            best = (safe, p.name)
        scope = "all 12 questions" if full else f"{total} failing questions only"
        rows.append((p.name, model_name(cfg["model"]), describe(cfg.get("flags")), scope, state, median))
        seen.add(p.name)
    for name, model, flags, failing in queued_runs(active_scripts):
        if name in seen:
            continue
        n = sum(1 for a in load(failing) if "grade" in a and not a["grade"].get("trustworthy")) if failing else 0
        scope = (f"{n} failing questions only" if n else "questions still failing") if failing else "all 12 questions"
        rows.append((name, model_name(model), describe(flags), scope, "waiting", ""))

    bench2(ps)
    print(f"Thauma research tuning (finished; kept for reference) · {time.strftime('%H:%M')}\n")
    b = f"{best[0]}/12" if best[1] else "–"
    print(f"  Goal: {GOAL} of 12 answers safe to act on   ·   best so far: {b}   ·   Claude Opus: {OPUS}/12")
    print("  (\"safe\" = Opus fact-checked the answer and found nothing wrong that you would act on)\n")
    print(f"  {'Experiment':<56}{'Model':<9}{'Scope':<30}{'Result':<38}{'Median'}")
    print("  " + "─" * 140)
    for name, model, flags, scope, state, median in rows:
        mark = "▶ " if state.startswith("RUNNING") else "★ " if name == best[1] else "  "
        print(f"{mark}{flags[:55]:<56}{model:<9}{scope[:29]:<30}{state[:37]:<38}{median}")

    loaded = subprocess.run(["ollama", "ps"], capture_output=True, text=True).stdout.splitlines()[1:]
    print("\n  Working now: " + (", ".join(sorted(active)) if active else "nothing"))
    if loaded:
        print("  Model in memory: " + ", ".join(l.split()[0] for l in loaded))
    print("\n  Each experiment: the model answers (about 1–3 min per question, 3 at a time),")
    print("  then Claude Opus fact-checks each answer. Ctrl-C to close this view.")


def bench2(ps):
    """Benchmark 2 (your 50 questions): answering, then blind grading, then the report."""
    mine = ROOT / "results-mine"
    if not (mine / "answers").exists():
        return
    total = 50
    print(f"Benchmark 2 · your 50 questions · {time.strftime('%H:%M')}\n")
    order = [("claude-opus", "Claude Opus (done earlier)"), ("claude-sonnet", "Claude Sonnet"), ("claude-haiku", "Claude Haiku"),
             ("inkling-2-mini-latest-thinking", "inkling, thinking ON"), ("qwen3.8-27b", "qwen3.8, thinking off"),
             ("inkling-2-mini-latest", "inkling, thinking off")]
    now = time.time()
    for slug, label in order:
        files = sorted((mine / "answers" / slug).glob("*.json"), key=lambda f: f.stat().st_mtime)
        n = len(files)
        bar = "█" * (n * 25 // total) + "·" * (25 - n * 25 // total)
        eta = ""
        if 0 < n < total and slug != "claude-opus":
            recent = [f for f in files if now - f.stat().st_mtime < 1800]
            if len(recent) >= 3:
                span = recent[-1].stat().st_mtime - recent[0].stat().st_mtime
                per = span / (len(recent) - 1) if span > 0 else 60
                eta = f"  ~{(total - n) * per / 60:.0f} min left"
        print(f"  1. Answering   {label:<28} {bar} {n:2}/{total}{eta}")
    print(f"\n  2. Fact-checking each answer on its own (Opus, blind):")
    for slug, label in order:
        gdir = mine / "grades-each" / slug
        grades = [json.loads(f.read_text()) for f in gdir.glob("*.json")] if gdir.exists() else []
        n = len(grades)
        safe = sum(1 for g in grades if g.get("trustworthy"))
        bar = "█" * (n * 25 // total) + "·" * (25 - n * 25 // total)
        so_far = f"  safe so far: {safe}/{n} ({100 * safe // n}%)" if n else ""
        print(f"     {label.split(' (')[0]:<28} {bar} {n:2}/{total}{so_far}")
    report = mine / "REPORT.md"
    print(f"  3. Report + ratings in Thauma   {'ready: bench/results-mine/REPORT.md' if report.exists() else 'after grading'}")
    print("\n  Claude models think adaptively; inkling runs both ways; qwen3.8 with thinking off.\n")
    print("─" * 100 + "\n")


if __name__ == "__main__":
    main()
