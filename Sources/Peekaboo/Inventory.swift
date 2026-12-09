@preconcurrency import AppKit
import PeekabooCore
import PrivateWindowAPI

struct WindowKey: Hashable, Sendable {
    let pid: pid_t
    let id: CGWindowID

    init(pid: pid_t, id: CGWindowID) {
        self.pid = pid
        self.id = id
    }

    init?(_ row: NSDictionary) {
        guard let pid = row[kCGWindowOwnerPID as String] as? pid_t,
              let id = row[kCGWindowNumber as String] as? CGWindowID else { return nil }
        self.init(pid: pid, id: id)
    }

    /// The on-screen query guarantees stacking order. The full query establishes existence only.
    static func quartzStack(onScreenOnly: Bool) -> [WindowKey]? {
        let options: CGWindowListOption = onScreenOnly ? [.optionOnScreenOnly, .excludeDesktopElements] : .optionAll
        guard let rows = CGWindowListCopyWindowInfo(options, 0) as? [NSDictionary] else { return nil }
        return rows.compactMap { row in
            if onScreenOnly && row[kCGWindowLayer as String] as? Int != 0 { return nil }
            return WindowKey(row)
        }
    }
}

struct Target: @unchecked Sendable {
    let key: WindowKey
    let element: AXUIElement?
    let app: NSRunningApplication
    let title: String
    let displayID: CGDirectDisplayID
    let size: CGSize
}

struct DisplayMap: Sendable {
    let displays: [(id: CGDirectDisplayID, uuid: String, bounds: CGRect)]
    init() {
        var count: UInt32 = 0
        _ = CGGetActiveDisplayList(0, nil, &count)
        var ids = [CGDirectDisplayID](repeating: 0, count: Int(count))
        _ = CGGetActiveDisplayList(count, &ids, &count)
        displays = ids.prefix(Int(count)).compactMap { id in
            guard let uuid = CGDisplayCreateUUIDFromDisplayID(id)?.takeRetainedValue() else { return nil }
            return (id, CFUUIDCreateString(nil, uuid) as String, CGDisplayBounds(id))
        }
    }
}

struct Desktops: Sendable {
    let topology: DesktopTopology
    private let map: DisplayMap
    init(_ map: DisplayMap = DisplayMap()) {
        self.map = map
        let records = FSCopyDisplaysAndSpaces() as? [NSDictionary] ?? []
        topology = DesktopTopology(records.map {
            let current = $0["Current Space"] as? NSDictionary
            let id = (current?["ManagedSpaceID"] ?? current?["id64"]) as? NSNumber
            return ManagedDisplay($0["Display Identifier"] as? String ?? "", currentSpace: id?.uint64Value,
                                  currentType: current?["type"] as? Int)
        })
    }
    func display(for bounds: CGRect?) -> CGDirectDisplayID? {
        guard let bounds else { return nil }
        var best: CGDirectDisplayID?, area = 0.0
        for display in map.displays {
            let r = display.bounds.intersection(bounds)
            if !r.isEmpty && r.width * r.height > area { best = display.id; area = r.width * r.height }
        }
        return best
    }
    func membership(_ id: CGWindowID, on display: CGDirectDisplayID?) -> DesktopAdmission {
        guard let d = map.displays.first(where: { $0.id == display }) else { return .unknownDisplay }
        let spaces = FSCopyWindowSpaces(id) as? [NSNumber]
        return topology.admission(on: d.uuid, primary: d.id == CGMainDisplayID(), memberships: spaces?.map(\.uint64Value))
    }
    #if PEEKABOO_TESTING
    @MainActor var diagnostics: [String: Int] {
        let active = Set(topology.displays.compactMap(\.currentSpace))
        return ["screens": map.displays.count, "managedDisplayRecords": topology.displays.count,
                "currentRegularDesktops": topology.displays.filter { $0.currentType == 0 }.count,
                "distinctCurrentSpaces": active.count,"appKitSeparateSpaces": NSScreen.screensHaveSeparateSpaces ? 1 : 0,
                "separateDespiteAppKit": !NSScreen.screensHaveSeparateSpaces && active.count > 1 ? 1 : 0]
    }
    #endif
}

struct WindowInventory: Sendable {
    var onScreen: [WindowKey] = []
    var targets: [Target] = []
    var auditRows: [(key: WindowKey, label: String, reason: String)] = []
    var front: pid_t?
    var focused: WindowKey?
    var focusedDisplay: CGDirectDisplayID?
    #if PEEKABOO_TESTING
    var stages: [Double] = []
    #endif
}

struct FinishedListing: Sendable {
    let inventory: WindowInventory
    let completed: UInt64
    let started: UInt64
}

final class WorkPermit: @unchecked Sendable {
    private let lock = NSLock()
    #if PEEKABOO_TESTING
    var allowedFront: Set<pid_t>?
    var requestGate: FocusRequestGate?
    #endif
    private var valid = true
    private var listing: FinishedListing?
    func publish(_ result: FinishedListing) { lock.withLock { if valid { listing = result } } }
    func takeListing() -> FinishedListing? { lock.withLock { defer { listing = nil }; return listing } }
    func cancel() { lock.withLock { valid = false; listing = nil } }
    var active: Bool { lock.withLock { valid } }
}

private struct Surface: Sendable {
    let index: Int
    let key: WindowKey
    var facts: WindowFacts
    let display: CGDirectDisplayID?
    let title: String
    let ownerName: String
}

private struct CheckedSurface: Sendable {
    let index: Int
    let key: WindowKey
    let target: Target?
    let label: String
    let reason: String
}

// A listing issues one batch per owner. Its AX cache is never shared between parallel batches.
private final class WindowOwner: @unchecked Sendable {
    let pid: pid_t
    private var app: NSRunningApplication?
    private var roots: [CGWindowID: [AXUIElement]] = [:]
    init(_ pid: pid_t) { self.pid = pid }

    func check(_ surfaces: [Surface], desktops: Desktops, excluded: Set<String>, audit: Bool,
               validating: Bool) -> [CheckedSurface] {
        if app == nil || app?.isTerminated == true {
            roots.removeAll()
            app = NSRunningApplication(processIdentifier: pid)
        }
        let running = app.map { !$0.isTerminated }, hidden = app?.isHidden
        let bundle = app.map { $0.bundleIdentifier.map(OwnerBundle.identifier) ?? .unbundled } ?? .unobserved
        var refreshed = false
        let names = [kAXRoleAttribute,kAXSubroleAttribute,kAXMinimizedAttribute,"AXFullScreen",kAXTitleAttribute] as CFArray
        return surfaces.compactMap { surface in
            let id = surface.key.id
            var facts = surface.facts
            facts.ownerRunning = running; facts.ownerHidden = hidden; facts.ownerBundle = bundle
            var title = surface.title
            var exact: AXUIElement?
            if pid == getpid(), let own = OwnWindows.shared.state(id) {
                facts.ownPreferenceWindow = id
                facts.desktop = desktops.membership(id, on: surface.display)
                facts.role = "AXWindow"; facts.subrole = "AXStandardWindow"
                facts.minimized = own.minimized; facts.fullscreen = own.fullscreen
                title = own.title
            } else if facts.admission(ownPID: getpid(), excludedBundleIDs: excluded) == .excluded(.unknown(.exactAXMatches)) {
                let stale = validating && roots[id]?.first.map(FSWindowID) != id
                if !refreshed && (roots[id] == nil || stale) {
                    let children = axValue(appElement(pid), kAXWindowsAttribute) as? [AXUIElement] ?? []
                    roots = Dictionary(grouping: children, by: FSWindowID)
                    refreshed = true
                }
                let matches = roots[id] ?? []
                facts.exactAXMatches = matches.count
                if matches.count == 1 {
                    let element = matches[0]
                    exact = element
                    facts.desktop = desktops.membership(id, on: surface.display)
                    AXUIElementSetMessagingTimeout(element, 0.08)
                    var attributes: CFArray?
                    if AXUIElementCopyMultipleAttributeValues(element, names, [], &attributes) == .success,
                       let values = attributes as? [Any], values.count == 5 {
                        facts.role = values[0] as? String; facts.subrole = values[1] as? String
                        facts.minimized = values[2] as? Bool; facts.fullscreen = values[3] as? Bool
                        title = values[4] as? String ?? title
                    } else { roots.removeValue(forKey: id) }
                }
            }
            let decision = facts.admission(ownPID: getpid(), excludedBundleIDs: excluded)
            var target: Target?
            if decision == .included, let app, let display = surface.display, let size = facts.bounds?.size {
                target = Target(key: surface.key, element: exact, app: app, title: title, displayID: display, size: size)
            }
            guard audit || target != nil else { return nil }
            var reason = ""
            if audit, case .excluded(let exclusion) = decision { reason = String(describing: exclusion) }
            return CheckedSurface(index: surface.index, key: surface.key, target: target,
                label: audit ? [app?.localizedName ?? surface.ownerName, title].joined(separator: " — ") : "", reason: reason)
        }
    }
}

private final class OwnerBatch: @unchecked Sendable {
    let owner: WindowOwner
    let surfaces: [Surface]
    var checked: [CheckedSurface] = []
    init(_ owner: WindowOwner, _ surfaces: [Surface]) { self.owner = owner; self.surfaces = surfaces }
}

enum FocusOutcome: Int {
    case verified = 0, superseded = 3, admissionDeadline, targetGone
    #if PEEKABOO_TESTING
    case outsideFixture = 6
    #endif
    case requestDenied = 7, verificationDeadline
}
/// Invoked on one serial queue. Independent owners can answer their Accessibility
/// requests concurrently. The returned order always comes from the Quartz stack.
final class InventoryReader: @unchecked Sendable {
    private var owners: [pid_t: WindowOwner] = [:]
    private var displayMap: DisplayMap?
    #if PEEKABOO_TESTING
    private(set) var readCount = 0
    #endif
    func screensChanged() { displayMap = nil }
    func forget(_ pid: pid_t) { owners.removeValue(forKey: pid) }

    func read(audit: Bool = false, onlyOwner: pid_t? = nil, excluded: Set<String> = [],
              onlyWindow: CGWindowID? = nil, observedStack: (([WindowKey], WindowKey?) -> Void)? = nil) -> WindowInventory {
        #if PEEKABOO_TESTING
        readCount += 1
        let start = now()
        #endif
        let trusted = AXIsProcessTrusted(), pid = frontPID()
        var inventory = WindowInventory(front: pid, focused: trusted ? pid.flatMap(focusedKey) : nil)
        #if PEEKABOO_TESTING
        let frontMs = elapsed(start)
        #endif
        let options: CGWindowListOption = onlyWindow != nil ? [.optionIncludingWindow] :
            (audit ? [.excludeDesktopElements] : [.excludeDesktopElements, .optionOnScreenOnly])
        let rows = CGWindowListCopyWindowInfo(options, onlyWindow ?? 0) as? [NSDictionary] ?? []
        #if PEEKABOO_TESTING
        let quartzMs = elapsed(start) - frontMs
        #endif
        let map = displayMap ?? DisplayMap()
        displayMap = map
        let desktops = Desktops(map)
        var groups: [pid_t: [Surface]] = [:]
        for (index,row) in rows.enumerated() {
            guard let key = WindowKey(row), onlyOwner == nil || onlyOwner == key.pid else { continue }
            let owner = key.pid, id = key.id
            var facts = WindowFacts()
            facts.ownerPID = owner; facts.windowNumber = id
            facts.layer = row[kCGWindowLayer as String] as? Int
            facts.onScreen = row[kCGWindowIsOnscreen as String] as? Bool ?? false
            if facts.layer == 0 && facts.onScreen == true { inventory.onScreen.append(key) }
            if !audit && inventory.focused != key && (facts.layer != 0 || facts.onScreen != true) { continue }
            facts.bounds = (row[kCGWindowBounds as String] as? NSDictionary).flatMap { CGRect(dictionaryRepresentation: $0) }
            facts.alpha = row[kCGWindowAlpha as String] as? Double
            facts.accessibilityGranted = trusted
            let display = desktops.display(for: facts.bounds)
            if inventory.focused == key { inventory.focusedDisplay = display }
            if !audit && (facts.layer != 0 || facts.onScreen != true) { continue }
            groups[owner, default: []].append(Surface(index: index, key: key, facts: facts, display: display,
                title: row[kCGWindowName as String] as? String ?? "", ownerName: row[kCGWindowOwnerName as String] as? String ?? ""))
        }
        observedStack?(inventory.onScreen, inventory.focused)
        let batches = groups.map { pid, surfaces in
            let owner = owners[pid] ?? WindowOwner(pid)
            owners[pid] = owner
            return OwnerBatch(owner, surfaces)
        }
        #if PEEKABOO_TESTING
        let inputsMs = elapsed(start) - frontMs, checking = now()
        #endif
        DispatchQueue.concurrentPerform(iterations: batches.count) { index in
            let batch = batches[index]
            batch.checked = batch.owner.check(batch.surfaces, desktops: desktops, excluded: excluded, audit: audit,
                                               validating: onlyWindow != nil)
        }
        #if PEEKABOO_TESTING
        inventory.stages = [frontMs,inputsMs,elapsed(checking),quartzMs]
        #endif
        for row in batches.flatMap(\.checked).sorted(by: { $0.index < $1.index }) {
            if let target = row.target { inventory.targets.append(target) }
            if audit { inventory.auditRows.append((row.key,row.label,row.reason)) }
        }
        return inventory
    }

    func focus(_ target: Target, makeKey: Bool, excluded: Set<String>, permit: WorkPermit,
               requiredOrigin: ForegroundWindow? = nil, deadline: UInt64 = now() + 150_000_000) -> (verified: Bool, requested: Bool, reason: FocusOutcome) {
        func matches() -> Bool {
            frontPID() == target.key.pid && focusedKey(target.key.pid) == target.key && frontPID() == target.key.pid
        }
        var requested = false
        for attempt in 0..<2 {
            guard permit.active else { return (false,requested,.superseded) }
            guard now() < deadline else { return (false,requested,requested ? .verificationDeadline : .admissionDeadline) }
            let fresh = read(onlyOwner: target.key.pid, excluded: excluded, onlyWindow: target.key.id).targets.first
            guard let fresh, fresh.key == target.key else { return (false,requested,.targetGone) }
            guard now() < deadline else { return (false,requested,requested ? .verificationDeadline : .admissionDeadline) }
            if requested && matches() { return (true,true,.verified) }
            #if PEEKABOO_TESTING
            permit.requestGate?.arrive()
            if let allowedFront = permit.allowedFront, !allowedFront.contains(frontPID() ?? 0), !(frontPID() == getpid() && OwnWindows.shared.focusedKey != nil) { return (false,requested,.outsideFixture) }
            #endif
            if let requiredOrigin {
                guard requiredOrigin.isCurrent() else { return (false,requested,.superseded) }
                if requiredOrigin.window == target.key { return (true,requested,.verified) }
            } else if matches() { return (true,requested,.verified) }
            guard permit.active else { return (false,requested,.superseded) }
            guard now() < deadline else { return (false,requested,requested ? .verificationDeadline : .admissionDeadline) }
            requested = true
            if fresh.key.pid == getpid() {
                DispatchQueue.main.async {
                    guard permit.active, now() < deadline, requiredOrigin?.isCurrent() != false else { return }
                    OwnWindows.shared.focus(fresh.key.id)
                }
            } else {
                guard let element = fresh.element, FSFrontWindow(fresh.key.pid, fresh.key.id, makeKey) else { return (false,true,.requestDenied) }
                guard permit.active else { return (false,true,.superseded) }
                if now() < deadline { _ = AXUIElementPerformAction(element, kAXRaiseAction as CFString) }
                var writable = DarwinBoolean(false)
                if permit.active, now() < deadline, AXUIElementIsAttributeSettable(element, kAXMainAttribute as CFString, &writable) == .success,
                   writable.boolValue, permit.active, now() < deadline {
                    _ = AXUIElementSetAttributeValue(element,kAXMainAttribute as CFString,kCFBooleanTrue)
                }
            }
            let until = attempt == 0 ? min(deadline, now() + 65_000_000) : deadline
            repeat {
                if matches() { return (true,true,.verified) }
                Thread.sleep(forTimeInterval: 0.004)
            } while permit.active && now() < until
        }
        return (false,requested,permit.active ? .verificationDeadline : .superseded)
    }
}

#if PEEKABOO_TESTING
extension WindowInventory {
    static func read(audit: Bool = false, onlyOwner: pid_t? = nil) -> Self {
        InventoryReader().read(audit: audit, onlyOwner: onlyOwner)
    }
    static func requestFocus(_ target: Target, makeKey: Bool) -> Bool {
        InventoryReader().focus(target, makeKey: makeKey, excluded: [], permit: WorkPermit()).verified
    }
}
#endif
