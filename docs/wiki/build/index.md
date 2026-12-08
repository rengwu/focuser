---
title: Briefs
section: Build
updated: 2026-12-09
---
# Briefs

Claude (orchestrator) writes a brief before each piece of work; Codex (implementor) pushes back, builds, verifies and reports; Claude reviews; Codex commits after the review passes. Messages travel through `.agents/jstack/orchestrate/mail/`.

- [Research brief](research.md) — independent research by Codex, alongside Claude's.
- [Spike brief](spike.md) — switching on macOS 27: owning ⌘Tab, the keyboard session, the window set, order, exact focus, pictures and permissions.
- [Spike self-test brief](spike-selftest.md) — the rest of the supervised recipe as a self-test Claude can run, at the user's request.
- [M1 brief — Core](m1-core.md) — FocuserCore: the keyboard session, selection, recency, admission, layout, picture cache and settings model. Committed `db67492`.
- [M2 brief — Switching](m2-switching.md) — the app: shortcut, watchdog, inventory, recency, exact focus, the panel without pictures, and the verification driver. Committed `922a07d`.
- [M3 brief — Pictures](m3-pictures.md) — window pictures through ScreenCaptureKit while the panel is open, the cache, and the recording-indicator check. Committed `459c602`.
- [M4 brief — Settings, setup and menu bar](m4-settings-setup-menu.md) — the three-tab settings window, the setup window and the menu. Committed `2ea6221`.
- [M5 brief — Release preparation](m5-release.md) — a release build without test code, the local archive, README, release notes, the privacy review and the Glass panel backdrop. Committed `e03e006`. The final measurements and publishing moved to M7.
- [M6 brief — Settings revisions](m6-settings-revisions.md) — from the user's first test: Focuser's own windows in the switcher, a shortcut field, where the panel appears, Active display only, and a Permissions tab. Committed `725c890`.
- [M7 brief — Measurement, clean install and publish](m7-measure-publish.md) — budgets on the final build, the clean install and the README check. Committed `36d17a7`. On 2026-11-28, Claude published `main` at `af06935` without a GitHub release. [Public repository](https://github.com/rengwu/focuser) · [History verification](../verification/runs/2026-11-27T225258Z-m7-history-rewrite.md).
- [M8 brief — Crash hand-back and the stop limitation](m8-crash-handback.md) — measure whether a genuine crash holds keys before the system ⌘Tab returns, and reword the release-notes limitation to name its real cause. The crash test was dropped ([DEC-034](../decisions.md#round-8-2026-12-03)); the wording change was made.
- [M9 brief — Balanced panel rows](m9-balanced-rows.md) — wrapped rows balance by width at the chosen picture height. Committed `ac82568`. [Layout, renders and timings](../verification/runs/2026-12-06T181700Z-m9-balanced-rows.md).
- [M10 brief — Keep the panel open for screenshots](m10-hold-panel.md) — a Settings switch that keeps the panel open after the modifier is released, with the screenshot shortcuts passed through. Committed with this change. [Verification](../verification/runs/2026-12-06T183200Z-m10-hold-panel.md).
- [M12 brief — Icon panel when pictures are off](m12-icon-panel.md) — a macOS ⌘Tab-style row of large app icons with captions; the selected caption scrolls when it's too long. [Verification](../verification/runs/2026-12-06T195100Z-m12-icon-panel.md).
- [M13 brief — Click outside cancels](m13-outside-click.md) — any click outside a visible panel cancels the session and is consumed. [Verification](../verification/runs/2026-12-07T064832Z-m13-outside-click.md).
- [M14 — Crossfade picture updates](../verification/runs/2026-12-07T071300Z-m14-picture-fade.md) — M15b sets the visible placeholder-to-picture fade to 50 ms. A refreshed picture fades in over 200 ms.
- [M17 brief — Recency for new and returning windows](m17-recency-new-windows.md) — a window that opens without focus goes behind the focused window instead of the back; windows that leave the screen keep their place; the 0.3 s ID gap is read again ([DEC-043](../decisions.md#requests-2026-12-09)). [Verification](../verification/runs/2026-12-08T200132Z-m17-recency.md).
