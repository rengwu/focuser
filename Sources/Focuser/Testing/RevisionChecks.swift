#if FOCUSER_TESTING
import AppKit
import Carbon
import FocuserCore

extension SelfTest {
    static let revisionCases = ["ownPreferenceWindow", "ownSetupWindow", "ownWindowBusyMain", "customShortcutGrave", "customShortcutSpace", "enabledShortcutGrave", "enabledShortcutSpace",
        "functionEmptyExcluded", "functionEmptyDisplay", "functionPendingTyping", "functionListingTimeout", "functionPendingReturn",
        "functionSession", "functionFocusChange", "functionOutsideClick", "panelPlacement", "mirroredPanels", "permissionsTab"]

    private func preferenceAction(_ name: String) throws {
        guard try worker.ask("preferences-" + name) == [1] else { throw TestIssue.missingSignal }
    }
    private func openSettingsForInput() throws -> Int {
        try preferenceAction("settings-open")
        var number = 0
        try wait {
            number = Int(try worker.ask("preferences-window-id").first ?? 0)
            return number > 0 && frontPID() == worker.pid && focusedID() == number
        }
        try gate.enrollPreferences(worker, id: CGWindowID(number))
        return number
    }
    private func recordShortcut(_ key: TestKey, modifiers: [TestKey]) throws {
        _ = try openSettingsForInput()
        try preferenceAction("record")
        for mod in modifiers { try gate.key(mod, down: true) }
        try press(key)
        for mod in modifiers.reversed() { try gate.key(mod, down: false) }
        let mask = modifiers.reduce(CGEventFlags()) { $0.union($1.flag) }
        try wait { try worker.ask("preferences-shortcut") == [Double(key.rawValue), Double(mask.rawValue)] }
    }
    private func visibleSession() throws -> SwitchState {
        try wait { let s = try state(); return s.visible && s.active }
        return try state()
    }
    private func functionSession() throws -> SwitchState {
        try press(.f13)
        return try visibleSession()
    }

    func revisionChecks() throws {
        report.phase = "ownWindowAdmission"; try save()
        let own = try openSettingsForInput()
        try preferenceAction("permission-rows")
        try record("permissionsTab", true)
        try preferenceAction("scope-all")
        guard try worker.ask("busy") == [1] else { throw TestIssue.missingSignal }
        let busy = try worker.ask("own-list-while-busy")
        try record("ownWindowBusyMain", busy.count == 4 && Array(busy.prefix(3)) == [1,1,1], ["listingMs": busy.last ?? -1])
        // The inventory reply comes from the worker's background thread. Wait for
        // its UI to resume before the posting guard asks AX about the foreground.
        try wait(4) { try worker.ask("preferences-window-id") == [Double(own)] && frontPID() == worker.pid && focusedID() == own }
        report.phase = "switchFromSettings"; try save()
        guard try worker.ask("pictures-on") == [1] else { throw TestIssue.missingSignal }
        let fromOwn = try hold(), initial = try worker.ask("preferences-order").map(Int.init)
        try wait(4) { try worker.ask("preferences-own-picture") == [1] }
        let panel = Int(try worker.ask("panel-surface").first ?? 0)
        try end()
        let toFixture = try completed(fromOwn.samples)
        _ = try worker.ask("pictures-off")
        report.phase = "switchToSettings"; try save()
        let returned = try quick()
        let exact = focusedID() == own && frontPID() == worker.pid
        try record("ownPreferenceWindow", initial.contains(own) && !initial.contains(panel) && initial.first == own &&
                   panel > 0 && fromOwn.selection != own && toFixture.verified && returned.verified && exact,
                   ["ownPicture":1,"originSettings":initial.first == own ? 1 : 0,"panelAbsent":initial.contains(panel) ? 0 : 1,"exactSettingsFocus":exact ? 1 : 0])

        for (name, key, mods, carbon) in [("customShortcutGrave", TestKey.grave, [TestKey.command], cmdKey),
                                          ("customShortcutSpace", .space, [.control,.option], controlKey | optionKey),
                                          ("enabledShortcutGrave", .grave, [.command,.option], cmdKey | optionKey),
                                          ("enabledShortcutSpace", .space, [.control,.command], controlKey | cmdKey)] {
            report.phase = name; try save()
            var hotkeys: Unmanaged<CFArray>?
            let read = CopySymbolicHotKeys(&hotkeys) == noErr
            let rows = hotkeys?.takeRetainedValue() as? [[String: Any]] ?? []
            let matches = rows.filter { row in
                (row["kHISymbolicHotKeyCode"] as? Int) == Int(key.rawValue) &&
                (row["kHISymbolicHotKeyModifiers"] as? Int) == carbon &&
                (row["kHISymbolicHotKeyEnabled"] as? Bool) == true
            }
            if name.hasPrefix("enabledShortcut"), matches.isEmpty {
                try untested(name, "systemBindingDisabled")
                continue
            }
            try recordShortcut(key, modifiers: mods)
            try focus(1); try focus()
            let before = try fixture.ask("events")[0]
            for mod in mods { try gate.key(mod, down: true) }
            try press(key)
            let s = try visibleSession()
            try gate.key(mods[0], down: false)
            let chosen = try completed(s.samples)
            for mod in mods.dropFirst().reversed() { try gate.key(mod, down: false) }
            let exact = chosen.verified && focusedID() == s.selection
            let received = try fixture.ask("events")[0] - before
            try record(name, exact && received == 0 && read, ["systemBindingsRead":read ? 1 : 0,
                       "matchingEnabledSystemBindings":Double(matches.count), "fixtureKeyDowns": received, "exactFocus":exact ? 1 : 0])
        }

        report.phase = "functionSession"; try save()
        try recordShortcut(.f13, modifiers: [])
        try preferenceAction("close-button")
        try focus()
        try preferenceAction("exclude")
        try wait { try worker.ask("preferences-shortcut") == [Double(TestKey.f13.rawValue), 0] }
        try verifyEmptySession("functionEmptyExcluded")
        try preferenceAction("remove")
        try wait { try worker.ask("preferences-shortcut") == [Double(TestKey.f13.rawValue), 0] }
        try verifyPendingSession()
        let start = try functionSession(), visibleTyping = try fixture.ask("plain-space")
        try press(.space)
        try press(.f13)
        try wait { try state().selection != start.selection }
        try gate.key(.shift, down: true); try press(.f13); try gate.key(.shift, down: false)
        try wait { try state().selection == start.selection }
        try press(.tab)
        let moved = try visibleSession()
        try press(.enter)
        let chosen = try completed(start.samples)
        let exactFunction = focusedID() == moved.selection && chosen.verified
        let again = try functionSession()
        try press(.escape)
        let canceled = try completed(again.samples)
        let afterVisible = try fixture.ask("plain-space")
        try record("functionSession", exactFunction && canceled.canceled && focusedID() == moved.selection && visibleTyping == afterVisible,
                   ["revealMs":chosen.panel,"configuredDelayMs":140, "exactFocus":exactFunction ? 1 : 0,
                    "visibleSpaceDowns":afterVisible[0] - visibleTyping[0],"visibleSpaceUps":afterVisible[1] - visibleTyping[1]])

        let changing = try functionSession()
        _ = try openSettingsForInput()
        let focusCancel = try completed(changing.samples)
        try record("functionFocusChange", focusCancel.canceled && !focusCancel.requested && frontPID() == worker.pid)
        try preferenceAction("close-button")
        try focus()
        let outside = try functionSession()
        let recipient = CGWindowID(focusedID())
        guard let row = visibleRows().first(where: { $0[kCGWindowNumber as String] as? CGWindowID == recipient }),
              let bounds = row[kCGWindowBounds as String] as? NSDictionary, let rect = CGRect(dictionaryRepresentation: bounds),
              let point = [12.0,32.0,60.0].flatMap({ x in [0.2,0.5,0.8].map { CGPoint(x: rect.minX+x,y: rect.minY+rect.height*$0) } })
                .first(where: { topSurface(at: $0) == recipient }) else { throw TestIssue.panelUnavailable }
        let clicks = try fixture.ask("events")[4]
        try gate.pointer(point, click: true, panel: recipient); pointerMoved = true
        let ended = try completed(outside.samples)
        try wait { try fixture.ask("events")[4] > clicks }
        try record("functionOutsideClick", ended.canceled && !ended.requested && focusedID() == Int(recipient), ["fixtureReceivedClick":1])

        try checkPlacement()
        try recordShortcut(.tab, modifiers: [.option])
        try preferenceAction("close-button")
        try focus()
        try preferenceAction("scope-active")
    }

    private func verifyEmptySession(_ name: String) throws {
        report.phase = name; try save()
        let origin = focusedID(), baseline = try fixture.ask("plain-space")
        let before = try state().samples
        // First prove that an empty result cancels without any additional input.
        try press(.f13)
        let empty = try completed(before)
        try press(.space)
        try wait { try fixture.ask("plain-space") == baseline.map { $0 + 1 } }
        // Then post both presses back-to-back, across the asynchronous lookup.
        try press(.f13); try press(.space)
        let immediate = try completed(empty.samples)
        try wait { try fixture.ask("plain-space") == baseline.map { $0 + 2 } }
        let canceled = [empty, immediate].allSatisfy { $0.canceled && !$0.active && !$0.visible && !$0.requested && $0.panel < 0 }
        try record(name, canceled && focusedID() == origin, ["unpromptedCancel":empty.canceled ? 1 : 0,
                   "spaceDowns":2,"spaceUps":2,"focusUnchanged":focusedID() == origin ? 1 : 0])
    }

    private func verifyPendingSession() throws {
        report.phase = "functionPendingReturn"; try save()
        let previousFocus = focusedID(), previousSample = try state().samples
        guard try worker.ask("list-soon") == [1] else { throw TestIssue.missingSignal }
        try press(.f13); try press(.enter)
        let chosen = try completed(previousSample)
        try record("functionPendingReturn", chosen.verified && chosen.panel < 0 && focusedID() != previousFocus,
                   ["verifiedQuickChoice":chosen.verified ? 1 : 0])

        report.phase = "functionPendingTyping"; try save()
        let origin = focusedID(), baseline = try fixture.ask("plain-space"), before = try state().samples
        guard try worker.ask("list-late") == [1] else { throw TestIssue.missingSignal }
        try press(.f13); try press(.space)
        let typed = try completed(before)
        try wait { try fixture.ask("plain-space") == baseline.map { $0 + 1 } }
        let timings = try worker.ask("last-focus")
        let typedReadFinished = try worker.ask("listing-drained") == [1]
        let afterTyping = try state()
        try record("functionPendingTyping", typedReadFinished && !afterTyping.visible && !afterTyping.active && typed.canceled && !typed.active && !typed.requested && typed.panel < 0 &&
                   timings[3] < 0 && focusedID() == origin, ["spaceDowns":1,"spaceUps":1,"listingStillPending":timings[3] < 0 ? 1 : 0,"stayedClosedAfterListing":!afterTyping.visible && !afterTyping.active ? 1 : 0])

        report.phase = "functionListingTimeout"; try save()
        guard try worker.ask("list-stalled") == [1] else { throw TestIssue.missingSignal }
        try press(.f13)
        let expired = try completed(typed.samples)
        try press(.space)
        try wait { try fixture.ask("plain-space") == baseline.map { $0 + 2 } }
        let stalledReadFinished = try worker.ask("listing-drained") == [1]
        let afterTimeout = try state()
        try record("functionListingTimeout", stalledReadFinished && !afterTimeout.visible && !afterTimeout.active && expired.canceled && !expired.visible && !expired.active && !expired.requested &&
                   expired.panel < 0 && focusedID() == origin, ["spaceDowns":1,"spaceUps":1,"stayedClosedAfterListing":!afterTimeout.visible && !afterTimeout.active ? 1 : 0])
    }

    func verifySetupSelection() throws {
        let id = try worker.ask("preferences-setup-id").first ?? 0
        guard id > 0 else { throw TestIssue.missingSignal }
        try preferenceAction("scope-all")
        try focus()
        let held = try hold(), order = try worker.ask("preferences-order")
        guard order.contains(id) else { throw TestIssue.missingSignal }
        for _ in order {
            let previous = try state().selection
            if Double(previous) == id { break }
            try press(.tab); try wait { try state().selection != previous }
        }
        try end()
        let result = try completed(held.samples)
        try record("ownSetupWindow", result.verified && frontPID() == worker.pid && focusedID() == Int(id))
    }

    private func checkPlacement() throws {
        guard NSScreen.screens.count > 1, let originalPoint, let primary = NSScreen.screens.first else {
            try untested("functionEmptyDisplay", "secondDisplayUnavailable")
            try untested("panelPlacement", "secondDisplayUnavailable")
            try untested("mirroredPanels", "secondDisplayUnavailable")
            return
        }
        report.phase = "panelPlacement"; try save()
        try focus()
        let other = NSScreen.screens[1].visibleFrame
        let pointer = CGPoint(x: other.midX, y: primary.frame.maxY-other.midY)
        try gate.pointer(pointer, click: false); pointerMoved = true
        try wait { NSScreen.screens[1].frame.contains(NSEvent.mouseLocation) }
        let ids = try fixture.ask("ids")
        try preferenceAction("scope-active")
        try preferenceAction("place-active")
        let active = try functionSession(), activeDisplay = try worker.ask("panel-display").first
        let activeOrder = try worker.ask("preferences-order"), activeSurface = try worker.ask("panel-surface")
        try press(.escape); _ = try completed(active.samples)
        try preferenceAction("place-cursor")
        let cursor = try functionSession(), cursorDisplay = try worker.ask("panel-display").first
        let cursorOrder = try worker.ask("preferences-order"), cursorSurface = try worker.ask("panel-surface")
        try press(.escape); _ = try completed(cursor.samples)
        let reusedWindow = activeSurface.count == 1 && activeSurface == cursorSurface
        try record("panelPlacement", activeDisplay == 0 && cursorDisplay == 1 && reusedWindow &&
                   Set(activeOrder) == Set(ids.prefix(2)) && cursorOrder == Array(ids.suffix(1)),
                   ["activeCount":Double(activeOrder.count), "cursorCount":Double(cursorOrder.count), "reusedWindow":reusedWindow ? 1 : 0])
        guard try fixture.ask("render-display 0") == [1] else { throw TestIssue.fixtureUnavailable }
        try wait {
            let windows = WindowInventory.read(onlyOwner: fixture.pid).targets
            return windows.count == ids.count && windows.allSatisfy { $0.displayID == primary.displayNumber }
        }
        try verifyEmptySession("functionEmptyDisplay")
        guard try fixture.ask("second 2") == [1] else { throw TestIssue.fixtureUnavailable }
        try preferenceAction("scope-all")
        try preferenceAction("place-all")
        report.phase = "mirrorsOpen"; try save()
        guard try worker.ask("clear-pictures") == [1], try worker.ask("pictures-on") == [1] else { throw TestIssue.missingSignal }
        let mirrors = try functionSession()
        let copies = try worker.ask("preferences-mirrors"), count = NSScreen.screens.count
        guard copies.count == count * 3 else { throw TestIssue.panelUnavailable }
        try wait(4) { try worker.ask("preferences-mirror-pictures") == [Double(mirrors.windowCount * count)] }
        let metrics = try pictureMetrics()
        report.phase = "mirrorsKeyboard"; try save()
        try press(.tab)
        try wait { try state().selection != mirrors.selection }
        let moved = try state(), second = try worker.ask("preferences-mirrors")
        let p = try worker.ask("preferences-mirror-point")
        guard p.count == 4 else { throw TestIssue.panelUnavailable }
        let center = CGPoint(x:p[0], y:p[1])
        let from = CGEvent(source: nil)?.location
        let point = from == center ? CGPoint(x:center.x+3, y:center.y+3) : center
        report.phase = "mirrorsHover"
        report.diagnostics["mirrorPointOnPanel"] = topSurface(at: point) == CGWindowID(p[3]) ? 1 : 0
        try save()
        try gate.pointer(point, click:false)
        try wait {
            let selected = try state().selection
            let hasPoint = CGEvent(source:nil).map { hypot($0.location.x-point.x, $0.location.y-point.y) <= 1.5 } == true
            report.diagnostics["mirrorPointerReachedTile"] = hasPoint ? 1 : 0
            report.diagnostics["mirrorHoverKeptKeyboardSelection"] = selected == moved.selection ? 1 : 0
            return selected == Int(p[2])
        }
        let hovered = try worker.ask("preferences-mirrors")
        report.phase = "mirrorsClick"; try save()
        try gate.pointer(point, click:true, panel: CGWindowID(p[3]))
        let clicked = try completed(mirrors.samples)
        let synchronized = (0..<count).allSatisfy { i in
            copies[3*i+1] == Double(mirrors.selection) && second[3*i+1] == Double(moved.selection) && hovered[3*i+1] == p[2]
        }
        try record("mirroredPanels", Set((0..<count).map { copies[$0*3] }).count == count &&
                   metrics["requests"] == Double(mirrors.windowCount) && metrics["discoveries"] == 1 && synchronized && clicked.verified && focusedID() == Int(p[2]),
                   ["displayCount":Double(count),"sharedKeyboardAndHover":synchronized ? 1 : 0,"picturesRequested":metrics["requests"] ?? -1,"picturesAcrossPanels":Double(mirrors.windowCount * count)])
        _ = try worker.ask("pictures-off")
        try preferenceAction("place-active")
        try gate.pointer(originalPoint, click:false)
        try wait { CGEvent(source:nil)?.location == originalPoint }
        pointerMoved = false
        report.diagnostics["originalPointerRestored"] = 1
    }
}
#endif
