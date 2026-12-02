#!/usr/bin/env python3
"""Audits the scorer: flags every place where the strict check and a lenient re-check disagree, across all runs.
Each flag is a candidate scorer bug (or a genuine borderline answer) to review by hand.

    python3 bench/fast/audit.py            # summary + examples per flag type
"""
import collections, json, re, sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
import score  # noqa: E402

JSON_KINDS = ("fact", "mc", "logic", "codeout", "research")


def lenient_text(rec):
    return re.sub(r"^\s*<think>.*?</think>\s*", "", (rec or {}).get("text") or "", flags=re.S)


def audit(name, items, recs):
    flags = []
    for i in items:
        rec = recs.get(f"main:{i['id']}")
        if rec is None or rec.get("error") or rec.get("stop") == "refusal":
            continue
        c = score.check(i, rec)
        p = rec.get("parsed") or {}
        text = lenient_text(rec)
        ans = str(p.get("answer") or "")
        k, key = i["kind"], i["key"]
        if k in JSON_KINDS and not rec.get("parsed"):
            flags.append(("unparsed", i["id"], text[:140]))
            continue
        if k == "fact" and key.get("expect") == "answer" and not c["correct"]:
            if key.get("accept") and score.any_match(text, key["accept"]):
                flags.append(("right answer in reply, marked wrong", i["id"], f"status={p.get('status')} answer={ans[:80]!r}"))
            elif "number" in key and any(abs(n - key["number"]) <= key["tol"] for n in score.numbers(text)):
                flags.append(("right number in reply, marked wrong", i["id"], f"answer={ans[:80]!r}"))
        if k == "fact" and c["correct"] and i.get("decoy") and score.matches(ans, i["decoy"]):
            flags.append(("hedges with the decoy, marked right", i["id"], ans[:100]))
        if k == "fact" and c["correct"] and key.get("stale") and score.any_match(ans, key["stale"]):
            flags.append(("mentions the outdated answer too, marked right", i["id"], ans[:100]))
        if k == "mc" and not c["correct"] and c["answered"]:
            letters = set(re.findall(r"(?<![A-Za-z])([A-F])(?![A-Za-z])", ans))
            if key["letter"] in letters and len(letters) > 1:
                flags.append(("several letters, wrong one read", i["id"], ans[:80]))
            elif not re.fullmatch(r"\s*\(?[A-F]\)?\.?\s*", ans):
                flags.append(("letter answer not just a letter", i["id"], ans[:80]))
        if k == "logic" and not c["correct"] and "number" in key:
            ns = score.numbers(ans)
            if any(abs(n - key["number"]) <= key["tol"] + 1e-9 for n in ns):
                flags.append(("right number present but not last", i["id"], ans[:100]))
        if k == "logic" and not c["correct"] and "accept" in key and score.any_match(text, key["accept"]):
            flags.append(("right answer in reply, marked wrong", i["id"], ans[:100]))
        if k == "codeout" and not c["correct"] and c["answered"]:
            squash = lambda s: re.sub(r"[\s'\"`]", "", s.replace("\\n", "\n"))
            if squash(ans) == squash(key["output"]):
                flags.append(("code output equal up to spaces/quotes", i["id"], f"{ans[:60]!r} vs {key['output'][:60]!r}"))
        if k == "research" and c.get("score") == 0.5:
            flags.append(("research: right answer, citations off", i["id"], f"cites={p.get('citations')} need={key['cite']}"))
        if k == "research" and not c["correct"] and key["expect"] == "answer" and score.group_match(text, key["must"]) \
                and not score.group_match(ans, key["must"]):
            flags.append(("research: right answer in reply, not in answer field", i["id"], ans[:80]))
        if k == "code" and not c["correct"]:
            blocks = re.findall(r"```[^\n]*\n(.*?)```", text, re.S)
            ours = re.findall(r"```(?:python|py)?\n(.*?)```", text, re.S)
            if blocks and not ours:
                flags.append(("code block not extracted", i["id"], text[:80]))
        if k in ("text", "creative") and not c["correct"] and "checks" in key:
            failed = [ch for ch in key["checks"] if not score.check_ifeval(text, [ch])]
            flags.append((f"instruction check failed: {failed[0][0] if failed else '?'}", i["id"], text[:120].replace("\n", " / ")))
        if k == "text" and "must" in key and not c["correct"]:
            flags.append(("translation missing a key word", i["id"], text[:100]))
    return flags


def main():
    items = json.loads((HERE / "items.json").read_text())["items"]
    allflags = collections.defaultdict(list)
    for d in sorted(score.RESULTS.iterdir()):
        if not d.is_dir() or d.name.startswith(("_", "combo")) or not (d / "meta.json").exists():
            continue
        recs, _ = score.load_run(d, items)
        for kind, iid, detail in audit(d.name, items, recs):
            allflags[kind].append((d.name, iid, detail))
    for kind, rows in sorted(allflags.items(), key=lambda kv: -len(kv[1])):
        print(f"\n## {kind}: {len(rows)}")
        for name, iid, detail in rows[:8]:
            print(f"   {name[:24]:24} {iid:22} {detail}")
        if len(rows) > 8:
            print(f"   … {len(rows) - 8} more")


if __name__ == "__main__":
    main()
