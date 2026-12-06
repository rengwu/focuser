---
title: M12 brief — Icon panel when pictures are off
section: Build
updated: 2026-12-07
---
# M12 brief — Icon panel when pictures are off

Written by Claude for Codex on 2026-12-07. Pushback first, then build. Use the lighter verification scope.

## Why

With **Show window pictures** off, each tile shows the app icon twice: a small one in the caption, and a large placeholder in an empty picture well. The user wants it to look like macOS ⌘Tab instead. They chose option B in the round-11 visual spikes. [DEC-038](../decisions.md#requests-2026-12-07)

## Design (pictures off only; pictures-on is unchanged)

- **Tiles.**
  - Each window is one tile: a large app icon of about 64 pt, with a one-line caption centred under it.
  - No picture well, no well background and no caption icon.
  - Tiles have a fixed width of about 96 pt, and the icon is centred.
  - Choose the exact sizes so the panel reads like the macOS ⌘Tab switcher, and say what you chose.
- **Panel.**
  - The same Glass or other material backdrop, the same corner radius, and the same placement and display rules.
  - One row. Wrap into balanced rows (DEC-035) only when it doesn't fit.
- **Selection.** A rounded highlight behind the whole tile, icon and caption, using the existing selection colour. Hover and click work as today.
- **Caption text.**
  - The window title. When the title is blank or equals the app name (the same rule as M11), show the app name.
  - The icon already names the app, so don't add "app -".
  - Size about 11–12 pt.
- **Unselected caption.** Truncated at the tail, and always visible.
- **Selected caption.**
  - If it fits, it's static and centred.
  - If it doesn't fit, it scrolls left as a looping marquee. Hold for about 1 s at the start, scroll at about 30 pt/s, show a gap of about 24 pt before the text repeats, then loop.
  - Use a Core Animation layer animation, not a timer, and fade the edges with a mask.
  - Reset to the start whenever the selection moves.
  - With **Reduce Motion** on, show the tail-truncated caption without scrolling.
- **Accessibility.** The tile label stays "<title>, <app>".

## Scope

- **Core.** `PanelLayout` gets an icon-mode tile geometry, keeping the balanced wrapping.
- **App.** Tile rendering for icon mode in `Panel.swift`, plus the marquee.
- **Performance.** No picture capture in icon mode, as today. Animation runs only while the panel is visible, and stops and is released when the panel hides.

## Checks (light)

- Core tests: icon-mode geometry, and balanced wrapping in icon mode.
- Production build.
- Hidden renders, light and dark:
  - 10 icon-mode tiles with one long selected caption;
  - one frame mid-scroll.
- First frame after the delay for an icon-mode panel, warm and cold, since the layout path changes.
- CPU for Focuser while the marquee runs for 10 s, and that it drops to idle after the panel hides.
- Quit Focuser yourself if you need the desktop; the user allows it.

## Records

A short run record, then one commit after review.
