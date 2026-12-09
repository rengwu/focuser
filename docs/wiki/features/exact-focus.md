---
title: Exact window focus
section: Features
updated: 2026-11-27
---
# Exact window focus

**FEAT-exact-focus.** Choosing a window brings that exact window forward. A target that closed, left the current desktop, became ineligible or could no longer be identified is rejected. Focus and recency use the owner and window identity. Several windows can have the same title. [Decisions](../decisions.md) · [M2 brief](../build/m2-switching.md)

Key-down starts the inventory on a background queue. On release, an inventory completed within 150 ms is eligible. If the UI thread receives that inventory late, the focus request also requires the original exact window to remain current. The front process comes from NSWorkspace, and Accessibility supplies the exact focused window of another app. For Peekaboo’s own Settings and setup, AppKit key-window notifications supply the identity and AppKit performs activation. A background operation revalidates the selected window, requests activation, raises it and checks the front process and its focused window. One retry may target the same window before the deadline. A new switch or an interruption invalidates outstanding work.

## Verify

Run `./selftest.sh` with two disposable, identically titled windows using [verification setup](../verification/setup.md). In `makeKeyOn` and `makeKeyOff`, check which fixture receives the next plain key, how many exact focus checks succeed and whether window contents receive a click. Each mode alternates five times. Check `closeDuringHold` for rejection when the selected window closes, `return` for early confirmation and `memory` for 100 quick switches. Compare its release-to-verification p95 with the [budget](../research/alignment.md#merged-budgets).

The live driver can request focus only for its fixture processes while posting input. After cleanup it can restore the original exact window when a fixture still has focus and the guard observed no user interruption.

For the Chromium/Electron check, keep those apps running and start `open -gnW build/Peekaboo.app --args "--front-probe=$(uuidgen)"` from an eligible focused window. The testing probe activates each app, checks the exact focused window three times and restores the original front app. Its result under `local/m2/front-<uuid>.json` contains status codes and success bits. It sends no keystrokes or window-focus requests.

## Verification history

[M2 switching verification](../verification/runs/2026-11-27T002004Z-m2-switching.md) on the M2 worktree based on `db67492`.
