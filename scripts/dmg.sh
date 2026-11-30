#!/bin/bash
# Packages build/Thauma.app into build/Thauma-<version>.dmg (drag-to-Applications layout).
set -euo pipefail
cd "$(dirname "$0")/.."
APP=build/Thauma.app
[ -d "$APP" ] || ./scripts/bundle.sh release
VERSION=$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" "$APP/Contents/Info.plist")
STAGE=$(mktemp -d)
trap 'rm -rf "$STAGE"' EXIT
cp -R "$APP" "$STAGE/"
ln -s /Applications "$STAGE/Applications"
OUT="build/Thauma-$VERSION.dmg"
rm -f "$OUT"
hdiutil create -volname "Thauma $VERSION" -srcfolder "$STAGE" -fs APFS -format ULFO -ov "$OUT" >/dev/null
echo "$OUT"
