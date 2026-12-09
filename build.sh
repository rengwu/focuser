#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
version="$(cat VERSION)"
number="${PEEKABOO_BUILD_NUMBER:-1}"
[[ "$number" =~ ^[1-9][0-9]*$ ]] || { echo "Expected a positive bundle version." >&2; exit 2; }
args=(-c release --arch arm64)
if [[ "${PEEKABOO_BUILD_TESTING:-0}" == 1 ]]; then
  args+=(--scratch-path .build/testing -Xswiftc -DPEEKABOO_TESTING)
fi
swift build "${args[@]}" --product Peekaboo
bin="$(swift build "${args[@]}" --show-bin-path)"
bundle="build/Peekaboo.app"
mkdir -p "$bundle/Contents/MacOS" "$bundle/Contents/Resources"
cp LICENSE "$bundle/Contents/Resources/LICENSE"
xcrun actool "$PWD/Icon/Peekaboo.icon" --compile "$PWD/$bundle/Contents/Resources" --platform macosx \
  --minimum-deployment-target 27.0 --target-device mac --app-icon Peekaboo \
  --output-partial-info-plist "$PWD/build/.icon-info.plist" --output-format human-readable-text >/dev/null
install -m 755 "$bin/Peekaboo" "$bundle/Contents/MacOS/Peekaboo.new"
mv -f "$bundle/Contents/MacOS/Peekaboo.new" "$bundle/Contents/MacOS/Peekaboo"
cp Info.plist "$bundle/Contents/Info.plist"
plutil -replace CFBundleVersion -string "$number" "$bundle/Contents/Info.plist"
plutil -replace CFBundleShortVersionString -string "$version" "$bundle/Contents/Info.plist"
codesign --force --sign - --requirements '=designated => identifier "local.peekaboo"' "$bundle"
codesign --verify --deep --strict -R='identifier "local.peekaboo"' "$bundle"
codesign -d -r- "$bundle"
if [[ "${PEEKABOO_BUILD_TESTING:-0}" == 1 ]]; then
  swift build "${args[@]}" --product SwitchingFixture
  fixture="build/PeekabooFixture.app"
  mkdir -p "$fixture/Contents/MacOS"
  install -m 755 "$bin/SwitchingFixture" "$fixture/Contents/MacOS/PeekabooFixture.new"
  mv -f "$fixture/Contents/MacOS/PeekabooFixture.new" "$fixture/Contents/MacOS/PeekabooFixture"
  cp Info.plist "$fixture/Contents/Info.plist"
  plutil -replace CFBundleExecutable -string PeekabooFixture "$fixture/Contents/Info.plist"
  plutil -replace CFBundleName -string PeekabooFixture "$fixture/Contents/Info.plist"
  plutil -replace CFBundleIdentifier -string local.peekaboo.fixture "$fixture/Contents/Info.plist"
  plutil -remove NSScreenCaptureUsageDescription "$fixture/Contents/Info.plist"
  codesign --force --sign - "$fixture"
  codesign --verify --deep --strict "$fixture"
else
  if [[ -f build/PeekabooFixture.app/Contents/Info.plist ]] &&
      [[ "$(plutil -extract CFBundleIdentifier raw build/PeekabooFixture.app/Contents/Info.plist)" == local.peekaboo.fixture ]]; then
    rm -rf build/PeekabooFixture.app
  fi
  temporary_archive="$(mktemp build/.Peekaboo.XXXXXX.zip)"
  trap 'rm -f "$temporary_archive"' EXIT
  ditto -c -k --norsrc --noextattr --keepParent "$bundle" "$temporary_archive"
  mv -f "$temporary_archive" build/Peekaboo.zip
  shasum -a 256 build/Peekaboo.zip
fi
