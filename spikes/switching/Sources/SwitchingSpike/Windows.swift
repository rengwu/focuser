import AppKit
import ApplicationServices
import PrivateWindowAPI
import SwitchingLogic

struct WindowKey: Hashable, Sendable {
    let pid: pid_t
    let id: CGWindowID
}
struct Target {
    let key: WindowKey
    let element: AXUIElement
    let app: NSRunningApplication
    let title: String
    let screen: NSScreen
}

func axValue(_ element: AXUIElement, _ attribute: String) -> CFTypeRef? {
    var value: CFTypeRef?
    guard AXUIElementCopyAttributeValue(element, attribute as CFString, &value) == .success else { return nil }
    return value
}

func appElement(_ pid: pid_t) -> AXUIElement {
    let app = AXUIElementCreateApplication(pid)
    AXUIElementSetMessagingTimeout(app, 0.08)
    return app
}

func axElement(_ parent: AXUIElement, _ key: String) -> AXUIElement? {
    guard let value = axValue(parent, key), CFGetTypeID(value) == AXUIElementGetTypeID() else { return nil }
    return (value as! AXUIElement)
}

func frontPID() -> pid_t? {
    let system = AXUIElementCreateSystemWide()
    AXUIElementSetMessagingTimeout(system, 0.08)
    guard let app = axElement(system, kAXFocusedApplicationAttribute) else { return nil }
    var pid: pid_t = 0
    return AXUIElementGetPid(app, &pid) == .success ? pid : nil
}

func focusedKey(_ pid: pid_t) -> WindowKey? {
    guard let element = axElement(appElement(pid), kAXFocusedWindowAttribute) else { return nil }
    let id = FSWindowID(element)
    return id == 0 ? nil : WindowKey(pid: pid, id: id)
}

@MainActor struct Desktops {
    private let topology: DesktopTopology
    init() {
        let records = FSCopyDisplaysAndSpaces() as? [[String: Any]] ?? []
        topology = DesktopTopology(records.map { record in
            let current = record["Current Space"] as? [String: Any]
            let id = (current?["ManagedSpaceID"] ?? current?["id64"]) as? NSNumber
            return ManagedDisplay(record["Display Identifier"] as? String ?? "", currentSpace: id?.uint64Value,
                                  currentType: current?["type"] as? Int)
        })
    }
    var diagnostics: [String: Int] {
        let records = topology.displays
        let active = Set(records.compactMap(\.currentSpace))
        return ["screens": NSScreen.screens.count, "appKitSeparateSpaces": NSScreen.screensHaveSeparateSpaces ? 1 : 0,
                "managedDisplayRecords": records.count, "distinctCurrentSpaces": active.count,
                "currentRegularDesktops": records.filter { $0.currentType == 0 }.count,
                "separateDespiteAppKit": !NSScreen.screensHaveSeparateSpaces && active.count > 1 ? 1 : 0]
    }
    func admission(_ id: CGWindowID, on screen: NSScreen?) -> DesktopAdmission {
        guard let screen, let number = screen.deviceDescription[.init("NSScreenNumber")] as? NSNumber,
              let uuid = CGDisplayCreateUUIDFromDisplayID(number.uint32Value)?.takeRetainedValue() else { return .unknownDisplay }
        let spaces = FSCopyWindowSpaces(id) as? [NSNumber]
        return topology.admission(on: CFUUIDCreateString(nil, uuid) as String, primary: number.uint32Value == CGMainDisplayID(),
                                  memberships: spaces?.map(\.uint64Value))
    }
}

@MainActor struct WindowInventory {
    var targets: [Target] = []
    var auditRows: [(key: WindowKey, label: String, reason: String)] = []
    var front: pid_t?
    var focused: WindowKey?
    var screen: NSScreen?

    static func display(for bounds: CGRect?) -> NSScreen? {
        if let bounds {
            let intersections = NSScreen.screens.compactMap { screen -> (NSScreen, CGFloat)? in
                guard let number = screen.deviceDescription[.init("NSScreenNumber")] as? NSNumber else { return nil }
                let r = CGDisplayBounds(number.uint32Value).intersection(bounds)
                guard !r.isNull, !r.isEmpty else { return nil }
                return (screen, r.width * r.height)
            }
            if let best = intersections.max(by: { $0.1 < $1.1 }) { return best.0 }
        }
        return nil
    }

    static func read(audit: Bool = false, onlyOwner: pid_t? = nil) -> WindowInventory {
        let trusted = AXIsProcessTrusted()
        let pid = trusted ? frontPID() : nil
        let current = pid.flatMap(focusedKey)
        let options: CGWindowListOption = audit ? [.excludeDesktopElements] : [.optionOnScreenOnly, .excludeDesktopElements]
        let rows = CGWindowListCopyWindowInfo(options, kCGNullWindowID) as? [[String: Any]] ?? []
        let desktops = Desktops()
        var result = WindowInventory()
        result.front = pid
        result.focused = current
        var focusedBounds: CGRect?
        var byOwner: [pid_t: [CGWindowID: [AXUIElement]]] = [:]
        for row in rows {
            guard let owner = (row[kCGWindowOwnerPID as String] as? NSNumber)?.int32Value,
                  onlyOwner == nil || onlyOwner == owner,
                  let id = (row[kCGWindowNumber as String] as? NSNumber)?.uint32Value,
                  let rawBounds = row[kCGWindowBounds as String] as? NSDictionary,
                  let bounds = CGRect(dictionaryRepresentation: rawBounds) else { continue }
            let key = WindowKey(pid: owner, id: id)
            if current == key { focusedBounds = bounds }
            let app = NSRunningApplication(processIdentifier: owner)
            var title = row[kCGWindowName as String] as? String ?? ""
            var reason = ""
            if owner == getpid() { reason = "Switcher window" }
            else if row[kCGWindowLayer as String] as? Int != 0 { reason = "Other layer" }
            else if app?.isTerminated != false { reason = "Owner unavailable" }
            else if app?.isHidden == true { reason = "Hidden owner" }
            else if row[kCGWindowIsOnscreen as String] as? Bool != true { reason = "Off screen (includes minimized and other desktops)" }
            else if bounds.isEmpty || (row[kCGWindowAlpha as String] as? Double ?? 0) <= 0 { reason = "Empty or transparent" }
            else if !trusted { reason = "Accessibility unavailable" }
            else if let app, let screen = display(for: bounds) {
                let desktop = desktops.admission(id, on: screen)
                if desktop != .included { reason = desktop.rawValue }
                else {
                    if byOwner[owner] == nil {
                        let windows = axValue(appElement(owner), kAXWindowsAttribute) as? [AXUIElement] ?? []
                        byOwner[owner] = Dictionary(grouping: windows, by: FSWindowID)
                    }
                    let matches = byOwner[owner]?[id] ?? []
                    if matches.count == 1, id != 0 {
                        let element = matches[0]
                        AXUIElementSetMessagingTimeout(element, 0.08)
                        reason = exclusion(element)
                        if reason.isEmpty {
                            title = axValue(element, kAXTitleAttribute) as? String ?? title
                            result.targets.append(Target(key: key, element: element, app: app, title: title, screen: screen))
                        }
                    } else {
                        reason = matches.isEmpty ? "No exact AX ID" : "Ambiguous AX ID"
                    }
                }
            } else { reason = "No display intersects window bounds" }
            if audit {
                let label = [app?.localizedName, title].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " — ")
                result.auditRows.append((key, label, reason))
            }
        }
        result.screen = display(for: focusedBounds) ?? NSScreen.screens.first { $0.frame.contains(NSEvent.mouseLocation) } ?? NSScreen.screens.first
        return result
    }

    func scopedTargets(thisDisplay: Bool) -> [Target] {
        thisDisplay ? targets.filter { $0.screen == screen } : targets
    }

    private static func exclusion(_ element: AXUIElement) -> String {
        let names = [kAXRoleAttribute, kAXSubroleAttribute, kAXMinimizedAttribute, "AXFullScreen"] as CFArray
        var result: CFArray?
        guard AXUIElementCopyMultipleAttributeValues(element, names, [], &result) == .success,
              let values = result as? [Any], values.count == 4 else { return "AX attributes unavailable" }
        guard values[0] as? String == kAXWindowRole, values[1] as? String == kAXStandardWindowSubrole else {
            return "Other AX role or subrole"
        }
        guard let minimized = values[2] as? Bool else { return "Unknown minimized state" }
        if minimized { return "Minimized" }
        return values[3] as? Bool == true ? "Fullscreen" : ""
    }

    static func validate(_ target: Target) -> Bool {
        var pid: pid_t = 0
        guard AXIsProcessTrusted(), !target.app.isTerminated, !target.app.isHidden,
              AXUIElementGetPid(target.element, &pid) == .success, pid == target.key.pid,
              FSWindowID(target.element) == target.key.id, exclusion(target.element).isEmpty else { return false }
        let rows = CGWindowListCopyWindowInfo([.optionIncludingWindow], target.key.id) as? [[String: Any]]
        guard let row = rows?.first, row[kCGWindowNumber as String] as? UInt32 == target.key.id,
              row[kCGWindowOwnerPID as String] as? Int32 == pid, row[kCGWindowIsOnscreen as String] as? Bool == true,
              row[kCGWindowLayer as String] as? Int == 0, (row[kCGWindowAlpha as String] as? Double ?? 0) > 0,
              let raw = row[kCGWindowBounds as String] as? NSDictionary, let bounds = CGRect(dictionaryRepresentation: raw),
              Desktops().admission(target.key.id, on: display(for: bounds)) == .included else { return false }
        return true
    }

    static func requestFocus(_ target: Target, makeKey: Bool) -> Bool {
        guard validate(target), FSFrontWindow(target.key.pid, target.key.id, makeKey) else { return false }
        _ = AXUIElementPerformAction(target.element, kAXRaiseAction as CFString)
        var writable = DarwinBoolean(false)
        if AXUIElementIsAttributeSettable(target.element, kAXMainAttribute as CFString, &writable) == .success, writable.boolValue {
            _ = AXUIElementSetAttributeValue(target.element, kAXMainAttribute as CFString, kCFBooleanTrue)
        }
        return true
    }
}

@MainActor final class FocusTracker {
    var onFocus: ((WindowKey) -> Void)?
    private var observer: AXObserver?
    private var observedPID: pid_t?
    private var notification: NSObjectProtocol?

    func start() {
        if notification == nil {
            notification = NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didActivateApplicationNotification,
                object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.sync() }
            }
        }
        sync()
    }

    func sync() {
        let front = AXIsProcessTrusted() ? frontPID() : nil
        if front != observedPID || observer == nil {
            if let observer { CFRunLoopRemoveSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(observer), .commonModes) }
            observer = nil
            observedPID = front
            if let front {
                var new: AXObserver?
                let callback: AXObserverCallback = { _, _, _, context in
                    guard let context else { return }
                    MainActor.assumeIsolated {
                        let tracker = Unmanaged<FocusTracker>.fromOpaque(context).takeUnretainedValue()
                        tracker.readFocus()
                    }
                }
                if AXObserverCreate(front, callback, &new) == .success, let new,
                   AXObserverAddNotification(new, appElement(front), kAXFocusedWindowChangedNotification as CFString,
                     Unmanaged.passUnretained(self).toOpaque()) == .success {
                    observer = new
                    CFRunLoopAddSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(new), .commonModes)
                }
            }
        }
        readFocus()
    }

    private func readFocus() {
        guard let observedPID, observedPID == frontPID(), let key = focusedKey(observedPID) else { return }
        onFocus?(key)
    }
}
