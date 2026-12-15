#!/bin/bash
# Builds "Another Notch.app" into build/. Usage: scripts/bundle.sh [debug|release]
set -euo pipefail
cd "$(dirname "$0")/.."
CONFIG="${1:-debug}"
# Release builds run on both Apple Silicon and Intel Macs.
ARCHS=(); [ "$CONFIG" = release ] && ARCHS=(--arch arm64 --arch x86_64)
swift build -c "$CONFIG" ${ARCHS[@]+"${ARCHS[@]}"} --product AnotherNotch
swift build -c "$CONFIG" ${ARCHS[@]+"${ARCHS[@]}"} --product MediaRemoteBridge
BIN="$(swift build -c "$CONFIG" ${ARCHS[@]+"${ARCHS[@]}"} --show-bin-path)/AnotherNotch"
APP="build/Another Notch.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/AnotherNotch"
cp Resources/Info.plist "$APP/Contents/Info.plist"
find Resources -type f ! -name Info.plist -exec cp {} "$APP/Contents/Resources/" \;
cp "$(dirname "$BIN")/libMediaRemoteBridge.dylib" "$APP/Contents/Resources/"
codesign --force --sign - "$APP"
echo "Built $APP"
if [ "$CONFIG" = release ]; then # the download on the Releases page, made fresh from this build
    rm -f build/Another-Notch.zip
    ditto -c -k --keepParent "$APP" build/Another-Notch.zip
    echo "Zipped build/Another-Notch.zip"
fi
