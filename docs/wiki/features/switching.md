---
title: Switching windows
section: Features
updated: 2026-12-09
---
# Switching windows

**FEAT-switching.** With Accessibility granted, press ⌘Tab to select the next window in recency order. Release before the configured delay for a quick switch. Hold to see the panel. It appears one level above app modal panels and stays inside the display’s visible frame. The default delay is 80 ms. The Option shortcut uses ⌥Tab and leaves ⌘Tab available to the system. [Decisions](../decisions.md) · [M2 brief](../build/m2-switching.md)

The focused window leads the list. A new window that opens in the background goes directly behind it, so the next quick ⌘Tab can bring it forward. Minimized windows, windows in hidden apps and windows on another desktop keep their place for when they return. Closing a window removes its history. [Recency decision](../decisions.md#requests-2026-12-09)

When windows wrap, Peekaboo keeps the chosen picture height and row count. It keeps the windows in recency order and centres each row. A row of narrow windows can contain more tiles than a row of wide windows. [Panel layout decisions](../decisions.md#round-9-2026-12-07)

While holding the modifier, Tab and ⇧Tab cycle in reading order. Left and right move one tile. Up and down choose the nearest tile in the adjacent row. By default, Return, a click or releasing the modifier chooses the selection. Escape cancels. Moving the pointer selects the tile underneath it. A stationary pointer preserves the keyboard selection. If another app or window gains focus during a hold, Peekaboo cancels the switch. The release path checks the original app and exact window again before bringing the selection forward.

With **Keep panel open until a window is chosen** enabled in Settings → Appearance, release the modifier after the panel appears. ⇧⌘3, ⇧⌘4 and ⇧⌘5 are available, including their Control variants. In the screenshot tool, Space selects a window and Escape cancels the screenshot. On the tested macOS build, Screenshot can keep its overlay for about five seconds after Escape. Panel controls resume when that overlay disappears. Return or a click then chooses a window and Escape closes the panel.

By default, a recorded shortcut with several modifiers chooses the selection as soon as any required modifier is released. A lone F1–F20 opens the panel immediately and leaves it open. Press the key again, Tab or an arrow to move. Return or clicking a tile chooses. Escape, a click outside, or another window taking focus cancels. In every shortcut mode, pressing any mouse button outside all visible panels cancels the switch and leaves focus on the original window. Peekaboo consumes the press and its matching release. Clicks pass through during the reveal delay and while the interactive screenshot tool owns input.

While a lone-key shortcut is opening, an ordinary typing key cancels the switch and reaches the current app. The shortcut key, Tab and the arrows still move the pending selection. Escape cancels, and Return chooses as soon as the inventory is ready within the quick-switch deadline. An empty window list or a panel that cannot open ends the session automatically. An unanswered inventory expires after one second. Once the panel appears, it owns the keyboard until the session ends.

With the panel on all displays, each display lays out the same sequence of windows. Selection and pictures are shared. Vertical arrows follow the rows on the focused window’s display, with the cursor display as fallback. Hovering or clicking on any copy acts on the shared selection. [Settings](settings.md)

Glass uses one 46% backing around all the tiles. Titles sit directly on it. The lowest caption contrast measured over gradient, white and black wallpaper was 7.27:1. [Glass comparison](../verification/runs/2026-11-27T135946Z-m5-glass.md)

While a modifier remains held and the window list is ready, Peekaboo can lay out tiles offscreen during the reveal delay. The panel and picture requests wait until the delay expires. A single panel moves between displays. Mirroring adds a native panel on each other display and shares one set of captured pictures. After ten seconds without another switching session, Peekaboo releases the hidden tile views and keeps the bounded picture cache for the next switch.

With window pictures on, each tile starts with its app icon and title or a picture cached from an earlier switch. Once the panel appears, ScreenCaptureKit refreshes the selected window first and then the visible tiles nearest the selection. The caption pairs a 20 pt icon with the app name and window title, separated by a spaced hyphen. An empty title or one matching the app name shows the app name alone. Long captions truncate at the end. Peekaboo rasterizes the caption icon and the larger placeholder at their own sizes for the panel’s display. The picture is centred and fitted to the same rectangle as the placeholder. When Screen Recording is unavailable, the picture well shows its placeholder. A quick switch ends before discovery and capture. [Pictures brief](../build/m3-pictures.md) · [Caption renders](../verification/runs/2026-12-06T190138Z-m11-caption.md)

With window pictures off, each window has a 64 pt app icon above its title. The 96 pt wide tiles wrap into balanced rows when needed. Every title stays visible. A long selected title pauses for one second, then scrolls left and loops. Moving the selection restarts the new title. Reduce Motion keeps the selected title tail-truncated.

## Verify

Run `swift test` for the keyboard ownership, geometry, settings and overflow cases, then `./selftest.sh` for the live app. Use the prerequisites and cleanup in [verification setup](../verification/setup.md). Inspect the following report entries.

| Action | Expected observation |
| --- | --- |
| Quick-switch twice, then hold and press Tab, ⇧Tab and each arrow | Two exact switches, zero quick panels or capture requests, visible selection moves in the held session. See `quick`, `cycle`, `shiftRelease` and `arrows`. |
| Press Escape before and after reveal | Both sessions cancel with the original window focused. Only the held session has a panel sample. |
| Leave the pointer over a future tile, move it after reveal, then click | The initial selection stays put, then moves, and the clicked window receives focus. |
| Run a busy main thread and stall a tap callback | Ordinary fixture input arrives while the main thread is blocked. Compare the enabled and disabled tap conditions in the same two-second stalls. Measure 500 pairs and examine the added p95 against 1 ms together with its block-bootstrap interval and the in-tap p95. The watchdog disables the stalled tap within 500 ms and the next switch verifies. A whole-process stop is measured separately by `freeze`. |

For pictures, run `./selftest.sh --pictures`. Compare the cold and warm timings at 10 and 24 windows, the 30-window peak, and the footprint after 100 held switches. The off and simulated-denial cases start with a populated cache. The dismissal case records requests, discarded callbacks and publications. Fixture-only panel renders cover both materials, both appearances, icons, pictures, wrapping and the height limits. The six live panel captures check title contrast against the gradient and the solid black and white backdrops. [M3 run](../verification/runs/2026-11-27T012718Z-m3-pictures.md)

Read the [window set](window-set.md) for listing and display scope and [exact focus](exact-focus.md) for confirmation after release. Secure Input is observed without sending keys to a password field.

## Verification history

[M2 switching verification](../verification/runs/2026-11-27T002004Z-m2-switching.md) on the M2 worktree based on `db67492`.

[M3 pictures verification](../verification/runs/2026-11-27T012718Z-m3-pictures.md) covers window pictures, foreground changes, materials and the system recording indicator.

[M3 memory review](../verification/runs/2026-11-27T085751Z-m3-memory-review.md) compares memory after the first reveal on each display and after 100 held switches. It also verifies panel order above an app alert, a floating palette and a fullscreen fixture.
