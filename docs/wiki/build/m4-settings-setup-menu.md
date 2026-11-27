---
title: M4 brief — Settings, setup and menu bar
section: Build
updated: 2026-11-27
---
# M4 brief — Settings, setup and menu bar

Written by Claude for Codex on 2026-11-27, from [M4 in the plan](../plan.md#m4-settings-setup-and-menu-bar). Pushback first, then build. It builds on [M2](m2-switching.md) and [M3](m3-pictures.md).

## Goal

The three windows a user sees outside a switch: Settings, the first-run setup window and the menu bar menu. Native AppKit, in the style of Apparate's settings, which follow Rex.

## Decisions that apply

| Decision | What it means for M4 |
| --- | --- |
| [DEC-014](../decisions.md#round-1-2026-11-27), [DEC-020](../decisions.md#round-2-2026-11-27) | Settings in three toolbar tabs: General, Appearance, Apps. |
| [DEC-021](../decisions.md#round-2-2026-11-27), [DEC-022](../decisions.md#round-2-2026-11-27) | Picture size 64–256 pt; delay 0–250 ms. |
| [DEC-023](../decisions.md#round-2-2026-11-27) | Apps: + shows running apps plus Choose Other App…; − removes. |
| [DEC-015](../decisions.md#round-1-2026-11-27) | First launch shows a setup window with the two permission steps. |
| [DEC-001](../decisions.md#round-1-2026-11-27), [DEC-010](../decisions.md#round-1-2026-11-27), [DEC-013](../decisions.md#round-1-2026-11-27) | Shortcut ⌘Tab or ⌥Tab; Glass or Blurred; All displays by default. |

## The agreed design

The round-2 preview of the three tabs (one window per tab):

![Settings in three tabs](../attachments/2026-11-27-round-2/settings-three-tabs.png)

## Scope

**Style.** Reuse Apparate's settings building blocks (same author, MIT): `~/Projects/apparate/Sources/Apparate/PreferencesSupport.swift` and `SettingsWindow.swift`, which give the cards, rows, switches, segmented controls, number fields and the toolbar window. An `NSToolbar` with `toolbarStyle = .preference`, the window sized to each tab. Text follows `rule-plain-ui`: no line without a reason.

**General.**

- **Switch windows with:** ⌘Tab / ⌥Tab, with the detail line "⌘Tab replaces the macOS app switcher while Focuser runs."
- **Show windows from:** This display / All displays.
- **Launch at login:** a switch that shows `SMAppService`'s real state, like Apparate's.
- **Show menu bar icon:** a switch.
- **Permissions card.** Accessibility, and Screen Recording with the detail "Needed for window pictures." Each shows *Allowed* or an **Allow…** button. Re-check when the window becomes key and on the accessibility-permission notification.

**Appearance.**

- **Show window pictures:** a switch.
- **Picture size:** a slider, 64–256 pt in whole points, showing its value.
- **Panel:** Glass / Blurred.
- **Delay before the panel appears:** a slider, 0–250 ms, showing its value.

**Apps.**

- **Apps to leave out**, with the detail "Their windows never appear in the switcher.": a list of icon and name.
- **+** opens a menu of running regular apps not already listed, by name, then a separator and **Choose Other App…**, a file panel for `.app` bundles starting in /Applications.
- **−** removes the selected app.
- An app whose bundle can't be found any more keeps its row, named by its identifier.

**Saving.** Every change saves to UserDefaults at once and applies live; there is no Apply button. Switching the shortcut moves the tap's trigger without a restart.

**Setup window.** Shown on first launch, when no setup has been completed.

- Title **Set up Focuser**, with two steps, each with a state mark:
  1. **Allow Accessibility** — "Lets Focuser bring the window you choose to the front."
  2. **Allow Screen Recording** — "Lets Focuser show a picture of each window. Without it, windows show their app icon."
- **Allow…** uses the system's own request (which adds Focuser to the list in Privacy & Security), then opens the right pane.
- **Done** always closes. Closing leaves Focuser working with what was allowed.
- The state is re-checked when the window becomes key. Granting Screen Recording may need a relaunch, which System Settings offers itself.
- **The capture confirmation** (observed in M3). On macOS 27, Focuser's first window picture raises "“Focuser” is requesting to bypass the system private window picker…" even when Screen Recording is already granted. It only answers while the requesting Focuser process is running; a stale one can sit on screen until logout. It also takes focus, which would cancel a held switch. So the Screen Recording step ends by taking one picture of the setup window itself, which raises the confirmation while the user is looking at the setup window and Focuser is running. The step shows a third state, "Confirm in the dialog", until a capture succeeds.

**Menu bar.**

- A status item with a template glyph: an SF Symbol stands in until the icon exists (M5).
- The menu: **Settings…** (⌘,), a separator, **Quit Focuser** (⌘Q).
- With the icon hidden, opening the app again shows Settings.

## Checks

- `swift test`, both builds, signature.
- App-owned renders of each tab and the setup window, in light and dark, without presenting them (as Apparate's testing build does), attached to the run. Claude reviews them against the preview.
- The self-test, extended:
  - a settings change applies live (⌥Tab, This display, pictures off, picture size, delay, Blurred);
  - a left-out fixture app's windows disappear from the switcher;
  - the menu has its items;
  - hiding the icon and reopening the app shows Settings.
- No permission prompt or System Settings pane opens during automated checks.

## Records

A run record, evidence, feature pages for settings, setup and the menu, and `verification/setup.md`.

## Off limits

The app icon and its menu bar glyph (M5), README and release (M5).

## Pushback and answers

| # | Codex | Claude |
| --- | --- | --- |
| 1 | Read the real Screen Recording grant first; show "Confirm in the dialog" while the own-window capture is outstanding or needs confirmation; mark the step Allowed only after the grant and a successful capture; retry from Settings; test the transitions with a test provider, and leave a real confirmation as an interactive observation. | Accepted. |
| 2 | Done and the close button complete the first run even when a permission is declined; Settings keeps both permission actions. | Accepted (DEC-015). |
