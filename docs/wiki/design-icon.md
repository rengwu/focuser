---
title: App icon
section: Design
updated: 2026-12-10
---
# App icon

The app icon is **Peekaboo**: a puffy black window with two white oval eyes and a small notch in its title bar, on a tile that fades from white to violet. It replaced the Iris eye on 2026-12-10 ([DEC-044](decisions.md#icon-2026-12-10)).

![Peekaboo, light](attachments/2026-12-10-icon/peekaboo-light.png) ![Peekaboo, dark](attachments/2026-12-10-icon/peekaboo-dark.png)

## Source and build

- `Icon/Peekaboo.icon` is an Icon Composer document. It has one non-glass layer, `Assets/peekaboo.png`, and a two-colour linear gradient fill: white down to 30 % of the height, then white to `#7444f2` at the bottom. macOS supplies the shape, edge lighting and dark appearance. In dark mode the tile turns charcoal and the window keeps its violet glow.
- `Icon/peekaboo.svg` is the editable layer artwork: the window, its soft violet shadow, the notch and the eyes, on a transparent canvas. Icon Composer's SVG renderer drops blur filters, so the layer is a 1024 px PNG rendered from the SVG with transparency, rendered on black and on white and then matted. Quick Look renders the SVG with its filters, but on an opaque background. So run `qlmanage -t -s 1024` once with a black and once with a white backdrop rect, then alpha = 1 − (white − black).
- `build.sh` compiles the document with `actool` into `Assets.car` and a fallback `Peekaboo.icns`. `Info.plist` names the icon `Peekaboo`.
- Preview a change with Icon Composer's `ictool` at `/Applications/Icon Composer.app/Contents/Executables/ictool`. The `ictool` on PATH is a different tool and rejects these flags. The command is `ictool Icon/Peekaboo.icon --export-image --output-file out.png --platform macOS --rendition Default --width 512 --height 512 --scale 1`. `docs/assets/icon.png`, the README image, is this export.

## Menu bar icon

The app icon's window in one colour: a filled squircle with the two eyes cut out, and no notch ([DEC-045](decisions.md#icon-2026-12-10)). It is drawn as an 18 pt template image in `Sources/Peekaboo/MenuBarIcon.swift`, so macOS tints it for light and dark menu bars. The user picked "Solid" from four options (Solid, Outline, Peek, Face), with the note "no need top tab (line) indicator". It replaced the Iris eye of [DEC-040](decisions.md#icon-2026-12-07).

![Menu bar options](attachments/2026-12-10-icon/menubar-options.png)

Checked live in a dark menu bar on 2026-12-10, third from the left:

![Menu bar, live](attachments/2026-12-10-icon/menubar-live.png)

## How it was chosen

Resumed on 2026-12-07 with jstack icon-design. Five rounds were rejected: glass and squircle directions, a tactile set the user supplied, glass orbs from a Launchpad video the user supplied, Liquid Glass documents made in Icon Composer, and object/mascot directions after [icon.museum](https://icon.museum/). Round 6 offered eight directions with more crafted lighting; the user picked only Iris, then chose "Refined blue" from four refinements (richer fibres, a gold ring around the pupil, a window reflected in the cornea, a larger window pupil).

![Round 6](attachments/2026-12-07-icon/round6-sheet.png)

On 2026-12-09 the user asked for a new icon, again with jstack icon-design. Round 1 offered Keycap, Flip, Hand and Carousel; the user picked none and kept only "the eye idea" from the Iris. Round 2 offered four eyes with window pupils (Almond, Deco, Peek, Marble); the user picked none and asked for "a simple eye, without the window in the middle". Round 3 offered four plain eyes (Symbol, Almond, Iris, Marble); the user picked Iris. It was installed with a plain round pupil but never committed.

![Round 1](attachments/2026-12-09-icon/round1.png)

![Round 2](attachments/2026-12-09-icon/round2.png)

![Round 3](attachments/2026-12-09-icon/round3.png)

![Iris with a plain pupil, light](attachments/2026-12-09-icon/iris-plain-light.png) ![Iris with a plain pupil, dark](attachments/2026-12-09-icon/iris-plain-dark.png)

On 2026-12-10 the user asked for a new icon: a stack of squares cascading down and to the right, "like when you win in windows' solitaire". The user rejected eight rounds, shown below:

- **Cascades:** first at bigger card sizes, then spaced further apart after a study of reference icons.
- **Eight wild takes on the cascade:** these were rejected as "too similar".
- **Six from-scratch directions with windows or squares:** "peel's simplicity is good".
- **Four simple ones:** "lift more promising".
- **Lift and three relatives:** "too similar to float".
- **Six widely different styles:** in the same round, asked which kind of icon felt right, the user pointed to ktnr's Dribbble shots ([dribbble.com/ktnr/shots](https://dribbble.com/ktnr/shots)).

![Rejected rounds, 2026-12-10](attachments/2026-12-10-icon/rejected.png)

The next round offered six window icons in that manner: a puffy tile with rim light, one bold inflated mark and simple palettes. It got the first pick, Peekaboo.

![In the manner of ktnr](attachments/2026-12-10-icon/ktnr.png)

Of five refinements, all with a crisp edge in place of the original's glow, the user settled on Polished but disliked its three title-bar dots.

![Peekaboo refinements](attachments/2026-12-10-icon/refined.png)

Of six title bars, the user picked Notch.

![Title bars](attachments/2026-12-10-icon/titlebar.png)

The four directions offered on 2026-11-27, before the icon was deferred, remain in `docs/wiki/attachments/2026-11-27-icon-round-3/`.
