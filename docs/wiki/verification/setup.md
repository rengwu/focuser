---
title: Verification setup
section: Verification
updated: 2026-11-27
---
# Verification setup

Run these commands from the Focuser repository root on macOS 27 with Swift 6.4 and the macOS SDK. The root package builds the public `FocuserCore` library. Its Swift Testing target imports that library directly. No running Focuser instance, permissions or account is required for M1.

```sh
swift build -c release
swift test
swift test -c release
swift test --package-path spikes/switching --arch arm64
```

The last line runs the frozen spike's unit tests. Running the live switcher self-test is a separate operation described in the [switching record](../spikes/2026-11-27-switching.md). The core tests use synthetic window facts and geometry. Settings tests write a uniquely named UserDefaults suite, reopen it, and remove that domain on completion. SwiftPM build products stay under the ignored build directories.

The final Swift Testing summary gives the outcome. The layout test also prints the mean elapsed time for 300 layouts of 100 windows. Use the release run for the optimized measurement. A run record identifies the base revision, platform, compiler, SDK, configurations and the hash of the tested manifest, sources and tests. Save test logs and that identity under `docs/wiki/evidence/<run-id>/`.

Check the run record and offline reader from the same root. These paths assume the local jstack checkout is next to Focuser. The wiki builder is an ignored local copy of jstack's wiki asset.

```sh
node ../jstack/skills/verify-change/scripts/check-reports.mjs docs/wiki
node docs/wiki/_build.mjs
node docs/wiki/_build.mjs --check
```

## Runs

- [M1 core verification](runs/2026-11-27T000228Z-m1-core.md)
- [M1 owner bundle review](runs/2026-11-27T000559Z-m1-review-1.md)

## M2 app and live checks

The release build uses arm64, the bundle identifier `local.focuser` and the designated requirement below. The signed bundle stays at the same path between rebuilds. The production bundle contains the switcher. The testing build adds a signed fixture beside it and compiles the verification entry points into the switcher.

```sh
./build.sh
codesign --verify --deep --strict -R='identifier "local.focuser"' build/Focuser.app
FOCUSER_BUILD_TESTING=1 ./build.sh
./selftest.sh
```

The self-test requires an unlocked idle macOS desktop, existing Accessibility and event-posting grants, a focused eligible window, and no running copy of Focuser or its fixture. Each attempt waits for 60 continuous seconds without HID keyboard, modifier, mouse, tablet or scroll events, then installs the guard and checks inactivity again. An interruption starts a fresh guarded attempt after the next idle interval. The script permits three retries and shares a 30-minute idle deadline across them. An exhausted wait records the outstanding cases as Untested. It launches through Launch Services and uses private pipes to disposable, child-owned fixture processes. A signed observer watches for untagged input, aborts on interruption and releases held modifiers. The custodian provides crash cleanup. The busy-thread check posts plain Tab to the fixture with the tap alternately enabled and disabled during the same two-second main-thread blocks. It records 500 events per blocked condition, compares adjacent enabled/disabled pairs in counterbalanced order, and retains medians and p95s for every block. The point estimate and paired block-bootstrap interval describe the end-to-end difference. The in-tap measurement uses the same keyboard events. The driver opens and closes Mission Control, takes a worker through a deliberate eight-second process stop and rebuilds the testing bundle with version 2. A full-process freeze can hold the first plain fixture key until the system times the tap out. The script prints the JSON path under `local/m2` and returns nonzero when any measured case fails. Check both `termination` and individual outcomes. A later run rebuilds version 1 before testing.

For the separate idle check, build the testing bundle, quit running copies, and launch this command. A random per-run tag keeps ordinary shortcuts available during measurement. After settling for five seconds the app samples its own process CPU time, interrupt and package wakeups, and physical footprint over five minutes. It writes `local/m2/idle-<uuid>.json` and quits.

```sh
open -gnW build/Focuser.app --args "--measure-idle=$(uuidgen)"
```

For a human Mission Control comparison, run `tty` in a spare terminal and substitute that terminal's device below. Launch Services attributes the Accessibility check to the signed app. Direct invocation from a terminal can inherit the terminal's TCC responsibility. The inventory requires terminal stdout. Its labels include live titles and are for inspection on that terminal only.

```sh
open -n -g build/Focuser.app --stdout /dev/ttysNNN --stderr /dev/ttysNNN --args --inventory
```

[Feature map](../features/index.md)

[M2 switching verification](runs/2026-11-27T002004Z-m2-switching.md)

For the testing build’s matched idle control, add `--idle-control` after the `--measure-idle` argument. The normal launch holds the listener activity while allowing system sleep.
