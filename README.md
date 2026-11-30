# Thauma

A native floating AI launcher for macOS 26+. Press a hotkey, a Liquid Glass bar appears over whatever you're doing (full-screen apps included), and answers stream in right there. Menu bar only: no Dock icon, no Electron, no web views.

## Features

- **Glass launcher** – non-activating `NSPanel` that joins all Spaces; ⌥Space by default (configurable). Esc stops a running answer, then hides. ⌘P pins it.
- **Providers** – Ollama (local, auto-detected), Anthropic Messages API, and any OpenAI-compatible endpoint (OpenAI, OpenRouter, LM Studio, …). API keys live only in the Keychain.
- **⌘K model switcher** – fuzzy search across every provider's models.
- **Think toggle (⌘T)** – off by default for fast first tokens; maps to each provider's own control (Ollama `think`, Anthropic effort/adaptive thinking, OpenAI `reasoning_effort`, gpt-oss effort levels).
- **Web search (⌘S)** – the model calls a `web_search` tool when it needs current information; answers cite sources. Uses a self-hosted SearXNG (recommended), Brave Search API, or DuckDuckGo. Claude uses Anthropic's server-side search.
- **Markdown** – headings, lists, tables, quotes, and syntax-highlighted code blocks with a copy button; streamed text fades in.
- **Fast** – the panel is pre-built and only shown/hidden (~15–25 ms hotkey to frame), ~25 MB idle, no timers or polling while hidden. Local models are warmed up while you type.

## Build

Requires macOS 26+ on Apple Silicon. Builds with SwiftPM and the Command Line Tools (Xcode not required). No third-party dependencies.

```bash
scripts/bundle.sh          # builds build/Thauma.app (ad-hoc signed)
scripts/dmg.sh             # packages build/Thauma-<version>.dmg
scripts/test.sh            # unit tests (swift-testing)
```

Developer tool: `build/Thauma.app/Contents/MacOS/Thauma --ask "question" [--model <name>] [--search] [--think]` runs one turn in the terminal without UI.

## Layout

- `Sources/ThaumaCore` – providers (Ollama, Anthropic, OpenAI-compatible), SSE parsing, Keychain, markdown parser, syntax highlighter, web search, fuzzy matching. No UI.
- `Sources/ThaumaUI` – SwiftUI views, chat session, markdown rendering.
- `Sources/Thauma` – AppKit shell: panel, hotkey, menu bar item, settings.

## Status

v0.1. Not yet: conversation history and the remaining settings. Streaming performance on very long, code-heavy answers still needs tuning.
