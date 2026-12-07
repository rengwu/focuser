#if FOCUSER_TESTING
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
    let mismatch: String?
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
struct MissedSwitch: Codable {
    let ordinal: Int, reason: String
    let selectedExpected, requested, verified: Bool
    let focusAtCompletion, focusAfter200Ms: String
    let releaseToListMs, listingMs, finishedRelativeToReleaseMs: Double
}
struct TestReport: Codable {
    var missedSwitches: [MissedSwitch] = []
    var typingBlocks: [[String: Double]] = []
    var desktops: [String: Int] = [:]
    var fixtureObservations: [FixtureObservation] = []
    var termination = "starting"
    var phase = "preflight"
    var diagnostics: [String: Double] = [:]
    var pictureFootprints: [String: [String: Double]] = [:]
    var cases = Dictionary(uniqueKeysWithValues: """
    guard liveShortcut missionControlDesktop missionControlFixtures identical minimized hidden sheet nativeTabs fullscreen secondDisplay accessory secureInput secureTyping
    quick commandInterception optionNative cycle shiftRelease escapeEarly escapeVisible return arrows unassigned pointerRest pointerMove pointerClick closeDuringHold
    makeKeyOn makeKeyOff option nativeCalibration busy freeze freezeNative recovery freezeDisable watchdog listingDeadline performance memory pictures10Cold pictures10Warm pictures24Cold pictures24Warm indicator continuity stageManagerOn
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
    var indicatorID: UUID?
    var pictureOnly = false
    var cleanupExercise: String?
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
    func observe(_ app: TestChild, audit: WindowInventory, stage: String, requested: Int? = nil, since: UInt64? = nil, expected: Set<Int>? = nil) throws {
        try gate.check()
        let slots = try app.ask("audit-ids").map { CGWindowID($0) }
        let flags = try app.ask("visibility")
        let reasons = Dictionary(audit.auditRows.filter { $0.key.pid == app.pid }.map { ($0.key.id, $0.reason) },
                                 uniquingKeysWith: { first, _ in first })
        let focus = audit.focused
        let admitted = Set(audit.targets.map { $0.key.id })
        // Unregistered surfaces receive anonymous ordinals after the fixture's own slots.
        let compared = expected.map { Set($0.compactMap { CGWindowID(exactly: $0) }) } ?? []
        let extras = admitted.union(compared).subtracting(slots).sorted()
        let windows = (slots + extras).enumerated().map { slot, id in
            let reason = reasons[id].map { $0.isEmpty ? "Included" : $0 } ?? "Absent from WindowServer list"
            func bit(_ offset: Int) -> Bool? {
                let i = slot * 3 + offset
                return flags.indices.contains(i) ? flags[i] == 1 : nil
            }
            let mismatch = expected.flatMap { desired -> String? in
                if desired.contains(Int(id)) && !admitted.contains(id) { return "missing" }
                if !desired.contains(Int(id)) && admitted.contains(id) { return "extra" }
                return nil
            }
            return FixtureAdmission(slot: slot, reason: reason, mismatch: mismatch, visible: bit(0), onActiveSpace: bit(1), appKitKey: bit(2))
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
                try observe(app, audit: audit, stage: "focusTimeout", requested: index, since: start, expected: Set(expected.map(Int.init)))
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
        var environment = ["FOCUSER_TEST_TAG": String(gate.tag), "FOCUSER_FIXTURES": "\(fixture.pid),\(accessory.pid)"]
        let run = reportURL.deletingPathExtension().lastPathComponent.dropFirst("selftest-".count)
        if let id = UUID(uuidString: String(run)) { environment["FOCUSER_PICTURE_RUN"] = id.uuidString }
        if let indicatorID { environment["FOCUSER_INDICATOR_RUN"] = indicatorID.uuidString }
        worker = try TestChild(executable, ["--selftest-worker", "--tap=session",
            "--shortcut=" + (option ? "option" : "command"), "--make-key=" + (makeKey ? "on" : "off")],
            environment: environment)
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
    func membership(_ name: String, _ app: TestChild, expected: () throws -> Set<Int>,
                    ready: (WindowInventory) throws -> Bool = { _ in true }) throws {
        let start = now()
        while true {
            try gate.check()
            let audit = WindowInventory.read(audit: true, onlyOwner: app.pid)
            let actual = Set(audit.targets.map { Int($0.key.id) })
            let desired = try expected()
            let valid = try ready(audit)
            let match = valid && actual == desired
            if match || elapsed(start) >= 4000 {
                try observe(app, audit: audit, stage: name, since: start, expected: desired)
                try record(name, match, ["expected": Double(desired.count), "missing": Double(desired.subtracting(actual).count),
                    "extra": Double(actual.subtracting(desired).count), "precondition": valid ? 1 : 0, "waitMs": elapsed(start)])
                return
            }
            try pause(0.025)
        }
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
        try membership("identical", fixture, expected: { Set(ids) })
        // The accessory instance shares the fixture bundle identity. Launch it only
        // after the regular instance has published both windows and acquired focus.
        accessory = try TestChild(binary, ["--owned-fixture","--accessory"], environment: env)
        try gate.register(accessory, fixture: true)
        if pictureOnly { return }
        _ = try accessory.ask("count 1")
        try focus(0, owner: accessory, requireAll: true)
        let settingsIDs = Set(try accessory.ask("ids").map(Int.init))
        try membership("accessory", accessory, expected: { settingsIDs })
        try focus()
        try missionControl("missionControlFixtures", only: [fixture.pid,accessory.pid])
        try focus()
        _ = try fixture.ask("hide")
        try membership("hidden", fixture, expected: { [] }, ready: { _ in try fixture.ask("hidden") == [1] })
        try focus(requireAll: true)
        _ = try accessory.ask("order-out 0")
        try wait { WindowInventory.read(onlyOwner: accessory.pid).targets.isEmpty }
        _ = try fixture.ask("minimize 1")
        try membership("minimized", fixture, expected: { [ids[0]] }, ready: { _ in try fixture.ask("minimized 1") == [1] })
        _ = try fixture.ask("restore 1")
        try focus(requireAll: true)
        report.phase = "fixtureSheet"; try save()
        let sheet = try fixture.ask("sheet 0")
        try membership("sheet", fixture, expected: { Set(ids) }, ready: { audit in
            guard let number = sheet.first, number > 0 else { return false }
            return audit.auditRows.contains { $0.key.id == CGWindowID(number) }
        })
        _ = try fixture.ask("unsheet")
        report.phase = "fixtureTabs"; try save()
        let tabbed = try fixture.ask("tab")
        try membership("nativeTabs", fixture, expected: { Set(try fixture.ask("selected-tab").map(Int.init)) },
                       ready: { _ in let selected = try fixture.ask("selected-tab"); return tabbed == [2] && selected.count == 1 })
        _ = try fixture.ask("detach 1")
        try focus(1, requireAll: true)
        if try fixture.ask("second 1") == [1] {
            try membership("secondDisplay", fixture, expected: { Set(ids) }, ready: { audit in
                audit.targets.first { Int($0.key.id) == ids[1] }?.displayID == NSScreen.screens[1].displayNumber && focusedID() == ids[1]
            })
        } else { try untested("secondDisplay", "oneDisplay") }
        report.phase = "fixtureFullscreen"; try save()
        _ = try fixture.ask("fullscreen 1")
        try membership("fullscreen", fixture, expected: {
            let state = try fixture.ask("visibility")
            return state.count >= 3 && state[0] == 1 && state[1] == 1 ? [ids[0]] : []
        }, ready: { _ in try fixture.ask("settled-fullscreen 1") == [1] })
        if try fixture.ask("is-fullscreen 1") == [1] {
            _ = try fixture.ask("fullscreen 1")
            try wait(4) { try fixture.ask("settled-fullscreen 1") == [0] }
        }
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
        let geometry = try worker.ask("row-geometry")
        guard geometry.count == 2 * s.windowCount, (0..<s.windowCount).contains(firstIndex) else { throw TestIssue.panelUnavailable }
        func verticalNeighbor(_ index: Int, by step: Double) -> Int {
            let row = geometry[index * 2] + step, x = geometry[index * 2 + 1]
            return (0..<s.windowCount).filter { geometry[$0 * 2] == row }.min {
                abs(geometry[$0 * 2 + 1] - x) < abs(geometry[$1 * 2 + 1] - x)
            } ?? index
        }
        let expectedDown = verticalNeighbor(firstIndex, by: 1)
        let expectedUp = verticalNeighbor(expectedDown, by: -1)
        var arrows: [String: Double] = ["firstSelection": Double(firstIndex), "next": Double(next.panelIndex),
            "columns": Double(s.columns), "windowCount": Double(s.windowCount), "expectedDown": Double(expectedDown), "expectedUp": Double(expectedUp),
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
                   arrows["up"] == arrows["expectedUp"], arrows)
        _ = try pressAndRead(.enter); try end()
        _ = try completed(s.samples)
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
        let sameWorker = worker.pid
        _ = try worker.ask("live-command")
        try wait { try worker.ask("command-ready") == [1] }
        trigger = .command
        let switched = try quick()
        try record("liveShortcut", switched.verified && worker.pid == sameWorker)
        try startWorker()
    }
    func delivery() throws -> (posted: Double, received: Double) {
        let before = try fixture.ask("plain")[0]
        let start = try gate.key(.tab, down: true)
        try gate.key(.tab, down: false)
        var events: [Double] = []
        try wait(3) { events = try fixture.ask("plain"); return events[0] > before }
        return (Double(start), events[1])
    }
    func freeze() throws {
        _ = try worker.ask("trace-tabs")
        let normalTimes = try (0..<20).map { _ in try delivery() }
        let normalTrace = try worker.ask("tab-trace")
        var busyTimes: [(posted: Double,received: Double)] = []
        var controlTimes: [(posted: Double,received: Double)] = []
        var busyTrace: [Double] = []
        var longestBlockMs = 0.0
        var blocks: [(enabled: [Double], disabled: [Double])] = []
        // Neighboring events form a pair. Alternate AB and BA order within each
        // blocked interval and retain the entire block as the resampling unit.
        while busyTimes.count < 500 {
            let block = blocks.count, first = busyTimes.count
            report.diagnostics["busyBlock"] = Double(block + 1)
            _ = try worker.ask("trace-tabs")
            _ = try worker.ask("busy")
            try wait(0.5) { try worker.ask("control-tap-on") == [1,1] }
            let start = now()
            repeat {
                let enabledFirst = (busyTimes.count + block).isMultiple(of: 2)
                for enabled in [enabledFirst,!enabledFirst] {
                    let reply = try worker.ask(enabled ? "control-tap-on" : "control-tap-off")
                    guard reply.last == 1 else { throw TestIssue.missingSignal }
                    try wait(0.25) { tapEnabled(worker.pid) == enabled }
                    let sample = try delivery()
                    if enabled { busyTimes.append(sample) } else { controlTimes.append(sample) }
                }
            } while busyTimes.count < 500 && busyTimes.count - first < 20 && elapsed(start) < 1150
            let receipt = try worker.ask("control-tap-on")
            report.diagnostics["busyBlockElapsedMs"] = elapsed(start)
            report.diagnostics["busyEndStillBlocked"] = receipt.last ?? -1
            guard receipt.last == 1 else { try save(); throw TestIssue.missingSignal }
            longestBlockMs = max(longestBlockMs,elapsed(start))
            let captured = try worker.ask("tab-trace") // Barrier after the two-second stall.
            let pairs = busyTimes.count - first
            guard captured.count == 2 * pairs else { throw TestIssue.missingSignal }
            busyTrace += captured
            let enabled = busyTimes[first...].map { ($0.received-$0.posted)/1e6 }
            let disabled = controlTimes[first...].map { ($0.received-$0.posted)/1e6 }
            blocks.append((enabled,disabled))
            let on95 = percentile(enabled,95), off95 = percentile(disabled,95)
            report.typingBlocks.append(["pairs":Double(pairs),"enabledP50Ms":percentile(enabled,50),
                "disabledP50Ms":percentile(disabled,50),"enabledP95Ms":on95,"disabledP95Ms":off95,"deltaP95Ms":on95-off95])
            try save()
        }
        func intervals(_ times: [(posted: Double,received: Double)], _ trace: [Double]) -> [[Double]] {
            guard trace.count == times.count * 2 else { return [] }
            return times.enumerated().map { i, sample in
                [(trace[2*i]-sample.posted)/1e6, (trace[2*i+1]-trace[2*i])/1e6,
                 (sample.received-trace[2*i+1])/1e6, (sample.received-sample.posted)/1e6]
            }
        }
        let normal = intervals(normalTimes,normalTrace), busy = intervals(busyTimes,busyTrace)
        report.diagnostics["busyEnabledCount"] = Double(busyTimes.count)
        report.diagnostics["busyControlCount"] = Double(controlTimes.count)
        report.diagnostics["busyMatchedTraceCount"] = Double(busyTrace.count / 2)
        guard normal.count == 20, busy.count == 500, controlTimes.count == 500 else { try save(); throw TestIssue.missingSignal }
        let control = controlTimes.map { ($0.received - $0.posted)/1e6 }
        var numbers: [String: Double] = ["samplesPerBlockedState":500, "normalSamples":20, "busyBlocks":Double(blocks.count),
            "longestPairedBlockMs":longestBlockMs, "controlP50Ms":percentile(control,50),
            "controlP95Ms":percentile(control,95), "controlWorstMs":control.max() ?? -1]
        for (prefix, rows) in [("normal",normal),("busy",busy)] {
            for (index,name) in ["BeforeTap","InsideTap","AfterTap","Total"].enumerated() {
                let v = rows.map { $0[index] }
                numbers[prefix + name + "P50Ms"] = percentile(v,50)
                numbers[prefix + name + "P95Ms"] = percentile(v,95)
                numbers[prefix + name + "WorstMs"] = v.max() ?? -1
            }
        }
        let added = percentile(busy.map { $0[3] },95) - percentile(control,95)
        let inTap = percentile(busy.map { $0[1] },95)
        numbers["addedP95Ms"] = added
        var seed: UInt64 = 20261127
        var estimates: [Double] = []
        for _ in 0..<2000 {
            var on: [Double] = [], off: [Double] = []
            for _ in blocks.indices {
                seed = seed &* 6364136223846793005 &+ 1442695040888963407
                let sample = blocks[Int((seed >> 32) % UInt64(blocks.count))]
                on += sample.enabled; off += sample.disabled
            }
            estimates.append(percentile(on,95) - percentile(off,95))
        }
        let low = percentile(estimates,2.5), high = percentile(estimates,97.5)
        numbers["blockBootstrapLowMs"] = low; numbers["blockBootstrapHighMs"] = high
        if inTap >= 0.25 || (added > 1 && low > 1) { try record("busy", false, numbers) }
        else if added > 1 { try untested("busy", "incrementUnresolved", numbers) }
        else { try record("busy", true, numbers) }
        // Capture the native surface immediately before the stop. Its width depends
        // on the set of running apps and its display can change between fixture groups.
        try startWorker(option: true)
        trigger = .command
        try calibrate()
        try startWorker()
        let priorTimeouts = try worker.ask("timeouts")[0]
        let eventsBefore = try fixture.ask("plain")
        let wasEnabled = tapEnabled(worker.pid)
        try gate.prepareFreeze(worker)
        let stop = now()
        guard kill(worker.pid, SIGSTOP) == 0 else { throw TestIssue.childUnavailable }
        defer { if worker.process.isRunning { kill(worker.pid, SIGCONT) } }
        let monitor = FreezeTapMonitor(worker.pid)
        defer { monitor.stop() }
        let keyTime = try gate.key(.tab, down: true)
        try gate.key(.tab, down: false)
        var deliveryMs: Double?, lateDeliveryMs: Double?, native: Bool?
        var lateKey: UInt64?, nativeAt: Double?, disabledDuringNative = false
        var addedSurfaces = Set<SurfaceShape>()
        func sampleDelivery() throws {
            let events = try fixture.ask("plain")
            if deliveryMs == nil && events[0] > eventsBefore[0] { deliveryMs = (events[1] - Double(keyTime)) / 1e6 }
            if let lateKey, lateDeliveryMs == nil && events[2] > eventsBefore[2] { lateDeliveryMs = (events[3] - Double(lateKey)) / 1e6 }
        }
        while elapsed(stop) < 8000 {
            try gate.check()
            try sampleDelivery()
            if lateKey == nil && (monitor.current.disabledAt != nil || elapsed(stop) > 5500) {
                lateKey = try gate.key(.right, down: true)
                try gate.key(.right, down: false)
            }
            if lateDeliveryMs != nil && nativeAt == nil && nativeSignature.count == 1 && tapEnabled(worker.pid) == false {
                nativeAt = elapsed(stop)
                let dockBefore = surfaces("com.apple.dock")
                try begin()
                let nativeStart = now()
                repeat {
                    try pause(0.04)
                    let during = surfaces("com.apple.dock")
                    addedSurfaces.formUnion(during.subtracting(dockBefore))
                    native = nativeSignature.isSubset(of: during)
                } while native == false && elapsed(nativeStart) < 1000
                disabledDuringNative = tapEnabled(worker.pid) == false
                try press(.escape)
                try wait { nativeSignature.isDisjoint(with: surfaces("com.apple.dock")) }
                try end()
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
        var nativeNumbers = ["probeAfterStopMs": nativeAt ?? -1, "systemSwitcherDetected": native == true ? 1.0 : 0.0,
            "addedSurfaceCount": Double(addedSurfaces.count), "signatureWidth": Double(nativeSignature.first?.width ?? -1),
            "signatureHeight": Double(nativeSignature.first?.height ?? -1)]
        for (i,shape) in addedSurfaces.sorted(by: { ($0.layer,$0.width,$0.height) < ($1.layer,$1.width,$1.height) }).prefix(6).enumerated() {
            nativeNumbers["surface\(i)Layer"] = Double(shape.layer)
            nativeNumbers["surface\(i)Width"] = Double(shape.width)
            nativeNumbers["surface\(i)Height"] = Double(shape.height)
        }
        if let native, disabledDuringNative { try record("freezeNative", native, nativeNumbers) }
        else { try untested("freezeNative", native == nil ? "noCalibratedDockSignal" : "disableUnconfirmedDuringProbe", nativeNumbers) }
        try wait(2) { tapEnabled(worker.pid) == true }
        let forward = try quick()
        let count = try state().samples
        try gate.key(.shift, down: true); try begin(); try gate.key(.shift, down: false); try end()
        let reverse = try completed(count)
        let enabledAt = monitor.current.enabledAgainAt.map { Double($0-resumed)/1e6 } ?? -1
        try record("recovery", forward.verified && reverse.verified,
            ["resumeToEnabledObservationMs": enabledAt, "forwardFocusMs": forward.latency,"reverseFocusMs": reverse.latency])
    }
    func watchdog() throws {
        let before = try worker.ask("stall")[0]
        let monitor = FreezeTapMonitor(worker.pid)
        defer { monitor.stop() }
        let start = try gate.key(.tab, down: true)
        try gate.key(.tab, down: false)
        try wait(1) { monitor.current.disabledAt != nil }
        guard let off = monitor.current.disabledAt else { throw TestIssue.missingSignal }
        let previous = try fixture.ask("plain")[2]
        let arrow = try gate.key(.right, down: true)
        try gate.key(.right, down: false)
        var delivery = -1.0
        try wait(2) {
            let events = try fixture.ask("plain")
            if events[2] > previous { delivery = (events[3] - Double(arrow)) / 1e6; return true }
            return false
        }
        let deliveredWhileDisabled = tapEnabled(worker.pid) == false
        try wait(2) { tapEnabled(worker.pid) == true }
        let recovered = try quick()
        let disables = try worker.ask("watchdogs")[0] - before
        let offMs = (Double(off) - Double(start)) / 1e6
        try record("watchdog", disables == 1 && offMs <= 500 && deliveredWhileDisabled && recovered.verified,
                   ["disableMs": offMs, "arrowMs": delivery, "deliveredWhileDisabled": deliveredWhileDisabled ? 1 : 0,
                    "verifiedAfterRecovery": recovered.verified ? 1 : 0, "watchdogNotifications": disables])
    }

    func percentile(_ values: [Double], _ percent: Double) -> Double {
        guard !values.isEmpty else { return -1 }
        let ordered = values.sorted()
        return ordered[Int(ceil(Double(ordered.count) * percent / 100)) - 1]
    }
    func performance() throws {
        // Re-open the window closed by the stale-target test, then add disposable windows.
        for index in ids.indices { _ = try fixture.ask("focus \(index)") }
        _ = try fixture.ask("count 10")
        try focus(requireAll: true)
        let warm = try hold()
        try press(.escape); try end(); _ = try completed(warm.samples)
        var listings: [Double] = [], frames: [Double] = [], moves: [Double] = [], counts: [Double] = []
        var totalCost = 0.0, timedEvents = 0.0, stages = [[Double]](repeating: [], count: 4)
        let baseline = try worker.ask("timing")
        for _ in 0..<50 {
            let open = try hold()
            try press(.tab)
            try wait { try state().selection != open.selection }
            try press(.escape); try end()
            let result = try completed(open.samples)
            let values = try worker.ask("timing")
            guard values.count == 9, result.canceled, result.panel >= 0, values[0] >= 0, values[1] >= 0 else { throw TestIssue.missingSignal }
            listings.append(values[0]); frames.append(result.panel - 80); moves.append(values[1]); counts.append(values[4])
            for i in stages.indices { stages[i].append(values[5 + i]) }
            timedEvents = values[2] - baseline[2]; totalCost = values[3] - baseline[3]
        }
        _ = try fixture.ask("count 30")
        try focus(requireAll: true)
        let many = try hold()
        try press(.escape); try end()
        let after = try completed(many.samples)
        let numbers: [String: Double] = ["heldSessions": Double(frames.count), "listedMin": counts.min() ?? 0, "listedMax": counts.max() ?? 0,
            "frontP50Ms": percentile(stages[0],50), "quartzAndSetupP50Ms": percentile(stages[1],50), "ownerChecksP50Ms": percentile(stages[2],50),
            "quartzSnapshotP50Ms": percentile(stages[3],50), "quartzSnapshotP95Ms": percentile(stages[3],95),
            "frontP95Ms": percentile(stages[0],95), "quartzAndSetupP95Ms": percentile(stages[1],95), "ownerChecksP95Ms": percentile(stages[2],95),
            "fixtureWindows": 10, "listingP50Ms": percentile(listings,50), "listingP95Ms": percentile(listings,95),
            "frameAfterDelayP50Ms": percentile(frames,50), "frameAfterDelayP95Ms": percentile(frames,95),
            "moveP50Ms": percentile(moves,50), "moveP95Ms": percentile(moves,95), "peak30Bytes": after.peak,
            "peakWindowCount": Double(many.windowCount), "tapEvents": timedEvents, "meanCallbackMicroseconds": totalCost / max(1,timedEvents) / 1000]
        try record("performance", frames.count == 50 && many.windowCount == 30 && timedEvents > 0 && after.peak > 0, numbers)
    }
    func memory() throws {
        let idle = try worker.ask("footprint")[0]
        let beforePictures = try pictureMetrics()
        var peak = idle, count = 0, latencies: [Double] = [], panels = 0
        var previous = focusedID()
        for ordinal in 1...100 {
            let sample = try quick()
            let current = focusedID()
            let expected = ids.first { $0 != previous }
            if sample.verified && expected == current { count += 1; latencies.append(sample.latency) }
            else {
                let v = try worker.ask("last-focus")
                let labels = ["verified","listingDeadline","noSelection","superseded","validationDeadline","ineligibleTarget","outsideFixture","requestDenied","verificationDeadline"]
                let code = Int(v[1])
                func identity(_ observed: Int) -> String {
                    if observed == previous { return "original" }
                    if observed == expected { return "expected" }
                    return observed == 0 ? "unknown" : "other"
                }
                try pause(0.2)
                report.missedSwitches.append(MissedSwitch(ordinal: ordinal,reason: labels.indices.contains(code) ? labels[code] : "unknown",
                    selectedExpected: Int(v[0]) == expected, requested: sample.requested, verified: sample.verified,
                    focusAtCompletion: identity(current), focusAfter200Ms: identity(focusedID()), releaseToListMs: v[2], listingMs: v[3], finishedRelativeToReleaseMs: v[4]))
                try save()
            }
            previous = focusedID()
            if sample.panel >= 0 { panels += 1 }
            peak = max(peak, sample.peak)
        }
        try pause(0.5)
        let after = try worker.ask("footprint")[0]
        let afterPictures = try pictureMetrics()
        let requests = afterPictures["totalRequests"]! - beforePictures["totalRequests"]!
        let discoveries = afterPictures["totalDiscoveries"]! - beforePictures["totalDiscoveries"]!
        try record("memory", count == 100 && panels == 0 && requests == 0 && discoveries == 0 && idle > 0 && after > 0, [
            "sessions": 100, "verified": Double(count), "requests":requests, "discoveries":discoveries,
            "idleBeforeBytes": idle, "sampledPeakBytes": peak, "idleAfterBytes": after, "panels": Double(panels),
            "releaseToVerifiedP50Ms": percentile(latencies,50), "releaseToVerifiedP95Ms": percentile(latencies,95)])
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
        build.environment = ProcessInfo.processInfo.environment.merging(["FOCUSER_BUILD_TESTING": "1", "FOCUSER_BUILD_NUMBER": "2"]) { _, v in v }
        try build.run()
        defer { if build.isRunning { build.waitUntilExit() } }
        while build.isRunning { try pause(0.05) }
        guard build.terminationStatus == 0 else { throw TestIssue.rebuild }
        try startWorker()
        let after = try worker.ask("grants")
        let tested = try quick()
        try record("continuity", before.count == 3 && after.count == 3 && before.prefix(2) == after.prefix(2) &&
                   before[2] == 1 && after[2] == 2 && tested.verified, ["axBefore": before[0], "axAfter": after[0],
                  "screenBefore": before[1], "screenAfter": after[1], "versionBefore": before[2],"versionAfter": after[2],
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
        guard bundle.path.hasSuffix("/build/Focuser.app"), !bundle.path.contains("/spikes/switching/"),
              NSRunningApplication.runningApplications(withBundleIdentifier: "local.focuser").allSatisfy({ $0.processIdentifier == getpid() })
              else { throw TestIssue.unsafeBaseline }
        report.phase = "waitingForIdle"; try save()
        let events: [CGEventType] = [.keyDown,.keyUp,.flagsChanged,.mouseMoved,.leftMouseDown,.leftMouseUp,.rightMouseDown,
            .rightMouseUp,.otherMouseDown,.otherMouseUp,.scrollWheel,.leftMouseDragged,.rightMouseDragged,.otherMouseDragged,.tabletPointer,.tabletProximity]
        func idleSeconds() -> Double {
            events.map { CGEventSource.secondsSinceLastEventType(.hidSystemState, eventType: $0) }.min() ?? 0
        }
        let argument = CommandLine.arguments.first { $0.hasPrefix("--idle-until=") }
        let latest = Date().addingTimeInterval(1800)
        let deadline = argument.flatMap { Double($0.dropFirst("--idle-until=".count)) }.map { min(latest, Date(timeIntervalSince1970: $0)) } ?? latest
        let waiting = now()
        while idleSeconds() < 60 {
            guard Date() < deadline else { throw TestIssue.idleTimeout }
            RunLoop.current.run(until: min(deadline,Date(timeIntervalSinceNow: 1)))
        }
        report.diagnostics["idleGateWaitMs"] = elapsed(waiting)
        try gate.start(executable, runID: String(reportURL.deletingPathExtension().lastPathComponent.dropFirst("selftest-".count)))
        guard idleSeconds() >= 60 else { gate.abort(); throw TestIssue.interrupted }
        try record("guard", true, ["accessibility": 1,"postAccess": 1,"screenRecording": CGPreflightScreenCaptureAccess() ? 1 : 0])
        report.desktops.merge(Desktops().diagnostics) { _, live in live }
        let baselineStart = now()
        repeat {
            try gate.check()
            let initial = WindowInventory.read()
            original = initial.targets.first { $0.key == initial.focused }
            if original != nil { break }
            report.diagnostics["baselineFrontKnown"] = initial.front == nil ? 0 : 1
            report.diagnostics["baselineFocusedWindowKnown"] = initial.focused == nil ? 0 : 1
            report.diagnostics["baselineIncludedCount"] = Double(initial.targets.count)
            try pause(0.05)
        } while elapsed(baselineStart) < 2000
        guard original != nil else { throw TestIssue.unsafeBaseline }
        originalPoint = CGEvent(source: nil)?.location
        try untested("stageManagerOn", "settingsUnchanged")
        try untested("secureTyping", "noKeysDuringSecureInput")
        if CommandLine.arguments.contains("--clean-install") {
            report.cases = report.cases.filter { $0.key == "guard" }
            for name in ["installedShortcut", "productionIdle", "installedQuit"] { try untested(name, "pending") }
            try cleanInstall()
            report.termination = "completed"
            return
        }
        if pictureOnly {
            report.cases = report.cases.filter { $0.key == "guard" }
            try fixtures()
            if CommandLine.arguments.contains("--native-panel") {
                try captureNativePanel()
                report.termination = "completed"
                return
            }
            try startWorker()
            if CommandLine.arguments.contains("--picture-fade") { try pictureFadeChecks() }
            else if CommandLine.arguments.contains("--outside-click") { try outsideClickChecks() }
            else if CommandLine.arguments.contains("--icon-panel") { try iconPanelChecks() }
            else if CommandLine.arguments.contains("--hold-panel") { try heldPanelChecks() }
            else if CommandLine.arguments.contains("--balanced-rows") { try balancedRowChecks() }
            else if CommandLine.arguments.contains("--panel-renders") { try panelRenders(); try livePanelRenders() }
            else if CommandLine.arguments.contains("--glass-comparison") { try livePanelRenders(compareGlass: true) }
            else if CommandLine.arguments.contains("--settings") { try settingsChecks() }
            else if CommandLine.arguments.contains("--measure-retention") { try retentionMeasurements() }
            else if CommandLine.arguments.contains("--measure-switching") {
                try switchingMeasurements()
            }
            else if CommandLine.arguments.contains("--panel-level") { try panelLevelChecks() }
            else if CommandLine.arguments.contains("--picture-display-memory") { try displayMemory() }
            else if let cleanupExercise { try exerciseCleanup(cleanupExercise) }
            else if indicatorID != nil { try indicatorExercise() } else { try pictureChecks() }
            report.termination = "completed"
            return
        }
        try untested("indicator", "separateMenuBarObservation")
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
        try group("variants", ["makeKeyOn","makeKeyOff","option","optionNative","liveShortcut"]) { try variants() }
        try group("watchdog", ["watchdog"]) { try watchdog() }
        try group("listingDeadline", ["listingDeadline"]) {
            let before = focusedID()
            _ = try worker.ask("list-soon")
            let accepted = try quick(), chosen = focusedID()
            _ = try worker.ask("list-late")
            let start = now(), refused = try quick(), duration = elapsed(start)
            try pause(0.15)
            let unchanged = chosen == focusedID()
            let previous = try state().samples
            _ = try worker.ask("short-main-stall")
            try begin(); try end()
            let lateMain = try completed(previous)
            let trace = try worker.ask("last-focus")
            try record("listingDeadline", accepted.verified && before != chosen && accepted.panel < 0 && refused.rejected &&
                       !refused.requested && unchanged && lateMain.verified && lateMain.panel < 0 && focusedID() == before &&
                       trace[4] <= 150 && trace[2] >= 150, ["acceptedMs": accepted.latency, "timeoutObservedMs": duration,
                       "listReadyRelativeToReleaseMs": trace[4], "mainDeliveryMs": trace[2], "lateMainVerifiedMs": lateMain.latency])
        }
        try group("memory", ["memory"]) { try memory() }
        try group("freeze", ["busy","freeze","freezeDisable","freezeNative","recovery"]) { try freeze() }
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
        try group("panelLevel", ["panelLevel","fullscreenPanel"]) { try panelLevelChecks() }
        try group("performance", ["performance"]) { try performance() }
        try group("pictures", SelfTest.pictureCases) { try pictureChecks() }
        try group("settings", SelfTest.settingsCases) { try settingsChecks() }
        report.termination = "completed"
    }
    func exerciseCleanup(_ path: String) throws {
        _ = try worker.ask("pictures-off")
        _ = try hold()
        try gate.key(.right, down: true)
        try wait { TestKey.command.isDown && TestKey.right.isDown }
        report.phase = "midHold-" + path
        report.diagnostics["modifierDownBeforeExit"] = 1
        report.diagnostics["ordinaryKeyDownBeforeExit"] = 1
        try save()
        switch path {
        case "focus-loss":
            gate.simulateFocusLoss()
            try press(.escape) // throws at the same ownership gate as a system dialog
        case "coordinator-crash": kill(getpid(), SIGKILL)
        case "custodian-crash":
            gate.simulateCustodianCrash()
            try wait { gate.interrupted }
            throw TestIssue.guardUnavailable
        case "interruption": gate.abort(); throw TestIssue.interrupted
        default: throw TestIssue.preflight
        }
    }
    func cleanup() {
        if openedOverview, let tree = try? dockCards({}), tree.overview { try? toggleMissionControl() }
        gate.releaseHeld()
        if let original {
            let front = frontPID()
            let ownsFront = front != nil && (front == fixture?.pid || front == accessory?.pid || (front == worker?.pid && gate.foregroundIsFixture()))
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
        worker?.stop()
        let audit = gate.close()
        let clean = audit["remainingCount"] == 0 && audit["repairCount"] == 0
        report.cases["cleanup"] = Outcome(clean ? "Passed" : "Failed", clean ? "hidReleaseVerified" : "hidReleaseNeededRepair", audit)
        if let cleanupExercise {
            let expected = cleanupExercise == "focus-loss" ? "noFixtureFocus" : "interrupted"
            let pass = report.phase == "midHold-" + cleanupExercise && report.termination == expected && clean &&
                !TestKey.command.isDown && !TestKey.right.isDown
            let reachedHold = report.phase == "midHold-" + cleanupExercise
            report.cases["midHoldCleanup"] = Outcome(reachedHold ? (pass ? "Passed" : "Failed") : "Untested", report.termination, audit)
            if pass { report.termination = "completed" }
        }
        UserDefaults.standard.removePersistentDomain(forName: WorkerControl.suite(gate.tag))
    }
}

@MainActor func runSelfTest(_ id: UUID) -> Int32 {
    signal(SIGPIPE, SIG_IGN)
    let atEntry = Desktops().diagnostics
    _ = NSApplication.shared
    let root = (0..<2).reduce(Bundle.main.bundleURL) { p, _ in p.deletingLastPathComponent() }
    let test = SelfTest(root.appendingPathComponent("local/m3/selftest-\(id.uuidString).json"))
    test.pictureOnly = ["--native-panel","--picture-fade","--outside-click","--icon-panel","--hold-panel","--balanced-rows","--glass-comparison","--measure-switching","--measure-retention","--clean-install","--settings","--pictures","--pictures-memory-first","--picture-display-memory","--panel-level","--panel-renders","--indicator"].contains(where: CommandLine.arguments.contains)
    if CommandLine.arguments.contains("--indicator") { test.indicatorID = id }
    let cleanupModes = ["focus-loss", "custodian-crash","coordinator-crash","interruption"]
    test.cleanupExercise = cleanupModes.first { CommandLine.arguments.contains("--cleanup-" + $0) }
    if test.cleanupExercise != nil { test.pictureOnly = true }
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

#endif
