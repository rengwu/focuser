# Focuser

**A fast, lightweight window switcher for macOS.**

Native Swift and AppKit. Hold ⌘Tab to see individual windows and release ⌘ to focus the one you choose.

There is no release yet. [Build Focuser from source](#build).

![Focuser showing three fixture windows in the Glass panel](docs/wiki/evidence/2026-11-27T151700Z-m7/demo.png)

## Features

- Tap ⌘Tab to switch back to the previous window. Hold ⌘ and use Tab, ⇧Tab or the arrow keys to choose another. Click a tile to focus it, or press Escape to cancel.
- See windows on the current desktop of each display. Limit the list to the active display or leave out individual apps. Focuser’s Settings and setup windows appear alongside other ordinary windows.
- Cached window pictures appear as soon as the panel opens. Focuser refreshes visible pictures, starting with the selection. Picture captions show the app name and window title, for example `Finder - Downloads`. With pictures off, each window has a large app icon and its title underneath. Long titles scroll when selected, or end in an ellipsis with Reduce Motion.
- Record a shortcut with ⌘, ⌥ or ⌃, or use a lone F1–F20 key to open the panel. Press Return or click a tile to choose. Put the panel on the active display, the cursor’s display or every display.
- Choose Glass or Blurred, and adjust picture size and panel delay in Settings. To take a screenshot with the panel visible, turn on **Keep panel open until a window is chosen** in Settings → Appearance.
- Launch at login or hide the menu bar icon. Reopen the app to get back to Settings. Window pictures stay in memory. Focuser runs locally without telemetry.

## Install

1. Build Focuser with the commands below. It requires macOS 27 or later on Apple Silicon.
2. Move `build/Focuser.app` to **Applications** and open it.
3. In setup, allow **Accessibility** to switch to the exact window you choose. Allow **Screen Recording** for pictures. Answer the capture confirmation while Focuser is running. With Screen Recording off, the switcher shows icons.
4. Choose **Done**. While Focuser runs, its default ⌘Tab shortcut takes over the macOS app switcher. Open **Settings…** from the menu bar to change it. The **Permissions** tab lets you revisit either grant.

## Update

Pull the latest source and run `./build.sh`. Quit Focuser from its menu, replace the app in Applications, and reopen it. Your settings are kept.

## Build

Use Swift 6.4 and the macOS 27 SDK on Apple Silicon.

```sh
swift test
./build.sh
```

The build writes `build/Focuser.app` and `build/Focuser.zip` and prints the archive’s SHA-256.

Design decisions, feature descriptions and verification are in [the project wiki](docs/wiki/index.md).
