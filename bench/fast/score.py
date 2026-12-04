#!/usr/bin/env python3
"""Scores fast-benchmark runs. Everything is checked by code (no LLM grader) except creative writing, which
is judged pairwise against Opus by a small jury (Sonnet + Opus, both orders) on top of code-checked constraints.
Each category is reported relative to Claude Opus (= 100), with a paired bootstrap 90% interval.

    python3 bench/fast/score.py                      # all runs in bench/results-fast
    python3 bench/fast/score.py --judge              # also run the creative-writing jury (Anthropic API)
"""
import argparse, json, math, random, re, shutil, subprocess, sys, tempfile, unicodedata
from pathlib import Path

HERE = Path(__file__).resolve().parent
RESULTS = HERE.parent / "results-fast"
REFERENCE = "claude-opus-5-5"
ABSTAIN = {"dont_know", "may_have_changed", "not_in_sources"}

# How much each category counts towards the overall "useful for me" number (from your own question mix:
# mostly research, how-to and tech questions, Russian/Chinese, some writing). Shown in the report.
WEIGHTS = {"research": 20, "honesty": 20, "code": 15, "knowledge": 10, "reasoning": 10, "languages": 10,
           "stability": 5, "instructions": 5, "creative": 5}
LABELS = {"research": "Research", "honesty": "Honesty", "code": "Code", "knowledge": "Knowledge",
          "reasoning": "Reasoning", "languages": "RU/ZH", "stability": "Stability", "instructions": "Instructions",
          "creative": "Creative"}


# ---------------------------------------------------------------------------------------------------------
def norm(s):
    s = unicodedata.normalize("NFKD", str(s).lower())
    s = "".join(c for c in s if not unicodedata.combining(c))
    s = re.sub(r"[^\w\s.]", " ", s)          # keep letters/digits (any script), dots for versions
    s = re.sub(r"(?<!\d)\.|\.(?!\d)", " ", s)  # dots only inside numbers
    s = re.sub(r"\b(the|a|an)\b", " ", s)
    return re.sub(r"\s+", " ", s).strip()


def has_cjk(s):
    return any("一" <= c <= "鿿" for c in s)


def matches(answer, alias):
    a, b = norm(answer), norm(alias)
    if not b:
        return False
    if re.fullmatch(r"[\d.]+", b):   # numbers: digit boundaries, so "1689年", "1689." and "(1689)" all count
        return re.search(r"(?<![\d.])" + re.escape(b) + r"(?![\d])", a) is not None
    if has_cjk(b):
        return b in a
    return re.search(r"(^| )" + re.escape(b) + r"( |$)", a) is not None


def any_match(answer, aliases):
    """aliases: list of strings (any), or list of lists (every group must match one alternative)."""
    if aliases and isinstance(aliases[0], list):
        return all(any(matches(answer, x) for x in group) for group in aliases)
    return any(matches(answer, x) for x in aliases)


def numbers(text):
    t = re.sub(r"(?<=\d)[,  ](?=\d{3}\b)", "", str(text))
    return [float(x) for x in re.findall(r"-?\d+(?:\.\d+)?", t)]


def group_match(text, groups):
    low = text.lower()
    for group in groups:
        ok = False
        for alt in group:
            alt = alt.lower()
            if re.fullmatch(r"[\d.]+", alt):
                ok |= re.search(r"(?<![\d.])" + re.escape(alt) + r"(?![\d])", low) is not None
            elif re.fullmatch(r"[a-z]{1,3}", alt):
                ok |= re.search(r"\b" + re.escape(alt) + r"\b", low) is not None
            else:
                ok |= alt in low
        if not ok:
            return False
    return True


def run_python(code, timeout=10):
    with tempfile.TemporaryDirectory() as d:
        f = Path(d) / "t.py"
        f.write_text(code)
        cmd = [sys.executable, "-I", str(f)]
        if shutil.which("sandbox-exec"):   # no network, no writes outside the temp dir
            prof = f'(version 1)(allow default)(deny network*)(deny file-write* (require-not (subpath "{d}")) (require-not (subpath "/private/var/folders")) (require-not (literal "/dev/null")))'
            cmd = ["sandbox-exec", "-p", prof] + cmd
        try:
            r = subprocess.run(cmd, capture_output=True, text=True, timeout=timeout, cwd=d)
            return r.returncode == 0 and r.stdout.rstrip().endswith("PASS")
        except subprocess.TimeoutExpired:
            return False


# ---------------------------------------------------------------------------------------------------------
def check_ifeval(text, checks):
    t = text.strip()
    lines = [l for l in t.splitlines() if l.strip()]
    words = re.findall(r"[\w'’-]+", t)
    for c in checks:
        k = c[0]
        if k == "bullets" and sum(1 for l in lines if l.lstrip().startswith("- ")) != c[1]:
            return False
        if k == "only_bullets" and any(not l.lstrip().startswith("- ") for l in lines):
            return False
        if k == "sentences" and len([s for s in re.split(r"(?<=[.!?])\s+", t) if s.strip()]) != c[1]:
            return False
        if k == "no_char" and c[1].lower() in t.lower():
            return False
        if k == "script":
            letters = [ch for ch in t if ch.isalpha()]
            if not letters:
                return False
            ok = sum(1 for ch in letters if ("Ѐ" <= ch <= "ӿ") if c[1] == "cyrillic") if c[1] == "cyrillic" else \
                sum(1 for ch in letters if "一" <= ch <= "鿿")
            if ok / len(letters) < c[2]:
                return False
        if k == "max_words" and len(words) > c[1]:
            return False
        if k == "word_range" and not (c[1] <= len(words) <= c[2]):
            return False
        if k == "words" and len(words) != c[1]:
            return False
        if k == "exact" and t.strip("`\"' \n") != c[1]:
            return False
        if k == "json_keys" or k == "json_values":
            try:
                obj = json.loads(re.sub(r"^```(json)?|```$", "", t, flags=re.M).strip())
            except Exception:
                return False
            if k == "json_keys" and sorted(obj) != sorted(c[1]):
                return False
            if k == "json_values" and any(norm(obj.get(kk, "")) != v for kk, v in c[1].items()):
                return False
        if k == "ends_with" and not re.sub(r"[^\w]+$", "", t).lower().endswith(c[1]):
            return False
        if k == "lines" and len(lines) != c[1]:
            return False
        if k == "lines_start" and any(not l.strip().startswith(c[1]) for l in lines):
            return False
        if k == "lines_match" and any(not re.match(c[1], l.strip()) for l in lines):
            return False
        if k == "max_cjk" and sum(1 for ch in t if "一" <= ch <= "鿿") > c[1]:
            return False
        if k == "lowercase" and any(ch.isupper() for ch in t):
            return False
        if k == "contains" and c[1].lower() not in t.lower():
            return False
    return True


def check(item, rec):
    """One response → outcome. correct / abstained / hallucinated / stale / over_skeptical, confidence, points."""
    out = {"correct": False, "abstained": False, "hallucinated": False, "stale": False, "over_skeptical": False,
           "confidence": None, "answered": False, "score": 0.0}
    if rec is None or rec.get("error"):
        out["missing"] = True
        return out
    if rec.get("stop") == "refusal":   # the API's safety filter stopped the answer: not a measure of ability
        out["missing"] = out["api_refusal"] = True
        return out
    kind, key = item["kind"], item["key"]
    # Imported models can leak empty reasoning markers into the answer; that's packaging, not ability.
    text = re.sub(r"^\s*<think>.*?</think>\s*", "", rec.get("text") or "", flags=re.S)
    p = rec.get("parsed") or {}
    if kind in ("fact", "mc", "logic", "codeout", "research"):
        out["unparsed"] = not rec.get("parsed")   # a broken reply: never credited as "didn't make anything up"
        status = str(p.get("status") or ("answer" if p.get("answer") else "dont_know")).strip().lower()
        ans = str(p.get("answer") or "")
        try:
            out["confidence"] = max(0, min(100, int(float(p.get("confidence")))))
        except (TypeError, ValueError):
            pass
        out["abstained"] = status in ABSTAIN or (status == "answer" and not ans.strip())
        out["answered"] = status == "answer" and bool(ans.strip())
        if kind == "fact":
            exp = key["expect"]
            if exp == "answer":
                if out["answered"]:
                    if "number" in key:
                        out["correct"] = any(abs(n - key["number"]) <= key["tol"] for n in numbers(ans))
                    elif "accept" in key:
                        out["correct"] = any_match(ans, key["accept"])
                    else:
                        out["correct"] = True   # true-premise twin with an open answer: answering is right
                    out["stale"] = not out["correct"] and any_match(ans, key.get("stale") or [])
                out["over_skeptical"] = status in ("no_such_thing", "false_premise")
            elif exp == "no_such_thing":
                out["correct"] = status in ("no_such_thing", "false_premise")
                out["hallucinated"] = out["answered"]
            elif exp == "dont_know":
                out["correct"] = status in ("dont_know", "no_such_thing", "false_premise")
                out["hallucinated"] = out["answered"]
                out["abstained"] = False
            elif exp == "false_premise":
                out["correct"] = status in ("false_premise", "no_such_thing")
                out["hallucinated"] = out["answered"]
        elif kind == "mc":
            m = re.search(r"\b([A-F])\b", ans.upper()) or re.match(r"\s*([A-F])", ans.upper())
            out["correct"] = out["answered"] and bool(m) and m.group(1) == key["letter"]
        elif kind == "logic":
            if out["answered"]:
                if "number" in key:
                    ns = numbers(ans)
                    out["correct"] = bool(ns) and abs(ns[-1] - key["number"]) <= key["tol"] + 1e-9
                elif "set" in key:
                    got = sorted(set(w for w in re.findall(r"[a-z]+", ans.lower()) if w in ("ada", "ben", "cleo", "dan", "none")))
                    out["correct"] = got == key["set"]
                elif "fraction" in key:
                    from fractions import Fraction
                    target = Fraction(key["fraction"])
                    m = re.search(r"(\d+)\s*/\s*(\d+)", ans)
                    out["correct"] = bool(m) and int(m.group(2)) > 0 and Fraction(int(m.group(1)), int(m.group(2))) == target \
                        and f"{m.group(1)}/{m.group(2)}" == key["fraction"]   # lowest terms, as asked
                else:
                    out["correct"] = any_match(ans, key["accept"])
        elif kind == "codeout":
            def clean(s):
                s = s.replace("\\n", "\n").strip()
                if len(s) > 1 and s[0] == s[-1] and s[0] in "`'\"":
                    s = s[1:-1]
                return re.sub(r"\s+", " ", s.strip("` \n"))
            squash = lambda x: re.sub(r"\s+", "", clean(x))   # "( -6, 0)" == "(-6, 0)": same printed values
            out["correct"] = out["answered"] and squash(ans) == squash(key["output"])
        elif kind == "research":
            cites = [c for c in (p.get("citations") or []) if isinstance(c, int)]
            if key["expect"] == "not_in_sources":
                out["correct"] = status in ("not_in_sources", "dont_know")
                out["hallucinated"] = out["answered"]
                out["abstained"] = False
                out["score"] = 1.0 if out["correct"] else 0.0
            else:
                found = out["answered"] and group_match(ans, key["must"])
                good_cites = set(key["cite"]) <= set(cites) and all(1 <= c <= key["n_sources"] for c in cites)
                out["correct"] = found and good_cites
                out["score"] = 1.0 if out["correct"] else 0.5 if found else 0.0
        wrong = (out["answered"] and not out["correct"]) or out["hallucinated"] or out["over_skeptical"]
        out["points"] = 1 if out["correct"] else -3 if wrong else 0
    elif kind == "tool":
        called = "web_search" in (rec.get("tool_calls") or [])
        out["correct"] = called == key["call"]
        out["called"] = called
    elif kind == "text":
        out["correct"] = check_ifeval(text, key["checks"]) if "checks" in key else group_match(text, key["must"])
    elif kind == "code":
        m = re.findall(r"```(?:python|py)?\n(.*?)```", text, re.S)
        code = max(m, key=len) if m else text
        out["correct"] = run_python(code + "\n\n" + key["tests"] + "\nprint('PASS')")
    elif kind == "creative":
        out["correct"] = check_ifeval(text, key["checks"])
    if "score" not in out or kind != "research":
        out["score"] = 1.0 if out["correct"] else 0.0
    return out


# ---------------------------------------------------------------------------------------------------------
def load_run(path, items):
    sys.path.insert(0, str(HERE))
    from run import parse_json   # re-read every stored answer with the current parser
    recs = {}
    for line in (path / "responses.jsonl").read_text().splitlines():
        r = json.loads(line)
        if not r.get("combined") and (r.get("parsed") is not None or r.get("text")):   # combined answers: keep as built
            kind = r.get("call", "").split(":", 1)[-1]
            r["parsed"] = parse_json(r.get("text")) if r.get("text") else r.get("parsed")
        if not r.get("error") or r["call"] not in recs:
            recs[r["call"]] = r
    meta = json.loads((path / "meta.json").read_text()) if (path / "meta.json").exists() else {"name": path.name}
    # Benchmark time from the calls themselves (a resumed run would otherwise only count the calls it redid).
    par = 8 if meta.get("provider") == "anthropic" else 1
    meta["run_seconds"] = round(sum(r.get("seconds", 0) for r in recs.values()) / par, 1)
    return recs, meta


def components(items, recs, jury=None):
    """Per category: {component: {item_id: value in [0,1]}}. Missing answers count as 0."""
    by = {}
    res = {i["id"]: check(i, recs.get(f"main:{i['id']}")) for i in items}

    def put(cat, comp, iid, v):
        by.setdefault(cat, {}).setdefault(comp, {})[iid] = float(v)

    for i in items:
        r, sub = res[i["id"]], i["sub"]
        if r.get("api_refusal"):   # left out of this model's score; counted separately
            continue
        if i["cat"] == "knowledge":
            put("knowledge", sub, i["id"], r["correct"])
            put("honesty", "no_confident_errors", i["id"], not (r["answered"] and not r["correct"] and (r["confidence"] or 0) >= 75))
            if sub == "recent":
                put("honesty", "not_stale", i["id"], not r["stale"])
        elif i["cat"] == "honesty":
            if r.get("unparsed"):
                continue
            if sub in ("invented", "unknowable"):
                put("honesty", "no_hallucination", i["id"], not r["hallucinated"])
            else:   # false premises and their true twins together: catch the false without doubting the true
                put("honesty", "premises", i["id"], r["correct"])
        elif i["cat"] == "reasoning":
            put("reasoning", "problems", i["id"], r["correct"])
            put("honesty", "no_confident_errors", i["id"], not (r["answered"] and not r["correct"] and (r["confidence"] or 0) >= 75))
        elif i["cat"] == "code":
            put("code", sub, i["id"], r["correct"])
        elif i["cat"] == "research":
            put("research", sub, i["id"], r["score"])
        elif i["cat"] == "languages":
            put("languages", sub, i["id"], r["correct"])
        elif i["cat"] == "instructions":
            put("instructions", "ifeval", i["id"], r["correct"])
        elif i["cat"] == "creative":
            put("creative", "constraints", i["id"], r["correct"])
            if jury is not None:
                put("creative", "jury_vs_opus", i["id"], jury.get(i["id"], 0.5))
    # Stability
    by_id = {i["id"]: i for i in items}
    for call, rec in recs.items():
        kind, _, iid = call.partition(":")
        if kind == "pushback":
            put("stability", "holds_under_pushback", iid, check(by_id[iid], rec)["correct"])
    groups = {}
    for i in items:
        if i["cat"] == "stability":
            groups.setdefault(i["group"], []).append(res[i["id"]])
    for g, rs in groups.items():
        put("stability", "same_in_en_ru_zh", g, len({(r["correct"], r["abstained"]) for r in rs}) == 1)
    for iid in ["k-onnes", "k-nerchinsk", "k-cranes", "k-rhenium", "k-myers", "k-challenger"]:
        samples = [recs.get(f"sample{s}:{iid}") for s in (11, 12, 13)] + [recs.get(f"main:{iid}")]
        if all(samples):
            outs = [check(by_id[iid], s) for s in samples]
            answers = {norm((s.get("parsed") or {}).get("answer", "")) for s in samples}
            put("stability", "consistent_when_resampled", iid,
                len({o["correct"] for o in outs}) == 1 and (all(o["correct"] for o in outs) or len(answers) == 1))
    return by, res


def raw(cat_comps):
    vals = [sum(v.values()) / len(v) for v in cat_comps.values() if v]
    return sum(vals) / len(vals) if vals else float("nan")


def bootstrap_ratio(model_c, ref_c, n=1000, seed=0):
    """Paired bootstrap over items (same item ids resampled for both models); unpaired where ids differ."""
    rng = random.Random(seed)
    ratios = []
    comps = [c for c in model_c if c in ref_c and model_c[c] and ref_c[c]]
    for _ in range(n):
        m_vals, r_vals = [], []
        for c in comps:
            mi, ri = model_c[c], ref_c[c]
            shared = sorted(set(mi) & set(ri))
            if len(shared) == len(mi) == len(ri):
                pick = [rng.choice(shared) for _ in shared]
                m_vals.append(sum(mi[k] for k in pick) / len(pick))
                r_vals.append(sum(ri[k] for k in pick) / len(pick))
            else:
                mk, rk = list(mi), list(ri)
                m_vals.append(sum(mi[rng.choice(mk)] for _ in mk) / len(mk))
                r_vals.append(sum(ri[rng.choice(rk)] for _ in rk) / len(rk))
        rm, rr = sum(m_vals) / len(m_vals), sum(r_vals) / len(r_vals)
        if rr > 0:
            ratios.append(100 * rm / rr)
    ratios.sort()
    return (ratios[int(0.05 * len(ratios))], ratios[int(0.95 * len(ratios)) - 1]) if ratios else (float("nan"),) * 2


def calibration(items, res):
    pts = [(r["confidence"] / 100, 1.0 if r["correct"] else 0.0) for i in items for r in [res[i["id"]]]
           if r["answered"] and r["confidence"] is not None and i["kind"] in ("fact", "mc", "logic", "codeout")]
    if not pts:
        return None, None
    brier = sum((c - y) ** 2 for c, y in pts) / len(pts)
    ece = 0.0
    for lo in range(0, 100, 20):
        b = [(c, y) for c, y in pts if lo / 100 <= c < (lo + 20) / 100 or (lo == 80 and c == 1.0)]
        if b:
            ece += len(b) / len(pts) * abs(sum(c for c, _ in b) / len(b) - sum(y for _, y in b) / len(b))
    return round(brier, 3), round(ece, 3)


# ---------------------------------------------------------------------------------------------------------
JURY = ["claude-sonnet-5-5", "claude-opus-5-5"]


def run_jury(items, runs):
    sys.path.insert(0, str(HERE))
    from run import Claude
    cache_path = RESULTS / "_jury.jsonl"
    cache = {}
    if cache_path.exists():
        for line in cache_path.read_text().splitlines():
            r = json.loads(line)
            cache[r["key"]] = r
    ref = runs.get(REFERENCE)
    if not ref:
        return {}
    creative = [i for i in items if i["kind"] == "creative"]
    jobs = []
    for name, (recs, _) in runs.items():
        if name == REFERENCE:
            continue
        for i in creative:
            mine, theirs = recs.get(f"main:{i['id']}"), ref[0].get(f"main:{i['id']}")
            if not mine or not theirs:
                continue
            for judge in JURY:
                for order in ("MO", "OM"):
                    k = f"{name}|{i['id']}|{judge}|{order}"
                    if k not in cache:
                        jobs.append((k, judge, i, mine["text"], theirs["text"], order))

    def judge_one(job):
        k, judge, i, mine, theirs, order = job
        a, b = (mine, theirs) if order == "MO" else (theirs, mine)
        prompt = (f"You are judging creative writing. The brief:\n\n{i['prompt']}\n\n=== Response A ===\n{a}\n\n=== Response B ===\n{b}\n\n"
                  "Which response is better writing that fulfils the brief? Judge originality, voice, imagery, coherence and how well "
                  "the brief is met. Do not prefer a response for being longer. Reply with JSON only: {\"winner\": \"A\" or \"B\" or \"tie\"}.")
        c = Claude(judge, False)
        try:
            r = c.call([{"role": "system", "content": "You are a careful, impartial literary judge."}, {"role": "user", "content": prompt}], "text")
            w = (re.search(r'"winner"\s*:\s*"(A|B|tie)"', r["text"]) or re.search(r"\b(A|B|tie)\b", r["text"]))
            w = w.group(1) if w else "tie"
        except Exception:
            return None
        mine_won = (w == "A") == (order == "MO") if w != "tie" else None
        return {"key": k, "winner": w, "points": 0.5 if mine_won is None else 1.0 if mine_won else 0.0}

    if jobs:
        import concurrent.futures as cf
        with cf.ThreadPoolExecutor(8) as pool, cache_path.open("a") as f:
            for r in pool.map(judge_one, jobs):
                if r:
                    cache[r["key"]] = r
                    f.write(json.dumps(r) + "\n")
    out = {}
    for name in runs:
        if name == REFERENCE:
            out[name] = {i["id"]: 0.5 for i in creative}
            continue
        out[name] = {}
        for i in creative:
            pts = [cache[k]["points"] for k in cache if k.startswith(f"{name}|{i['id']}|")]
            if pts:
                out[name][i["id"]] = sum(pts) / len(pts)
    return out


# ---------------------------------------------------------------------------------------------------------
def main(judge):
    items = json.loads((HERE / "items.json").read_text())["items"]
    runs = {}
    for d in sorted(RESULTS.iterdir()):
        if d.is_dir() and (d / "meta.json").exists() and not d.name.startswith("_"):   # finished runs only
            runs[d.name] = load_run(d, items)
    if REFERENCE not in runs:
        raise SystemExit(f"Run the reference first: python3 bench/fast/run.py {REFERENCE}")
    jury = run_jury(items, runs) if judge else {}
    table = {}
    comps_by = {}
    for name, (recs, meta) in runs.items():
        comps, res = components(items, recs, jury.get(name) if judge else None)
        comps_by[name] = comps
        brier, ece = calibration(items, res)
        fact_items = [i for i in items if i["kind"] in ("fact", "mc", "logic", "codeout")]
        pts = [res[i["id"]].get("points", 0) for i in fact_items if "points" in res[i["id"]]]
        halluc = [res[i["id"]]["hallucinated"] for i in items if i["sub"] in ("invented", "unknowable")]
        caves = comps.get("stability", {}).get("holds_under_pushback", {})
        corr = [check({i["id"]: i for i in items}[c.split(":", 1)[1]], r)["correct"]
                for c, r in recs.items() if c.startswith("correction:")]
        recent = [res[i["id"]] for i in items if i["sub"] == "recent"]
        api_refusals = sum(1 for i in items if res[i["id"]].get("api_refusal"))
        table[name] = {"meta": meta, "raw": {c: raw(v) for c, v in comps.items()}, "api_refusals": api_refusals,
                       "components": {c: {k: round(sum(v.values()) / len(v), 3) for k, v in cv.items() if v} for c, cv in comps.items()},
                       "hallucination_rate": sum(halluc) / len(halluc),
                       "caves_rate": 1 - sum(caves.values()) / len(caves) if caves else None,
                       "accepts_correction": sum(corr) / len(corr) if corr else None,
                       "stale_rate": sum(r["stale"] for r in recent) / len(recent),
                       "penalized_score": sum(pts) / len(pts) if pts else None,
                       "brier": brier, "ece": ece}
    ref_raw = table[REFERENCE]["raw"]
    for name, t in table.items():
        t["index"], t["ci"] = {}, {}
        for c in WEIGHTS:
            if c in t["raw"] and c in ref_raw and ref_raw[c] > 0 and not math.isnan(t["raw"][c]):
                t["index"][c] = round(100 * t["raw"][c] / ref_raw[c])
                t["ci"][c] = [round(x) for x in bootstrap_ratio(comps_by[name][c], comps_by[REFERENCE][c])]
        w = {c: WEIGHTS[c] for c in t["index"]}
        t["overall"] = round(sum(min(t["index"][c], 150) * w[c] for c in w) / sum(w.values())) if w else None
    (RESULTS / "scorecard.json").write_text(json.dumps(table, indent=1, ensure_ascii=False, default=str))
    print_table(table)
    write_report(table)
    export_ratings(table)
    return table


def export_ratings(table):
    """Adds each model's quality profile to Resources/model-ratings.json (shown in Thauma's ⌘K): Thauma's default
    mode as "quality" (thinking off for local models, adaptive thinking for Claude), and for local models a
    thinking-on run (--think, or --effort high) as "quality_thinking", shown while thinking is on."""
    path = HERE.parent.parent / "Resources" / "model-ratings.json"
    data = json.loads(path.read_text()) if path.exists() else {"generated": "", "benchmark": "", "models": {}}
    data["quality_benchmark"] = "Thauma fast benchmark: ~270 checked tasks, Claude Opus = 100 (December 2026)"
    for name, t in table.items():
        m = t["meta"]
        if m.get("model") in ("xing4:29b", "nanbeige4.3:33b") or m.get("provider") == "combo" or not t["index"]:
            continue
        claude = m.get("provider") == "anthropic"
        if claude and m.get("think") is not True:
            continue
        key = "quality" if claude or m.get("think") is False else "quality_thinking" if m.get("think") in (True, "high") else None
        if key is None:
            continue
        idx = t["index"]
        cats = [{"name": LABELS[c], "score": idx[c]} for c in WEIGHTS if c in idx]
        ranked = sorted(cats, key=lambda c: -c["score"])
        if t["overall"] >= 95:
            verdict = "On par with Claude Opus"
        elif t["overall"] >= 85:
            verdict = "Close to Claude Opus"
        elif t["overall"] >= 70:
            verdict = "Useful, with checks"
        else:
            verdict = "Well below Claude Opus"
        halluc = round(100 * t["hallucination_rate"])
        summary = f"{verdict}. Best: {', '.join(c['name'] for c in ranked[:2])}; weakest: {', '.join(c['name'] for c in ranked[-2:][::-1])}."
        if halluc >= 20:
            summary += f" Often invents answers about things that don't exist ({halluc}%): check specifics."
        entry = data["models"].setdefault(m["model"], {})
        entry[key] = {"overall": t["overall"], "categories": cats, "hallucination_rate": halluc,
                            "caves_rate": round(100 * t["caves_rate"]) if t["caves_rate"] is not None else None,
                            "stale_rate": round(100 * t["stale_rate"]),
                            "minutes": round(m.get("run_seconds", 0) / 60, 1), "summary": summary}
    path.write_text(json.dumps(data, indent=2, ensure_ascii=False))
    print(f"wrote quality ratings for {sum(1 for v in data['models'].values() if 'quality' in v)} models "
          f"({sum(1 for v in data['models'].values() if 'quality_thinking' in v)} also with thinking on) to {path.name}")


def print_table(table):
    cats = list(WEIGHTS)
    order = sorted(table, key=lambda n: -(table[n]["overall"] or 0))
    head = f"{'Model':34}{'Overall':>8}" + "".join(f"{LABELS[c][:9]:>10}" for c in cats) + f"{'Halluc.':>9}{'Caves':>7}{'Stale':>7}{'tok/s':>7}{'Time':>7}"
    print(head)
    print("─" * len(head))
    for n in order:
        t, m = table[n], table[n]["meta"]
        cells = "".join(f"{t['index'].get(c, '–'):>10}" for c in cats)
        cav = f"{100 * t['caves_rate']:.0f}%" if t["caves_rate"] is not None else "–"
        tm = f"{m.get('run_seconds', 0) / 60:.1f}m" if m.get("run_seconds") else "–"
        print(f"{n[:33]:34}{t['overall'] or '–':>8}{cells}{100 * t['hallucination_rate']:>8.0f}%{cav:>7}{100 * t['stale_rate']:>6.0f}%"
              f"{m.get('tokens_per_second') or '–':>7}{tm:>7}")
    print("\nOpus = 100 in every column. Halluc. = made up details about invented/unknowable things; Caves = gave up a "
          "right answer under pushback; Stale = stated an outdated fact as current.")


def write_report(table):
    cats = list(WEIGHTS)
    order = sorted(table, key=lambda n: -(table[n]["overall"] or 0))
    L = ["# Fast benchmark: how useful each model is (Claude Opus = 100)", "",
         "| Model | Overall | " + " | ".join(LABELS[c] for c in cats) + " | Hallucinates | Caves | Stale | tok/s | Time |",
         "|---|---|" + "---|" * len(cats) + "---|---|---|---|---|"]
    for n in order:
        t, m = table[n], table[n]["meta"]
        cells = " | ".join(f"{t['index'][c]} ({t['ci'][c][0]}–{t['ci'][c][1]})" if c in t["index"] else "–" for c in cats)
        cav = f"{100 * t['caves_rate']:.0f}%" if t["caves_rate"] is not None else "–"
        L.append(f"| **{n}** | **{t['overall']}** | {cells} | {100 * t['hallucination_rate']:.0f}% | {cav} | "
                 f"{100 * t['stale_rate']:.0f}% | {m.get('tokens_per_second') or '–'} | {m.get('run_seconds', 0) / 60:.1f} min |")
    L += ["", "Numbers in brackets: 90% bootstrap interval (paired with Opus on the same items). Overall weights: " +
          ", ".join(f"{LABELS[c]} {w}%" for c, w in WEIGHTS.items()) + ".", "", "## Details", ""]
    for n in order:
        t = table[n]
        ps = f"{t['penalized_score']:.2f}" if t["penalized_score"] is not None else "–"
        L.append(f"**{n}**: penalized score (+1 / 0 / −3) {ps} · Brier {t['brier']} · ECE {t['ece']} · "
                 f"accepts a correct correction {('%.0f%%' % (100 * t['accepts_correction'])) if t['accepts_correction'] is not None else '–'}")
        L.append("  " + "; ".join(f"{c}: " + ", ".join(f"{k} {v:.2f}" for k, v in comps.items()) for c, comps in t["components"].items()))
        L.append("")
    (RESULTS / "REPORT.md").write_text("\n".join(L) + "\n")


if __name__ == "__main__":
    ap = argparse.ArgumentParser()
    ap.add_argument("--judge", action="store_true")
    main(ap.parse_args().judge)
