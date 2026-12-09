#if PEEKABOO_TESTING
import AppKit
import PeekabooCore

extension SelfTest {
    private struct StackedWindow {
        let index, layer: Int
        let bounds: CGRect
        var levelMatches: Bool { layer == NSWindow.Level.modalPanel.rawValue + 1 }
    }
    private func stackedWindow(_ key: WindowKey, in rows: [[String: Any]]) -> StackedWindow? {
        guard let index = rows.firstIndex(where: { row in
            row[kCGWindowNumber as String] as? CGWindowID == key.id && row[kCGWindowOwnerPID as String] as? pid_t == key.pid
        }), let layer = rows[index][kCGWindowLayer as String] as? Int,
            let raw = rows[index][kCGWindowBounds as String] as? NSDictionary,
            let bounds = CGRect(dictionaryRepresentation: raw) else { return nil }
        return StackedWindow(index: index, layer: layer, bounds: bounds)
    }
    private func visiblePanel() throws -> (WindowKey, NSScreen) {
        let display = try worker.ask("panel-display")
        guard display.count == 4, NSScreen.screens.indices.contains(Int(display[0])),
              let number = try worker.ask("panel-surface").first else { throw TestIssue.panelUnavailable }
        return (WindowKey(pid: worker.pid, id: CGWindowID(number)), NSScreen.screens[Int(display[0])])
    }
    private func insideVisibleFrame(_ panel: StackedWindow, _ screen: NSScreen) -> Bool {
        guard let primary = NSScreen.screens.first else { return false }
        let r = panel.bounds
        return screen.visibleFrame.contains(CGRect(x: r.minX, y: primary.frame.maxY - r.maxY, width: r.width, height: r.height))
    }
    func panelLevelChecks() throws {
        for name in ["panelLevel","fullscreenPanel"] { report.cases[name] = Outcome("Untested", "pending") }
        try untested("pictureInPictureLevel","noLivePictureInPictureFixture")
        let enabled = try worker.ask("picture-setting")
        _ = try worker.ask("pictures-off")
        defer { if enabled == [1] { _ = try? worker.ask("pictures-on") } }
        _ = try prepareRenderFixtures()
        let pair = try fixture.ask("stack-fixtures")
        guard pair.count == 2 else { throw TestIssue.fixtureUnavailable }
        defer { _ = try? fixture.ask("close-stack-fixtures") }
        try wait { frontPID() == fixture.pid && focusedID() == Int(pair[1]) }
        let session = try hold()
        let (key, screen) = try visiblePanel()
        let paletteKey = WindowKey(pid: fixture.pid, id: CGWindowID(pair[0]))
        let alertKey = WindowKey(pid: fixture.pid, id: CGWindowID(pair[1]))
        report.phase = "panelAbovePaletteAndAlert"; try save()
        try wait {
            let rows = visibleRows()
            let available = [key, paletteKey, alertKey].map { stackedWindow($0, in: rows) != nil }
            for (i, title) in ["panelOnScreen","paletteOnScreen","alertOnScreen"].enumerated() {
                report.diagnostics[title] = available[i] ? 1 : 0
            }
            return available.allSatisfy { $0 }
        }
        let rows = visibleRows()
        guard let panel = stackedWindow(key, in: rows), let palette = stackedWindow(paletteKey, in: rows),
              let alert = stackedWindow(alertKey, in: rows) else { throw TestIssue.missingSignal }
        let abovePalette = panel.index < palette.index, aboveAlert = panel.index < alert.index
        let overlapsPalette = panel.bounds.intersects(palette.bounds), overlapsAlert = panel.bounds.intersects(alert.bounds)
        let above = abovePalette && aboveAlert && overlapsPalette && overlapsAlert
        let within = insideVisibleFrame(panel, screen)
        let menu = Int(CGWindowLevelForKey(.mainMenuWindow)), dock = Int(CGWindowLevelForKey(.dockWindow))
        let popup = Int(CGWindowLevelForKey(.popUpMenuWindow))
        let displayFrame = screen.displayNumber.map(CGDisplayBounds) ?? .zero
        let menuIndex = rows.firstIndex { row in
            guard row[kCGWindowLayer as String] as? Int == menu,
                  let raw = row[kCGWindowBounds as String] as? NSDictionary,
                  let bounds = CGRect(dictionaryRepresentation: raw) else { return false }
            return bounds.minY == displayFrame.minY && bounds.width >= 0.8 * displayFrame.width &&
                displayFrame.contains(bounds) && bounds.height <= 60 && bounds.height > 0
        }
        let menuAbove = menuIndex.map { $0 < panel.index }
        try dismiss(session)
        try record("panelLevel", above && within && panel.levelMatches && palette.layer == NSWindow.Level.floating.rawValue &&
                   alert.layer == NSWindow.Level.modalPanel.rawValue && panel.layer < min(menu, dock, popup) && menuAbove != false,
                   ["panelLayer": Double(panel.layer), "paletteLayer": Double(palette.layer), "alertLayer": Double(alert.layer),
                    "abovePalette": abovePalette ? 1 : 0, "overlapsPalette": overlapsPalette ? 1 : 0,
                    "aboveAlert": aboveAlert ? 1 : 0, "overlapsAlert": overlapsAlert ? 1 : 0, "insideVisibleFrame": within ? 1 : 0,
                    "menuBarLevel": Double(menu), "menuBarObservedAbove": menuAbove.map { $0 ? 1 : 0 } ?? -1,
                    "dockLevel": Double(dock), "popupLevel": Double(popup)])
        _ = try fixture.ask("close-stack-fixtures")
        try focus(0, requireAll: true)
        try fullscreenPanel()
    }
    private func fullscreenPanel() throws {
        // An eligible regular window on the other display provides a switch
        // target while the origin is on the fullscreen Space.
        guard NSScreen.screens.count > 1 else { try untested("fullscreenPanel","secondDisplayNeededForRegularTarget"); return }
        guard try fixture.ask("render-display 0") == [1], try fixture.ask("second 1") == [1] else { throw TestIssue.fixtureUnavailable }
        try focus(1, requireAll: true)
        let id = try fixture.ask("ids")[1]
        report.phase = "panelOnFullscreenSpace"; try save()
        _ = try fixture.ask("fullscreen 1")
        defer {
            if (try? fixture.ask("is-fullscreen 1")) == [1] { _ = try? fixture.ask("fullscreen 1") }
        }
        try wait(5) { try fixture.ask("settled-fullscreen 1") == [1] && frontPID() == fixture.pid && focusedID() == Int(id) }
        let session = try hold()
        let (key, screen) = try visiblePanel()
        let fullKey = WindowKey(pid: fixture.pid, id: CGWindowID(id))
        try wait {
            let rows = visibleRows()
            return stackedWindow(key, in: rows) != nil && stackedWindow(fullKey, in: rows) != nil
        }
        let rows = visibleRows()
        guard let top = stackedWindow(key, in: rows),
              let full = stackedWindow(fullKey, in: rows) else { throw TestIssue.missingSignal }
        let desktops = Desktops()
        let display = desktops.display(for: full.bounds)
        let onFullscreen = desktops.membership(CGWindowID(id), on: display) == .nonDesktop
        let above = display == screen.displayNumber && full.bounds.contains(top.bounds) && top.index < full.index
        let within = insideVisibleFrame(top, screen)
        try dismiss(session)
        try record("fullscreenPanel", top.levelMatches && above && within && onFullscreen,
                   ["panelLayer": Double(top.layer), "aboveFullscreenOnSameDisplay": above ? 1 : 0,
                    "fullscreenSpaceActive": onFullscreen ? 1 : 0, "insideVisibleFrame": within ? 1 : 0])
        _ = try fixture.ask("fullscreen 1")
        try wait(5) { try fixture.ask("settled-fullscreen 1") == [0] }
        try focus(0)
    }
}
#endif
