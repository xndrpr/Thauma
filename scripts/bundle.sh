#!/bin/bash
# Builds Thauma and assembles build/Thauma.app (ad-hoc signed). Usage: scripts/bundle.sh [release|debug]
set -euo pipefail
cd "$(dirname "$0")/.."
CONFIG="${1:-release}"
swift build -c "$CONFIG" --arch arm64
BIN="$(swift build -c "$CONFIG" --arch arm64 --show-bin-path)"
APP="build/Thauma.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN/Thauma" "$APP/Contents/MacOS/Thauma"
cp Resources/Info.plist "$APP/Contents/Info.plist"
cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
[ -f Resources/model-ratings.json ] && cp Resources/model-ratings.json "$APP/Contents/Resources/model-ratings.json"
for b in "$BIN"/*.bundle; do [ -e "$b" ] && cp -R "$b" "$APP/Contents/Resources/"; done
codesign --force --sign - "$APP"
echo "Built $APP"
