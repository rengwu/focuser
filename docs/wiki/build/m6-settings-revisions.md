---
title: M6 brief — Settings revisions from the first test
section: Build
updated: 2026-11-27
---
# M6 brief — Settings revisions from the first test

Written by Claude for Codex on 2026-11-27, after the user's first hands-on test of the M4 build. It starts after [M5](m5-release.md) is committed. Pushback first, then build. Measurements of the new paths are in [M7](m7-measure-publish.md).

## Decisions that apply

| Decision | What it means for M6 |
| --- | --- |
| [DEC-028](../decisions.md#round-5-2026-11-27) | Focuser's own ordinary windows (Settings, setup) appear in the switcher. The panel never does. |
| [DEC-029](../decisions.md#round-5-2026-11-27) | A shortcut field replaces ⌘Tab / ⌥Tab. It accepts any key held with ⌘, ⌥ or ⌃, or a lone function key F1–F20. Shift is never part of it. The default is ⌘Tab. |
| [DEC-030](../decisions.md#round-5-2026-11-27) | **Show switcher panel on**: Active display (default) / Display with the cursor / All displays. All displays mirrors one panel on every display, with one shared selection. |
| [DEC-031](../decisions.md#round-5-2026-11-27) | **Show windows from**: Active display only / All displays. The active display is the display the panel is on, or the focused window's display when the panel is on all displays. |
| [DEC-032](../decisions.md#round-5-2026-11-27) | A fourth Settings tab, **Permissions**, after Apps. |
| [DEC-001](../decisions.md#round-1-2026-11-27), [DEC-007](../decisions.md#round-1-2026-11-27) | The tap consumes only the shortcut and its Shift variant outside a session, and every key during one. Secure input yields. |

## Scope

**1. Focuser's own windows** (DEC-028).

- Admit Focuser's own layer-0, ordinary windows: Settings and setup. Never the panel, the status item, menus or any other non-ordinary surface. This replaces the own-process exclusion in `FocuserCore`'s admission, and its tests change with it.
- Recency and the origin work for these windows as for any other. Opening the switcher from Settings starts with Settings as the origin.
- Focus them through AppKit (activate and make key), not through Accessibility on Focuser's own process. Verify it the same way as other windows.
- Pictures follow the usual path. If capturing Focuser's own window costs more than drawing it, say which you chose and why.

**2. The shortcut field** (DEC-029).

- In General, **Switch windows with** shows the current shortcut in a native recorder field. Click it, then press the combination. Escape cancels recording. Every change saves at once and moves the tap's trigger without a restart, as now.
- Accept any key with at least one of ⌘, ⌥ or ⌃ held, or F1–F20 on their own. Reject anything containing Shift; Escape, Return or an arrow key as the key; and lone keys other than F1–F20. Say why in the row's detail line, in a few words.
- Detail line: keep "⌘Tab replaces the macOS app switcher while Focuser runs." for ⌘Tab. For any other shortcut, use one line saying other apps don't receive that shortcut while Focuser runs.
- Store the key code and modifiers. Migrate the stored `commandTab` and `optionTab` values to ⌘Tab and ⌥Tab.
- **With modifiers**, behaviour is as now. Releasing any of the shortcut's modifiers ends the hold: a quick release switches without a panel, otherwise the selection is chosen. The shortcut key moves forward and the key with Shift moves back.
- **A lone function key** starts a session that stays open:
  - The panel appears at once, without the reveal delay, because there's no quick switch. The next window is selected.
  - The key again moves forward and Shift with the key moves back. Tab, the arrows and hover move as usual.
  - Return or a click chooses.
  - Escape, a click outside the panel, or the focused app changing cancels.
  - Every key is owned during the session, as now.
- In `FocuserCore`, model this open mode in the keyboard session, with tests.
- Check that two non-default shortcuts take precedence over a system shortcut the same way ⌘Tab does: for example ⌘\` and ⌃⌥Space. Record what happens. Change no system setting.

**3. Show switcher panel on** (DEC-030).

- A new General setting under Show windows from: Active display / Display with the cursor / All displays. Use a segmented control if it fits the row, otherwise a pop-up button.
- Active display keeps today's rule (DEC-012). Display with the cursor uses the display under the pointer when the session starts.
- **All displays** shows one panel on each display:
  - the same windows and the same selection, laid out to fit each display;
  - moving the selection, hovering or clicking on any panel acts on the shared selection;
  - pictures come from the one cache and are captured once, then shown in every panel.
- Panels are created once per display and reused. Update them when displays are added or removed.

**4. Show windows from** (DEC-031).

- Change the labels to **Active display only** / All displays. Keep the stored raw values.
- The active display is the display the panel is on. With All displays, it's the focused window's display, or the pointer's when nothing is focused.

**5. Permissions tab** (DEC-032).

- Move the Accessibility and Screen Recording card from General into a fourth toolbar tab, **Permissions**, with an SF Symbol such as `lock.shield`.
- Everything about the permission rows stays as M4 left it, including Screen Recording being handled in place.

## Checks

- `swift test`, with new core tests for:
  - own-window admission, including that the panel is never admitted;
  - shortcut validation and migration;
  - the open session (lone function key);
  - choosing the display for each placement and filter.
- Both builds, signatures and the production exclusion check.
- Hidden renders of the four tabs and setup, in light and dark. Add the recorder while recording, and one rejected shortcut with its reason.
- The settings self-test, extended:
  - Settings appears in the switcher and choosing it focuses it, while the panel never lists itself;
  - record ⌃⌥Space through the field, then switch with it;
  - a lone F-key session: open, move with the key and with Shift, choose with Return, cancel with Escape and with a click outside;
  - placement:
    - the cursor's display: move the pointer to the other display, then put it back;
    - all displays: both displays show a panel and the selection is shared;
    - the active display;
  - Active display only with the cursor placement lists the cursor display's windows;
  - the Permissions tab has both rows.
- All of M4's settings cases still pass. The keyboard audit is clean and the original focus and pointer position are restored.
- No permission prompt or System Settings pane opens during the automated checks.

## Records

A run record, the updated feature pages (settings, switching, window set, setup), `verification/setup.md`, and the README's feature list.

## Off limits

The budget measurements (M7), publishing, and the app icon.
