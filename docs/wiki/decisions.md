---
title: Decisions
section: Planning
updated: 2026-12-10
---
# Decisions

Accepted product decisions for Peekaboo. These are expected behaviours and choices, not implementation or verification claims. The app was called Focuser until [DEC-046](#requests-2026-12-10), and the entries before it keep that name.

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

## Round 4 — 2026-11-27

Source: the user's submitted grill form ("Focuser — round 4 (publishing)").

| ID | Decision | Basis |
| --- | --- | --- |
| DEC-025 | Publish a public repository at github.com/rengwu/focuser, with no release yet. The README explains how to build from source. `Focuser.zip` and the release notes stay local drafts until a release is wanted. This defers the GitHub Releases part of DEC-016. | User's choice "Something else" with the note "public repository with no release yet", and the repository option. |
| DEC-026 | Before the first push, rewrite the local history: absolute home paths become `~`, the per-user temporary-directory token is removed, and the real menu-bar screenshot (`indicator-observation.png`) is dropped. The milestone commits stay. The commit name and email stay as they are. | User's choices from the privacy review's findings. |
| DEC-027 | Remove the translucent backing behind each window title, added in M3. Captions should be legible because the Glass panel has a visible backdrop of its own that encompasses the tiles. The strength of that backdrop goes to the user as a visual review. | User chose "Remove them", with the note "i don't see a encompassing backdrop..". Claude reads the note as the Glass panel showing no backdrop over bright wallpaper. |

## Round 5 — 2026-11-27

Source: the user's first hands-on test of the M4 build, their notes on four screenshots, and the grill form that followed ("Focuser — round 5 (your test feedback)").

| ID | Decision | Basis |
| --- | --- | --- |
| DEC-028 | Focuser's own ordinary windows (Settings and setup) appear in the switcher, as they do in Mission Control. The switcher panel itself never does. This replaces M1's rule that excluded every window owned by Focuser. Minimized windows, other desktops and hidden apps stay out (DEC-002, DEC-003). | User chose only "Focuser's own Settings and setup windows", noting "focuser settings IS in mission control … but was left out in focuser's switcher". |
| DEC-029 | The shortcut is a field that records the keys you press, replacing the ⌘Tab / ⌥Tab choice. ⌘Tab stays the default. It accepts any key held with ⌘, ⌥ or ⌃: hold the modifier to keep the panel open, as now. It also accepts a function key on its own (F1–F20): the panel stays open until Return, Escape or a click. Shift is never part of the shortcut, because adding it goes backwards. | User's note "this should just be a shortcut key input that accepts a wide range", and their choice of "Also keys on their own" in the form. Claude limited lone keys to function keys so that typing isn't affected. |
| DEC-030 | New setting **Show switcher panel on**: Active display (default) / Display with the cursor / All displays. All displays shows the same panel on every display, with one shared selection. This amends DEC-012's "always one panel". | User's request and form choice. |
| DEC-031 | "Show windows from" becomes **Active display only** / All displays. The active display is the display the panel is on: the cursor's display when the panel follows the cursor; otherwise the focused window's display (or the pointer's display when nothing is focused, as DEC-012 says), including when the panel is on all displays. | User's note "active display only" and their form choice. |
| DEC-032 | Permissions move to their own fourth Settings tab, **Permissions**, after Apps. This amends DEC-020. | User's question "can permissions be shown in a separate tab?" |

## Round 6 — 2026-11-27

Source: the user's submitted grill form ("Focuser — round 6 (Glass backdrop)"), comparing three backdrop strengths in light and dark over bright, white and black wallpaper ([captures](verification/runs/2026-11-27T135946Z-m5-glass.md)).

| ID | Decision | Basis |
| --- | --- | --- |
| DEC-033 | The Glass panel's whole-panel backdrop is Medium: 46%. The weakest title in the comparison measured 7.27:1. | User's choice; matched Codex's and Claude's recommendation. |

## Round 8 — 2026-12-03

Source: the user's submitted grill form ("M8: Codex won't write the crash test"). Round 7 only set a time for the M7 run.

| ID | Decision | Basis |
| --- | --- | --- |
| DEC-034 | No crash self-test. The release notes list a crash as untested, and the process-stop limitation names its real cause: a debugger breakpoint or `kill -STOP`, not a hang. | The [M8 brief](build/m8-crash-handback.md) asked Codex for a test that crashes Focuser's own worker. Codex's provider filter hid its replies twice. The user chose to skip the test over Claude writing it. |

## Round 9 — 2026-12-07

Source: the user's submitted grill form ("Panel rows: balancing wrapped windows"), after a test that showed 9 + 1 rows.

| ID | Decision | Basis |
| --- | --- | --- |
| DEC-035 | When windows wrap, keep the row count and picture size, and split the windows across the rows as evenly as possible (10 windows → 5 + 5). Pictures don't shrink to avoid wrapping. | User chose "Balanced rows" over shrinking first or a left-aligned grid. |
| DEC-036 | Balance by row width, not window count. The extra window of an odd count goes wherever it makes the widths closest. | User's choice. |

## Requests — 2026-12-07

| ID | Decision | Basis |
| --- | --- | --- |
| DEC-037 | Add a Settings switch, **Keep panel open until a window is chosen**, off by default. With it on, releasing the modifier doesn't choose. Return or a click chooses, Escape cancels, and the system screenshot shortcuts work while the panel is open. | The user's request, so they can screenshot the panel to give feedback. |
| DEC-038 | With window pictures off, the panel follows macOS ⌘Tab. Each window is a large app icon, with no picture well and no second small icon, and a one-line caption below it. Every caption is always shown. Unselected captions truncate at the tail. When the selected caption is too long, it scrolls as a looping marquee. | The user's choice of option B in the round-11 visual spikes, with their note: "all items' text should be shown at all times. truncate when unselected. when selected and its too long, marquee it and loop it." |
| DEC-041 | While the panel is shown, in any session type, a click anywhere outside it cancels the session. No window is chosen, and the click is consumed (with its mouse-up), so the clicked window doesn't come forward either. The screenshot-tool exception from M10 stays. | The user's request: "the panel will be closed/cancelled and no window is switched to". Claude reads "no window is switched to" as also covering the clicked window. |

## Requests — 2026-12-09

| ID | Decision | Basis |
| --- | --- | --- |
| DEC-043 | A window that appears without focus goes directly behind the focused window, or first when nothing is focused, as of when Focuser first sees it on screen. Later focus changes push it back as usual. A window that leaves the screen (minimized, hidden, on another desktop) keeps its place and gets it back when it returns. Only closed windows are forgotten. A brand-new focused window whose exact ID isn't ready yet is read again until it is. This changes [DEC-005](#round-1-2026-11-27), under which windows never focused went to the back in stacking order and windows that left the screen lost their place. | The user's request: "by 'recency' logic, it should be at the front, or second item, if there's another window currently in focus". Claude added: notice new windows at each focus change, not only at ⌘Tab; count only never-seen windows as new; read focus again during the 0.3 s ID gap. The user replied "grill-form if needed, otherwise start". |

## Icon — 2026-12-07

Source: the user's submitted grill forms ("App icon direction — round 6", "Iris icon — refine" and "Menu bar icon"), and their answer to whether to add the icon to the build.

| ID | Decision | Basis |
| --- | --- | --- |
| DEC-039 | The app icon is the Iris, "Refined blue": an eye whose pupil is a window, on an off-white tile, built as an Icon Composer document and compiled into the app by `build.sh`. Replaces the deferral in [DEC-024](#round-3-2026-11-27). See [App icon](design-icon.md). | User ticked only Iris in round 6, chose "Refined blue", then chose "Add and wire it in". |
| DEC-040 | The menu bar icon is an eye whose pupil is an outlined window with a title bar ("Eye + window"), drawn in code as a template image. Replaces the `macwindow.on.rectangle` SF Symbol stand-in. | User's choice in the "Menu bar icon" form, over an almond eye with a solid pupil, an iris ring and a solid disc. |

## Icon — 2026-12-10

Source: the user's submitted grill forms ("New app icon — in the manner of ktnr", "New app icon — Peekaboo, refined", "New app icon — Polished, title bar" and "Menu bar icon — after Peekaboo"), after eight rejected rounds the same day.

| ID | Decision | Basis |
| --- | --- | --- |
| DEC-044 | The app icon is Peekaboo: a puffy black window with two white oval eyes and a recessed notch in its title bar, on a white-to-violet tile, in the manner of ktnr's Dribbble icons. It is built as an Icon Composer document and compiled into the app by `build.sh`. Replaces [DEC-039](#icon-2026-12-07). See [App icon](design-icon.md). | User picked Peekaboo ("lets improve this further"), then Polished ("settle with polished", without the three title-bar dots), then the Notch title bar. |
| DEC-045 | The menu bar icon is the app icon's window in one colour: a filled squircle with the two eyes cut out, without the notch, drawn in code as a template image. Replaces [DEC-040](#icon-2026-12-07). | User picked "Solid" in the "Menu bar icon — after Peekaboo" form, with the note "no need top tab (line) indicator". |

## Requests — 2026-12-10

| ID | Decision | Basis |
| --- | --- | --- |
| DEC-046 | The app is called Peekaboo, after its icon, and nothing is called Focuser any more: the app and executable, the bundle ID (`local.peekaboo`), the Swift package and its targets (`Peekaboo`, `PeekabooCore`), the icon document, the build outputs (`build/Peekaboo.app`, `build/Peekaboo.zip`), the GitHub repository (`rengwu/peekaboo`), and the current docs. Settings are not carried over from `local.focuser`: users of Focuser 0.1.0 allow the permissions again and start from default settings. Dated records (evidence, verification runs, briefs, research, spikes, the 0.1.0 release notes and the decisions above) keep the old name. | The user's request: "rename the app to "Peekaboo", ditch "focuser". update the git repo too". For the bundle ID they chose "Change, start fresh" over keeping settings or keeping `local.focuser`. |

## Corrections

- **2026-11-27, DEC-001.** The round-1 form said that if Focuser "quits, crashes or hangs, the system's ⌘Tab works again on the next press". The [spike](spikes/2026-11-27-switching.md) measured it: a quit or `kill -9` gives the system ⌘Tab back at once, and a busy main thread doesn't delay typing, because the tap has its own thread. But while the *whole process* is stopped, macOS holds keyboard input for about 5.5 s until it disables the tap; then typing and the system ⌘Tab work again, and the first held key arrives late. The build keeps the tap callback light on its own thread and adds an in-process watchdog that turns the tap off if that thread stops responding; a process stopped by a debugger can still cause the pause. A genuine crash, as opposed to `kill -9`, is untested ([DEC-034](#round-8-2026-12-03)). The decision stands; this corrects its basis.

## Open questions

- **Liquid Glass panel (shelved 2026-12-07).** The attempt to match the system ⌘Tab look is saved on branch `shelf/m16-liquid-glass` (`43c1a85`, pushed to GitHub). Findings: public NSGlassEffectView frosts in an inactive window; the private `_setForceMainAppearance:` makes Clear glass clear, but no tested blur level suited the user. Glass and Blurred stay as committed.

None at present.

Settled since round 1: the settings tabs, slider ranges and how apps are left out (round 2); a second display is available for testing (2560 × 1440, used in the spike).
