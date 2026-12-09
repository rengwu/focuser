import AppKit
import Carbon
import PeekabooCore

enum TapNotice: Sendable {
    case gesture(Gesture, callbackUptime: UInt64, callbackMinusRawEvent: Double?)
    #if PEEKABOO_TESTING
    case testInputHandled
    #endif
    case watchdogDisabled
    case ready(Bool), disabledByTimeout, disabledByUser, accessLost
}

// The tap thread never waits for the AppKit thread. The lock protects only the gesture and port bookkeeping.
final class InputTap: @unchecked Sendable {
    let location: CGEventTapLocation
    #if PEEKABOO_TESTING
    var testTag: Int64?
    var omitActivityForIdleControl = false
    private var callbackSamples = (count: 0, ns: UInt64(0))
    var callbackCost: (count: Int, ns: UInt64) { lock.withLock { callbackSamples } }
    private var tracePlainTabs = false
    private var tabTrace: [(UInt64,UInt64)] = []
    func setTracing(_ enabled: Bool) -> [(UInt64,UInt64)] {
        lock.withLock {
            tracePlainTabs = enabled
            let result = tabTrace
            tabTrace.removeAll(keepingCapacity: true)
            return result
        }
    }
    private var forceStall = false
    private var controlPaused = false
    func measureWithTap(enabled: Bool) -> Bool {
        lock.withLock {
            guard running, let port else { return false }
            controlPaused = !enabled
            if CGEvent.tapIsEnabled(tap: port) != enabled { CGEvent.tapEnable(tap: port, enable: enabled) }
            return CGEvent.tapIsEnabled(tap: port) == enabled
        }
    }
    func stallNextCallback() { lock.withLock { forceStall = true } }
    #endif
    private let watchdog = DispatchSource.makeTimerSource(queue: DispatchQueue(label: "Peekaboo.tap-watchdog", qos: .userInteractive))
    private var callbackStart: UInt64?
    private var suspendedByWatchdog = false
    let keepPanelOpen: Bool
    let trigger: Shortcut
    private let report: @Sendable (TapNotice) -> Void
    private let lock = NSLock()
    private var session = KeySession()
    private var recording = false
    func setRecording(_ value: Bool) { lock.withLock { recording = value } }
    private var running = false
    private var responsiveness: NSObjectProtocol?
    private var epoch = 0
    private var loop: CFRunLoop?
    private var port: CFMachPort?
    private var mousePort: CFMachPort?
    private var clicks = PanelClicks()

    init(location: CGEventTapLocation, trigger: Shortcut, keepPanelOpen: Bool, report: @escaping @Sendable (TapNotice) -> Void) {
        self.location = location
        self.trigger = trigger
        self.keepPanelOpen = keepPanelOpen
        self.session = KeySession(shortcut: trigger, keepPanelOpen: keepPanelOpen)
        self.report = report
        watchdog.setEventHandler { [weak self] in self?.checkCallback() }
        watchdog.schedule(deadline: .distantFuture)
        watchdog.resume()
    }
    deinit { watchdog.cancel() }

    private func checkCallback() {
        let old: Gesture? = lock.withLock {
            guard let start = callbackStart, now() - start >= 250_000_000, let port, !suspendedByWatchdog else { return nil }
            suspendedByWatchdog = true
            CGEvent.tapEnable(tap: port, enable: false)
            if let mousePort { CGEvent.tapEnable(tap: mousePort, enable: false) }
            clicks = PanelClicks()
            report(.watchdogDisabled)
            return session.interrupted()
        }
        if let old { report(.gesture(old, callbackUptime: now(), callbackMinusRawEvent: nil)) }
    }
    func start() {
        guard AXIsProcessTrusted() else { stop(); report(.accessLost); return }
        let token: Int? = lock.withLock {
            guard !running else { return nil }
            running = true
            // WindowServer waits for this accessory process on every subscribed key.
            // Keep the listener responsive to input while allowing the computer to sleep.
            #if PEEKABOO_TESTING
            let useActivity = !omitActivityForIdleControl
            #else
            let useActivity = true
            #endif
            if useActivity {
                responsiveness = ProcessInfo.processInfo.beginActivity(options: .userInitiatedAllowingIdleSystemSleep,
                                                                       reason: "Respond to the global window shortcut")
            }
            epoch += 1
            return epoch
        }
        guard let token else { return }
        let thread = Thread { [self] in install(token) }
        thread.name = "Peekaboo shortcut"
        thread.qualityOfService = .userInteractive
        thread.start()
    }
    func stop() {
        let (oldPort, oldMousePort, oldLoop) = lock.withLock {
            epoch += 1
            running = false
            if let responsiveness { ProcessInfo.processInfo.endActivity(responsiveness) }
            responsiveness = nil
            _ = session.interrupted()
            clicks = PanelClicks()
            defer { port = nil; mousePort = nil; loop = nil }
            return (port, mousePort, loop)
        }
        if let oldPort { CFMachPortInvalidate(oldPort) }
        if let oldMousePort { CFMachPortInvalidate(oldMousePort) }
        if let oldLoop { CFRunLoopStop(oldLoop) }
    }
    func isActive(_ id: UInt64) -> Bool { lock.withLock { session.active == id } }
    func canReveal(_ id: UInt64, began: UInt64, delay: UInt64) -> Bool {
        lock.withLock { session.canReveal(id, began: began, now: now(), delay: delay) }
    }
    func setPanelFrames(_ frames: [CGRect], for id: UInt64) {
        lock.withLock {
            let enabled = clicks.needsTap
            if frames.isEmpty { clicks.hide(id) }
            else if running && !suspendedByWatchdog && session.active == id { clicks.show(frames, for: id) }
            session.panelVisible(!frames.isEmpty, for: id)
            if enabled != clicks.needsTap, let mousePort { CGEvent.tapEnable(tap: mousePort, enable: clicks.needsTap) }
        }
    }
    func screenshotInProgress(_ id: UInt64) -> Bool { lock.withLock { session.screenshotInProgress(for: id) } }
    func finishedScreenshot(_ id: UInt64) { lock.withLock { session.finishedScreenshot(for: id) } }
    func chooseFromClick(_ id: UInt64) -> Bool { lock.withLock { session.chooseFromClick(id) != nil } }
    @discardableResult func end(_ id: UInt64) -> Bool {
        lock.withLock {
            guard session.active == id else { return false }
            session.end(id)
            return true
        }
    }

    private func install(_ token: Int) {
        func makePort(_ types: [CGEventType], callback: CGEventTapCallBack) -> CFMachPort? {
            let mask = types.reduce(UInt64(0)) { $0 | (1 << $1.rawValue) }
            return CGEvent.tapCreate(tap: location, place: .headInsertEventTap, options: .defaultTap, eventsOfInterest: mask,
                                     callback: callback, userInfo: Unmanaged.passUnretained(self).toOpaque())
        }
        let keyboard = makePort([.keyDown, .keyUp, .flagsChanged]) { _, type, event, info in
            guard let info else { return .passUnretained(event) }
            let input = Unmanaged<InputTap>.fromOpaque(info).takeUnretainedValue()
            return input.handle(type, event, mouse: false) ? nil : .passUnretained(event)
        }
        let mouse = makePort([.leftMouseDown, .rightMouseDown, .otherMouseDown, .leftMouseUp, .rightMouseUp, .otherMouseUp]) { _, type, event, info in
            guard let info else { return .passUnretained(event) }
            let input = Unmanaged<InputTap>.fromOpaque(info).takeUnretainedValue()
            return input.handle(type, event, mouse: true) ? nil : .passUnretained(event)
        }
        guard let tap = keyboard, let mouse else {
            if let keyboard { CFMachPortInvalidate(keyboard) }
            if let mouse { CFMachPortInvalidate(mouse) }
            lock.withLock { if epoch == token { running = false } }
            report(.ready(false))
            return
        }
        CGEvent.tapEnable(tap: mouse, enable: false)
        let runLoop = CFRunLoopGetCurrent()!
        let source = CFMachPortCreateRunLoopSource(nil, tap, 0)
        let mouseSource = CFMachPortCreateRunLoopSource(nil, mouse, 0)
        CFRunLoopAddSource(runLoop, source, .commonModes)
        CFRunLoopAddSource(runLoop, mouseSource, .commonModes)
        let current = lock.withLock {
            guard epoch == token else { return false }
            port = tap
            mousePort = mouse
            loop = runLoop
            return true
        }
        if current {
            CGEvent.tapEnable(tap: tap, enable: true)
            report(.ready(CGEvent.tapIsEnabled(tap: tap)))
            CFRunLoopRun()
        }
        CFMachPortInvalidate(tap)
        CFMachPortInvalidate(mouse)
        CFRunLoopRemoveSource(runLoop, source, .commonModes)
        CFRunLoopRemoveSource(runLoop, mouseSource, .commonModes)
        lock.withLock { if epoch == token { running = false; port = nil; mousePort = nil; loop = nil } }
    }

    private func handle(_ type: CGEventType, _ event: CGEvent, mouse: Bool) -> Bool {
        let time = now()
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            #if PEEKABOO_TESTING
            if lock.withLock({ controlPaused }) { return false }
            #endif
            let interrupted: (Gesture?, CFMachPort)? = lock.withLock {
                guard running, let port, let affected = mouse ? mousePort : port else { return nil }
                // WindowServer also reports deliberate disables. The idle mouse
                // port and notifications queued before a re-enable need no recovery.
                if mouse && !clicks.needsTap { return nil }
                if type == .tapDisabledByUserInput && CGEvent.tapIsEnabled(tap: affected) { return nil }
                clicks = PanelClicks()
                if let mousePort, CGEvent.tapIsEnabled(tap: mousePort) { CGEvent.tapEnable(tap: mousePort, enable: false) }
                return (session.interrupted(), port)
            }
            guard let (old, keyboard) = interrupted else { return false }
            if let old { report(.gesture(old, callbackUptime: time, callbackMinusRawEvent: nil)) }
            report(type == .tapDisabledByTimeout ? .disabledByTimeout : .disabledByUser)
            if !AXIsProcessTrusted() { report(.accessLost) }
            else if !CGEvent.tapIsEnabled(tap: keyboard) { CGEvent.tapEnable(tap: keyboard, enable: true) }
            return false
        }
        #if PEEKABOO_TESTING
        if let testTag, event.getIntegerValueField(.eventSourceUserData) != testTag { return false }
        #endif
        lock.withLock {
            callbackStart = time
            watchdog.schedule(deadline: DispatchTime(uptimeNanoseconds: time + 250_000_000))
        }
        defer {
            lock.withLock {
                callbackStart = nil
                watchdog.schedule(deadline: .distantFuture)
                let watchdogFired = suspendedByWatchdog
                suspendedByWatchdog = false
                // A callback queued before machine sleep or process suspension can return
                // after WindowServer disabled the port, ahead of its timeout notification.
                let timestamp = event.timestamp
                let lateDelivery = timestamp > 0 && time >= timestamp && time - timestamp >= 250_000_000
                let lateReturn = now() - time >= 250_000_000
                if running, watchdogFired, let port {
                    // Both sources share this thread. A watchdog interruption ended the panel.
                    CGEvent.tapEnable(tap: port, enable: true)
                } else if running, lateDelivery || lateReturn, !mouse || clicks.needsTap,
                          let delayedPort = mouse ? mousePort : port, !CGEvent.tapIsEnabled(tap: delayedPort) {
                    CGEvent.tapEnable(tap: delayedPort, enable: true)
                }
                #if PEEKABOO_TESTING
                if !mouse && !watchdogFired {
                    callbackSamples.count += 1
                    let end = now()
                    callbackSamples.ns += end - time
                    if tracePlainTabs && type == .keyDown &&
                        event.getIntegerValueField(.keyboardEventKeycode) == ControlKey.tab.code &&
                        event.flags.intersection([.maskCommand,.maskAlternate,.maskControl,.maskShift]).isEmpty {
                        tabTrace.append((time,end))
                    }
                }
                #endif
            }
            #if PEEKABOO_TESTING
            if testTag != nil && (type == .keyUp || type == .flagsChanged) { report(.testInputHandled) }
            #endif
        }
        #if PEEKABOO_TESTING
        let stall = lock.withLock { let value = forceStall; forceStall = false; return value }
        if stall { Thread.sleep(forTimeInterval: 0.85) }
        #endif
        if lock.withLock({ suspendedByWatchdog || (!mouse && recording) }) { return false }
        func reportGesture(_ gesture: Gesture?) {
            guard let gesture else { return }
            let difference = Double(time) - Double(event.timestamp)
            report(.gesture(gesture, callbackUptime: time, callbackMinusRawEvent: difference))
        }
        if mouse {
            let down = type == .leftMouseDown || type == .rightMouseDown || type == .otherMouseDown
            let button = event.getIntegerValueField(.mouseEventButtonNumber)
            let response = lock.withLock {
                guard running, !suspendedByWatchdog else { return KeyResponse(consume: false, gesture: nil) }
                let enabled = clicks.needsTap
                let result = clicks.button(button, down: down, at: event.location, session: &session)
                if enabled != clicks.needsTap, let mousePort { CGEvent.tapEnable(tap: mousePort, enable: clicks.needsTap) }
                return result
            }
            reportGesture(response.gesture)
            return response.consume
        }
        let primary = event.flags.intersection(Shortcut.primary)
        let held = primary.contains(trigger.modifiers)
        if type == .flagsChanged {
            let secure = IsSecureEventInputEnabled()
            let result: Gesture? = lock.withLock {
                guard !suspendedByWatchdog else { return nil }
                if session.active != nil && secure { return session.cancel() }
                return session.flags(held: held)
            }
            reportGesture(result)
            return false
        }
        let key = ControlKey(code: event.getIntegerValueField(.keyboardEventKeycode))
        let extra = primary != trigger.modifiers || (key == trigger.key && event.flags.contains(.maskSecondaryFn) && Shortcut.functionNumber(key) == nil)
        if type == .keyDown && key == trigger.key && held && !extra && !AXIsProcessTrusted() {
            report(.accessLost)
            return false
        }
        let mayHandle = key == trigger.key && held && !extra
        let secureInput = type == .keyDown && (mayHandle || lock.withLock { session.active != nil }) && IsSecureEventInputEnabled()
        let response = lock.withLock {
            guard !suspendedByWatchdog else { return KeyResponse(consume: false, gesture: nil) }
            return session.key(key, down: type == .keyDown, flags: event.flags,
                        repeatKey: event.getIntegerValueField(.keyboardEventAutorepeat) != 0,
                        secureInput: secureInput)
        }
        reportGesture(response.gesture)
        return response.consume
    }
}
