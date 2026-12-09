---
title: Requirements
section: Planning
updated: 2026-11-27
---
# Requirements

Stated by the user on 2026-11-27. Peekaboo is a lightweight, fast replacement for the macOS window switcher, in the same vein as the user's apps Apparate, Meter and Klip: lean, native and fast.

The motivation: the default ⌘Tab switches between apps, so two windows of the same app can't be told apart without App Exposé. The popular alternative, [AltTab](https://github.com/lwouis/alt-tab-macos), is bloated, sometimes crashes and feels sluggish.

| ID | Requirement | Notes |
| --- | --- | --- |
| REQ-001 | Switch quickly between open windows, not apps. | Each window of an app is its own choice. |
| REQ-002 | Only the windows Mission Control shows. | The user's reference is a Mission Control screenshot of the current desktop. |
| REQ-003 | The switcher shows each window's picture, roughly like Windows' Alt+Tab. | The user's reference is a Windows screenshot: one row of window pictures, each with its app icon and title above it, the selected one outlined. Following it exactly is not required. |
| REQ-004 | The switcher is small, unobtrusive, lightweight and fast. | |
| REQ-005 | A settings window like Apparate's, which follows Rex's style, kept simple. | Rex (Superlogical's Rex beta) is installed for reference. |
| REQ-006 | A setting to show windows from the current display only, or from all displays. | The user is still deciding what else belongs in settings and asked for suggestions. |
| REQ-007 | Lean, native and fast, like Apparate, Meter and Klip. | |

The app is named Peekaboo (the project folder was renamed from `focus` on 2026-11-27).

These are requirements, not implementation or verification claims.
