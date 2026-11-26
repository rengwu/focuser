#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
if pgrep -x Focuser >/dev/null || pgrep -x FocuserFixture >/dev/null; then
  echo "An existing spike or fixture is running. Quit it before starting this test." >&2
  exit 1
fi
FOCUSER_SPIKE_BUILD_NUMBER=1 ./build.sh
codesign -dv --verbose=4 build/Focuser.app 2>&1 | sed -n 's/^CDHash=/Build 1 CDHash=/p'
swift build -c release --arch arm64 --product SwitchingFixture
bin="$(swift build -c release --arch arm64 --show-bin-path)"
fixture="build/FocuserFixture.app"
mkdir -p "$fixture/Contents/MacOS"
install -m 755 "$bin/SwitchingFixture" "$fixture/Contents/MacOS/FocuserFixture"
cp Info.plist "$fixture/Contents/Info.plist"
for entry in 'CFBundleExecutable FocuserFixture' 'CFBundleName FocuserFixture' 'CFBundleIdentifier local.focuser.fixture'; do
  read -r key value <<<"$entry"
  plutil -replace "$key" -string "$value" "$fixture/Contents/Info.plist"
done
plutil -remove NSScreenCaptureUsageDescription "$fixture/Contents/Info.plist"
codesign --force --sign - "$fixture"
codesign --verify --strict --deep "$fixture"
id="$(uuidgen)"
report="../../local/switching/selftest-$id.json"
launch_status=0
/usr/bin/open -gnW "$PWD/build/Focuser.app" --args "--selftest=$id" || launch_status=$?
if [[ ! -f "$report" ]]; then
  echo "The driver exited before writing a report (Launch Services status $launch_status)." >&2
  exit 1
fi
version="$(plutil -extract CFBundleVersion raw build/Focuser.app/Contents/Info.plist)"
codesign -dv --verbose=4 build/Focuser.app 2>&1 | sed -n "s/^CDHash=/Build $version CDHash=/p"
python3 - "$report" <<'PY'
from collections import Counter
from pathlib import Path
import json,sys
path=Path(sys.argv[1])
run=json.loads(path.read_text())
if run["termination"]=="starting":
    run["termination"]="driverExited"
    for row in run["cases"].values():
        if row["reason"]=="pending":
            row["reason"]="driverExited"
    temporary=path.with_suffix(".tmp")
    temporary.write_text(json.dumps(run,indent=2,sort_keys=True)+"\n")
    temporary.replace(path)
print(sys.argv[1])
print(dict(Counter(row['outcome'] for row in run['cases'].values())))
for name,row in sorted(run['cases'].items()):
    if row['outcome']=='Failed':
        print('Failed',name,row['numbers'])
print('Termination:',run['termination'])
raise SystemExit(1 if any(r['outcome']=='Failed' for r in run['cases'].values()) or run['termination']!='completed' else 0)
PY
