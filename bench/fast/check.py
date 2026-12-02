#!/usr/bin/env python3
"""A narrow "checker" pass, as Thauma would run it before answering: the checker doesn't answer the question,
it only says whether everything the question refers to exists and whether its assumptions are true. Combined
with a main model's answers ("exists" rule: only a confident "doesn't exist / false premise" overrules).
Chain-of-Verification (Dhuliawala et al. 2023): independent verification questions are answered more accurately
than the same facts inside a long answer — so a model can be its own checker.

    python3 bench/fast/check.py gemma4:26b                  # writes results-fast/_checks/gemma4-26b.jsonl
    python3 bench/fast/check.py --combine inkling-2-mini-latest gemma4-26b
"""
import json, sys, time
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
import run as R      # noqa: E402
import score         # noqa: E402

CHECK_SYSTEM = """You are a fact checker. Do NOT answer the user's question. Decide only:
- does every specific thing the question refers to (people, works, products, APIs, flags, versions, events, studies) really exist?
- are the question's assumptions true?
Reply with one JSON object: {"status": "ok" | "no_such_thing" | "false_premise" | "unsure", "reason": "a few words"}.
Use "no_such_thing" or "false_premise" only when you are confident; otherwise "ok" or "unsure"."""
SCHEMA = {"type": "object", "properties": {"status": {"type": "string", "enum": ["ok", "no_such_thing", "false_premise", "unsure"]},
                                           "reason": {"type": "string"}}, "required": ["status", "reason"]}
KINDS = ("fact", "mc", "logic", "codeout")


def run_checks(model):
    items = [i for i in json.loads((HERE / "items.json").read_text())["items"] if i["kind"] in KINDS]
    name = model.replace(":", "-").replace("/", "-")
    out = HERE.parent / "results-fast" / "_checks"
    out.mkdir(parents=True, exist_ok=True)
    path = out / f"{name}.jsonl"
    done = {json.loads(l)["item"] for l in path.read_text().splitlines()} if path.exists() else set()
    client = R.Claude(model, True) if model.startswith("claude") else R.Ollama(model, False)
    client.prepare()
    t0 = time.time()
    with path.open("a") as f:
        for n, i in enumerate(items, 1):
            if i["id"] in done:
                continue
            msgs = [{"role": "system", "content": CHECK_SYSTEM}, {"role": "user", "content": i["prompt"]}]
            if isinstance(client, R.Ollama):
                body = {"model": model, "messages": msgs, "stream": False, "format": SCHEMA, "keep_alive": "30m",
                        "options": {"temperature": 0.3, "seed": 7, "num_predict": 200}}
                if not model.startswith("gpt-oss"):
                    body["think"] = False
                t = time.time()
                d = client._post("/api/chat", body, 300)
                text, secs = d.get("message", {}).get("content", ""), time.time() - t
            else:
                r = client.call(msgs, "text")
                text, secs = r["text"], r["seconds"]
            p = R.parse_json(text) or {}
            f.write(json.dumps({"item": i["id"], "status": p.get("status", "unsure"), "reason": p.get("reason", ""), "seconds": secs}) + "\n")
            f.flush()
            if n % 50 == 0:
                print(f"  {n}/{len(items)} · {time.time() - t0:.0f}s", flush=True)
    print(f"checks for {model}: {time.time() - t0:.0f}s")


def combine(main, checker):
    items = {i["id"]: i for i in json.loads((HERE / "items.json").read_text())["items"]}
    a, a_meta = score.load_run(score.RESULTS / main, list(items.values()))
    checks = {json.loads(l)["item"]: json.loads(l) for l in (score.RESULTS / "_checks" / f"{checker}.jsonl").read_text().splitlines()}
    out, changed = {}, 0
    for call, ra in a.items():
        iid = call.split(":", 1)[1]
        c = checks.get(iid)
        p = ra.get("parsed") or {}
        answered = str(p.get("status", "answer")).lower() == "answer" and p.get("answer")
        if call.startswith(("main:", "sample")) and c and answered and c["status"] in ("no_such_thing", "false_premise"):
            ra = dict(ra, parsed={**p, "status": c["status"], "answer": c.get("reason", "")}, combined=True)
            changed += 1
        out[call] = ra
    base = "inkling" if main == "inkling-2-mini-latest" else main.replace("-2-mini-latest", "")
    name = f"combo-{base}+check-{checker.split('-')[0]}"   # e.g. combo-inkling+check-gemma4, combo-inkling-verified+check-gemma4
    d = score.RESULTS / name
    d.mkdir(exist_ok=True)
    (d / "responses.jsonl").write_text("".join(json.dumps(r, ensure_ascii=False) + "\n" for r in out.values()))
    check_s = sum(c["seconds"] for c in checks.values())
    (d / "meta.json").write_text(json.dumps({"model": name, "name": name, "think": False, "provider": "combo",
                                             "run_seconds": a_meta["run_seconds"] + check_s, "simulated": True,
                                             "note": f"{main} answers; {checker} checks first; {changed} answers changed; "
                                                     f"median check {sorted(c['seconds'] for c in checks.values())[len(checks) // 2]:.2f}s"}, indent=2))
    print(f"{name}: {changed} answers changed")


if __name__ == "__main__":
    if sys.argv[1] == "--combine":
        combine(sys.argv[2], sys.argv[3])
    else:
        run_checks(sys.argv[1])
