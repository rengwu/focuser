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
