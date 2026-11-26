---
title: Claude research report
section: Research
updated: 2026-11-27
---
# Claude research report

Claude, 2026-11-27, written independently of [Codex's report](../codex/report.md). Labels: **measured** (on the user's Mac, see the [spike](../../spikes/2026-11-27-listing-and-capture.md)), **source** (read in code, SDK headers or documentation), **belief** (reasoned, not yet shown).

## Summary

Build Focuser around one observation: Mission Control's windows are the windows on screen right now, and macOS already returns them in front-to-back order in about 0.2 ms (measured). Front-to-back order on a desktop is the order of recent use. So Focuser does not need to track windows at all. When the shortcut is pressed it reads the list, lays out the panel and shows it. Between switches it does nothing: no observers, no timers, no keyboard tap, no captures.

The one expensive part is the pictures. The public capture API costs about 25–40 ms per window, and the OS serves requests one at a time (measured; AltTab reports the same). Focuser should therefore never wait for pictures. It lays tiles out from the windows' sizes, so nothing moves, shows each window's picture from the previous switch (or its app icon the first time), and refreshes the pictures while the panel is open, the selected window first.

Two parts need private macOS calls, as they do in every serious switcher: owning ⌘Tab (the Dock takes it before any app can) and bringing one exact window forward. Keep that set small, named, looked up at runtime and with public fallbacks.

## 1. What the others do

**AltTab** (source; GPL-3.0, so study only): about 71,000 lines of Swift in `src/`, about 70 preferences, Sparkle updates, AppCenter crash reporting, usage statistics and a Pro licence. It tracks every window on every Space all the time: a WindowServer notification tap, an Accessibility observer per app, an "attention model" for recency, and a brute-force search to find Accessibility elements for windows on other Spaces. Its keyboard handling joins Carbon hotkeys to a passive event tap and needs a pairing log to keep the two in step. On macOS 26 and later it captures through ScreenCaptureKit, because older paths leaked or crashed; its notes measure 43 windows in 1.7 s on macOS 27, and its own setting text says background capture shows the purple screen-recording indicator and makes DRM video flicker.

Belief: AltTab feels sluggish because pictures arrive late and its always-on tracking competes with the apps you use; it crashes in the many paths that tracking needs. Most of its machinery exists to support windows on other Spaces, minimized windows and background capture, which Focuser's requirements do not ask for.

**DockDoor** (source; GPL-3.0): about 24,000 lines, Dock hover previews plus a switcher. It focuses windows with the same private SkyLight calls as AltTab, yabai and Hammerspoon.

**Witch, Contexts** (commercial, closed): not studied in depth. Contexts may be discontinued.

## 2. The window set

- `CGWindowListCopyWindowInfo` with on-screen-only returns the windows on the current Space of every display (measured: 0.2 ms median). Filtering layer 0, alpha above 0 and not Focuser's own panel left exactly the seven windows Mission Control showed (measured).
- That list already leaves out what Mission Control leaves out: minimized windows, hidden apps, other Spaces, fullscreen Spaces, and inactive tabs of native tab groups (source: on-screen-only semantics; belief for tabs).
- With Accessibility, a check of each candidate's subrole (`AXStandardWindow`) drops helper surfaces some apps leave at layer 0. Without it, a minimum size rule does most of that (belief; edge cases to test: Electron, Chrome web apps, Finder, menu bar apps' settings windows, Stage Manager).
- Filtering by "regular app" would wrongly drop settings windows of menu bar apps such as Apparate's; Mission Control shows them. Filter by window, not by app (belief).
- Including windows on other Spaces, minimized windows or hidden apps later is possible but is exactly where AltTab's complexity comes from: private Space APIs and Accessibility brute force. Recommend leaving them out of v1.

## 3. Order and selection

- Order: the front-to-back order at the moment of the shortcut. It is the order of recent use on that desktop, costs nothing to keep, and can never drift from reality (measured order; belief that it matches recency in all cases: a window raised without focus, such as by some utilities, would count as recent).
- First selection: the second window, so a quick ⌘Tab returns to the previous window, as Windows does. ⇧⌘Tab starts from the last window.

## 4. Pictures

Costs are in the [spike](../../spikes/2026-11-27-listing-and-capture.md). Options:

| Option | Freshness | Cost | Recommendation |
| --- | --- | --- | --- |
| Capture at every switch, keep the previous switch's pictures to show at once | The selected window is fresh within about 40 ms; the rest within about 25–40 ms each | Capture only while switching; a few MB of pictures between switches | **Recommended** |
| Capture in the background whenever a window is left | Always fresh at show time | Work on every app change, the screen-recording indicator outside switching, DRM flicker (AltTab's own warning) | No |
| No pictures: icon and title only | — | Lightest, and no Screen Recording permission | Only as the fallback when Screen Recording is not allowed |

- API: ScreenCaptureKit's macOS 26 screenshot call, asking for the size the tile needs so the OS does the scaling. Public and supported. The obsolete CoreGraphics call is three times faster but can disappear in any release; keep it as a measured comparison in the build spike, not a plan.
- Capture starts when the shortcut is pressed, not when the panel appears, selected window first, then its neighbours. Captures left over when the switch ends are dropped.
- Pictures stay in memory only, at twice the tile size, and only for windows that still exist. Twenty pictures at about 360 × 240 px is about 7 MB (belief, arithmetic).
- Open: whether these calls show the purple indicator during a switch on macOS 27, and whether macOS still asks every month to confirm the permission. Sequoia did; reports suggest Tahoe does; not verified on 27. The build spike must answer both with the user watching.

## 5. Taking over ⌘Tab

- The Dock takes ⌘Tab and ⇧⌘Tab in the WindowServer's symbolic-hotkey layer, ahead of any app's hotkey (source: AltTab's notes). To use them, Focuser must turn off those two system hotkeys with the private `CGSSetSymbolicHotKeyEnabled` (ids 1 and 2), and turn them back on when it quits or the user picks another shortcut.
- The change outlives the process (source: AltTab). If Focuser crashes, the system's ⌘Tab stays off until Focuser runs again. Whether logging out restores it is not known (belief: it lasts only for the login session). Mitigations: restore on normal quit and on termination signals.
- After that, a Carbon `RegisterEventHotKey` for ⌘Tab and ⇧⌘Tab receives the keys (source: AltTab registers them this way). No keyboard tap is needed to start a switch.
- Alternative: ⌥Tab by default and leave the system's ⌘Tab alone. No private call, nothing to restore, but it misses the point of replacing ⌘Tab.

## 6. Keyboard session

- Quick tap: if ⌘ is released before a short delay (about 100 ms; AltTab's default is the same), Focuser switches straight to the previous window and never shows the panel. Holding longer shows the panel.
- While holding: Tab next, ⇧Tab previous, arrow keys move, Return chooses, Esc cancels, releasing ⌘ chooses. Clicking a tile chooses it.
- Detecting the release without an always-on tap: the panel is a non-activating panel that becomes key, as Apparate's launcher is, so it receives modifier changes. Before it is key, during the short delay, read the modifier state directly (`CGEventSource.flagsState`) and add a global modifier monitor for the length of the switch only. Everything is removed when the switch ends (belief; the spike must prove a fast tap is never lost).
- This avoids AltTab's problem of keeping two event sources in step, and Focuser sees no keystrokes outside a switch.

## 7. Focusing an exact window

- Public route: the window's Accessibility element gets `kAXRaiseAction`, then the app is activated. Since macOS 14, activation is cooperative: "The framework also does not guarantee that the app will be activated at all" (source: SDK headers). A background app asking another app to come forward can be ignored.
- What AltTab, DockDoor, yabai and Hammerspoon do (source): the private `_SLPSSetFrontProcessWithOptions` with the window's ID, a synthetic "make key window" event through `SLPSPostEventRecordTo`, then the Accessibility raise. Matching an Accessibility element to a window ID uses the private `_AXUIElementGetWindow`.
- Recommend that route, with the public one as the fallback if a symbol is missing.

## 8. Permissions and signing

| Permission | Needed for | Without it |
| --- | --- | --- |
| Accessibility | Raising and focusing windows, filtering helper surfaces, titles | Focuser can't switch windows. Required. |
| Screen Recording | Pictures, and titles from the window list | Tiles show the app icon and the title from Accessibility. |

- macOS ties these grants to the code signature. Apparate's `build.sh` signs ad hoc with a fixed designated requirement (`identifier "local.apparate"`) so grants survive rebuilds. Focuser needs the same (`local.focuser`), more so because it needs two grants (source: Apparate; belief that it holds for both permissions).
- A first-run window with the two steps and their state, like Apparate's setup window.

## 9. The panel

- A borderless non-activating `NSPanel` above other windows, on all Spaces, centred on the chosen display. It takes the keyboard without making Focuser the active app (source: Apparate's launcher panel).
- Material: `NSGlassEffectView` (public since macOS 26; corner radius, tint, regular or clear style) is what macOS 26 and later use for their own switcher. `NSVisualEffectView` with a dark HUD material is the alternative.
- Layout like Windows: one row of tiles of equal height, each as wide as its window's shape (clamped), app icon and title above each picture, the selection outlined. It wraps to more rows before exceeding about 90% of the display width. All sizes come from the window list, so nothing moves when pictures arrive.
- Tile height around 120 pt keeps it small; the Windows reference is closer to a quarter of the screen height.

## 10. Displays

- "This display" should mean the display of the focused window, the first window in the list that belongs to the front app (belief: it fits keyboard use better than the pointer's display). The panel appears on that display.
- "All displays" shows every display's windows in one panel on the focused display.

## 11. Settings

One page of Rex-style cards, as in Apparate, no tabs:

- Shortcut (recorder; ⌘Tab by default, with a line that it replaces the system's app switcher while Focuser runs).
- Show windows from: This display / All displays.
- Launch at login.
- Show menu bar icon.
- Permissions: Accessibility and Screen Recording with their state and a button to open the right System Settings pane.

Left out of v1 unless the user wants them: tile size, show delay, excluded apps, hiding titles, minimized/hidden/other-Space windows, in-switcher actions (close, quit, minimize), search.

Storage: four or five values fit `UserDefaults`; Apparate's JSON file was chosen there because its settings are editable lists (belief: no need for a file here).

## 12. Budgets

Proposed, to be measured in the build:

| Measure | Target | Limit |
| --- | --- | --- |
| Shortcut held → panel's first frame (after the hold delay) | ≤ 16 ms | ≤ 33 ms |
| Quick ⌘Tab → focus request sent | ≤ 5 ms | ≤ 10 ms |
| Shortcut → selected window's fresh picture | ≤ 60 ms | ≤ 100 ms |
| Shortcut → all fresh pictures, 10 windows | ≤ 300 ms | ≤ 500 ms (bound by the OS) |
| Memory with 20 windows' pictures | ≤ 30 MiB | ≤ 50 MiB |
| Idle | 0% CPU, no timers, no observers, no keyboard tap, no captures | — |

## 13. Risks and the first spike

Prove these before building the app, in a small throwaway build signed like the release:

1. ⌘Tab: turning off and restoring the system hotkeys; Carbon receiving ⌘Tab and ⇧⌘Tab; what a crash and a logout leave behind.
2. Release detection: a fast tap is never lost; holding and cycling work; Esc cancels.
3. Focus: the exact window comes forward, including one of two windows of the same app and a window on another display.
4. Pictures: the purple indicator (watched by the user), cost with 20–30 windows, the public API against the obsolete one.
5. The filter: the same windows as Mission Control on awkward apps and on two displays.

Other risks: private calls can break in a macOS update (mitigation: runtime lookup and fallbacks); macOS may keep asking monthly for Screen Recording (disclose it; pictures can be turned off by not granting it).

## 14. Decisions for the user

1. Default shortcut: ⌘Tab, replacing the system switcher (recommended), or ⌥Tab beside it.
2. Private calls: a small named set with fallbacks (recommended), or public calls only.
3. Window set: exactly Mission Control's for v1 (recommended), or also minimized, hidden, other-Space or fullscreen windows.
4. Pictures: refreshed at each switch with the previous switch's pictures shown at once (recommended), or background capture.
5. Quick tap switches without showing the panel; holding shows it after about 100 ms (recommended).
6. Panel layout, material and tile size (visual choice).
7. What "this display" means, and the default.
8. Settings for v1.
9. Platform and release: macOS 27, Apple Silicon, Swift and AppKit, no dependencies, ad-hoc signed GitHub releases, MIT, as Apparate (recommended).
10. Budgets.

## Sources

- AltTab source, cloned 2026-11-27: `src/windowserver/README.md`, `src/events/WindowCaptureEventsSpecs.md`, `src/events/WindowCaptureEvents.swift`, `src/macos/api-wrappers/SkyLight.framework.swift`, `src/macos/api-wrappers/CGSSymbolicHotKey.swift`, `src/events/KeyboardEventsSpecs.md`, `src/preferences/Preferences.swift`, `src/preferences/settings-window/tabs/GeneralTab.swift`.
- DockDoor source, cloned 2026-11-27: `DockDoor/Utilities/PrivateApis.swift`, `DockDoor/Utilities/Window Management/WindowUtil.swift`.
- macOS 27 SDK headers: `CGWindow.h` (`SCREEN_CAPTURE_OBSOLETE(10.5,14.0,15.0)`), `NSApplication.h` and `NSRunningApplication.h` (cooperative activation), `NSGlassEffectView.h`, `SCScreenshotManager.h`.
- [MacRumors: Sequoia monthly screen recording prompts](https://www.macrumors.com/2024/08/15/macos-sequoia-screen-recording-app-permissions/), [MacRumors: 15.1 reduces the prompts](https://www.macrumors.com/2024/10/07/apple-screen-recording-popup-update/), [MacRumors forum: Tahoe asking to bypass the window picker](https://forums.macrumors.com/threads/tahoe-repeatedly-asking-to-bypass-the-window-picker.2475572).
- [Apple: NSGlassEffectView cornerRadius](https://developer.apple.com/documentation/appkit/nsglasseffectview/cornerradius), [WWDC25 session 310](https://developer.apple.com/videos/play/wwdc2025/310/).
- Apparate: `build.sh`, `Sources/Apparate/PanelController.swift`, `docs/wiki/decisions.md`.
