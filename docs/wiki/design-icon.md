---
title: App icon
section: Design
updated: 2026-12-07
---
# App icon

The app icon is the **Iris**: an eye whose pupil is a window, on a warm off-white tile ([DEC-039](decisions.md#icon-2026-12-07)).

![Iris, light](attachments/2026-12-07-icon/iris-light.png) ![Iris, dark](attachments/2026-12-07-icon/iris-dark.png)

## Source and build

- `Icon/Focuser.icon` is an Icon Composer document: an off-white gradient fill and one non-glass layer, `Assets/iris.png`. macOS supplies the shape, edge lighting and dark appearance.
- `Icon/iris.svg` is the editable artwork. Icon Composer's SVG renderer drops its blur and texture filters, so the layer is a 1024 px PNG rendered from the SVG with transparency (rendered on black and on white, then matted).
- `build.sh` compiles the document with `actool` into `Assets.car` and a fallback `Focuser.icns`; `Info.plist` names the icon `Focuser`.
- Preview a change with Icon Composer's `ictool`: `ictool Icon/Focuser.icon --export-image --output-file out.png --platform macOS --rendition Default --width 512 --height 512 --scale 1`.

## Menu bar icon

An eye outline with an outlined window as its pupil ([DEC-040](decisions.md#icon-2026-12-07)), drawn as an 18 pt template image in `Sources/Focuser/MenuBarIcon.swift`, so macOS tints it for light and dark menu bars. Checked live in the menu bar on 2026-12-07:

![Menu bar](attachments/2026-12-07-icon/menubar.png)

## How it was chosen

Resumed on 2026-12-07 with jstack icon-design. Five rounds were rejected: glass and squircle directions, a tactile set the user supplied, glass orbs from a Launchpad video the user supplied, Liquid Glass documents made in Icon Composer, and object/mascot directions after [icon.museum](https://icon.museum/). Round 6 offered eight directions with more crafted lighting; the user picked only Iris, then chose "Refined blue" from four refinements (richer fibres, a gold ring around the pupil, a window reflected in the cornea, a larger window pupil).

![Round 6](attachments/2026-12-07-icon/round6-sheet.png)

The four directions offered on 2026-11-27, before the icon was deferred, remain in `docs/wiki/attachments/2026-11-27-icon-round-3/`.
