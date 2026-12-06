---
title: M9 brief — Balanced panel rows
section: Build
updated: 2026-12-07
---
# M9 brief — Balanced panel rows

Written by Claude for Codex on 2026-12-07, after the user tested the M7 build. Pushback first, then build.

## Why

When the windows don't fit on one row, `PanelLayout` fills the top row as far as the width limit allows and puts the rest on the next row. With ten windows on the user's display, that gave 9 + 1.

## Decisions that apply

| Decision | What it means for M9 |
| --- | --- |
| [DEC-035](../decisions.md#round-9-2026-12-07) | Keep the row count and picture height the current layout picks, and split the ordered windows across those rows as evenly as possible. Don't shrink pictures to avoid wrapping. |
| [DEC-036](../decisions.md#round-9-2026-12-07) | "Evenly" means row widths, not counts. With an odd count, whichever row gets the extra window is the one that makes the widths closest. |

## Scope

1. **Layout** (`FocuserCore/PanelLayout.swift`).
   - Height and row count stay exactly as today.
   - Split the windows into that many contiguous rows, in order, so the widest row is as narrow as possible. Break ties by the smallest gap between the widest and narrowest rows, then by a heavier top row. A linear-partition search is fine at these sizes, but stay within the warm first-frame budget.
   - Recency order is unchanged: left to right, then down. Rows stay centred. The panel fits its widest row, so it gets narrower.
2. **Selection.** Up and down between rows still choose the nearest tile in the next row. Check wrap-around and Shift-reverse across row ends with uneven rows.
3. **Tests.** Add `LayoutTests` cases:
   - 10 equal windows split 5 + 5;
   - the user's mix of shapes;
   - an odd count where width, not count, decides;
   - one row unchanged;
   - three or more rows;
   - a single very wide window;
   - the width limit still respected.
4. **Live check.**
   - Run the hidden panel renders with 10 and 11 fixture windows, and compare them with M7's renders. Only the wrapped cases should change.
   - Re-run the warm and cold first-frame measurements for a wrapped panel.
   - If Focuser is running, the user is testing. Ask me before you take the desktop.

## Records

- A verification run record and its renders.
- The M9 line in the build index, with its hash.
- The usual checks: `swift test` in debug and release, the report checker, the wiki build and check, `git diff --check`, and the account and temp-token scan.

Commit after my review. Claude pushes.
