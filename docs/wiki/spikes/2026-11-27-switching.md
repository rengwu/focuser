---
title: Switching on macOS 27
section: Spikes
updated: 2026-11-27
---
# Switching on macOS 27

**Outcome.** With the Command shortcut and session tap, the user observed exact same-title window switching, cross-display switching and native fallback after a forced exit on macOS 27. Nine sequence tests and the in-memory C record test passed. [Spike brief](../build/spike.md) · [Decisions](../decisions.md)

## Scope

The standalone package is `spikes/switching/`. Its app owns a process-local event tap on a dedicated thread. The switcher joins Quartz IDs to AX window roots, checks membership in the active desktop on the window's display, and rechecks the selected target immediately before requesting focus. It verifies the front process and the exact focused AX ID afterwards. A rejected request ends the operation. The status menu provides window admission diagnostics, display scope, picture controls and measurement actions.

## Build identity

Both runs used branch `main` before the first commit, macOS 27.0 build `26A5368g`, Swift 6.4.2 and SDK 27.2. The supervised bundle was `spikes/switching/build/Focuser.app`, version 1, with identifier `local.focuser` and designated requirement `identifier "local.focuser"`.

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

The user observed these results on 2026-11-27, build 1, Command, session tap, make-key on, Stage Manager off. The built-in display was 3456 × 2234 and the external display was 2560 × 1440. The original files were `local/switching/AB2CC251-9D9F-4FC9-BD06-85822C26B89A.json` and `local/switching/B7B93723-D2B6-4B7E-B585-D0C9E651B983.json`. The observer did not mark individual session numbers. [Session measurements](../evidence/2026-11-26T233049Z-switching-selftest/supervised.json) · [Relaunch](../evidence/2026-11-26T233049Z-switching-selftest/relaunch.json)

| Supervised scenario | Outcome | Observation |
| --- | --- | --- |
| Missing Accessibility | Passed | Command-Tab opened the system switcher. |
| Holding Command-Tab | Passed | Only Focuser's panel appeared. HID and annotated-session locations remain Untested. |
| Eight quick switches | Passed | The last two windows alternated without a panel frame. |
| Tab, Shift-Tab, Q and Esc | Passed by observation | Tab and Shift-Tab cycled, Q did not quit the front app, and Esc closed without switching. The file contains zero canceled samples. |
| Identical-title Finder windows | Passed | The two windows alternated exactly. |
| Recency after a Dock click | Passed | A quick switch returned to the previously focused window. |
| Two displays | Passed | The panel appeared on the focused window's display. The selected window on the other display took focus and stayed in place. |
| Forced exit | Passed | The native switcher handled the first Command-Tab after SIGKILL. |
| Eight-second freeze | Untested during supervision | The user skipped it. |

The session notes report 16 exact verifications, three choices without a focus request, warm listing around 20–50 ms, warm panels at 119–161 ms, quick focus at 37–175 ms and callback minus raw key-down time at 0.13–1.2 ms. The saved file continued to 52 sessions. Its first 16 had 16 exact verifications, **five** choices without a request, nine sessions without a panel, a 276.87 ms cold listing and a 371.05 ms cold panel. The eight observed quick switches cannot be mapped to specific samples. All 52 verified, 47 requested focus, and none requested a picture. The relaunch recorded one more verified switch. The timestamp differences support uptime nanoseconds on this machine.

| Full 52-session run | Count | Minimum | p50 | p95 | Maximum |
| --- | ---: | ---: | ---: | ---: | ---: |
| Warm listing, ms | 51 | 16.73 | 24.96 | 47.48 | 50.43 |
| Panel after key-down, ms, including the 80 ms delay and the cold panel | 15 | 112.46 | 121.01 | 371.05 | 371.05 |
| Quick release to exact verification, ms | 37 | 14.14 | 52.73 | 149.39 | 175.34 |
| Callback minus raw key-down time, ms | 52 | 0.13 | 0.20 | 1.36 | 4.29 |

Percentiles use nearest rank. The supervised run had Accessibility and no Screen Recording. Pictures, their indicator, Stage Manager on, secure typing, the Option shortcut, private make-key off, memory after 100 sessions and grant continuity were Untested during supervision.

For manual window-set checks, compare the cards on the current desktops against the switcher while keeping the fixture windows in the same state. Record numeric counts for **expected / missing / extra** for that case. A matching total can conceal one missing window and one extra. The Window list shows the surface ID and exclusion reason locally. Leave titles and window IDs out of the evidence.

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

## Guarded self-test

From the repository root run `spikes/switching/selftest.sh`. The script builds and signs both arm64 bundles, launches Focuser through Launch Services, rebuilds version 2 at the same path during the run, and prints the report location under `local/switching/`. A Failed case or interrupted run returns a nonzero status. Each case in the JSON includes an outcome, a reason and its measurements. [Self-test brief](../build/spike-selftest.md)

The signed driver installs a HID input guard before opening Mission Control or starting the fixtures. The tested switcher receives its own tagged HID events through its usual session tap. During testing its candidate list contains only windows from its two child fixture processes. Window IDs, Dock accessibility elements, tile locations and recipient IDs stay in memory or on private pipes. Command, Option, Shift, Tab, Esc, arrows and Return are available to the test. Q also requires a confirmed session with the regular fixture frontmost. A click requires the panel to be the topmost surface at that tile.

The guard stays live throughout the eight-second stop and the rebuild. Untagged keyboard or mouse input aborts the run, closes the children and releases held test modifiers. A separate process of the same signed executable keeps a modifier-release ledger and handles driver pipe closure. During secure entry the fixture reports its state, input posting stops and the driver checks hardware input counters. The driver checks the exact original focus at exit and respects a nonfixture focus chosen during an interruption. Physical interruption and an actual crash of the test driver were not induced in this run.

### Recorded run on 2026-11-27

Run `2026-11-26T233049Z-switching-selftest` completed with **34 Passed, 1 Failed and 9 Untested**. The driver restored the original exact focused window. The failed case was delivery of the first plain key during an eight-second process stop. [All 44 cases](../evidence/2026-11-26T233049Z-switching-selftest/selftest.json) · [Build and run output](../evidence/2026-11-26T233049Z-switching-selftest/build-and-run.log)

| Group | Outcome | Measurement or observation |
| --- | --- | --- |
| Command, Option and native calibration | Passed | Two native holds exposed the same Dock surface at layer 20. Focuser's Command hold showed only its panel. Option switched forward and back and left native Command switching available. |
| Quick, held and canceled gestures | Passed | Two quick choices verified in 63.69 and 118.16 ms with zero panel frames or capture requests. Tab, Shift-Tab, Shift release, arrows, Return and Q behaved as expected. Esc recorded a canceled sample both before reveal and after the panel appeared at 128.48 ms. |
| Pointer and vanished target | Passed | A resting pointer preserved selection, movement selected a different tile, and a click committed it. Closing a selected fixture during a hold rejected that exact target and preserved focus on its sibling. |
| Identical-title windows and make-key | Passed | On and off each made five requests, verified five exact focus and keyboard recipients, and recorded zero rejected requests and zero clicks delivered to content views. On took 49.04–91.16 ms and generated five app-local mouse-down events. Off took 27.48–139.85 ms and generated zero. |
| Fixture membership | Passed | Both identical windows, the remaining nonminimized window, both independent parents with one sheet, and the accessory Settings window had zero missing or extra IDs. The hidden fixture had no admitted windows, the tab group had one, the fullscreen window was excluded and the second-display window stayed focused on that display. An earlier run missed the accessory window immediately after focus. The final check records the immediate count and a second sample after 250 ms. [Earlier run](../evidence/2026-11-26T233049Z-switching-selftest/prior-selftest.json) |
| Busy AppKit thread | Passed | A tagged plain Tab took 1.31 ms at baseline and 1.27 ms during the two-second main-thread stall. |
| First plain key during SIGSTOP | **Failed** | The stop lasted 8,010.21 ms. The first plain Tab reached the fixture after 8,013.43 ms. A second plain key, posted at 5,510.73 ms, arrived in 12.11 ms. |
| Tap disable, native fallback and recovery | Passed | The external monitor first sampled the tap disabled at 5,524.93 ms. The calibrated native switcher appeared during a disabled-tap probe at 5,533.55 ms. After SIGCONT the monitor observed the tap enabled at 31.40 ms. Forward and reverse switching verified in 31.68 and 12.85 ms. Disable timing is a sampled observation under this two-key sequence. |
| Memory | Passed | All 100 quick sessions verified exact focus. Idle footprint was 15,647,488 bytes before and 17,597,184 after. Sampled peak during the sessions was 17,744,640 bytes. |
| Secure entry | Passed for fixture state and recovery · Untested for typing | The fixture enabled secure input and normal switching worked again afterwards. The test sent no key into the secure field. |
| Mission Control card identity | Untested on both desktops | The Dock tree exposed one group, one list, no buttons, no children of the overview group, and no card identities. There were 17 other-role elements on the original desktop and 18 with fixtures. Expected, missing and extra counts cannot be established from this tree. |
| Pictures and recording indicator | Untested | Screen Recording was off. The 10-window and 24-window cold and warm cases and the indicator diff had no captures to measure. |
| Build-2 grant continuity | Passed for existing statuses and the shortcut | The same-path rebuild changed the code hash. Accessibility remained on, Screen Recording remained off, and the relaunched shortcut verified exact focus in 29.30 ms. Continuity of a granted Screen Recording permission remains Untested. |
| Stage Manager on | Untested | Stage Manager remained off. |

The arm64 builds and strict signature checks passed. All nine Swift tests passed, the C make-key test passed using an in-memory posting substitute, and the external tap observer compiled with warnings treated as errors. The packaged switcher retains its designated requirement. [Tests](../evidence/2026-11-26T233049Z-switching-selftest/tests.log) · [Identity](../evidence/2026-11-26T233049Z-switching-selftest/identity.txt) · [Checks](../evidence/2026-11-26T233049Z-switching-selftest/checks.log)

### Self-test review round 1 — fixture admission and live desktops

The reviewer's run timed out in `fixtureFocus`. Its last inventory count was zero. Later AX calls saw the fixture frontmost with the expected window focused. Those observations were taken at different times, and the old report did not retain the Window list reasons. The exact exclusion in that historical run is unknown. [Reviewer’s checkpoint](../evidence/2026-11-26T234854Z-selftest-review-1/review-timeout.json)

An instrumented run reproduced a startup race. Both newly ordered fixtures already reported AppKit visibility and active-Space membership while WindowServer still described them as off screen. In the first revised run, the next snapshot found their surfaces but no matching AX window IDs. At 326 ms, both passed inventory admission and the requested slot had exact AX focus. Their admission required no change of desktop. [Instrumented run](../evidence/2026-11-26T234854Z-selftest-review-1/diagnostic-run.json) · [First revised run](../evidence/2026-11-26T234854Z-selftest-review-1/run-1.json)

The driver waits for the Dock overview to close, then starts the regular fixture and checks both windows before launching the accessory instance. Readiness requires the expected front process, the requested exact focused window and admission of the expected windows in a single inventory pass. A timeout retains that pass's per-window Window list reasons, keyed by the fixture's zero-based slots. The report also includes the fixture's own visibility, active-Space and key-window flags sampled immediately afterwards. The same diagnostics accompany the membership tests, including the sheet.

**Live desktop state.** Before AppKit application initialization, the signed process read the separate-Spaces flag as false while WindowServer reported two distinct current desktops. After initialization the flag read true and both live desktops remained normal. A standalone probe reproduced the flag change simply by accessing `NSApplication.shared`. The observations require no assumption about a previous settings change or logout. Inventory and pre-focus validation now use WindowServer's records exclusively. A shared `Main` record spans the displays. With per-display records, the selected display must have one matching current normal desktop and the exact window must belong to it. Missing, ambiguous, fullscreen and other-desktop states have distinct exclusion reasons. The second-display fixture qualified and the fullscreen fixture was excluded. Mission Control’s card identities remain Untested, so these results establish fixture behavior only. [Topology and fixture states](../evidence/2026-11-26T234854Z-selftest-review-1/run-1.json) · [12 passing unit tests](../evidence/2026-11-26T234854Z-selftest-review-1/tests.log)

Two consecutive fresh launches of `spikes/switching/selftest.sh` completed with **34 Passed, 1 Failed and 9 Untested** each. Both runs observed the regular fixtures progress through off-screen, missing AX matches, and exact admission. The second run reached readiness at 316 ms. The existing freeze failure remained measurable at 8,012.43 and 8,013.19 ms for the first plain key. Both runs restored the original exact focus, and the final check found no remaining spike or fixture process. The two signed build hashes were identical across reruns. [First report](../evidence/2026-11-26T234854Z-selftest-review-1/run-1.json) · [Second report](../evidence/2026-11-26T234854Z-selftest-review-1/run-2.json) · [First build](../evidence/2026-11-26T234854Z-selftest-review-1/run-1.log) · [Second build](../evidence/2026-11-26T234854Z-selftest-review-1/run-2.log) · [Checks](../evidence/2026-11-26T234854Z-selftest-review-1/checks.log)

### Self-test review round 2 — keyboard acknowledgements

The reviewer completed all 44 cases and saw an arrow mismatch. The original checkpoint had no selection measurements for that failure. A key could already have been posted while its selection change was still queued on the worker's AppKit thread. [Reviewer's run](../evidence/2026-11-26T235416Z-selftest-review-2/review-arrows.json)

In self-test mode the tap queues one receipt for each tagged key release and modifier change, behind the gesture that edge generated. The keyboard group waits for the worker to apply all receipts due before reading selection. Quick switches and early Esc keep their original input timing by sending the whole burst before waiting. The four arrow observations use zero-based panel indices. The report includes the initial index, the result of forward Tab, the panel's columns and window count, and the expected down-arrow index. A missing observation has value −1.

Three consecutive fresh launches completed all 44 cases and restored the original focus. Each had **34 Passed, 1 Failed and 9 Untested**. The first selection was index 1, forward Tab selected 0, and right, left, down and up selected 0, 1, 1 and 1. With two windows in two columns, a vertical move wraps to the same tile. All three arrow checks passed. The first plain key during the process freeze remained the sole failure. All 12 Swift tests passed and both bundles passed strict signature verification. [First run](../evidence/2026-11-26T235416Z-selftest-review-2/run-1.json) · [Second run](../evidence/2026-11-26T235416Z-selftest-review-2/run-2.json) · [Third run](../evidence/2026-11-26T235416Z-selftest-review-2/run-3.json) · [Checks](../evidence/2026-11-26T235416Z-selftest-review-2/checks.log)

### Post-commit fixture observation

A later orchestrator run of commit `84a7d42` completed with **33 Passed, 2 Failed and 9 Untested**. Arrows passed. In addition to the known freeze failure, the minimized case expected one window and found none. Its `fixtureObservations` entry recorded “No exact AX ID” for both slots. Slot 0 was AppKit-visible, key and on the active Space. Slot 1 was no longer visible. The sample explains why the inventory omitted slot 0; it does not establish how long the mismatch lasted. The [M2 brief](../build/m2-switching.md) calls for bounded waits during fixture transitions and per-window reasons on a mismatch. [Orchestrator’s run](../evidence/2026-11-27T000228Z-m1-core/post-commit-spike.json)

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

The initial pre-supervision automated run did not start the spike or observer, invoke the private runtime calls, change a grant or touch a user's window. Signature verification establishes build identity only. The C bridge uses the deprecated `GetProcessForPID` to obtain the process serial number required by private window fronting. The build emits one deprecation warning for that call.

The filter intentionally omits windows with an unknown desktop, missing or ambiguous exact AX IDs, or a nonstandard AX subrole. Mission Control comparisons determine whether those rules omit legitimate cards. A focus request can change OS state before the verification read returns. An unverified attempt is recorded as rejected and has no alternate-window fallback.

In the reviewed build, `panelMs` starts at the summon tap callback and ends after panel ordering and AppKit display submission. `releaseToVerifiedMs` starts at the choice callback and ends at exact focus verification. Mouse choices start at the AppKit click handler. These measurements exclude event-delivery delay before the callback. Visible presentation and the purple indicator require the user's observation. Picture times start at panel presentation. “First five” and “all” count successful fresh pictures, including in warm sessions. Unfinished or failed milestones have no time value. Footprint is sampled at panel presentation, image delivery and dismissal, so the measured maximum is a lower bound on the true process peak. The idle checkpoints record physical footprint in bytes.

The keyboard clock diagnostics are signed differences between callback uptime in nanoseconds and the unconverted CG timestamp. On a deliberately long hold with a keyboard release, use `beginCallbackMinusRawEvent`, `endCallbackMinusRawEvent` and `callbackIntervalNs` to compare raw timestamp growth to uptime growth. The ratio is `1 − (endDifference − beginDifference) / callbackIntervalNs`. A value near 1 indicates matching rates. A value near 3/125 would be consistent with raw Mach ticks on a 125/3 timebase. Short holds magnify callback scheduling jitter. Non-keyboard endings omit the raw end diagnostic.
