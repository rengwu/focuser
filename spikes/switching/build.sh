#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
number="${FOCUSER_SPIKE_BUILD_NUMBER:-1}"
[[ "$number" =~ ^[1-9][0-9]*$ ]] || { echo "Expected a positive numeric bundle version." >&2; exit 2; }
swift build -c release --arch arm64 --product SwitchingSpike
bin="$(swift build -c release --arch arm64 --show-bin-path)"
bundle="build/Focuser.app"
mkdir -p "$bundle/Contents/MacOS"
install -m 755 "$bin/SwitchingSpike" "$bundle/Contents/MacOS/Focuser.new"
mv -f "$bundle/Contents/MacOS/Focuser.new" "$bundle/Contents/MacOS/Focuser"
cp Info.plist "$bundle/Contents/Info.plist"
plutil -replace CFBundleVersion -string "$number" "$bundle/Contents/Info.plist"
codesign --force --sign - --requirements '=designated => identifier "local.focuser"' "$bundle"
codesign --verify --deep --strict "$bundle"
codesign -d -r- "$bundle"
