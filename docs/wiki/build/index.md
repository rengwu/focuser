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
- [M4 brief — Settings, setup and menu bar](m4-settings-setup-menu.md) — the three-tab settings window, the setup window and the menu. Review passed; committed after M3.
- [M5 brief — Measurement and release](m5-release.md) — budgets, a release build without test code, the archive, README, release notes, a privacy review and a clean-install check. Publishing waits for the user. Underway.
