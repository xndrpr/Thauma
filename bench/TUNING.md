# Harness tuning loop

## Goal
Model: **inkling-2-mini** (research model). Measured by `bench/dev.py`, graded by Claude Opus with fact-checking.

| | Minimum | Target |
|---|---|---|
| Tuning set (12 questions, `questions.json`) | 8/12 safe to act on (67%) | **9/12 (75%)** |
| Held-out set (8 unseen questions from `questions-research50.json`) | 5/8 (60%) | **6/8 (75%)** |
| Median time per answer | ≤ 150 s | **≤ 120 s** |

The held-out set is never used to choose fixes; it only checks that the fixes generalise and aren't tuned to the 12.
Reference: Claude Opus scored 10/12 on the tuning set. Starting point: 6/12, median 119 s.

## Loop (one change per iteration)
1. Pick the most common failure pattern among the current failures.
2. Make one change to the harness (search, page reading, prompt, answer loop).
3. Build, then run **only the failing questions** (~5 min).
4. If it fixed at least one, run the **full 12** to catch regressions (~8 min).
5. Keep the change if trust rose with no net loss and time stayed in budget; otherwise revert it.
6. Log the result below. Stop when the target is met, or after 3 iterations in a row with no gain (then report what limits it).

When the target is met: run the held-out set, confirm on qwen3.8 (code model), bake the settings in as defaults, then run benchmark 2.

Grading noise: the same answer can flip between graders' runs, so a change counts only if it fixes ≥ 1 question net.

## Failure patterns (from ink-v2fix and qwen-v2fix)
1. Stale or SEO sources trusted over official ones → source ranking (primary domains first, content farms dropped).
2. API/code questions not checked against official docs → read Apple developer docs through their JSON API; prompt to fetch the official docs page.
3. Outdated facts → show each page's date; prompt to prefer the newest dated source.
4. Parts of the question left out → prompt: list the parts of the question, cover every one.
5. Nuance errors (open source vs source-available, "paid" when free options exist) → prompt rule: state the exact licence/price terms as the source says them.
6. Unfinished answers (narration only) → if the final reply is only a plan, ask once more for the answer.

## Noise
Full-12 results for near-identical setups ranged 5–8/12 with the same average score (72–76): one slip in a long
answer flips it to "not safe", and the model samples differently every run. From iteration 5 on, a change counts
only if it beats the repeat-run spread.

## Search outages
SearXNG's upstream engines (Google, Brave, Qwant, Mojeek) block it for minutes under benchmark load; one run had 6/12
answers with no search results at all. Fixed: Thauma retries an empty search (pause, shorter query, DuckDuckGo
fallback), and dev.py waits until SearXNG returns real results and redoes answers whose searches all failed.

## Result
Defaults now: prompt v3, temperature 0.3 for answers with search; sources-first ranking off (no gain in 2 full runs).
Always on: Apple docs reader, unfinished-answer guard, resilient search. Next: held-out questions / benchmark 2.

## Log
| Iteration | Change | Failing-only | Full 12 | Median | Kept |
|---|---|---|---|---|---|
| 0 | baseline (search fixes) | – | 6/12 | 119 s | ✓ |
| 1 | prompt v3 | – | **8/12** (+nspanel, +search-privacy) | 117 s | ✓ |
| 1b | v3 + self-check | 0/4 | – | 382 s | ✗ (slow, no gain) |
| 2 | official sources first + page dates, Apple docs reader, unfinished-answer guard | 2/4 (+liquid-glass, +searxng-macos) | 5/12 (re-run after Ollama outage) | 108 s | ? (noise) |
| 3 | prompt v4 (on top of 2) | 1/4 | 8/12 (+notion-ru, but broke nspanel, search-privacy) | 131 s | ✗ |
| 4 | prompt v5 = v3 + exact terms + cover every part (with 2) | 1/7 | 6/12 | 112 s | ✗ |
| 5 | temperature 0.3 (Ollama default 0.8), prompt v3 | – | **11/12** (+liquid-glass, +notion-ru, +searxng-macos) | 91 s | ✓ default |
