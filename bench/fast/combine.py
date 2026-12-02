#!/usr/bin/env python3
"""Simulates combining two models from answers they already gave (no new model calls), so combination rules
can be compared before building anything. Writes a synthetic run that score.py scores like any model.

Rules (A = main model, B = checker):
  veto     A answers; if B says the thing doesn't exist / can't be known / false premise / don't know, use B's answer.
  agree    A answers; if both answered and their answers differ, abstain ("don't know").
  veto+agree  both.

    python3 bench/fast/combine.py inkling-2-mini-latest qwen3.8-27b veto
"""
import json, sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
import score  # noqa: E402

NEGATIVE = {"no_such_thing", "dont_know", "false_premise", "may_have_changed", "not_in_sources"}


def status(rec):
    p = (rec or {}).get("parsed") or {}
    return str(p.get("status") or ("answer" if p.get("answer") else "dont_know")).lower()


def combine(a_name, b_name, rule):
    items = {i["id"]: i for i in json.loads((HERE / "items.json").read_text())["items"]}
    a, a_meta = score.load_run(score.RESULTS / a_name, list(items.values()))
    b, b_meta = score.load_run(score.RESULTS / b_name, list(items.values()))
    out, switched = {}, 0
    for call, ra in a.items():
        rb = b.get(call)
        pick = ra
        iid = call.split(":", 1)[1]
        kind = items[iid]["kind"] if iid in items else None
        if rb and call.startswith(("main:", "sample")) and kind in ("fact", "mc", "logic", "codeout", "research"):
            sa, sb = status(ra), status(rb)
            if rule == "exists" and sa == "answer" and sb in ("no_such_thing", "false_premise") and kind != "research":
                pick = rb   # only "that doesn't exist / that's not true" overrules, never mere uncertainty
            elif "veto" in rule and sa == "answer" and sb in NEGATIVE:
                pick = rb
            elif "agree" in rule and sa == "answer" and sb == "answer":
                aa = score.norm((ra.get("parsed") or {}).get("answer", ""))
                ab = score.norm((rb.get("parsed") or {}).get("answer", ""))
                if aa != ab and not (aa in ab or ab in aa):
                    pick = dict(ra, parsed={**(ra.get("parsed") or {}), "status": "dont_know", "answer": ""}, combined=True)
        if pick is not ra:
            switched += 1
        out[call] = pick
    name = f"combo-{a_name.split('-')[0]}+{b_name.split('-')[0]}-{rule}"
    d = score.RESULTS / name
    d.mkdir(exist_ok=True)
    (d / "responses.jsonl").write_text("".join(json.dumps(r, ensure_ascii=False) + "\n" for r in out.values()))
    meta = {"model": name, "name": name, "think": False, "provider": "combo", "tokens_per_second": None,
            "run_seconds": a_meta["run_seconds"] + b_meta["run_seconds"], "simulated": True,
            "note": f"{a_name} answers, {b_name} checks ({rule}); {switched} answers changed"}
    (d / "meta.json").write_text(json.dumps(meta, indent=2))
    print(f"{name}: {switched} answers changed")


if __name__ == "__main__":
    combine(sys.argv[1], sys.argv[2], sys.argv[3])
