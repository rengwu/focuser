#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
if pgrep -x Peekaboo >/dev/null || pgrep -x PeekabooFixture >/dev/null; then
  echo "An existing switcher or fixture is running. Quit it before starting this test." >&2
  exit 1
fi
mode="${1:-}"
case "$mode" in ""|--recency|--picture-fade|--outside-click|--icon-panel|--hold-panel|--balanced-rows|--glass-comparison|--measure-switching|--measure-retention|--clean-install|--settings|--settings-renders|--pictures|--pictures-memory-first|--picture-display-memory|--panel-level|--panel-renders|--indicator|--cleanup-focus-loss|--cleanup-custodian-crash|--cleanup-coordinator-crash|--cleanup-interruption) ;; *) echo "Usage: ./selftest.sh [--recency|--picture-fade|--outside-click|--icon-panel|--hold-panel|--balanced-rows|--glass-comparison|--measure-switching|--measure-retention|--clean-install|--settings|--settings-renders|--pictures|--pictures-memory-first|--picture-display-memory|--panel-level|--panel-renders|--indicator|--cleanup-{focus-loss,interruption,custodian-crash,coordinator-crash}]" >&2; exit 2 ;; esac
if [[ "$mode" == "--clean-install" && ! -f build/Peekaboo.zip ]]; then
  echo "Run ./build.sh to create the production archive to check." >&2
  exit 1
fi
if [[ "$mode" == "--settings-renders" ]]; then
  PEEKABOO_BUILD_TESTING=1 ./build.sh
  exec build/Peekaboo.app/Contents/MacOS/Peekaboo "--settings-renders=$(uuidgen)"
fi
mkdir -p local/m3
deadline=$(( $(date +%s) + 1800 ))
for attempt in 1 2 3 4; do
  PEEKABOO_BUILD_TESTING=1 PEEKABOO_BUILD_NUMBER=1 ./build.sh
  codesign -dv --verbose=4 build/Peekaboo.app 2>&1 | sed -n 's/^CDHash=/Build 1 CDHash=/p'
  if [[ -z "$mode" || "$mode" == "--settings" ]]; then
    # Launch Services resolves running apps by bundle identifier. The signed
    # coordinator already uses local.peekaboo, so give its UI-only child one
    # distinct identity. Both run the same testing executable.
    ui="local/m4/PeekabooPreferencesFixture.app/Contents"
    mkdir -p "$ui/MacOS"
    install -m 755 build/Peekaboo.app/Contents/MacOS/Peekaboo "$ui/MacOS/Peekaboo.new"
    mv -f "$ui/MacOS/Peekaboo.new" "$ui/MacOS/Peekaboo"
    cp build/Peekaboo.app/Contents/Info.plist "$ui/Info.plist"
    plutil -replace CFBundleIdentifier -string local.peekaboo.preferences-fixture "$ui/Info.plist"
    codesign --force --sign - "${ui%/Contents}"
    codesign --verify --deep --strict "${ui%/Contents}"
  fi
  id="$(uuidgen)"
  if [[ "$mode" == "--clean-install" ]]; then
    install_root="local/m7/install-$id"
    mkdir -p local/m7
    mkdir "$install_root"
    shasum -a 256 build/Peekaboo.zip
    ditto -x -k build/Peekaboo.zip "$install_root"
    installed="$install_root/Peekaboo.app"
    codesign --verify --deep --strict --verbose=2 -R='identifier "local.peekaboo"' "$installed"
    codesign -d -r- "$installed"
    if xattr -p com.apple.quarantine "$installed" >/dev/null 2>&1; then
      echo "Extracted bundle carries a quarantine attribute." >&2
      exit 1
    fi
    echo "Quarantine attribute absent"
    spctl_status=0
    spctl --assess --type execute --verbose=2 "$installed" || spctl_status=$?
    echo "spctl exit $spctl_status"
  fi
  report="local/m3/selftest-$id.json"
  launch_status=0
  if [[ "$mode" == "--indicator" ]]; then
    timeline="local/m3/indicator-$id.txt"
    touch "$timeline"
    echo "Uptime nanoseconds, session, event, tile ordinal. Live timeline in $timeline"
    tail -n +1 -f "$timeline" &
    monitor=$!
    trap 'kill "$monitor" 2>/dev/null || true' EXIT
  fi
  /usr/bin/open -gnW "$PWD/build/Peekaboo.app" --args "--selftest=$id" "--idle-until=$deadline" "$mode" || launch_status=$?
  if [[ "$mode" == "--indicator" ]]; then
    kill "$monitor" 2>/dev/null || true
    wait "$monitor" 2>/dev/null || true
    trap - EXIT
    cat "$timeline"
  fi
  if [[ ! -f "$report" ]]; then
    echo "The driver exited before writing a report (Launch Services status $launch_status)." >&2
    exit 1
  fi
  termination="$(plutil -extract termination raw "$report")"
  if [[ "$termination" != interrupted || "$attempt" == 4 ]]; then break; fi
  echo "Input interrupted attempt $attempt. $report"
done
version="$(plutil -extract CFBundleVersion raw build/Peekaboo.app/Contents/Info.plist)"
codesign -dv --verbose=4 build/Peekaboo.app 2>&1 | sed -n "s/^CDHash=/Build $version CDHash=/p"
python3 - "$report" "$mode" <<'PY'
from collections import Counter
from pathlib import Path
import json,sys,time
path=Path(sys.argv[1])
run=json.loads(path.read_text())
# A coordinator killed mid-hold cannot write its own final report. The signed
# custodian survives EOF and independently samples the keys it was armed for.
if run["termination"]=="starting":
    receipt = path.with_name(path.name.replace("selftest-", "custodian-"))
    for _ in range(100):
        if receipt.exists(): break
        time.sleep(.05)
    if receipt.exists():
        numbers=json.loads(receipt.read_text())
        passed=numbers["remainingCount"]==0 and numbers["repairCount"]==0
        run["cases"]["cleanup"]={"outcome":"Passed" if passed else "Failed","reason":"custodianAfterEOF","numbers":numbers}
        if sys.argv[2]=="--cleanup-coordinator-crash" and run["phase"]=="midHold-coordinator-crash":
            verified=passed and numbers["pending"]>=2 and numbers["armed"]>=3
            run["cases"]["midHoldCleanup"]={"outcome":"Passed" if verified else "Failed","reason":"coordinatorCrash","numbers":numbers}
            if verified: run["termination"]="completed"
    else:
        run["cases"]["cleanup"]={"outcome":"Untested","reason":"noCustodianReceipt","numbers":{}}
    path.write_text(json.dumps(run,indent=2,sort_keys=True)+"\n")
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
