---
title: M16 window activity and glass
section: Verification
updated: 2026-12-07
result: Passed
---
# M16 window activity and glass

Drawing Clear glass as active raised its stripe contrast to 89.6% in both appearances. Making Focuser’s nonactivating panel key produced the same pixels as forcing its main appearance through the private window selector. Only the private treatment preserved keyboard input to the underlying fixture window. The production default remains pending the user’s visual choice.

## Rim measurements

Each cell gives stripe contrast retained and displacement 1.5 pt inside the straight upper rim. The system ⌘Tab reference in light appearance retained 74.7% with a displacement of 16.6 pt. The dark system reference covers the timetable only. The signed worker rendered the same icon panel and three fixture captions on the timetable and diagonal stripes for every condition. [Reference and measurement method](2026-12-07T090251Z-m16-public-glass.md)

| Material and appearance | As now | Public key panel | Forced main appearance |
| --- | ---: | ---: | ---: |
| Clear light | 37.5%, 35.5 pt | 89.6%, 35.4 pt | 89.6%, 35.4 pt |
| Clear dark | 39.6%, 35.5 pt | 89.6%, 35.4 pt | 89.6%, 35.4 pt |
| Regular light | 29.5%, 19.2 pt | 26.0%, 13.0 pt | 26.0%, 13.0 pt |
| Regular dark | 31.2%, 19.1 pt | 25.7%, 10.8 pt | 25.7%, 10.8 pt |

At 22 pt inside the upper edge, active-looking Clear transmitted 95.0% of stripe contrast against native light’s 73.3%. It also reduced the minimum dark caption contrast on the timetable from 3.56∶1 to 2.13∶1. Dark Regular went from 4.32∶1 to 4.03∶1. For both styles and appearances, every pixel matched between the public key and private appearance captures on both fixtures.

## Focus and input

Each condition started in a fresh worker. The public treatment allowed the borderless nonactivating panel to become key and called `makeKeyAndOrderFront`. The private treatment checked `responds(to:)` and called `_setForceMainAppearance:` with true. The coordinator sampled the frontmost application, original fixture window, panel key state, active application state and system-wide focused accessibility element before and after a tagged F13 keystroke. The experimental input tap passed this one key through so the receiving app could count it. The original fixture or Focuser consumed it locally. [mygo issue 598](https://github.com/egoist/mygo/issues/598) · [Ziggurat PR 105](https://github.com/daidr/ziggurat/pull/105)

| Condition | Frontmost app and its own key window | Panel and Focuser state | System-wide AX focus | Recipient of the test keystroke |
| --- | --- | --- | --- | --- |
| As now | Original fixture and window | Non-key, inactive | Fixture | Original fixture window, 4 of 4 |
| Public key panel | Original fixture and window | Key, active | Focuser | Focuser, 4 of 4 |
| Forced main appearance | Original fixture and window | Non-key, inactive | Fixture | Original fixture window, 4 of 4 |

The signed experiment ran on macOS 27.0 build 26A5368g, arm64, at 2× with Swift 6.4.2 and SDK 27.2. It recorded 40 passing checks and observations, restored the original focus and released all held keys with zero repairs. An earlier attempt saved the first timetable before losing its valid crop. It released both keys with zero repairs, and exact focus restoration was unconfirmed on that attempt. The completed run parked the pointer outside the panel before capturing. Core tests and performance were outside this isolated experiment. The production archive retained its earlier hash and passed signature verification.

The four comparison sheets and the experimental sources stay under `local/m16/window-activity/`. The sheets contain native application icons. [Measurements, capture hashes and build identity](../../evidence/2026-12-07T101816Z-m16-window-activity/measurements.json) · [Signed build and run log](../../evidence/2026-12-07T101816Z-m16-window-activity/build-and-run.log)
