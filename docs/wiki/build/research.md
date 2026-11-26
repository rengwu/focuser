---
title: Research brief
section: Build
updated: 2026-11-27
---
# Research brief

Written by Claude (orchestrator) for Codex (implementor) on 2026-11-27. This is research, not a build: no product code, no commit.

## Goal

Research how to build Focuser, a lean, native and fast window switcher for macOS, independently of Claude. Claude is researching the same questions in parallel. Afterwards both reports are compared, and the decisions go to the user in a grill form. Independent conclusions are the point, so **do not read `docs/wiki/research/claude/` until your own report is written.**

## What the user asked for

Read [requirements](../requirements.md). In short: switch between windows rather than apps, only the windows Mission Control shows, a picture of each window roughly like Windows' Alt+Tab, small and unobtrusive, a simple settings window like Apparate's (based on Rex's), and a setting for the current display only or all displays. The user wants suggestions for other settings.

## Questions to answer

For each question, give your recommendation, the alternatives you rejected and why, and what is fact (measured, read in source or documentation) versus belief.

1. **The window set.** How do we get exactly the windows Mission Control shows on macOS 27 (current Space on each display, normal windows, not minimized, not hidden apps, not fullscreen Spaces)? What APIs, what filter, what edge cases (Electron, Chrome apps, Finder, menu bar apps' settings windows, native tabs, Stage Manager, utility panels)?
2. **Order and selection.** How should windows be ordered (most recent first) and what is selected first? What does that cost to track?
3. **Window pictures.** Which capture APIs work on macOS 27 (ScreenCaptureKit, the macOS 26 screenshot API, legacy CoreGraphics, private SkyLight), what each costs per window and for 10–30 windows, and when to capture (on summon, in the background, cached). What about the purple screen-recording indicator, DRM video, and macOS's periodic Screen Recording confirmation?
4. **Taking over ⌘Tab.** What has to happen for Focuser to own ⌘Tab and ⇧⌘Tab, what happens if Focuser crashes, and the alternatives (⌥Tab).
5. **Keyboard session.** Hold modifier, Tab to cycle, ⇧Tab back, release to choose, Esc to cancel, a quick tap switching straight to the previous window. How to detect the modifier release reliably without an always-on keyboard tap, if possible.
6. **Focusing an exact window.** How to bring one specific window forward, including one of several windows of the same app and one on another display, given cooperative app activation on macOS 14+. Public and private options.
7. **Permissions.** What needs Accessibility, what needs Screen Recording, how to degrade without one, and how ad-hoc signing affects the grants (see how Apparate pins its designated requirement in `~/Projects/apparate/build.sh`).
8. **The panel.** Native AppKit approach for the switcher panel: window type, material (Liquid Glass `NSGlassEffectView` vs `NSVisualEffectView`), layout and sizing on one or several displays, placement.
9. **Settings.** What belongs in a simple v1 settings window, and what you would leave out.
10. **Budgets and risks.** Proposed performance budgets (show latency, picture latency, memory, idle CPU), the biggest risks, and what should be proved in a first spike before building.
11. **Why AltTab feels heavy.** What in its design costs time, memory or stability, and what Focuser should do differently.

## References

- AltTab: <https://github.com/lwouis/alt-tab-macos> (GPL-3.0). DockDoor: <https://github.com/ejbills/DockDoor> (GPL-3.0). Read them to learn; never copy their code into Focuser.
- Sibling apps for conventions: `~/Projects/apparate` (the closest: macOS 27, Swift 6.4, SwiftPM and `build.sh`, AppKit settings in Rex style, its wiki and build guides), `~/Projects/klip`, `~/Projects/meter`.
- jstack rules `rule-lean` and `rule-plain-ui` in `~/Projects/jstack/skills/`.

## Rules

- Measurements are welcome. Keep scripts and binaries in a temporary directory outside the project; you may copy final scripts into the wiki as `.txt` attachments.
- **Do not change system state.** In particular, never call `CGSSetSymbolicHotKeyEnabled` or anything else that would turn off the user's ⌘Tab, never focus, move, close or minimize the user's windows, never open System Settings, and never trigger a permission prompt. Use the non-prompting checks (`AXIsProcessTrusted`, `CGPreflightScreenCaptureAccess`).
- Window pictures stay in memory. Never write captures of the user's windows to disk, and never record their window titles in the wiki.
- No network calls beyond reading public pages and repositories.

## Deliverable

Write `docs/wiki/research/codex/report.md` (wiki frontmatter: `title`, `section: Research`, `updated`), with attachments under `docs/wiki/attachments/` if any. End it with a numbered list of the decisions you think the user must make, each with your recommendation. Then reply in `to-orchestrator.md` with a short summary and anything you could not establish.
