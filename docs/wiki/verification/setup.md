---
title: Verification setup
section: Verification
updated: 2026-12-07
---
# Verification setup

Run these commands from the Peekaboo repository root on macOS 27 with Swift 6.4 and the macOS SDK. The root package builds the public `PeekabooCore` library. Its Swift Testing target imports that library directly. No running Peekaboo instance, permissions or account is required for M1.

```sh
swift build -c release
swift test
swift test -c release
swift test --package-path spikes/switching --arch arm64
```

The last line runs the frozen spike's unit tests. Running the live switcher self-test is a separate operation described in the [switching record](../spikes/2026-11-27-switching.md). The core tests use synthetic window facts and geometry. Settings tests write a uniquely named UserDefaults suite, reopen it, and remove that domain on completion. SwiftPM build products stay under the ignored build directories.

The final Swift Testing summary gives the outcome. The layout test also prints the mean elapsed time for 300 layouts of 100 windows. Use the release run for the optimized measurement. A run record identifies the base revision, platform, compiler, SDK, configurations and the hash of the tested manifest, sources and tests. Save test logs and that identity under `docs/wiki/evidence/<run-id>/`.

Check the run record and offline reader from the same root. These paths assume the local jstack checkout is next to Peekaboo. The wiki builder is an ignored local copy of jstack's wiki asset.

```sh
node ../jstack/skills/verify-change/scripts/check-reports.mjs docs/wiki
node docs/wiki/_build.mjs
node docs/wiki/_build.mjs --check
```

## Runs

- [M1 core verification](runs/2026-11-27T000228Z-m1-core.md)
- [M1 owner bundle review](runs/2026-11-27T000559Z-m1-review-1.md)

## M2 app and live checks

The release build uses arm64, the bundle identifier `local.peekaboo` and the designated requirement below. The signed bundle stays at the same path between rebuilds. The production bundle contains the switcher. The testing build adds a signed fixture beside it and compiles the verification entry points into the switcher.

```sh
./build.sh
codesign --verify --deep --strict -R='identifier "local.peekaboo"' build/Peekaboo.app
PEEKABOO_BUILD_TESTING=1 ./build.sh
./selftest.sh
```

The self-test requires an unlocked idle macOS desktop, existing Accessibility and event-posting grants, a focused eligible window, and no running copy of Peekaboo or its fixture. Each attempt waits for 60 continuous seconds without HID keyboard, modifier, mouse, tablet or scroll events, then installs the guard and checks inactivity again. An interruption starts a fresh guarded attempt after the next idle interval. The script permits three retries and shares a 30-minute idle deadline across them. An exhausted wait records the outstanding cases as Untested. It launches through Launch Services and uses private pipes to disposable, child-owned fixture processes. A signed observer watches for untagged input and stops the run on interruption. The coordinator arms its crash custodian before posting a fixture key. At shutdown it releases pending keys and samples the HID key and modifier state for every key it posted. The cleanup case fails if the audit needs a repair or a key remains held. The custodian performs the release and writes its own numeric receipt if the coordinator exits unexpectedly. The busy-thread check posts plain Tab to the fixture with the tap alternately enabled and disabled during the same two-second main-thread blocks. It records 500 events per blocked condition, compares adjacent enabled/disabled pairs in counterbalanced order, and retains medians and p95s for every block. The point estimate and paired block-bootstrap interval describe the end-to-end difference. The in-tap measurement uses the same keyboard events. The driver opens and closes Mission Control, takes a worker through a deliberate eight-second process stop and rebuilds the testing bundle with version 2. A full-process freeze can hold the first plain fixture key until the system times the tap out. The script prints the JSON path under `local/m3` and returns nonzero when any measured case fails. Check both `termination` and individual outcomes. A later run rebuilds version 1 before testing.

For the separate idle check, build the testing bundle, quit running copies, and launch this command. A random per-run tag keeps ordinary shortcuts available during measurement. After settling for five seconds the app samples its own process CPU time, interrupt and package wakeups, and physical footprint over five minutes. It writes `local/m2/idle-<uuid>.json` and quits.

```sh
open -gnW build/Peekaboo.app --args "--measure-idle=$(uuidgen)"
```

For a human Mission Control comparison, run `tty` in a spare terminal and substitute that terminal's device below. Launch Services attributes the Accessibility check to the signed app. Direct invocation from a terminal can inherit the terminal's TCC responsibility. The inventory requires terminal stdout. Its labels include live titles and are for inspection on that terminal only.

```sh
open -n -g build/Peekaboo.app --stdout /dev/ttysNNN --stderr /dev/ttysNNN --args --inventory
```

[Feature map](../features/index.md)

[M2 switching verification](runs/2026-11-27T002004Z-m2-switching.md)

For the testing build’s matched idle control, add `--idle-control` after the `--measure-idle` argument. The normal launch holds the listener activity while allowing system sleep.

## Fixture input cleanup

Run each command separately on the idle fixture desktop. These cases turn pictures off before holding a modifier and an ordinary arrow key. Each uses the signed coordinator’s normal unwind path or its surviving custodian. Inspect `midHoldCleanup`, `cleanup` and the HID repair and remaining-key counts. The coordinator-crash case obtains its result from the custodian receipt.

```sh
./selftest.sh --cleanup-focus-loss
./selftest.sh --cleanup-interruption
./selftest.sh --cleanup-custodian-crash
./selftest.sh --cleanup-coordinator-crash
```

## M3 picture checks

```sh
./selftest.sh --pictures
./selftest.sh --pictures-memory-first
./selftest.sh --picture-display-memory
./selftest.sh --panel-renders
./selftest.sh --panel-level
./selftest.sh --indicator
```

These modes use the same guarded desktop and signed child fixtures. Run them separately. The first records timings and memory in `local/m3/selftest-<UUID>.json` and writes the app-owned panel renders under `local/m3/renders-<UUID>/`. The default picture suite runs both render sets and the 30-window batch before measuring idle after 100 held switches. The memory-first variant measures those 100 switches on a fresh worker, then runs the same heavy cases. The display-memory mode starts a fresh worker for each of the first two displays, places ten disposable windows there, and samples launch, icons, pictures and idle. The reports include dirty bytes by category from the macOS `footprint` tool. [Memory run](runs/2026-11-27T085751Z-m3-memory-review.md) The panel-only mode repeats the eleven view renders and six on-screen captures. The live renderer places the fixture windows on the built-in display (the primary display on a desktop Mac) and verifies the panel appears there. The fixture draws an opaque full-display gradient, white or black behind the panel. Each capture includes only the panel and the fixture backdrop, cropped to the panel frame. The driver measures the rendered text against nearby background pixels in each title of the same captured frame. The six minimum caption contrast ratios are in `livePanelRenders`. The denial case overrides the testing worker’s preflight result while preserving the system grant. On macOS 27 a granted process can still raise the direct-capture confirmation. M4 setup should give the user a live Peekaboo process in which to answer it. An old background confirmation can remain visible after its requester exits.

The panel-level test opens a floating palette and an app-modal alert in the disposable fixture. It checks the held switcher’s actual WindowServer order and bounds, then enters a fullscreen fixture Space on the second display and checks the panel there.

For the indicator, the observer samples both menu bars independently. Align the samples with `local/m3/indicator-<UUID>.txt`. The first field is monotonic uptime in nanoseconds. Phase markers include wall-clock time. The timeline contains fixture tile ordinals and covers quick switches, one hold, repeated holds and a final quiet interval. [M3 picture verification](runs/2026-11-27T012718Z-m3-pictures.md)

## M4 settings, setup and menu

Run the hidden renderer first. It uses AppKit with activation prohibited, an isolated defaults suite and a fixture permission and login provider. It captures the actual app-owned window frame and toolbar with view caching. The eight PNGs appear in the printed `local/m4/renders-<UUID>/` folder.

```sh
./selftest.sh --settings-renders
./selftest.sh --settings
```

The second command uses the existing idle-gated signed driver. Its JSON is at the printed `local/m3/selftest-<UUID>.json` path. It changes native controls, checks the next held switch and restores a left-out fixture. It presses the status item and **Settings…** through Accessibility, checks the previous fixture window regains focus after the close button and setup Done, and verifies a subsequent held switch. Both displays are needed to observe the display filter across displays.

For the hidden-icon reopen check, the script stages a signed copy of the testing executable at `local/m4/PeekabooPreferencesFixture.app`. Its distinct bundle identifier lets the frontmost fixture call `NSWorkspace.openApplication` and check the returned PID. The fixture keeps activation until Launch Services opens the running copy. This preferences worker uses the fixture permission provider and skips the switcher’s input tap. The driver exercises ⌘W through AppKit’s local menu dispatch, capture ownership across two windows, cancellation, late completion, retry and revocation. Inspect the eight `settings` cases, original focus at exit, and the guard and key cleanup. [Original M4 run](runs/2026-11-27T095811Z-m4-preferences.md) · [Review verification](runs/2026-11-27T133338Z-m4-preferences-review.md)

## M5 release preparation

```sh
./selftest.sh --glass-comparison
./selftest.sh --panel-renders
./selftest.sh --settings-renders
./build.sh
```

Run the signed Glass comparison on an available desktop. It captures the three strengths on gradient, white and black fixture backdrops in each appearance. Each capture includes 20 pt of surrounding wallpaper. Inspect the title contrast measured against nearby pixels in the same frame. The hidden renderer exercises the native Settings tabs and setup. The production build writes the local draft archive to `build/Peekaboo.zip` and prints its SHA-256. Test builds preserve that archive.

[Glass comparison](runs/2026-11-27T135946Z-m5-glass.md) · [Release preparation](runs/2026-11-27T134831Z-m5-release.md) · [Clean-install calibration](runs/2026-11-27T135628Z-m5-clean-install.md) · [Privacy inventory](runs/2026-11-27T134831Z-m5-privacy.md)

## M6 Settings and display checks

Run `swift test`, `swift test -c release`, then the two signed checks below. The hidden renderer writes fourteen PNGs under the printed `local/m6/renders-<UUID>/` path. They cover General, Appearance, Apps, Permissions, setup, recording and a rejected shortcut in each appearance.

```sh
./selftest.sh --settings-renders
./selftest.sh --settings
./build.sh
```

The live run requires the existing grants, an idle desktop and two displays for the placement cases. It changes controls in a disposable suite. When the driver posts input to Settings, it requires the registered worker process and the exact key window number. The permission and login actions use the fixture provider. Picture checks use real ScreenCaptureKit on owned surfaces.

Inspect the run’s exact focus, key cleanup and pointer restoration. Each custom shortcut records whether the host has that symbolic binding enabled, how many key-down events reached the fixture, and whether the chosen window gained focus. The mirrored run records the number of displays, captures and displayed pictures. An outside click must reach the fixture. For F13, the empty-list and stalled-inventory cases check that the original fixture receives both halves of a plain Space press. They also check that a late inventory cannot reopen the panel. [M6 verification](runs/2026-11-27T143821Z-m6-settings.md)

## M7 measurements and clean install

Build a production archive first. Run the signed checks one at a time with the desktop available.

```sh
./build.sh
./selftest.sh --clean-install
./selftest.sh --measure-switching
./selftest.sh --measure-retention
./selftest.sh
./selftest.sh --settings
./selftest.sh --settings-renders
```

The clean-install check extracts that archive into a fresh folder, checks its signature and designated requirement, and records Gatekeeper’s assessment. It passes temporary preferences to the production copy at launch. The guard verifies two eligible fixture windows, observes the exact switch, measures the production process over five idle minutes and checks termination and persistent defaults.

The measurement driver records the 80 ms delay separately from drawing time. It profiles matched 30-window sessions on one and two panels and measures each footprint after 100 held switches. It reads the footprint at one second and after the ten-second view retention interval. A final switch measures the main-thread work and first frame after rebuilding the hidden views. The lone function key has zero configured delay. On mirrored displays, the frame and selection timings include every visible panel. The picture trace distinguishes a tile filled from cache at reveal from a new capture delivered to the visible panels. The retention command keeps the same worker and ten windows through 100, 200 and 300 held sessions. It takes a VM snapshot at each checkpoint after the quiet interval, then checks the registered worker with leaks. It repeats on two panels. The three run records contain the production archive check, timing distributions, visible and idle memory, fixture-only demo and coverage boundaries. [Clean installation](runs/2026-11-27T151700Z-m7-clean-install.md) · [Measurements](runs/2026-11-27T151700Z-m7-measurements.md) · [Final regression](runs/2026-11-27T151700Z-m7-regression.md)

## Wrapped panel rows

Run `swift test` and `swift test -c release` for the layout and keyboard selection cases. On the idle desktop, `./selftest.sh --balanced-rows` creates three, ten and eleven disposable fixture windows on the built-in display. The driver renders a hidden panel from owned fixture pictures in a fixed order. For ten and eleven windows it also measures the first visible frame of a fresh worker, then 50 warm reveals with pictures off. Each timing sample checks the visible panel wrapped. The reported first-frame cost excludes the configured 80 ms delay. [M9 comparison and reference renders](runs/2026-12-06T181700Z-m9-balanced-rows.md)
