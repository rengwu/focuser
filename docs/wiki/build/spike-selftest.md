---
title: Spike brief — self-test
section: Build
updated: 2026-11-27
---
# Spike brief — self-test

Written by Claude for Codex on 2026-11-27, during the supervised session of the [switching spike](spike.md). The user asked that Claude verify without involving them wherever possible. This brief turns the rest of the supervised recipe into an automated self-test that Claude runs. Pushback first, then build.

## Already observed with the user

Record these in the run record as supervised results, observed by the user on 2026-11-27 with build 1, session tap, Command, make-key on. Measurement files: `local/switching/AB2CC251-9D9F-4FC9-BD06-85822C26B89A.json` (the run with these sessions) and `B7B93723-D2B6-4B7E-B585-D0C9E651B983.json` (the relaunch). Two displays were connected (3456 × 2234 built-in, 2560 × 1440 external); Stage Manager off.

| Scenario | Outcome |
| --- | --- |
| Without Accessibility, ⌘Tab stays the system switcher | Passed |
| Session tap: holding ⌘Tab shows only Focuser's panel; the system switcher never appears | Passed |
| Quick taps alternate between the last two windows with no panel | Passed (8 quick sessions, no panel frame) |
| Tab, ⇧Tab, Q swallowed (nothing quit), Esc closes without switching | Passed (user's observation; no sample had `canceled: true`, so check that Esc is recorded) |
| Two Finder windows with identical titles alternate exactly | Passed |
| After clicking an app in the Dock, a quick ⌘Tab returns to the previously focused window | Passed |
| Panel appears on the focused window's display, not under the pointer; focus moves to a window on the other display, which stays there | Passed |
| After `kill -9`, the system ⌘Tab works on the first press | Passed |
| Freeze (`SIGSTOP`) | Not run; the user skipped it |

Measurements from those sessions: listing 20–50 ms (277 ms on the first, cold call); panel 119–161 ms after key-down (80 ms delay included); quick release → verified focus 37–175 ms; callback minus raw event 0.13–1.2 ms, so event timestamps are uptime nanoseconds on this Mac. All 16 sessions verified exact focus; 3 needed no request because the selection was already focused.

## Goal

A self-test Claude can start with one command, which runs every remaining scenario that can run without a person, and reports Passed, Failed or Untested for each with its numbers. The user does nothing during it except leave the Mac alone.

## What it covers

1. **Keyboard session, repeated:** quick taps, hold and cycle, ⇧Tab, Shift released alone, Esc during the 80 ms delay and with the panel open (check `canceled` is recorded), Return, arrows, unassigned keys swallowed, ⌥Tab mode (launch flag), make-key on and off on the same-app case.
2. **Pointer:** a panel that appears under a resting pointer doesn't change the selection; moving the pointer does; clicking chooses.
3. **Window set against Mission Control:** open Mission Control, read the window cards from the Dock's accessibility tree, close it, and compare with the inventory (counts expected / missing / extra; match by window identity in memory, never written). Run it on the user's current desktops and on fixtures. If Mission Control's tree doesn't expose cards, report that case Untested and say what the tree contains.
4. **Fixtures:** a small fixture app (its own bundle, identifier `local.focuser.fixture`) that the self-test launches and controls: two windows with identical titles; a minimized window; a hidden app; an attached sheet; a native tab group; a fullscreen window; a window on the second display; a Settings-style window from an accessory-policy instance; secure text entry on; closing a window while a switch is held. Each fixture case checks the inventory and, where relevant, exact focus.
5. **Freeze and busy main thread:** a child driver process stops the switcher for 8 s, posts plain keys and ⌘Tab meanwhile, and measures key delivery delay, time until macOS disables the tap, what handles ⌘Tab while it is disabled (detect the system switcher; see below), and recovery after continuing. During the "busy main thread" action, key delivery delay stays near zero.
6. **System switcher detection:** decide whether the Dock's switcher is on screen (for example a Dock-owned window at a high layer while ⌘ is held). Calibrate it first with Focuser's tap off, where the system switcher must be detected.
7. **Pictures (needs Screen Recording; Untested without it):** discovery, selected, first five and all, with 10 and 20–30 fixture windows, cold and warm; peak outstanding ≤ 2; cache ≤ 16 MiB.
8. **Recording indicator, best effort:** diff the on-screen window list (Control Center and similar owners) before, during and after captures. If no reliable signal exists, report Untested.
9. **Memory:** idle, peak, and idle again after 100 synthetic sessions.
10. **Grant continuity:** rebuild with build number 2 at the same path, relaunch, and check both statuses and a working shortcut.

## Shape

- A script, `spikes/switching/selftest.sh`, that builds, launches the fixture and the spike in self-test mode, runs the scenarios in order, then does the rebuild check, and prints a short summary. Results go to a JSON report under `local/switching/` with numbers and outcomes only, which you copy into evidence as now.
- Synthetic input is posted by the spike itself (it holds the Accessibility grant) at the HID location so it passes through its own tap like real keys. Tag every posted event (event source user data) so real input can be told apart.

## Safety

- **Abort on real input.** Any keyboard or mouse event without the tag during the run stops the self-test at once, releases held modifiers, closes the fixtures and leaves the user's windows as they are.
- **Only these keys:** ⌘, ⌥, ⇧, Tab, Esc, arrows, Return. Q only while a Focuser session is confirmed active and a fixture window is frontmost, so a failure can only quit the fixture.
- Before posting anything, make a fixture window frontmost. At the end, refocus the window that was focused when the run started.
- No system settings changes (Stage Manager stays as it is; its rows stay Untested), no permission requests, no pictures or titles on disk or in evidence.
- Release every posted modifier on every exit path, including a crash of the driver.

## Checks

- Unit tests and the build still pass.
- Run the self-test yourself to debug it; real input aborts it, so a user at the keyboard is safe. Keep runs short while debugging. Claude reruns it for the review.

## Records

Update `docs/wiki/spikes/2026-11-27-switching.md`: add the user-observed rows above, describe the self-test, and keep Untested rows for what it can't cover. Report with the exact command for Claude to run.

## Pushback and answers

| # | Codex | Claude |
| --- | --- | --- |
| 1 | A stopped switcher can't watch for input or release modifiers, so the input guard runs in a separate process of the signed spike. Only child-owned fixture windows are driven. Delivery timings use plain Tab or arrows. Posting is gated on the non-prompting checks. Secure Input is checked from fixture state without sending keys while observation is unavailable. After an interruption, a new non-fixture focus chosen by the user is respected; otherwise the original window is restored. A missing Dock card ID, recording signal or permission gives Untested. The user-observed Esc result stays separate from the missing cancellation sample. | Accepted. Reading the Dock's accessibility tree and the window list on the user's real desktops stays in scope for the Mission Control comparison; their windows are never driven or focused. |
