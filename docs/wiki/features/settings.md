---
title: Settings
section: Features
updated: 2026-12-07
---
# Settings

**FEAT-settings.** Open Settings from the menu bar or reopen Peekaboo. The toolbar has four tabs. Changes take effect immediately.

In General, click **Switch windows with** and press a key with ⌘, ⌥ or ⌃, including combinations of those modifiers. A lone F1–F20 also works. Shift reverses direction while switching. The recorder reserves Escape, Return and the arrows. Escape leaves the previous shortcut in place. The default is ⌘Tab. Existing ⌘Tab and ⌥Tab preferences carry over.

By default, holding a modifier shortcut keeps the session open until any required modifier is released. A lone function key opens the panel immediately. Press and release the key again to advance, or hold Shift with it to go back. Holding down that function key for keyboard repeat keeps the current selection. Return or a tile click chooses.

**Show switcher panel on** chooses the focused window’s display, the display with the cursor, or all displays. The focused display falls back to the cursor when there is no focused window. With **Show windows from → Active display only**, the list uses the panel’s display. A mirrored panel uses the focused display with the same fallback. General also controls the menu bar icon and launch at login. When macOS requires approval, the login row directs the user to Login Items.

The **Permissions** tab shows Accessibility and Screen Recording. The Screen Recording action confirms access with a small picture of Settings. Use ⌘W or the close button to close Settings. [Setup](setup.md)

Appearance controls window pictures, picture size from 64 to 256 pt, Glass or Blurred material, and the panel delay from 0 to 250 ms. Turning pictures off clears the cache. Turn on **Keep panel open until a window is chosen** beneath the delay slider to release the modifier for a screenshot. A quick tap still switches immediately. Once the panel appears, Return or a tile click chooses the window and Escape cancels. [Switching windows](switching.md)

In Apps, select **+** to choose a running app or **Choose Other App…** to select an application bundle. Apps are stored by bundle identifier. A missing app stays in the list under its identifier. Select a row and press **−** to restore its windows.

## Verify

Run the signed settings checks and inspect the light and dark renders of the four tabs, setup and the recorder states. The live switch must change shortcuts in the existing process, honour both display placement and appearance controls, and exclude and restore the selected fixture app. [Verification recipe](../verification/setup.md) · [M6 verification](../verification/runs/2026-11-27T143821Z-m6-settings.md) · [M4 review verification](../verification/runs/2026-11-27T133338Z-m4-preferences-review.md)
