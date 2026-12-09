import AppKit
import PeekabooCore

@MainActor final class Switcher: NSObject, NSApplicationDelegate {
    let panel = SwitchPanel()
    static let hiddenViewRetention: TimeInterval = 10
    private var mirrors: [SwitchPanel] = []
    private(set) var sessionPanels: [SwitchPanel] = []
    private var screens: [NSScreen] = []
    private var cursorDisplay: CGDirectDisplayID?
    let pictures = WindowPictures()
    private let reader = InventoryReader()
    private let queue = DispatchQueue(label: "Peekaboo.windows", qos: .userInteractive)
    private let tracker = FocusTracker()
    private var recency = Recency<WindowKey>()
    private var recencySeeded = false
    private var recencySampledAt: UInt64 = 0
    private var defaults = UserDefaults.standard
    private var settings = Settings()
    private(set) var preferences: Preferences?
    private var nonce: UInt64 = 0
    private var ticket: UInt64 = 0
    private var permit = WorkPermit()
    private var tokens: [NSObjectProtocol] = []
    private(set) var tap: InputTap?
    private(set) var session: UInt64?
    private var began: UInt64 = 0
    private var delay: UInt64 = 0
    private var pendingRelease: UInt64?
    private var pendingMoves: [Move] = []
    private var listed = false
    private var listedAt: UInt64?
    private var origin: ForegroundWindow?
    private var originReadAt: UInt64 = 0
    private var lastObserved: (focus: ForegroundWindow, time: UInt64)?
    private var firstMove = Move.next
    private var screen: NSScreen?
    private var targets: [WindowKey: Target] = [:]
    private(set) var selection = Selection<WindowKey>(order: [], current: nil, direction: .next)
    #if PEEKABOO_TESTING
    private(set) var worker: WorkerControl?
    var idleTag: Int64?
    var idleRun: UUID?
    #endif

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        #if PEEKABOO_TESTING
        if CommandLine.arguments.contains("--selftest-worker") {
            guard let control = WorkerControl() else { NSApp.terminate(nil); return }
            worker = control
            defaults = control.defaults
        }
        #endif
        #if PEEKABOO_TESTING
        if worker != nil || idleRun != nil {
            preferences = Preferences(defaults: defaults, services: FixturePreferenceServices())
        } else {
            preferences = Preferences(defaults: defaults, services: SystemPreferenceServices())
        }
        #else
        preferences = Preferences(defaults: defaults, services: SystemPreferenceServices())
        #endif
        preferences?.recordingChanged = { [weak self] editing in self?.tap?.setRecording(editing) }
        tracker.onOwnerChange = { [weak self] owner in
            guard let self, let origin, owner != origin.owner, !screenshotOwnsFocus(owner) else { return }
            interrupt()
        }
        tracker.onFocus = { [weak self] observation in
            let focus = observation.focus, sampledAt = observation.sampledAt
            guard let self, !screenshotOwnsFocus(focus.owner) else { return }
            updateRecency(observation.onScreen, focus: focus.window, at: sampledAt, existing: observation.existing,
                          isRetry: observation.isRetry)
            // Resolving an earlier notification's window ID only updates history.
            guard !observation.isRetry else { return }
            lastObserved = (focus, sampledAt)
            if let origin, sampledAt >= originReadAt, focus != origin { interrupt() }
        }
        pictures.held = { [weak self] id in
            guard let self else { return false }
            return session == id && panel.isVisible && tap?.isActive(id) == true
        }
        pictures.changed = { [weak self] key, image in
            self?.sessionPanels.forEach { $0.setPicture(key, image) }
        }
        bind(panel)
        #if PEEKABOO_TESTING
        pictures.trace = worker?.pictures
        #endif
        for key in Settings.Key.allCases {
            defaults.addObserver(self, forKeyPath: key.rawValue, options: [], context: nil)
        }
        tokens.append(NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.queue.async { [reader = self.reader] in reader.screensChanged() }
                self.refreshDisplays()
            }
        })
        let space = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.activeSpaceDidChangeNotification, NSWorkspace.willSleepNotification, NSWorkspace.sessionDidResignActiveNotification] {
            tokens.append(space.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated {
                    self?.interrupt()
                    if name != NSWorkspace.activeSpaceDidChangeNotification { self?.pictures.clear() }
                }
            })
        }
        tokens.append(space.addObserver(forName: NSWorkspace.didTerminateApplicationNotification, object: nil, queue: .main) { [weak self] note in
            guard let pid = (note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication)?.processIdentifier else { return }
            MainActor.assumeIsolated {
                guard let self else { return }
                self.queue.async { [reader = self.reader] in reader.forget(pid) }
            }
        })
        let distributed = DistributedNotificationCenter.default()
        tokens.append(distributed.addObserver(forName: .init("com.apple.screenIsLocked"), object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.interrupt(); self?.pictures.clear() }
        })
        tokens.append(distributed.addObserver(forName: .init("com.apple.accessibility.api"), object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.configure(); self?.preferences?.steps.refresh() }
        })
        // Seed once, before either the focus tracker or the first key-down can mutate history.
        queue.async { [weak self] in
            let onScreen = WindowKey.quartzStack(onScreenOnly: true) ?? []
            let existing = WindowKey.quartzStack(onScreenOnly: false) ?? []
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                recency = Recency(onScreen: onScreen, existing: existing)
                recencySeeded = true
                configure()
            }
        }
        #if PEEKABOO_TESTING
        worker?.listen(self, listingQueue: queue, reader: reader)
        if let idleRun { measureIdle(idleRun) }
        if worker != nil || idleRun != nil { return }
        #endif
        preferences?.firstLaunch()
    }

    private func bind(_ surface: SwitchPanel) {
        surface.onFrameChange = { [weak self] in self?.updatePanelFrames() }
        surface.onScroll = { [weak self] in self?.prioritizePictures() }
        surface.onPointer = { [weak self] key, clicked in
            guard let self, let id = session, tap?.isActive(id) == true, tap?.screenshotInProgress(id) == false else { return }
            selection.hover(key)
            sessionPanels.forEach { $0.select(key) }
            prioritizePictures()
            if clicked, tap?.chooseFromClick(id) == true { release(id, at: now()) }
        }
    }

    private func setDisplays(focused: CGDirectDisplayID?) {
        let connected = NSScreen.screens
        let ids = settings.panelPlacement.panels(available: connected.compactMap(\.displayNumber), focused: focused, cursor: cursorDisplay)
        screens = ids.compactMap { id in connected.first { $0.displayNumber == id } }
        screen = screens.first
    }

    private func preparePanels() {
        // A single panel moves with its chosen display. Only simultaneous
        // mirrors require additional windows and their backing surfaces.
        let needed = max(0, screens.count - 1)
        if mirrors.count > needed { mirrors.removeLast(mirrors.count - needed) }
        while mirrors.count < needed {
            let surface = SwitchPanel()
            bind(surface)
            mirrors.append(surface)
        }
        sessionPanels = [panel] + mirrors
    }

    private func refreshDisplays() {
        if session == nil {
            let available = max(0, NSScreen.screens.count - 1)
            if mirrors.count > available { mirrors.removeLast(mirrors.count - available) }
            return
        }
        guard let id = session, listed, tap?.isActive(id) == true else { return }
        let oldReference = screen?.displayNumber
        dismissPanel()
        setDisplays(focused: origin?.window.flatMap { targets[$0]?.displayID } ?? oldReference)
        // Refresh membership and filtering with the new display topology on the next invocation.
        if oldReference != screen?.displayNumber && settings.displayScope == .thisDisplay { interrupt(); return }
        reveal(id)
    }

    // Screenshot can briefly own focus while its interactive controls are open.
    // Keep ordinary changes of app or focused window on the usual cancel path.
    private func screenshotOwnsFocus(_ pid: pid_t?) -> Bool {
        guard let id = session, tap?.screenshotInProgress(id) == true, let pid else { return false }
        return NSRunningApplication(processIdentifier: pid)?.bundleIdentifier == "com.apple.screencaptureui"
    }

    private func observeScreenshot(_ id: UInt64, began: UInt64, sawControls: Bool = false) {
        guard session == id, let tap, tap.screenshotInProgress(id) else { return }
        let owners = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.screencaptureui")
        let pids = Set(owners.map(\.processIdentifier))
        let visible = !pids.isEmpty && (CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], 0)
            as? [[String: Any]])?.contains { row in
                guard let pid = row[kCGWindowOwnerPID as String] as? pid_t, pids.contains(pid),
                      let bounds = row[kCGWindowBounds as String] as? NSDictionary,
                      let rect = CGRect(dictionaryRepresentation: bounds) else { return false }
                return !rect.isEmpty
            } == true
        // A disabled shortcut can produce no UI. Bound the launch grace, then
        // return keyboard and outside clicks to the panel as soon as controls go away.
        if !visible && (sawControls || elapsed(began) >= 1500) {
            tap.finishedScreenshot(id)
            return
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + .milliseconds(50)) { [weak self] in
            self?.observeScreenshot(id, began: began, sawControls: sawControls || visible)
        }
    }

    private func updatePanelFrames() {
        guard let id = session, let primary = NSScreen.screens.first else { return }
        let frames = sessionPanels.compactMap(\.visibleFrame).map { frame in
            CGRect(x: frame.minX, y: primary.frame.maxY - frame.maxY, width: frame.width, height: frame.height)
        }
        tap?.setPanelFrames(frames, for: id)
    }

    func applicationDidBecomeActive(_ notification: Notification) {
        // Returning from Privacy & Security can deliver activation before
        // its distributed notification. Install the tap with the current grant.
        if preferences != nil { configure() }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        preferences?.showSettings()
        return false
    }

    nonisolated override func observeValue(forKeyPath keyPath: String?, of object: Any?, change: [NSKeyValueChangeKey: Any]?, context: UnsafeMutableRawPointer?) {
        Task { @MainActor in self.configure() }
    }

    private func configure() {
        let previousExclusions = settings.excludedBundleIDs
        settings = Settings(defaults: defaults)
        if session == nil && settings.panelPlacement != .allDisplays { mirrors.removeAll() }
        if !settings.showPictures { pictures.clear() }
        preferences?.item.isVisible = !settings.hideMenuBarIcon
        #if PEEKABOO_TESTING
        if worker?.preferencesOnly == true { return }
        #endif
        let trigger = settings.shortcut
        let granted = AXIsProcessTrusted()
        if !granted || tap?.trigger != trigger || tap?.keepPanelOpen != settings.keepPanelOpen || previousExclusions != settings.excludedBundleIDs {
            interrupt()
            nonce &+= 1
            tap?.stop()
            tap = nil
            #if PEEKABOO_TESTING
            worker?.installed = false
            worker?.blockedMain.use(nil)
            #endif
        }
        guard recencySeeded else { return }
        guard granted else { tracker.stop(); return }
        guard tap == nil else { return }
        let generation = nonce
        let excluded = settings.excludedBundleIDs
        let listingQueue = queue, inventoryReader = reader
        #if PEEKABOO_TESTING
        let injectedDelay = worker?.listingDelay
        #endif
        let newTap = InputTap(location: .cgSessionEventTap, trigger: trigger, keepPanelOpen: settings.keepPanelOpen) { [weak self] notice in
            let work: WorkPermit?
            if case .gesture(.begin, _, _) = notice { work = WorkPermit() } else { work = nil }
            DispatchQueue.main.async {
                guard let self, self.nonce == generation else { work?.cancel(); return }
                self.handle(notice, listing: work)
            }
            guard let work else { return }
            // Key-down dispatches the inventory directly. AppKit can be busy handling a prior focus change.
            listingQueue.async { [weak self] in
                guard work.active else { return }
                #if PEEKABOO_TESTING
                if let ms = injectedDelay?.take(), ms > 0 { Thread.sleep(forTimeInterval: Double(ms)/1000) }
                #endif
                let start = now()
                let inventory = inventoryReader.read(excluded: excluded) { [weak self] stack, focus in
                    // Learn from the press even if the session ends before AX admission finishes.
                    DispatchQueue.main.async { [weak self] in
                        self?.updateRecency(stack, focus: focus, at: start)
                    }
                }
                work.publish(FinishedListing(inventory: inventory, completed: now(), started: start))
                DispatchQueue.main.async { self?.acceptListing(work) }
            }
        }
        #if PEEKABOO_TESTING
        newTap.testTag = worker?.tag ?? idleTag
        newTap.omitActivityForIdleControl = idleRun != nil && CommandLine.arguments.contains("--idle-control")
        worker?.blockedMain.use(newTap)
        #endif
        newTap.setRecording(preferences?.settings?.shortcut.recording == true)
        tap = newTap
        tracker.start()
        newTap.start()
    }

    func applicationWillTerminate(_ notification: Notification) {
        interrupt()
        tap?.stop()
        tracker.stop()
        for key in Settings.Key.allCases { defaults.removeObserver(self, forKeyPath: key.rawValue) }
    }

    private func interrupt() {
        permit.cancel()
        if let id = session { tap?.end(id); cancel() }
    }

    private func handle(_ notice: TapNotice, listing: WorkPermit?) {
        switch notice {
        case .accessLost: configure()
        case .disabledByUser, .disabledByTimeout, .watchdogDisabled:
            #if PEEKABOO_TESTING
            if case .disabledByTimeout = notice { worker?.timeouts += 1 }
            if case .watchdogDisabled = notice { worker?.watchdogs += 1 }
            #endif
            interrupt()
        case .ready(let installed):
            #if PEEKABOO_TESTING
            worker?.installed = installed
            #endif
            if !installed { tap?.stop(); tap = nil }
        #if PEEKABOO_TESTING
        case .testInputHandled: worker?.inputReceipts += 1
        #endif
        case let .gesture(event, uptime, _):
            switch event {
            case let .begin(id, direction): if let listing { begin(id, direction, uptime, listing) }
            case let .cancel(id): if id == session { cancel() }
            case let .choose(id): release(id, at: uptime)
            case let .interactiveScreenshot(id): observeScreenshot(id, began: uptime)
            case let .move(id, direction):
                guard id == session, pendingRelease == nil else { return }
                if listed { move(direction) } else { pendingMoves.append(direction) }
                #if PEEKABOO_TESTING
                if panel.isVisible {
                    sessionPanels.forEach { $0.flush() }
                    worker?.moveMs.append(elapsed(uptime))
                }
                #endif
            }
        }
    }

    private func begin(_ id: UInt64, _ direction: Move, _ uptime: UInt64, _ work: WorkPermit) {
        interrupt()
        ticket &+= 1
        let currentTicket = ticket
        permit = work
        firstMove = direction
        session = id
        began = uptime
        cursorDisplay = NSScreen.screens.first { $0.frame.contains(NSEvent.mouseLocation) }?.displayNumber
        if settings.shortcut.staysOpen {
            // An unanswered inventory must not leave a lone shortcut latched indefinitely.
            DispatchQueue.main.asyncAfter(deadline: .init(uptimeNanoseconds: uptime + 1_000_000_000)) { [weak self] in
                guard let self, permit === work, session == id, !listed, pendingRelease == nil else { return }
                acceptListing(work)
                if session == id && !listed { failedPresentation(id) }
            }
        }
        delay = settings.shortcut.staysOpen ? 0 : UInt64(settings.panelDelayMilliseconds) * 1_000_000
        #if PEEKABOO_TESTING
        worker?.current = TestSample()
        worker?.pictures.begin(at: uptime)
        #endif
        DispatchQueue.main.asyncAfter(deadline: .init(uptimeNanoseconds: uptime + delay)) { [weak self] in
            guard let self, ticket == currentTicket else { return }
            reveal(id)
        }
    }

    private func acceptListing(_ work: WorkPermit) {
        guard work === permit, let id = session, !listed, let result = work.takeListing() else { return }
        listedAt = result.completed
        let foreground = ForegroundWindow(owner: result.inventory.front, window: result.inventory.focused)
        origin = foreground
        originReadAt = result.started
        if frontPID() != foreground.owner || (lastObserved.map { $0.time >= result.started && $0.focus != foreground } == true) {
            interrupt()
            return
        }
        #if PEEKABOO_TESTING
        worker?.current.listingMs = Double(result.completed - result.started) / 1e6
        worker?.current.inventoryCount = result.inventory.targets.count
        worker?.current.stages = result.inventory.stages
        #endif
        // A quick release on a busy main thread can take the result before the stack callback runs.
        updateRecency(result.inventory.onScreen, focus: foreground.window, at: result.started)
        completeListing(result.inventory, firstMove, id, sampledAt: result.started)
    }

    private func updateRecency(_ onScreen: [WindowKey], focus: WindowKey?, at time: UInt64,
                               existing: [WindowKey]? = nil, isRetry: Bool = false) {
        // AX events and shortcut listings finish on independent queues.
        guard time > recencySampledAt else { return }
        recencySampledAt = time
        if let existing { recency.prune(existing: Set(existing)) }
        recency.observe(onScreen: onScreen, focused: focus)
        #if PEEKABOO_TESTING
        worker?.recordRecency(onScreen, focus: focus, isRetry: isRetry)
        #endif
    }

    private func completeListing(_ inventory: WindowInventory, _ direction: Move, _ id: UInt64, sampledAt: UInt64) {
        setDisplays(focused: inventory.focusedDisplay)
        let display = screen?.displayNumber
        var admitted: [WindowKey] = []
        for target in inventory.targets where settings.displayScope.includes(target.displayID, active: display) {
            #if PEEKABOO_TESTING
            if let worker, !worker.owns(target.key.pid), !(target.key.pid == getpid() && OwnWindows.shared.state(target.key.id) != nil) { continue }
            #endif
            targets[target.key] = target
            admitted.append(target.key)
        }
        // A newer focus sample can finish during AX admission. Apply older discoveries
        // only to this frozen list.
        var sessionHistory = recency
        if sampledAt < recencySampledAt { sessionHistory.observe(onScreen: inventory.onScreen, focused: nil) }
        selection = Selection(order: sessionHistory.listedOrder(admitted), current: inventory.focused, direction: direction)
        pictures.prune(Set(targets.keys))
        listed = true
        for direction in pendingMoves { move(direction) }
        pendingMoves.removeAll()
        if let pendingRelease { choose(at: pendingRelease) } else { reveal(id) }
    }

    private func move(_ direction: Move) {
        var layout = panel.layout
        if layout == nil, direction == .above || direction == .below, let screen {
            let sizes = selection.order.compactMap { targets[$0]?.size }
            layout = PanelLayout(windowSizes: sizes, preferredPictureHeight: settings.pictureHeight,
                showPictures: settings.showPictures, visibleFrame: screen.visibleFrame)
        }
        selection.move(direction, layout: layout)
        if panel.isVisible { sessionPanels.forEach { $0.select(selection.selected) }; prioritizePictures() }
    }

    private func failedPresentation(_ id: UInt64) {
        // If Return or Escape already ended ownership on the tap thread, its queued
        // gesture still needs to choose or cancel on the main thread.
        if let tap, (tap.trigger.staysOpen || (tap.keepPanelOpen && panel.isVisible)), tap.end(id) { cancel() }
        else { dismissPanel() }
    }

    private func reveal(_ id: UInt64) {
        guard session == id, listed, !panel.isVisible, pendingRelease == nil,
              let tap, tap.isActive(id) else { return }
        #if PEEKABOO_TESTING
        let drawingStarted = now()
        defer { worker?.current.frameMainMs += elapsed(drawingStarted) }
        #endif
        guard selection.selected != nil, !screens.isEmpty else {
            failedPresentation(id)
            return
        }
        let enabled = settings.showPictures && pictures.permitted
        if !enabled { pictures.clear() }
        // Use the remainder of the reveal delay for offscreen layout. A release
        // interrupts preparation and only an active session can order a window.
        if panel.layout == nil {
            preparePanels()
            let ordered = selection.order.compactMap { targets[$0] }
            for (surface, display) in zip(sessionPanels, screens) {
                guard surface.prepare(ordered, screen: display, settings: settings, cached: pictures.image,
                                      held: { tap.isActive(id) }) else { failedPresentation(id); return }
            }
        }
        guard tap.canReveal(id, began: began, delay: delay) else { return }
        var sizes: [WindowKey: CGSize] = [:]
        for (surface, display) in zip(sessionPanels, screens) {
            guard surface.present(selection.selected, held: { tap.isActive(id) }), let layout = surface.layout else {
                failedPresentation(id)
                return
            }
            if enabled {
                let scale = display.backingScaleFactor
                for (key, tile) in zip(selection.order, layout.tiles) {
                    let pixels = CGSize(width: tile.picture.width * scale, height: tile.picture.height * scale)
                    let prior = sizes[key] ?? .zero
                    sizes[key] = CGSize(width: max(prior.width, pixels.width), height: max(prior.height, pixels.height))
                }
            }
        }
        #if PEEKABOO_TESTING
        worker?.current.panelMs = elapsed(began)
        worker?.current.peak = footprint() ?? 0
        worker?.pictures.reveal(order: selection.order, selected: selection.selected,
                                hits: selection.order.filter { pictures.image($0) != nil })
        #endif
        guard enabled else { return }
        pictures.start(id, sizes: sizes, visible: visibleByPriority)
    }

    private var visibleByPriority: [WindowKey] {
        guard sessionPanels.count > 1 else { return panel.visibleByPriority }
        var seen = Set<WindowKey>()
        return sessionPanels.flatMap(\.visibleByPriority).filter { seen.insert($0).inserted }
    }
    private func prioritizePictures() {
        if session != nil, panel.isVisible { pictures.prioritize(visibleByPriority) }
    }

    private func release(_ id: UInt64, at uptime: UInt64) {
        guard session == id else { return }
        dismissPanel()
        if listed { choose(at: uptime); return }
        pendingRelease = uptime
        acceptListing(permit)
        guard session == id else { return }
        let currentTicket = ticket
        DispatchQueue.main.asyncAfter(deadline: .init(uptimeNanoseconds: uptime + 150_000_000)) { [weak self] in
            guard let self, session == id, ticket == currentTicket, pendingRelease != nil else { return }
            acceptListing(permit)
            if session == id { choose(at: uptime) }
        }
    }

    private func dismissPanel() {
        pictures.stop()
        #if PEEKABOO_TESTING
        worker?.pictures.dismiss()
        #endif
        sessionPanels.forEach { $0.close() }
        if let id = session { tap?.setPanelFrames([], for: id) }
    }
    private func clearSession() {
        dismissPanel()
        sessionPanels.removeAll(); screens.removeAll(); screen = nil
        session = nil; pendingRelease = nil; listed = false; listedAt = nil; origin = nil
        targets.removeAll(keepingCapacity: true)
        selection = Selection(order: [], current: nil, direction: .next)
        pendingMoves.removeAll(keepingCapacity: true)
        if panel.hasTileViews || !mirrors.isEmpty {
            // Keep the backing surfaces across rapid switches. Once switching
            // stops, only the bounded picture cache needs to survive.
            let ended = ticket
            DispatchQueue.main.asyncAfter(deadline: .now() + Self.hiddenViewRetention) { [weak self] in
                guard let self, ticket == ended, session == nil else { return }
                panel.discardHiddenViews()
                mirrors.forEach { $0.discardHiddenViews() }
                mirrors.removeAll()
            }
        }
    }
    private func cancel() {
        permit.cancel()
        #if PEEKABOO_TESTING
        worker?.current.canceled = true
        worker?.finish()
        #endif
        clearSession()
    }
    private func choose(at uptime: UInt64) {
        let target = selection.selected.flatMap { targets[$0] }
        #if PEEKABOO_TESTING
        worker?.current.selected = target?.key.id ?? 0
        worker?.current.releaseToListMs = elapsed(uptime)
        worker?.current.finishedRelativeToReleaseMs = listedAt.map { (Double($0) - Double(uptime))/1e6 } ?? -1
        #endif
        let receivedInTime = listedAt.map { $0 <= uptime + 150_000_000 } ?? false
        let lateDelivery = elapsed(uptime) > 150
        let requiredOrigin = origin
        clearSession()
        guard receivedInTime, elapsed(uptime) < 300, !lateDelivery || requiredOrigin?.window != nil, let target else {
            permit.cancel()
            #if PEEKABOO_TESTING
            worker?.current.failure = elapsed(uptime) >= 150 ? 1 : 2
            worker?.current.rejected = true; worker?.finish()
            #endif
            return
        }
        let excluded = settings.excludedBundleIDs, permission = permit
        #if PEEKABOO_TESTING
        permission.allowedFront = worker?.pids
        permission.requestGate = worker?.requestGate
        let makeKey = worker == nil || !CommandLine.arguments.contains("--make-key=off")
        let measurement = worker?.current
        #else
        let makeKey = true
        #endif
        queue.async { [weak self, reader] in
            let result = reader.focus(target, makeKey: makeKey, excluded: excluded, permit: permission,
                                      requiredOrigin: requiredOrigin,
                                      deadline: min(now() + 150_000_000, uptime + 300_000_000))
            #if PEEKABOO_TESTING
            let latency = elapsed(uptime)
            #endif
            let verifiedAt = now()
            let onScreen = result.verified ? WindowKey.quartzStack(onScreenOnly: true) ?? [] : []
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                if result.verified && permission.active { updateRecency(onScreen, focus: target.key, at: verifiedAt) }
                #if PEEKABOO_TESTING
                if var sample = measurement {
                    sample.failure = result.reason.rawValue
                    sample.requested = result.requested; sample.verified = result.verified; sample.rejected = !result.verified
                    sample.focusMs = result.verified ? latency : -1
                    worker?.finish(sample)
                }
                #endif
            }
        }
    }
}
extension NSScreen {
    var displayNumber: CGDirectDisplayID? { (deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value }
}
