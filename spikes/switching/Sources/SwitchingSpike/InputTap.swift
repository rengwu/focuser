import AppKit
import Carbon
import SwitchingLogic

enum TapNotice: Sendable {
    case gesture(Gesture, callbackUptime: UInt64, callbackMinusRawEvent: Double?)
    case testInputHandled
    case ready(Bool), disabledByTimeout, disabledByUser, accessLost
}

// The tap thread never waits for the AppKit thread. The lock protects only the gesture and port bookkeeping.
final class InputTap: @unchecked Sendable {
    let location: CGEventTapLocation
    var testTag: Int64?
    let trigger: CGEventFlags
    private let report: @Sendable (TapNotice) -> Void
    private let lock = NSLock()
    private var session = KeySession()
    private var running = false
    private var epoch = 0
    private var loop: CFRunLoop?
    private var port: CFMachPort?

    init(location: CGEventTapLocation, trigger: CGEventFlags, report: @escaping @Sendable (TapNotice) -> Void) {
        self.location = location
        self.trigger = trigger
        self.report = report
    }
    func start() {
        guard AXIsProcessTrusted() else { stop(); report(.accessLost); return }
        let token: Int? = lock.withLock {
            guard !running else { return nil }
            running = true
            epoch += 1
            return epoch
        }
        guard let token else { return }
        let thread = Thread { [self] in install(token) }
        thread.name = "Focuser shortcut"
        thread.qualityOfService = .userInteractive
        thread.start()
    }
    func stop() {
        let (oldPort, oldLoop) = lock.withLock {
            epoch += 1
            running = false
            _ = session.interrupted()
            defer { port = nil; loop = nil }
            return (port, loop)
        }
        if let oldPort { CFMachPortInvalidate(oldPort) }
        if let oldLoop { CFRunLoopStop(oldLoop) }
    }
    func isActive(_ id: UInt64) -> Bool { lock.withLock { session.active == id } }
    func canReveal(_ id: UInt64, began: UInt64) -> Bool {
        lock.withLock { session.canReveal(id, began: began, now: now()) }
    }
    func end(_ id: UInt64) { lock.withLock { session.end(id) } }

    private func install(_ token: Int) {
        let mask = [CGEventType.keyDown, .keyUp, .flagsChanged].reduce(UInt64(0)) { $0 | (1 << $1.rawValue) }
        guard let tap = CGEvent.tapCreate(tap: location, place: .headInsertEventTap, options: .defaultTap,
            eventsOfInterest: mask, callback: { _, type, event, info in
                guard let info else { return .passUnretained(event) }
                let input = Unmanaged<InputTap>.fromOpaque(info).takeUnretainedValue()
                return input.handle(type, event) ? nil : .passUnretained(event)
            }, userInfo: Unmanaged.passUnretained(self).toOpaque()) else {
            lock.withLock { if epoch == token { running = false } }
            report(.ready(false))
            return
        }
        let runLoop = CFRunLoopGetCurrent()!
        let source = CFMachPortCreateRunLoopSource(nil, tap, 0)
        CFRunLoopAddSource(runLoop, source, .commonModes)
        let current = lock.withLock {
            guard epoch == token else { return false }
            port = tap
            loop = runLoop
            return true
        }
        if current {
            CGEvent.tapEnable(tap: tap, enable: true)
            report(.ready(CGEvent.tapIsEnabled(tap: tap)))
            CFRunLoopRun()
        }
        CFMachPortInvalidate(tap)
        CFRunLoopRemoveSource(runLoop, source, .commonModes)
        lock.withLock { if epoch == token { running = false; port = nil; loop = nil } }
    }

    private func handle(_ type: CGEventType, _ event: CGEvent) -> Bool {
        let time = now()
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            let (old, tap) = lock.withLock { (session.interrupted(), port) }
            if let old { report(.gesture(old, callbackUptime: time, callbackMinusRawEvent: nil)) }
            report(type == .tapDisabledByTimeout ? .disabledByTimeout : .disabledByUser)
            if AXIsProcessTrusted(), let tap { CGEvent.tapEnable(tap: tap, enable: true) }
            else { report(.accessLost) }
            return false
        }
        if let testTag, event.getIntegerValueField(.eventSourceUserData) != testTag { return false }
        defer {
            // Enqueue the receipt behind the corresponding gesture on the AppKit queue.
            if testTag != nil && (type == .keyUp || type == .flagsChanged) { report(.testInputHandled) }
        }
        func reportGesture(_ gesture: Gesture?) {
            guard let gesture else { return }
            let difference = Double(time) - Double(event.timestamp)
            report(.gesture(gesture, callbackUptime: time, callbackMinusRawEvent: difference))
        }
        let held = event.flags.contains(trigger)
        if type == .flagsChanged {
            let result = lock.withLock {
                if session.active != nil && IsSecureEventInputEnabled() { return session.cancel() }
                return session.flags(held: held)
            }
            reportGesture(result)
            return false
        }
        let key = ControlKey(code: event.getIntegerValueField(.keyboardEventKeycode))
        let other: CGEventFlags = trigger == .maskCommand ? .maskAlternate : .maskCommand
        let extra = !event.flags.intersection([other, .maskControl]).isEmpty || (key == .tab && event.flags.contains(.maskSecondaryFn))
        if type == .keyDown && key == .tab && held && !extra && !AXIsProcessTrusted() {
            report(.accessLost)
            return false
        }
        let secureInput = type == .keyDown && held && IsSecureEventInputEnabled()
        let response = lock.withLock {
            session.key(key, down: type == .keyDown, held: held, shift: event.flags.contains(.maskShift),
                        extra: extra, repeatKey: event.getIntegerValueField(.keyboardEventAutorepeat) != 0,
                        secureInput: secureInput)
        }
        reportGesture(response.gesture)
        return response.consume
    }
}
