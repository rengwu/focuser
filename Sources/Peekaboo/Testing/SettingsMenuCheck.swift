#if PEEKABOO_TESTING
import AppKit

extension SelfTest {
    // Only inspect the registered worker's extra menu bar. The app menu has
    // an identically titled command and is not evidence of a status-item press.
    func pressSettingsMenu() throws {
        let app = appElement(worker.pid)
        func children(_ element: AXUIElement) -> [AXUIElement] { axValue(element, kAXChildrenAttribute) as? [AXUIElement] ?? [] }
        var button: AXUIElement?
        try wait {
            guard let bar = axElement(app, kAXExtrasMenuBarAttribute) else { return false }
            let items = children(bar).filter { axValue($0, kAXRoleAttribute) as? String == kAXMenuBarItemRole }
            report.diagnostics["workerStatusItems"] = Double(items.count)
            button = items.first { axValue($0, kAXDescriptionAttribute) as? String == "Peekaboo" }
                ?? (items.count == 1 ? items[0] : nil)
            return button != nil
        }
        guard let button else { throw TestIssue.missingSignal }
        report.phase = "pressStatusItem"; try save()
        try gate.check()
        let opened = AXUIElementPerformAction(button, kAXPressAction as CFString)
        report.diagnostics["statusPressResult"] = Double(opened.rawValue)
        var menu: AXUIElement?, settings: AXUIElement?
        defer { if let menu { _ = AXUIElementPerformAction(menu, kAXCancelAction as CFString) } }
        try wait {
            menu = children(button).first { axValue($0, kAXRoleAttribute) as? String == kAXMenuRole }
            guard let menu else { return false }
            settings = children(menu).first { axValue($0, kAXRoleAttribute) as? String == kAXMenuItemRole &&
                axValue($0, kAXTitleAttribute) as? String == "Settings…" }
            return settings != nil
        }
        guard let settings else { throw TestIssue.missingSignal }
        report.phase = "pressSettingsItem"; try save()
        try gate.check()
        let result = AXUIElementPerformAction(settings, kAXPressAction as CFString)
        report.diagnostics["settingsPressResult"] = Double(result.rawValue)
        guard result == .success || result == .cannotComplete else { throw TestIssue.missingSignal }
        menu = nil
    }
}
#endif
