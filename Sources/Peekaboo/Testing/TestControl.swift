#if PEEKABOO_TESTING
import AppKit
import Carbon
import PeekabooCore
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
    return own.hasSuffix("/build/Peekaboo.app/Contents/MacOS/Peekaboo") && own == binaryPath(getppid()) && isatty(0) == 0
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
    func finishInput() { try? input.fileHandleForWriting.close() }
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
    var frameMainMs = 0.0
    var inventoryCount = 0
    var stages: [Double] = []
    var peak: UInt64 = 0
    var canceled = false, requested = false, verified = false, rejected = false
}

/// Pauses just before the live foreground check, on the focus queue only.
final class FocusRequestGate: @unchecked Sendable {
    private let lock = NSLock()
    private var latch: DispatchSemaphore?
    private var waiting = false
    var isWaiting: Bool { lock.withLock { waiting } }
    func arm() { lock.withLock { latch = DispatchSemaphore(value: 0) } }
    func arrive() {
        guard let gate = lock.withLock({ waiting = latch != nil; return latch }) else { return }
        _ = gate.wait(timeout: .now() + .milliseconds(150))
        lock.withLock { latch = nil; waiting = false }
    }
    func resume() { lock.withLock { _ = latch?.signal() } }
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
    var isBlocked: Bool { lock.withLock { blocked } }
    func mark(_ blocked: Bool) { lock.withLock { self.blocked = blocked } }
    func setEnabled(_ enabled: Bool) -> [Double] {
        lock.withLock { [tap?.measureWithTap(enabled: enabled) == true ? 1 : 0, blocked ? 1 : 0] }
    }
}

@MainActor final class WorkerControl {
    var installed = false, timeouts = 0, watchdogs = 0
    var current = TestSample(), latest = TestSample(), count = 0
    var moveMs: [Double] = []
    // Active only between the two recency fixture commands. IDs stay in the private pipe.
    private var recencyReads: [CGWindowID: Int]?
    func recordRecency(_ onScreen: [WindowKey], focus: WindowKey?, isRetry: Bool) {
        guard recencyReads != nil else { return }
        for key in onScreen where owns(key.pid) && recencyReads?[key.id] == nil {
            recencyReads?[key.id] = 1
        }
        if let focus, owns(focus.pid), (recencyReads?[focus.id] ?? 0) <= 1 {
            recencyReads?[focus.id] = isRetry ? 3 : 2
        }
    }
    let pictures = PictureTrace()
    let listingDelay = ListingDelay()
    let requestGate = FocusRequestGate()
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
    let preferencesOnly: Bool
    static func suite(_ tag: Int64) -> String { "local.peekaboo.selftest." + String(tag) }
    init?() {
        let env = ProcessInfo.processInfo.environment
        preferencesOnly = Bundle.main.bundleIdentifier == "local.peekaboo.preferences-fixture"
        if preferencesOnly {
            let root = Bundle.main.bundleURL.deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            guard Bundle.main.bundleURL.standardizedFileURL.path == root.appendingPathComponent("local/m4/PeekabooPreferencesFixture.app").path,
                  binaryPath(getppid()) == root.appendingPathComponent("build/Peekaboo.app/Contents/MacOS/Peekaboo").path,
                  isatty(0) == 0 else { return nil }
        } else if !isTestChild() { return nil }
        guard let tag = env["PEEKABOO_TEST_TAG"].flatMap(Int64.init), tag > 0,
              let owners = env["PEEKABOO_FIXTURES"] else { return nil }
        guard let defaults = UserDefaults(suiteName: Self.suite(tag)) else { return nil }
        self.defaults = defaults
        if let raw = env["PEEKABOO_INDICATOR_RUN"], let id = UUID(uuidString: raw) {
            let root = Bundle.main.bundleURL.deletingLastPathComponent().deletingLastPathComponent()
            let url = root.appendingPathComponent("local/m3/indicator-\(id.uuidString).txt")
            FileManager.default.createFile(atPath: url.path, contents: nil)
            pictures.timeline = try? FileHandle(forWritingTo: url)
        }
        self.tag = tag
        pids = Set(owners.split(separator: ",").compactMap { Int32($0) })
        guard !pids.isEmpty, pids.allSatisfy({ binaryPath($0).hasSuffix("/PeekabooFixture.app/Contents/MacOS/PeekabooFixture") }) else { return nil }
        defaults.removePersistentDomain(forName: Self.suite(tag))
        let shortcut: Shortcut = CommandLine.arguments.contains("--shortcut=option") ? .optionTab : .commandTab
        defaults.set(shortcut.stored, forKey: Settings.Key.shortcut.rawValue)
    }
    private var renderURL: URL?
    func owns(_ pid: pid_t?) -> Bool { pid.map(pids.contains) == true }
    func listen(_ app: Switcher, listingQueue: DispatchQueue, reader: InventoryReader) {
        let blockedMain = self.blockedMain, listingDelay = self.listingDelay
        Thread.detachNewThread {
            while let line = readLine() {
                let result: [Double]
                if line == "measure-inventory-reads" {
                    result = listingQueue.sync { [Double(reader.readCount)] }
                } else if line == "listing-drained" {
                    // The control thread waits; AppKit stays free to process published listings.
                    listingQueue.sync {}
                    result = [listingDelay.take() == 0 ? 1 : 0]
                } else if line == "own-list-while-busy" {
                    let limit = now() + 500_000_000
                    while !blockedMain.isBlocked && now() < limit { Thread.sleep(forTimeInterval: 0.001) }
                    let before = blockedMain.isBlocked, start = now()
                    let inventory = InventoryReader().read(onlyOwner: getpid())
                    let key = OwnWindows.shared.focusedKey
                    result = [before && blockedMain.isBlocked ? 1 : 0,
                              inventory.focused == key && key != nil ? 1 : 0,
                              Double(inventory.targets.filter { $0.key == key }.count), elapsed(start)]
                } else if line == "control-tap-on" || line == "control-tap-off" {
                    result = blockedMain.setEnabled(line == "control-tap-on")
                } else { result = DispatchQueue.main.sync { self.command(line, app) } }
                print(result.map { String($0) }.joined(separator: " "))
                fflush(stdout)
            }
            _exit(0)
        }
    }
    private func command(_ op: String, _ app: Switcher) -> [Double] {
        if op == "trace-recency" { recencyReads = [:]; return [1] }
        if op.hasPrefix("recency-read "), let id = CGWindowID(op.dropFirst("recency-read ".count)) {
            defer { recencyReads = nil }
            return [Double(recencyReads?[id] ?? 0)]
        }
        if op.hasPrefix("preferences-") { return settingsCommand(String(op.dropFirst("preferences-".count)), app) }
        if preferencesOnly { return [] }
        if op.hasPrefix("glass-strength ") {
            let name = String(op.dropFirst("glass-strength ".count))
            guard let strength = ["subtle": 0.24, "medium": 0.46, "strong": 0.68][name] else { return [] }
            app.panel.setGlassStrength(strength)
            return [1]
        }
        if op.hasPrefix("render-style ") {
            let parts = op.split(separator: " ")
            guard parts.count == 5, let material = PanelMaterial(rawValue: String(parts[1])),
                  ["dark","light"].contains(parts[2]), ["pictures","icons"].contains(parts[3]),
                  let height = Int(parts[4]), [64,128,256].contains(height),
                  let run = ProcessInfo.processInfo.environment["PEEKABOO_PICTURE_RUN"].flatMap(UUID.init(uuidString:)) else { return [] }
            defaults.set(material.rawValue, forKey: Settings.Key.panelMaterial.rawValue)
            defaults.set(height, forKey: Settings.Key.pictureHeight.rawValue)
            defaults.set(parts[3] == "pictures", forKey: Settings.Key.showPictures.rawValue)
            app.panel.appearance(dark: parts[2] == "dark")
            let root = Bundle.main.bundleURL.deletingLastPathComponent().deletingLastPathComponent()
            let folder = root.appendingPathComponent("local/m3/renders-\(run.uuidString)")
            do { try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true) } catch { return [] }
            renderURL = folder.appendingPathComponent(parts.dropFirst().joined(separator: "-"))
            return [1]
        }
        switch op {
        case "row-geometry":
            guard let layout = app.panel.layout else { return [] }
            return layout.tiles.flatMap { [Double($0.row), Double($0.frame.midX)] }
        case "render-hidden-rows":
            guard let renderURL, let owner = app.selection.order.first?.pid, owns(owner),
                  let frame = app.panel.layout?.panelFrame,
                  let screen = NSScreen.screens.first(where: { $0.frame.contains(NSPoint(x: frame.midX, y: frame.midY)) })
            else { return [] }
            // Use creation order for a repeatable comparison between builds.
            let targets = WindowInventory.read(onlyOwner: owner).targets.sorted { $0.key.id < $1.key.id }
            guard [3, 10, 11].contains(targets.count), Set(targets.map(\.key)) == Set(app.selection.order),
                  targets.allSatisfy({ owns($0.key.pid) && app.pictures.image($0.key) != nil }) else { return [] }
            let hidden = SwitchPanel()
            hidden.appearance(dark: false)
            guard hidden.prepare(targets, screen: screen, settings: Settings(defaults: defaults),
                                 cached: app.pictures.image, held: { true }), let layout = hidden.layout else { return [] }
            hidden.select(targets[1].key)
            let url = URL(fileURLWithPath: renderURL.path + "-hidden-\(targets.count).png")
            guard hidden.renderFixturePanel(to: url, hidden: true, owns: owns) else { return [] }
            return [Double(layout.pictureHeight), Double(layout.contentSize.width)] + layout.tiles.map { Double($0.row) }
        case "render":
            let count = app.selection.order.count
            guard let renderURL, count == 3 || count == 12, let layout = app.panel.layout else { return [] }
            let url = URL(fileURLWithPath: renderURL.path + "-\(count).png")
            let ok = app.panel.renderFixturePanel(to: url, owns: owns)
            return [ok ? 1 : 0, Double(layout.pictureHeight), Double((layout.tiles.last?.row ?? -1) + 1)]
        case "state":
            let active = app.session.map { app.tap?.isActive($0) == true } ?? false
            let columns = app.panel.layout?.tiles.prefix { $0.row == 0 }.count ?? 0
            return [installed ? 1 : 0, active ? 1 : 0, app.panel.isVisible ? 1 : 0, Double(app.selection.selected?.id ?? 0),
                    Double(count), latest.canceled ? 1 : 0, latest.verified ? 1 : 0, latest.rejected ? 1 : 0,
                    latest.panelMs, latest.focusMs, Double(latest.peak), Double(pictures.starts), Double(pictures.discoveries), latest.requested ? 1 : 0,
                    Double(inputReceipts), Double(app.selection.index ?? -1), Double(columns), Double(app.selection.order.count)]
        case "point":
            guard let other = app.selection.order.first(where: { $0 != app.selection.selected }),
                  let p = app.panel.testPoint(other) else { return [] }
            return [p.x, p.y, Double(other.id), Double(app.panel.surfaceNumber)]
        case "live-command": defaults.set(Shortcut.commandTab.stored, forKey: Settings.Key.shortcut.rawValue); return [1]
        case "measure-f13":
            guard let shortcut = try? Shortcut.record(ControlKey(code: Int64(TestKey.f13.rawValue)), flags: []) else { return [] }
            defaults.set(shortcut.stored, forKey: Settings.Key.shortcut.rawValue)
            return [1]
        case "measure-f13-ready": return [installed && app.tap?.trigger.staysOpen == true ? 1 : 0]
        case "measure-main-ms": return [current.frameMainMs]
        case "measure-views": return [app.panel.hasTileViews ? 1 : 0]
        case "measure-frame-costs":
            return app.sessionPanels.filter(\.isVisible).map { $0.frameStages.reduce(0, +) }
        case "measure-placement":
            return app.sessionPanels.filter(\.isVisible).compactMap { $0.testDisplay.first }
        case "measure-picture-tiles": return app.sessionPanels.filter(\.isVisible).map { Double($0.pictureCount) }
        case "measure-place-cursor", "measure-place-all":
            let placement: PanelPlacement = op == "measure-place-all" ? .allDisplays : .cursor
            defaults.set(placement.rawValue, forKey: Settings.Key.panelPlacement.rawValue)
            return [1]
        case "command-ready": return [installed && app.tap?.trigger == .commandTab ? 1 : 0]
        case "grants": return [AXIsProcessTrusted() ? 1 : 0, CGPreflightScreenCaptureAccess() ? 1 : 0,
                                Double(Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "") ?? 0]
        case "pause-focus-request": requestGate.arm(); return [1]
        case "focus-request-paused": return [requestGate.isWaiting ? 1 : 0]
        case "resume-focus-request": requestGate.resume(); return [1]
        case "caption-bounds": return app.panel.testCaptionBounds
        case "screenshot-interaction":
            return [app.session.map { app.tap?.screenshotInProgress($0) == true } == true ? 1 : 0]
        case "panel-sharing":
            return app.panel.isVisible ? [Double(app.panel.sharing.rawValue)] : []
        case "panel-surface": return app.panel.isVisible ? [Double(app.panel.surfaceNumber)] : []
        case "render-at-top", "render-at-bottom":
            guard renderURL != nil, !app.selection.order.isEmpty, app.selection.order.allSatisfy({ owns($0.pid) })
            else { return [] }
            return [app.panel.positionForFixtureCapture(atTop: op == "render-at-top") ? 1 : 0]
        case "icon-stats": return app.panel.testIcons
        case "picture-setting": return [Settings(defaults: defaults).showPictures ? 1 : 0]
        case "panel-display": return app.panel.testDisplay
        case "marquee-offsets": return app.panel.testMarqueeOffsets
        case "picture-geometry": return app.panel.testGeometry
        case "list-soon": listingDelay.set(40); return [1]
        case "list-stalled": listingDelay.set(1_250); return [1]
        case "list-late": listingDelay.set(220); return [1]
        case "timeouts": return [Double(timeouts)]
        case "picture-fades":
            let counts = app.panel.pictureFadeCounts()
            return [Double(counts.running), Double(app.panel.preparedPictureFades), Double(counts.attached)]
        case "picture-frame": return [current.panelMs]
        case "pictures": return pictures.metrics(cacheBytes: app.pictures.cacheBytes)
        case "clear-pictures": app.pictures.clear(); pictures.resetCaptureHistory(); return [1]
        case "deny-pictures": app.pictures.denyAccess = true; return [1]
        case "allow-pictures": app.pictures.denyAccess = false; return [1]
        case "pictures-off", "pictures-on":
            defaults.set(op == "pictures-on", forKey: Settings.Key.showPictures.rawValue); return [1]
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
        case "frame-stages": return app.panel.frameStages
        case "timing":
            let cost = app.tap?.callbackCost
            return [latest.listingMs, moveMs.last ?? -1, Double(cost?.count ?? 0), Double(cost?.ns ?? 0), Double(latest.inventoryCount)] + latest.stages
        default: return []
        }
    }
}

enum TestKey: UInt16, CaseIterable {
    case command = 55, option = 58, shift = 56, tab = 48, escape = 53, left = 123, right = 124,
         up = 126, down = 125, enter = 36, four = 21, q = 12, control = 59, space = 49, grave = 50, f13 = 105
    var flag: CGEventFlags {
        switch self {
        case .control: .maskControl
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
    e.type = key.flag.isEmpty ? (down ? .keyDown : .keyUp) : .flagsChanged
    e.flags = flags(held)
    e.setIntegerValueField(.eventSourceUserData, value: tag)
    let posted = now()
    e.post(tap: .cghidEventTap)
    if !down, !key.flag.isEmpty {
        e.type = .keyUp
        e.post(tap: .cghidEventTap)
    }
    return posted
}

// Only the signed coordinator can start the crash custodian. Its protocol can arm
// releases for the fixed fixture key set. It has no key-down command.
func runCustodian() {
    signal(SIGPIPE, SIG_IGN) // EOF recovery also runs if the parent dies during a reply.
    guard isTestChild(), let tag = ProcessInfo.processInfo.environment["PEEKABOO_TEST_TAG"].flatMap(Int64.init),
          tag > 0, AXIsProcessTrusted(), CGPreflightPostEventAccess() else { return }
    var armed = Set<TestKey>(), held = Set<TestKey>()
    var frozen: (pid_t, UInt64, UInt64)?
    func identity(_ pid: pid_t) -> proc_bsdinfo? {
        var info = proc_bsdinfo()
        let size = Int32(MemoryLayout.size(ofValue: info))
        return proc_pidinfo(pid, PROC_PIDTBSDINFO, 0, &info, size) == size ? info : nil
    }
    while let line = readLine() {
        let words = line.split(separator: " ")
        if words.first == "ledger" {
            held = Set(words.dropFirst().compactMap { UInt16($0).flatMap(TestKey.init(rawValue:)) })
            armed.formUnion(held)
        } else if words.first == "disarm" {
            // The coordinator has verified its final HID state. Physical keys
            // observed since interruption were never placed in this final audit.
            held.removeAll(); armed.removeAll()
        } else if words.first == "frozen", let raw = words.last, let pid = Int32(raw),
                  let info = identity(pid), info.pbi_ppid == UInt32(getppid()), binaryPath(pid) == binaryPath(getpid()) {
            frozen = (pid, info.pbi_start_tvsec, info.pbi_start_tvusec)
        } else if line == "resumed" { frozen = nil }
        print("1"); fflush(stdout)
    }
    if let (pid, sec, usec) = frozen, let info = identity(pid),
       info.pbi_start_tvsec == sec, info.pbi_start_tvusec == usec { kill(pid, SIGKILL) }
    postRelease(held, tag: tag)
    let audit = auditRelease(tag: tag) { armed }
    if let raw = ProcessInfo.processInfo.environment["PEEKABOO_CLEANUP_RUN"], let id = UUID(uuidString: raw) {
        let root = Bundle.main.bundleURL.deletingLastPathComponent().deletingLastPathComponent()
        let file = root.appendingPathComponent("local/m3/custodian-\(id.uuidString).json")
        var numbers = audit.numbers
        numbers["armed"] = Double(armed.count); numbers["pending"] = Double(held.count)
        if let data = try? JSONEncoder().encode(numbers) { try? data.write(to: file, options: .atomic) }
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
    private var armed = Set<TestKey>()
    private var physical = Set<TestKey>()
    private var repairs = Set<TestKey>()
    private var intentionalShutdown = false
    private var fixturePIDs = Set<pid_t>()
    private var preferenceWindow: WindowKey?
    func enrollPreferences(_ child: TestChild, id: CGWindowID) throws {
        let key = WindowKey(pid: child.pid, id: id)
        guard binaryPath(child.pid) == binaryPath(getpid()), frontPID() == child.pid, focusedKey(child.pid) == key else {
            throw TestIssue.noFixtureFocus
        }
        try lock.withLock {
            guard children.contains(where: { $0 === child }), child.process.isRunning else { throw TestIssue.childUnavailable }
            preferenceWindow = key
        }
    }
    func foregroundIsFixture() -> Bool {
        guard let pid = frontPID(), let key = focusedKey(pid), frontPID() == pid else { return false }
        return lock.withLock { fixturePIDs.contains(pid) || preferenceWindow == key }
    }
    private var custodian: TestChild?
    private var observer: CFMachPort?
    var interrupted: Bool { lock.withLock { stopped } }
    func start(_ executable: URL, runID: String) throws {
        guard AXIsProcessTrusted(), CGPreflightPostEventAccess(), !IsSecureEventInputEnabled() else { throw TestIssue.preflight }
        let keys: CGEventFlags = [.maskCommand,.maskAlternate,.maskShift,.maskControl]
        guard CGEventSource.flagsState(.combinedSessionState).intersection(keys).isEmpty,
              !(0..<128).contains(where: { CGEventSource.keyState(.hidSystemState, key: CGKeyCode($0)) }),
              !(0..<3).contains(where: { CGEventSource.buttonState(.combinedSessionState, button: CGMouseButton(rawValue: UInt32($0))!) }) else { throw TestIssue.unsafeBaseline }
        let custodian = try TestChild(executable, ["--selftest-custodian"], environment: ["PEEKABOO_TEST_TAG": String(tag), "PEEKABOO_CLEANUP_RUN": runID])
        self.custodian = custodian
        custodian.process.terminationHandler = { [weak self] _ in
            guard let self, !lock.withLock({ intentionalShutdown }) else { return }
            abort()
            _ = verifyReleased()
        }
        _ = try custodian.ask("ledger")
        let ready = DispatchSemaphore(value: 0)
        Thread.detachNewThread { [self] in
            let mask: [CGEventType] = [.keyDown,.keyUp,.flagsChanged,.mouseMoved,.leftMouseDown,.leftMouseUp,
                .rightMouseDown,.rightMouseUp,.otherMouseDown,.otherMouseUp,.scrollWheel,.leftMouseDragged,
                .rightMouseDragged,.otherMouseDragged,.tabletPointer,.tabletProximity]
            let port = CGEvent.tapCreate(tap: .cghidEventTap, place: .headInsertEventTap, options: .defaultTap,
                eventsOfInterest: mask.reduce(0) { $0 | (1 << $1.rawValue) }, callback: { _, type, event, ref in
                    let g = Unmanaged<InputGuard>.fromOpaque(ref!).takeUnretainedValue()
                    if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput { g.abort() }
                    else if event.getIntegerValueField(.eventSourceUserData) != g.tag {
                        g.notePhysical(type, event)
                        g.abort()
                    }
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
    private func notePhysical(_ type: CGEventType, _ event: CGEvent) {
        guard [.keyDown,.keyUp,.flagsChanged].contains(type),
              let key = TestKey(rawValue: UInt16(truncatingIfNeeded: event.getIntegerValueField(.keyboardEventKeycode))) else { return }
        lock.withLock {
            if type == .keyDown || (type == .flagsChanged && event.flags.contains(key.flag)) { physical.insert(key) }
            else { physical.remove(key) }
        }
    }
    func abort() {
        lock.withLock {
            guard !stopped else { return }
            stopped = true
            for child in children.reversed() { child.stop() }
            postRelease(held.subtracting(physical), tag: tag)
        }
    }
    private func verifyReleased() -> ReleaseAudit {
        let audit = auditRelease(tag: tag) { lock.withLock { armed.subtracting(physical) } }
        lock.withLock { repairs.formUnion(audit.repaired) }
        return audit
    }
    @discardableResult func releaseHeld() -> ReleaseAudit {
        let pending = lock.withLock { held.subtracting(physical) }
        postRelease(pending, tag: tag)
        let audit = verifyReleased()
        if audit.remaining.isEmpty {
            lock.withLock { held.removeAll() }
            try? ledger([])
        }
        return audit
    }
    func close() -> [String: Double] {
        abort()
        var audit = releaseHeld()
        // Keep the crash fallback armed until the coordinator proves release.
        lock.withLock { intentionalShutdown = true }
        if let custodian, custodian.process.isRunning {
            if audit.remaining.isEmpty { _ = try? custodian.ask("disarm") }
            custodian.finishInput()
            custodian.process.waitUntilExit()
        }
        audit = verifyReleased()
        var result = audit.numbers
        result["repairCount"] = lock.withLock { Double(repairs.count) }
        result["postedKeyCount"] = lock.withLock { Double(armed.count) }
        if let observer { CFMachPortInvalidate(observer) }
        return result
    }
    func simulateFocusLoss() { lock.withLock { fixturePIDs.removeAll() } }
    func simulateCustodianCrash() { custodian?.stop() }
    @discardableResult func key(_ key: TestKey, down: Bool, sessionConfirmed: Bool = false, screenshotTool: Bool = false) throws -> UInt64 {
        try check()
        // A selection screenshot can temporarily own focus. Only release our own
        // pending keys or send Space/Escape to that system tool during its test.
        let toolOwnsInput = screenshotTool && (key == .space || key == .escape || (!down && lock.withLock { held.contains(key) })) &&
            frontPID().map { binaryPath($0) == "/System/Library/CoreServices/screencaptureui.app/Contents/MacOS/screencaptureui" } == true
        guard (foregroundIsFixture() || toolOwnsInput), !IsSecureEventInputEnabled()
            else { throw TestIssue.noFixtureFocus }
        guard key != .q || sessionConfirmed else { throw TestIssue.sessionUnavailable }
        let modifier = !key.flag.isEmpty
        if down {
            let planned = lock.withLock { held.union([key]) }
            try ledger(planned)
        }
        let (remaining, posted) = try lock.withLock {
            guard !stopped else { throw TestIssue.interrupted }
            if down { held.insert(key); armed.insert(key) } else { held.remove(key) }
            let posted = try sendKey(key, down: down, held: held, tag: tag)
            if modifier || !down { postedReceipts += modifier && !down ? 2 : 1 }
            return (held, posted)
        }
        // Re-arm the next down before posting it. A key that is still down
        // after posting its up must stay in the crash custodian's ledger.
        if !down { try ledger(key.isDown ? remaining.union([key]) : remaining) }
        return posted
    }
    func pointer(_ point: CGPoint, click: Bool, panel: CGWindowID? = nil) throws {
        try check()
        guard foregroundIsFixture(), !IsSecureEventInputEnabled()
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
