---
title: M3 brief — Pictures
section: Build
updated: 2026-11-27
---
# M3 brief — Pictures

Written by Claude for Codex on 2026-11-27, from [M3 in the plan](../plan.md#m3-pictures). Pushback first, then build. It builds on [M2](m2-switching.md). Verification needs Screen Recording granted to `local.focuser`, which the user was asked for in round 2; until it is granted, the picture checks stay Untested.

## Goal

Each tile shows a picture of its window, without ever making the panel wait or move.

## Decisions that apply

| Decision | What it means for M3 |
| --- | --- |
| [DEC-004](../decisions.md#round-1-2026-11-27) | A quick tap takes no pictures. |
| [DEC-006](../decisions.md#round-1-2026-11-27) | Refresh while the panel is open, the selection first; previous pictures shown at once; at most 16 MiB; a setting turns pictures off. |
| [DEC-011](../decisions.md#round-1-2026-11-27) | Pictures at the picture-height setting. |
| [DEC-016](../decisions.md#round-1-2026-11-27) | Pictures never touch disk. |
| [DEC-017](../decisions.md#round-1-2026-11-27) | The picture budgets. |

## Scope

**Capture.** ScreenCaptureKit's macOS 26 screenshot call (`SCScreenshotManager.captureScreenshot` with `SCScreenshotConfiguration`): SDR, no cursor, no shadow, no file, at the tile's picture size in pixels (picture rectangle × the display's backing scale). One `SCShareableContent` discovery (on-screen windows, no desktop) per switch, started when the panel appears; windows joined by window ID and owner. Never the obsolete CoreGraphics call or private capture.

**Order and limits.**

- The selected window first, then the other visible tiles nearest the selection.
- At most two requests in flight.
- A new selection moves to the front of the queue.
- Everything queued is dropped when the switch ends, and late results are discarded by switch and window.
- A picture taken in the last 2 seconds isn't taken again.

**Showing them.** The tile shows the cached picture at once if there is one, otherwise the app icon (as in M2); a fresh picture replaces it in place. Nothing about the layout changes. A failed capture keeps the last good picture; protected or blank content is shown as the system returned it.

**Cache.** M1's `PictureCache`, 16 MiB, pruned to the windows in each switch's list, cleared on screen lock, sleep, the setting turned off, and loss of Screen Recording.

**Permissions and the setting.** Screen Recording is checked with the non-prompting call when the panel appears; without it there is no discovery, no capture and the tiles show icons. "Show window pictures" off: the same, and the cache is cleared. Focuser never asks for the permission itself; the setup window in M4 does.

## Checks

- `swift test`, both builds, signature.
- The self-test's picture cases with 10 and 24 fixture windows, cold and warm: discovery, the selected picture, the first five, all; at most two in flight; cache bytes ≤ 16 MiB; no capture on quick taps; nothing captured after a switch ends.
- Memory: peak with 30 windows, and idle after 100 switches with pictures.
- Pictures off and permission missing: no discovery and no capture.
- **The recording indicator.** Run the self-test's picture cases while Claude captures the menu bar with `screencapture`; Claude inspects the images. Record when the purple indicator appears and how long it stays, for a held switch, repeated switches and quick taps.
- Budgets, against the [merged table](../research/alignment.md#merged-budgets).
- **Panel renders for Claude's visual review** (nothing in M2 checked how the panel looks): app-owned renders of the panel with fixture windows only, at 128 pt, in Glass and Blurred, light and dark, with pictures and with icons only, plus one wrapped panel with 12 windows and one at 64 pt and 256 pt. Attach them to the run; Claude compares them with the round-1 preview (DEC-008, DEC-010).
- Carried from the M2 review: the testing-only `allowedFront` parameter and the `outsideFixture` reason are compiled into the production build. Move them behind the testing flag.

## Records

A run record and evidence, the feature page for the panel updated, and `verification/setup.md` if the recipe changes.

## Off limits

The settings window and setup window (M4), background capture of any kind, writing pictures anywhere.

## Pushback and answers

| # | Codex | Claude |
| --- | --- | --- |
| 1 | Count requests started before dismissal separately from late OS completions, which must never update the panel or cache. | Accepted. |
| 2 | With a 16 MiB cache a warm run mixes hits and fresh captures; report both, and use a separate 30-window run for the all-pictures budget. | Accepted. |
| 3 | Render only the app-owned fixture panel for the visual evidence. | Accepted. |
| 4 | Send Claude a signed fixture exercise with phase timing for the recording-indicator observation. | Accepted: a command with a printed timeline; Claude captures the menu bar on both displays alongside it. |
