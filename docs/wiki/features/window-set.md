---
title: Windows on the current desktop
section: Features
updated: 2026-11-27
---
# Windows on the current desktop

**FEAT-window-set.** The panel lists the windows shown by Mission Control on the current regular desktops. The default scope covers all displays. The narrower scope uses the focused window's display, with a pointer-display fallback. The panel opens on that same display. WindowServer reports desktop membership. Quartz and Accessibility must identify the same standard window of a running, visible, permitted owner. [Decisions](../decisions.md) · [M2 brief](../build/m2-switching.md)

Hidden and minimized windows, background windows of native tab groups, sheets, fullscreen Spaces and apps on the left-out list are excluded. Missing or ambiguous facts exclude a window until an exact match is available. A settings window belonging to an accessory app can qualify.

## Verify

1. Run `swift test` for admission, unresolved facts and display topology. Run `./selftest.sh` for the fixture cases from identical titles through the second-display and fullscreen transitions. A mismatch records each missing or extra fixture slot with its admission reason.
2. For an independent desktop comparison, use the testing build's terminal-only inventory command in [verification setup](../verification/setup.md). Count the included windows on each display, open Mission Control, compare its cards and close the overview. Preserve only aggregate counts and exclusion reasons.
3. Compare the cached warm listing with the timing budget using `performance`. The JSON includes the total admitted window count, held-session count and p50/p95 time. [Budgets](../research/alignment.md#merged-budgets)

The Dock can expose its overview without exposing exact card IDs. That limits the automated comparison. A manual count and identity comparison covers the desktop state seen during that check.

## Verification history

[M2 switching verification](../verification/runs/2026-11-27T002004Z-m2-switching.md) on the M2 worktree based on `78f63cb`.
