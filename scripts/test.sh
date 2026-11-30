#!/bin/bash
# Runs unit tests. With only the Command Line Tools (no Xcode), incremental builds sometimes lose
# track of the swift-testing macro plugin, so its location is passed to the compiler explicitly.
# Uses its own scratch dir, apart from the app bundle build.
set -euo pipefail
cd "$(dirname "$0")/.."
PLUGINS="$(dirname "$(xcrun --find swift)")/../lib/swift/host/plugins/testing"
swift test --scratch-path .build-tests -Xswiftc -plugin-path -Xswiftc "$PLUGINS" "$@"
