---
title: M1 brief — Core
section: Build
updated: 2026-11-27
---
# M1 brief — Core

Written by Claude for Codex on 2026-11-27, from [M1 in the plan](../plan.md#m1-core). Pushback first, then build. It starts after the spike's self-test review; its admission rules take the spike's Mission Control results into account.

## Goal

`FocuserCore`: every decision Focuser makes that doesn't need AppKit or another process, with tests. M2 adds the app around it.

## Decisions that apply

| Decision | What it means for M1 |
| --- | --- |
| [DEC-002](../decisions.md#round-1-2026-11-27) | No guessing: an unknown fact excludes a window, with a reason. |
| [DEC-003](../decisions.md#round-1-2026-11-27) | Mission Control's windows only. |
| [DEC-004](../decisions.md#round-1-2026-11-27), [DEC-005](../decisions.md#round-1-2026-11-27) | The keyboard session and recency as proved in the spike. |
| [DEC-007](../decisions.md#round-1-2026-11-27) | Hover selects. |
| [DEC-008](../decisions.md#round-1-2026-11-27), [DEC-009](../decisions.md#round-1-2026-11-27), [DEC-011](../decisions.md#round-1-2026-11-27) | Tiles keep their window's shape at the chosen height, rows wrap, 128 pt by default. |
| [DEC-006](../decisions.md#round-1-2026-11-27) | Picture cache at most 16 MiB. |
| [DEC-014](../decisions.md#round-1-2026-11-27), [DEC-016](../decisions.md#round-1-2026-11-27) | Settings keys and defaults, stored in UserDefaults. |

## Scope

**Package.** `Package.swift` at the project root (Swift 6.4, macOS 27): `FocuserCore` (library, no AppKit), `FocuserCoreTests` (Swift Testing, `swift test`). The app target and `build.sh` come in M2. The spike stays in `spikes/switching/` as a reference; take its logic, not its structure.

**Keyboard session.** The spike's final `KeySession`: every key owned during a session, matching key-ups owned, secure input cancels, one clock (callback uptime). Carry over all the spike's sequence tests.

**Selection and recency.** The spike's `Selection` and `Recency`, with arrow movement from layout geometry: left and right go to the previous and next tile in reading order and wrap, like Tab; up and down go to the tile in the row above or below whose horizontal centre is nearest, and stop at the first and last rows.

**Admission.** A pure function from plain window facts to *included* or *excluded with a reason*: own process, layer, owner gone or hidden, off screen, empty or transparent, owner in the user's left-out apps, Accessibility unavailable, no exact or an ambiguous window ID, desktop unknown or another desktop, role and subrole, minimized (unknown counts as excluded), fullscreen. Every optional fact that is missing excludes. Adjust the role and subrole rule to what the spike's Mission Control comparison showed (for example dialogs it shows as cards).

**Layout.** Input: the windows in order with their sizes, the preferred picture height, the display's visible frame. Output: the panel size, each tile's picture and caption rectangles, and each tile's row.

- Picture width = height × the window's aspect ratio, clamped to 0.6–2.2.
- Each tile: an 8 pt inset, a 20 pt caption row (16 pt icon, title), the picture below.
- 8 pt between tiles, 14 pt panel inset.
- Rows fill greedily in order up to 90% of the visible width; each row is centred.
- If the panel would be taller than 85% of the visible height, lower the picture height to the largest value that fits, down to 40 pt.
- Deterministic and fast: 100 windows in well under a millisecond.

**Picture cache policy.** The spike's least-recently-stored cache charged by `bytesPerRow × height`, capped at 16 MiB, pruned to present windows, cleared on demand. Keep it free of ScreenCaptureKit and AppKit types (generic image and cost).

**Settings model.** Keys, defaults and ranges, with clamping of out-of-range stored values:

| Setting | Default | Range |
| --- | --- | --- |
| Shortcut | ⌘Tab | ⌘Tab or ⌥Tab |
| Show windows from | All displays | This display or All displays |
| Show window pictures | On | |
| Picture height | 128 pt | 80–200 pt (provisional; the user confirms before M4) |
| Panel material | Glass | Glass or Blurred |
| Delay before the panel appears | 80 ms | 0–250 ms (provisional) |
| Hide the menu bar icon | Off | |
| Apps to leave out | None | Bundle identifiers |

Launch at login is the system's state, not stored. Keep the ranges in one place so M4 can change them.

## Checks

- `swift test` passes: the spike's sequences, selection with wrapped rows and arrows, recency, admission with one test per exclusion reason and per unknown fact, layout (one window, many windows wrapping, a very wide and a very tall window, shrinking to fit, two displays' frames), cache charging and pruning, settings defaults and clamping.
- A layout timing test with 100 windows.
- The spike's own tests still pass.

## Records

- `docs/wiki/verification/setup.md`: how to run the tests and builds.
- A run record in `docs/wiki/verification/runs/<run-id>.md` (result Passed, Failed or Untested), with evidence under `docs/wiki/evidence/<run-id>/`; check it with jstack verify-change's `check-reports.mjs`.

## Off limits

AppKit, the app target, `build.sh`, private calls, capture, any UI.

## Pushback and answers

| # | Codex | Claude |
| --- | --- | --- |
| 1 | At the 40 pt floor, arbitrarily many windows can't fit in 85% of the display. Keep all tiles at the floor and return the full content size plus a capped viewport so M2 can scroll the overflow. | Accepted. |
| 2 | Use the largest fitting whole-point height; on an equal-distance vertical tie, prefer the first tile in reading order. | Accepted. |
| 3 | Keep the standard window role and subrole until a Mission Control comparison proves an exception. | Accepted. |
| 4 | Package only; the app scaffold is M2. | Accepted, as the brief says. |
