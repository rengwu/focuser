---
title: Switching windows
section: Features
updated: 2026-11-27
---
# Switching windows

**FEAT-switching.** With Accessibility granted, press ⌘Tab to select the previous window. Release before the configured delay for a quick switch. Hold to see the panel. The default delay is 80 ms. The Option shortcut uses ⌥Tab and leaves ⌘Tab available to the system. [Decisions](../decisions.md) · [M2 brief](../build/m2-switching.md)

While holding the modifier, Tab and ⇧Tab cycle in reading order. Left and right move one tile. Up and down choose the nearest tile in the adjacent row. Return, a click or releasing the modifier chooses the selection. Escape cancels. Moving the pointer selects the tile underneath it. A stationary pointer preserves the keyboard selection. With M2, tiles show app icons and titles.

## Verify

Run `swift test` for the keyboard ownership, geometry, settings and overflow cases, then `./selftest.sh` for the live app. Use the prerequisites and cleanup in [verification setup](../verification/setup.md). Inspect the following report entries.

| Action | Expected observation |
| --- | --- |
| Quick-switch twice, then hold and press Tab, ⇧Tab and each arrow | Two exact switches, zero quick panels or capture requests, visible selection moves in the held session. See `quick`, `cycle`, `shiftRelease` and `arrows`. |
| Press Escape before and after reveal | Both sessions cancel with the original window focused. Only the held session has a panel sample. |
| Leave the pointer over a future tile, move it after reveal, then click | The initial selection stays put, then moves, and the clicked window receives focus. |
| Run a busy main thread and stall a tap callback | Ordinary fixture input arrives while the main thread is blocked. Compare the enabled and disabled tap conditions in the same two-second stalls. Measure 500 pairs and examine the added p95 against 1 ms together with its block-bootstrap interval and the in-tap p95. The watchdog disables the stalled tap within 500 ms and the next switch verifies. A whole-process stop is measured separately by `freeze`. |

Read the [window set](window-set.md) for listing and display scope and [exact focus](exact-focus.md) for confirmation after release. Secure Input is observed without sending keys to a password field.

## Verification history

[M2 switching verification](../verification/runs/2026-11-27T002004Z-m2-switching.md) on the M2 worktree based on `78f63cb`.
