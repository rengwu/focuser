#if FOCUSER_TESTING
import AppKit
import Carbon
import FocuserCore
import PrivateWindowAPI

enum TestIssue: String, Error {
    case idleTimeout, interrupted, preflight, guardUnavailable, fixtureUnavailable, noFixtureFocus, secureInput
    case childUnavailable, timeout, sessionUnavailable, panelUnavailable, missingSignal, rebuild, unsafeBaseline
}

func binaryPath(_ pid: pid_t) -> String {
    var bytes = [CChar](repeating: 0, count: Int(MAXPATHLEN) * 4)
    guard proc_pidpath(pid, &bytes, UInt32(bytes.count)) > 0 else { return "" }
    return String(decoding: bytes.prefix { $0 != 0 }.map { UInt8(bitPattern: $0) }, as: UTF8.self)
}

func isTestChild() -> Bool {
    let own = binaryPath(getpid())
    return own.hasSuffix("/build/Focuser.app/Contents/MacOS/Focuser") && own == binaryPath(getppid()) && isatty(0) == 0
}

// Private inherited pipes, one bounded reply per request. No IPC listener or shell.
final class TestChild: @unchecked Sendable {
    let process = Process()
    private let input = Pipe()
    private let output = Pipe()
    private let lock = NSLock()
    init(_ executable: URL, _ args: [String], environment: [String: String] = [:]) throws {
        process.executableURL = executable
        process.arguments = args
        process.environment = ProcessInfo.processInfo.environment.merging(environment) { _, v in v }
        process.standardInput = input
        process.standardOutput = output
        try process.run()
        try input.fileHandleForReading.close()
        try output.fileHandleForWriting.close()
    }
    var pid: pid_t { process.processIdentifier }
    func stop() {
        if process.isRunning { kill(pid, SIGKILL) }
    }
    func ask(_ line: String, timeout: Double = 5) throws -> [Double] {
        try lock.withLock {
            guard process.isRunning else { throw TestIssue.childUnavailable }
            try input.fileHandleForWriting.write(contentsOf: Data((line + "\n").utf8))
            let fd = output.fileHandleForReading.fileDescriptor
            let deadline = now() + UInt64(timeout * 1e9)
            var bytes: [UInt8] = []
            while now() < deadline, bytes.count < 4096 {
                var p = pollfd(fd: fd, events: Int16(POLLIN), revents: 0)
                let remaining = Int32(max(1, (Double(deadline) - Double(now())) / 1e6))
                guard poll(&p, 1, remaining) > 0 else { throw TestIssue.timeout }
                var byte: UInt8 = 0
                guard read(fd, &byte, 1) == 1 else { throw TestIssue.childUnavailable }
                if byte == 10 { return String(decoding: bytes, as: UTF8.self).split(separator: " ").compactMap { Double($0) } }
                bytes.append(byte)
            }
            throw TestIssue.timeout
        }
    }
}

struct TestSample: Sendable {
    var listingMs = -1.0, panelMs = -1.0, focusMs = -1.0
    var selected: CGWindowID = 0, failure = 0, releaseToListMs = 0.0, finishedRelativeToReleaseMs = -1.0
    var inventoryCount = 0
    var stages: [Double] = []
    var peak: UInt64 = 0
    var canceled = false, requested = false, verified = false, rejected = false
}

final class ListingDelay: @unchecked Sendable {
    private let lock = NSLock()
    private var nextMs = 0
    func set(_ ms: Int) { lock.withLock { nextMs = ms } }
    func take() -> Int { lock.withLock { defer { nextMs = 0 }; return nextMs } }
}
// The control thread can change the test tap while the AppKit thread is blocked.
final class BlockedMainControl: @unchecked Sendable {
    private let lock = NSLock()
    private var tap: InputTap?
    private var blocked = false
    func use(_ tap: InputTap?) { lock.withLock { self.tap = tap } }
    func mark(_ blocked: Bool) { lock.withLock { self.blocked = blocked } }
    func setEnabled(_ enabled: Bool) -> [Double] {
        lock.withLock { [tap?.measureWithTap(enabled: enabled) == true ? 1 : 0, blocked ? 1 : 0] }
    }
}

@MainActor final class WorkerControl {
    var installed = false, timeouts = 0, watchdogs = 0
    var current = TestSample(), latest = TestSample(), count = 0
    var moveMs: [Double] = []
    let listingDelay = ListingDelay()
    let blockedMain = BlockedMainControl()
    func finish(_ sample: TestSample? = nil) {
        latest = sample ?? current
        latest.peak = max(latest.peak, footprint() ?? 0)
        count += 1
    }
    var inputReceipts = 0
    let tag: Int64
    let pids: Set<pid_t>
    let defaults: UserDefaults
    static func suite(_ tag: Int64) -> String { "local.focuser.selftest." + String(tag) }
    init?() {
        let env = ProcessInfo.processInfo.environment
        guard isTestChild(), let tag = env["FOCUSER_TEST_TAG"].flatMap(Int64.init), tag > 0,
              let owners = env["FOCUSER_FIXTURES"] else { return nil }
        guard let defaults = UserDefaults(suiteName: Self.suite(tag)) else { return nil }
        self.defaults = defaults
        self.tag = tag
        pids = Set(owners.split(separator: ",").compactMap { Int32($0) })
        guard !pids.isEmpty, pids.allSatisfy({ binaryPath($0).hasSuffix("/FocuserFixture.app/Contents/MacOS/FocuserFixture") }) else { return nil }
        defaults.removePersistentDomain(forName: Self.suite(tag))
        let shortcut: Shortcut = CommandLine.arguments.contains("--shortcut=option") ? .optionTab : .commandTab
        defaults.set(shortcut.rawValue, forKey: Settings.Key.shortcut.rawValue)
    }
    func owns(_ pid: pid_t?) -> Bool { pid.map(pids.contains) == true }
    func listen(_ app: Switcher) {
        let blockedMain = self.blockedMain
        Thread.detachNewThread {
            while let line = readLine() {
                let result: [Double]
                if line == "control-tap-on" || line == "control-tap-off" {
                    result = blockedMain.setEnabled(line == "control-tap-on")
                } else { result = DispatchQueue.main.sync { self.command(line, app) } }
                print(result.map { String($0) }.joined(separator: " "))
                fflush(stdout)
            }
            _exit(0)
        }
    }
    private func command(_ op: String, _ app: Switcher) -> [Double] {
        switch op {
        case "state":
            let active = app.session.map { app.tap?.isActive($0) == true } ?? false
            let columns = app.panel.layout?.tiles.prefix { $0.row == 0 }.count ?? 0
            return [installed ? 1 : 0, active ? 1 : 0, app.panel.isVisible ? 1 : 0, Double(app.selection.selected?.id ?? 0),
                    Double(count), latest.canceled ? 1 : 0, latest.verified ? 1 : 0, latest.rejected ? 1 : 0,
                    latest.panelMs, latest.focusMs, Double(latest.peak), 0, 0, latest.requested ? 1 : 0,
                    Double(inputReceipts), Double(app.selection.index ?? -1), Double(columns), Double(app.selection.order.count)]
        case "point":
            guard let other = app.selection.order.first(where: { $0 != app.selection.selected }),
                  let p = app.panel.testPoint(other) else { return [] }
            return [p.x, p.y, Double(other.id), Double(app.panel.surfaceNumber)]
        case "live-command": defaults.set(Shortcut.commandTab.rawValue, forKey: Settings.Key.shortcut.rawValue); return [1]
        case "command-ready": return [installed && app.tap?.trigger == .maskCommand ? 1 : 0]
        case "grants": return [AXIsProcessTrusted() ? 1 : 0, CGPreflightScreenCaptureAccess() ? 1 : 0,
                                Double(Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "") ?? 0]
        case "list-soon": listingDelay.set(40); return [1]
        case "list-late": listingDelay.set(220); return [1]
        case "timeouts": return [Double(timeouts)]
        case "footprint": return [Double(footprint() ?? 0)]
        case "trace-tabs": _ = app.tap?.setTracing(true); return [1]
        case "tab-trace": return (app.tap?.setTracing(false) ?? []).flatMap { [Double($0.0), Double($0.1)] }
        case "short-main-stall": DispatchQueue.main.async { Thread.sleep(forTimeInterval: 0.18) }; return [1]
        case "busy":
            DispatchQueue.main.async { [blockedMain] in
                blockedMain.mark(true)
                Thread.sleep(forTimeInterval: 2)
                blockedMain.mark(false)
            }
            return [1]
        case "stall": app.tap?.stallNextCallback(); return [Double(watchdogs)]
        case "watchdogs": return [Double(watchdogs)]
        case "last-focus": return [Double(latest.selected),Double(latest.failure),latest.releaseToListMs,latest.listingMs,latest.finishedRelativeToReleaseMs]
        case "timing":
            let cost = app.tap?.callbackCost
            return [latest.listingMs, moveMs.last ?? -1, Double(cost?.count ?? 0), Double(cost?.ns ?? 0), Double(latest.inventoryCount)] + latest.stages
        default: return []
        }
    }
}

enum TestKey: UInt16, CaseIterable {
    case command = 55, option = 58, shift = 56, tab = 48, escape = 53, left = 123, right = 124,
         up = 126, down = 125, enter = 36, q = 12
    var flag: CGEventFlags {
        switch self {
        case .command: .maskCommand
        case .option: .maskAlternate
        case .shift: .maskShift
        default: []
        }
    }
}

private func flags(_ keys: Set<TestKey>) -> CGEventFlags { keys.reduce([]) { $0.union($1.flag) } }

@discardableResult private func sendKey(_ key: TestKey, down: Bool, held: Set<TestKey>, tag: Int64) throws -> UInt64 {
    guard let e = CGEvent(keyboardEventSource: CGEventSource(stateID: .privateState),
                          virtualKey: key.rawValue, keyDown: down) else { throw TestIssue.preflight }
    if !key.flag.isEmpty { e.type = .flagsChanged }
    e.flags = flags(held)
    e.setIntegerValueField(.eventSourceUserData, value: tag)
    let posted = now()
    e.post(tap: .cghidEventTap)
    return posted
}

// Only the signed coordinator can start the crash custodian. Its protocol can arm
// releases for three modifiers. It has no key-down or arbitrary-input command.
func runCustodian() {
    guard isTestChild(), let tag = ProcessInfo.processInfo.environment["FOCUSER_TEST_TAG"].flatMap(Int64.init),
          tag > 0, AXIsProcessTrusted(), CGPreflightPostEventAccess() else { return }
    var held = Set<TestKey>()
    var frozen: (pid_t, UInt64, UInt64)?
    func identity(_ pid: pid_t) -> proc_bsdinfo? {
        var info = proc_bsdinfo()
        let size = Int32(MemoryLayout.size(ofValue: info))
        return proc_pidinfo(pid, PROC_PIDTBSDINFO, 0, &info, size) == size ? info : nil
    }
    while let line = readLine() {
        let words = line.split(separator: " ")
        if words.first == "ledger" {
            held = Set(words.dropFirst().compactMap { UInt16($0).flatMap(TestKey.init(rawValue:)) }.filter { !$0.flag.isEmpty })
        } else if words.first == "frozen", let raw = words.last, let pid = Int32(raw),
                  let info = identity(pid), info.pbi_ppid == UInt32(getppid()), binaryPath(pid) == binaryPath(getpid()) {
            frozen = (pid, info.pbi_start_tvsec, info.pbi_start_tvusec)
        } else if line == "resumed" { frozen = nil }
        print("1"); fflush(stdout)
    }
    if let (pid, sec, usec) = frozen, let info = identity(pid),
       info.pbi_start_tvsec == sec, info.pbi_start_tvusec == usec { kill(pid, SIGKILL) }
    for key in held.sorted(by: { $0.rawValue < $1.rawValue }) {
        held.remove(key)
        _ = try? sendKey(key, down: false, held: held, tag: tag)
    }
}

final class InputGuard: @unchecked Sendable {
    let tag = Int64.random(in: 1...Int64.max)
    private let lock = NSLock()
    private var postedReceipts = 0
    var sentReceipts: Int { lock.withLock { postedReceipts } }
    private var stopped = false
    private var children: [TestChild] = []
    private var held = Set<TestKey>()
    private var fixturePIDs = Set<pid_t>()
    private var custodian: TestChild?
    private var observer: CFMachPort?
    var interrupted: Bool { lock.withLock { stopped } }
    func start(_ executable: URL) throws {
        guard AXIsProcessTrusted(), CGPreflightPostEventAccess(), !IsSecureEventInputEnabled() else { throw TestIssue.preflight }
        let keys: CGEventFlags = [.maskCommand,.maskAlternate,.maskShift,.maskControl]
        guard CGEventSource.flagsState(.combinedSessionState).intersection(keys).isEmpty,
              !(0..<128).contains(where: { CGEventSource.keyState(.hidSystemState, key: CGKeyCode($0)) }),
              !(0..<3).contains(where: { CGEventSource.buttonState(.combinedSessionState, button: CGMouseButton(rawValue: UInt32($0))!) }) else { throw TestIssue.unsafeBaseline }
        let custodian = try TestChild(executable, ["--selftest-custodian"], environment: ["FOCUSER_TEST_TAG": String(tag)])
        self.custodian = custodian
        _ = try custodian.ask("ledger")
        let ready = DispatchSemaphore(value: 0)
        Thread.detachNewThread { [self] in
            let mask: [CGEventType] = [.keyDown,.keyUp,.flagsChanged,.mouseMoved,.leftMouseDown,.leftMouseUp,
                .rightMouseDown,.rightMouseUp,.otherMouseDown,.otherMouseUp,.scrollWheel,.leftMouseDragged,
                .rightMouseDragged,.otherMouseDragged,.tabletPointer,.tabletProximity]
            let port = CGEvent.tapCreate(tap: .cghidEventTap, place: .headInsertEventTap, options: .defaultTap,
                eventsOfInterest: mask.reduce(0) { $0 | (1 << $1.rawValue) }, callback: { _, type, event, ref in
                    let g = Unmanaged<InputGuard>.fromOpaque(ref!).takeUnretainedValue()
                    if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput ||
                       event.getIntegerValueField(.eventSourceUserData) != g.tag { g.abort() }
                    else if g.interrupted {
                        // Only clean-up releases may pass after a physical interruption.
                        if type != .flagsChanged && type != .keyUp && type != .leftMouseUp { return nil }
                        if type == .flagsChanged {
                            guard let key = TestKey(rawValue: UInt16(truncatingIfNeeded: event.getIntegerValueField(.keyboardEventKeycode))),
                                  !key.flag.isEmpty, !event.flags.contains(key.flag) else { return nil }
                        }
                    }
                    return .passUnretained(event)
                }, userInfo: Unmanaged.passUnretained(self).toOpaque())
            if let port {
                let source = CFMachPortCreateRunLoopSource(nil, port, 0)
                CFRunLoopAddSource(CFRunLoopGetCurrent(), source, .commonModes)
                CGEvent.tapEnable(tap: port, enable: true)
                lock.withLock { observer = port }
            }
            ready.signal()
            if port != nil { CFRunLoopRun() }
        }
        guard ready.wait(timeout: .now() + 2) == .success,
              lock.withLock({ observer.map { CGEvent.tapIsEnabled(tap: $0) } == true }) else { throw TestIssue.guardUnavailable }
    }
    func register(_ child: TestChild, fixture: Bool = false) throws {
        try lock.withLock {
            guard !stopped else { child.stop(); throw TestIssue.interrupted }
            children.append(child)
            if fixture { fixturePIDs.insert(child.pid) }
        }
    }
    func check() throws {
        if interrupted { throw TestIssue.interrupted }
        if custodian?.process.isRunning != true { abort(); throw TestIssue.guardUnavailable }
    }
    func prepareFreeze(_ child: TestChild) throws { _ = try custodian?.ask("frozen \(child.pid)") }
    func resumed() throws { _ = try custodian?.ask("resumed") }
    private func ledger(_ keys: Set<TestKey>) throws {
        guard let custodian, try custodian.ask("ledger " + keys.map { String($0.rawValue) }.joined(separator: " ")) == [1] else { throw TestIssue.guardUnavailable }
    }
    func abort() {
        lock.withLock {
            guard !stopped else { return }
            stopped = true
            for child in children.reversed() { child.stop() }
            for key in held.sorted(by: { $0.rawValue < $1.rawValue }) {
                held.remove(key)
                _ = try? sendKey(key, down: false, held: held, tag: tag)
            }
            // Custodian releases on pipe EOF if the coordinator dies here.
        }
    }
    func releaseHeld() {
        lock.withLock {
            for key in held.sorted(by: { $0.rawValue < $1.rawValue }) {
                held.remove(key)
                _ = try? sendKey(key, down: false, held: held, tag: tag)
            }
        }
        try? ledger([])
    }
    func close() {
        abort()
        try? ledger([])
        custodian?.stop()
        if let observer { CFMachPortInvalidate(observer) }
    }
    @discardableResult func key(_ key: TestKey, down: Bool, sessionConfirmed: Bool = false) throws -> UInt64 {
        try check()
        guard let pid = frontPID(), lock.withLock({ fixturePIDs.contains(pid) }), focusedKey(pid) != nil, !IsSecureEventInputEnabled()
            else { throw TestIssue.noFixtureFocus }
        guard key != .q || sessionConfirmed else { throw TestIssue.sessionUnavailable }
        let modifier = !key.flag.isEmpty
        if modifier && down {
            let planned = lock.withLock { held.union([key]) }
            try ledger(planned)
        }
        let (remaining, posted) = try lock.withLock {
            guard !stopped else { throw TestIssue.interrupted }
            if modifier {
                if down { held.insert(key) } else { held.remove(key) }
            }
            let posted = try sendKey(key, down: down, held: held, tag: tag)
            if modifier || !down { postedReceipts += 1 }
            return (held, posted)
        }
        if modifier && !down { try ledger(remaining) }
        return posted
    }
    func pointer(_ point: CGPoint, click: Bool, panel: CGWindowID? = nil) throws {
        try check()
        guard let pid = frontPID(), lock.withLock({ fixturePIDs.contains(pid) }), focusedKey(pid) != nil, !IsSecureEventInputEnabled()
            else { throw TestIssue.noFixtureFocus }
        if click {
            guard let panel, topSurface(at: point) == panel else { throw TestIssue.panelUnavailable }
        }
        try lock.withLock {
            guard !stopped else { throw TestIssue.interrupted }
            // Post both halves of a click together, after checking its visible recipient.
            for type: CGEventType in click ? [.leftMouseDown,.leftMouseUp] : [.mouseMoved] {
                guard let e = CGEvent(mouseEventSource: CGEventSource(stateID: .privateState), mouseType: type,
                                      mouseCursorPosition: point, mouseButton: .left) else { throw TestIssue.preflight }
                e.flags = flags(held)
                e.setIntegerValueField(.eventSourceUserData, value: tag)
                e.post(tap: .cghidEventTap)
            }
        }
    }
}

func topSurface(at point: CGPoint) -> CGWindowID? {
    let rows = CGWindowListCopyWindowInfo([.optionOnScreenOnly,.excludeDesktopElements], 0) as? [[String: Any]] ?? []
    for row in rows {
        guard let dict = row[kCGWindowBounds as String] as? NSDictionary, let rect = CGRect(dictionaryRepresentation: dict),
              rect.contains(point), (row[kCGWindowAlpha as String] as? Double ?? 1) > 0 else { continue }
        return row[kCGWindowNumber as String] as? CGWindowID
    }
    return nil
}

#endif
