---
title: M16 Glass and Blurred panel comparison
section: Verification
updated: 2026-12-07
result: Passed
---
# M16 Glass and Blurred panel comparison

Each cell opens the original PNG and gives its minimum caption contrast. 4 of the 24 samples fell below the 4.5∶1 reference.

| Material and radius | Light pictures | Dark pictures | Light icons | Dark icons |
| --- | ---: | ---: | ---: | ---: |
| **A** Glass · current 46% wash, 14 pt | [11.39∶1](../../evidence/2026-12-07T075840Z-m16-panel-materials/A-glass-light-pictures.png) | [7.38∶1](../../evidence/2026-12-07T075840Z-m16-panel-materials/A-glass-dark-pictures.png) | [11.61∶1](../../evidence/2026-12-07T075840Z-m16-panel-materials/A-glass-light-icons.png) | [7.03∶1](../../evidence/2026-12-07T075840Z-m16-panel-materials/A-glass-dark-icons.png) |
| **B** Glass · Regular, no wash, 28 pt | [9.86∶1](../../evidence/2026-12-07T075840Z-m16-panel-materials/B-glass-light-pictures.png) | [4.25∶1](../../evidence/2026-12-07T075840Z-m16-panel-materials/B-glass-dark-pictures.png) | [10.25∶1](../../evidence/2026-12-07T075840Z-m16-panel-materials/B-glass-light-icons.png) | [3.95∶1](../../evidence/2026-12-07T075840Z-m16-panel-materials/B-glass-dark-icons.png) |
| **C** Glass · Clear, no wash, 28 pt | [7.26∶1](../../evidence/2026-12-07T075840Z-m16-panel-materials/C-glass-light-pictures.png) | [3.33∶1](../../evidence/2026-12-07T075840Z-m16-panel-materials/C-glass-dark-pictures.png) | [7.82∶1](../../evidence/2026-12-07T075840Z-m16-panel-materials/C-glass-light-icons.png) | [3.50∶1](../../evidence/2026-12-07T075840Z-m16-panel-materials/C-glass-dark-icons.png) |
| **D** Glass · Regular, 18% wash, 28 pt | [10.41∶1](../../evidence/2026-12-07T075840Z-m16-panel-materials/D-glass-light-pictures.png) | [5.31∶1](../../evidence/2026-12-07T075840Z-m16-panel-materials/D-glass-dark-pictures.png) | [10.73∶1](../../evidence/2026-12-07T075840Z-m16-panel-materials/D-glass-light-icons.png) | [4.99∶1](../../evidence/2026-12-07T075840Z-m16-panel-materials/D-glass-dark-icons.png) |
| **E** Blurred · current popover, 14 pt | [6.63∶1](../../evidence/2026-12-07T075840Z-m16-panel-materials/E-blurred-light-pictures.png) | [4.88∶1](../../evidence/2026-12-07T075840Z-m16-panel-materials/E-blurred-dark-pictures.png) | [6.64∶1](../../evidence/2026-12-07T075840Z-m16-panel-materials/E-blurred-light-icons.png) | [4.86∶1](../../evidence/2026-12-07T075840Z-m16-panel-materials/E-blurred-dark-icons.png) |
| **F** Blurred · popover, 28 pt | [6.63∶1](../../evidence/2026-12-07T075840Z-m16-panel-materials/F-blurred-light-pictures.png) | [4.88∶1](../../evidence/2026-12-07T075840Z-m16-panel-materials/F-blurred-dark-pictures.png) | [6.64∶1](../../evidence/2026-12-07T075840Z-m16-panel-materials/F-blurred-light-icons.png) | [4.86∶1](../../evidence/2026-12-07T075840Z-m16-panel-materials/F-blurred-dark-icons.png) |

A and E use the shipping materials. B, C and D let the native glass draw its edge without clipping it to the base layer. D adds an appearance-aware wash. F changes the Blurred corner radius. Even with Clear glass in C, the timetable lettering beneath the panel appears blurred. The fixture colours are visible through the centre.

The signed `./selftest.sh --glass-comparison` run captured the live switcher on the built-in display at 2×. Every crop contains the signed worker panel and an opaque fixture timetable. The three tiles show disposable fixture windows. Each panel mode used the same crop across materials and appearances. The M5 pixel method estimates the background above and below each caption and reports the lowest measured letter-band contrast across the three captions. These measurements apply to this timetable. [Signed run report](../../evidence/2026-12-07T075840Z-m16-panel-materials/live.json)

The first attempt stopped after two captures when the picture panel crop changed between openings. Keeping the panel mode fixed while cycling through all materials produced matching crops across the final set. All 46 core tests passed. The capture run restored the original focus and released all held keys with zero repairs. The production build passed signature verification.
