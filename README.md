<p align="center">
  <img src="docs/images/icon.png" width="128" alt="den app icon">
</p>

<h1 align="center">den</h1>

<p align="center">
  A native, floating AI launcher for macOS.<br>
  Press <kbd>⌥ Space</kbd> to ask a question over the app you’re using.
</p>

<p align="center">
  <a href="https://github.com/xndrpr/Thauma/releases/latest"><b>Download</b></a> ·
  macOS 26+ · Apple silicon · MIT license
</p>

<p align="center">
  <img src="docs/images/murmuration.webp" width="760" alt="The den launcher over a flock of birds at sunset, with a screenshot attached and the question “Is there a word for this?”">
</p>

den lives in the menu bar. Its floating chat panel works over full-screen apps,
and <kbd>Esc</kbd> puts it away. Chat with Ollama, Codex through a ChatGPT subscription,
Anthropic, or an OpenAI-compatible service.

## Features

<img src="docs/images/murmuration-answer.webp" width="420" align="right" alt="The den panel over Arclight shows the answer “A murmuration of starlings.”">

- **Instant.** The panel is built once and only shown and hidden: about 15–25 ms from hotkey to
  frame, about 25 MB of memory and zero CPU while idle.
- **Local and cloud models.** Ollama, Codex CLI, Anthropic, and any
  OpenAI-compatible endpoint: OpenAI, OpenRouter, LM Studio, vLLM, and others.
- **Model switcher.** <kbd>⌘K</kbd> fuzzy-searches every model from every provider.
- **Think when you want to.** Thinking is off by default for fast answers. <kbd>⌘T</kbd> turns it
  on for hard questions, using each provider's own control.
- **Web search.** <kbd>⌘S</kbd> lets the model search and read pages when it needs current
  information, and cite its sources.
- **Chat tools.** Choose existing macOS shortcuts in Settings. Review and approve each
  proposed run in the chat.
- **Screen context.** <kbd>⌥⇧Space</kbd> opens den and attaches a screenshot of the current display.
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

1. Download `den-<version>.dmg` from the [latest release](https://github.com/xndrpr/Thauma/releases/latest)
   and drag **den** into **Applications**.
2. den isn't notarized yet, so macOS blocks the first launch. Open it once, then choose
   **System Settings → Privacy & Security → Open Anyway**.
3. den appears as a sleeping cat in the menu bar. Press <kbd>⌥ Space</kbd>.

If you used Thauma, quit it before opening den. Your existing chats, settings and
Keychain entries carry over. Keep one copy of the app in Applications.

### Connect a model

- **Ollama (local, free):** install [Ollama](https://ollama.com) and pull a model, for example
  `ollama pull gpt-oss:20b`. den finds it automatically.
- **Codex with ChatGPT.** Install the [Codex CLI](https://developers.openai.com/codex/cli/)
  and run `codex login` with ChatGPT. Open **Settings → Codex** and click **Refresh**.
  Press <kbd>⌘K</kbd> and type “Codex” to choose a model. den lists models from the
  CLI catalog or offers the CLI default when the catalog is unavailable. Fast mode
  is optional and can use more of your subscription allowance. Codex replies appear
  when the CLI finishes the turn.
- **Anthropic:** den icon → Settings → Anthropic → paste your API key.
- **OpenAI-compatible:** den icon → Settings → Add Endpoint (presets for OpenAI, OpenRouter and LM Studio).

### Chat tools

Create a shortcut in Apple’s Shortcuts app that works without input, such as one
that pauses playback. Open **Settings → Chat tools → Choose shortcuts…**, add the
shortcut, and click **Save**. Ask den to pause the music. If the model proposes
the shortcut, check its name and click **Run shortcut** or **Cancel**.

Only enable shortcuts you trust. Each approval runs the saved shortcut through
`/usr/bin/shortcuts` by identifier. The model cannot pass command arguments.
den checks that the shortcut still has the same name and identifier before launch.
The shortcut itself can change, so review its actions in Shortcuts. Stopping den
while a shortcut is running may leave the shortcut running.

Choose the browser that opens links in answers under **Settings → Links**.

### Web search

Search needs a search engine. The recommended one is a self-hosted
[SearXNG](https://github.com/searxng/searxng): free, private, no API key. See
**[docs/searxng.md](docs/searxng.md)** for a 10-minute local setup. Brave Search (API key) and
DuckDuckGo (no key, but it often blocks automated queries) also work. Claude models use
Anthropic's built-in web search. Codex uses the CLI’s web search when Search is on.

## Keyboard shortcuts

| Shortcut | Action |
|---|---|
| <kbd>⌥ Space</kbd> | Show or hide den (configurable in Settings) |
| <kbd>⌥⇧Space</kbd> | Open den with a screenshot of the current display |
| <kbd>Return</kbd> | Send a message |
| <kbd>Esc</kbd> | Stop the answer; press again to hide |
| <kbd>⌘ .</kbd> | Stop the answer |
| <kbd>⌘ N</kbd> | New chat |
| <kbd>⌘ K</kbd> | Switch model |
| <kbd>⌘ T</kbd> | Thinking on/off |
| <kbd>⌘ S</kbd> | Web search on/off |
| <kbd>⌘ P</kbd> | Pin the panel (it stays open when you click elsewhere) |

Reopening within 10 minutes brings back your conversation; after that it starts fresh.

## Privacy

- Chat prompts go to the model provider you select. Chat web search uses the Search toggle.
- Codex sends the conversation and any attachments to OpenAI through your signed-in
  CLI. den starts an ephemeral, read-only session with shell and desktop tools disabled.
- Chat tools are off until you add a shortcut. Only enabled shortcut names are sent to
  the selected model. den discards shortcut output.
- Screen snapshots are attached to the draft and sent to the selected model when you submit it.
  Sent screenshots are stored with the conversation, like other attachments.
- API keys are stored in the macOS Keychain, never in files or preferences.
- den has no analytics or account system. Connected providers have their own privacy policies.

## Build from source

Requires macOS 26+ on Apple silicon and the Xcode Command Line Tools (full Xcode isn't needed).

```bash
git clone https://github.com/xndrpr/Thauma.git && cd Thauma
scripts/bundle.sh       # builds build/den.app
scripts/test.sh         # runs the unit tests
scripts/dmg.sh          # packages build/den-<version>.dmg
```

The bundle script uses the local Apple Development identity when there is exactly one.
Set `DEN_SIGN_IDENTITY` to select a specific certificate or `-` for an ad-hoc build.
The DMG script ad-hoc signs the packaged copy for distribution.

| Folder | What's in it |
|---|---|
| `Sources/ThaumaCore` | Providers (Ollama, Codex, Anthropic, OpenAI-compatible), SSE parsing, Keychain, markdown parser, syntax highlighter, web search. No UI. |
| `Sources/ThaumaUI` | SwiftUI views, the chat session, markdown rendering. |
| `Sources/Thauma` | The app: floating panel, global hotkey, menu bar item, settings. `Developer/` holds the performance probe and a headless mode. |

For development, `build/den.app/Contents/MacOS/den --ask "question" --search` runs one
question through the real chat pipeline in the terminal, without any UI.

## Roadmap

- Conversation history with search
- More settings: system prompt, panel width, default model
- Pasting images for vision models
- Faster rendering of very long answers

## License

[MIT](LICENSE) © 2026 Alexander
