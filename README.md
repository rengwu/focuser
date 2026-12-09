# Peekaboo

<img alt="Peekaboo icon" src="docs/assets/icon.png" width="34%" align="right">

**A fast, lightweight window switcher for macOS.**

Native Swift and AppKit. Switch between individual windows, not just apps.

[Download for macOS](https://github.com/rengwu/peekaboo/releases/latest)

<br clear="right">

## Features

- **⌘Tab** switches back to your previous window. Hold **⌘** and press **Tab**, **⇧Tab** or the arrow keys to pick another, or click it.
- Shows every window on the current desktop of each display, with live pictures or large app icons
- Captions read *App - Window title*; long titles scroll when selected
- Record any shortcut with ⌘, ⌥ or ⌃, or use a lone function key
- Show the panel on the active display, the display with the cursor, or every display
- Limit the list to the active display, or leave out apps you never switch to
- Glass or Blurred panel, with adjustable picture size and delay
- Click outside the panel to cancel without switching
- **Keep panel open until a window is chosen**, for screenshots of the panel
- Runs locally, with no telemetry

## Install

1. Download the zip from the [latest release](https://github.com/rengwu/peekaboo/releases/latest) and unzip it.
2. Move **Peekaboo** into **Applications** and open it.
3. In setup, allow **Accessibility** so Peekaboo can focus the exact window you choose.
   Allow **Screen Recording** for window pictures; without it, Peekaboo shows app icons.

While Peekaboo runs, ⌘Tab opens Peekaboo instead of the macOS app switcher. Change the
shortcut, or revisit permissions, from **Settings…** in the menu bar.

Requires macOS 27 or later on Apple Silicon. The app is ad-hoc signed, not notarized.
If macOS blocks it, use **System Settings → Privacy & Security → Open Anyway**.

To update, quit Peekaboo from its menu and replace the app in Applications. Your settings are kept.

Peekaboo was called Focuser up to version 0.1.0. macOS treats the renamed app as a new one, so allow
its permissions again, set up your settings again, and delete Focuser.

## Build

Requires Xcode with Swift 6.4 or later and the macOS 27 SDK. The build compiles the app icon with `actool`, which comes with Xcode.

```sh
swift test    # tests
./build.sh    # build/Peekaboo.app and build/Peekaboo.zip
```

The shipped app excludes verification drivers. Native checks use a separate build;
see the [verification setup](docs/wiki/verification/setup.md).

Design decisions and verification are in [the project wiki](docs/wiki/index.md).
