import AppKit
import FocuserCore

@MainActor final class Switcher: NSObject, NSApplicationDelegate {
    let panel = SwitchPanel()
    private let reader = InventoryReader()
    private let queue = DispatchQueue(label: "Focuser.windows", qos: .userInteractive)
    private let tracker = FocusTracker()
    private var recency = Recency<WindowKey>()
    private var defaults = UserDefaults.standard
    private var settings = Settings()
    private var status: NSStatusItem?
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
    private var origin: WindowKey?
    private var firstMove = Move.next
    private var screen: NSScreen?
    private var targets: [WindowKey: Target] = [:]
    private(set) var selection = Selection<WindowKey>(order: [], current: nil, direction: .next)
    #if FOCUSER_TESTING
    private(set) var worker: WorkerControl?
    var idleTag: Int64?
    var idleRun: UUID?
    #endif

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        #if FOCUSER_TESTING
        if CommandLine.arguments.contains("--selftest-worker") {
            guard let control = WorkerControl() else { NSApp.terminate(nil); return }
            worker = control
            defaults = control.defaults
        }
        #endif
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        item.button?.title = "Focuser"
        let menu = NSMenu()
        menu.addItem(withTitle: "Quit Focuser", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q").target = NSApp
        item.menu = menu
        status = item
        tracker.onFocus = { [weak self] key in self?.recency.focused(key) }
        panel.onPointer = { [weak self] key, clicked in
            guard let self, let id = session, tap?.isActive(id) == true else { return }
            selection.hover(key)
            panel.select(key)
            if clicked { tap?.end(id); release(id, at: now()) }
        }
        for key in Settings.Key.allCases {
            defaults.addObserver(self, forKeyPath: key.rawValue, options: [], context: nil)
        }
        tokens.append(NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.queue.async { [reader = self.reader] in reader.screensChanged() }
            }
        })
        let space = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.activeSpaceDidChangeNotification, NSWorkspace.willSleepNotification, NSWorkspace.sessionDidResignActiveNotification] {
            tokens.append(space.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.interrupt() }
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
            MainActor.assumeIsolated { self?.interrupt() }
        })
        tokens.append(distributed.addObserver(forName: .init("com.apple.accessibility.api"), object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.configure() }
        })
        configure()
        #if FOCUSER_TESTING
        worker?.listen(self)
        if let idleRun { measureIdle(idleRun) }
        #endif
    }

    nonisolated override func observeValue(forKeyPath keyPath: String?, of object: Any?, change: [NSKeyValueChangeKey: Any]?, context: UnsafeMutableRawPointer?) {
        Task { @MainActor in self.configure() }
    }

    private func configure() {
        let previousExclusions = settings.excludedBundleIDs
        settings = Settings(defaults: defaults)
        status?.isVisible = !settings.hideMenuBarIcon
        let trigger: CGEventFlags = settings.shortcut == .commandTab ? .maskCommand : .maskAlternate
        let granted = AXIsProcessTrusted()
        if !granted || tap?.trigger != trigger || previousExclusions != settings.excludedBundleIDs {
            interrupt()
            nonce &+= 1
            tap?.stop()
            tap = nil
            #if FOCUSER_TESTING
            worker?.installed = false
            worker?.blockedMain.use(nil)
            #endif
        }
        guard granted else { tracker.stop(); return }
        guard tap == nil else { return }
        let generation = nonce
        let excluded = settings.excludedBundleIDs
        let listingQueue = queue, inventoryReader = reader
        #if FOCUSER_TESTING
        let injectedDelay = worker?.listingDelay
        #endif
        let newTap = InputTap(location: .cgSessionEventTap, trigger: trigger) { [weak self] notice in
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
                #if FOCUSER_TESTING
                if let ms = injectedDelay?.take(), ms > 0 { Thread.sleep(forTimeInterval: Double(ms)/1000) }
                #endif
                let start = now()
                let inventory = inventoryReader.read(excluded: excluded)
                work.publish(FinishedListing(inventory: inventory, completed: now(), started: start))
                DispatchQueue.main.async { self?.acceptListing(work) }
            }
        }
        #if FOCUSER_TESTING
        newTap.testTag = worker?.tag ?? idleTag
        newTap.omitActivityForIdleControl = idleRun != nil && CommandLine.arguments.contains("--idle-control")
        worker?.blockedMain.use(newTap)
        #endif
        tap = newTap
        tracker.start()
        queue.async { [weak self, reader] in
            let order = reader.read(excluded: excluded).targets.map(\.key)
            DispatchQueue.main.async { [weak self] in
                guard let self, nonce == generation, session == nil else { return }
                _ = recency.reconcile(order)
            }
        }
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
            #if FOCUSER_TESTING
            if case .disabledByTimeout = notice { worker?.timeouts += 1 }
            if case .watchdogDisabled = notice { worker?.watchdogs += 1 }
            #endif
            interrupt()
        case .ready(let installed):
            #if FOCUSER_TESTING
            worker?.installed = installed
            #endif
            if !installed { tap?.stop(); tap = nil }
        #if FOCUSER_TESTING
        case .testInputHandled: worker?.inputReceipts += 1
        #endif
        case let .gesture(event, uptime, _):
            switch event {
            case let .begin(id, direction): if let listing { begin(id, direction, uptime, listing) }
            case let .cancel(id): if id == session { cancel() }
            case let .choose(id): release(id, at: uptime)
            case let .move(id, direction):
                guard id == session, pendingRelease == nil else { return }
                if listed { move(direction) } else { pendingMoves.append(direction) }
                #if FOCUSER_TESTING
                if panel.isVisible { panel.flush(); worker?.moveMs.append(elapsed(uptime)) }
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
        delay = UInt64(settings.panelDelayMilliseconds) * 1_000_000
        #if FOCUSER_TESTING
        worker?.current = TestSample()
        #endif
        DispatchQueue.main.asyncAfter(deadline: .init(uptimeNanoseconds: uptime + delay)) { [weak self] in
            guard let self, ticket == currentTicket else { return }
            reveal(id)
        }
    }

    private func acceptListing(_ work: WorkPermit) {
        guard work === permit, let id = session, !listed, let result = work.takeListing() else { return }
        listedAt = result.completed
        origin = result.inventory.focused
        #if FOCUSER_TESTING
        worker?.current.listingMs = Double(result.completed - result.started) / 1e6
        worker?.current.inventoryCount = result.inventory.targets.count
        worker?.current.stages = result.inventory.stages
        #endif
        completeListing(result.inventory, firstMove, id)
    }

    private func completeListing(_ inventory: WindowInventory, _ direction: Move, _ id: UInt64) {
        screen = NSScreen.screens.first { $0.displayNumber == inventory.focusedDisplay }
            ?? NSScreen.screens.first { $0.frame.contains(NSEvent.mouseLocation) } ?? NSScreen.screens.first
        if let key = inventory.focused { recency.focused(key) }
        let order = recency.reconcile(inventory.targets.map(\.key))
        let display = screen?.displayNumber
        for target in inventory.targets where settings.displayScope == .allDisplays || target.displayID == display {
            #if FOCUSER_TESTING
            if let worker, !worker.owns(target.key.pid) { continue }
            #endif
            targets[target.key] = target
        }
        selection = Selection(order: order.filter { targets[$0] != nil }, current: inventory.focused, direction: direction)
        listed = true
        for direction in pendingMoves { move(direction) }
        pendingMoves.removeAll()
        if let pendingRelease { choose(at: pendingRelease) } else { reveal(id) }
    }

    private func move(_ direction: Move) {
        var layout = panel.layout
        if layout == nil, direction == .above || direction == .below, let screen {
            let sizes = selection.order.compactMap { targets[$0]?.size }
            layout = PanelLayout(windowSizes: sizes, preferredPictureHeight: settings.pictureHeight, visibleFrame: screen.visibleFrame)
        }
        selection.move(direction, layout: layout)
        if panel.isVisible { panel.select(selection.selected) }
    }

    private func reveal(_ id: UInt64) {
        guard session == id, listed, !panel.isVisible, pendingRelease == nil,
              let screen, let tap, tap.canReveal(id, began: began, delay: delay) else { return }
        let shown = panel.show(selection.order.compactMap { targets[$0] }, selected: selection.selected,
                               screen: screen, settings: settings, held: { tap.isActive(id) })
        #if FOCUSER_TESTING
        if shown { worker?.current.panelMs = elapsed(began); worker?.current.peak = footprint() ?? 0 }
        #else
        _ = shown
        #endif
    }

    private func release(_ id: UInt64, at uptime: UInt64) {
        guard session == id else { return }
        panel.close()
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

    private func clearSession() {
        panel.close()
        session = nil; pendingRelease = nil; listed = false; listedAt = nil; origin = nil
        targets.removeAll(keepingCapacity: true)
        selection = Selection(order: [], current: nil, direction: .next)
        pendingMoves.removeAll(keepingCapacity: true)
    }
    private func cancel() {
        permit.cancel()
        #if FOCUSER_TESTING
        worker?.current.canceled = true
        worker?.finish()
        #endif
        clearSession()
    }
    private func choose(at uptime: UInt64) {
        let target = selection.selected.flatMap { targets[$0] }
        #if FOCUSER_TESTING
        worker?.current.selected = target?.key.id ?? 0
        worker?.current.releaseToListMs = elapsed(uptime)
        worker?.current.finishedRelativeToReleaseMs = listedAt.map { (Double($0) - Double(uptime))/1e6 } ?? -1
        #endif
        let receivedInTime = listedAt.map { $0 <= uptime + 150_000_000 } ?? false
        let lateDelivery = elapsed(uptime) > 150
        let requiredOrigin = lateDelivery ? origin : nil
        clearSession()
        guard receivedInTime, elapsed(uptime) < 300, !lateDelivery || requiredOrigin != nil, let target else {
            permit.cancel()
            #if FOCUSER_TESTING
            worker?.current.failure = elapsed(uptime) >= 150 ? 1 : 2
            worker?.current.rejected = true; worker?.finish()
            #endif
            return
        }
        let excluded = settings.excludedBundleIDs, permission = permit
        #if FOCUSER_TESTING
        let allowed = worker?.pids
        let makeKey = worker == nil || !CommandLine.arguments.contains("--make-key=off")
        let measurement = worker?.current
        #else
        let allowed: Set<pid_t>? = nil
        let makeKey = true
        #endif
        queue.async { [weak self, reader] in
            let result = reader.focus(target, makeKey: makeKey, excluded: excluded, permit: permission,
                                      allowedFront: allowed, requiredOrigin: requiredOrigin,
                                      deadline: min(now() + 150_000_000, uptime + 300_000_000))
            #if FOCUSER_TESTING
            let latency = elapsed(uptime)
            #endif
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                if result.verified && permission.active { recency.focused(target.key) }
                #if FOCUSER_TESTING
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
