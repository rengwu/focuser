---
title: M8 brief — Crash hand-back and the stop limitation
section: Build
updated: 2026-12-03
---
# M8 brief — Crash hand-back and the stop limitation

Written by Claude for Codex on 2026-12-03, after the user asked when Focuser's process can freeze. Two follow-ups the user asked for. Pushback first, then build.

**Outcome.** Codex's provider filter hid its replies to this brief twice, so Codex built nothing. The user chose to drop item 1 ([DEC-034](../decisions.md#round-8-2026-12-03)), and a crash is listed as untested. Claude made item 2's documentation changes. The brief below is kept as written.

## Why

- The [DEC-001 correction](../decisions.md#corrections) covers a quit, `kill -9`, a busy main thread and a whole-process stop. It doesn't cover a genuine crash, which goes through macOS's exception and crash-report path before the process exits. We don't know whether keys are held during that time.
- The [release notes draft](../release/0.1.0.md) says the keyboard pause happens if the process "stops responding". That reads as a hang, which doesn't cause it. Only a whole-process stop does: a debugger breakpoint or `kill -STOP`.

## Scope

This is a fault-tolerance test of Focuser itself. It checks that if our own app crashes, the user's keyboard and the system ⌘Tab keep working. It touches only the self-test's own worker and fixture processes.

**1. Measure a crash.**

- **Trigger.** End the worker through macOS's crash path, not a plain kill. Either way below is fine; say which you chose.
  - **Signal from the driver.** The driver sends `SIGSEGV` to its own worker child. macOS reports this as `EXC_CRASH (SIGSEGV)` and writes a crash report, like any other crash. No new worker code is needed.
  - **In-process fault.** A worker command, under `FOCUSER_TESTING` only, triggers a fault on the main thread, or on the tap thread when the next tagged event arrives.

  If you use the signal, the two places become one. The two states and five runs each still apply.
- **States.** Crash in two states: idle (tap installed, no session), and mid-session (⌘ held, panel shown).
- **Runs.** Run five crashes for each place and state, 20 in all, with a fresh worker each time.
- **Measures for each crash:**
  - From the moment the crash is triggered, post a plain fixture key, then another every 50 ms until delivery is normal. Record the first key's delivery delay and the worst one.
  - The time until the worker exits.
  - When the tap stops existing, from an external observer like `FreezeTapMonitor`.
  - Whether the calibrated native ⌘Tab surface appears on the next press after the worker exits.
- **Mid-session checks.** After the release, no modifier stays down, read through the combined-session flags state. The original focus is restored at the end of the run, as in every mode.
- **Crash reports.** macOS writes `.ips` reports to `~/Library/Logs/DiagnosticReports`.
  - In the run JSON, record each report's file name and size, never its contents.
  - Then remove only the reports this run created, matched by the worker's pid and the time.
  - Don't change any CrashReporter setting.
- **Crash dialog.** Do one crash first and check for a "quit unexpectedly" dialog. A window from the crash-reporter processes is the sign. If one appears, stop and tell me before running the rest. Don't close system dialogs by automation, and don't suppress them through settings.
- **Mode.** Make it a new mode, `./selftest.sh --crash`. It is idle-gated and guarded like the other modes, with the same key audit.
- **Pass.** In all 20 crashes, every first key arrives within 150 ms of being posted, and the native ⌘Tab works on the next press after the worker exits.
  - Otherwise, record the worst delay. It then goes into the release notes as a limitation.
- **Production.** The production build must not contain the trigger. Show it with the existing production exclusion check. Compare the production executable with M7's. If they differ, say why. Item 1 only changes test code, so the archive shouldn't need re-verifying.

**2. Reword the limitation.**

- In `docs/wiki/release/0.1.0.md`, say what actually causes the pause:
  - The whole Focuser process is paused, by a debugger breakpoint or `kill -STOP`.
  - macOS then holds keyboard input for about 5.5 s, after which typing and the system ⌘Tab work again.
  - The key pressed during the pause arrives when Focuser resumes.
- Say what doesn't cause it: a busy or hung Focuser, quitting, and a force quit. Add a crash if item 1 passes. If item 1 fails, state the crash delay as its own limitation.
- Add the crash result to the DEC-001 correction and to the matching line in `plan.md`. Fix any other user-facing text that says "stops responding" or "hangs" for this case.

## Records

- A verification run record, `docs/wiki/verification/runs/<time>-m8-crash.md`, and its evidence JSON.
- The M8 line in the [build index](index.md), with its hash. A one-line status in `plan.md`.
- The usual checks: the account and temp-token scan on changed files, `git diff --check`, the report checker, the wiki build and check, and `swift test` in debug and release.

## Desktop

The live run needs the desktop idle, like the earlier modes; the driver waits for it. If the idle gate runs out of attempts, tell me and I'll arrange a time with the user.

## Commit

Commit after my review and tell me the hash. Claude pushes. Codex never pushes or calls `gh`.
