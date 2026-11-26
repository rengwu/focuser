---
title: Listing and capture spike
section: Spikes
updated: 2026-11-27
---
# Listing and capture spike

Claude, 2026-11-27. How much does it cost to list the windows Mission Control shows, and to take a picture of each? Measured on the user's Mac before any design decision.

**Setup.** macOS 27 (Darwin 27.0.0), Apple Silicon, one display (1728 × 1117 pt at 2×), seven windows on the current desktop. Command-line Swift built with `swiftc -O`, run from the Rex terminal, which already holds Screen Recording access. Accessibility was not granted (`AXIsProcessTrusted` false). Every picture was measured and discarded in memory; nothing was written to disk. Scripts: [list](../attachments/2026-11-27-listing-and-capture/list.swift.txt), [capture](../attachments/2026-11-27-listing-and-capture/capture.swift.txt), [macOS 26 screenshot API](../attachments/2026-11-27-listing-and-capture/shot26.swift.txt), [single capture per API](../attachments/2026-11-27-listing-and-capture/one.swift.txt).

## Listing

`CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements])`, 20 runs:

| Measure | Result |
| --- | --- |
| Median | 0.20 ms |
| p95 | 0.72 ms |
| Rows returned | 8 |

A plain filter (layer 0, alpha above 0, owner is a regular app) left seven windows, in front-to-back order. They were the windows Mission Control showed on the same desktop. The list with every Space and every layer has 715 rows.

**Finding.** Listing the current desktop's windows is effectively free, and the stacking order it returns is the order of recent use on that desktop. A switcher limited to Mission Control's windows needs no background tracking to know the order.

Not yet shown: the filter on awkward apps (Electron, Chrome web apps, menu bar apps' settings windows, Stage Manager), and on several displays.

## Pictures

| API | Status in the macOS 27 SDK | Cost |
| --- | --- | --- |
| `SCShareableContent` (window discovery that ScreenCaptureKit needs first) | Public | 18 ms median per call |
| `SCScreenshotManager.captureImage`, 320 px tall | Public (macOS 14) | 36 ms median per window, one at a time; 178 ms for all seven requested at once |
| `SCScreenshotManager.captureScreenshot`, 320 px tall | Public (macOS 26) | 37–42 ms median per window; 187 ms for all seven at once |
| `CGWindowListCreateImage` | Deprecated in 14, obsolete from 15: not callable from code built with the SDK. Still present at runtime, found with `dlsym`. | 11 ms median per window |
| `CGSHWCaptureWindowList` | Private (SkyLight) | 20 ms median per window, always full size (2400 × 1600) |

**Findings.**

- Requests made together finish in about the same total time as made one after another: the OS serves them one at a time. AltTab's own notes report the same on macOS 27 (43 windows took 1.7 s, whatever the concurrency).
- Pictures are the only expensive part of a switcher. Seven windows cost about 190 ms with the public API, twenty would cost over half a second. The panel must never wait for them.
- The obsolete call is about three times faster, but Apple can remove it in any release.

## Open questions for a build spike

- Which of these APIs makes macOS show the purple screen-recording indicator, and for how long. The system log did not reveal it; someone has to watch the menu bar.
- Whether macOS 27 still asks every month to confirm Screen Recording access for apps that capture without the system picker (Sequoia's "bypass the system private window picker" prompt).
- Cost with 20–30 windows and with several displays.
