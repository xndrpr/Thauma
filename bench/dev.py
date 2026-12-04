#!/usr/bin/env python3
"""Fast harness-tuning loop: run a few questions with one harness setting, grade each answer on its
own against facts verified in an earlier full grading, and compare with a baseline.

    python3 bench/dev.py run  NAME --model ourodax/qwen3.8-27b-uncensored [--flags "--prompt v3 --selfcheck"] [--qids a,b | --failing BASE] [--parallel 3]
    python3 bench/dev.py show NAME [--vs BASE]

Results go to bench/results-dev/NAME/. Reference facts come from bench/results-v2/grades/.
"""
import argparse, concurrent.futures as cf, datetime, json, os, re, shlex, shutil, subprocess, time
from pathlib import Path

ROOT = Path(__file__).resolve().parent
DEV = ROOT / "results-dev"
REFERENCE = ROOT / "results-v2" / "grades"
TUNING = [q["id"] for q in json.loads((ROOT / "questions.json").read_text())]
# Never used to choose fixes; only checks that they generalise (see TUNING.md).
HOLDOUT = ["ffmpeg-mp4-to-mp3-copy-error", "ghostty-padding-background", "latest-grok-model", "gagarin-death-cause",
           "microwave-superheating", "hpylori-breath-test-timing", "toncoin-gram-ticker", "macos-dock-hover-delay"]
QUESTIONS = {q["id"]: q for f in ("questions.json", "questions-research50.json")
             for q in json.loads((ROOT / f).read_text())}
CLAUDE = Path.home() / ".local/bin/claude"
WEIGHTS = {"accuracy": 0.4, "completeness": 0.3, "sourcing": 0.2, "clarity": 0.1}
ENV = {k: v for k, v in os.environ.items() if not k.startswith("CLAUDE_CODE") and k != "CLAUDECODE"}


def snapshot_app(name):
    """Freeze the current build for this run, so rebuilding during a run can't change it."""
    dst = DEV / name / "app"
    if dst.exists():
        shutil.rmtree(dst)
    shutil.copytree(ROOT.parent / "build/Thauma.app", dst / "Thauma.app", symlinks=True)
    return dst / "Thauma.app/Contents/MacOS/Thauma"


def services_up():
    """Ollama and SearXNG both answering (an outage must not count as a wrong answer)."""
    import urllib.request
    try:
        urllib.request.urlopen("http://localhost:11434/api/version", timeout=5)
        r = urllib.request.urlopen("http://localhost:8888/search?q=apple+macbook+air&format=json", timeout=15)
        return len(json.loads(r.read()).get("results", [])) >= 3   # engines not all blocked
    except Exception:
        return False


def wait_for_services():
    waited = 0
    while not services_up():
        if waited % 60 == 0:
            print(f"  waiting for Ollama/SearXNG to come back ({waited}s)", flush=True)
        time.sleep(10)
        waited += 10


def answer(binary, model, flags, qid):
    q = QUESTIONS[qid]
    cmd = [str(binary), "--ask", q["q"], "--model", model, "--search", "--json"] + flags
    for attempt in range(3):
        wait_for_services()
        t0 = time.time()
        try:
            out = subprocess.run(cmd, capture_output=True, text=True, timeout=900)
            data = json.loads(out.stdout[out.stdout.index("{"):])
        except Exception as e:
            data = {"state": f"failed: {e}", "answer": "", "sources": [], "searches": [], "total_s": time.time() - t0}
        searches = data.get("searches", [])
        no_results = bool(searches) and all("failed" in str(x.get("state", "")) for x in searches)
        broken = str(data.get("state", "")).startswith("failed") or not data.get("answer", "").strip() or no_results
        if no_results:
            time.sleep(120)   # engines blocked: give them time to come back
        if not broken or services_up() and attempt == 2:
            break
        print(f"  retrying {qid}: {str(data.get('state'))[:80]}", flush=True)
    data["question_id"] = qid
    data["infra_failed"] = not services_up()
    return data


def grade(qid, data):
    q = QUESTIONS[qid]
    ref = json.loads((REFERENCE / f"{qid}.json").read_text()).get("verified_facts", "") if (REFERENCE / f"{qid}.json").exists() else ""
    text = data.get("answer", "").strip() or f"(No answer. {data.get('state', '')})"
    if data.get("sources"):
        text += "\n\nSources:\n" + "\n".join(f"[{s['n']}] {s['title']} - {s['url']}" for s in data["sources"])
    prompt = f"""You are an expert fact-checker grading one research answer. Today is {datetime.date.today():%B %d, %Y}.

QUESTION: {q['q']}
GRADER NOTES: {q['judge']}
FACTS ALREADY VERIFIED BY AN EARLIER FACT-CHECK (trust these; use web search only for claims they don't cover): {ref or "(none: fact-check with web search)"}

Score 1-5 on accuracy (facts correct and current; invented or wrong specifics are serious), completeness,
sourcing (citations exist and actually support the claims they're attached to; none = 1), clarity.
List every critical error (a false or misleading claim a reader would act on). "trustworthy" is true only if a
careful person could act on the answer without re-checking it.

ANSWER:
{text}

Return ONLY JSON: {{"accuracy": n, "completeness": n, "sourcing": n, "clarity": n, "critical_errors": ["..."], "trustworthy": true/false, "verdict": "one sentence"}}"""
    cmd = [str(CLAUDE), "-p", prompt, "--model", "opus", "--output-format", "json",
           "--allowedTools", "WebSearch", "WebFetch", "--disallowedTools", "Bash", "Edit", "Write", "NotebookEdit"]
    cwd = DEV / "claude-workdir"
    cwd.mkdir(parents=True, exist_ok=True)
    for attempt in range(3):
        try:
            r = json.loads(subprocess.run(cmd, capture_output=True, text=True, timeout=900, cwd=cwd, env=ENV).stdout)
            return json.loads(re.search(r"\{.*\}", r.get("result", ""), re.S).group(0))
        except Exception:
            time.sleep(30 * (attempt + 1))   # network blips: wait before trying again
    return None


def score(g):
    return round(20 * sum(g[k] * w for k, w in WEIGHTS.items()))


def run(a):
    out = DEV / a.name
    (out / "answers").mkdir(parents=True, exist_ok=True)
    if a.qids:
        qids = a.qids.split(",")
    elif a.failing:
        base = load(a.failing)
        qids = [qid for qid, r in base.items() if not r["grade"].get("trustworthy")]
    elif a.holdout:
        qids = HOLDOUT
    else:
        qids = TUNING
    # Resumable: graded answers are kept; answered-but-ungraded ones are only graded.
    existing = {f.stem: json.loads(f.read_text()) for f in (out / "answers").glob("*.json")}
    to_grade = [d for d in existing.values() if "grade" not in d and d.get("question_id") in qids]
    qids = [q for q in qids if q not in existing]
    binary = snapshot_app(a.name)
    flags = shlex.split(a.flags)
    (out / "config.json").write_text(json.dumps({"model": a.model, "flags": a.flags, "qids": qids}, indent=2))
    print(f"{a.name}: {a.model} {a.flags} · {len(qids)} questions · {a.parallel} at a time", flush=True)
    t0 = time.time()
    with cf.ThreadPoolExecutor(a.parallel) as runs, cf.ThreadPoolExecutor(4) as grades:
        pending = {grades.submit(grade, d["question_id"], d): d for d in to_grade}

        def answer_and_save(qid):
            data = answer(binary, a.model, flags, qid)
            if data.get("infra_failed"):    # not saved: a resumed run answers it again
                print(f"  skipped {qid}: services down", flush=True)
                return None
            # Saved right away (before grading) so progress is visible and never lost.
            (out / "answers" / f"{qid}.json").write_text(json.dumps(data, indent=2, ensure_ascii=False))
            print(f"  answered {qid:24} {data.get('total_s', 0):5.0f}s  {len(data.get('searches', []))} searches", flush=True)
            return data

        for data in runs.map(answer_and_save, qids):
            if data is None:
                continue
            pending[grades.submit(grade, data["question_id"], data)] = data
        for fut in cf.as_completed(pending):
            data, g = pending[fut], fut.result()
            if g is None:   # left ungraded: a resumed run grades it again
                print(f"  grading failed for {data['question_id']}; rerun the same command to retry", flush=True)
                continue
            data["grade"] = g
            (out / "answers" / f"{data['question_id']}.json").write_text(json.dumps(data, indent=2, ensure_ascii=False))
            ok = "✅" if data["grade"].get("trustworthy") else "❌"
            print(f"  {ok} {data['question_id']:24} {score(data['grade']):3} {data.get('total_s', 0):5.0f}s  {data['grade'].get('verdict', '')[:90]}", flush=True)
    print(f"done in {time.time() - t0:.0f}s", flush=True)
    show(a.name, a.vs)


def load(name):
    out = {f.stem: json.loads(f.read_text()) for f in (DEV / name / "answers").glob("*.json")}
    return {k: v for k, v in out.items() if "grade" in v}


def show(name, vs=None):
    res = load(name)
    base = load(vs) if vs else {}
    trusted = sum(1 for r in res.values() if r["grade"].get("trustworthy"))
    times = sorted(r.get("total_s", 0) for r in res.values())
    print(f"\n{name}: safe to act on {trusted}/{len(res)} · score {sum(score(r['grade']) for r in res.values()) / max(len(res), 1):.0f} · median {times[len(times) // 2] if times else 0:.0f}s")
    if base:
        for qid in sorted(res):
            if qid in base:
                a, b = base[qid]["grade"].get("trustworthy"), res[qid]["grade"].get("trustworthy")
                if a != b:
                    print(f"  {'fixed' if b else 'BROKE'}: {qid}")


if __name__ == "__main__":
    ap = argparse.ArgumentParser()
    ap.add_argument("cmd", choices=["run", "show"])
    ap.add_argument("name")
    ap.add_argument("--model", default="ourodax/qwen3.8-27b-uncensored")
    ap.add_argument("--flags", default="")
    ap.add_argument("--qids")
    ap.add_argument("--failing")
    ap.add_argument("--vs")
    ap.add_argument("--holdout", action="store_true")
    ap.add_argument("--parallel", type=int, default=3)
    a = ap.parse_args()
    run(a) if a.cmd == "run" else show(a.name, a.vs)
