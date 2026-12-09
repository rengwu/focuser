#if PEEKABOO_TESTING
import AppKit
import PeekabooCore

extension SelfTest {
    func cleanInstall() throws {
        let run = reportURL.deletingPathExtension().lastPathComponent.dropFirst("selftest-".count)
        guard UUID(uuidString: String(run)) != nil else { throw TestIssue.preflight }
        let url = directory.deletingLastPathComponent().appendingPathComponent("local/m7/install-\(run)/Peekaboo.app")
        let identity = "local.peekaboo"
        guard Bundle(url: url)?.bundleIdentifier == identity else { throw TestIssue.preflight }
        let defaults = UserDefaults.standard
        let before = defaults.persistentDomain(forName: identity) as NSDictionary?
        var installed: NSRunningApplication?
        defer {
            if let installed, !installed.isTerminated { _ = installed.terminate() }
            defaults.synchronize()
            let after = defaults.persistentDomain(forName: identity) as NSDictionary?
            report.diagnostics["persistentDefaultsUnchanged"] = before == after ? 1 : 0
        }
        try fixtures()
        try focus(requireAll: true)
        let keys = Set(ids.map { WindowKey(pid: fixture.pid, id: CGWindowID($0)) })
        guard keys.count == 2 else { throw TestIssue.fixtureUnavailable }
        let reader = InventoryReader()
        let excluded = Set(NSWorkspace.shared.runningApplications.compactMap(\.bundleIdentifier)).subtracting(["local.peekaboo.fixture"])
        func safePair() -> Bool {
            let list = reader.read(excluded: excluded)
            return Set(list.targets.map(\.key)) == keys && list.front == fixture.pid && list.focused.map(keys.contains) == true
        }
        guard safePair() else { throw TestIssue.unsafeBaseline }
        // Use plist values in NSArgumentDomain. A plain "NO" is an NSString,
        // while the production settings reader intentionally accepts CFBoolean.
        let exclusions = try PropertyListSerialization.data(fromPropertyList: excluded.sorted(), format: .xml, options: 0)
        let shortcut = try PropertyListSerialization.data(fromPropertyList: Shortcut.commandTab.stored, format: .xml, options: 0)
        let config = NSWorkspace.OpenConfiguration()
        config.createsNewApplicationInstance = true
        config.activates = false
        config.addsToRecentItems = false
        config.arguments = ["-setupCompleted", "YES", "-showPictures", "<plist version=\"1.0\"><false/></plist>",
                            "-shortcut", String(decoding: shortcut, as: UTF8.self), "-displayScope", DisplayScope.allDisplays.rawValue,
                            "-panelPlacement", PanelPlacement.active.rawValue, "-excludedBundleIDs", String(decoding: exclusions, as: UTF8.self)]
        report.phase = "productionLaunch"; try save()
        var finished = false
        let launch = Task { @MainActor in
            defer { finished = true }
            guard let app = try? await NSWorkspace.shared.openApplication(at: url, configuration: config),
                  app.bundleURL?.resolvingSymlinksInPath().path == url.resolvingSymlinksInPath().path else { return }
            if Task.isCancelled { _ = app.terminate() } else { installed = app }
        }
        defer { launch.cancel() }
        try wait(10) { finished }
        guard let app = installed, app.processIdentifier != getpid() else { throw TestIssue.childUnavailable }
        let pid = app.processIdentifier
        report.diagnostics["launchedExtractedCopy"] = 1
        try wait(5) { tapEnabled(pid) == true }
        report.diagnostics["productionTapEnabled"] = 1
        try focus(requireAll: true)
        guard safePair(), focusedID() == ids[0] else { throw TestIssue.unsafeBaseline }
        report.phase = "productionSwitch"; try save()
        try begin(); try end()
        try wait { frontPID() == fixture.pid && focusedID() == ids[1] }
        try record("installedShortcut", true, ["eligibleFixtureWindows": 2, "exactFocusChanged": 1])
        try pause(5)
        report.phase = "productionIdle"; try save()
        guard let first = processUsage(pid) else { throw TestIssue.missingSignal }
        let start = now()
        while elapsed(start) < 300_000 {
            try gate.check()
            guard !app.isTerminated else { throw TestIssue.childUnavailable }
            RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.5))
        }
        guard let last = processUsage(pid), tapEnabled(pid) == true else { throw TestIssue.missingSignal }
        let stats = idleUsage(first, last, seconds: elapsed(start) / 1000)
        try record("productionIdle", stats["percentOfOneCore"]! <= 0.1, stats)
        report.phase = "productionQuit"; try save()
        guard app.terminate() else { throw TestIssue.childUnavailable }
        try wait(5) { app.isTerminated }
        defaults.synchronize()
        let after = defaults.persistentDomain(forName: identity) as NSDictionary?
        try record("installedQuit", before == after, ["terminated": 1, "persistentDefaultsUnchanged": before == after ? 1 : 0])
    }
}
#endif
