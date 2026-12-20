#!/bin/bash
# Packages build/den.app into build/den-<version>.dmg (drag-to-Applications layout).
set -euo pipefail
cd "$(dirname "$0")/.."
APP=build/den.app
[ -d "$APP" ] || ./scripts/bundle.sh release
VERSION=$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" "$APP/Contents/Info.plist")
STAGE=$(mktemp -d)
trap 'rm -rf "$STAGE"' EXIT
cp -R "$APP" "$STAGE/"
# Keep the local development identity out of the public disk image.
codesign --force --timestamp=none --sign - "$STAGE/den.app"
codesign --verify --strict --deep "$STAGE/den.app"
ln -s /Applications "$STAGE/Applications"
OUT="build/den-$VERSION.dmg"
rm -f "$OUT"
hdiutil create -volname "den $VERSION" -srcfolder "$STAGE" -fs APFS -format ULFO -ov "$OUT" >/dev/null
echo "$OUT"
