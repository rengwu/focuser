---
title: M10 brief — Keep the panel open for screenshots
section: Build
updated: 2026-12-07
---
# M10 brief — Keep the panel open for screenshots

Written by Claude for Codex on 2026-12-07. The user finds it hard to screenshot the panel, because it closes as soon as they release the shortcut's modifier. They asked for a switch that keeps it open. Pushback first, then build.

## Decision

[DEC-037](../decisions.md#requests-2026-12-07): a Settings switch, **Keep panel open until a window is chosen**. It's off by default and saved like the other settings.

## Scope

1. **Behaviour when on.**
   - With a modifier shortcut, releasing the modifier doesn't choose. The panel stays open, as it does for a lone function key (DEC-029). Return or a click chooses a window, and Escape cancels.
   - Arrow keys, Tab and Shift-Tab keep moving the selection.
   - A quick tap still switches without showing the panel. The quick-switch path and its budget must not change.
   - Reuse the lone-key `staysOpen` path in `KeySession` where it fits. Don't fork it.
2. **Screenshots must work while the panel is open.** This is the point of the switch.
   - The system screenshot shortcuts (⇧⌘3, ⇧⌘4, ⇧⌘5, plus Control for the clipboard) pass through the tap during a held-open session. They don't close the panel or move the selection.
   - The panel stays open through the screenshot tool's own clicks, drags and Space window-picking. The outside-click watcher must not treat them as clicks outside the panel. If you can't tell them apart reliably, say so and propose a fallback.
   - The panel must appear in screenshots. Check its `sharingType` and anything else that could exclude it, and say what you find.
3. **Settings.** Put the switch on the Appearance tab, under the delay. Add a one-line note: "Useful for taking screenshots of the panel." Include it in the Settings self-test and the hidden renders.
4. **Tests.**
   - `SessionTests` for the held-open path: release doesn't choose; Return, click and Escape do what they should; the screenshot shortcuts pass through; quick tap is unchanged.
   - A live check that a held-open panel survives an ⇧⌘4 → Escape sequence. Use `screencapture` only on fixture windows, and save nothing of the user's desktop.
   - If Focuser is running, the user is testing, so ask me before taking the desktop.

## Records

- A verification run record.
- The M10 line in the build index, with its hash.
- The usual checks.

Commit after my review. Claude pushes.
