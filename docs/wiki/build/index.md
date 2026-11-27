---
title: Briefs
section: Build
updated: 2026-11-27
---
# Briefs

Claude (orchestrator) writes a brief before each piece of work; Codex (implementor) pushes back, builds, verifies and reports; Claude reviews; Codex commits after the review passes. Messages travel through `.agents/jstack/orchestrate/mail/`.

- [Research brief](research.md) — independent research by Codex, alongside Claude's.
- [Spike brief](spike.md) — switching on macOS 27: owning ⌘Tab, the keyboard session, the window set, order, exact focus, pictures and permissions.
- [Spike self-test brief](spike-selftest.md) — the rest of the supervised recipe as a self-test Claude can run, at the user's request.
- [M1 brief — Core](m1-core.md) — FocuserCore: the keyboard session, selection, recency, admission, layout, picture cache and settings model. Committed `78f63cb`.
- [M2 brief — Switching](m2-switching.md) — the app: shortcut, watchdog, inventory, recency, exact focus, the panel without pictures, and the verification driver. Committed `f14fa39`.
- [M3 brief — Pictures](m3-pictures.md) — window pictures through ScreenCaptureKit while the panel is open, the cache, and the recording-indicator check. Committed `2fcfbb9`.
- [M4 brief — Settings, setup and menu bar](m4-settings-setup-menu.md) — the three-tab settings window, the setup window and the menu. Committed `90dd1e6`.
- [M5 brief — Release preparation](m5-release.md) — a release build without test code, the local archive, README, release notes, the privacy review and the Glass panel backdrop. Committed `f7c2ddc`. The final measurements and publishing moved to M7.
- [M6 brief — Settings revisions](m6-settings-revisions.md) — from the user's first test: Focuser's own windows in the switcher, a shortcut field, where the panel appears, Active display only, and a Permissions tab. Committed `bbbf341`.
- [M7 brief — Measurement, clean install and publish](m7-measure-publish.md) — budgets on the final build, the clean install, the README check, the history rewrite and the push. Underway.
