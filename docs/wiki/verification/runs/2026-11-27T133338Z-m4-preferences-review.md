---
title: M4 review — preferences windows and opening Settings
section: Verification
updated: 2026-11-27
result: Passed
---
# M4 review — preferences windows and opening Settings

**Passed.** Two consecutive signed settings runs passed all 11 cases on the two-display macOS 27.0 arm64 host. Both restored the original focus with zero keyboard repairs and zero remaining keys. The source builds on M3 commit `2fcfbb9` with Swift 6.4.2 and SDK 27.2. Source manifest SHA-256 is `22ea6f42a4a33b4263b6b5407194d208abe04bcc203093bfa11c0c8d42a9b512`. [First run](../../evidence/2026-11-27T133338Z-m4-preferences-review/signed-settings.json) · [Repeat](../../evidence/2026-11-27T133338Z-m4-preferences-review/signed-repeat.json) · [Source hashes](../../evidence/2026-11-27T133338Z-m4-preferences-review/source-sha256.txt) · [Recipe](../setup.md)

## Windows, menus and capture

| Action | Observed in both signed runs |
| --- | --- |
| Open the status menu from a frontmost fixture and choose Settings… | AXPress on the signed switcher’s status item opened its menu. AXPress on Settings… made Settings visible and key, with Focuser frontmost. The menu contained Settings…, a separator and Quit Focuser. |
| Close Settings with its standard close button | Both AX and the fixture’s AppKit key window identified the exact previous window. The next held switch showed the panel. |
| Finish first-run setup with Done | The exact previous window regained focus. Rechecking first launch left setup closed after a declined test grant. |
| Reopen with a hidden icon | The foreground fixture called `NSWorkspace.openApplication`. Launch Services returned the running preferences worker’s PID. Settings became key and the icon stayed hidden on all four opens per run. |
| Close Settings or setup with ⌘W | AppKit dispatched ⌘W through the application menu to the key window. With both windows open, closing Settings left setup key and its outstanding capture intact. Closing setup discarded its late capture result. |
| Grant or retry Screen Recording in Settings | After the simulated grant, the provider received the visible Settings window’s own number. Setup stayed closed. The row’s shared state progressed through confirmation, failure, retry and success. Closing Settings during a pending attempt discarded its late success. Revoking the grant cleared confirmation. |

When each status menu opened, the first AXPress returned `cannotComplete` while AppKit tracked the menu. The driver found the Settings… item in that status item’s actual AXMenu, successfully pressed it, and checked the resulting key window and foreground process. The ⌘W checks used an app-local key equivalent. [First run diagnostics](../../evidence/2026-11-27T133338Z-m4-preferences-review/signed-settings.json) · [Repeat diagnostics](../../evidence/2026-11-27T133338Z-m4-preferences-review/signed-repeat.json)

## Earlier observations

The independent review of the initial build passed 28 core tests, eight hidden renders with zero permission requests, and nine signed cases. Adding close checks reproduced the focus bug after both the Settings close button and setup Done. Four hundred milliseconds after each close, Focuser remained frontmost and AX reported no focused window. [Independent renders](../../evidence/2026-11-27T095811Z-m4-preferences/reviewer-renders.json) · [Independent signed checks](../../evidence/2026-11-27T095811Z-m4-preferences/reviewer-settings.json) · [Before-fix probe](../../evidence/2026-11-27T095811Z-m4-preferences/close-before-fix.json)

The first post-fix probe passed the real status menu and closing-focus checks. Launch Services then selected the coordinator because it shared the worker’s bundle identifier. Eight checks passed, three were Untested, and the original focus was absent at exit. The key audit was clean. The self-test now stages a copy of its executable with the distinct identifier `local.focuser.preferences-fixture`. That child uses the same preferences windows and reopen delegate with a fixture permission provider and skips installing the input tap. The status menu and live switching checks still run on the normal signed switcher. [Ambiguous reopen](../../evidence/2026-11-27T133338Z-m4-preferences-review/ambiguous-open.json)

The initial run with the distinct identity passed all 11 checks. A repeat stopped with `fixtureUnavailable` during the Settings confirmation sequence. Ten cases passed. The last readings showed the fixture frontmost and AX focused on its exact window. The driver now also waits for the fixture’s own AppKit process to report itself active with that same key window before asking it to open Settings. Both final runs used that check. [Initial distinct reopen](../../evidence/2026-11-27T133338Z-m4-preferences-review/first-distinct-open.json) · [Incomplete repeat](../../evidence/2026-11-27T133338Z-m4-preferences-review/fixture-readiness.json)

## Timing, builds and scope

With a 140 ms panel delay, the independent reviewer measured 182.57 ms to reveal, or 42.57 ms after the delay. The final runs measured 166.43 and 164.32 ms (26.43 and 24.32 ms after the delay). The target is 16 ms after the delay and the limit is 50 ms. M5 carries the fresh-worker reveal measurement alongside warm window listing. [Independent measurement](../../evidence/2026-11-27T095811Z-m4-preferences/reviewer-settings.json) · [First run](../../evidence/2026-11-27T133338Z-m4-preferences-review/signed-settings.json) · [Repeat](../../evidence/2026-11-27T133338Z-m4-preferences-review/signed-repeat.json)

All 28 core tests passed in debug and release. An isolated production build produced one signed Focuser.app and passed the test-code exclusion check. Strict signature verification passed for the testing app and both fixture bundles. The build emitted the existing GetProcessForPID deprecation warning. All eight hidden renders passed with zero permission requests. Seven matched the previously reviewed PNGs byte for byte. In Apps (dark), all 1,195 differing pixels fell within the System Information app icon. The text, controls and layout matched. [Current dark Apps render](../../evidence/2026-11-27T133338Z-m4-preferences-review/apps-dark.png) · [Debug](../../evidence/2026-11-27T133338Z-m4-preferences-review/unit-debug.log) · [Release](../../evidence/2026-11-27T133338Z-m4-preferences-review/unit-release.log) · [Production](../../evidence/2026-11-27T133338Z-m4-preferences-review/production.log) · [Testing signatures](../../evidence/2026-11-27T133338Z-m4-preferences-review/testing-signatures.log) · [Render hashes](../../evidence/2026-11-27T133338Z-m4-preferences-review/renders.json) · [Renderer receipt](../../evidence/2026-11-27T133338Z-m4-preferences-review/renders.log) · [Reviewed images](2026-11-27T095811Z-m4-preferences.md) · [Wiki and record checks](../../evidence/2026-11-27T133338Z-m4-preferences-review/record-checks.log)

Real permission changes, the macOS capture confirmation, a manual Finder click, an interactive app-picker selection and changes to the user’s login registration were **Untested**. The production capture service filters by the requesting window’s number and Focuser’s PID. The signed tests exercised the app’s response to permission and capture outcomes with the test provider.

## Independent approval run

The orchestrator reran the 28 core tests and all 11 signed settings checks. Both AX presses opened key Settings, all four workspace opens reached the intended worker, both close paths restored the previous fixture window and the next held switch showed the panel. The original focus returned at exit with zero key repairs and zero remaining keys. Reveal took 163.97 ms with a 140 ms delay, or 23.97 ms after the delay. The orchestrator approved M4. [Independent results](../../evidence/2026-11-27T133338Z-m4-preferences-review/reviewer-final.json)
