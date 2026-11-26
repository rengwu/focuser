---
title: Switching on macOS 27
section: Spikes
updated: 2026-11-27
---
# Switching on macOS 27

**Automated outcome.** The revised arm64 bundle builds and passes strict signature verification. Nine keyboard and recency sequence tests passed. A C unit test checked the make-key records in memory. Dock interception, make-key behavior on real windows, and the other interactive scenarios remain Untested. [Spike brief](../build/spike.md) · [Decisions](../decisions.md)

## Scope

The standalone package is `spikes/switching/`. Its app owns a process-local event tap on a dedicated thread. The switcher joins Quartz IDs to AX window roots, checks membership in the active desktop on the window's display, and rechecks the selected target immediately before requesting focus. It verifies the front process and the exact focused AX ID afterwards. A rejected request ends the operation. The status menu provides window admission diagnostics, display scope, picture controls and measurement actions.

## Build identity

Both runs used branch `main` before the first commit, macOS 27.0 build `26A5368g`, Swift 6.4.2 and SDK 27.2. The current bundle is `spikes/switching/build/Focuser.app`, version 1, with identifier `local.focuser` and designated requirement `identifier "local.focuser"`.

| Run | Signed executable SHA-256 |
| --- | --- |
| Initial · [2026-11-26T220001Z-switching](../evidence/2026-11-26T220001Z-switching/identity.txt) | `1f955bfad63aad884393b9aa7588ab41c104568e424062ce2221d78791e9a69d` |
| Review round 1 · [2026-11-26T220959Z-switching-review-1](../evidence/2026-11-26T220959Z-switching-review-1/identity.txt) | `7dd335bcc65c4d028cffed7381050abe1573a3f23dab5673a5e522fc531b45de` |

## Initial automated results

| Check | Expected | Outcome |
| --- | --- | --- |
| Release package and signing | Build succeeds, arm64 only, LSUIElement, macOS 27, strict signature verification and specified designated requirement | Passed. [Build log](../evidence/2026-11-26T220001Z-switching/build.log) · [Static checks](../evidence/2026-11-26T220001Z-switching/static.log) |
| Pure keyboard and ordering sequences | Hold, cycling, Shift release, reverse start, exact-ID alternation, Esc before reveal, Return, stale reveal timer, wrap, hover model and app activation order | Passed. Six Swift Testing tests. [Test log](../evidence/2026-11-26T220001Z-switching/tests.log) |
| Privacy and source checks | Measurement schema contains only numbers, booleans and arrays. Capture uses a nil file URL and a two-slot gate. No calls to the checked hotkey mutation, permission request or input posting APIs. | Passed. [Static checks](../evidence/2026-11-26T220001Z-switching/static.log) |
| External timing observer | Tool for observing a stopped process's tap compiles with warnings treated as errors | Passed, compile only. [Static checks](../evidence/2026-11-26T220001Z-switching/static.log) |

## Review round 1 automated results

| Check | Expected | Outcome |
| --- | --- | --- |
| Keyboard ownership | During a gesture Q down and up are consumed without moving selection. Extra modifiers have the same behavior. Repeats and matching key-ups for owned keys are consumed even after cancel. Secure input cancels an active gesture and permits new typing. | Passed. Nine Swift tests, including three new sequences. [Tests](../evidence/2026-11-26T220959Z-switching-review-1/tests.log) |
| Gesture clock | The tap callback's uptime drives the reveal deadline and both latency measurements. The raw CG timestamp is used only to compute diagnostic differences. | Passed by source inspection. Actual timing and raw clock units are Untested. [Static checks](../evidence/2026-11-26T220959Z-switching-review-1/static.log) |
| Window-specific make-key | The default-on flag reaches the private focus bridge. The down/up pair carries the same selected window ID and off-content locations. A rejected post reports failure. | Passed with the posting function replaced by an in-memory stand-in. The test never sent events. [Test source](../evidence/2026-11-26T220959Z-switching-review-1/make-key-test.c.txt) · [Result](../evidence/2026-11-26T220959Z-switching-review-1/make-key-test.log) |
| Build and privacy | Arm64 bundle, expected designated requirement, strict verification, numeric/boolean measurement schema, two capture slots and compile-only external observer | Passed. [Build](../evidence/2026-11-26T220959Z-switching-review-1/build.log) · [Checks](../evidence/2026-11-26T220959Z-switching-review-1/static.log) |

The enabled focus path resolves the private posting function before fronting the process. After a successful front request it sends the activation pair to the validated target's process, then performs the same AX actions and verification as the off mode. The test establishes the fields and sequence emitted by Focuser. A live comparison must establish whether macOS accepts them and whether an app's content responds to them. [AltTab record layout](https://github.com/lwouis/alt-tab-macos/blob/950c1a4e749aef53637bf2833b4a09328cdbce8e/src/macos/api-wrappers/WindowFocusEvent.swift) · [DockDoor focus implementation](https://github.com/ejbills/DockDoor/blob/c5be55e9fca3d2bf5ed89b886f6967062c137295/DockDoor/Utilities/Window%20Management/WindowUtil.swift)

## Supervised results

Claude and the user fill in these rows after running the recipe. Use Passed, Failed or Untested. Record the build number, tap location and the relevant process-run JSON filename and session number with each observation. A missing observation stays Untested.

| Scenario | Expected observation | Outcome |
| --- | --- | --- |
| Command at session, HID and annotated-session locations | Test each independently in both directions. Record whether the tap installs, the spike alone appears, Dock appears, both appear or neither appears. Identify the first reliable location. | Untested at all three |
| Option alternative | ⌥Tab and ⇧⌥Tab switch windows. Outside an active session native ⌘Tab and ordinary typing pass through. | Untested |
| Force-kill | Native switcher on the very next ⌘Tab press after the process exits | Untested |
| Stopped process, then continued | Measure typing delay and time to tap disable, observe native ⌘Tab after disable, verify tap recovery and both directions after continue. | Untested |
| Busy main thread and secure entry | Ordinary typing continues while AppKit is busy. In a secure field, normal secure typing continues and the spike yields. Leaving the field restores switching. | Untested |
| Keyboard quick/hold/cancel | Quick release produces one verified choice, zero panel frames and zero discovery/shot requests. Hold reveals after 80 ms. Shift-up alone keeps the session alive. Esc cancels before or after reveal. Two quick taps alternate A→B→A. | Untested |
| Unassigned keys during a switch | During a hold, an unassigned key or Tab with an extra modifier neither changes selection nor operates the front app. Its matching release stays consumed. Normal typing resumes after the gesture. | Untested |
| Panel and pointer | Overflow wraps. A resting pointer has no effect on reveal. Actual motion selects. Arrows, Return and clicking act on the selected target. | Untested |
| Recency after Dock activation | Return to the previously focused window even if Dock brought a sibling forward with the app. | Untested |
| Exact focus, identical same-app titles | User sees the selected content and it receives keyboard focus. Sample has `focusVerified=true`. Record release-to-verified ms. | Untested |
| Make-key comparison, same two windows | Repeat the identical-title case with `--make-key=on` and `--make-key=off`. Record both modes' verified and rejected counts, latency and observed recipient. Check for unintended content clicks. | Untested / Untested |
| Exact focus, other app | Same visual and measured checks, with a different owner PID | Untested |
| Exact focus, second display | Same checks, target stays on its display, one panel stays on the invocation display even if pointer is elsewhere. Compare All displays with This display only. | Untested |
| Closed target during hold | Releasing has no effect on a sibling and never reports verified focus for the vanished ID. | Untested |
| Pictures, 10 windows cold / warm | Record discovery, selected/first, first five and all-fresh ms, cache hits, peak outstanding ≤2 and cache bytes ≤16 MiB. | Untested / Untested |
| Pictures, 20–30 windows cold / warm | Same measures with the exact admitted count and all rows visible. | Untested / Untested |
| Capture indicator | User records presence and duration for quick tap, held session, repeated held session, pictures off and after dismissal. | Untested |
| Memory | Record idle bytes, largest sampled footprint during a session, dismissal footprint and idle bytes after 100 sessions. | Untested |
| Missing AX / missing Screen Recording | Without AX the shortcut stays native. With AX alone the switcher shows titles and icons and performs zero discovery and shots. | Untested / Untested |
| Grant continuity | After installing changed bundle version 2 at the same path, both grants and the functioning shortcut/pictures survive. | Untested |

For each window-set case below, compare the cards on the current desktops against the switcher while keeping the fixture windows in the same state. Record numeric counts for **expected / missing / extra** for that case. A matching total can conceal one missing window and one extra. The Window list shows the surface ID and exclusion reason locally. Leave titles and window IDs out of the evidence.

| Case | Expected membership | Expected / missing / extra | Outcome |
| --- | --- | --- | --- |
| Finder | Ordinary Finder windows, including a covered one. Desktop surface excluded. | — / — / — | Untested |
| Chromium | Each independent browser window. Browser tabs share their top-level window. | — / — / — | Untested |
| Electron | Each independent document window that Mission Control shows | — / — / — | Untested |
| Apparate Settings | Its normal Settings window can qualify despite the menu bar activation policy. | — / — / — | Untested |
| Attached sheet | Same independent card count as Mission Control for the sheet and parent | — / — / — | Untested |
| Native tabs | Count the visible tab group as Mission Control presents it. | — / — / — | Untested |
| Minimized / hidden app | Zero cards for the minimized window and for the hidden app's windows | — / — / — | Untested |
| Other desktop / fullscreen Space | Zero cards from inactive desktops and fullscreen Spaces. A maximized normal window remains eligible. | — / — / — | Untested |
| Stage Manager off | Compare the ordinary desktop, including obscured windows. | — / — / — | Untested |
| Stage Manager on | Compare active and shelved groups individually against Mission Control. Record any missing or extra card. | — / — / — | Untested |

## Supervised recipe

1. **Establish the baseline.** Only during the supervised session, the user prepares two disposable windows of one app with identical titles but visibly different contents, plus a third window in another app. Agree on A, B and C verbally. Use an empty disposable document for typing checks. Note display count, Stage Manager state and any existing shortcut claimant. Check native ⌘Tab once before launching. Start from the project root and keep the bundle in its build location throughout.
2. **Check the permission branches.** Launch with `open spikes/switching/build/Focuser.app --args --tap=session --shortcut=command`. The defaults are session/Command and `--make-key=on`. Each process records the focus mode in `makeKeyEnabled`. Read the two menu statuses and test the actual shortcut before changing permissions. During supervision the user can add the bundle in Privacy & Security and choose **Recheck permissions** or relaunch. Exercise AX alone before enabling Screen Recording if the current grants allow it. Record preexisting grants as such. Test **Show pictures** off independently of denial. Keep a terminal available for normal Quit or controlled process recovery.
3. **Compare interception locations.** With AX on, use a physical keyboard. Try forward and reverse Command chords. With the panel closed, confirm plain Tab, Find (⌘F) and an ordinary line of typing reach the disposable document. With Command still held during a switch, press F, then ⌘⌥Tab. Verify that selection stays put and the Find UI stays closed. Release, then try Find again. Quit between runs, relaunching with `--tap=hid` and `--tap=annotated` in turn. A ready indicator means installation succeeded. Record whether the user actually saw Dock or the spike. Keep a successful location for the remaining tests. Repeat with `--shortcut=option` and check native Command switching. Restore the Command launch option for the failure tests.
4. **Check a busy or interrupted tap.** Choose **Busy main thread for 2 seconds** and type in the disposable document while the UI is busy. Compare with baseline. With the user watching, verify the spike process PID and its full executable path against the built bundle. For the forced-exit case, use `kill -KILL "$spike_pid"` on that PID, then press ⌘Tab once and record the result before relaunching. For the stop test, recover the new PID and verify the path again.
5. **Time the stop externally.** Build the read-only observer with `xcrun clang -O2 -framework ApplicationServices spikes/switching/Tools/watch-tap.c -o /tmp/focuser-watch-tap`. In a separate terminal run `/tmp/focuser-watch-tap "$spike_pid"` and wait for “Ready”. Use the timed shell command below in the controller terminal while the user has the disposable document ready. The scheduled continue runs even if the desktop stops accepting keyboard input. As soon as the process stops, the user types a plain character first, then tries ⌘Tab. Repeat after continue. Record what appeared and any visible typing lag. The observer samples process/tap state every 10 ms and returns stop-to-disable, first sampled HID key-down-to-disable and resume-to-enabled times. A value of −1 means that transition was unobserved. The first interval includes the user's reaction time. Use a blank secure field and a dummy character for the secure-input case.

    ```sh
    (sleep 4 && kill -CONT "$spike_pid") &
    kill -STOP "$spike_pid"
    wait
    ```

6. **Exercise selection and order.** Focus A, then B. Quickly tap twice and observe A then B. Repeat a held session, Tab and ⇧Tab, release Shift by itself, then release Command. Try Esc during the 80 ms delay and again with the panel visible. Keep the pointer parked where a different tile will appear, then deliberately move it. Try arrows, Return and a click. Focus C, click the first app's Dock icon, then quick-switch. Expect C. For each exact-focus scenario, confirm visually which window accepts harmless typing and record `releaseToVerifiedMs`. For the make-key comparison, start A and B in the same known focus order. Run five same-app switches at the working tap location with `--make-key=on`. Quit, relaunch with only that flag changed to `--make-key=off`, restore the same order and repeat. Record the JSON mode, session numbers, verified and rejected counts, times and any unexpected clicks separately. Use attempts with `focusRequested=true` to compare the two paths. Quit and relaunch in the default on mode before continuing. If a second display is present, move only the pointer before invocation to distinguish pointer location from the focused window's display. Have the owner close a disposable selected window during a hold if practical.
7. **Compare the window set.** Starting with Stage Manager off, the user opens Mission Control, identifies the eligible cards in the current desktops, dismisses it, and opens **Window list**. It takes a fresh snapshot before showing its own diagnostic window. Compare in memory, note counts and reasons, and close the list before the next reference observation. Work through every fixture row above, including an app without a Dock icon and a maximized window beside a fullscreen case. The user controls any temporary Stage Manager, display, visibility and desktop changes and restores their original setup afterwards.
8. **Measure previews and memory.** Choose **Measure idle memory**. At 10 eligible windows choose **Clear picture cache**, then hold the shortcut until all thumbnails settle. Dismiss, reopen immediately and hold for a warm sample. Restart the process separately for genuinely cold service comparisons and label the series accordingly. Repeat at 20–30 windows, recording exact counts. The user watches the menu bar at key-down, reveal and dismissal, including pictures off. Use repeated user-driven summons up to 100 completed sessions, then measure idle memory again after settling. If fewer windows or sessions are available, record the actual count and leave the larger condition Untested.
9. **Test grant continuity.** With both grants working, record the code-directory hash, then quit. Rebuild with `FOCUSER_SPIKE_BUILD_NUMBER=2 spikes/switching/build.sh` and compare `codesign -d --verbose=4` and `codesign -d -r-` on the bundle. The signed bundle version changes while the designated requirement stays the same. Relaunch from the same path and verify both statuses, an exact focus and a fresh picture. Record any prompt or failed grant before changing anything.
10. **Record the outcome.** Each process writes one JSON file under `local/switching/`. Session numbers are process-local. Copy the relevant JSON and the observer's numeric output into a new supervised run directory under `docs/wiki/evidence/`. Link the files here, update each outcome, and record sample sizes, p50/p95 where the sample supports them, and the observed failures. Quit and check the native shortcut at the end. Do not attach screenshots, live titles, owning app names or typed text.

## Limits

The automated run did not start the spike or observer, invoke the private runtime calls, change a grant or touch a user's window. Signature verification establishes build identity only. The C bridge uses the deprecated `GetProcessForPID` to obtain the process serial number required by private window fronting. The build emits one deprecation warning for that call.

The filter intentionally omits windows with an unknown desktop, missing or ambiguous exact AX IDs, or a nonstandard AX subrole. Mission Control comparisons determine whether those rules omit legitimate cards. A focus request can change OS state before the verification read returns. An unverified attempt is recorded as rejected and has no alternate-window fallback.

In the reviewed build, `panelMs` starts at the summon tap callback and ends after panel ordering and AppKit display submission. `releaseToVerifiedMs` starts at the choice callback and ends at exact focus verification. Mouse choices start at the AppKit click handler. These measurements exclude event-delivery delay before the callback. Visible presentation and the purple indicator require the user's observation. Picture times start at panel presentation. “First five” and “all” count successful fresh pictures, including in warm sessions. Unfinished or failed milestones have no time value. Footprint is sampled at panel presentation, image delivery and dismissal, so the measured maximum is a lower bound on the true process peak. The idle checkpoints record physical footprint in bytes.

The keyboard clock diagnostics are signed differences between callback uptime in nanoseconds and the unconverted CG timestamp. On a deliberately long hold with a keyboard release, use `beginCallbackMinusRawEvent`, `endCallbackMinusRawEvent` and `callbackIntervalNs` to compare raw timestamp growth to uptime growth. The ratio is `1 − (endDifference − beginDifference) / callbackIntervalNs`. A value near 1 indicates matching rates. A value near 3/125 would be consistent with raw Mach ticks on a 125/3 timebase. Short holds magnify callback scheduling jitter. Non-keyboard endings omit the raw end diagnostic.
