#!/bin/bash
# 사용법: scripts/build.sh [Debug|Release]
# 결과물: build/Build/Products/<Config>/FakeLock.app
set -euo pipefail
cd "$(dirname "$0")/.."
CONFIG="${1:-Debug}"

command -v xcodegen >/dev/null || { echo "xcodegen이 필요해요: brew install xcodegen" >&2; exit 1; }
xcodegen generate --quiet
xcodebuild -project FakeLock.xcodeproj -scheme FakeLock -configuration "$CONFIG" \
  -destination 'platform=macOS,arch=arm64' -derivedDataPath build build | tail -n 3
echo "→ $(pwd)/build/Build/Products/$CONFIG/FakeLock.app"
