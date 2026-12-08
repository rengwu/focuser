---
title: M17 brief — Recency for new and returning windows
section: Build
updated: 2026-12-09
---
# M17 brief — Recency for new and returning windows

Written by Claude for Codex on 2026-12-09. Pushback first, then build. Use the lighter verification scope. [DEC-043](../decisions.md#requests-2026-12-09) changes [DEC-005](../decisions.md#round-1-2026-11-27).

## Today

`Recency` (`Sources/FocuserCore/Selection.swift`) is a most-recent-first list of window keys.

- `focused(key)` moves a window to the front. The focus tracker calls it on app activation and on the front app's focused-window changes, and `completeListing` calls it with `inventory.focused` on each ⌘Tab.
- `reconcile(stacking)` runs at launch and on each ⌘Tab with the listed windows only. It drops every window that isn't listed, then appends unknown windows at the **back** in stacking order.

So:

1. A window that opens without focus lands at the back, behind every window focused since launch.
2. Focuser learns about it only at the next ⌘Tab, so it can't tell "just appeared" from "appeared an hour ago".
3. A window that leaves the screen (minimized, hidden app, another desktop) is dropped, and comes back as if unknown.
4. A brand-new window has no exact Accessibility ID for about 0.3 s. If the tracker reads focus then, `focusedKey` returns nil, nothing retries, and the window is never recorded. It is fixed by the next ⌘Tab's fresh read, but not if the user leaves by clicking or the Dock.

## Wanted

- **New window, no focus.** The first time Focuser sees a window it has never seen before on screen, it goes directly behind the window at the front of recency at that moment, or first if recency is empty. Several at once keep their front-to-back stacking order among themselves.
- **Notice at each focus change, not only at ⌘Tab.** On every focus event the tracker reports, and at the start of every ⌘Tab listing, look for never-seen windows first, insert them behind the current front, then apply the new focus. A window that appeared while A was in front, followed by a click on B, ends up B, A, N. Use the Quartz window list only (no Accessibility), off the main thread, filtered as cheaply as the listing's Quartz pass (layer 0, on screen). Accuracy to within one focus change is the goal. Don't add an Accessibility observer per app or a timer.
- **New window with focus.** Unchanged: it goes first once its focus is read.
- **The 0.3 s ID gap.** When the front app has a focused window but `focusedKey` returns nil, read it again shortly after, a few times over about 0.5 s, until it returns an ID or focus moves on. No guessing ([DEC-002](../decisions.md#round-1-2026-11-27)): only the exact ID counts.
- **Leaving and returning.** Keep a window's place while it still exists, even when it isn't listed. Forget it only once it's closed, meaning absent from the full Quartz window list. A window that comes back keeps its old place. Prune closed windows off the ⌘Tab hot path if you can.
- **Seed at launch.** On-screen windows in stacking order, then every other existing window behind them, so nothing that existed at launch counts as new.
- **Sessions.** An open session's order stays frozen as today. Recency changes apply to the next session.
- **Unchanged:** admission, excluded apps, display scope and Focuser's own windows still filter at listing time. Quick-tap alternation between two windows still works when nothing new has appeared.

Keep the ordering rules in `FocuserCore` as pure logic, so they're covered by core tests. The app side supplies the window IDs and events.

## Checks (light)

- Core tests for the new `Recency` rules:
  - a background newcomer goes second;
  - a newcomer goes first when recency is empty;
  - a newcomer then a focus change gives B, A, N;
  - several newcomers keep their stacking order;
  - a focused newcomer goes first;
  - a window absent from the listing but still open keeps its place and gets it back;
  - a closed window is dropped;
  - the launch seed puts on-screen windows first.
- One live run with fixture windows:
  - With A focused and B behind it, open fixture window N **without activating** it. A quick ⌘Tab lands on N, and a held ⌘Tab lists A, N, B.
  - Open fixture window M **focused**. Move focus to A by a click or an activation, not through Focuser, within about 0.3 s of M opening if the driver can. The next listing puts M second, not at the back.
  - Zero held keys, and focus restored at the end.
- Report ⌘Tab listing time from a few presses before and after the change. No full timing suite.
- Quit Focuser yourself if you need the desktop.

One commit after review.
