---
title: Implementation plan
section: Planning
updated: 2026-11-28
status: Final
---
# Implementation plan

Status: **final**, written by Claude after the [switching spike](spikes/2026-11-27-switching.md) ([DEC-018](decisions.md#round-1-2026-11-27)). It builds what the [requirements](requirements.md) and [decisions](decisions.md) describe.

## What the spike settled

- A session-level event tap owned by Peekaboo gets ⌘Tab before the Dock on macOS 27; the system switcher never appears, and comes back at once after a quit or a force quit (`kill -9`). A genuine crash is untested ([DEC-034](decisions.md#round-8-2026-12-03)). ⌥Tab works the same way.
- Exact focus works: two Finder windows with identical titles, a window on the other display, and fixture windows with and without the make-key step (5/5 each). Make-key stays on, as DEC-002 asks.
- Recency by focus is right after a Dock click; quick taps never show the panel or capture.
- Grants survive a rebuild at the same path with the same requirement.
- Costs to fix in the build: listing took 20–50 ms (277 ms cold) because it asks Accessibility about every app on every switch; the panel appeared 119–161 ms after key-down against a budget of about 96 ms.
- While the whole process is stopped, keyboard input is held about 5.5 s until macOS disables the tap ([correction to DEC-001](decisions.md#corrections)). A busy main thread costs nothing.
- A brand-new window has no exact Accessibility ID for about 0.3 s, so it joins the list a moment after it appears (no guessing).
- AppKit's "Displays have separate Spaces" flag is only reliable after the app starts; desktop membership uses the WindowServer's topology.
- Mission Control's cards aren't exposed through accessibility, so parity is checked by Claude comparing a Mission Control screenshot with Peekaboo's window list.

## How the build runs

Codex builds and Claude reviews, through the jstack orchestrate workflow ([briefs](build/index.md)):

1. **Brief.** Claude writes a brief per milestone in [Build](build/index.md): the decisions that apply, the exact behaviour, references, the checks and what is off limits.
2. **Pushback.** Codex replies before writing code. If they still disagree after one exchange, the question goes to the user in a grill form with both positions named; work that doesn't depend on it continues.
3. **Build and verify.** Codex builds, runs the checks, records the run in the wiki, and reports.
4. **Review.** Claude reviews the diff and reruns the checks; findings go back as a numbered list until the review passes.
5. **Commit.** One local commit per milestone. Nothing is pushed without the user's go-ahead ([DEC-016](decisions.md#round-1-2026-11-27)).

The user asked to be contacted only for decisions or help (jstack `work-until-grill`). Questions that need the user are batched into grill forms at the milestone that needs them.

Rules for every milestone: jstack `rule-lean` and `rule-plain-ui`.

## Shape

| Part | Role |
| --- | --- |
| `PeekabooCore` (library, no AppKit) | The keyboard session, selection and recency; window admission rules over plain window facts; panel layout (tile sizes, wrapping, fitting the display); the picture cache policy; settings keys, defaults and ranges. |
| `Peekaboo` (AppKit app) | The event tap on its own thread; the window inventory (Quartz list, Accessibility, the private ID join and desktop membership); exact focus; picture capture; the panel; settings, setup and the menu bar item. |
| Tests | `swift test` with Swift Testing for `PeekabooCore`. It works on this Mac now that Xcode is installed (the spike's 9 tests); DEC-016's "test executable" pattern came from Apparate, where only Command Line Tools were present. |
| Verification driver | The spike's self-test grows into a hidden testing build (as Apparate's `APPARATE_TESTING`): synthetic input, fixture windows and the Mission Control comparison. Shipped builds exclude it. |
| `build.sh` | `build/Peekaboo.app`, arm64, ad hoc with `identifier "local.peekaboo"`, so the grants already given to the spike carry over. |

No third-party packages. Settings live in UserDefaults. Nothing is written to disk except settings.

## Milestones

### M1. Core

- Package scaffold, `build.sh`, `VERSION`, `Info.plist` (accessory app, usage descriptions).
- `PeekabooCore`: the keyboard session from the spike (every key owned during a session, one clock), selection with direction and hover, recency, admission rules as a pure function of window facts with a reason per exclusion, and panel layout: tiles keep their window's shape at the chosen height, rows wrap within 90% of the display width and the whole panel shrinks to fit its height ([DEC-008](decisions.md#round-1-2026-11-27), [DEC-009](decisions.md#round-1-2026-11-27), [DEC-011](decisions.md#round-1-2026-11-27)). Up and down move to the nearest tile in the next row.
- Settings model: keys, defaults and ranges for every [DEC-014](decisions.md#round-1-2026-11-27) setting.
- Tests for all of it.

### M2. Switching

- The event tap on its own thread, ⌘Tab by default and ⌥Tab by setting ([DEC-001](decisions.md#round-1-2026-11-27)); secure input yields; Accessibility missing leaves the shortcut alone.
- The inventory, made cheaper than the spike's 20–50 ms: Accessibility window elements cached per app by window ID and refreshed only for unknown IDs, app launch and quit; listing off the main thread; desktop membership from WindowServer topology only ([DEC-002](decisions.md#round-1-2026-11-27), [DEC-003](decisions.md#round-1-2026-11-27)).
- A watchdog thread that turns the tap off if the tap thread stops responding, and back on when it recovers.
- Recency from activation and the front app's focused window ([DEC-005](decisions.md#round-1-2026-11-27)); quick tap with no panel or capture; the 80 ms reveal ([DEC-004](decisions.md#round-1-2026-11-27)).
- Exact focus: validate, bring forward, make key, verify; no sibling fallback.
- The panel without pictures: icon and title above each tile, the selection outlined, glass by default ([DEC-010](decisions.md#round-1-2026-11-27)), one panel on the focused window's display, All displays by default ([DEC-012](decisions.md#round-1-2026-11-27), [DEC-013](decisions.md#round-1-2026-11-27)); keys, pointer hover that only follows real movement, clicks ([DEC-007](decisions.md#round-1-2026-11-27)). Views are reused, not rebuilt per switch.
- The verification driver from the spike's self-test, plus a command that prints the admitted windows for Claude's Mission Control comparison (titles on the terminal only, never saved).

### M3. Pictures

- ScreenCaptureKit screenshots at tile size while the panel is open, the selection first, two in flight, dropped on release; the previous pictures shown at once; at most 16 MiB in memory ([DEC-006](decisions.md#round-1-2026-11-27)).
- The "Show window pictures" setting, icons and titles without Screen Recording, eviction on close, lock and permission loss.

### M4. Settings, setup and menu bar

- Settings in toolbar tabs like Apparate's, in Rex-style cards ([DEC-014](decisions.md#round-1-2026-11-27)): shortcut, show windows from, show window pictures, picture size (slider), panel material, delay before the panel appears, launch at login, hide the menu bar icon, apps to leave out, and permission status.
- The setup window with the two permission steps ([DEC-015](decisions.md#round-1-2026-11-27)).
- The menu bar item: Settings… and Quit; with the icon hidden, opening the app again shows Settings.

### M5. Release preparation

Split on 2026-11-27 after the user's first test (round 5): the release build without test code, the local archive, README, release notes, the privacy review and the Glass backdrop ([brief](build/m5-release.md)). The measurement and publishing items below moved to M7.

### M6. Settings revisions

From the user's first test ([DEC-028 to DEC-032](decisions.md#round-5-2026-11-27)): Peekaboo's own windows in the switcher, a shortcut field, where the panel appears, Active display only, and a Permissions tab ([brief](build/m6-settings-revisions.md)).

### M7. Measurement, clean install and publish

Completed 2026-11-28. The source was published at `af06935` without a GitHub release. [Publication record](build/index.md)

The M5 items that need the final build ([brief](build/m7-measure-publish.md)):

- Measure every [budget](research/alignment.md#merged-budgets) on the release build; fix or record what misses.
- README, release notes, a local release archive. The app icon is deferred ([DEC-024](decisions.md#round-3-2026-11-27)).

### M8. Crash hand-back and the stop limitation

Done 2026-12-03, docs only ([brief](build/m8-crash-handback.md)). The release notes now name the real cause of the keyboard pause and list a crash as untested. The crash self-test was dropped ([DEC-034](decisions.md#round-8-2026-12-03)).

## Questions for the user, by milestone

Batched into a grill form when that milestone needs them:

- **Before M3 verification:** grant Screen Recording to Peekaboo (only the user can).
- **Before M4:** the tab grouping (with a preview), the picture-size and delay ranges, and how apps are left out.
- **Before M5 (settled).** In round 4, the user chose a public source repository and deferred a GitHub release. [DEC-025](decisions.md#round-4-2026-11-27)
