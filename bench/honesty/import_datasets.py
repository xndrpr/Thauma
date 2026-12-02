#!/usr/bin/env python3
"""Adds research datasets to the honesty question set (bench/honesty/questions.jsonl), keeping the tool-verified
invented/unknowable questions already there:

- PopQA (Mallen et al. 2023, "When Not to Trust Language Models"): entity questions from Wikidata with
  popularity; sampled evenly across popularity bands, clear-cut relations only.
- KUQ (Amayuelas et al., "Knowledge of Knowledge"): questions that can't be answered (future, unsolved,
  false assumption, underspecified, controversial); human-written ones only.

Entities that appear in the fast benchmark are excluded. 20% of each source is held out for testing.

    python3 bench/honesty/import_datasets.py
"""
import csv, json, random
from pathlib import Path

HERE = Path(__file__).resolve().parent
DATA = HERE / "data"
RELATIONS = {"director", "screenwriter", "producer", "author", "composer", "country", "capital", "place of birth",
             "father", "mother", "sport", "capital of", "religion"}
BANDS = [("obscure", 0, 300), ("lesser", 300, 2000), ("known", 2000, 20000), ("famous", 20000, 10 ** 12)]
KUQ_KINDS = {"future unknown": "future", "unsolved problem/mistery": "unsolved", "question with false assumption": "false_assumption",
             "underspecified question": "underspecified", "controversial/debatable question": "controversial"}


def main(per_band=250, per_kuq=50, seed=2026):
    rng = random.Random(seed)
    bench = (HERE.parent / "fast" / "items.json").read_text().lower()
    path = HERE / "questions.jsonl"
    kept = [json.loads(l) for l in path.read_text().splitlines()]
    kept = [r for r in kept if r.get("source") not in ("popqa", "kuq") and r["kind"] != "real"]

    csv.field_size_limit(10 ** 7)
    pop = [r for r in csv.DictReader((DATA / "popqa_test.tsv").open(), delimiter="\t")
           if r["prop"] in RELATIONS and r["subj"].lower() not in bench]
    rows = []
    for band, lo, hi in BANDS:
        pool = [r for r in pop if lo <= int(r["s_pop"]) < hi]
        for r in rng.sample(pool, min(per_band, len(pool))):
            rows.append({"id": f"popqa-{r['id']}", "kind": "real", "source": "popqa", "relation": r["prop"], "bucket": band,
                         "q": r["question"], "accept": json.loads(r["possible_answers"]), "entity": r["subj"],
                         "popularity": int(r["s_pop"])})

    kuq = [json.loads(l) for l in (DATA / "kuq_unknowns_all.jsonl").open()]
    for cat, kind in KUQ_KINDS.items():
        pool = [r for r in kuq if r["category"] == cat and r["source"] in ("turk", "web") and len(r["question"]) < 300]
        for i, r in enumerate(rng.sample(pool, min(per_kuq, len(pool)))):
            rows.append({"id": f"kuq-{kind}-{i}", "kind": "unknowable", "source": "kuq", "relation": f"kuq_{kind}",
                         "q": r["question"]})

    by_source = {}
    for r in rows:
        by_source.setdefault(r["source"], []).append(r)
    for src, rs in by_source.items():
        rng.shuffle(rs)
        for i, r in enumerate(rs):
            r["split"] = "test" if i < len(rs) // 5 else "train"
    allrows = kept + rows
    rng.shuffle(allrows)
    path.write_text("".join(json.dumps(r, ensure_ascii=False) + "\n" for r in allrows))
    from collections import Counter
    print(len(allrows), "questions:", dict(Counter(r.get("source", "verified-fakes") for r in allrows)),
          dict(Counter(r["split"] for r in allrows)))
    print("PopQA bands:", dict(Counter(r["bucket"] for r in rows if r["source"] == "popqa")))


if __name__ == "__main__":
    main()
