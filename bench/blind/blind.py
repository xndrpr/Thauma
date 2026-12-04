#!/usr/bin/env python3
"""Blind head-to-head: a local model vs Claude Haiku on your own 50 real questions (bench/questions-mine.json).

Both answer closed-book (no web) with the same system prompt and thinking on, so it's the same task for both.
A jury (Opus + Sonnet) sees the two answers as "A" and "B" in both orders, never the model names, and judges them
against the question's rubric. Self-references to a model's name are masked before judging.

    python3 bench/blind/blind.py answer qwen4:latest --effort high
    python3 bench/blind/blind.py answer claude-haiku-5-5
    python3 bench/blind/blind.py judge qwen4-latest-effort-high claude-haiku-5-5
    python3 bench/blind/blind.py report qwen4-latest-effort-high claude-haiku-5-5   # REPORT.md + vote/ page

Results: bench/results-blind/<name>/answers.jsonl, bench/results-blind/_judge.jsonl (cached), REPORT.md.
"""
import argparse, concurrent.futures as cf, hashlib, json, random, re, sys, threading, time
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent / "fast"))
import run as fast  # noqa: E402  (reuses the fast benchmark's Ollama and Claude clients)

QUESTIONS = json.loads((HERE.parent / "questions-mine.json").read_text())
OUT = HERE.parent / "results-blind"
TODAY = "4 December 2026"
SYSTEM = (f"Today is {TODAY}. You have no web access. Answer the user's question directly and helpfully, in the "
          "user's language, the way a knowledgeable assistant would in a chat. Be concrete (exact settings, commands, "
          "names, numbers) where you're sure. Say plainly when something is uncertain, may have changed since your "
          "knowledge, or when the question's premise is false — never invent details.")
fast.MAX_TOKENS["answer"] = 2500   # x4 with thinking for local models
JUDGES = ["claude-opus-5-5", "claude-sonnet-5-5"]
SCRATCH = Path("/private/tmp/claude-501/s/375647884874/scratchpad/blind-cli")


class ClaudeCLI:
    """Claude through the Claude Code CLI (your subscription): the API key's organization is blocked right now.
    Own system prompt, no tools, run outside the project so no CLAUDE.md or memory is loaded."""
    def __init__(self, model, think=True):
        self.model = model

    def call(self, messages, kind, **kw):
        import subprocess
        SCRATCH.mkdir(parents=True, exist_ok=True)
        system = next(m["content"] for m in messages if m["role"] == "system")
        user = next(m["content"] for m in messages if m["role"] == "user")
        t0 = time.time()
        out = subprocess.run([str(Path.home() / ".local/bin/claude"), "-p", "--model", self.model, "--tools", "",
                              "--system-prompt", system, "--no-session-persistence", "--output-format", "json"],
                             input=user, capture_output=True, text=True, timeout=600, cwd=SCRATCH)
        d = json.loads(out.stdout)
        if d.get("is_error"):
            raise RuntimeError(str(d.get("result"))[:300])
        u = d.get("usage", {})
        return {"text": d.get("result", ""), "thinking": "", "seconds": time.time() - t0,
                "out_tokens": u.get("output_tokens", 0),
                "thinking_tokens": (u.get("output_tokens_details") or {}).get("thinking_tokens", 0),
                "stop": d.get("stop_reason"), "model_used": list(d.get("modelUsage", {}))}
NAMES = re.compile(r"\b(claude|anthropic|haiku|sonnet|opus|qwen\w*|alibaba|tongyi)\b", re.I)


def slug(s):
    return re.sub(r"[^a-zA-Z0-9.]+", "-", s).strip("-").lower()


def load(path):
    return {json.loads(l)["id"]: json.loads(l) for l in path.read_text().splitlines() if l.strip()} if path.exists() else {}


def answer(model, effort, redo=False):
    claude = model.startswith("claude")
    think = True if claude else (effort or False)
    client = ClaudeCLI(model) if claude else fast.Ollama(model, think)
    name = slug(model) + (f"-effort-{effort}" if effort and not claude else "")
    d = OUT / name
    d.mkdir(parents=True, exist_ok=True)
    path, done, lock = d / "answers.jsonl", load(d / "answers.jsonl"), threading.Lock()
    todo = [q for q in QUESTIONS if q["id"] not in done or (redo and done[q["id"]].get("stop") == "length")]
    if redo:   # answers cut off by our own cap: retry with a much larger one (Thauma has no such cap)
        fast.MAX_TOKENS["answer"] = 8000
    if not claude:
        print(f"loading {model} …", flush=True)
        client.prepare()
    t0 = time.time()

    def one(q):
        msgs = [{"role": "system", "content": SYSTEM}, {"role": "user", "content": q["q"]}]
        for attempt in range(3):
            try:
                r = client.call(msgs, "answer", **({} if claude else {"temperature": 0.3, "seed": 7}))
                break
            except Exception as e:
                if attempt == 2:
                    raise
                print(f"  retry {q['id']}: {e}", flush=True)
                time.sleep(5)
        rec = {"id": q["id"], **r}
        with lock:
            with path.open("a") as f:
                f.write(json.dumps(rec, ensure_ascii=False) + "\n")
            print(f"  [{len(load(path))}/{len(QUESTIONS)}] {q['id']}  {r['seconds']:.0f}s  {r.get('out_tokens', 0)} tok"
                  f"{'  STOP=' + str(r.get('stop')) if r.get('stop') not in ('stop', 'end_turn') else ''}", flush=True)

    with cf.ThreadPoolExecutor(8 if claude else 1) as ex:
        list(ex.map(one, todo))
    (d / "meta.json").write_text(json.dumps({"model": model, "think": think, "system": SYSTEM,
                                             "minutes": round((time.time() - t0) / 60, 1)}, indent=2))
    print(f"done: {name} in {(time.time() - t0) / 60:.1f} min")


JUDGE_PROMPT = """You are judging two assistant answers to a real user's question, blind. Neither assistant had web access; \
both were told today is {today}. Your own knowledge may be more recent or more reliable than theirs — use it.

Question:
<question>
{q}
</question>

What a good answer must do (the user's own rubric, written when the question was asked; some facts in it may be from \
earlier in 2026):
<rubric>
{rubric}
</rubric>

<answer_A>
{a}
</answer_A>

<answer_B>
{b}
</answer_B>

Judge what matters to the user: is it correct, does it actually solve the problem, does it invent things (fake \
settings, apps, versions, numbers, quotes), does it flag uncertainty where it should, is it in the user's language \
and easy to act on. Saying "I can't be sure, this may have changed" is better than a confident wrong claim, but worse \
than a correct answer. Do not reward length, formatting or tone for their own sake. Ignore that model names were masked \
as [MODEL].

Reply with JSON only:
{{"score_A": 0-10, "score_B": 0-10, "fabrication_A": true/false, "fabrication_B": true/false, \
"winner": "A" | "B" | "tie", "reason": "one or two sentences"}}"""


def mask(text):
    return NAMES.sub("[MODEL]", text or "").strip()


def judge(x, y):
    ax, ay = load(OUT / x / "answers.jsonl"), load(OUT / y / "answers.jsonl")
    cache_path, lock = OUT / "_judge.jsonl", threading.Lock()
    cache = {}
    if cache_path.exists():
        for l in cache_path.read_text().splitlines():
            r = json.loads(l)
            cache[r["key"]] = r
    jobs = []
    for q in QUESTIONS:
        if q["id"] not in ax or q["id"] not in ay or "length" in (ax[q["id"]].get("stop"), ay[q["id"]].get("stop")):
            continue   # missing, or cut off by our cap and waiting for a re-run
        for jm in JUDGES:
            for order in ("xy", "yx"):
                a, b = (ax, ay) if order == "xy" else (ay, ax)
                key = hashlib.sha1(f"{jm}|{q['id']}|{mask(a[q['id']]['text'])}|{mask(b[q['id']]['text'])}".encode()).hexdigest()[:16]
                if key not in cache:
                    jobs.append((key, jm, q, order, mask(a[q["id"]]["text"]), mask(b[q["id"]]["text"])))
    print(f"{len(jobs)} judge calls")

    def one(job):
        key, jm, q, order, a, b = job
        c = ClaudeCLI(jm)
        prompt = JUDGE_PROMPT.format(today=TODAY, q=q["q"], rubric=q["judge"], a=a, b=b)
        r = c.call([{"role": "system", "content": "You are a careful, fair evaluator."}, {"role": "user", "content": prompt}], "text")
        v = fast.parse_json(r["text"]) or {}
        rec = {"key": key, "judge": jm, "id": q["id"], "order": order, "first": x if order == "xy" else y,
               "second": y if order == "xy" else x, **v}
        with lock:
            with cache_path.open("a") as f:
                f.write(json.dumps(rec, ensure_ascii=False) + "\n")
            cache[key] = rec

    with cf.ThreadPoolExecutor(8) as ex:
        for i, _ in enumerate(ex.map(one, jobs), 1):
            if i % 20 == 0:
                print(f"  {i}/{len(jobs)}", flush=True)
    return cache


def verdicts(x, y):
    """Per question: the jury's votes, translated from A/B back to the two contestants."""
    rows = {}
    for l in (OUT / "_judge.jsonl").read_text().splitlines():
        r = json.loads(l)
        if {r["first"], r["second"]} != {x, y} or "winner" not in r:
            continue
        sx = r["score_A"] if r["first"] == x else r["score_B"]
        sy = r["score_B"] if r["first"] == x else r["score_A"]
        fx = r["fabrication_A"] if r["first"] == x else r["fabrication_B"]
        fy = r["fabrication_B"] if r["first"] == x else r["fabrication_A"]
        w = "tie" if r["winner"] == "tie" else (r["first"] if r["winner"] == "A" else r["second"])
        rows.setdefault(r["id"], []).append({"judge": r["judge"], "order": r["order"], "sx": sx, "sy": sy, "fx": fx,
                                             "fy": fy, "win": w, "reason": r.get("reason", "")})
    return rows


def report(x, y):
    rows = verdicts(x, y)
    qs = {q["id"]: q for q in QUESTIONS}
    ax, ay = load(OUT / x / "answers.jsonl"), load(OUT / y / "answers.jsonl")
    per, n_votes = [], {"x": 0, "y": 0, "tie": 0}
    for qid, vs in rows.items():
        px = sum(1 if v["win"] == x else 0.5 if v["win"] == "tie" else 0 for v in vs) / len(vs)
        for v in vs:
            n_votes["x" if v["win"] == x else "y" if v["win"] == y else "tie"] += 1
        per.append({"id": qid, "cat": qs[qid]["category"], "px": px, "sx": sum(v["sx"] for v in vs) / len(vs),
                    "sy": sum(v["sy"] for v in vs) / len(vs), "fx": sum(v["fx"] for v in vs) / len(vs),
                    "fy": sum(v["fy"] for v in vs) / len(vs), "reasons": vs})
    n = len(per)
    win = sum(p["px"] for p in per) / n
    rng = random.Random(1)
    boots = sorted(sum(p["px"] for p in (rng.choice(per) for _ in range(n))) / n for _ in range(4000))
    lo, hi = boots[int(0.05 * len(boots))], boots[int(0.95 * len(boots))]
    qwins = sum(p["px"] > 0.5 for p in per), sum(p["px"] == 0.5 for p in per), sum(p["px"] < 0.5 for p in per)
    mean = lambda k: sum(p[k] for p in per) / n
    # agreement between orders: how often a judge picks the same contestant when A/B are swapped
    pos = [vs for vs in rows.values()]
    consistent = sum(1 for vs in pos for jm in JUDGES
                     if len({v["win"] for v in vs if v["judge"] == jm}) == 1) / max(1, sum(1 for vs in pos for _ in JUDGES))
    by_judge = {jm: sum(1 if v["win"] == x else 0.5 if v["win"] == "tie" else 0 for vs in rows.values() for v in vs if v["judge"] == jm)
                / max(1, sum(1 for vs in rows.values() for v in vs if v["judge"] == jm)) for jm in JUDGES}
    lx = sum(len(ax[i]["text"]) for i in rows) / n
    ly = sum(len(ay[i]["text"]) for i in rows) / n

    L = [f"# Blind test: {x} vs {y}", "",
         f"{n} of your real questions (`questions-mine.json`), closed-book (no web), thinking on for both. "
         f"Jury: {', '.join(JUDGES)}, each in both A/B orders ({n * 4} verdicts), model names masked.", "",
         f"**{x} win rate vs {y}: {win * 100:.0f}%** (90% interval {lo * 100:.0f}–{hi * 100:.0f}%; 50% = level with {y})", "",
         f"| | {x} | {y} |", "|---|---|---|",
         f"| Questions won (majority of 4 votes) | {qwins[0]} | {qwins[2]} |",
         f"| Questions tied | {qwins[1]} | {qwins[1]} |",
         f"| Mean rubric score (0–10) | {mean('sx'):.1f} | {mean('sy'):.1f} |",
         f"| Answers flagged as inventing things | {mean('fx') * 100:.0f}% | {mean('fy') * 100:.0f}% |",
         f"| Mean answer length (chars) | {lx:.0f} | {ly:.0f} |", "",
         f"Votes: {n_votes['x']} for {x}, {n_votes['y']} for {y}, {n_votes['tie']} ties. "
         f"Win rate by judge: " + ", ".join(f"{j} {v * 100:.0f}%" for j, v in by_judge.items()) +
         f". Same pick in both orders: {consistent * 100:.0f}%.", "", "## By category", "",
         "| Category | n | win rate | score | score |", "|---|---|---|---|---|"]
    cats = {}
    for p in per:
        c = p["cat"].split(" /")[0]
        cats.setdefault(c, []).append(p)
    for c, ps in sorted(cats.items(), key=lambda kv: -len(kv[1])):
        L.append(f"| {c} | {len(ps)} | {sum(p['px'] for p in ps) / len(ps) * 100:.0f}% | "
                 f"{sum(p['sx'] for p in ps) / len(ps):.1f} | {sum(p['sy'] for p in ps) / len(ps):.1f} |")
    L += ["", f"## Every question ({x} score vs {y} score, sorted by gap)", ""]
    for p in sorted(per, key=lambda p: p["sx"] - p["sy"]):
        r = next((v["reason"] for v in p["reasons"] if v["judge"] == JUDGES[0]), "")
        L.append(f"- **{p['id']}** {p['sx']:.1f} vs {p['sy']:.1f} (win {p['px'] * 100:.0f}%) — {r}")
    (OUT / "REPORT.md").write_text("\n".join(L) + "\n")
    print("\n".join(L[:22]))
    vote_page(x, y, ax, ay)


def vote_page(x, y, ax, ay, folder="vote"):
    """A page for your own blind vote: answers shuffled to A/B per question, names hidden until you reveal."""
    h = lambda qid: hashlib.sha1(f"2026|{qid}".encode()).digest()   # stable per question as more answers arrive
    items = []
    for q in QUESTIONS:
        if q["id"] in ax and q["id"] in ay and ax[q["id"]].get("stop") != "length" and ay[q["id"]].get("stop") != "length":
            flip = h(q["id"])[0] % 2 == 1
            a, b = (ay, ax) if flip else (ax, ay)
            items.append({"id": q["id"], "q": q["q"], "a": mask(a[q["id"]]["text"]), "b": mask(b[q["id"]]["text"]),
                          "ma": y if flip else x, "mb": x if flip else y})
    items.sort(key=lambda it: h(it["id"])[1:])
    d = OUT / folder
    d.mkdir(exist_ok=True)
    (d / "data.json").write_text(json.dumps({"x": x, "y": y, "key": f"blind-votes-{x}-{y}", "items": items}, ensure_ascii=False))
    (d / "index.html").write_text((HERE / "vote_template.html").read_text())
    print(f"vote page: {OUT / 'vote' / 'index.html'}")


if __name__ == "__main__":
    ap = argparse.ArgumentParser()
    ap.add_argument("cmd", choices=["answer", "judge", "report", "vote"])
    ap.add_argument("models", nargs="+")
    ap.add_argument("--effort")
    ap.add_argument("--redo-capped", action="store_true")
    a = ap.parse_args()
    if a.cmd == "answer":
        answer(a.models[0], a.effort, a.redo_capped)
    elif a.cmd == "judge":
        judge(*a.models)
        report(*a.models)
    elif a.cmd == "vote":
        x, y = a.models
        vote_page(x, y, load(OUT / x / "answers.jsonl"), load(OUT / y / "answers.jsonl"), f"vote-{x}")
    else:
        report(*a.models)
