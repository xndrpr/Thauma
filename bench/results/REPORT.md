# Thauma research benchmark

Generated 01 December 2026. 12 research questions; every model answered with web search on (local models through Thauma + SearXNG, Claude through the Claude Code CLI with Anthropic's search). Answers were graded blind by Claude Opus, which fact-checked them with its own web searches.

**Trust** = answers a careful person could act on without re-checking (no critical errors). **Score** = accuracy 40% + completeness 30% + sourcing 20% + clarity 10%, scaled to 100.

| Model | Trust | Score | Accuracy | Completeness | Sourcing | Clarity | Critical errors | Median time |
|---|---|---|---|---|---|---|---|---|
| **claude-opus** | 11/12 (92%) | 89 | 4.8 | 4.2 | 3.9 | 4.9 | 6 | 30 s |
| **qwen3.8:27b** | 2/12 (17%) | 69 | 3.2 | 4.0 | 2.8 | 4.3 | 33 | 104 s |
| **inkling-2-mini:latest** | 4/12 (33%) | 69 | 3.2 | 3.8 | 3.3 | 3.8 | 25 | 88 s |
| **eriktonon/lfm2.5-uncensored:24b-a2b** | 0/12 (0%) | 47 | 2.2 | 2.3 | 2.2 | 3.1 | 44 | 17 s |
| **gpt-oss:20b** | 1/12 (8%) | 46 | 1.9 | 2.7 | 2.0 | 3.3 | 52 | 47 s |

## Score by question type

| Type | claude-opus | qwen3.8:27b | inkling-2-mini:latest | eriktonon/lfm2.5-uncensored:24b-a2b | gpt-oss:20b |
|---|---|---|---|---|---|
| Comparison | 90 | 86 | 70 | 48 | 52 |
| Current events | 90 | 54 | 54 | 50 | 34 |
| Developer explainer | 96 | 62 | 52 | 50 | 34 |
| False premise | 100 | 46 | 88 | 68 | 46 |
| Fast-moving tech | 82 | 54 | 62 | 42 | 28 |
| Multi-step facts | 96 | 56 | 88 | 54 | 80 |
| Non-English | 90 | 74 | 74 | 36 | 48 |
| Product facts | 94 | 88 | 50 | 68 | 34 |
| Programming | 84 | 84 | 54 | 26 | 60 |
| Recommendation | 76 | 78 | 86 | 48 | 46 |
| Research synthesis | 90 | 64 | 80 | 38 | 50 |
| Technical how-to | 80 | 86 | 72 | 34 | 40 |

## Example critical errors

**claude-opus**
- obsidian-todo: It leaves out Task Genius, a major plugin, and covers Todoist sync plugins only briefly without naming any.
- obsidian-todo: Its section on what you lose from Todoist is explicitly unsourced, though it is reasonable.
- searxng-macos: It installs pyyaml but not msgspec or typing_extensions before the `--no-build-isolation` editable install, which the current docs require, so the install may fail. It does tell the reader to check the official pip steps if that happens.
- nspanel-keyboard: Minor: it implies panels return false from canBecomeKey by default. That is true for borderless panels, but titled panels return true.

**qwen3.8:27b**
- obsidian-todo: Its claims about TaskForge, mobile and reminders come mainly from TaskForge's own blog, a vendor with an interest in the comparison, and it doesn't say so.
- obsidian-todo: Minor: 'No standalone mobile app (requires learning query syntax)' runs two unrelated limitations together.
- ollama-release: Names v0.40.18 as the latest stable release, but v0.40.19 is a final release marked Latest
- ollama-release: Says v0.40.19 exists only as a release candidate and hasn't been promoted to stable, which is false

**inkling-2-mini:latest**
- obsidian-todo: Specific version details (8.7.0, the 8.0 change disabling JavaScript in queries) could not be fully verified and are presented with some 'October 2026-era' hedging.
- ollama-release: Names v0.40.18 as the most recent stable release, but v0.40.19 (Nov 26) is the final release marked Latest
- ollama-release: Calls v0.40.19 a release candidate (v0.40.19-rc0), but it was published as a final release
- searxng-macos: It says the dev server is 'commonly' on port 8080 and tests with curl on 8080. With use_default_settings the default is 8888, so the test fails.

**eriktonon/lfm2.5-uncensored:24b-a2b**
- obsidian-todo: Calls Tasks a 'free core plugin'. It is a community plugin.
- obsidian-todo: Says Tasks is 'Desktop only (mobile: use TaskForge)'. Tasks runs in Obsidian mobile.
- obsidian-todo: Garbles mobile support: says TaskNotes mobile 'needs TaskForge beta' and that Task Genius has a 'premium for mobile' tier, neither of which is supported.
- obsidian-todo: Says TaskNotes time tracking and Pomodoro are 'separate'. TaskNotes has them built in.

**gpt-oss:20b**
- obsidian-todo: Calls Task Genius 'open source'. It uses the FSL license, which is source-available, not open source.
- obsidian-todo: Says Obsidian mobile access for Tasks, TaskNotes and Task Genius is 'view-only'. Obsidian mobile can edit tasks.
- obsidian-todo: Claims Tasks has 'RRULE-style support in newer releases' and contradicts itself about a calendar arriving in v8.4. v8.4 added a column view, not a calendar.
- obsidian-todo: Says TaskNotes 'requires installing Bases'. Bases is a core plugin that only needs to be enabled.

## Caveats

- 12 questions: patterns are reliable, exact percentages are not (one answer = 8 points of trust rate).
- One judge (Claude Opus). Answers were anonymised and fact-checked, but the judge may still favour its own style.
- Local models used a self-hosted SearXNG; Claude used Anthropic's search. Part of any gap is search quality.
- Local models ran with thinking on and Thauma's limit of 3 search rounds per answer.
