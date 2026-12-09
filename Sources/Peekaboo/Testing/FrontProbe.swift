#if PEEKABOO_TESTING
import AppKit
import PrivateWindowAPI

/// Activation-only diagnostic. The report contains observations, never window or process identities.
@MainActor func probeFrontApplications(_ id: UUID) -> Int32 {
    let workspace = NSWorkspace.shared
    guard AXIsProcessTrusted(), let original = workspace.frontmostApplication else { return 2 }
    let running = workspace.runningApplications
    let browser = running.first { $0.localizedName == "Helium" }
    let electron = running.first { $0.bundleIdentifier == "com.microsoft.VSCode" }
        ?? running.first { $0.bundleIdentifier == "com.hnc.Discord" }
    func settled(_ app: NSRunningApplication) -> Bool {
        let start = now()
        repeat {
            RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.04))
            if workspace.frontmostApplication?.processIdentifier == app.processIdentifier { return true }
        } while elapsed(start) < 2000
        return false
    }
    var results: [String: [String: Int]] = [:]
    var lastActivated: pid_t?
    for (kind, target) in [("baseline",Optional(original)),("chromium",browser),("electron",electron)] {
        guard let app = target else { results[kind] = ["available":0]; continue }
        if kind != "baseline" {
            if let lastActivated, workspace.frontmostApplication?.processIdentifier != lastActivated { break }
            _ = app.activate()
        }
        let active = settled(app)
        guard active else { results[kind] = ["available":1,"workspaceMatched":0]; break }
        lastActivated = app.processIdentifier
        let system = AXUIElementCreateSystemWide()
        AXUIElementSetMessagingTimeout(system, 0.08)
        var evidence: [String: Int] = ["available":1,"workspaceMatched":1]
        for i in 0..<3 {
            RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.18))
            guard workspace.frontmostApplication?.processIdentifier == app.processIdentifier else { break }
            var value: CFTypeRef?
            let systemStatus = AXUIElementCopyAttributeValue(system,kAXFocusedApplicationAttribute as CFString,&value)
            var reported: pid_t = 0
            if let value, CFGetTypeID(value) == AXUIElementGetTypeID() { _ = AXUIElementGetPid(value as! AXUIElement,&reported) }
            let appRoot = appElement(app.processIdentifier)
            var window: CFTypeRef?
            let focusStatus = AXUIElementCopyAttributeValue(appRoot,kAXFocusedWindowAttribute as CFString,&window)
            evidence["sample\(i)SystemStatus"] = Int(systemStatus.rawValue)
            evidence["sample\(i)SystemMatches"] = reported == app.processIdentifier ? 1 : 0
            let exact = focusedKey(app.processIdentifier)
            let inventory = WindowInventory.read()
            evidence["sample\(i)ProductExact"] = exact != nil && frontPID() == app.processIdentifier &&
                inventory.focused == exact && inventory.targets.contains(where: { $0.key == exact }) ? 1 : 0
            evidence["sample\(i)WindowStatus"] = Int(focusStatus.rawValue)
            evidence["sample\(i)WindowExact"] = window.map { CFGetTypeID($0) == AXUIElementGetTypeID() && FSWindowID($0 as! AXUIElement) > 0 } == true ? 1 : 0
        }
        results[kind] = evidence
    }
    if workspace.frontmostApplication?.processIdentifier == lastActivated { _ = original.activate() }
    results["restoration"] = ["originalAppFront": settled(original) ? 1 : 0]
    let dir = Bundle.main.bundleURL.deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("local/m2")
    do {
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try JSONSerialization.data(withJSONObject: results, options: [.prettyPrinted,.sortedKeys])
            .write(to: dir.appendingPathComponent("front-\(id.uuidString).json"), options: .atomic)
        return 0
    } catch { return 1 }
}
#endif
