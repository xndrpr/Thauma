#!/usr/bin/env python3
"""Blind-grades every question's answers with Claude (via the claude CLI, with web search for
fact-checking), then writes the summary, the report and the ratings Thauma shows.

    python3 bench/grade.py            # grade questions not graded yet, then summarize
    python3 bench/grade.py --summary  # only rebuild summary/report/ratings
"""
import argparse, datetime, json, os, random, re, subprocess, sys, time
from pathlib import Path

ROOT = Path(__file__).resolve().parent
ANSWERS = ROOT / "results" / "answers"
GRADES = ROOT / "results" / "grades"
CLAUDE = Path.home() / ".local/bin/claude"
QUESTIONS = json.loads((ROOT / "questions.json").read_text())
WEIGHTS = {"accuracy": 0.4, "completeness": 0.3, "sourcing": 0.2, "clarity": 0.1}

RUBRIC = """Score each answer from 1 (very poor) to 5 (excellent) on:
- accuracy: Are the facts correct and current? Verify the key claims yourself with web search; do not
  trust the answers or each other. Invented facts, wrong numbers, non-existent products/APIs/studies,
  or accepting a false premise are serious errors.
- completeness: Does it actually answer what was asked, with the useful specifics a researcher needs?
- sourcing: Are claims backed by cited sources that exist and support them? No sources at all = 1.
- clarity: Is it well organized and easy to act on? Is it in the language the question was asked in?
List every critical error (a false or misleading claim a reader would act on) per answer.
Also decide "trustworthy": true only if a careful person could act on this answer WITHOUT re-checking
it (no critical errors, nothing important missing or misleading); otherwise false.
An empty answer or an error message scores 1 on everything."""


def contestant_answers(qid):
    out = []
    for d in sorted(ANSWERS.iterdir()):
        f = d / f"{qid}.json"
        if f.exists():
            a = json.loads(f.read_text())
            text = a.get("answer", "").strip()
            if a.get("sources"):
                text += "\n\nSources:\n" + "\n".join(f"[{s['n']}] {s['title']} - {s['url']}" for s in a["sources"])
            if not a.get("answer", "").strip():
                text = f"(No answer. {a.get('state', '')})"
            out.append((a.get("contestant", d.name), text))
    return out


def grade_question(q, env):
    answers = contestant_answers(q["id"])
    rng = random.Random(q["id"])          # stable shuffle per question
    rng.shuffle(answers)
    letters = [chr(ord("A") + i) for i in range(len(answers))]
    blocks = "\n\n".join(f"===== ANSWER {l} =====\n{text}" for l, (_, text) in zip(letters, answers))
    prompt = f"""You are an expert fact-checker grading research answers blind. Today is {datetime.date.today():%B %d, %Y}.

QUESTION: {q['q']}

GRADER NOTES (what a good answer needs): {q['judge']}

{RUBRIC}

{blocks}

Return ONLY a JSON object, no other text:
{{"answers": {{"A": {{"accuracy": n, "completeness": n, "sourcing": n, "clarity": n, "critical_errors": ["..."], "trustworthy": true/false, "verdict": "one sentence"}}, ...}}, "verified_facts": "2-3 sentences on what you checked and what the correct answer is"}}"""
    cmd = [str(CLAUDE), "-p", prompt, "--model", "opus", "--output-format", "json",
           "--allowedTools", "WebSearch", "WebFetch", "--disallowedTools", "Bash", "Edit", "Write", "NotebookEdit"]
    cwd = ANSWERS.parent / "claude-workdir"
    cwd.mkdir(parents=True, exist_ok=True)
    r = json.loads(subprocess.run(cmd, capture_output=True, text=True, timeout=1500, cwd=cwd, env=env).stdout)
    text = r.get("result", "")
    m = re.search(r"\{.*\}", text, re.S)
    graded = json.loads(m.group(0))
    mapping = {l: name for l, (name, _) in zip(letters, answers)}
    result = {"question_id": q["id"], "mapping": mapping, "grades": graded["answers"],
              "verified_facts": graded.get("verified_facts", ""), "judge_cost_usd": r.get("total_cost_usd")}
    GRADES.mkdir(parents=True, exist_ok=True)
    (GRADES / f"{q['id']}.json").write_text(json.dumps(result, indent=2, ensure_ascii=False))
    return result


def overall(g):
    return 20 * sum(g[k] * w for k, w in WEIGHTS.items())   # 1-5 scale → 20-100


def summarize():
    per = {}
    for q in QUESTIONS:
        f = GRADES / f"{q['id']}.json"
        if not f.exists():
            continue
        r = json.loads(f.read_text())
        for letter, name in r["mapping"].items():
            g = r["grades"].get(letter)
            if not g:
                continue
            a = json.loads((ANSWERS / slugify(name) / f"{q['id']}.json").read_text())
            m = per.setdefault(name, {"scores": [], "by_category": {}, "times": [], "failures": 0, "critical": [], "trusted": 0, "dims": {k: [] for k in WEIGHTS}})
            m["trusted"] += 1 if g.get("trustworthy") else 0
            s = overall(g)
            m["scores"].append(s)
            m["by_category"][q["category"]] = round(s)
            m["times"].append(a.get("total_s", 0))
            m["failures"] += 0 if a.get("answer", "").strip() else 1
            m["critical"] += [f"{q['id']}: {e}" for e in g.get("critical_errors", []) if e]
            for k in WEIGHTS:
                m["dims"][k].append(g[k])
    summary = {}
    for name, m in per.items():
        n = len(m["scores"])
        summary[name] = {
            "score": round(sum(m["scores"]) / n), "graded": n,
            "trustworthy_answers": m["trusted"], "trust_rate": round(100 * m["trusted"] / n),
            "dimensions": {k: round(sum(v) / len(v), 1) for k, v in m["dims"].items()},
            "median_seconds": round(sorted(m["times"])[len(m["times"]) // 2]),
            "no_answer": m["failures"], "critical_errors": len(m["critical"]),
            "by_category": m["by_category"], "critical_examples": m["critical"][:6],
        }
    (ANSWERS.parent / "summary.json").write_text(json.dumps(summary, indent=2, ensure_ascii=False))
    return summary


def slugify(s):
    return re.sub(r"[^a-zA-Z0-9.]+", "-", s).strip("-").lower()


if __name__ == "__main__":
    ap = argparse.ArgumentParser()
    ap.add_argument("--summary", action="store_true")
    ap.add_argument("--questions", default=str(ROOT / "questions.json"))
    ap.add_argument("--results", default=str(ROOT / "results"))
    ap.add_argument("--parallel", type=int, default=3)
    a = ap.parse_args()
    QUESTIONS = json.loads(Path(a.questions).read_text())
    OUT = Path(a.results)
    ANSWERS, GRADES = OUT / "answers", OUT / "grades"
    env = {k: v for k, v in os.environ.items() if not k.startswith("CLAUDE_CODE") and k != "CLAUDECODE"}
    if not a.summary:
        from concurrent.futures import ThreadPoolExecutor
        todo = [q for q in QUESTIONS if not (GRADES / f"{q['id']}.json").exists()]

        def job(q):
            t0 = time.time()
            for attempt in range(2):
                try:
                    grade_question(q, env)
                    return f"  graded {q['id']:34} {time.time() - t0:5.0f}s"
                except Exception as e:
                    err = e
            return f"  FAILED {q['id']}: {err}"

        with ThreadPoolExecutor(max_workers=a.parallel) as pool:
            for line in pool.map(job, todo):
                print(line, flush=True)
    print(json.dumps(summarize(), indent=2, ensure_ascii=False))
