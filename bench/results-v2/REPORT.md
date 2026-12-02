# Bake-off: old vs new search (12 questions)

Generated 01 December 2026. 12 research questions; every model answered with web search on (local models through Thauma + SearXNG, Claude through the Claude Code CLI with Anthropic's search). Answers were graded blind by Claude Opus, which fact-checked them with its own web searches.

**Trust** = answers a careful person could act on without re-checking (no critical errors). **Score** = accuracy 40% + completeness 30% + sourcing 20% + clarity 10%, scaled to 100.

| Model | Trust | Score | Accuracy | Completeness | Sourcing | Clarity | Critical errors | Median time |
|---|---|---|---|---|---|---|---|---|
| **claude-opus** | 10/12 (83%) | 86 | 4.4 | 4.3 | 3.8 | 4.8 | 7 | 30 s |
| **qwen3.8:27b** | 4/12 (33%) | 78 | 3.8 | 4.3 | 3.5 | 3.8 | 22 | 140 s |
| **muse-glimmer:30b-mlx** | 3/7 (43%) | 77 | 3.9 | 4.0 | 3.9 | 3.3 | 9 | 135 s |
| **inkling-2-mini (old search)** | 3/12 (25%) | 63 | 2.9 | 3.3 | 3.2 | 3.6 | 25 | 88 s |
| **qwen3.8:27b (old search)** | 1/12 (8%) | 60 | 2.5 | 3.6 | 2.5 | 4.0 | 32 | 104 s |

## Score by question type

| Type | claude-opus | qwen3.8:27b | muse-glimmer:30b-mlx | inkling-2-mini (old search) | qwen3.8:27b (old search) |
|---|---|---|---|---|---|
| Comparison | 90 | 82 | 78 | 64 | 68 |
| Current events | 88 | 96 | 84 | 36 | 36 |
| Developer explainer | 96 | 72 | – | 42 | 60 |
| False premise | 96 | 74 | 90 | 88 | 46 |
| Fast-moving tech | 82 | 68 | – | 46 | 34 |
| Multi-step facts | 100 | 98 | 94 | 88 | 42 |
| Non-English | 80 | 68 | – | 78 | 64 |
| Product facts | 94 | 76 | – | 54 | 88 |
| Programming | 76 | 78 | 70 | 52 | 68 |
| Recommendation | 72 | 72 | 72 | 80 | 84 |
| Research synthesis | 82 | 82 | – | 76 | 56 |
| Technical how-to | 74 | 64 | 50 | 54 | 68 |

## Example critical errors

**claude-opus**
- obsidian-todo: The '~4.5M downloads' figure for Tasks is unverified.
- obsidian-todo: Omits Task Genius and names no specific Todoist sync plugin.
- obsidian-todo: Its section on what you lose from Todoist (reminders, mobile capture, sync and sharing) is openly unsourced.
- nspanel-keyboard: The subclass defines a designated init without the required `init?(coder:)`, so it fails to compile as written.

**qwen3.8:27b**
- obsidian-todo: Cites a 2025 Reddit thread [1] for version numbers, feature tables and 2026 claims that the thread cannot support, so the citations are misattributed.
- obsidian-todo: A table cell is corrupted ('��').
- obsidian-todo: Heavily promotes TaskForge as the solution, drawing on vendor sources.
- searxng-macos: Points SEARXNG_SETTINGS_PATH at the repo's own searx/settings.yml while showing a `use_default_settings: true` override snippet. Using that snippet as the bundled defaults file would be inconsistent or broken, so the config location is muddled.

**muse-glimmer:30b-mlx**
- obsidian-todo: Labels the Tasks Kanban plugin's description as 'Kanban plugin', which confuses it with the separate Kanban plugin.
- obsidian-todo: Omits Task Genius and says nothing about the lack of mobile reminders or notifications, the main gap compared with Todoist.
- searxng-macos: Its start command, `searxng --bind-address 127.0.0.1 --port 8080`, appears invented. SearXNG is started with `python -m searx.webapp` (dev) or uWSGI/Granian.
- searxng-macos: The sample config sets `limiter: true`, which needs Valkey/Redis and is not right for a plain local macOS run. It also keeps `secret_key: "ultrasecretkey"`, which SearXNG refuses to start with.

**inkling-2-mini (old search)**
- obsidian-todo: Contradicts itself on whether Tasks supports sub-checklist items: the table says it does, the text says a task can't carry sub-checklists.
- obsidian-todo: Says TaskNotes reaches web and mobile through 'mdbase Connect' with a sync account. I could not confirm this; the official listing only says there is a beta app on web and iPhone.
- obsidian-todo: Leaves out the Todoist sync and bridge plugins entirely, which matters for anyone moving gradually.
- ollama-release: Claims v0.40.18 is the latest stable release; v0.40.19 is the stable Latest release from 2026-11-26

**qwen3.8:27b (old search)**
- obsidian-todo: Leans almost entirely on TaskForge's own blog, a vendor source, and places TaskForge (a paid separate app) prominently next to the free plugins.
- obsidian-todo: Says Tasks 8.4 added the Column view; release notes show a columns view first appeared in 8.3.0. This is minor.
- ollama-release: Claims v0.40.18 is the latest stable release; v0.40.19 was published as stable (not a pre-release) on 2026-11-26 and is marked Latest on GitHub
- ollama-release: Wrongly says v0.40.19 exists only as a release candidate (v0.40.19-rc0)

## Caveats

- 12 questions: patterns are reliable, exact percentages are not (one answer = 8 points of trust rate).
- One judge (Claude Opus). Answers were anonymised and fact-checked, but the judge may still favour its own style.
- Local models used a self-hosted SearXNG; Claude used Anthropic's search. Part of any gap is search quality.
- Local models ran with thinking on and Thauma's limit of 3 search rounds per answer.
