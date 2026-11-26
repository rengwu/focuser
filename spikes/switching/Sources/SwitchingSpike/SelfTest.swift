import AppKit
import Carbon

struct Outcome: Codable {
    var outcome: String
    var reason: String
    var numbers: [String: Double]
    init(_ outcome: String = "Untested", _ reason: String, _ numbers: [String: Double] = [:]) {
        self.outcome = outcome; self.reason = reason; self.numbers = numbers
    }
}
struct FixtureAdmission: Codable {
    let slot: Int
    let reason: String
    let visible: Bool?
    let onActiveSpace: Bool?
    let appKitKey: Bool?
}
struct FixtureObservation: Codable {
    let stage: String
    let instance: String
    let requestedSlot: Int?
    let elapsedMs: Double?
    let front: Bool
    let focusedSlot: Int?
    let windows: [FixtureAdmission]
}
struct TestReport: Codable {
    var desktops: [String: Int] = [:]
    var fixtureObservations: [FixtureObservation] = []
    var termination = "starting"
    var phase = "preflight"
    var diagnostics: [String: Double] = [:]
    var cases = Dictionary(uniqueKeysWithValues: """
    guard missionControlDesktop missionControlFixtures identical minimized hidden sheet nativeTabs fullscreen secondDisplay accessory secureInput secureTyping
    quick commandInterception optionNative cycle shiftRelease escapeEarly escapeVisible return arrows unassigned pointerRest pointerMove pointerClick closeDuringHold
    makeKeyOn makeKeyOff option nativeCalibration busy freeze freezeNative recovery freezeDisable memory pictures10Cold pictures10Warm pictures24Cold pictures24Warm indicator continuity stageManagerOn
    """.split(whereSeparator: \.isWhitespace).map { (String($0), Outcome("Untested", "pending")) })
}

// State returned on a private pipe. Window numbers are compared in memory only.
struct SwitchState {
    let installed, active, visible, canceled, verified, rejected, requested: Bool
    let selection, samples, inputReceipts, panelIndex, columns, windowCount: Int
    let panel, latency, peak, shots, discoveries: Double
    init(_ v: [Double]) throws {
        guard v.count == 18 else { throw TestIssue.childUnavailable }
        installed = v[0] == 1; active = v[1] == 1; visible = v[2] == 1; selection = Int(v[3]); samples = Int(v[4])
        canceled = v[5] == 1; verified = v[6] == 1; rejected = v[7] == 1; panel = v[8]; latency = v[9]
        peak = v[10]; shots = v[11]; discoveries = v[12]; requested = v[13] == 1
        inputReceipts = Int(v[14]); panelIndex = Int(v[15]); columns = Int(v[16]); windowCount = Int(v[17])
    }
}

@MainActor final class SelfTest {
    let gate = InputGuard()
    let bundle = Bundle.main.bundleURL
    let reportURL: URL
    var report = TestReport()
    var fixture: TestChild!
    var accessory: TestChild!
    var worker: TestChild!
    var ids: [Int] = []
    var original: Target?
    var originalPoint: CGPoint?
    var pointerMoved = false
    var openedOverview = false
    var trigger = TestKey.command
    var nativeSignature = Set<SurfaceShape>()
    init(_ url: URL) { reportURL = url }
    var executable: URL { bundle.appendingPathComponent("Contents/MacOS/Focuser") }
    var directory: URL { bundle.deletingLastPathComponent() }
    func save() throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted,.sortedKeys]
        try FileManager.default.createDirectory(at: reportURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try encoder.encode(report).write(to: reportURL, options: .atomic)
    }
    func record(_ name: String, _ pass: Bool, _ numbers: [String: Double] = [:]) throws {
        report.cases[name] = Outcome(pass ? "Passed" : "Failed", pass ? "observed" : "expectationMismatch", numbers)
        try save()
    }
    func untested(_ name: String, _ reason: String, _ numbers: [String: Double] = [:]) throws {
        report.cases[name] = Outcome("Untested", reason, numbers)
        try save()
    }
    func pause(_ seconds: Double) throws {
        let start = now()
        repeat { try gate.check(); RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.01)) } while elapsed(start) < seconds * 1000
    }
    func wait(_ seconds: Double = 2, _ condition: () throws -> Bool) throws {
        let start = now()
        repeat {
            try gate.check()
            if try condition() { return }
            try pause(0.012)
        } while elapsed(start) < seconds * 1000
        throw TestIssue.timeout
    }
    func state() throws -> SwitchState { try SwitchState(worker.ask("state")) }
    // Only return stable fixture ordinals, admission reasons, and state bits.
    // A fixture missing even from the all-windows list gets its own explicit reason.
    func observe(_ app: TestChild, audit: WindowInventory, stage: String, requested: Int? = nil, since: UInt64? = nil) throws {
        try gate.check()
        let slots = try app.ask("audit-ids").map { CGWindowID($0) }
        let flags = try app.ask("visibility")
        let reasons = Dictionary(audit.auditRows.filter { $0.key.pid == app.pid }.map { ($0.key.id, $0.reason) },
                                 uniquingKeysWith: { first, _ in first })
        let focus = audit.focused
        let windows = slots.enumerated().map { slot, id in
            let reason = reasons[id].map { $0.isEmpty ? "Included" : $0 } ?? "Absent from WindowServer list"
            func bit(_ offset: Int) -> Bool? {
                let i = slot * 3 + offset
                return flags.indices.contains(i) ? flags[i] == 1 : nil
            }
            return FixtureAdmission(slot: slot, reason: reason, visible: bit(0), onActiveSpace: bit(1), appKitKey: bit(2))
        }
        report.fixtureObservations.append(FixtureObservation(stage: stage, instance: app === fixture ? "regular" : "accessory",
            requestedSlot: requested, elapsedMs: since.map(elapsed), front: audit.front == app.pid,
            focusedSlot: focus.flatMap { slots.firstIndex(of: $0.id) }, windows: windows))
        try save()
    }
    func focus(_ index: Int = 0, owner: TestChild? = nil, requireAll: Bool = false) throws {
        try gate.check()
        let app = owner ?? fixture!
        let slots = try app.ask("ids").map { CGWindowID($0) }
        guard slots.indices.contains(index), try app.ask("focus \(index)") == [1] else { throw TestIssue.fixtureUnavailable }
        let key = WindowKey(pid: app.pid, id: slots[index])
        let expected: Set<CGWindowID> = requireAll ? Set(slots) : [key.id]
        let start = now()
        var observedPending = false, requestedExact = false, retriedOrder = false
        while true {
            try gate.check()
            // AppKit's order-front reply can precede both WindowServer publication
            // and AX focus. Use the same inventory for the decision and its report.
            let audit = WindowInventory.read(audit: true, onlyOwner: app.pid)
            let available = Set(audit.targets.map { $0.key.id })
            if audit.front == app.pid && audit.focused == key && expected.isSubset(of: available) {
                if requireAll { try observe(app, audit: audit, stage: "fixtureReady", requested: index, since: start) }
                return
            }
            if !observedPending && requireAll {
                try observe(app, audit: audit, stage: "focusPending", requested: index, since: start)
                observedPending = true
            }
            let ms = elapsed(start)
            if ms >= 4000 {
                report.diagnostics["fixtureIsFront"] = audit.front == app.pid ? 1 : 0
                report.diagnostics["fixtureHasExpectedFocus"] = audit.focused == key ? 1 : 0
                report.diagnostics["admittedFixtureWindows"] = Double(available.count)
                try observe(app, audit: audit, stage: "focusTimeout", requested: index, since: start)
                throw TestIssue.timeout
            }
            try gate.check()
            if ms >= 250 && !requestedExact && audit.focused != key, let target = audit.targets.first(where: { $0.key == key }) {
                requestedExact = true
                _ = WindowInventory.requestFocus(target, makeKey: true)
            } else if ms >= 750 && !retriedOrder && !available.contains(key.id) {
                retriedOrder = true
                _ = try app.ask("focus \(index)")
            }
            try pause(0.035)
        }
    }
    func startWorker(option: Bool = false, makeKey: Bool = true) throws {
        try gate.check()
        worker?.stop()
        trigger = option ? .option : .command
        worker = try TestChild(executable, ["--selftest-worker", "--tap=session",
            "--shortcut=" + (option ? "option" : "command"), "--make-key=" + (makeKey ? "on" : "off")],
            environment: ["FOCUSER_TEST_TAG": String(gate.tag), "FOCUSER_FIXTURES": "\(fixture.pid),\(accessory.pid)"])
        try gate.register(worker)
        try wait(4) { try state().installed }
    }
    func press(_ key: TestKey) throws {
        if key == .q {
            guard try state().active, frontPID() == fixture.pid else { throw TestIssue.sessionUnavailable }
            try gate.key(key, down: true, sessionConfirmed: true)
            try gate.key(key, down: false, sessionConfirmed: try state().active)
        } else {
            try gate.key(key, down: true)
            try gate.key(key, down: false)
        }
    }
    func begin() throws { try gate.key(trigger, down: true); try press(.tab) }
    func end() throws { try gate.key(trigger, down: false) }
    func hold() throws -> SwitchState {
        try begin()
        try wait { let s = try state(); return s.active && s.visible }
        return try state()
    }
    func completed(_ before: Int) throws -> SwitchState {
        try wait { try state().samples > before }
        return try state()
    }
    func quick() throws -> SwitchState {
        let count = try state().samples
        try begin(); try end()
        return try completed(count)
    }
    func focusedID() -> Int { frontPID().flatMap(focusedKey).map { Int($0.id) } ?? 0 }
    func fixtureInventory(_ app: TestChild, _ stage: String) throws -> WindowInventory {
        let audit = WindowInventory.read(audit: true, onlyOwner: app.pid)
        try observe(app, audit: audit, stage: stage)
        return audit
    }
    func members(_ app: TestChild, _ stage: String) throws -> Set<Int> {
        Set(try fixtureInventory(app, stage).targets.map { Int($0.key.id) })
    }
    func membership(_ name: String, _ actual: Set<Int>, _ expected: Set<Int>, valid: Bool = true) throws {
        try record(name, valid && expected == actual,
                   ["expected": Double(expected.count), "missing": Double(expected.subtracting(actual).count),
                    "extra": Double(actual.subtracting(expected).count)])
    }
    func missionControl(_ name: String, only: Set<pid_t>? = nil) throws {
        try gate.check()
        let baseline = try dockCards(gate.check)
        guard !baseline.overview else { try untested(name, "overviewAlreadyOpen", baseline.counts); return }
        let inventory = Set(WindowInventory.read().targets.map(\.key).filter { only?.contains($0.pid) ?? true })
        try gate.check()
        do { try toggleMissionControl() } catch {
            try untested(name, "overviewLauncherUnavailable", baseline.counts); return
        }
        openedOverview = true
        try pause(0.55)
        let cards = try dockCards(gate.check)
        // The system launcher toggles the overview. Close the overview opened by this run.
        try gate.check()
        try toggleMissionControl()
        // The launcher returning only acknowledges the toggle. Wait for the Dock to
        // remove the overview before giving another app window focus.
        if cards.overview {
            let closing = now()
            try wait(3) { try !dockCards(gate.check).overview }
            report.diagnostics[name + "CloseMs"] = elapsed(closing)
        } else { try pause(0.45) }
        openedOverview = false
        guard cards.overview, cards.group, cards.complete, cards.cards == cards.keys.count,
              cards.cards > 0 || inventory.isEmpty else {
            try untested(name, "dockCardIdentityUnavailable", cards.counts); return
        }
        let expected = cards.keys.filter { only?.contains($0.pid) ?? true }
        var numbers = cards.counts
        numbers["expected"] = Double(expected.count)
        numbers["missing"] = Double(expected.subtracting(inventory).count)
        numbers["extra"] = Double(inventory.subtracting(expected).count)
        try record(name, expected == inventory, numbers)
    }

    func fixtures() throws {
        let binary = directory.appendingPathComponent("FocuserFixture.app/Contents/MacOS/FocuserFixture")
        let env = ["FOCUSER_TEST_TAG": String(gate.tag)]
        fixture = try TestChild(binary, ["--owned-fixture"], environment: env)
        try gate.register(fixture, fixture: true)
        report.phase = "fixtureSetup"; try save()
        _ = try fixture.ask("count 2")
        ids = try fixture.ask("ids").map(Int.init)
        guard ids.count == 2 else { throw TestIssue.fixtureUnavailable }
        report.phase = "fixtureFocus"
        _ = try fixtureInventory(fixture, "created")
        try focus(1, requireAll: true); try focus()
        try membership("identical", members(fixture, "identical"), Set(ids))
        // The accessory instance shares the fixture bundle identity. Launch it only
        // after the regular instance has published both windows and acquired focus.
        accessory = try TestChild(binary, ["--owned-fixture","--accessory"], environment: env)
        try gate.register(accessory, fixture: true)
        _ = try accessory.ask("count 1")
        try focus(0, owner: accessory, requireAll: true)
        let settingsIDs = Set(try accessory.ask("ids").map(Int.init))
        let immediate = try members(accessory, "accessoryReady")
        try pause(0.25)
        let settled = try members(accessory, "accessorySettled")
        try record("accessory", settingsIDs == settled, ["expected": Double(settingsIDs.count),
            "missingAtReady": Double(settingsIDs.subtracting(immediate).count), "settleMs": 250,
            "missing": Double(settingsIDs.subtracting(settled).count), "extra": Double(settled.subtracting(settingsIDs).count)])
        try focus()
        try missionControl("missionControlFixtures", only: [fixture.pid,accessory.pid])
        try focus()
        _ = try fixture.ask("hide")
        try pause(0.3)
        let hidden = try fixture.ask("hidden") == [1]
        try membership("hidden", members(fixture, "hidden"), [], valid: hidden)
        try focus()
        _ = try accessory.ask("order-out 0")
        try pause(0.3)
        _ = try fixture.ask("minimize 1"); try pause(0.4)
        try membership("minimized", members(fixture, "minimized"), [ids[0]], valid: try fixture.ask("minimized 1") == [1])
        _ = try fixture.ask("restore 1"); try pause(0.5); try focus()
        report.phase = "fixtureSheet"; try save()
        let sheet = try fixture.ask("sheet 0")
        try pause(0.25)
        try membership("sheet", members(fixture, "sheet"), Set(ids), valid: (sheet.first ?? 0) > 0)
        _ = try fixture.ask("unsheet")
        report.phase = "fixtureTabs"; try save()
        let tabbed = try fixture.ask("tab")
        try pause(0.35)
        let grouped = try members(fixture, "nativeTabs")
        try record("nativeTabs", tabbed == [2] && grouped.count == 1 && grouped.isSubset(of: Set(ids)),
                   ["expected": 1, "actual": Double(grouped.count)])
        _ = try fixture.ask("detach 1")
        try focus(1)
        if try fixture.ask("second 1") == [1] {
            try pause(0.3)
            let inventory = try fixtureInventory(fixture, "secondDisplay")
            let w = inventory.targets.first { Int($0.key.id) == ids[1] && $0.key.pid == fixture.pid }
            try record("secondDisplay", w?.screen == NSScreen.screens[1] && focusedID() == ids[1],
                       ["displays": Double(NSScreen.screens.count)])
        } else { try untested("secondDisplay", "oneDisplay") }
        report.phase = "fixtureFullscreen"; try save()
        _ = try fixture.ask("fullscreen 1")
        try pause(1.1)
        let fullscreen = try fixture.ask("is-fullscreen 1") == [1]
        try record("fullscreen", fullscreen && !members(fixture, "fullscreen").contains(ids[1]), ["fixtureFullscreen": fullscreen ? 1 : 0])
        if fullscreen { _ = try fixture.ask("fullscreen 1"); try pause(1.1) }
        try focus()
    }
    func calibrate() throws {
        func probe() throws -> Set<SurfaceShape> {
            let before = surfaces("com.apple.dock")
            try begin(); try pause(0.45)
            let during = surfaces("com.apple.dock")
            try press(.escape); try end(); try pause(0.25)
            return during.subtracting(before).subtracting(surfaces("com.apple.dock"))
        }
        let first = try probe()
        let second = try probe()
        nativeSignature = first.intersection(second)
        if nativeSignature.count == 1 {
            try record("nativeCalibration", true, ["repeats": 2, "surfaceLayer": Double(nativeSignature.first!.layer)])
        } else { try untested("nativeCalibration", "noUniqueRepeatableDockSurface", ["repeatableShapes": Double(nativeSignature.count)]) }
    }
    func keyboard() throws {
        try focus(1); try focus()
        // No keys have been posted to this fresh worker. Every tagged key-up and
        // modifier edge contributes one receipt after its main-thread work.
        let offset = try state().inputReceipts - gate.sentReceipts
        func applied() throws -> SwitchState {
            let expected = offset + gate.sentReceipts
            var snapshot = try state()
            if snapshot.inputReceipts < expected {
                try wait { snapshot = try state(); return snapshot.inputReceipts >= expected }
            }
            return snapshot
        }
        func pressAndRead(_ key: TestKey) throws -> SwitchState {
            try press(key)
            return try applied()
        }
        // Timed quick releases and early cancellation must be posted as a burst.
        _ = try quick(); let a = try applied(), first = focusedID()
        _ = try quick(); let b = try applied(), second = focusedID()
        try record("quick", first == ids[1] && second == ids[0] && a.verified && b.verified && a.panel < 0 && b.panel < 0 &&
                    a.shots + b.shots + a.discoveries + b.discoveries == 0, ["sessions": 2,"firstMs": a.latency,"secondMs": b.latency])
        _ = try hold()
        var s = try applied()
        if nativeSignature.count == 1 {
            try record("commandInterception", nativeSignature.isDisjoint(with: surfaces("com.apple.dock")) && s.visible)
        } else { try untested("commandInterception", "noCalibratedDockSignal") }
        let firstSelection = s.selection, firstIndex = s.panelIndex
        let next = try pressAndRead(.tab)
        try gate.key(.shift, down: true)
        _ = try pressAndRead(.tab)
        try gate.key(.shift, down: false)
        s = try applied()
        try record("cycle", firstSelection != next.selection && s.selection == firstSelection)
        try record("shiftRelease", s.active && s.visible && s.selection == firstSelection)
        let before = try fixture.ask("events")
        let afterQ = try pressAndRead(.q)
        let after = try fixture.ask("events")
        try record("unassigned", before[0] == after[0] && afterQ.selection == firstSelection)
        let expectedDown = s.windowCount > 0 ? (firstIndex + s.columns) % s.windowCount : -1
        var arrows: [String: Double] = ["firstSelection": Double(firstIndex), "next": Double(next.panelIndex),
            "columns": Double(s.columns), "windowCount": Double(s.windowCount), "expectedDown": Double(expectedDown),
            "right": -1, "left": -1, "down": -1, "up": -1]
        do {
            for (key, label): (TestKey, String) in [(.right,"right"),(.left,"left"),(.down,"down"),(.up,"up")] {
                arrows[label] = Double(try pressAndRead(key).panelIndex)
            }
        } catch TestIssue.timeout {
            try record("arrows", false, arrows)
            throw TestIssue.timeout
        }
        try record("arrows", firstIndex >= 0 && next.panelIndex != firstIndex && arrows["right"] == arrows["next"] &&
                   arrows["left"] == arrows["firstSelection"] && arrows["down"] == arrows["expectedDown"] &&
                   arrows["up"] == arrows["firstSelection"], arrows)
        _ = try pressAndRead(.enter); try end()
        let enter = try applied()
        try record("return", enter.verified && focusedID() == firstSelection)
        for (name, visible) in [("escapeEarly",false),("escapeVisible",true)] {
            let from = focusedID(), count = try state().samples
            if visible { _ = try hold() } else { try begin() }
            try press(.escape); try end()
            _ = try completed(count)
            let result = try applied()
            try record(name, result.canceled && !result.verified && (result.panel >= 0) == visible && focusedID() == from,
                       ["canceled": result.canceled ? 1 : 0, "panelMs": result.panel])
        }
    }
    func pointer() throws {
        let s = try hold()
        let target = try worker.ask("point")
        guard target.count == 4 else { throw TestIssue.panelUnavailable }
        try press(.escape); try end(); _ = try completed(s.samples)
        let p = CGPoint(x: target[0], y: target[1])
        try gate.pointer(p, click: false); pointerMoved = true
        let open = try hold()
        try pause(0.1)
        let rest = try state().selection
        try record("pointerRest", rest == s.selection && rest != Int(target[2]))
        let moved = CGPoint(x: p.x + 3,y: p.y + 3)
        try gate.pointer(moved, click: false); try pause(0.15)
        try record("pointerMove", try state().selection == Int(target[2]))
        let panel = CGWindowID(target[3])
        if topSurface(at: moved) == panel {
            try gate.pointer(moved, click: true, panel: panel)
            try pause(0.15)
            let clicked = try state()
            try record("pointerClick", !clicked.active && clicked.samples == open.samples + 1 && clicked.verified && focusedID() == Int(target[2]))
        } else { try untested("pointerClick", "panelNotTopmostAtTile") }
        if try state().active { try press(.escape) }
        try end()
        if let originalPoint { try gate.pointer(originalPoint, click: false); pointerMoved = false }
    }
    func variants() throws {
        for makeKey in [true,false] {
            try startWorker(makeKey: makeKey)
            try focus(1); try focus()
            let before = try fixture.ask("events")
            var verified = 0, requests = 0, rejected = 0, recipients = 0, times: [Double] = []
            for i in 0..<5 {
                let s = try quick()
                let expected = ids[i % 2 == 0 ? 1 : 0]
                if s.verified && focusedID() == expected { verified += 1 }
                if s.requested { requests += 1 }
                if s.rejected { rejected += 1 }
                if s.latency >= 0 { times.append(s.latency) }
                try press(.tab); try pause(0.04)
                if try fixture.ask("events")[2] == Double(expected) { recipients += 1 }
            }
            let after = try fixture.ask("events")
            try record(makeKey ? "makeKeyOn" : "makeKeyOff", verified == 5 && requests > 0 && recipients == 5 && after[3] == before[3],
                       ["verified": Double(verified),"requested": Double(requests),"rejected": Double(rejected),
                        "keyRecipientMatches": Double(recipients),"contentClicks": after[3]-before[3],"localMouseDownEvents": after[4]-before[4],
                        "minMs": times.min() ?? -1,"maxMs": times.max() ?? -1])
        }
        try startWorker(option: true)
        try focus(1); try focus()
        let forward = try quick(), first = focusedID()
        let count = try state().samples
        try gate.key(.shift, down: true); try begin(); try gate.key(.shift, down: false); try end()
        let reverse = try completed(count)
        try record("option", forward.verified && reverse.verified && first == ids[1] && focusedID() == ids[0])
        if nativeSignature.count == 1 {
            try gate.key(.command, down: true); try press(.tab); try pause(0.45)
            let native = nativeSignature.isSubset(of: surfaces("com.apple.dock"))
            try press(.escape); try gate.key(.command, down: false)
            try record("optionNative", native && !(try state()).active)
        } else { try untested("optionNative", "noCalibratedDockSignal") }
        try startWorker()
    }
    func delivery() throws -> Double {
        let before = try fixture.ask("plain")[0], start = now()
        try press(.tab)
        var events: [Double] = []
        try wait(3) { events = try fixture.ask("plain"); return events[0] > before }
        return (events[1] - Double(start)) / 1e6
    }
    func freeze() throws {
        let baseline = try delivery()
        _ = try worker.ask("busy")
        try pause(0.06)
        let busy = try delivery()
        try record("busy", busy <= max(25, baseline + 20), ["baselineMs": baseline,"busyMs": busy])
        try pause(2)
        let priorTimeouts = try worker.ask("timeouts")[0]
        let eventsBefore = try fixture.ask("plain")
        let wasEnabled = tapEnabled(worker.pid)
        try gate.prepareFreeze(worker)
        let stop = now()
        guard kill(worker.pid, SIGSTOP) == 0 else { throw TestIssue.childUnavailable }
        defer { if worker.process.isRunning { kill(worker.pid, SIGCONT) } }
        let monitor = FreezeTapMonitor(worker.pid)
        defer { monitor.stop() }
        let keyTime = now()
        try press(.tab)
        var deliveryMs: Double?, lateDeliveryMs: Double?, native: Bool?
        var lateKey: UInt64?, nativeAt: Double?, disabledDuringNative = false
        func sampleDelivery() throws {
            let events = try fixture.ask("plain")
            if deliveryMs == nil && events[0] > eventsBefore[0] { deliveryMs = (events[1] - Double(keyTime)) / 1e6 }
            if let lateKey, lateDeliveryMs == nil && events[2] > eventsBefore[2] { lateDeliveryMs = (events[3] - Double(lateKey)) / 1e6 }
        }
        while elapsed(stop) < 8000 {
            try gate.check()
            try sampleDelivery()
            if lateKey == nil && (monitor.current.disabledAt != nil || elapsed(stop) > 5500) {
                lateKey = now()
                try press(.right)
            }
            if lateKey != nil && nativeAt == nil && nativeSignature.count == 1 && (monitor.current.disabledAt != nil || elapsed(stop) > 6800) {
                nativeAt = elapsed(stop)
                try begin(); try pause(0.5)
                native = nativeSignature.isSubset(of: surfaces("com.apple.dock"))
                disabledDuringNative = tapEnabled(worker.pid) == false
                try press(.escape); try end()
            }
            try pause(0.01)
        }
        let resumed = now()
        kill(worker.pid, SIGCONT)
        monitor.didResume()
        try gate.resumed()
        let duration = Double(resumed - stop) / 1e6
        // On some systems a timeout notification arrives only after the process resumes.
        let observedWhileStopped = deliveryMs != nil
        if deliveryMs == nil {
            let start = now()
            while deliveryMs == nil && elapsed(start) < 1200 { try sampleDelivery(); try pause(0.01) }
        }
        try record("freeze", observedWhileStopped, ["stopMs": duration,"deliveryMs": deliveryMs ?? -1,
            "deliveredWhileStopped": observedWhileStopped ? 1 : 0, "secondPlainKeyMs": lateDeliveryMs ?? -1,
            "secondKeyPostedAfterStopMs": lateKey.map { Double($0-stop)/1e6 } ?? -1])
        let timeoutDelta = try worker.ask("timeouts")[0] - priorTimeouts
        let observed = monitor.current
        let disabled = observed.disabledAt.map { Double($0-stop)/1e6 }
        let values: [String: Double] = ["stopToDisableMs": disabled ?? -1, "keyToDisableMs": disabled.map { $0 - Double(keyTime-stop)/1e6 } ?? -1,
                      "readableTapSamples": Double(observed.readable), "enabledBeforeStop": wasEnabled.map { $0 ? 1.0 : 0.0 } ?? -1,
                      "timeoutNotifications": timeoutDelta]
        if disabled != nil { try record("freezeDisable", true, values) }
        else { try untested("freezeDisable", "tapTransitionUnobserved", values) }
        let nativeNumbers = ["probeAfterStopMs": nativeAt ?? -1, "systemSwitcherDetected": native == true ? 1.0 : 0.0]
        if let native, disabledDuringNative { try record("freezeNative", native, nativeNumbers) }
        else { try untested("freezeNative", native == nil ? "noCalibratedDockSignal" : "disableUnconfirmedDuringProbe", nativeNumbers) }
        let forward = try quick()
        let count = try state().samples
        try gate.key(.shift, down: true); try begin(); try gate.key(.shift, down: false); try end()
        let reverse = try completed(count)
        let enabledAt = monitor.current.enabledAgainAt.map { Double($0-resumed)/1e6 } ?? -1
        try record("recovery", forward.verified && reverse.verified,
            ["resumeToEnabledObservationMs": enabledAt, "forwardFocusMs": forward.latency,"reverseFocusMs": reverse.latency])
    }
    func memory() throws {
        let idle = try worker.ask("footprint")[0]
        var peak = idle, count = 0
        for _ in 0..<100 {
            let sample = try quick()
            if sample.verified { count += 1 }
            peak = max(peak, sample.peak)
        }
        try pause(0.5)
        let after = try worker.ask("footprint")[0]
        try record("memory", count == 100 && idle > 0 && after > 0, ["sessions": 100, "verified": Double(count),
            "idleBeforeBytes": idle, "sampledPeakBytes": peak, "idleAfterBytes": after])
    }
    func pictures(_ granted: Bool) throws {
        var signals: [Set<SurfaceShape>] = []
        var control = Set<SurfaceShape>()
        if granted {
            try startWorker() // Pictures are off in a fresh test worker.
            let before = surfaces("com.apple.controlcenter"), open = try hold()
            for _ in 0..<10 { control.formUnion(surfaces("com.apple.controlcenter").subtracting(before)); try pause(0.05) }
            try press(.escape); try end(); _ = try completed(open.samples)
        }
        for n in [10,24] {
            if granted { try startWorker(); _ = try fixture.ask("count \(n)"); _ = try worker.ask("pictures"); _ = try worker.ask("clear") }
            for mode in ["Cold","Warm"] {
                let name = "pictures\(n)\(mode)"
                guard granted else { try untested(name, "screenRecordingDenied"); continue }
                let before = surfaces("com.apple.controlcenter"), open = try hold()
                let start = now()
                var during = Set<SurfaceShape>(), v: [Double] = []
                repeat {
                    during.formUnion(surfaces("com.apple.controlcenter"))
                    v = try worker.ask("shots")
                    if v.count == 10 && v[4] >= 0 { break }
                    try pause(0.05)
                } while elapsed(start) < 5000
                try press(.escape); try end(); _ = try completed(open.samples)
                try pause(0.3)
                signals.append(during.subtracting(before).subtracting(surfaces("com.apple.controlcenter")))
                guard v.count == 10 else { try untested(name, "noPictureSample"); continue }
                let labels = ["windows","discoveryMs","selectedMs","firstFiveMs","allMs","cacheHits","peakOutstanding","cacheBytes","errors","firstMs"]
                try record(name, Int(v[0]) == n && v[1...4].allSatisfy { $0 >= 0 } && v[6] <= 2 && v[7] <= 16*1024*1024 && v[8] == 0 &&
                           (mode == "Cold" ? v[5] == 0 : v[5] > 0), Dictionary(uniqueKeysWithValues: zip(labels,v)))
            }
        }
        let common = signals.dropFirst().reduce(signals.first ?? []) { $0.intersection($1) }
        let candidates = common.subtracting(control)
        let diff = ["repeatableSurfaces": Double(common.count), "picturesOffCandidates": Double(control.count),
                    "captureOnlyCandidates": Double(candidates.count), "captureRuns": Double(signals.count)]
        if signals.count == 4 && candidates.count == 1 {
            try record("indicator", true, diff) // Window-list proxy, without recording its pixels.
        } else { try untested("indicator", granted ? "indicatorIdentityUnavailable" : "screenRecordingDenied", diff) }
    }
    func closedTarget() throws {
        try focus(1); try focus()
        let open = try hold(), prior = focusedID()
        guard let index = ids.firstIndex(of: open.selection), prior != open.selection else { throw TestIssue.sessionUnavailable }
        _ = try fixture.ask("close \(index)")
        try pause(0.15); try end()
        let result = try completed(open.samples)
        try record("closeDuringHold", result.rejected && !result.verified && focusedID() == prior)
    }
    func rebuild(_ before: [Double]) throws {
        worker.stop(); worker.process.waitUntilExit()
        let build = Process()
        build.executableURL = directory.deletingLastPathComponent().appendingPathComponent("build.sh")
        build.environment = ProcessInfo.processInfo.environment.merging(["FOCUSER_SPIKE_BUILD_NUMBER": "2"]) { _, v in v }
        try build.run()
        while build.isRunning { try pause(0.05) }
        guard build.terminationStatus == 0 else { throw TestIssue.rebuild }
        try startWorker()
        let after = try worker.ask("grants")
        let tested = try quick()
        var fresh = false
        if after[1] == 1 {
            _ = try worker.ask("pictures")
            let open = try hold()
            let start = now()
            repeat {
                let shots = try worker.ask("shots")
                fresh = shots.count == 10 && shots[2] >= 0
                if fresh { break }
                try pause(0.03)
            } while elapsed(start) < 3000
            try press(.escape); try end(); _ = try completed(open.samples)
        }
        try record("continuity", before.count == 3 && after.count == 3 && before.prefix(2) == after.prefix(2) &&
                   before[2] == 1 && after[2] == 2 && tested.verified && (after[1] == 0 || fresh), ["axBefore": before[0], "axAfter": after[0],
                  "screenBefore": before[1], "screenAfter": after[1], "versionBefore": before[2],"versionAfter": after[2], "freshPicture": fresh ? 1 : 0,
                  "releaseToFocusMs": tested.latency])
    }

    // A missing observation in one group must not suppress independent measurements.
    // Recovery is allowed only with a live guard and a child fixture still frontmost.
    func group(_ phase: String, _ names: [String], _ body: () throws -> Void) throws {
        report.phase = phase; try save()
        do { try body() }
        catch {
            try gate.check()
            let reason = (error as? TestIssue)?.rawValue ?? "ioFailure"
            for name in names where report.cases[name]?.reason == "pending" {
                try untested(name, reason)
            }
            worker?.stop()
            gate.releaseHeld()
            guard let pid = frontPID(), pid == fixture?.pid || pid == accessory?.pid else { throw TestIssue.noFixtureFocus }
            try startWorker()
        }
    }
    func run() throws {
        try save()
        guard bundle.path.hasSuffix("/spikes/switching/build/Focuser.app"),
              NSRunningApplication.runningApplications(withBundleIdentifier: "local.focuser").allSatisfy({ $0.processIdentifier == getpid() })
              else { throw TestIssue.unsafeBaseline }
        try gate.start(executable)
        try record("guard", true, ["accessibility": 1,"postAccess": 1,"screenRecording": CGPreflightScreenCaptureAccess() ? 1 : 0])
        report.desktops.merge(Desktops().diagnostics) { _, live in live }
        let initial = WindowInventory.read()
        guard let key = initial.focused, let target = initial.targets.first(where: { $0.key == key }) else { throw TestIssue.unsafeBaseline }
        original = target
        originalPoint = CGEvent(source: nil)?.location
        try untested("stageManagerOn", "settingsUnchanged")
        try untested("secureTyping", "noKeysDuringSecureInput")
        if !CGPreflightScreenCaptureAccess() { try pictures(false) }
        report.phase = "desktopComparison"; try save()
        try missionControl("missionControlDesktop")
        report.phase = "fixtures"; try save()
        try fixtures()
        report.phase = "calibration"; try save()
        try calibrate()
        try startWorker()
        let grants = try worker.ask("grants")
        try group("keyboard", ["quick","commandInterception","cycle","shiftRelease","unassigned","arrows","return","escapeEarly","escapeVisible"]) { try keyboard() }
        try group("pointer", ["pointerRest","pointerMove","pointerClick"]) { try pointer() }
        try group("variants", ["makeKeyOn","makeKeyOff","option","optionNative"]) { try variants() }
        try group("freeze", ["busy","freeze","freezeDisable","freezeNative","recovery"]) { try freeze() }
        try group("memory", ["memory"]) { try memory() }
        try group("pictures", ["pictures10Cold","pictures10Warm","pictures24Cold","pictures24Warm","indicator"]) { try pictures(grants[1] == 1) }
        try group("secure", ["secureInput"]) {
            try focus()
            let events: [CGEventType] = [.keyDown,.keyUp,.flagsChanged,.leftMouseDown,.rightMouseDown,.otherMouseDown,.mouseMoved,.scrollWheel]
            func physicalCounts() -> [UInt32] { events.map { CGEventSource.counterForEventType(.hidSystemState, eventType: $0) } }
            let before = physicalCounts()
            let secure = try fixture.ask("secure 0") == [1] && IsSecureEventInputEnabled()
            _ = try fixture.ask("unsecure 0")
            if physicalCounts() != before { gate.abort(); throw TestIssue.interrupted }
            try wait { !IsSecureEventInputEnabled() }
            let afterSecure = try quick()
            try record("secureInput", secure && afterSecure.verified)
        }
        try group("rebuild", ["continuity"]) { try rebuild(grants) }
        try group("closedTarget", ["closeDuringHold"]) { try closedTarget() }
        report.termination = "completed"
    }
    func cleanup() {
        if openedOverview, let tree = try? dockCards({}), tree.overview { try? toggleMissionControl() }
        worker?.stop()
        gate.releaseHeld()
        if let original {
            let front = frontPID()
            let ownsFront = front != nil && (front == fixture?.pid || front == accessory?.pid)
            if ownsFront && !gate.interrupted {
                if pointerMoved, let originalPoint { try? gate.pointer(originalPoint, click: false) }
                if !gate.interrupted { _ = WindowInventory.requestFocus(original, makeKey: false) }
            }
            // An interruption can already have transferred focus to the user's next window.
            // Observe that choice; never issue a request to a third window.
            if !gate.interrupted && ownsFront {
                try? wait(0.4) { frontPID() == original.key.pid && focusedKey(original.key.pid) == original.key }
            }
            report.diagnostics["originalFocusAtExit"] = frontPID() == original.key.pid && focusedKey(original.key.pid) == original.key ? 1 : 0
        }
        gate.close()
    }
}

@MainActor func runSelfTest(_ id: UUID) -> Int32 {
    signal(SIGPIPE, SIG_IGN)
    let atEntry = Desktops().diagnostics
    _ = NSApplication.shared
    let root = (0..<4).reduce(Bundle.main.bundleURL) { p, _ in p.deletingLastPathComponent() }
    let test = SelfTest(root.appendingPathComponent("local/switching/selftest-\(id.uuidString).json"))
    test.report.desktops["appKitSeparateSpacesBeforeAppInit"] = atEntry["appKitSeparateSpaces"]
    test.report.desktops["distinctCurrentSpacesBeforeAppInit"] = atEntry["distinctCurrentSpaces"]
    test.report.desktops["separateDespiteAppKitBeforeAppInit"] = atEntry["separateDespiteAppKit"]
    do { try test.run() }
    catch {
        let reason = test.gate.interrupted ? "interrupted" : ((error as? TestIssue)?.rawValue ?? "ioFailure")
        test.report.termination = reason
        for name in test.report.cases.keys where test.report.cases[name]?.reason == "pending" {
            test.report.cases[name] = Outcome("Untested", reason)
        }
    }
    test.cleanup()
    do { try test.save() } catch { return 1 }
    return test.report.termination == "completed" ? 0 : 1
}
