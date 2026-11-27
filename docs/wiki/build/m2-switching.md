---
title: M2 brief — Switching
section: Build
updated: 2026-11-27
---
# M2 brief — Switching

Written by Claude for Codex on 2026-11-27, from [M2 in the plan](../plan.md#m2-switching). Pushback first, then build. It builds on [M1](m1-core.md) and on what the [spike settled](../plan.md#what-the-spike-settled).

## Goal

The Focuser app switches windows: the shortcut, the window list, recency, exact focus and the panel, with app icons where pictures will go in M3. Fast enough for the budgets, and verified by the self-test.

## Decisions that apply

| Decision | What it means for M2 |
| --- | --- |
| [DEC-001](../decisions.md#round-1-2026-11-27) and its [correction](../decisions.md#corrections) | ⌘Tab through Focuser's own session tap; ⌥Tab by setting. No system setting changes. A watchdog for a stuck tap thread. |
| [DEC-002](../decisions.md#round-1-2026-11-27) | The three private calls; no guessing anywhere. |
| [DEC-003](../decisions.md#round-1-2026-11-27) | Mission Control's windows only. |
| [DEC-004](../decisions.md#round-1-2026-11-27), [DEC-005](../decisions.md#round-1-2026-11-27) | Quick tap: no panel, no capture. Hold: panel after the delay. Recency by focus. |
| [DEC-007](../decisions.md#round-1-2026-11-27) | Hover selects only after real pointer movement; click chooses. |
| [DEC-008](../decisions.md#round-1-2026-11-27), [DEC-009](../decisions.md#round-1-2026-11-27), [DEC-010](../decisions.md#round-1-2026-11-27) | A wrapping row of window-shaped tiles, icon and title above each; glass by default, blurred by setting. |
| [DEC-012](../decisions.md#round-1-2026-11-27), [DEC-013](../decisions.md#round-1-2026-11-27) | One panel on the focused window's display; All displays by default. |
| [DEC-016](../decisions.md#round-1-2026-11-27), [DEC-017](../decisions.md#round-1-2026-11-27) | Stack and signing; the budgets. |

## Scope

**Package and build.** Add the `Focuser` app target and the `PrivateWindowAPI` C target (from the spike, symbols looked up at runtime). `build.sh` and `VERSION` (0.1.0) after Apparate's: `build/Focuser.app`, arm64, `LSUIElement`, `NSScreenCaptureUsageDescription`, ad hoc with `identifier "local.focuser"`, strict verification. A testing build (an environment flag, as Apparate's `APPARATE_BUILD_TESTING`) adds the verification driver and the fixture app; the production build excludes them.

**Lifecycle.** An accessory app with a menu bar item holding only **Quit Focuser** for now (M4 adds the rest). Settings are read from UserDefaults through the M1 model; there is no settings UI yet.

**Shortcut.** The spike's tap on its own thread, ⌘Tab by default, ⌥Tab when the setting says so, switched live. Every key owned during a session. Secure input yields. Without Accessibility no tap is installed; re-check when the system's accessibility-permission notification arrives (`com.apple.accessibility.api`) and at launch — no polling.

**Watchdog.** If a tap callback runs longer than about 250 ms, turn the tap off so typing continues, and turn it back on once the callback returns. No periodic wake-ups while idle: arm the check only while a callback is running, or find something equally cheap. Measure the per-event cost.

**Inventory.** Quartz's on-screen list, then the M1 admission rules. Make it cheaper than the spike's 20–50 ms:

- Cache Accessibility window elements per app, keyed by window ID; ask an app again only for IDs it hasn't seen, and drop an app's cache when it quits.
- Read desktop membership from the WindowServer's topology only, never AppKit's flag.
- Run the listing off the main thread, with 80 ms Accessibility timeouts as in the spike.
- Target: a warm listing of 10–20 windows within 10 ms.

**Recency.** The activation notification plus one Accessibility observer on the front app's focused window, seeded from stacking order at launch.

**A switch.**

1. Key-down starts a listing; the selection starts on the previous window (or the last, with ⇧).
2. The panel appears after the delay setting (80 ms default) if the modifier is still held. A quick release focuses without a panel.
3. If the listing isn't done when the modifier is released, wait for it, bounded at 150 ms; never focus a window the list didn't confirm.
4. Focus as in the spike: validate, bring forward, make key, Accessibility raise and main. Verify off the main thread, with one bounded retry of the same window and no sibling fallback.

**Panel.**

- A reused non-activating `NSPanel` above all app windows, including floating ones, on every desktop, never in the window cycle.
- Tiles from the M1 layout at the picture-height setting: a 16 pt icon and a middle-truncated title above a window-shaped area, which shows the app icon centred on a quiet fill until M3 adds pictures.
- The selection: a rounded fill plus an accent outline, as in the round-1 preview.
- Glass is `NSGlassEffectView`; Blurred is the material Apparate's panel uses. With Reduce Transparency on, use an opaque background.
- Views are reused between switches, not rebuilt.
- VoiceOver labels each tile with title and app.
- One panel on the focused window's display (the pointer's when none); All displays by default; This display by setting.
- Hover selects only once the pointer has moved since the panel appeared; a click chooses.

**Verification driver.** Port the spike's self-test and fixture to the testing build and run them against the real app. Add `--inventory`: print each window with its app, title and admission reason to the terminal only, never to a file, so Claude can compare a Mission Control screenshot with it.

## Checks

- `swift test`; production and testing builds; strict signature with the requirement.
- The self-test, three complete runs in a row, all cases Passed except the known freeze row and those needing Screen Recording. Claude's own run of the spike self-test after commit `c037e1e` failed the minimized case once (expected 1, missing 1) because fixture transitions use fixed pauses: wait for the expected state instead (bounded, polling the inventory), and record every missing or extra window's exclusion reason on any membership mismatch.
- The watchdog: a forced stuck callback in the testing build turns the tap off within 500 ms, typing continues, and the tap comes back.
- Measurements on the testing build, recorded against the [budgets](../research/alignment.md#merged-budgets): warm listing, shortcut → first panel frame after the delay, Tab → selection moved, quick release → verified focus (p50 and p95 over at least 50 switches), idle CPU and wake-ups over five minutes, memory idle and after 100 switches.
- Claude's Mission Control comparison using `--inventory`.

## Records

- A run record under `docs/wiki/verification/runs/`, evidence under `docs/wiki/evidence/<run-id>/`, `verification/setup.md` updated.
- Feature pages under `docs/wiki/features/` for switching, the window set and exact focus, with their verification recipes (jstack feature-map conventions), linked to the run.

## Off limits

Pictures and Screen Recording handling (M3), the settings window, setup window and the full menu (M4), the icon, any push.

## Pushback and answers

| # | Codex | Claude |
| --- | --- | --- |
| 1 | Keep the spike's scoped input guard and custodian in the testing build; fixture transitions wait on observed state and keep per-slot reasons. | Accepted. |
| 2 | Secure typing, Stage Manager on and unreadable Dock card identities stay Untested. | Accepted. |
| 3 | Notify Claude when the testing build and terminal-only `--inventory` are ready; Claude runs the Mission Control comparison. | Accepted. |
| 4 | Measure five-minute idle separately without posting input; report missed budgets. Production excludes the driver, fixture and per-session diagnostic writes. | Accepted. |

[Feature map and verification recipes](../features/index.md)

## Verification refinements

The orchestrator added the 60-second HID idle gate after a guarded interruption and requested an activation-only Chromium/Electron check of the exact focused window. The final typing comparison uses at least 500 interleaved tagged keys in each condition during blocked-main intervals. It reports enabled and disabled end-to-end medians and p95s, per-block spread, and direct callback time. The 1 ms added-p95 target is evaluated against the matched control. The final instruction called for one larger comparison and reporting any remaining uncertainty. [M2 run](../verification/runs/2026-11-27T002004Z-m2-switching.md)
