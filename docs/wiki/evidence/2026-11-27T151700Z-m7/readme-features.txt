README claim | Implementation checked | Feature or build page
Quick return to the previous exact window | KeySession, Recency, Switcher.choose, InventoryReader.focus | features/exact-focus.md
Held selection, Shift-Tab, arrows, Escape and tile clicks | KeySession, Selection, Switcher.handle and bind, Tile mouse handlers | features/switching.md
Current desktop of each display and Active display only | Desktops, WindowFacts, PanelPlacement.panels, Switcher.completeListing | features/window-set.md and features/settings.md
Settings and setup among ordinary windows | OwnWindows, PreferencesNativeWindow, WindowOwner.check, WindowFacts.admission | features/window-set.md
Recorded shortcuts, primary modifiers, lone F1–F20 and Return | Shortcut.record, ShortcutRecorder, KeySession, InputTap, Switcher.failedPresentation | features/settings.md and features/switching.md
Panel on the focused display, the cursor’s display or all displays | PanelPlacement.panels, Switcher.refreshDisplays and reveal | features/settings.md
Per-app exclusions, picture size, panel delay, Glass and Blurred | ExcludedApps, SettingsWindow, Settings, SwitchPanel, Switcher.configure | features/settings.md
Pictures while held, title and app icon without pictures | WindowPictures.start and stop, SwitchPanel.show, Tile | features/switching.md
Launch at login, hide menu bar icon, reopen to Settings | SystemPreferenceServices.setLogin, Preferences, Switcher.configure and applicationShouldHandleReopen | features/menu-bar.md and features/settings.md
Accessibility for exact focus, Screen Recording for pictures, own-window confirmation and Permissions tab | InventoryReader.focus, WindowPictures.permitted, SystemPreferenceServices.confirm, PermissionSteps, SetupWindow, SettingsWindow | features/setup.md and features/settings.md
Memory-only pictures, local operation, telemetry | PictureCache, SCScreenshotConfiguration.fileURL = nil, Settings defaults; production sources and package dependencies reviewed | features/switching.md
Native Swift/AppKit, Apple Silicon and minimum OS, build and archive commands | Package.swift, Info.plist, build.sh, extracted arm64 executable | build/m5-release.md
Source installation and manual update with retained settings | UserDefaults.standard under local.focuser; build.sh preserves identifier and designated requirement | release/0.1.0.md
