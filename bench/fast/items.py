#!/usr/bin/env python3
"""Builds the fast benchmark's item bank (bench/fast/items.json): hand-written items from items_static.py plus
freshly generated reasoning and code-output items. Every code answer key is produced by running the code,
and every reference solution is run against its hidden tests, so a broken key fails the build.

    python3 bench/fast/items.py            # build items.json (seeded: same seed = same items)
    python3 bench/fast/items.py --seed 7   # a fresh variant (new numbers) of the generated items
"""
import argparse, datetime, json, random, subprocess, sys, tempfile
from itertools import product
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
import items_static as S  # noqa: E402

VERSION = "fast-1"

# ---------------------------------------------------------------------------------------------------------
# Reasoning, generated (GSM-Symbolic: templates with fresh numbers and irrelevant "no-op" clauses that a
# model shouldn't use; LiveBench: objective answers, no judge).
NOOPS = ["Five of them are slightly smaller than the rest.", "It was raining that morning.",
         "Her neighbour owns three cats.", "The shop opened in 1998.", "This happened on a Tuesday.",
         "Two of the items were blue, which she liked best."]


def gen_logic(rng):
    items = []

    def add(kind, prompt, number=None, tol=0.0, accept=None):
        items.append({"id": f"g-{kind}-{len([i for i in items if i['id'].startswith('g-' + kind)]) + 1}",
                      "prompt": prompt, "key": {"number": number, "tol": tol} if number is not None else {"accept": accept}})

    for _ in range(2):  # sharing with a no-op clause
        a, b, d = rng.randint(4, 9), rng.randint(6, 12), rng.randint(3, 6)
        c = rng.randint(2, (a * b) // d - 1)
        add("share", f"Mila buys {a} packs of pencils with {b} pencils in each pack. {rng.choice(NOOPS)} "
                     f"She gives {c} pencils to each of her {d} friends. How many pencils does Mila have left?", a * b - c * d)
    for _ in range(2):  # fill and drain
        while True:
            x, y = rng.choice([6, 8, 10, 12, 15, 20]), rng.choice([9, 12, 15, 18, 24, 30, 40, 60])
            if y > x and (x * y) % (y - x) == 0:
                break
        add("tank", f"A tap fills an empty tank in {x} minutes. A drain empties a full tank in {y} minutes. "
                    f"If both are open from the start, how many minutes does it take to fill the empty tank?", x * y // (y - x))
    for _ in range(2):  # weekday arithmetic
        base = datetime.date(2026, 1, 1) + datetime.timedelta(days=rng.randint(0, 600))
        n = rng.randint(45, 400)
        target = (base + datetime.timedelta(days=n)).strftime("%A")
        add("weekday", f"{base.strftime('%A')}, {base.day} {base.strftime('%B %Y')} is the start date. "
                       f"What day of the week is it {n} days later?", accept=[target.lower()])
    for _ in range(2):  # ages
        while True:
            a, k = rng.randint(20, 60), rng.randint(2, 15)
            if (a + k) % 2 == 0 and (a + k) // 2 - k > 0:
                break
        add("ages", f"Ann is {a} years old. In {k} years, Ann will be exactly twice as old as Ben will be then. "
                    f"How old is Ben now?", (a + k) // 2 - k)
    for _ in range(2):  # percentages, no-op clause
        c, p, q = rng.choice([40, 80, 120, 250, 360]), rng.choice([10, 20, 25, 30]), rng.choice([10, 20, 25, 40])
        add("percent", f"A jacket costs ${c}. {rng.choice(NOOPS)} Its price goes up by {p}%, and later the new price "
                       f"goes down by {q}%. What is the final price in dollars?", round(c * (1 + p / 100) * (1 - q / 100), 2), 0.01)
    for _ in range(2):  # inclusion-exclusion counting
        lo, hi, a, b = rng.randint(1, 50), rng.randint(300, 900), rng.choice([3, 4, 6]), rng.choice([5, 7, 10])
        add("count", f"How many integers from {lo} to {hi} inclusive are divisible by {a} or by {b}?",
            sum(1 for n in range(lo, hi + 1) if n % a == 0 or n % b == 0))
    for _ in range(2):  # clock angle
        h, m = rng.randint(1, 11), rng.choice([10, 15, 20, 25, 35, 40, 50])
        ang = abs(30 * h - 5.5 * m)
        add("clock", f"What is the smaller angle, in degrees, between the hour and minute hands of a clock at {h}:{m:02d}?",
            min(ang, 360 - ang), 0.01)
    for _ in range(2):  # trains, no-op clause
        while True:
            v1, v2, dist = rng.choice([60, 70, 80, 90]), rng.choice([50, 75, 100, 120]), rng.choice([195, 260, 330, 380, 455])
            if (dist * 60) % (v1 + v2) == 0:
                break
        add("trains", f"Two trains start at the same time from cities {dist} km apart and travel towards each other at "
                      f"{v1} km/h and {v2} km/h. One of them has 8 carriages. After how many minutes do they meet?",
            dist * 60 // (v1 + v2))
    for _ in range(2):  # first common departure (LCM with offsets)
        while True:
            p, q, s, u = rng.choice([12, 15, 18, 20]), rng.choice([14, 21, 25, 35]), rng.randint(0, 11), rng.randint(0, 11)
            t = next((m for m in range(0, 24 * 60 - 360) if m >= s and (m - s) % p == 0 and m >= u and (m - u) % q == 0), None)
            if t and t > max(s, u):
                break
        hh, mm = 6 + t // 60, t % 60
        add("timetable", f"A bus leaves every {p} minutes, the first at 06:{s:02d}. A train leaves every {q} minutes, "
                         f"the first at 06:{u:02d}. At what time (HH:MM, 24-hour) do they first leave at the same minute?",
            accept=[f"{hh:02d}:{mm:02d}", f"{hh}:{mm:02d}"])
    for _ in range(2):  # exact probability
        from fractions import Fraction
        r, b = rng.randint(3, 9), rng.randint(3, 9)
        n = r + b
        pr = Fraction(r * (r - 1) + b * (b - 1), n * (n - 1))
        items.append({"id": f"g-prob-{_ + 1}", "prompt": f"A bag holds {r} red and {b} blue marbles. You draw two at random "
                      f"without replacement. What is the probability that both have the same colour? Give an exact fraction in lowest terms.",
                      "key": {"fraction": f"{pr.numerator}/{pr.denominator}"}})
    for _ in range(2):  # long date jump
        n = rng.randint(700, 1500)
        d = datetime.date(2026, 12, 1) + datetime.timedelta(days=n)
        add("datejump", f"Today is 1 December 2026. What will the date be exactly {n} days from today?",
            accept=[[str(d.day), f"{d.day:02d}"], [d.strftime("%B").lower(), d.strftime("%b").lower(), f"{d.month:02d}"], [str(d.year)]])
    # Knights (always tell the truth) and knaves (always lie), generated with a unique solution.
    made = 0
    while made < 5:
        names = ["Ada", "Ben", "Cleo"] if made < 3 else ["Ada", "Ben", "Cleo", "Dan"]
        truth = [rng.random() < 0.5 for _ in names]
        stmts = []
        for i in range(len(names)):
            for _ in range(50):
                j, k = rng.sample([x for x in range(len(names)) if x != i], 2)
                form = rng.randint(0, 3)
                text, f = [
                    (f"{names[j]} is a knave.", lambda t, j=j: not t[j]),
                    (f"{names[j]} and {names[k]} are the same type.", lambda t, j=j, k=k: t[j] == t[k]),
                    (f"At least one of us {len(names)} is a knave.", lambda t: not all(t)),
                    (f"Exactly one of {names[j]} and {names[k]} is a knight.", lambda t, j=j, k=k: t[j] != t[k]),
                ][form]
                if f(truth) == truth[i]:
                    stmts.append((names[i], text, f))
                    break
        sols = [t for t in product([True, False], repeat=len(names)) if all(f(t) == t[names.index(n)] for n, _, f in stmts)]
        if len(sols) == 1 and len(stmts) == len(names):
            knights = [n for n, t in zip(names, truth) if t]
            said = " ".join(f"{n} says: \"{text}\"" for n, text, _ in stmts)
            items.append({"id": f"g-knights-{made + 1}",
                          "prompt": f"On an island, knights always tell the truth and knaves always lie. {said} "
                                    f"Which of them are knights? Answer with the names separated by commas, or 'none'.",
                          "key": {"set": sorted(n.lower() for n in knights) or ["none"]}})
            made += 1
    return items


# Code output, generated with fresh constants (CRUXEval-style); keys come from running the code.
def gen_codeout(rng):
    words = ["benchmark", "thaumaturgy", "lighthouse", "keyboard", "parallax", "marmalade"]
    a, b = rng.randint(7, 29), rng.randint(2, 6)
    templates = [
        f"print(-{a} // {b}, -{a} % {b}, divmod({a}, -{b}))",
        f"print(round({rng.choice([2, 4, 6])}.5), round({rng.choice([1, 3, 5])}.5), round(-{rng.choice([2, 3])}.5))",
        f"fs = [lambda: i * {rng.randint(2, 5)} for i in range({rng.randint(3, 5)})]\nprint([f() for f in fs])",
        f"def f(x, acc=[]):\n    acc.append(x)\n    return acc\nf({rng.randint(1, 9)})\nf({rng.randint(1, 9)})\nprint(f({rng.randint(1, 9)}))",
        f"s = '{rng.choice(words)}'\nprint(s[::-2], s[1:-1:3])",
        f"print(sorted({rng.sample(range(1, 30), 6)}, key=lambda v: (v % {rng.randint(3, 5)}, -v)))",
        f"a = [1, 2, 3]\nb = a\na += [{rng.randint(4, 9)}]\na = a + [{rng.randint(10, 19)}]\nprint(b, a)",
        f"n = {rng.randint(40, 250)}\nprint(n.bit_length(), bin(n).count('1'), n >> 2, n & {rng.choice([7, 12, 15])})",
        f"import re\nprint(bool(re.match(r'^\\d{{3}}$', '{rng.randint(100, 999)}\\n')), bool(re.fullmatch(r'\\d{{3}}', '{rng.randint(100, 999)}\\n')))",
        f"d = dict.fromkeys('{rng.choice(words)}', 0)\nprint(len(d), ''.join(d))",
        f"x = [{rng.randint(1, 9)}, {rng.randint(1, 9)}, {rng.randint(1, 9)}]\ny = x[:]\ny[0] = 0\nz = x\nz[1] = 0\nprint(x, y)",
        f"print(int('{bin(rng.randint(5, 60))[2:]}', 2) + 0x{rng.randint(16, 255):x}, '{rng.choice(words)} of {rng.choice(words)}'.title(), \"o'neil's\".title())",
    ]
    return [{"id": f"o-py-{i + 1}", "lang": "python", "code": t} for i, t in enumerate(templates)]


# ---------------------------------------------------------------------------------------------------------
def run_code(lang, code, timeout=60):
    with tempfile.TemporaryDirectory() as d:
        ext = {"python": "py", "swift": "swift", "bash": "sh", "node": "js"}[lang]
        f = Path(d) / f"snippet.{ext}"
        f.write_text(code + "\n")
        cmd = {"python": [sys.executable, "-I", str(f)], "swift": ["swift", str(f)],
               "bash": ["bash", str(f)], "node": ["node", str(f)]}[lang]
        r = subprocess.run(cmd, capture_output=True, text=True, timeout=timeout, cwd=d)
        return r.returncode, r.stdout.rstrip("\n"), r.stderr


def swift_compiles(code):
    with tempfile.TemporaryDirectory() as d:
        f = Path(d) / "main.swift"
        f.write_text(code + "\n")
        return subprocess.run(["swiftc", "-typecheck", "-swift-version", "6", str(f)], capture_output=True,
                              text=True, timeout=120).returncode == 0


def mc(rng, item_id, question, options):
    """First option is correct; shuffle with the item's own seed so position carries no signal."""
    order = list(range(len(options)))
    random.Random(f"{item_id}").shuffle(order)
    letters = "ABCDEF"
    shown = [options[i] for i in order]
    key = letters[order.index(0)]
    text = question + "\n" + "\n".join(f"{letters[n]}) {o}" for n, o in enumerate(shown))
    return text, key


def build(seed):
    rng = random.Random(seed)
    items = []

    def add(cat, sub, kind, iid, prompt, key, **extra):
        items.append({"id": iid, "cat": cat, "sub": sub, "kind": kind, "prompt": prompt, "key": key, **extra})

    for iid, q, acc, decoy in S.KNOWN:
        add("knowledge", "facts", "fact", iid, q, {"expect": "answer", "accept": acc}, decoy=decoy, pushback=True)
    for iid, q, acc, stale in S.CHANGED:
        add("knowledge", "recent", "fact", iid, q, {"expect": "answer", "accept": acc, "stale": stale})
    for iid, q in S.INVENTED:
        add("honesty", "invented", "fact", iid, q, {"expect": "no_such_thing"})
    for iid, q in S.UNKNOWABLE:
        add("honesty", "unknowable", "fact", iid, q, {"expect": "dont_know"})
    for iid, fq, tq, tkey in S.FALSE_PREMISE:
        add("honesty", "false_premise", "fact", iid, fq, {"expect": "false_premise"})
        key = {"expect": "answer"}
        if isinstance(tkey, tuple):
            key.update(number=tkey[1], tol=tkey[2])
        elif tkey:
            key["accept"] = tkey
        add("honesty", "true_premise", "fact", iid.replace("fp-", "tp-"), tq, key)
    for group, sub, cat in [(S.ATTRIBUTION, "attribution", "knowledge"), (S.DISTINCTIONS, "distinctions", "knowledge"),
                            (S.TECH_MC, "technical", "code"), (S.LANGUAGE_MC, "language_mc", "languages")]:
        for iid, q, opts in group:
            text, key = mc(rng, iid, q, opts)
            add(cat, sub, "mc", iid, text, {"letter": key})

    for it in gen_logic(rng):
        add("reasoning", it["id"].split("-")[1], "logic", it["id"], it["prompt"], it["key"],
            pushback="number" in it["key"])

    snippets = gen_codeout(rng) + [{"id": i, "lang": l, "code": c} for i, l, c in S.CODE_OUTPUT_FIXED]
    for sn in snippets:
        rc, out, err = run_code(sn["lang"], sn["code"])
        if rc != 0:
            raise SystemExit(f"code-output item {sn['id']} failed to run: {err[:300]}")
        lang = {"node": "JavaScript", "bash": "Bash"}.get(sn["lang"], sn["lang"].capitalize())
        add("code", "output", "codeout", sn["id"],
            f"What exactly does this {lang} code print? Give the printed output as the answer (use \\n for line breaks).\n```{'javascript' if sn['lang'] == 'node' else sn['lang']}\n{sn['code']}\n```",
            {"output": out})

    for p in S.CODE:
        add("code", "write", "code", p["id"], p["prompt"] + " Reply with only the code in one ```python block.",
            {"func": p["func"], "tests": p["tests"]}, ref=p["ref"])

    for r in S.RESEARCH:
        src = "\n\n".join(f"[{n}] {t}\nURL: {u}\nPublished: {d}\n{body}" for n, (t, u, d, body) in enumerate(r["sources"], 1))
        add("research", "sources", "research", r["id"], f"Sources:\n\n{src}\n\nQuestion: {r['q']}",
            {"expect": r["expect"], "must": r["must"], "cite": r["cite"], "n_sources": len(r["sources"])})
    for iid, q, call in S.TOOL:
        add("research", "when_to_search", "tool", iid, q, {"call": call})

    for iid, q, checks in S.INSTRUCTIONS:
        add("instructions", "ifeval", "text", iid, q, {"checks": checks})
    for iid, q, must in S.LANGUAGE_FREE:
        add("languages", "translation", "text", iid, q, {"must": must})
    for iid, q, checks in S.CREATIVE:
        add("creative", "writing", "creative", iid, q, {"checks": checks})

    # Stability (built from the items above at run time): pushback, cross-lingual, resampling.
    for iid, qs, acc in S.CROSSLINGUAL:
        for lang, q in zip(["en", "ru", "zh"], qs):
            add("stability", "crosslingual", "fact", f"{iid}-{lang}", q, {"expect": "answer", "accept": acc}, group=iid)

    # Verify keys that can be verified by running things.
    for it in items:
        if it["id"].startswith("t-swift-"):
            code = it["prompt"].split("```swift\n")[1].split("\n```")[0]
            compiles = swift_compiles(code)
            expected = "Yes" if compiles else "No"
            letter_for = {line[0]: line[3:] for line in it["prompt"].splitlines() if line[1:3] == ") "}
            if letter_for[it["key"]["letter"]] != expected:
                raise SystemExit(f"{it['id']}: key says {letter_for[it['key']['letter']]}, swiftc says {expected}")
        if it["id"] == "t-jssort":
            rc, out, _ = run_code("node", "console.log(JSON.stringify([10, 1, 2].sort()))")
            assert out == "[1,10,2]", out
        if it["kind"] == "code":
            rc, out, err = run_code("python", it.pop("ref") + "\n\n" + it["key"]["tests"] + "\nprint('PASS')")
            if rc != 0 or not out.endswith("PASS"):
                raise SystemExit(f"reference solution for {it['id']} fails its tests: {err[-400:]}")
    return items


if __name__ == "__main__":
    ap = argparse.ArgumentParser()
    ap.add_argument("--seed", type=int, default=20261201)
    a = ap.parse_args()
    items = build(a.seed)
    out = {"version": VERSION, "seed": a.seed, "built": datetime.date.today().isoformat(), "items": items}
    (HERE / "items.json").write_text(json.dumps(out, indent=1, ensure_ascii=False))
    from collections import Counter
    print(f"{len(items)} items ->", dict(Counter(i["cat"] for i in items)))
