#!/usr/bin/env python3
"""Runs the research benchmark: every question through every contestant, saving one JSON per answer.

Local models go through Thauma's real pipeline (headless `--ask`, web search on, the app's research defaults).
Claude goes through the Claude Code CLI in print mode with its own web search tools.
Resumable: answers already saved are skipped.

    python3 bench/run.py local  [--models m1,m2]   # Ollama models via Thauma
    python3 bench/run.py claude [--model opus]     # Claude via the claude CLI
"""
import argparse, json, os, re, subprocess, sys, time, urllib.request
from pathlib import Path

ROOT = Path(__file__).resolve().parent
RESULTS = ROOT / "results" / "answers"   # replaced by --results
THAUMA = Path(os.environ.get("THAUMA_BIN", str(ROOT.parent / "build/Thauma.app/Contents/MacOS/Thauma")))
CLAUDE = Path.home() / ".local/bin/claude"
QUESTIONS = json.loads((ROOT / "questions.json").read_text())   # replaced by --questions

SYSTEM = ("You are a research assistant. Use web search when the question needs current or specific facts. "
          "Answer the question directly and concisely, then support it: cite sources inline as [1], [2] and end "
          "with a numbered list of the source URLs. Say plainly when something is uncertain or a premise is false.")


def slug(s):
    return re.sub(r"[^a-zA-Z0-9.]+", "-", s).strip("-").lower()


def save(contestant, qid, data):
    d = RESULTS / slug(contestant)
    d.mkdir(parents=True, exist_ok=True)
    (d / f"{qid}.json").write_text(json.dumps(data, indent=2, ensure_ascii=False))


def done(contestant, qid):
    return (RESULTS / slug(contestant) / f"{qid}.json").exists()


def unload_others(model):
    """Free memory before switching models. Ollama doesn't always evict an idle model to make room
    (it left qwen3.8 loaded and inkling-2-mini waiting), so unload everything else explicitly."""
    try:
        loaded = json.load(urllib.request.urlopen("http://127.0.0.1:11434/api/ps", timeout=10)).get("models", [])
    except Exception:
        return
    for m in loaded:
        if m["name"] != model:
            body = json.dumps({"model": m["name"], "keep_alive": 0}).encode()
            try:
                urllib.request.urlopen(urllib.request.Request("http://127.0.0.1:11434/api/generate", data=body), timeout=60).read()
                print(f"  unloaded {m['name']}", flush=True)
            except Exception as e:
                print(f"  unload of {m['name']} failed: {e}", flush=True)


def warm(model):
    body = json.dumps({"model": model, "keep_alive": "30m"}).encode()
    try:
        urllib.request.urlopen(urllib.request.Request("http://127.0.0.1:11434/api/generate", data=body), timeout=300).read()
    except Exception as e:
        print(f"  warm-up failed: {e}")


def services_up():
    """Ollama answering and SearXNG returning real results (its engines block under load)."""
    try:
        urllib.request.urlopen("http://localhost:11434/api/version", timeout=5)
        r = urllib.request.urlopen("http://localhost:8888/search?q=apple+macbook+air&format=json", timeout=15)
        return len(json.loads(r.read()).get("results", [])) >= 3
    except Exception:
        return False


def ask_local(model, q, flags):
    """One answer through Thauma, retried if Ollama or search was down (an outage isn't a wrong answer)."""
    for attempt in range(3):
        waited = 0
        while not services_up():
            if waited % 120 == 0:
                print(f"  waiting for Ollama/SearXNG ({waited}s)", flush=True)
            time.sleep(10)
            waited += 10
        t0 = time.time()
        try:
            out = subprocess.run([str(THAUMA), "--ask", q["q"], "--model", model, "--search", "--json"] + flags,
                                 capture_output=True, text=True, timeout=900)
            data = json.loads(out.stdout[out.stdout.index("{"):])
        except subprocess.TimeoutExpired:
            data = {"model": model, "state": "failed: timed out after 900 s", "answer": "", "total_s": 900, "sources": [], "searches": []}
        except Exception as e:
            data = {"model": model, "state": f"failed: runner error {e}", "answer": "", "total_s": time.time() - t0, "sources": [], "searches": []}
        s = data.get("searches", [])
        no_results = bool(s) and all("failed" in str(x.get("state", "")) for x in s)
        broken = data["state"].startswith("failed") or not data.get("answer", "").strip() or no_results
        if not broken:
            break
        print(f"  retrying {q['id']}: {'no search results' if no_results else data['state'][:60]}", flush=True)
        time.sleep(120 if no_results else 10)
    return data


def run_local(models, pause, flags, parallel, suffix=""):
    import concurrent.futures as cf
    for model in models:
        name = model + suffix   # e.g. "inkling-2-mini:latest (thinking)": a separate contestant
        todo = [q for q in QUESTIONS if not done(name, q["id"])]
        if not todo:
            continue
        print(f"\n== {name} · {len(todo)} questions · {parallel} at a time · flags: {' '.join(flags) or '(defaults)'}", flush=True)
        unload_others(model)
        warm(model)

        def one(q):
            data = ask_local(model, q, flags)
            data.update(question_id=q["id"], contestant=name, kind="ollama")
            save(name, q["id"], data)
            print(f"  {q['id']:28} {data['state'][:30]:30} {data.get('total_s', 0):6.1f}s  {len(data.get('searches', []))} searches", flush=True)
            time.sleep(pause)   # spread searches out so SearXNG's engines don't rate-limit

        with cf.ThreadPoolExecutor(parallel) as pool:
            list(pool.map(one, todo))


def run_claude(model, pause):
    env = {k: v for k, v in os.environ.items() if not k.startswith("CLAUDE_CODE") and k not in ("CLAUDECODE",)}
    cwd = RESULTS.parent / "claude-workdir"
    cwd.mkdir(parents=True, exist_ok=True)
    name = f"claude-{model}"
    print(f"\n== {name}", flush=True)
    for q in QUESTIONS:
        if done(name, q["id"]):
            continue
        t0 = time.time()
        cmd = [str(CLAUDE), "-p", q["q"], "--model", model, "--output-format", "json",
               "--append-system-prompt", SYSTEM, "--allowedTools", "WebSearch", "WebFetch",
               "--disallowedTools", "Bash", "Edit", "Write", "NotebookEdit"]
        try:
            out = subprocess.run(cmd, capture_output=True, text=True, timeout=900, cwd=cwd, env=env)
            r = json.loads(out.stdout)
            data = {"model": model, "state": "failed: " + str(r.get("result"))[:200] if r.get("is_error") else "done",
                    "answer": r.get("result", ""), "total_s": time.time() - t0,
                    "cost_usd": r.get("total_cost_usd"), "models_used": list((r.get("modelUsage") or {}).keys()),
                    "num_turns": r.get("num_turns"), "sources": [], "searches": []}
        except Exception as e:
            data = {"model": model, "state": f"failed: {e}", "answer": "", "total_s": time.time() - t0, "sources": [], "searches": []}
        data.update(question_id=q["id"], contestant=name, kind="claude")
        save(name, q["id"], data)
        print(f"  {q['id']:24} {data['state'][:40]:40} {data['total_s']:6.1f}s", flush=True)
        time.sleep(pause)


if __name__ == "__main__":
    ap = argparse.ArgumentParser()
    ap.add_argument("which", choices=["local", "claude"])
    ap.add_argument("--models", default="gpt-oss:20b,qwen3.8:27b,inkling-2-mini:latest,eriktonon/lfm2.5-uncensored:24b-a2b")
    ap.add_argument("--model", default="opus")
    ap.add_argument("--pause", type=float, default=12)
    ap.add_argument("--flags", default="", help='extra Thauma flags, e.g. "--think"; default = the app\'s research defaults')
    ap.add_argument("--parallel", type=int, default=3)
    ap.add_argument("--suffix", default="", help='contestant name suffix, e.g. " (thinking)"')
    ap.add_argument("--questions", default=str(ROOT / "questions.json"))
    ap.add_argument("--results", default=str(ROOT / "results"))
    a = ap.parse_args()
    QUESTIONS = json.loads(Path(a.questions).read_text())
    RESULTS = Path(a.results) / "answers"
    if a.which == "local":
        run_local(a.models.split(","), a.pause, a.flags.split(), a.parallel, a.suffix)
    else:
        run_claude(a.model, a.pause)
