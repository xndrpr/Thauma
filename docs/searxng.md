# Local web search with SearXNG

[SearXNG](https://github.com/searxng/searxng) is a free, self-hosted metasearch engine. Running it
on your Mac gives Thauma (and other apps such as Open WebUI) web search with no API key and no
account. It uses about 150–250 MB of memory and no CPU while idle.

## 1. Install

SearXNG needs Python 3.11–3.13. (Very new Python versions may not have wheels for its
dependencies yet. `brew install python@3.12` works.)

```bash
mkdir -p ~/.searxng && cd ~/.searxng
git clone --depth 1 https://github.com/searxng/searxng.git src
python3.12 -m venv venv
./venv/bin/pip install -U pip setuptools wheel
./venv/bin/pip install -r src/requirements.txt
```

## 2. Configure

Create `~/.searxng/settings.yml`. It listens on your Mac only, with JSON output on, which
Thauma needs:

```yaml
use_default_settings: true
search:
  formats: [html, json]
server:
  bind_address: "127.0.0.1"
  port: 8888
  secret_key: "REPLACE-ME"   # e.g. the output of: python3 -c "import secrets; print(secrets.token_hex(32))"
  limiter: false             # local-only instance
  image_proxy: false
engines:
  - name: duckduckgo
    disabled: true           # tends to answer with CAPTCHAs
  - name: yahoo
    disabled: false
```

Which engines work changes over time as sites block automated traffic. Google CSE (on by
default) and Yahoo worked well when this guide was written. In SearXNG's web UI
(http://127.0.0.1:8888), **Preferences → Engines** shows them all, and searching with
`?engines=<name>&format=json` tests one at a time.

Then:

```bash
chmod 600 ~/.searxng/settings.yml
```

## 3. Run

To try it in the foreground:

```bash
cd ~/.searxng && SEARXNG_SETTINGS_PATH=$PWD/settings.yml PYTHONPATH=$PWD/src ./venv/bin/python -m searx.webapp
```

To start it automatically at login and restart it if it crashes, save this as
`~/Library/LaunchAgents/local.searxng.plist`, replacing `YOU` with your macOS username:

```xml
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>Label</key><string>local.searxng</string>
  <key>ProgramArguments</key>
  <array>
    <string>/Users/YOU/.searxng/venv/bin/python</string><string>-m</string><string>searx.webapp</string>
  </array>
  <key>WorkingDirectory</key><string>/Users/YOU/.searxng</string>
  <key>EnvironmentVariables</key>
  <dict>
    <key>SEARXNG_SETTINGS_PATH</key><string>/Users/YOU/.searxng/settings.yml</string>
    <key>PYTHONPATH</key><string>/Users/YOU/.searxng/src</string>
  </dict>
  <key>RunAtLoad</key><true/>
  <key>KeepAlive</key><dict><key>SuccessfulExit</key><false/></dict>
  <key>StandardOutPath</key><string>/Users/YOU/.searxng/searxng.log</string>
  <key>StandardErrorPath</key><string>/Users/YOU/.searxng/searxng.log</string>
</dict>
</plist>
```

```bash
launchctl bootstrap gui/$(id -u) ~/Library/LaunchAgents/local.searxng.plist
```

## 4. Connect Thauma

✦ → Settings → Web Search → **SearXNG**, URL `http://127.0.0.1:8888` → Save. In the launcher,
turn on **Search** (<kbd>⌘S</kbd>).

## Updating

Search engines change their pages, so update SearXNG every few weeks:

```bash
cd ~/.searxng && git -C src pull && ./venv/bin/pip install -r src/requirements.txt
launchctl kickstart -k gui/$(id -u)/local.searxng
```
