#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
cat Sources/ThaumaUI/DenMark.swift scripts/make-icon.swift | swift -
