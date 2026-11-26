import AppKit
import Carbon
import SwitchingLogic

@MainActor final class Spike: NSObject, NSApplicationDelegate, NSMenuDelegate {
    let metrics = Metrics()
    let pictures = Pictures()
    let panel = SwitchPanel()
    let tracker = FocusTracker()
    lazy var audit = AuditWindow()
    var recency = Recency<WindowKey>()
    var status: NSStatusItem!
    var tap: InputTap!
    var textStatus = "Shortcut inactive"
    var usePictures = true
    var thisDisplay = false
    var shortcut = "command"
    var location = "session"
    var session: UInt64?
    var sample: Sample?
    var began: UInt64 = 0
    var revealed: UInt64?
    var selectedAtReveal: WindowKey?
    var screen: NSScreen?
    var targets: [WindowKey: Target] = [:]
    var selection = Selection<WindowKey>(order: [], current: nil, direction: .next)
    var testWorker: WorkerControl?
    var safetyTimer: Timer?
    var workspaceTokens: [NSObjectProtocol] = []
    var lockToken: NSObjectProtocol?

    func applicationDidFinishLaunching(_ notification: Notification) {
        let args = CommandLine.arguments.dropFirst()
        var makeKeyOption = "on"
        for arg in args {
            if arg.hasPrefix("--tap=") { location = String(arg.dropFirst(6)) }
            if arg.hasPrefix("--shortcut=") { shortcut = String(arg.dropFirst(11)) }
            if arg.hasPrefix("--make-key=") { makeKeyOption = String(arg.dropFirst("--make-key=".count)) }
        }
        let locations: [String: CGEventTapLocation] = ["hid": .cghidEventTap, "session": .cgSessionEventTap, "annotated": .cgAnnotatedSessionEventTap]
        guard let tapLocation = locations[location], ["command", "option"].contains(shortcut),
              ["on", "off"].contains(makeKeyOption) else {
            NSApp.terminate(nil)
            return
        }
        tap = InputTap(location: tapLocation, trigger: shortcut == "command" ? .maskCommand : .maskAlternate) { [weak self] notice in
            DispatchQueue.main.async { self?.handle(notice) }
        }
        if args.contains("--selftest-worker") {
            guard let control = WorkerControl() else { NSApp.terminate(nil); return }
            testWorker = control
            tap.testTag = control.tag
            usePictures = false
        }
        status = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        status.button?.title = "Focuser"
        let menu = NSMenu()
        menu.delegate = self
        status.menu = menu
        tracker.onFocus = { [weak self] key in self?.recency.focused(key) }
        panel.onPointer = { [weak self] key, click in
            guard let self, let session, tap.isActive(session) else { return }
            selection.hover(key)
            panel.select(key)
            pictures.prioritize(key)
            if click { tap.end(session); finish(choose: true, released: now()) }
        }
        pictures.eligible = { [weak self] id in
            guard let self else { return false }
            return session == id && tap.isActive(id) && panel.isVisible && usePictures && metrics.run.screenGranted
        }
        pictures.startingDiscovery = { [weak self] in self?.sample?.discoveries += 1 }
        pictures.submitted = { [weak self] outstanding in
            guard let self else { return }
            sample?.captureRequests += 1
            if outstanding > (sample?.peakOutstandingShots ?? 0) { sample?.peakOutstandingShots = outstanding }
        }
        pictures.discovered = { [weak self] ms in self?.sample?.discoveryMs = ms }
        pictures.received = { [weak self] key, image in self?.received(key, image) }
        pictures.evicted = { [weak self] key in self?.panel.update(key, nil) }
        for name in [NSWorkspace.activeSpaceDidChangeNotification, NSWorkspace.willSleepNotification,
                     NSWorkspace.sessionDidResignActiveNotification] {
            workspaceTokens.append(NSWorkspace.shared.notificationCenter.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.interrupt() }
            })
        }
        lockToken = DistributedNotificationCenter.default().addObserver(forName: .init("com.apple.screenIsLocked"),
            object: nil, queue: .main) { [weak self] _ in MainActor.assumeIsolated { self?.interrupt() } }
        metrics.run.tapLocation = tapLocation.rawValue
        metrics.run.usesOption = shortcut == "option"
        metrics.run.makeKeyEnabled = makeKeyOption == "on"
        refreshPermissions()
        if metrics.run.axGranted {
            _ = recency.reconcile(WindowInventory.read().targets.map(\.key))
            tracker.sync()
        }
        testWorker?.listen(self)
        metrics.run.idleFootprint = footprint()
        metrics.save()
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        let health = metrics.writeFailed ? "Metrics file unavailable" : textStatus
        menu.addItem(withTitle: "\(health) · \(location) · \(shortcut)", action: nil, keyEquivalent: "")
        menu.addItem(withTitle: "Accessibility \(AXIsProcessTrusted() ? "on" : "off") · Screen Recording \(CGPreflightScreenCaptureAccess() ? "on" : "off")", action: nil, keyEquivalent: "")
        menu.addItem(.separator())
        func add(_ title: String, _ action: Selector) -> NSMenuItem {
            let item = menu.addItem(withTitle: title, action: action, keyEquivalent: "")
            item.target = self
            return item
        }
        _ = add("Window list", #selector(windowList))
        _ = add("Recheck permissions", #selector(recheck))
        add("This display only", #selector(toggleDisplay)).state = thisDisplay ? .on : .off
        add("Show pictures", #selector(togglePictures)).state = usePictures ? .on : .off
        _ = add("Clear picture cache", #selector(clearPictures))
        _ = add("Measure idle memory", #selector(recordIdle))
        _ = add("Busy main thread for 2 seconds", #selector(busy))
        _ = add("Quit", #selector(quit))
    }
    @objc func windowList() { audit.show(thisDisplay: thisDisplay) }
    @objc func toggleDisplay() { thisDisplay.toggle() }
    @objc func recheck() { refreshPermissions() }
    @objc func togglePictures() { usePictures.toggle(); if !usePictures { clearPictures() } }
    @objc func clearPictures() { pictures.stop(); pictures.clear() }
    @objc func recordIdle() {
        if let bytes = footprint() { metrics.run.idleCheckpoints.append(bytes) }
        metrics.save()
    }
    @objc func busy() { Thread.sleep(forTimeInterval: 2) }
    @objc func quit() { NSApp.terminate(nil) }

    func refreshPermissions() {
        metrics.run.axGranted = AXIsProcessTrusted()
        metrics.run.screenGranted = CGPreflightScreenCaptureAccess()
        if !metrics.run.screenGranted { clearPictures() }
        if metrics.run.axGranted { tap.start() }
        else {
            tap.stop()
            interrupt()
            metrics.run.tapInstalled = false
            textStatus = "Accessibility required"
        }
        tracker.start()
        metrics.save()
    }
    func applicationWillTerminate(_ notification: Notification) {
        tap?.stop()
        interrupt()
        metrics.save()
    }
    func interrupt() {
        if let session { tap.end(session); finish(choose: false, released: now()) }
        pictures.clear()
    }

    func handle(_ notice: TapNotice) {
        switch notice {
        case .testInputHandled: testWorker?.inputReceipts += 1
        case let .ready(installed):
            metrics.run.tapInstalled = installed
            textStatus = installed ? "Shortcut ready" : "Tap unavailable"
            metrics.save()
        case .disabledByTimeout: metrics.run.tapTimeouts += 1; metrics.save()
        case .disabledByUser: metrics.run.tapUserDisables += 1; metrics.save()
        case .accessLost: refreshPermissions()
        case let .gesture(event, uptime, callbackMinusRawEvent):
            switch event {
            case let .begin(id, direction):
                begin(id, direction, uptime)
                sample?.beginCallbackMinusRawEvent = callbackMinusRawEvent
            case let .move(id, direction):
                guard session == id else { return }
                selection.move(direction, columns: panel.isVisible ? panel.columns : 1)
                panel.select(selection.selected)
                pictures.prioritize(selection.selected)
            case let .cancel(id):
                if session == id { finish(choose: false, released: uptime, callbackMinusRawEvent: callbackMinusRawEvent) }
            case let .choose(id):
                if session == id { finish(choose: true, released: uptime, callbackMinusRawEvent: callbackMinusRawEvent) }
            }
        }
    }

    func begin(_ id: UInt64, _ direction: Move, _ uptime: UInt64) {
        if session != nil { finish(choose: false, released: uptime) }
        session = id
        began = uptime
        let start = now()
        let inventory = WindowInventory.read()
        sample = Sample(session: id)
        sample?.listingMs = elapsed(start)
        let scoped = inventory.scopedTargets(thisDisplay: thisDisplay).filter { testWorker?.owns($0.key.pid) ?? true }
        sample?.windowCount = scoped.count
        if let current = inventory.focused { recency.focused(current) }
        targets = Dictionary(scoped.map { ($0.key, $0) }, uniquingKeysWith: { first, _ in first })
        let ordered = recency.reconcile(inventory.targets.map(\.key)).filter { targets[$0] != nil }
        selection = Selection(order: ordered, current: inventory.focused, direction: direction)
        screen = inventory.screen
        pictures.prune(Set(ordered))
        metrics.run.screenGranted = CGPreflightScreenCaptureAccess()
        sample?.picturesEnabled = usePictures && metrics.run.screenGranted
        if !metrics.run.screenGranted { pictures.clear() }
        let deadline = DispatchTime(uptimeNanoseconds: uptime + KeySession.revealDelay)
        DispatchQueue.main.asyncAfter(deadline: deadline) { [weak self] in self?.show(id) }
        safetyTimer = Timer.scheduledTimer(withTimeInterval: 0.2, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.checkActiveSession(id) }
        }
    }
    func checkActiveSession(_ id: UInt64) {
        guard session == id, tap.isActive(id) else { return }
        if !AXIsProcessTrusted() { refreshPermissions(); return }
        if IsSecureEventInputEnabled() || !CGEventSource.flagsState(.combinedSessionState).contains(tap.trigger) {
            // A missed release cannot safely commit a stale target.
            tap.end(id)
            finish(choose: false, released: now())
        } else if metrics.run.screenGranted && !CGPreflightScreenCaptureAccess() {
            metrics.run.screenGranted = false
            clearPictures()
        }
    }
    func show(_ id: UInt64) {
        guard session == id, tap.canReveal(id, began: began), let screen, selection.selected != nil else { return }
        let ordered = selection.order.compactMap { targets[$0] }
        sample?.cacheHits = ordered.filter { pictures.image($0.key) != nil }.count
        let presented = panel.show(ordered, selected: selection.selected, on: screen, cached: pictures.image,
                                   stillHeld: { tap.isActive(id) })
        guard presented else { return }
        revealed = now()
        selectedAtReveal = selection.selected
        sample?.panelMs = elapsed(began)
        measurePeak()
        if usePictures && metrics.run.screenGranted {
            pictures.start(id, order: selection.order, selected: selection.selected, box: panel.pixelBox)
        }
    }
    func received(_ key: WindowKey, _ image: CGImage?) {
        guard let revealed else { return }
        panel.update(key, image)
        if image != nil {
            sample?.freshPictures += 1
            let delay = elapsed(revealed)
            if sample?.freshPictures == 1 { sample?.firstPictureMs = delay }
            if sample?.freshPictures == 5 { sample?.firstFiveMs = delay }
            if key == selectedAtReveal { sample?.selectedPictureMs = delay }
            if sample?.freshPictures == targets.count { sample?.allPicturesMs = delay }
        } else { sample?.captureErrors += 1 }
        measurePeak()
    }
    func measurePeak() {
        if let memory = footprint(), memory > (sample?.peakFootprint ?? 0) { sample?.peakFootprint = memory }
    }
    func finish(choose: Bool, released: UInt64, callbackMinusRawEvent: Double? = nil) {
        safetyTimer?.invalidate()
        safetyTimer = nil
        let target = selection.selected.flatMap { targets[$0] }
        session = nil
        pictures.stop()
        panel.close()
        revealed = nil
        sample?.canceled = !choose
        sample?.endCallbackMinusRawEvent = callbackMinusRawEvent
        if callbackMinusRawEvent != nil, released >= began { sample?.callbackIntervalNs = released - began }
        if choose, let target { verifyFocus(target, released) }
        sample?.cacheBytes = pictures.bytes
        sample?.endFootprint = footprint()
        if let sample { metrics.run.samples.append(sample) }
        sample = nil
        targets.removeAll()
        selection = Selection(order: [], current: nil, direction: .next)
        metrics.save()
    }
    func verifyFocus(_ target: Target, _ released: UInt64) {
        if let testWorker, !testWorker.owns(frontPID()) { sample?.focusRejected = true; return }
        guard WindowInventory.validate(target) else { sample?.focusRejected = true; return }
        func matches() -> Bool {
            frontPID() == target.key.pid && focusedKey(target.key.pid) == target.key && frontPID() == target.key.pid
        }
        if !matches() {
            sample?.focusRequested = true
            guard WindowInventory.requestFocus(target, makeKey: metrics.run.makeKeyEnabled) else {
                sample?.focusRejected = true
                return
            }
            let end = now() + 150_000_000
            while !matches(), now() < end { Thread.sleep(forTimeInterval: 0.005) }
        }
        guard matches() else { sample?.focusRejected = true; return }
        sample?.focusVerified = true
        sample?.releaseToVerifiedMs = elapsed(released)
        recency.focused(target.key)
    }
}

if CommandLine.arguments.contains("--selftest-custodian") { runCustodian(); exit(0) }
if let arg = CommandLine.arguments.first(where: { $0.hasPrefix("--selftest=") }),
   let id = UUID(uuidString: String(arg.dropFirst("--selftest=".count))) {
    exit(runSelfTest(id))
}
let application = NSApplication.shared
let delegate = Spike()
application.delegate = delegate
application.run()
