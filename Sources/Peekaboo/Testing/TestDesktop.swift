#if PEEKABOO_TESTING
import AppKit
import PrivateWindowAPI

func visibleRows() -> [[String: Any]] {
    CGWindowListCopyWindowInfo([.optionOnScreenOnly,.excludeDesktopElements], 0) as? [[String: Any]] ?? []
}
struct SurfaceShape: Hashable {
    let layer: Int
    let width: Int
    let height: Int
}
@MainActor func surfaces(_ bundle: String) -> Set<SurfaceShape> {
    guard let pid = NSRunningApplication.runningApplications(withBundleIdentifier: bundle).first?.processIdentifier else { return [] }
    return Set(visibleRows().compactMap { row in
        guard row[kCGWindowOwnerPID as String] as? pid_t == pid, let layer = row[kCGWindowLayer as String] as? Int, layer > 0,
              let bounds = row[kCGWindowBounds as String] as? NSDictionary, let r = CGRect(dictionaryRepresentation: bounds),
              !r.isEmpty else { return nil }
        return SurfaceShape(layer: layer, width: Int(r.width), height: Int(r.height))
    })
}

struct DesktopCards {
    var overview = false
    var group = false
    var complete = true
    var overviewChildren = 0
    var displays = 0
    var buttons = 0
    var groups = 0
    var lists = 0
    var others = 0
    var cards = 0
    var keys = Set<WindowKey>()
    var counts: [String: Double] {
        ["overview": overview ? 1 : 0, "windowGroup": group ? 1 : 0, "buttons": Double(buttons),
         "groups": Double(groups), "lists": Double(lists), "otherRoles": Double(others),
         "overviewChildren": Double(overviewChildren), "displayGroups": Double(displays),
         "cards": Double(cards), "identified": Double(keys.count)]
    }
}

@MainActor func dockCards(_ check: () throws -> Void) throws -> DesktopCards {
    var result = DesktopCards()
    guard let dock = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.dock").first else { return result }
    let root = appElement(dock.processIdentifier)
    var stack = [(root, false, 0)]
    var visited = Set<AXUIElement>()
    let rows = CGWindowListCopyWindowInfo([.excludeDesktopElements], 0) as? [[String: Any]] ?? []
    func key(_ id: CGWindowID) -> WindowKey? {
        guard id != 0, let row = rows.first(where: { $0[kCGWindowNumber as String] as? CGWindowID == id }),
              let pid = row[kCGWindowOwnerPID as String] as? pid_t, pid != dock.processIdentifier else { return nil }
        return WindowKey(pid: pid, id: id)
    }
    while let (el, inGroup, depth) = stack.popLast() {
        try check()
        guard visited.count < 1500, depth < 24 else { result.complete = false; break }
        guard visited.insert(el).inserted else { continue }
        let identifier = axValue(el, kAXIdentifierAttribute) as? String ?? ""
        if identifier == "mc" || identifier.hasPrefix("mc.") { result.overview = true }
        let group = identifier == "mc.windows" || identifier == "mc.windows.list"
        result.group = result.group || group
        let role = axValue(el, kAXRoleAttribute) as? String
        switch role {
        case kAXButtonRole: result.buttons += 1
        case kAXGroupRole: result.groups += 1
        case kAXListRole: result.lists += 1
        default: result.others += 1
        }
        var children = axValue(el, kAXChildrenAttribute) as? [AXUIElement] ?? []
        if depth == 0 { children += axValue(el, kAXWindowsAttribute) as? [AXUIElement] ?? [] }
        if children.isEmpty && (role == kAXGroupRole || role == kAXListRole) {
            children = axValue(el, kAXVisibleChildrenAttribute) as? [AXUIElement] ?? []
            if children.isEmpty { children = axValue(el, kAXContentsAttribute) as? [AXUIElement] ?? [] }
        }
        if identifier == "mc" { result.overviewChildren += children.count }
        if identifier == "mc.display" { result.displays += 1 }
        if inGroup && (role == kAXButtonRole || role == kAXWindowRole || children.isEmpty) {
            result.cards += 1
            let represented = axElement(el, "AXRepresentedWindow") ?? axElement(el, kAXWindowAttribute)
            let numeric = (axValue(el, "AXWindowNumber") as? NSNumber)?.uint32Value
            let id = numeric ?? represented.map(FSWindowID) ?? (role == kAXWindowRole ? FSWindowID(el) : 0)
            if let exact = key(id) { result.keys.insert(exact) } else { result.complete = false }
        } else {
            for child in children { stack.append((child, group || inGroup, depth + 1)) }
        }
    }
    return result
}

func toggleMissionControl() throws {
    let p = Process()
    p.executableURL = URL(fileURLWithPath: "/usr/bin/open")
    p.arguments = ["-g", "-a", "/System/Applications/Mission Control.app"]
    try p.run()
    p.waitUntilExit()
    guard p.terminationStatus == 0 else { throw TestIssue.missingSignal }
}

func tapEnabled(_ pid: pid_t, event: CGEventType = .keyDown) -> Bool? {
    var taps = [CGEventTapInformation](repeating: .init(), count: 128)
    var count: UInt32 = 0
    guard CGGetEventTapList(128, &taps, &count) == .success, count <= 128 else { return nil }
    return taps.prefix(Int(count)).first {
        $0.tappingProcess == pid && $0.options == .defaultTap && $0.eventsOfInterest & (1 << event.rawValue) != 0
    }?.enabled
}

// Sampling on the driver main thread would miss transitions during the held Dock probe.
final class FreezeTapMonitor: @unchecked Sendable {
    struct Reading {
        var readable = 0
        var disabledAt: UInt64?
        var enabledAgainAt: UInt64?
    }
    private let lock = NSLock()
    private var reading = Reading()
    private var resumed = false
    private var stopped = false
    init(_ pid: pid_t) {
        Thread.detachNewThread { [self] in
            while !lock.withLock({ stopped }) {
                if let enabled = tapEnabled(pid) {
                    let time = now()
                    lock.withLock {
                        reading.readable += 1
                        if !resumed && !enabled && reading.disabledAt == nil { reading.disabledAt = time }
                        if resumed && enabled && reading.enabledAgainAt == nil { reading.enabledAgainAt = time }
                    }
                }
                Thread.sleep(forTimeInterval: 0.01)
            }
        }
    }
    func didResume() { lock.withLock { resumed = true } }
    func stop() { lock.withLock { stopped = true } }
    var current: Reading { lock.withLock { reading } }
}

#endif
