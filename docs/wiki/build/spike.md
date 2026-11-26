---
title: Spike brief — switching on macOS 27
section: Build
updated: 2026-11-27
---
# Spike brief — switching on macOS 27

Written by Claude for Codex on 2026-11-27, after [round 1](../decisions.md#round-1-2026-11-27). Pushback first, then build.

## Goal

Prove, on the user's own Mac and login ([DEC-019](../decisions.md#round-1-2026-11-27)), that the risky parts of Focuser work on macOS 27 before the plan is written ([DEC-018](../decisions.md#round-1-2026-11-27)). The spike is a small, plain but working switcher. Its code is a reference for the build, not the product: keep it simple and don't polish its UI.

## Decisions that apply

| Decision | What it means for the spike |
| --- | --- |
| [DEC-001](../decisions.md#round-1-2026-11-27) | ⌘Tab and ⇧⌘Tab through an event tap Focuser owns, consuming only those chords. No change to system settings. ⌥Tab as the alternative. |
| [DEC-002](../decisions.md#round-1-2026-11-27) | The three private calls from the start: Accessibility element → window ID, desktop membership, exact window focus. **No guessing:** a window without an exact ID is left out, and a focus that can't be verified does nothing. |
| [DEC-003](../decisions.md#round-1-2026-11-27) | Exactly Mission Control's windows on the current desktop of each display. |
| [DEC-004](../decisions.md#round-1-2026-11-27), [DEC-005](../decisions.md#round-1-2026-11-27) | Quick tap: straight back, no panel, no capture. Hold: panel after 80 ms. Order by focus recency (activation notification plus one Accessibility observer on the front app, seeded from stacking order). |
| [DEC-006](../decisions.md#round-1-2026-11-27) | Pictures with the macOS 26 ScreenCaptureKit screenshot call at tile size, only while the panel is open, selection first, at most two requests in flight, memory only. |
| [DEC-007](../decisions.md#round-1-2026-11-27) | Hover moves the selection only when the pointer moves. |
| [DEC-012](../decisions.md#round-1-2026-11-27), [DEC-013](../decisions.md#round-1-2026-11-27) | One panel on the focused window's display; All displays by default. |
| [DEC-016](../decisions.md#round-1-2026-11-27) | Swift 6.4, AppKit, no packages, arm64, ad hoc with `identifier "local.focuser"`. |

## What to prove

Each item becomes a scenario with an expected result and an outcome of Passed, Failed or Untested.

1. **Owning ⌘Tab.** Which tap location (HID, session or annotated session) gets ⌘Tab and ⇧⌘Tab before the Dock on macOS 27, so the system switcher never appears. ⌥Tab through the same mechanism. After `kill -9` the system ⌘Tab works on the next press. While Focuser is stopped (`SIGSTOP`), what happens to typing and to ⌘Tab, and how long until macOS disables the tap; after `SIGCONT`, the tap recovers. Secure text entry (a password field) behaves predictably. The tap runs on its own thread so a busy main thread never delays typing.
2. **The keyboard session.** Hold, Tab to cycle, ⇧Tab back, releasing Shift alone changes direction without choosing, releasing the modifier chooses once, Esc cancels (including during the 80 ms delay), a quick tap never shows the panel, and two quick taps in a row alternate A → B → A, including two windows of the same app. Put the session logic in a pure type with its own sequence tests.
3. **The window set.** On-screen window list, Accessibility standard-window check, the private ID join and desktop membership. Compare with Mission Control on: Finder, a Chromium browser, an Electron app, a menu bar app's Settings window (Apparate's), a sheet, native tabs, a minimized window, a hidden app, a fullscreen app, Stage Manager on and off. Report expected, missing and extra windows per case.
4. **Order.** Recency follows focus: after clicking an app in the Dock (which brings all its windows forward), a quick ⌘Tab returns to the window that was focused before, not to a sibling.
5. **Exact focus.** The selected window comes forward and is key, verified by the app's focused Accessibility window matching the selected ID: one of two windows of the same app with identical titles, another app's window, and a window on another display if the user has one. Measure release → verified focus.
6. **Pictures.** Discovery time, first picture, first five and all, with 10 and with 20–30 windows, cold and warm. Whether the purple screen-recording indicator appears, for how long, and on which action (the user watches). Memory: idle, peak after a session, and after 100 sessions.
7. **Permissions.** Status from the non-prompting checks. Without Accessibility the shortcut is not taken. Without Screen Recording tiles show icons. Rebuild the app and check both grants survive.

## Shape

- Its own SwiftPM package in `spikes/switching/` with a `build.sh` that makes `spikes/switching/build/Focuser.app`, bundle identifier `local.focuser`, `LSUIElement`, signed ad hoc with the designated requirement `identifier "local.focuser"` as in `~/Projects/apparate/build.sh`. Grants made to the spike then carry into the real app.
- A plain panel: icon, title and picture per window in one wrapping row, an outline on the selection. A menu bar item with a **Window list** window that shows the current candidates and why each was admitted or left out, for comparison with Mission Control on screen.
- Measurements written as JSON counts and timings to a file under `local/` (ignored by git), and copied into evidence without titles, app names or pictures.

## Safety

- Never change system settings: no `CGSSetSymbolicHotKeyEnabled`, no writes to `com.apple.symbolichotkeys` or other system preferences.
- Don't launch the spike, trigger a permission prompt, synthesize input or focus the user's windows until the supervised session. Build, unit tests and static checks need none of these.
- No window pictures or titles on disk or in the wiki. Titles may appear on screen in the Window list window.

## Checks

- `build.sh` succeeds and `codesign --verify --deep --strict` passes; `codesign -d -r-` shows the requirement.
- The session-logic sequence tests pass.
- A written recipe for the supervised session: the order of steps, what the user does, what to watch, and how each outcome is recorded. Claude runs that session with the user.

## Records

- Before building: initialise local git on `main` in the project root. Commit nothing until the review passes. The first commit holds the `.gitignore`, the wiki so far and the spike.
- Results go in `docs/wiki/spikes/2026-11-27-switching.md`, with run-record sections (scope, build identity, a results table, limits) and evidence under `docs/wiki/evidence/<run-id>/`. Automated results first; supervised results are added after the session.

## Off limits

Product code (`FocuserCore`, the real app), the settings window, the setup window, styling beyond the plain panel, icons.

## References

- [Research alignment](../research/alignment.md), both reports and the [listing and capture spike](../spikes/2026-11-27-listing-and-capture.md).
- Apparate: `build.sh`, `Sources/Apparate/PanelController.swift` (non-activating panel), `Sources/Apparate/NativeEffects.swift` (Carbon hotkeys).
- AltTab and DockDoor (GPL-3.0): behaviour and private call signatures only; never copy code.

## Pushback and answers

| # | Codex | Claude |
| --- | --- | --- |
| 1 | A check after focusing can detect a refusal or a race but can't undo an action already applied. Validate the PID, exact Accessibility ID and current desktop before the window-specific request; verify the focused ID and front process afterwards; record failures without a sibling fallback. Grant survival, tap ordering and focus stay Untested until the supervised session. | Accepted. If the check shows the request was refused and focus is unchanged, one bounded retry of the same exact window is allowed; never a different window. |
