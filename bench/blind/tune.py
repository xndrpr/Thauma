#!/usr/bin/env python3
"""Tuning loop for a local model's settings (system prompt, temperature, thinking level) against Claude Haiku,
on a small tuning set that is separate from the 50 real questions (those stay held out for the final check).

    python3 bench/blind/tune.py answer haiku          # Haiku once, neutral prompt (same as the blind test)
    python3 bench/blind/tune.py answer v1             # a config from tune_configs.json
    python3 bench/blind/tune.py pairs v1              # blind A/B file for the judging agent
    python3 bench/blind/tune.py score v1              # reads verdicts.json the agent wrote; prints the win rate

Results: bench/results-tune/<config>/{answers.jsonl, pairs.md, key.json, verdicts.json}.
"""
import hashlib, json, sys, time, urllib.request
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
import blind  # noqa: E402

QS = json.loads((HERE / "tune_questions.json").read_text())
CONFIGS = json.loads((HERE / "tune_configs.json").read_text())
OUT = HERE.parent / "results-tune"


def ollama(cfg, system, q):
    body = {"model": cfg["model"], "stream": False, "keep_alive": "30m", "think": cfg.get("think", "high"),
            "messages": ([{"role": "system", "content": system}] if system else []) + [{"role": "user", "content": q}],
            "options": {"temperature": cfg.get("temperature", 0.3), "top_p": cfg.get("top_p", 0.95),
                        "top_k": cfg.get("top_k", 20), "seed": 7, "num_predict": cfg.get("num_predict", 32000),
                        **cfg.get("extra", {})}}
    t0 = time.time()
    req = urllib.request.Request("http://127.0.0.1:11434/api/chat", data=json.dumps(body).encode(),
                                 headers={"content-type": "application/json"})
    d = json.load(urllib.request.urlopen(req, timeout=1800))
    m = d.get("message", {})
    return {"text": m.get("content", ""), "thinking": m.get("thinking", ""), "seconds": time.time() - t0,
            "out_tokens": d.get("eval_count", 0), "stop": d.get("done_reason")}


def answer(name, qs=None, out=None):
    """qs/out: the 50 real questions → results-blind/<name> for the held-out check (`final`)."""
    global QS
    if qs is not None:
        QS = qs
    cfg = CONFIGS[name]
    d = (out or OUT) / name
    d.mkdir(parents=True, exist_ok=True)
    path = d / "answers.jsonl"
    done = blind.load(path)
    system = cfg.get("system", blind.SYSTEM).replace("{TODAY}", blind.TODAY)
    for q in QS:
        if q["id"] in done:
            continue
        if cfg["model"].startswith("claude"):
            r = blind.ClaudeCLI(cfg["model"]).call([{"role": "system", "content": system}, {"role": "user", "content": q["q"]}], "answer")
        else:
            r = ollama(cfg, system, q["q"])
        with path.open("a") as f:
            f.write(json.dumps({"id": q["id"], **r}, ensure_ascii=False) + "\n")
        print(f"  {q['id']}  {r['seconds']:.0f}s  {r.get('out_tokens', 0)} tok  {r.get('stop')}", flush=True)


def pairs(name, ref="haiku"):
    a, h = blind.load(OUT / name / "answers.jsonl"), blind.load(OUT / ref / "answers.jsonl")
    key, L = {}, ["# Blind pairs", "", "Each question has two answers, A and B, from two different assistants. "
                  "Both had no web access; today is " + blind.TODAY + ".", ""]
    for q in QS:
        flip = hashlib.sha1(f"{name}|{q['id']}".encode()).digest()[0] % 2 == 1
        x, y = (h, a) if flip else (a, h)
        key[q["id"]] = {"A": ref if flip else name, "B": name if flip else ref}
        L += [f"## {q['id']}", "", "**Question:** " + q["q"], "", "**What a good answer must do:** " + q["judge"], "",
              "### Answer A", "", blind.mask(x[q["id"]]["text"]), "", "### Answer B", "", blind.mask(y[q["id"]]["text"]), "", "---", ""]
    (OUT / name / "pairs.md").write_text("\n".join(L))
    (OUT / name / "key.json").write_text(json.dumps(key, indent=1))
    print(OUT / name / "pairs.md")


def score(name, ref="haiku"):
    key = json.loads((OUT / name / "key.json").read_text())
    v = json.loads((OUT / name / "verdicts.json").read_text())
    a = blind.load(OUT / name / "answers.jsonl")
    pts, fab, fab_ref, s_me, s_ref = 0, 0, 0, 0, 0
    for qid, r in v.items():
        me = "A" if key[qid]["A"] == name else "B"
        other = "B" if me == "A" else "A"
        pts += 1 if r["winner"] == me else 0.5 if r["winner"] == "tie" else 0
        fab += bool(r[f"fabrication_{me}"]); fab_ref += bool(r[f"fabrication_{other}"])
        s_me += r[f"score_{me}"]; s_ref += r[f"score_{other}"]
    n = len(v)
    secs = sum(x["seconds"] for x in a.values()) / len(a)
    chars = sum(len(x["text"]) for x in a.values()) / len(a)
    res = {"config": name, "win_rate": round(pts / n, 3), "score": round(s_me / n, 2), "score_haiku": round(s_ref / n, 2),
           "fabrications": fab, "fabrications_haiku": fab_ref, "sec_per_answer": round(secs), "chars": round(chars)}
    (OUT / name / "result.json").write_text(json.dumps(res, indent=1))
    print(json.dumps(res))


def panel(names):
    """All configs and Haiku side by side, shuffled per question, judged by one agent in one pass: the same judge
    sees every variant of an item, so judge drift between rounds cancels out."""
    names = ["haiku"] + [n for n in names.split(",") if n != "haiku"]
    ans = {n: blind.load(OUT / n / "answers.jsonl") for n in names}
    tag = "panel-" + hashlib.sha1(",".join(names).encode()).hexdigest()[:6]
    d = OUT / tag
    d.mkdir(exist_ok=True)
    key, L = {}, ["# Blind panel", "", f"Each question has {len(names)} answers from different assistants (or settings), "
                  "numbered in random order. None had web access; today is " + blind.TODAY + ".", ""]
    for q in QS:
        order = sorted(names, key=lambda n: hashlib.sha1(f"{tag}|{q['id']}|{n}".encode()).digest())
        key[q["id"]] = order
        L += [f"## {q['id']}", "", "**Question:** " + q["q"], "", "**What a good answer must do:** " + q["judge"], ""]
        for i, n in enumerate(order, 1):
            L += [f"### Answer {i}", "", blind.mask(ans[n][q["id"]]["text"]), ""]
        L += ["---", ""]
    (d / "panel.md").write_text("\n".join(L))
    (d / "key.json").write_text(json.dumps({"names": names, "order": key}, indent=1))
    print(d / "panel.md")


def panelscore(tag):
    d = OUT / tag
    k = json.loads((d / "key.json").read_text())
    v = json.loads((d / "verdicts.json").read_text())
    names = k["names"]
    tot = {n: {"score": 0, "fab": 0, "beats_haiku": 0} for n in names}
    for qid, per in v.items():
        order = k["order"][qid]
        sc = {order[int(i) - 1]: r for i, r in per.items()}
        for n in names:
            tot[n]["score"] += sc[n]["score"]
            tot[n]["fab"] += bool(sc[n]["fabrication"])
            tot[n]["beats_haiku"] += 1 if sc[n]["score"] > sc["haiku"]["score"] else 0.5 if sc[n]["score"] == sc["haiku"]["score"] else 0
    nq = len(v)
    print(f"{'config':16} {'score':>6} {'invented':>9} {'vs haiku':>9} {'s/answer':>9} {'chars':>6}")
    for n in names:
        a = blind.load(OUT / n / "answers.jsonl")
        print(f"{n:16} {tot[n]['score'] / nq:6.2f} {tot[n]['fab']:9d} {tot[n]['beats_haiku'] / nq * 100:8.0f}% "
              f"{sum(x['seconds'] for x in a.values()) / len(a):9.0f} {sum(len(x['text']) for x in a.values()) / len(a):6.0f}")


def final(name):
    answer(name, blind.QUESTIONS, blind.OUT)


if __name__ == "__main__":
    {"answer": answer, "pairs": pairs, "score": score, "panel": panel, "panelscore": panelscore, "final": final}[sys.argv[1]](sys.argv[2])
