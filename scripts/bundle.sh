#!/bin/bash
# Builds "Another Notch.app" into build/. Usage: scripts/bundle.sh [debug|release]
set -euo pipefail
cd "$(dirname "$0")/.."
CONFIG="${1:-debug}"
swift build -c "$CONFIG" --product AnotherNotch
swift build -c "$CONFIG" --product MediaRemoteBridge
BIN="$(swift build -c "$CONFIG" --show-bin-path)/AnotherNotch"
APP="build/Another Notch.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/AnotherNotch"
cp Resources/Info.plist "$APP/Contents/Info.plist"
find Resources -type f ! -name Info.plist -exec cp {} "$APP/Contents/Resources/" \;
cp "$(dirname "$BIN")/libMediaRemoteBridge.dylib" "$APP/Contents/Resources/"
codesign --force --sign - "$APP"
echo "Built $APP"
