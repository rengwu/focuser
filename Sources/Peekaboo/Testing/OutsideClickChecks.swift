#if PEEKABOO_TESTING
import AppKit

extension SelfTest {
    /// Pick exposed content on a different fixture window, including its narrow
    /// exposed strip when windows overlap. The input guard rechecks the recipient.
    private func outsideFixturePoint() throws -> (CGPoint, CGWindowID) {
        let original = focusedID()
        for id in ids where id != original {
            guard let row = visibleRows().first(where: { $0[kCGWindowNumber as String] as? Int == id }),
                  let bounds = row[kCGWindowBounds as String] as? NSDictionary,
                  let rect = CGRect(dictionaryRepresentation: bounds) else { continue }
            for x in [0.95, 0.05, 0.5] {
                for y in [0.5, 0.75, 0.25] {
                    let p = CGPoint(x: rect.minX + x * rect.width, y: rect.minY + y * rect.height)
                    if topSurface(at: p) == CGWindowID(id) { return (p, CGWindowID(id)) }
                }
            }
        }
        throw TestIssue.panelUnavailable
    }

    func verifyOutsideClick(_ open: SwitchState, name: String, releaseModifier: Bool) throws {
        report.phase = name; try save()
        let original = focusedID()
        let (point, recipient) = try outsideFixturePoint()
        let before = try fixture.ask("events")
        let enabled = tapEnabled(worker.pid, event: .leftMouseDown) == true
        try gate.pointer(point, click: true, panel: recipient)
        pointerMoved = true
        if releaseModifier { try end() }
        let result = try completed(open.samples)
        report.diagnostics[name + "Canceled"] = result.canceled ? 1 : 0
        report.diagnostics[name + "TapAtDown"] = enabled ? 1 : 0
        report.diagnostics[name + "TapAfterUp"] = tapEnabled(worker.pid, event: .leftMouseDown) == true ? 1 : 0
        try save()
        try wait { try !state().visible && tapEnabled(worker.pid, event: .leftMouseDown) == false }
        try pause(0.1)
        let after = try fixture.ask("events")
        let down = after[4] - before[4], up = after[5] - before[5]
        try record(name, enabled && result.canceled && !result.requested && !result.active &&
                   focusedID() == original && down == 0 && up == 0,
                   ["fixtureDowns": down, "fixtureUps": up, "originalFocus": focusedID() == original ? 1 : 0])
    }

    func outsideClickChecks() throws {
        try fixtureCount(2)
        _ = try worker.ask("pictures-off")
        try focus(1); try focus(0)
        let original = focusedID()
        let (point, recipient) = try outsideFixturePoint()
        let before = try fixture.ask("events")
        guard tapEnabled(worker.pid, event: .leftMouseDown) == false else { throw TestIssue.preflight }
        try gate.pointer(point, click: true, panel: recipient)
        pointerMoved = true
        try wait { try fixture.ask("events")[5] > before[5] && focusedID() == Int(recipient) }
        let after = try fixture.ask("events")
        try record("idleClick", after[4] - before[4] == 1 && after[5] - before[5] == 1)
        try focus(0)
        try pause(0.15)
        report.phase = "heldReveal"; try save()
        let held: SwitchState
        do { held = try hold() }
        catch {
            let observed = try state()
            report.diagnostics["keyboardEnabled"] = tapEnabled(worker.pid) == true ? 1 : 0
            report.diagnostics["heldActive"] = observed.active ? 1 : 0
            report.diagnostics["heldVisible"] = observed.visible ? 1 : 0
            report.diagnostics["heldSamples"] = Double(observed.samples)
            report.diagnostics["heldCanceled"] = observed.canceled ? 1 : 0
            report.diagnostics["keyReceipts"] = Double(observed.inputReceipts)
            report.diagnostics["inventoryWindows"] = Double(observed.windowCount)
            report.diagnostics["watchdogs"] = try worker.ask("watchdogs")[0]
            try save()
            throw error
        }
        try verifyOutsideClick(held, name: "heldOutsideClick", releaseModifier: true)

        guard try worker.ask("preferences-keep-open-on") == [1] else { throw TestIssue.missingSignal }
        try wait { try worker.ask("preferences-keep-open-ready") == [1] }
        report.phase = "latchedReveal"; try save()
        let latched = try hold()
        try end()
        try verifyOutsideClick(latched, name: "latchedOutsideClick", releaseModifier: false)

        try focus(1)
        report.phase = "insideTileClick"; try save()
        let inside = try hold()
        try end()
        let initialTile = try worker.ask("point")
        guard initialTile.count == 4 else { throw TestIssue.panelUnavailable }
        if initialTile[2] != Double(original) {
            try press(.tab)
            try wait { try state().selection != inside.selection }
        }
        let tile = try worker.ask("point")
        guard tile.count == 4, Int(tile[2]) == original else { throw TestIssue.panelUnavailable }
        try gate.pointer(CGPoint(x: tile[0], y: tile[1]), click: true, panel: CGWindowID(tile[3]))
        let choice = try completed(inside.samples)
        try record("insideTileClick", choice.verified && focusedID() == original)

        _ = try worker.ask("preferences-keep-open-off")
        try wait { try worker.ask("preferences-keep-open-disabled") == [1] }
        _ = try worker.ask("measure-f13")
        try wait { try worker.ask("measure-f13-ready") == [1] }
        try press(.f13)
        try wait { try state().visible }
        try verifyOutsideClick(state(), name: "functionOutsideClick", releaseModifier: false)
    }
}
#endif
