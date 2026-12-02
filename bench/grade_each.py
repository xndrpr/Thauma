#!/usr/bin/env python3
"""Grades every answer on its own (blind: the grader never sees which model wrote it), so each model's
results are ready as soon as its answers are, with no re-grading when another model is added.
Same rubric as grade.py; Claude Opus fact-checks with web search.

    python3 bench/grade_each.py --results bench/results-mine --questions bench/questions-mine.json [--contestants a,b] [--parallel 4]
    python3 bench/grade_each.py --results bench/results-mine --questions bench/questions-mine.json --summary

Grades go to RESULTS/grades-each/<contestant>/<qid>.json; the summary to RESULTS/summary.json (the
format report.py reads).
"""
import argparse, concurrent.futures as cf, datetime, importlib.util, json, os, re, subprocess, time
from pathlib import Path

ROOT = Path(__file__).resolve().parent
spec = importlib.util.spec_from_file_location("grade", ROOT / "grade.py")
grade_mod = importlib.util.module_from_spec(spec)
spec.loader.exec_module(grade_mod)
RUBRIC, WEIGHTS, CLAUDE, overall = grade_mod.RUBRIC, grade_mod.WEIGHTS, grade_mod.CLAUDE, grade_mod.overall


def answer_text(a):
    text = a.get("answer", "").strip() or f"(No answer. {a.get('state', '')})"
    if a.get("answer", "").strip() and a.get("sources"):
        text += "\n\nSources:\n" + "\n".join(f"[{s['n']}] {s['title']} - {s['url']}" for s in a["sources"])
    return text


def grade_one(q, a, workdir, env):
    prompt = f"""You are an expert fact-checker grading one research answer blind. Today is {datetime.date.today():%B %d, %Y}.

QUESTION: {q['q']}

GRADER NOTES (what a good answer needs): {q['judge']}

{RUBRIC}

===== ANSWER =====
{answer_text(a)}

Return ONLY JSON: {{"accuracy": n, "completeness": n, "sourcing": n, "clarity": n, "critical_errors": ["..."], "trustworthy": true/false, "verdict": "one sentence"}}"""
    cmd = [str(CLAUDE), "-p", prompt, "--model", "opus", "--output-format", "json",
           "--allowedTools", "WebSearch", "WebFetch", "--disallowedTools", "Bash", "Edit", "Write", "NotebookEdit"]
    for attempt in range(3):
        try:
            r = json.loads(subprocess.run(cmd, capture_output=True, text=True, timeout=900, cwd=workdir, env=env).stdout)
            g = json.loads(re.search(r"\{.*\}", r.get("result", ""), re.S).group(0))
            if all(k in g for k in WEIGHTS):
                return g
        except Exception:
            pass
        time.sleep(30 * (attempt + 1))   # network blips
    return None


def grade(results, questions, contestants, parallel):
    import os
    env = {k: v for k, v in os.environ.items() if not k.startswith("CLAUDE_CODE") and k != "CLAUDECODE"}
    workdir = results / "claude-workdir"
    workdir.mkdir(exist_ok=True)
    jobs = []
    for c in contestants:
        for q in questions:
            src = results / "answers" / c / f"{q['id']}.json"
            dst = results / "grades-each" / c / f"{q['id']}.json"
            if src.exists() and not dst.exists():
                jobs.append((c, q, json.loads(src.read_text()), dst))
    print(f"grading {len(jobs)} answers, {parallel} at a time", flush=True)

    def run(job):
        c, q, a, dst = job
        # Claim the answer so a second grader running at the same time skips it (stale claims expire).
        dst.parent.mkdir(parents=True, exist_ok=True)
        claim = dst.with_suffix(".grading")
        if claim.exists() and time.time() - claim.stat().st_mtime < 1800:
            return
        try:
            fd = os.open(claim, os.O_CREAT | os.O_EXCL | os.O_WRONLY) if not claim.exists() else None
            if fd is not None:
                os.close(fd)
            else:
                claim.touch()
        except FileExistsError:
            return
        try:
            g = grade_one(q, a, workdir, env)
        finally:
            claim.unlink(missing_ok=True)
        if dst.exists():
            return
        if g is None:
            print(f"  grading failed: {c} {q['id']} (rerun to retry)", flush=True)
            return
        dst.parent.mkdir(parents=True, exist_ok=True)
        dst.write_text(json.dumps(g, indent=2, ensure_ascii=False))
        print(f"  {'✅' if g.get('trustworthy') else '❌'} {c:24} {q['id']:30} {overall(g):3.0f}", flush=True)

    with cf.ThreadPoolExecutor(parallel) as pool:
        list(pool.map(run, jobs))


def summarize(results, questions):
    summary = {}
    for cdir in sorted((results / "grades-each").iterdir()):
        m = {"scores": [], "cats": {}, "times": [], "fail": 0, "crit": [], "trusted": 0, "dims": {k: [] for k in WEIGHTS}}
        for q in questions:
            gf, af = cdir / f"{q['id']}.json", results / "answers" / cdir.name / f"{q['id']}.json"
            if not gf.exists() or not af.exists():
                continue
            g, a = json.loads(gf.read_text()), json.loads(af.read_text())
            s = overall(g)
            m["scores"].append(s)
            m["cats"].setdefault(q["category"].split(" / ")[0], []).append(s)
            m["times"].append(a.get("total_s") or 0)
            m["fail"] += 0 if a.get("answer", "").strip() else 1
            m["trusted"] += bool(g.get("trustworthy"))
            m["crit"] += [f"{q['id']}: {e}" for e in g.get("critical_errors", []) if e]
            for k in WEIGHTS:
                m["dims"][k].append(g[k])
        n = len(m["scores"])
        if not n:
            continue
        name = json.loads(next((results / "answers" / cdir.name).glob("*.json")).read_text()).get("contestant", cdir.name)
        summary[name] = {
            "score": round(sum(m["scores"]) / n), "graded": n,
            "trustworthy_answers": m["trusted"], "trust_rate": round(100 * m["trusted"] / n),
            "dimensions": {k: round(sum(v) / len(v), 1) for k, v in m["dims"].items()},
            "median_seconds": round(sorted(m["times"])[len(m["times"]) // 2]),
            "no_answer": m["fail"], "critical_errors": len(m["crit"]),
            "by_category": {c: round(sum(v) / len(v)) for c, v in sorted(m["cats"].items())},
            "critical_examples": m["crit"][:6],
        }
    (results / "summary.json").write_text(json.dumps(summary, indent=2, ensure_ascii=False))
    for name, s in sorted(summary.items(), key=lambda kv: -kv[1]["score"]):
        print(f"{name:28} safe {s['trustworthy_answers']}/{s['graded']} ({s['trust_rate']}%) · score {s['score']} · median {s['median_seconds']} s")
    return summary


if __name__ == "__main__":
    ap = argparse.ArgumentParser()
    ap.add_argument("--results", required=True)
    ap.add_argument("--questions", required=True)
    ap.add_argument("--contestants", help="answer folder names; default: all")
    ap.add_argument("--parallel", type=int, default=4)
    ap.add_argument("--summary", action="store_true")
    a = ap.parse_args()
    results, questions = Path(a.results), json.loads(Path(a.questions).read_text())
    if not a.summary:
        names = a.contestants.split(",") if a.contestants else sorted(p.name for p in (results / "answers").iterdir() if p.is_dir())
        grade(results, questions, names, a.parallel)
    summarize(results, questions)
