---
title: Research alignment
section: Research
updated: 2026-11-27
---
# Research alignment

Claude compared the two independent reports on 2026-11-27: [Claude's](claude/report.md) and [Codex's](codex/report.md). Both kept their reports as written; changes of position are recorded here. Questions still open between the two went to the user in the round-1 grill form, with both positions named; the outcomes are in [decisions](../decisions.md#round-1-2026-11-27).

## Agreed

- **Window set:** the windows on the current desktop of each display, as Mission Control shows them. A single on-screen window list is the starting point, filtered by window rather than by app (a menu bar app's Settings window counts). Accessibility confirms standard windows. Minimized windows, hidden apps, other desktops and fullscreen Spaces are left out of v1. Stage Manager's shelved groups and fullscreen edge cases are settled by comparing with Mission Control in the spike.
- **Pictures:** ScreenCaptureKit's macOS 26 screenshot call, asked for at tile size; never the obsolete CoreGraphics call or private capture. Tiles are laid out from the window list and drawn with icon, title and outline before any picture arrives; pictures from earlier switches show at once and the visible ones are refreshed, the selection first. Pictures stay in memory only, capped, and are dropped on close, lock and permission loss. Without Screen Recording, tiles show app icons.
- **Permissions:** Accessibility is required: without it Focuser cannot bring an exact window forward, so it releases its shortcut instead of switching apps only. Screen Recording is only for pictures. Status uses the non-prompting checks.
- **Signing:** ad hoc with a fixed designated requirement, as Apparate. Codex showed the requirement stays identical across rebuilds; whether macOS keeps both grants across rebuilds still needs a test.
- **Panel:** one reusable non-activating `NSPanel` on the display of the focused window (the pointer's display as a fallback), centred, no animation. "All displays" adds windows; it never adds a second panel.
- **Settings:** one page of Apparate-style cards, no tabs.
- **Why AltTab is heavy:** it solves a broader problem (every Space, minimized and windowless apps, continuous tracking, background capture), and capture is bounded by the OS, not the app.

## Claude changed position

| Topic | Claude's report | Now | Why |
| --- | --- | --- | --- |
| Order | Front-to-back stacking order at the moment of the shortcut; no tracking | Recency of focused windows: the activation notification plus one Accessibility observer on the front app, seeded from stacking order at launch | Codex: stacking order is not recency. Clicking an app in the Dock brings *all* its windows forward, so a quick ⌘Tab would return to the wrong window of that app. The observer is event-driven and cheap. |
| Owning ⌘Tab | Turn off the Dock's two symbolic hotkeys (private), restore on quit | An event tap owned by Focuser that consumes only ⌘Tab and ⇧⌘Tab | Codex: a tap leaves nothing behind. If Focuser dies or hangs, the system ⌘Tab works again. The symbolic-hotkey change outlives a crash. A HopTab user showed the tap working on macOS 26.3.1; it must be proved on 27. The symbolic-hotkey route stays out unless the tap fails. |
| Quick tap | Start capturing at key-down so pictures are fresh when the panel appears | A quick tap takes no pictures | Codex: quick taps are the most common use; capturing for them adds work and may flash the recording indicator for nothing. |
| Shortcut setting | A shortcut recorder | A choice of ⌘Tab or ⌥Tab | Codex: a switcher needs a held modifier plus Tab; arbitrary chords add cases without a use. |
| Settings | No picture switch | "Show window pictures" switch | Codex: lets the user stop capture (indicator, monthly confirmation) without revoking the permission. |
| Budgets | Fresh selected picture ≤ 60 ms | Codex's realistic capture budgets, merged below | Discovery plus one capture already costs about 60 ms on this Mac. |

## Codex's positions Claude accepts with a gate

- **Private calls:** read-only private queries (Accessibility element to window ID; Space membership) are allowed. Private focus calls are used only if the spike shows the public sequence picks the wrong window or is refused. Claude expects it will be needed, because a non-activating panel cannot hand activation to another app, but agrees the spike should show it.

## Still disputed (asked in round 1)

| Topic | Claude | Codex |
| --- | --- | --- |
| Default shortcut | ⌘Tab: replacing the system switcher is the reason for Focuser. | ⌥Tab: no takeover risk; ⌘Tab only once the tap passes a crash-fallback gate. |
| "Show windows from" default | This display: matches Mission Control, which shows each display's windows on that display; shorter panel. | All displays: both windows of an app stay reachable when they are on two displays. |
| Panel material | Glass (`NSGlassEffectView`), as macOS 26 and later draw their own switcher. | Apparate's blurred popover material; glass is an alternative with legibility to measure. |
| Too many windows for one row | Wrap onto more rows, like Windows. | One row that scrolls to keep the selection visible. |
| Where the spike runs | The user's own login, with the user watching the menu bar; the tap route leaves nothing behind. | A separate test login or VM with disposable windows. |

## Merged budgets

Provisional, measured during the build.

| Measure | Target | Limit |
| --- | --- | --- |
| Shortcut → panel's first frame, after the 80 ms reveal delay | ≤ 16 ms | ≤ 50 ms |
| Tab or arrow → selection moved | ≤ 16 ms | ≤ 16 ms (p95) |
| Quick switch | No panel frame, no capture | — |
| Quick switch: release → exact window focused (verified) | ≤ 100 ms | ≤ 150 ms (p95) |
| Panel shown → selected window's fresh picture | ≤ 100 ms | ≤ 250 ms |
| Panel shown → first five fresh pictures | ≤ 300 ms | ≤ 500 ms |
| All pictures: 10 windows / 30 windows | ≤ 0.4 s / ≤ 1.2 s | ≤ 0.6 s / ≤ 1.5 s |
| Memory: idle / peak with 30 windows / pictures held | ≤ 30 / ≤ 60 / ≤ 16 MiB | ≤ 40 / ≤ 80 / ≤ 16 MiB |
| Idle | No captures, listing or polling | ≤ 0.1% of a core over five minutes |
