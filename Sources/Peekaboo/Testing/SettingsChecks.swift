#if PEEKABOO_TESTING
import AppKit
import Carbon
import PeekabooCore
import ServiceManagement

@MainActor final class FixturePreferenceServices: PreferenceServices {
    var accessibility = true, recording = false
    var login = SMAppService.Status.notRegistered
    var requested: [PrivacyStep] = []
    var loginChanges: [Bool] = []
    private var pending: CheckedContinuation<Bool, Never>?
    private(set) var captureNumber = 0
    var awaitingCapture: Bool { pending != nil }
    func request(_ step: PrivacyStep) { requested.append(step) }
    func confirm(windowNumber: Int) async -> Bool { captureNumber = windowNumber; return await withCheckedContinuation { pending = $0 } }
    func finishCapture(_ ok: Bool) { pending?.resume(returning: ok); pending = nil }
    func setLogin(_ enabled: Bool) throws {
        loginChanges.append(enabled)
        login = enabled ? .enabled : .notRegistered
    }
}

@MainActor private func render(_ window: PreferencesNativeWindow, to output: URL) throws {
    func hidden() -> Bool { !window.presentationAllowed && !window.isVisible && !window.isKeyWindow && !window.isMainWindow && !NSApp.isActive }
    guard hidden(), let frame = window.contentView?.superview else { throw TestIssue.unsafeBaseline }
    frame.layoutSubtreeIfNeeded()
    guard let bitmap = frame.bitmapImageRepForCachingDisplay(in: frame.bounds) else { throw TestIssue.panelUnavailable }
    frame.cacheDisplay(in: frame.bounds, to: bitmap)
    guard hidden(), let png = bitmap.representation(using: .png, properties: [:]) else { throw TestIssue.panelUnavailable }
    try png.write(to: output, options: .atomic)
}

@MainActor func renderSettings(_ run: UUID) throws {
    NSApplication.shared.setActivationPolicy(.prohibited)
    let root = Bundle.main.bundleURL.deletingLastPathComponent().deletingLastPathComponent()
    let folder = root.appendingPathComponent("local/m6/renders-\(run.uuidString)")
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    let suite = "local.peekaboo.render." + run.uuidString
    guard let defaults = UserDefaults(suiteName: suite) else { throw TestIssue.preflight }
    defer { defaults.removePersistentDomain(forName: suite) }
    var sample = Settings()
    sample.excludedBundleIDs = ["com.apple.systempreferences","com.apple.SystemProfiler"]
    sample.save(to: defaults)
    let system = FixturePreferenceServices()
    let steps = PermissionSteps(defaults, services: system)
    steps.refresh()
    for (name, style) in [("light",NSAppearance.Name.aqua), ("dark",.darkAqua)] {
        guard let appearance = NSAppearance(named: style) else { throw TestIssue.preflight }
        NSApp.appearance = appearance
        let settings = SettingsWindow(steps, presentationAllowed: false)
        let setup = SetupWindow(steps: steps, presentationAllowed: false)
        settings.window.appearance = appearance; setup.window.appearance = appearance
        for tab in SettingsWindow.Tab.allCases {
            settings.select(tab)
            try render(settings.window, to: folder.appendingPathComponent("\(tab.rawValue.lowercased())-\(name).png"))
        }
        settings.select(.appearance)
        guard settings.keepPanelOpen.state == .off else { throw TestIssue.missingSignal }
        settings.keepPanelOpen.state = .on
        _ = settings.keepPanelOpen.sendAction(settings.keepPanelOpen.action, to: settings.keepPanelOpen.target)
        guard Settings(defaults: defaults).keepPanelOpen else { throw TestIssue.missingSignal }
        try render(settings.window, to: folder.appendingPathComponent("appearance-keep-open-\(name).png"))
        settings.keepPanelOpen.state = .off
        _ = settings.keepPanelOpen.sendAction(settings.keepPanelOpen.action, to: settings.keepPanelOpen.target)
        settings.select(.general)
        settings.shortcut.startRecording()
        try render(settings.window, to: folder.appendingPathComponent("recording-\(name).png"))
        settings.shortcut.receive(.tab, flags: [.maskCommand,.maskShift])
        guard settings.shortcut.detail == Shortcut.Rejection.shift.rawValue else { throw TestIssue.missingSignal }
        try render(settings.window, to: folder.appendingPathComponent("rejected-\(name).png"))
        settings.shortcut.receive(.escape, flags: [])
        try render(setup.window, to: folder.appendingPathComponent("setup-\(name).png"))
    }
    let settings = SettingsWindow(steps, presentationAllowed: false)
    func clickLogin() { _ = settings.login.sendAction(settings.login.action, to: settings.login.target) }
    clickLogin()
    guard settings.login.state == .on, system.login == .enabled else { throw TestIssue.missingSignal }
    system.login = .requiresApproval; settings.refresh()
    clickLogin()
    guard settings.login.state == .off, system.loginChanges == [true,false] else { throw TestIssue.missingSignal }
    let missing = "local.peekaboo.missing-fixture-app"
    settings.select(.apps)
    settings.apps.add(missing)
    guard let index = settings.apps.ids.firstIndex(of: missing),
          let cell = settings.apps.tableView(NSTableView(), viewFor: nil, row: index),
          cell.subviews.compactMap({ $0 as? NSTextField }).contains(where: { $0.stringValue == missing }) else { throw TestIssue.missingSignal }
    settings.apps.removeSelected()
    guard !Settings(defaults: defaults).excludedBundleIDs.contains(missing), !settings.window.isVisible, !NSApp.isActive,
          system.requested.isEmpty, !system.awaitingCapture else { throw TestIssue.unsafeBaseline }
    print("Passed sixteen hidden native-window renders, login readback and change actions, missing-app fallback and removal. Zero permission requests.")
    print(folder.path)
}

extension WorkerControl {
    @MainActor func settingsCommand(_ op: String, _ app: Switcher) -> [Double] {
        guard let preferences = app.preferences, let service = preferences.steps.services as? FixturePreferenceServices else { return [] }
        let steps = preferences.steps, window = preferences.settingsWindow()
        func send(_ control: NSControl) { _ = control.sendAction(control.action, to: control.target) }
        let fixtureID = "local.peekaboo.fixture"
        switch op {
        case "window-id": return window.window.isKeyWindow ? [Double(window.window.windowNumber)] : []
        case "record":
            window.select(.general)
            window.shortcut.performClick(nil)
            return [window.shortcut.recording && window.window.isKeyWindow ? 1 : 0]
        case "shortcut":
            guard installed, let trigger = app.tap?.trigger, trigger == Settings(defaults: defaults).shortcut,
                  !window.shortcut.recording else { return [] }
            return [Double(trigger.key.code), Double(trigger.modifiers.rawValue)]
        case "permission-rows":
            window.select(.permissions)
            func rowTitles(_ view: NSView) -> [String] {
                if let row = view as? PreferencesRow { return [row.title.stringValue] }
                return view.subviews.flatMap { rowTitles($0) }
            }
            return [window.window.contentView.map(rowTitles) == ["Accessibility", "Screen Recording"] && service.requested.isEmpty ? 1 : 0]
        case "place-active", "place-cursor", "place-all":
            window.select(.general)
            let index = ["place-active", "place-cursor", "place-all"].firstIndex(of: op)!
            window.placement.selectItem(at: index); send(window.placement)
            return [Settings(defaults: defaults).panelPlacement == PanelPlacement.allCases[index] ? 1 : 0]
        case "scope-active", "scope-all":
            window.select(.general); window.scope.selectedSegment = op == "scope-active" ? 0 : 1; send(window.scope)
            return [1]
        case "own-picture":
            let key = WindowKey(pid: getpid(), id: CGWindowID(window.window.windowNumber))
            return [app.pictures.image(key) != nil ? 1 : 0]
        case "mirror-pictures": return [Double(app.sessionPanels.reduce(0) { $0 + $1.pictureCount })]
        case "mirrors":
            return app.sessionPanels.filter(\.isVisible).flatMap { surface in
                [surface.testDisplay.first ?? -1, Double(surface.selectedWindow?.id ?? 0), Double(surface.surfaceNumber)]
            }
        case "mirror-point":
            guard let surface = app.sessionPanels.last, let key = app.selection.order.first(where: { $0 != app.selection.selected }),
                  let point = surface.testPoint(key) else { return [] }
            return [point.x, point.y, Double(key.id), Double(surface.surfaceNumber)]
        case "order": return app.selection.order.map { Double($0.id) }
        case "keep-open-on", "keep-open-off":
            window.select(.appearance)
            let enabled = op == "keep-open-on"
            window.keepPanelOpen.state = enabled ? .on : .off
            send(window.keepPanelOpen)
            return [Settings(defaults: defaults).keepPanelOpen == enabled ? 1 : 0]
        case "keep-open-ready", "keep-open-disabled":
            let enabled = op == "keep-open-ready"
            return [installed && app.tap?.keepPanelOpen == enabled && Settings(defaults: defaults).keepPanelOpen == enabled ? 1 : 0]
        case "edit":
            window.select(.general); window.shortcut.startRecording(); window.shortcut.receive(.tab, flags: .maskAlternate)
            window.scope.selectedSegment = 0; send(window.scope)
            window.select(.appearance)
            window.pictures.state = .off; send(window.pictures)
            window.material.selectedSegment = 1; send(window.material)
            window.size.doubleValue = 95.8; send(window.size)
            window.delay.doubleValue = 139.8; send(window.delay)
            let saved = Settings(defaults: defaults)
            return [saved.shortcut == .optionTab && saved.displayScope == .thisDisplay && !saved.showPictures &&
                    saved.panelMaterial == .blurred && saved.pictureHeight == 96 && saved.panelDelayMilliseconds == 140 ? 1 : 0]
        case "option-ready": return [installed && app.tap?.trigger == .optionTab ? 1 : 0]
        case "panel": return [Double(app.panel.layout?.pictureHeight ?? 0), app.panel.usesRequestedBlur ? 1 : 0, current.panelMs]
        case "exclude":
            window.select(.apps)
            let menu = window.apps.availableMenu()
            guard menu.items.last?.title == "Choose Other App…", let item = menu.items.first(where: { $0.representedObject as? String == fixtureID }) else { return [] }
            menu.performActionForItem(at: menu.index(of: item))
            return [window.apps.ids.contains(fixtureID) && !window.apps.availableMenu().items.contains { $0.representedObject as? String == fixtureID } ? 1 : 0]
        case "remove":
            window.apps.removeSelected()
            return [window.apps.ids.contains(fixtureID) ? 0 : 1]
        case "menu":
            guard let menu = preferences.item.menu, menu.numberOfItems == 3 else { return [] }
            return [menu.items[0].title == "Settings…" && menu.items[0].keyEquivalent == "," && menu.items[0].target === preferences &&
                    menu.items[1].isSeparatorItem && menu.items[2].title == "Quit Peekaboo" && menu.items[2].keyEquivalent == "q" &&
                    menu.items[2].target === NSApp && preferences.item.button?.image?.isTemplate == true ? 1 : 0]
        case "hide":
            window.select(.general); window.menuIcon.state = .off; send(window.menuIcon)
            return [Settings(defaults: defaults).hideMenuBarIcon ? 1 : 0]
        case "hidden": return [!preferences.item.isVisible && !window.window.isVisible ? 1 : 0]
        case "window-state": return [preferences.item.isVisible ? 1 : 0, window.window.isVisible ? 1 : 0, window.window.isKeyWindow ? 1 : 0, NSApp.isActive ? 1 : 0]
        case "setup":
            preferences.firstLaunch()
            return [preferences.setup?.window.isVisible == true ? 1 : 0]
        case "setup-id": return preferences.setup.map { $0.window.isKeyWindow ? [Double($0.window.windowNumber)] : [] } ?? []
        case "setup-ready": return [preferences.setup?.window.isKeyWindow == true && NSApp.isActive ? 1 : 0]
        case "requests":
            guard let setup = preferences.setup, setup.window.isKeyWindow else { return [] }
            setup.allowAccessibility(); setup.allowRecording()
            let missing = steps.recording == .needsGrant
            setup.finish()
            preferences.firstLaunch()
            return [service.requested == [.accessibility, .screenRecording] && missing && defaults.bool(forKey: "setupCompleted") &&
                    !setup.window.isVisible ? 1 : 0]
        case "setup-confirm":
            service.recording = true
            preferences.setupWindow().window.present()
            return [1]
        case "setup-capturing": return [service.awaitingCapture && steps.recording == .confirming &&
                    service.captureNumber == preferences.setup?.window.windowNumber ? 1 : 0]
        case "settings-open": preferences.showSettings(); return [1]
        case "settings-request":
            guard window.window.isKeyWindow && preferences.setup?.window.isVisible != true else { return [] }
            window.select(.permissions); window.allowRecording()
            return [service.requested.last == .screenRecording && steps.recording == .needsGrant ? 1 : 0]
        case "grant": service.recording = true; return [1]
        case "settings-capturing": return [service.awaitingCapture && steps.recording == .confirming &&
                    service.captureNumber == window.window.windowNumber && preferences.setup?.window.isVisible != true ? 1 : 0]
        case "fail": service.finishCapture(false); return [1]
        case "failed": return [steps.recording == .retry && !defaults.bool(forKey: "didConfirmWindowCapture") ? 1 : 0]
        case "retry": window.allowRecording(); return [1]
        case "late-success":
            service.finishCapture(true)
            return [steps.recording == .needsConfirmation && !defaults.bool(forKey: "didConfirmWindowCapture") ? 1 : 0]
        case "can-retry": return [steps.recording == .needsConfirmation && !defaults.bool(forKey: "didConfirmWindowCapture") ? 1 : 0]
        case "success": service.finishCapture(true); return [1]
        case "allowed": return [steps.recording == .allowed && defaults.bool(forKey: "didConfirmWindowCapture") ? 1 : 0]
        case "revoke":
            service.recording = false; steps.refresh()
            return [steps.recording == .needsGrant && !defaults.bool(forKey: "didConfirmWindowCapture") ? 1 : 0]
        case "close-button": window.window.standardWindowButton(.closeButton)?.performClick(nil); return [1]
        case "command-w":
            guard let key = NSApp.keyWindow, key == window.window || key == preferences.setup?.window,
                  let event = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: .command,
                     timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: key.windowNumber, context: nil,
                     characters: "w", charactersIgnoringModifiers: "w", isARepeat: false, keyCode: 13) else { return [] }
            return [NSApp.mainMenu?.performKeyEquivalent(with: event) == true ? 1 : 0]
        case "close": preferences.setup?.window.close(); window.window.close(); return [1]
        default: return []
        }
    }
}

extension SelfTest {
    static let settingsCases = ["settingsLive","settingsKeepOpen","settingsExclusions","settingsMenu","settingsClose","settingsCloseShortcut","settingsReopen","settingsSetup","settingsConfirmation"] + SelfTest.revisionCases
    func settingsChecks() throws {
        for name in Self.settingsCases { try untested(name, "pending") }
        func action(_ name: String) throws -> Bool { try worker.ask("preferences-" + name) == [1] }
        func ready(_ name: String) throws { try wait { try action(name) } }
        func expect(_ name: String) throws { guard try action(name) else { throw TestIssue.missingSignal } }
        // Use a fresh signed worker and its disposable defaults suite even when
        // this group follows the other switching checks.
        try startWorker()
        _ = try accessory.ask("hide")
        _ = try fixture.ask("render-display 0")
        try fixtureCount(3)
        let second = try fixture.ask("second 2") == [1]
        try focus(0, requireAll: true)
        report.phase = "liveSettingsControls"; try save()
        try expect("keep-open-on"); try ready("keep-open-ready")
        try expect("keep-open-off"); try ready("keep-open-disabled")
        try record("settingsKeepOpen", true, ["savedOn": 1, "savedOff": 1, "tapUpdated": 1])
        let saved = try action("edit")
        try ready("option-ready")
        trigger = .option
        let s = try hold()
        let output = try worker.ask("preferences-panel"), metrics = try pictureMetrics()
        let stages = try worker.ask("frame-stages")
        try dismiss(s)
        guard stages.count == 3, output.count == 3 else { throw TestIssue.missingSignal }
        let expected = second ? 2 : 3
        try record("settingsLive", saved && s.windowCount == expected && output[0] == 96 &&
                   output[1] == 1 && output[2] >= 140 && metrics["discoveries"] == 0 && metrics["requests"] == 0,
                   ["windowCount": Double(s.windowCount), "displays": Double(NSScreen.screens.count), "heightPt": output[0],
                    "revealMs": output[2], "layoutAndMaterialMs": stages[0], "tilesMs": stages[1], "orderAndDisplayMs": stages[2], "requestedDelayMs": 140, "picturesRequested": metrics["requests"] ?? -1])
        try expect("exclude"); try ready("option-ready")
        let before = focusedID(), excluded = try quick()
        let same = before == focusedID()
        try expect("remove"); try ready("option-ready")
        let restored = try hold(); try dismiss(restored)
        try record("settingsExclusions", excluded.rejected && !excluded.requested && same && restored.windowCount == expected,
                   ["focusUnchanged": same ? 1 : 0,"restoredTargets": Double(restored.windowCount)])
        defer { _ = try? worker.ask("preferences-close") }
        let origin = try fixture.ask("ids")[0]
        func phase(_ name: String) throws { report.phase = name; try save() }
        func fixtureReturned() throws {
            try wait {
                let front = frontPID(), exact = front == fixture.pid && Double(focusedID()) == origin
                let key = try fixture.ask("active-key") == [origin]
                report.diagnostics["fixtureFront"] = front == fixture.pid ? 1 : 0
                report.diagnostics["workerFront"] = front == worker.pid ? 1 : 0
                report.diagnostics["fixtureWindowFocused"] = exact ? 1 : 0
                report.diagnostics["fixtureWindowKey"] = key ? 1 : 0
                return exact && key
            }
        }
        func keySettings(iconVisible: Bool) throws {
            try wait {
                let state = try worker.ask("preferences-window-state")
                for (key,value) in zip(["iconVisible","settingsVisible","settingsKey","workerActive"],state) { report.diagnostics[key] = value }
                return state == [iconVisible ? 1 : 0,1,1,1] && frontPID() == worker.pid
            }
        }
        func reopen() throws {
            try fixtureReturned()
            guard try fixture.ask("open-settings \(worker.pid)") == [1] else { throw TestIssue.fixtureUnavailable }
            var recipient = 0.0
            try wait(5) { recipient = try fixture.ask("opened-settings").first ?? 0; return recipient != 0 }
            report.diagnostics["workspaceOpenedWorker"] = recipient == Double(worker.pid) ? 1 : 0
            report.diagnostics["workspaceOpenedCoordinator"] = recipient == Double(getpid()) ? 1 : 0
            guard recipient == Double(worker.pid) else { throw TestIssue.missingSignal }
            try keySettings(iconVisible: false)
            report.diagnostics["verifiedWorkspaceReopens", default: 0] += 1
        }

        try revisionChecks()
        try phase("statusMenuEntry")
        try focus()
        try fixtureReturned()
        try expect("menu")
        try pressSettingsMenu()
        try keySettings(iconVisible: true)
        try record("settingsMenu", true, ["statusItemAXPress":1, "settingsItemAXPress":1, "settingsKey":1])
        try phase("closeSettingsButton")
        try expect("close-button"); try fixtureReturned()
        let next = try hold(); try dismiss(next)
        try record("settingsClose", next.visible, ["previousExactWindow":1, "nextSwitchVisible":next.visible ? 1 : 0])
        try phase("setupDone")
        try expect("setup"); try ready("setup-ready")
        try verifySetupSelection()
        try expect("requests"); try fixtureReturned()
        try record("settingsSetup", true, ["doneReturnedExactWindow":1])
        // The switcher and coordinator above share the product identity. Run
        // the Launch Services checks on a single identifiable preferences host.
        worker.stop(); worker.process.waitUntilExit()
        let root = Bundle.main.bundleURL.deletingLastPathComponent().deletingLastPathComponent()
        let binary = root.appendingPathComponent("local/m4/PeekabooPreferencesFixture.app/Contents/MacOS/Peekaboo")
        worker = try TestChild(binary, ["--selftest-worker"], environment: ["PEEKABOO_TEST_TAG": String(gate.tag),
                                "PEEKABOO_FIXTURES":"\(fixture.pid),\(accessory.pid)"])
        try gate.register(worker)
        try phase("hiddenWorkspaceReopen")
        try expect("hide"); try ready("hidden")
        try reopen()
        try record("settingsReopen", true, ["hiddenStatusItem":1, "workspaceOpenedWorker":1, "settingsKeyWindow":1])
        try expect("command-w"); try fixtureReturned()

        try phase("setupOwnWindowConfirmation")
        try expect("setup-confirm"); try ready("setup-capturing")
        try expect("settings-open"); try keySettings(iconVisible: false)
        try expect("command-w"); try ready("setup-ready"); try expect("setup-capturing")
        try expect("command-w"); try fixtureReturned()
        try expect("late-success"); try ready("can-retry"); try expect("revoke")
        try record("settingsCloseShortcut", true, ["closedSettings":1, "closedSetup":1, "otherCapturePreserved":1])
        try phase("settingsOwnWindowConfirmation")
        try reopen(); try expect("settings-request")
        try focus(); try expect("grant"); try reopen(); try ready("settings-capturing")
        try expect("fail"); try ready("failed"); try expect("retry"); try ready("settings-capturing")
        try expect("command-w"); try fixtureReturned(); try expect("late-success"); try ready("can-retry")
        try reopen(); try expect("retry"); try ready("settings-capturing")
        try expect("success"); try ready("allowed"); try expect("revoke")
        try record("settingsConfirmation", true, ["capturedSettingsOnly":1, "failedCapture":1, "closedPendingCapture":1,
                    "lateResultIgnored":1, "successfulRetry":1, "observedRevocation":1])
        try expect("command-w"); try fixtureReturned()
    }
}
#endif
