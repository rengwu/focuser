---
title: Decisions
section: Planning
updated: 2026-11-27
---
# Decisions

Accepted product decisions for Focuser. These are expected behaviours and choices, not implementation or verification claims.

## Round 1 — 2026-11-27

Source: the user's submitted grill form ("Focuser — round 1"), asked after the [research alignment](research/alignment.md). Where Claude and Codex disagreed, the form named both positions.

| ID | Decision | Basis |
| --- | --- | --- |
| DEC-001 | The default shortcut is ⌘Tab, replacing the system app switcher. Focuser holds an event tap that consumes only ⌘Tab and ⇧⌘Tab, and changes no system setting, so the system's ⌘Tab works again whenever Focuser is not running. Settings offer ⌥Tab instead. | User choice; Claude's position. Codex had recommended ⌥Tab by default. The tap must be proved on macOS 27 in the spike. |
| DEC-002 | Focuser uses three private calls from the start: Accessibility element to window ID, which desktop a window is on, and bringing one exact window forward and making it key. No guessing: where Focuser can't establish an exact answer, it leaves the item out or does nothing, rather than matching by size or title or switching to the wrong window. | User choice ("All three from the start"), with the note "i don't want guesses, i want it to be correct at all times". Claude and Codex had recommended the read-only calls now and private focus only if the spike needed it. |
| DEC-003 | v1 shows exactly the windows Mission Control shows: the windows on the current desktop of each display. No minimized windows, hidden apps, other desktops, fullscreen Spaces or windowless apps. | [REQ-002](requirements.md). The question about extras was left untouched, so none were asked for. |
| DEC-004 | A quick ⌘Tab switches straight back to the previous window without showing the panel and without taking pictures. Holding shows the panel after a short delay (80 ms by default). | User choice; matched both recommendations. |
| DEC-005 | Windows are ordered by when they were last focused, not by stacking order: the app activation notification plus one Accessibility observer on the front app, seeded from stacking order at launch. | Agreed by Claude and Codex in the [alignment](research/alignment.md#claude-changed-position) and stated in the context of question 4, which the user accepted. |
| DEC-006 | Pictures refresh while switching: tiles appear at once with icon, title and the previous picture (or the app icon the first time); the selected window refreshes first, then the visible ones. Pictures stay in memory only, at most 16 MiB. A setting turns pictures off, leaving app icons and titles, which is faster still. | User choice; matched both recommendations. The user's note asked for the icons-and-titles mode as a setting. |
| DEC-007 | Hovering the pointer over a window moves the selection, in addition to Tab, ⇧Tab, the arrow keys, Return, Esc, releasing the modifier and clicking. No close, quit, hide, minimize or search keys in v1. | User choice. Claude had recommended no extras. Hover should move the selection only when the pointer actually moves, not when the panel appears under a resting pointer (Claude's note for the build). |
| DEC-008 | The panel is one row of pictures, each with its app icon and window title above it, the selection outlined. | User choice; matched both recommendations. |
| DEC-009 | When the windows don't fit in one row, the panel wraps onto more rows. | User choice; Claude's position. Codex had recommended one scrolling row. |
| DEC-010 | The panel is Liquid Glass by default; Settings offer the blurred material Apparate's panel uses. | User's note: "both is fine, let the user pick in settings. glass by default." Claude had recommended glass, Codex the blurred material. |
| DEC-011 | Pictures are 128 pt tall by default, adjustable in Settings with a slider. | User choice and notes. Proposed range 80–200 pt (see [open questions](#open-questions)). |
| DEC-012 | "This display" is the display with the focused window, or the pointer's display when nothing is focused. There is always one panel, on that display. | User choice; matched both recommendations. |
| DEC-013 | "Show windows from" defaults to All displays. | User choice; Codex's position. Claude had recommended This display. |
| DEC-014 | Settings for v1: shortcut (⌘Tab or ⌥Tab), show windows from, show window pictures, picture size, panel material, delay before the panel appears, launch at login, hide the menu bar icon, apps to leave out, and permission status with buttons to open System Settings. They are split into toolbar tabs, like Apparate. | User's selections and note ("split it to tabs, like apparate"). Claude and Codex had recommended five settings on one page. |
| DEC-015 | First launch shows a setup window with the two permission steps and their state. Closing it leaves Focuser working with what was allowed. | User choice; Claude's recommendation. |
| DEC-016 | Platform and release as Apparate: macOS 27, Apple Silicon only; Swift 6.4 and AppKit, SwiftPM and `build.sh`, no third-party packages; a `FocuserCore` library without AppKit, the app, and a test executable; ad-hoc signed with the designated requirement `identifier "local.focuser"`; GitHub Releases, manual updates, MIT licence; no network access, updater or telemetry; pictures never touch disk; settings in UserDefaults; local git, one commit per brief, nothing pushed without the user's go-ahead. | User choice; matched both recommendations. |
| DEC-017 | The [merged budgets](research/alignment.md#merged-budgets) are accepted as provisional goals, measured during the build and revisited then. | User choice; matched both recommendations. |
| DEC-018 | Next: a spike proves the risky parts, then the plan, then the build. | User choice. Claude had suggested writing the plan during the spike; the user chose the plan after it. |
| DEC-019 | The spike runs on the user's own login, with the user watching. | User choice; Claude's position. Codex had recommended a separate test login or a VM. |

## Round 2 — 2026-11-27

Source: the user's submitted grill form ("Focuser — round 2"), asked before M4 while M1 was being built. The user also granted Screen Recording to `local.focuser` (question 19).

| ID | Decision | Basis |
| --- | --- | --- |
| DEC-020 | Settings has three toolbar tabs. **General:** switch windows with, show windows from, launch at login, show menu bar icon, and permission status. **Appearance:** show window pictures, picture size, panel material, delay before the panel appears. **Apps:** apps to leave out. | User choice; matched Claude's recommendation. Refines DEC-014. |
| DEC-021 | The picture-size slider covers 64–256 pt; the default stays 128 pt. The panel still shrinks to fit the display, down to 40 pt. | User choice. Claude had recommended 80–200 pt. |
| DEC-022 | The delay slider covers 0–250 ms; the default stays 80 ms. | User choice; matched the recommendation. |
| DEC-023 | In Apps, + shows a menu of running apps plus **Choose Other App…** (a file panel); − removes the selected app. Apps are stored by bundle identifier. | User choice; matched the recommendation. |

## Round 3 — 2026-11-27

Source: the user's submitted grill form ("Focuser — round 3 (icon)"), which offered four first icon directions (Spotlight, Lens, Brackets, Panel).

| ID | Decision | Basis |
| --- | --- | --- |
| DEC-024 | Icon design is deferred. Until it resumes, Focuser has no custom app icon, and the menu bar uses an SF Symbol as a stand-in. | User's note: "leave icon design alone for now. defer it". |

## Corrections

- **2026-11-27, DEC-001.** The round-1 form said that if Focuser "quits, crashes or hangs, the system's ⌘Tab works again on the next press". The [spike](spikes/2026-11-27-switching.md) measured it: a quit or `kill -9` gives the system ⌘Tab back at once, and a busy main thread doesn't delay typing, because the tap has its own thread. But while the *whole process* is stopped, macOS holds keyboard input for about 5.5 s until it disables the tap; then typing and the system ⌘Tab work again, and the first held key arrives late. The build keeps the tap callback light on its own thread and adds an in-process watchdog that turns the tap off if that thread stops responding; a process stopped by a debugger can still cause the pause. The decision stands; this corrects its basis.

## Open questions

- **App icon.** Deferred by the user ([DEC-024](#round-3-2026-11-27)); the four first directions are kept for when it resumes.
- **Publishing.** Whether and where to publish, before release (M5).

Settled since round 1: the settings tabs, slider ranges and how apps are left out (round 2); a second display is available for testing (2560 × 1440, used in the spike).
