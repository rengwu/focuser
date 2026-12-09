---
title: First-run setup
section: Features
updated: 2026-11-27
---
# First-run setup

**FEAT-setup.** The first launch opens **Set up Peekaboo**. Accessibility lets Peekaboo focus the chosen window. Screen Recording enables window pictures. The app requests each permission through the system and opens the corresponding Privacy & Security pane when the user chooses Allow.

After Screen Recording is granted, Peekaboo takes a small picture of the visible setup window to trigger the macOS capture confirmation. The picture stays in memory. The row shows **Confirm in the dialog** while the picture is pending and **Allowed** once it succeeds. Returning to the window rechecks the grants.

In the **Permissions** tab of Settings, **Allow…**, **Confirm…** and **Try Again** act on the Settings window itself. Closing the window being captured cancels the attempt and discards a late result. Closing the other window lets the attempt continue.

Done, the close button and ⌘W finish the first-run introduction. When the last Peekaboo preferences window closes, the previous app regains focus. The switcher uses the permissions already granted. The Permissions tab keeps both actions available. Visible setup and Settings windows can be chosen in the switcher. [Settings](settings.md)

## Verify

The signed settings check uses a test provider for grants, confirmation and login registration. It can exercise failure and retry while the real privacy settings stay under the user’s control. A live system confirmation requires a separate interactive observation. [Recipe](../verification/setup.md) · [M4 review verification](../verification/runs/2026-11-27T133338Z-m4-preferences-review.md)
