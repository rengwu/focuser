#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
version="$(cat VERSION)"
number="${FOCUSER_BUILD_NUMBER:-1}"
[[ "$number" =~ ^[1-9][0-9]*$ ]] || { echo "Expected a positive bundle version." >&2; exit 2; }
args=(-c release --arch arm64)
if [[ "${FOCUSER_BUILD_TESTING:-0}" == 1 ]]; then
  args+=(--scratch-path .build/testing -Xswiftc -DFOCUSER_TESTING)
fi
swift build "${args[@]}" --product Focuser
bin="$(swift build "${args[@]}" --show-bin-path)"
bundle="build/Focuser.app"
mkdir -p "$bundle/Contents/MacOS" "$bundle/Contents/Resources"
cp LICENSE "$bundle/Contents/Resources/LICENSE"
xcrun actool "$PWD/Icon/Focuser.icon" --compile "$PWD/$bundle/Contents/Resources" --platform macosx \
  --minimum-deployment-target 27.0 --target-device mac --app-icon Focuser \
  --output-partial-info-plist "$PWD/build/.icon-info.plist" --output-format human-readable-text >/dev/null
install -m 755 "$bin/Focuser" "$bundle/Contents/MacOS/Focuser.new"
mv -f "$bundle/Contents/MacOS/Focuser.new" "$bundle/Contents/MacOS/Focuser"
cp Info.plist "$bundle/Contents/Info.plist"
plutil -replace CFBundleVersion -string "$number" "$bundle/Contents/Info.plist"
plutil -replace CFBundleShortVersionString -string "$version" "$bundle/Contents/Info.plist"
codesign --force --sign - --requirements '=designated => identifier "local.focuser"' "$bundle"
codesign --verify --deep --strict -R='identifier "local.focuser"' "$bundle"
codesign -d -r- "$bundle"
if [[ "${FOCUSER_BUILD_TESTING:-0}" == 1 ]]; then
  swift build "${args[@]}" --product SwitchingFixture
  fixture="build/FocuserFixture.app"
  mkdir -p "$fixture/Contents/MacOS"
  install -m 755 "$bin/SwitchingFixture" "$fixture/Contents/MacOS/FocuserFixture.new"
  mv -f "$fixture/Contents/MacOS/FocuserFixture.new" "$fixture/Contents/MacOS/FocuserFixture"
  cp Info.plist "$fixture/Contents/Info.plist"
  plutil -replace CFBundleExecutable -string FocuserFixture "$fixture/Contents/Info.plist"
  plutil -replace CFBundleName -string FocuserFixture "$fixture/Contents/Info.plist"
  plutil -replace CFBundleIdentifier -string local.focuser.fixture "$fixture/Contents/Info.plist"
  plutil -remove NSScreenCaptureUsageDescription "$fixture/Contents/Info.plist"
  codesign --force --sign - "$fixture"
  codesign --verify --deep --strict "$fixture"
else
  if [[ -f build/FocuserFixture.app/Contents/Info.plist ]] &&
      [[ "$(plutil -extract CFBundleIdentifier raw build/FocuserFixture.app/Contents/Info.plist)" == local.focuser.fixture ]]; then
    rm -rf build/FocuserFixture.app
  fi
  temporary_archive="$(mktemp build/.Focuser.XXXXXX.zip)"
  trap 'rm -f "$temporary_archive"' EXIT
  ditto -c -k --norsrc --noextattr --keepParent "$bundle" "$temporary_archive"
  mv -f "$temporary_archive" build/Focuser.zip
  shasum -a 256 build/Focuser.zip
fi
