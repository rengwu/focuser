#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
if pgrep -x Focuser >/dev/null || pgrep -x FocuserFixture >/dev/null; then
  echo "An existing switcher or fixture is running. Quit it before starting this test." >&2
  exit 1
fi
deadline=$(( $(date +%s) + 1800 ))
for attempt in 1 2 3 4; do
  FOCUSER_BUILD_TESTING=1 FOCUSER_BUILD_NUMBER=1 ./build.sh
  codesign -dv --verbose=4 build/Focuser.app 2>&1 | sed -n 's/^CDHash=/Build 1 CDHash=/p'
  id="$(uuidgen)"
  report="local/m2/selftest-$id.json"
  launch_status=0
  /usr/bin/open -gnW "$PWD/build/Focuser.app" --args "--selftest=$id" "--idle-until=$deadline" || launch_status=$?
  if [[ ! -f "$report" ]]; then
    echo "The driver exited before writing a report (Launch Services status $launch_status)." >&2
    exit 1
  fi
  termination="$(plutil -extract termination raw "$report")"
  if [[ "$termination" != interrupted || "$attempt" == 4 ]]; then break; fi
  echo "Input interrupted attempt $attempt. $report"
done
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
