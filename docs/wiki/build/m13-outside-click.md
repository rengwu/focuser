---
title: M13 brief — Click outside cancels
section: Build
updated: 2026-12-07
---
# M13 brief — Click outside cancels

Written by Claude for Codex on 2026-12-07. Pushback first, then build. Use the lighter verification scope. [DEC-041](../decisions.md#requests-2026-12-07)

## Today

- Lone-key and keep-open sessions cancel on an outside click, through `watchOutsideClicks()`. That uses NSEvent monitors, so the click still reaches the window under it and brings that window forward.
- ⌘-held sessions have no outside-click handling. The click lands on another window, and the focus change interrupts the session.

## Wanted

- **Every session type.** While a panel is visible, a mouse-down of any button outside every session panel cancels the session. No window is chosen and focus stays where it was.
- **Consume the click.** Swallow the mouse-down and its matching mouse-up, so the clicked window, the desktop or the Dock gets nothing. Do it with a separate mouse event tap that is enabled only while a panel is visible and disabled when the session ends, so idle cost and the keyboard tap don't change. Keep the watchdog's protection for this tap too.
- **Clicks inside the panel** keep working: hover, and click to choose.
- **During the delay**, before the panel shows, don't consume anything. The panel isn't there for the user to click outside of.
- **Screenshot tool.** The M10 exception stays: its clicks pass through and don't cancel.
- **Modifiers.** If ⌘ is still held after the cancel, its release does nothing (the session is already over). No stuck keys.

## Checks (light)

- Core tests for any session-state change.
- One live check with a fixture window outside the panel:
  - a ⌘-held session cancels on the click, and the fixture behind gets no mouse-down;
  - a keep-open session does the same;
  - a click on a tile still chooses that window;
  - focus ends on the original window, with zero held keys.
- Quit Focuser yourself if you need the desktop.

One commit after review.
