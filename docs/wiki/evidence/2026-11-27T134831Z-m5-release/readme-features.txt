README claim                                  Implementation and feature record
Quick switch and exact-window activation      KeySession, Switcher.choose, InventoryReader.focus; features/exact-focus.md
Held panel, arrow/Tab/Shift-Tab, Escape       KeySession, Selection, Switcher.handle; features/switching.md
Pointer selection and click                  Tile.mouseMoved, Tile.mouseDown, Switcher.panel.onPointer; features/switching.md
Current desktop on one or all displays        Desktops, WindowFacts, Switcher.completeListing; features/window-set.md
Per-app exclusions and alternative shortcut   SettingsWindow, ExcludedApps, Switcher.configure; features/settings.md
Window pictures and icons                     WindowPictures, SwitchPanel; features/switching.md
Panel material, picture size and reveal delay SettingsWindow, Settings, SwitchPanel, Switcher.begin; features/settings.md
Launch at login and menu bar visibility       SystemPreferenceServices, Preferences, Switcher.configure; features/settings.md
Reopen to reach Settings                      Switcher.applicationShouldHandleReopen; features/menu-bar.md
Grant purposes and confirmation               PermissionSteps, SystemPreferenceServices.confirm; features/setup.md
Local settings and pictures                   Settings uses UserDefaults; WindowPictures uses an in-memory PictureCache and no file URL
