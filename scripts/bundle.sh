#!/bin/bash
# Builds den and assembles build/den.app. Usage: scripts/bundle.sh [release|debug]
set -euo pipefail
cd "$(dirname "$0")/.."
CONFIG="${1:-release}"
swift build -c "$CONFIG" --arch arm64
BIN="$(swift build -c "$CONFIG" --arch arm64 --show-bin-path)"

# A different ad-hoc signature on every rebuild can invalidate macOS privacy grants.
# Pick a unique local development identity, never a distribution certificate.
DEST="build/den.app"
IDENTITY="${DEN_SIGN_IDENTITY:-}"
if [[ -z "$IDENTITY" ]]; then
    candidates="$(security find-identity -v -p codesigning | awk '/"Apple Development:/ {print $2}' | sort -u)"
    if [[ -n "$candidates" && "$candidates" != *$'\n'* ]]; then
        IDENTITY="$candidates"
    elif [[ -d "$DEST" ]] && codesign -dv --verbose=2 "$DEST" 2>&1 | grep -q '^Authority='; then
        echo "Set DEN_SIGN_IDENTITY to keep the existing signing identity, or '-' to explicitly use ad-hoc signing." >&2
        exit 1
    else
        echo "No unique Apple Development identity. Ad-hoc builds may need Accessibility access again." >&2
        IDENTITY="-"
    fi
fi

# Keep the working copy intact until the new signature has been verified.
mkdir -p build
STAGE="$(mktemp -d build/.den.XXXXXX)"
trap 'rm -rf "$STAGE"' EXIT
APP="$STAGE/den.app"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN/Thauma" "$APP/Contents/MacOS/den"
cp Resources/Info.plist "$APP/Contents/Info.plist"
cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
[ -f Resources/model-ratings.json ] && cp Resources/model-ratings.json "$APP/Contents/Resources/model-ratings.json"
for b in "$BIN"/*.bundle; do [ -e "$b" ] && cp -R "$b" "$APP/Contents/Resources/"; done
codesign --force --timestamp=none --sign "$IDENTITY" "$APP"
codesign --verify --strict "$APP"
rm -rf "$DEST"
mv "$APP" "$DEST"
echo "Built $DEST"
