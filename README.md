<p align="center">
  <img src="docs/images/icon.png" width="128" alt="Thauma app icon">
</p>

<h1 align="center">Thauma</h1>

<p align="center">
  A native, floating AI launcher for macOS.<br>
  Press <kbd>⌥ Space</kbd>, ask, and the answer streams in right over whatever you're doing.
</p>

<p align="center">
  <a href="https://github.com/xndrpr/Thauma/releases/latest"><b>Download</b></a> ·
  macOS 26+ · Apple silicon · MIT license
</p>

<p align="center">
  <img src="docs/images/launcher.png" width="760" alt="The Thauma launcher: a Liquid Glass input bar with model, Think and Search pills">
</p>

Thauma is a menu bar app: no Dock icon, no window to manage, no Electron. A Liquid Glass bar appears
over any app (full-screen ones included), answers stream in as you watch, and <kbd>Esc</kbd> puts it
away. It works with local models through Ollama and with cloud models from Anthropic or any
OpenAI-compatible service.

## Features

<img src="docs/images/markdown.png" width="420" align="right" alt="A streamed answer with a highlighted Swift code block and a table">

- **Instant.** The panel is built once and only shown and hidden: about 15–25 ms from hotkey to
  frame, about 25 MB of memory and zero CPU while idle.
- **Local and cloud models.** Ollama (detected automatically), Anthropic, and any
  OpenAI-compatible endpoint: OpenAI, OpenRouter, LM Studio, vLLM, and others.
- **Model switcher.** <kbd>⌘K</kbd> fuzzy-searches every model from every provider.
- **Think when you want to.** Thinking is off by default for fast answers. <kbd>⌘T</kbd> turns it
  on for hard questions, using each provider's own control.
- **Web search.** <kbd>⌘S</kbd> lets the model search and read pages when it needs current
  information, and cite its sources.
- **Screen context.** <kbd>⌘⇧Space</kbd> opens Thauma and attaches a screenshot of the current display.
  Use the camera button to refresh it, or enable **Capture Screen on Open** in the menu bar
  for vision-capable models. macOS asks for screen recording permission on first use.
- **Proper markdown.** Headings, lists, tables, quotes, and syntax-highlighted code blocks with
  a copy button. New text fades in as it streams.
- **Native.** SwiftUI and AppKit with no third-party dependencies. API keys are stored only in
  your Keychain.

<br clear="right">

<p align="center">
  <img src="docs/images/web-search.png" width="760" alt="A web search answer with a citation and source links">
</p>

## Install

1. Download `Thauma-<version>.dmg` from the [latest release](https://github.com/xndrpr/Thauma/releases/latest)
   and drag **Thauma** into **Applications**.
2. Thauma isn't notarized yet, so macOS blocks the first launch. Open it once, then choose
   **System Settings → Privacy & Security → Open Anyway**.
3. Thauma appears as ✦ in the menu bar. Press <kbd>⌥ Space</kbd>.

### Connect a model

- **Ollama (local, free):** install [Ollama](https://ollama.com) and pull a model, for example
  `ollama pull gpt-oss:20b`. Thauma finds it automatically.
- **Anthropic:** ✦ → Settings → Anthropic → paste your API key.
- **OpenAI-compatible:** ✦ → Settings → Add Endpoint (presets for OpenAI, OpenRouter and LM Studio).

### Web search

Search needs a search engine. The recommended one is a self-hosted
[SearXNG](https://github.com/searxng/searxng): free, private, no API key. See
**[docs/searxng.md](docs/searxng.md)** for a 10-minute local setup. Brave Search (API key) and
DuckDuckGo (no key, but it often blocks automated queries) also work. Claude models use
Anthropic's built-in web search instead.

## Keyboard shortcuts

| Shortcut | Action |
|---|---|
| <kbd>⌥ Space</kbd> | Show or hide Thauma (configurable in Settings) |
| <kbd>⌘⇧Space</kbd> | Open Thauma with a screenshot of the current display |
| <kbd>Return</kbd> | Send |
| <kbd>Esc</kbd> | Stop the answer; press again to hide |
| <kbd>⌘ .</kbd> | Stop the answer |
| <kbd>⌘ N</kbd> | New chat |
| <kbd>⌘ K</kbd> | Switch model |
| <kbd>⌘ T</kbd> | Thinking on/off |
| <kbd>⌘ S</kbd> | Web search on/off |
| <kbd>⌘ P</kbd> | Pin the panel (it stays open when you click elsewhere) |

Reopening within 10 minutes brings back your conversation; after that it starts fresh.

## Privacy

- Your prompts go only to the model provider you select. With Ollama, nothing leaves your Mac.
- Web search sends only the model's search queries to the search engine you configure, and only
  when Search is on.
- Screen snapshots are attached to the draft and sent to the selected model when you submit it.
  Sent screenshots are stored with the conversation, like other attachments.
- API keys are stored in the macOS Keychain, never in files or preferences.
- No analytics, telemetry or accounts.

## Build from source

Requires macOS 26+ on Apple silicon and the Xcode Command Line Tools (full Xcode isn't needed).

```bash
git clone https://github.com/xndrpr/Thauma.git && cd Thauma
scripts/bundle.sh       # builds build/Thauma.app
scripts/test.sh         # runs the unit tests
scripts/dmg.sh          # packages build/Thauma-<version>.dmg
```

| Folder | What's in it |
|---|---|
| `Sources/ThaumaCore` | Providers (Ollama, Anthropic, OpenAI-compatible), SSE parsing, Keychain, markdown parser, syntax highlighter, web search. No UI. |
| `Sources/ThaumaUI` | SwiftUI views, the chat session, markdown rendering. |
| `Sources/Thauma` | The app: floating panel, global hotkey, menu bar item, settings. `Developer/` holds the performance probe and a headless mode. |

For development, `build/Thauma.app/Contents/MacOS/Thauma --ask "question" --search` runs one
question through the real chat pipeline in the terminal, without any UI.

## Roadmap

- Conversation history with search
- More settings: system prompt, panel width, default model
- Pasting images for vision models
- Faster rendering of very long answers

## License

[MIT](LICENSE) © 2026 Alexander
