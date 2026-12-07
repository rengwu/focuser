#if FOCUSER_TESTING
import AppKit
import FocuserCore

extension SelfTest {
    static let pictureCases = ["pictures10Cold","pictures10Warm","pictures24Cold","pictures24Warm","pictures30Cold",
        "picturesOff","picturesDenied","pictureFocusChange","pictureRequestRace","pictureDismissal","pictureMemory","pictureRenders","livePanelRenders","pictureQuick"]
    func fixtureCount(_ count: Int) throws {
        guard try fixture.ask("resize \(count)") == [1] else { throw TestIssue.fixtureUnavailable }
        try focus(requireAll: true)
    }
    func dismiss(_ s: SwitchState) throws {
        try press(.escape); try end(); _ = try completed(s.samples)
    }
    func pictureMetrics() throws -> [String: Double] {
        let keys = ["discoveries","discoveryMs","cacheHitsAtReveal","requests","published","selectedAvailableMs",
                    "firstFiveAvailableMs","allAvailableMs","maxInFlight","maxCacheBytes","sampledPeakBytes",
                    "selectedRequestedFirst","totalRequests","totalDiscoveries","lateDiscarded","inFlight","cacheBytes",
                    "selectedFreshMs","firstFiveFreshMs","allFreshMs","requestsWithinTwoSeconds"]
        let values = try worker.ask("pictures")
        guard keys.count == values.count else { throw TestIssue.missingSignal }
        return Dictionary(uniqueKeysWithValues: zip(keys, values))
    }
    func pictureFadeChecks() throws {
        try fixtureCount(10)
        guard try worker.ask("grants")[1] == 1,
              try worker.ask("render-style glass light pictures 128") == [1],
              try worker.ask("preferences-keep-open-on") == [1] else { throw TestIssue.preflight }
        try wait { try worker.ask("preferences-keep-open-ready") == [1] }
        _ = try worker.ask("clear-pictures")
        let seed = try hold()
        try wait(5) { try pictureMetrics()["allFreshMs"]! >= 0 }
        try dismiss(seed)

        report.phase = "warmPictureFadeFrame"; try save()
        var frames: [Double] = [], prepared = 0
        for _ in 0..<10 {
            let open = try hold()
            let metrics = try pictureMetrics()
            let fades = try worker.ask("picture-fades")
            frames.append(try worker.ask("picture-frame")[0] - Double(Settings.defaultPanelDelay))
            if metrics["cacheHitsAtReveal"] == 10, fades[1] == 0 { prepared += 1 }
            try dismiss(open)
        }
        let p50 = percentile(frames, 50), p95 = percentile(frames, 95)
        try record("warmPictureFadeFrame", prepared == frames.count && p50 >= 0 && p50 <= 16 && p95 <= 50,
                   ["samples": Double(frames.count), "preparedWithoutFade": Double(prepared), "p50Ms": p50, "p95Ms": p95])

        report.phase = "pictureFadeCPU"; try save()
        try pause(2.1) // All ten cached pictures are eligible for refresh.
        guard let first = processUsage(worker.pid) else { throw TestIssue.childUnavailable }
        let start = now()
        let open = try hold()
        try end()
        var peakFades = 0.0
        try wait(5) {
            peakFades = max(peakFades, try worker.ask("picture-fades")[0])
            return try pictureMetrics()["published"] == 10
        }
        let metrics = try pictureMetrics()
        try pause(max(0, 10 - elapsed(start) / 1000))
        guard let last = processUsage(worker.pid) else { throw TestIssue.childUnavailable }
        let usage = idleUsage(first, last, seconds: elapsed(start) / 1000)
        let remaining = try worker.ask("picture-fades")
        try press(.escape); _ = try completed(open.samples)
        let hiddenKeys = try worker.ask("picture-fades")[2]
        let reduced = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        try record("pictureFadeCPU", metrics["cacheHitsAtReveal"] == 10 && metrics["published"] == 10 &&
                   (reduced ? peakFades == 0 : peakFades > 0) && remaining[0] == 0 && hiddenKeys == 0,
                   ["cacheHits": metrics["cacheHitsAtReveal"]!, "updates": metrics["published"]!,
                    "peakFadingTiles": peakFades, "remainingFades": remaining[0], "visibleModelKeysAtEnd": remaining[2],
                    "hiddenModelKeys": hiddenKeys, "seconds": usage["wallSeconds"]!,
                    "percentOfOneCore": usage["percentOfOneCore"]!])
    }

    func indicatorExercise() throws {
        guard let indicatorID, try worker.ask("grants")[1] == 1 else { throw TestIssue.preflight }
        let url = reportURL.deletingLastPathComponent().appendingPathComponent("indicator-\(indicatorID.uuidString).txt")
        let file = try FileHandle(forWritingTo: url)
        defer { try? file.close() }
        func mark(_ phase: String) throws {
            try file.seekToEnd()
            try file.write(contentsOf: Data("\(now()) 0 \(phase) -1 wallUnixSeconds=\(Date().timeIntervalSince1970)\n".utf8))
        }
        try fixtureCount(10)
        try mark("baseline"); try pause(3)
        try mark("quick-phase")
        for _ in 0..<6 { _ = try quick(); try pause(0.25) }
        try pause(6)
        try mark("held-phase")
        let held = try hold(); try pause(2); try dismiss(held)
        try pause(12)
        try mark("repeat-phase")
        for _ in 0..<5 { let s = try hold(); try pause(0.45); try dismiss(s); try pause(0.45) }
        try mark("after-repeats"); try pause(15); try mark("end")
        try untested("indicator", "requiresMenuBarImages")
    }

    func pictureBatch(_ count: Int, warm: Bool, displayCount: Int = 1, prefix: String = "pictures", refresh: Bool = false, profile: String? = nil) throws {
        if !warm { _ = try worker.ask("clear-pictures") }
        let s = try hold()
        let start = now()
        var m = try pictureMetrics()
        while elapsed(start) < 3500 {
            let finished = refresh ? m["allFreshMs"]! >= 0 : m["allAvailableMs"]! >= 0
            if m["discoveryMs"]! >= 0 && m["inFlight"] == 0 && finished { break }
            try pause(0.015); m = try pictureMetrics()
        }
        m["fixtureWindows"] = Double(s.windowCount)
        m["visibleWindows"] = try worker.ask("picture-geometry")[0]
        m["frameAfterDelayMs"] = try worker.ask("picture-frame")[0] - 80
        let tileCounts = try worker.ask("measure-picture-tiles")
        m["visiblePanels"] = Double(tileCounts.count)
        m["fewestPicturesOnAPanel"] = tileCounts.min() ?? 0
        if let profile { try profilePictures(profile) }
        if refresh && count == 30 && displayCount > 1 { try profilePictures("mirrored30Visible") }
        try dismiss(s)
        let pass = tileCounts.count == displayCount && s.windowCount == count && m["discoveries"] == 1 && m["maxInFlight"]! <= 2 &&
            m["maxCacheBytes"]! <= Double(PictureCache<Int, Int>.byteLimit) && m["allAvailableMs"]! >= 0 &&
            (warm ? (m["cacheHitsAtReveal"]! > 0 && m["requestsWithinTwoSeconds"] == 0) : (m["published"] == Double(count) && m["selectedRequestedFirst"] == 1))
        let temperatures = refresh ? "Refreshed" : (warm ? "Warm" : "Cold")
        try record("\(prefix)\(count)\(temperatures)", pass && (!refresh || m["allFreshMs"]! >= 0), m)
    }
    /// A second signed fixture takes focus while pictures are being requested.
    /// Its window stands in for the system confirmation without changing a grant.
    func pictureFocusChange() throws {
        _ = try worker.ask("clear-pictures")
        let session = try hold()
        try wait { try pictureMetrics()["requests"]! > 0 }
        _ = try accessory.ask("count 1")
        try focus(owner: accessory)
        let interruptedWindow = focusedID()
        try wait { try !state().visible }
        let visibleBeforeRelease = try state().visible
        try end()
        let result = try completed(session.samples)
        let stayed = frontPID() == accessory.pid && focusedID() == interruptedWindow
        try record("pictureFocusChange", stayed && !visibleBeforeRelease && result.canceled && !result.requested,
                   ["otherFixtureFocusedBeforeRelease": 1, "panelStillVisible": visibleBeforeRelease ? 1 : 0,
                    "focusRequested": result.requested ? 1 : 0, "otherFixtureStillFocused": stayed ? 1 : 0,
                    "selectionVerified": result.verified ? 1 : 0])
        _ = try accessory.ask("order-out 0")
        try focus(requireAll: true)
    }
    func pictureRequestRace() throws {
        let session = try hold()
        let original = focusedID()
        let ids = try fixture.ask("ids").map(Int.init)
        guard let index = ids.firstIndex(where: { $0 != original && $0 != session.selection }) else { throw TestIssue.fixtureUnavailable }
        _ = try worker.ask("pause-focus-request")
        try end()
        try wait { try worker.ask("focus-request-paused") == [1] }
        let acknowledged = try fixture.ask("focus \(index)") == [1]
        try wait { focusedID() == ids[index] }
        _ = try worker.ask("resume-focus-request")
        let result = try completed(session.samples)
        let reason = try worker.ask("last-focus")[1]
        let stayed = frontPID() == fixture.pid && focusedID() == ids[index]
        try record("pictureRequestRace", acknowledged && stayed && !result.requested && result.rejected &&
                   reason == Double(FocusOutcome.superseded.rawValue),
                   ["ownerUnchanged": 1, "changedBetweenReleaseAndRequest": 1, "focusRequested": result.requested ? 1 : 0,
                    "replacementStillFocused": stayed ? 1 : 0, "superseded": reason == Double(FocusOutcome.superseded.rawValue) ? 1 : 0])
    }
    func pictureChecks() throws {
        for name in Self.pictureCases { report.cases[name] = Outcome("Untested", "pending") }
        try fixtureCount(10)
        let granted = try worker.ask("grants")[1] == 1
        let memoryFirst = CommandLine.arguments.contains("--pictures-memory-first")
        try profilePictures("beforePictureChecks")
        if granted && memoryFirst { try pictureMemory(heavyFirst: false) }
        for (label, op) in [("picturesOff","pictures-off"),("picturesDenied","deny-pictures")] {
            var seeded = 0.0
            if granted {
                let seed = try hold()
                try wait { try pictureMetrics()["allAvailableMs"]! >= 0 }
                seeded = try pictureMetrics()["cacheBytes"]!
                try dismiss(seed)
            }
            _ = try worker.ask(op)
            let s = try hold(); try pause(0.15)
            var m = try pictureMetrics()
            m["seededBytes"] = seeded
            try dismiss(s)
            try record(label, s.visible && m["discoveries"] == 0 && m["requests"] == 0 && m["cacheBytes"] == 0, m)
            _ = try worker.ask(label == "picturesOff" ? "pictures-on" : "allow-pictures")
        }
        let before = try pictureMetrics()
        for _ in 0..<10 { _ = try quick() }
        let after = try pictureMetrics()
        try record("pictureQuick", after["totalRequests"] == before["totalRequests"] && after["totalDiscoveries"] == before["totalDiscoveries"],
                   ["quickSwitches":10, "requests":after["totalRequests"]! - before["totalRequests"]!,
                    "discoveries":after["totalDiscoveries"]! - before["totalDiscoveries"]!])
        guard granted else {
            for name in Self.pictureCases where report.cases[name]?.reason == "pending" { try untested(name, "screenRecordingMissing") }
            return
        }
        try pictureFocusChange()
        try pictureRequestRace()
        for count in [10,24,30] {
            try fixtureCount(count)
            try pictureBatch(count, warm: false)
            if count < 30 { try pictureBatch(count, warm: true) }
            try profilePictures("after\(count)Windows")
        }
        let discardBaseline = try pictureMetrics()["lateDiscarded"]!
        _ = try worker.ask("clear-pictures")
        let s = try hold()
        try wait { try pictureMetrics()["requests"]! > 0 }
        try dismiss(s)
        let closed = try pictureMetrics()
        try pause(0.35)
        let settled = try pictureMetrics()
        try record("pictureDismissal", closed["requests"] == settled["requests"] && closed["published"] == settled["published"] &&
                   closed["cacheBytes"] == settled["cacheBytes"] && settled["requests"]! < 30 && settled["inFlight"] == 0, ["submitted": settled["requests"]!,
                   "publishedAtDismissal": closed["published"]!, "publishedAfterWait": settled["published"]!,
                   "cacheBytesAtDismissal": closed["cacheBytes"]!, "cacheBytesAfterWait": settled["cacheBytes"]!,
                   "lateDiscarded": settled["lateDiscarded"]! - discardBaseline])
        try panelRenders()
        try profilePictures("afterViewRenders")
        try livePanelRenders()
        try profilePictures("afterLiveRenders")
        if !memoryFirst { try pictureMemory(heavyFirst: true) }
    }
    func pictureMemory(heavyFirst: Bool, mirrored: Bool = false) throws {
        try fixtureCount(10)
        let initial = try worker.ask("footprint")[0]
        var shown = 0, peak = 0.0
        var warmFrame = 0.0, warmMain = 0.0
        let displays = mirrored ? NSScreen.screens.count : 1
        for ordinal in 1...100 {
            let session = try hold()
            guard try worker.ask("measure-placement").count == displays else { throw TestIssue.panelUnavailable }
            if ordinal == 100 {
                warmFrame = try worker.ask("picture-frame")[0] - 80
                warmMain = try worker.ask("measure-main-ms")[0]
            }
            try wait { try pictureMetrics()["allAvailableMs"]! >= 0 }
            let m = try pictureMetrics()
            if m["cacheHitsAtReveal"]! + m["published"]! >= 10 { shown += 1 }
            peak = max(peak, m["sampledPeakBytes"]!)
            try dismiss(session)
        }
        try pause(1)
        let oneSecond = try worker.ask("footprint")[0]
        let waitStarted = now()
        try wait(Switcher.hiddenViewRetention + 3) { try worker.ask("measure-views") == [0] }
        try pause(0.25)
        let final = try worker.ask("footprint")[0], idleSeconds = 1 + elapsed(waitStarted) / 1000
        try profilePictures(mirrored ? "mirroredIdleAfter100" : "idleAfter100")
        let reopened = try hold()
        let reopenedFrame = try worker.ask("picture-frame")[0] - 80, reopenedMain = try worker.ask("measure-main-ms")[0]
        try dismiss(reopened)
        try record(mirrored ? "mirroredPictureMemory" : "pictureMemory", shown == 100 && final > 0 && final <= 40 * 1048576,
                   ["heldSwitchesWithPictures": Double(shown), "visiblePanels":Double(displays), "afterOneSecondBytes":oneSecond, "idleSeconds":idleSeconds,
                    "warmReuseAfterDelayMs":warmFrame, "warmReuseMainMs":warmMain,
                    "afterReleaseFrameMs":reopenedFrame, "afterReleaseMainMs":reopenedMain, "beforeBytes":initial, "idleAfterBytes":final,"sampledPeakBytes":peak,
                    "heavyCasesFirst": heavyFirst ? 1 : 0, "cacheAtIdleBytes": try pictureMetrics()["cacheBytes"]!])
    }
    func prepareRenderFixtures(compactTitles: Bool = false) throws -> Int {
        let display = NSScreen.screens.firstIndex { screen in
            screen.displayNumber.map { CGDisplayIsBuiltin($0) != 0 } == true
        } ?? 0
        guard try fixture.ask("resize 3") == [1], try fixture.ask("render-display \(display)") == [1]
        else { throw TestIssue.fixtureUnavailable }
        try focus(0, requireAll: true)
        guard try fixture.ask(compactTitles ? "illustrate-compact" : "illustrate") == [1] else { throw TestIssue.fixtureUnavailable }
        return display
    }
    func balancedRowChecks() throws {
        let display = try prepareRenderFixtures()
        for count in [3, 10, 11] {
            let renderCase = "hiddenRows\(count)", frameCase = "wrappedFrame\(count)"
            try untested(renderCase, "pending")
            if count > 3 { try untested(frameCase, "pending") }
            report.phase = "rowFixtures\(count)"; try save()
            try fixtureCount(count)
            guard try fixture.ask("render-display \(display)") == [1], try fixture.ask("row-shapes") == [1],
                  try fixture.ask("illustrate") == [1] else { throw TestIssue.fixtureUnavailable }
            try startWorker()
            try focus(requireAll: true)
            if count > 3 {
                report.phase = frameCase; try save()
                guard try worker.ask("render-style glass light pictures 128") == [1] else { throw TestIssue.missingSignal }
                _ = try worker.ask("deny-pictures")
                var cold = 0.0, warm: [Double] = []
                for ordinal in 0...50 {
                    let open = try hold()
                    let shape = try worker.ask("picture-geometry")
                    let frame = try worker.ask("picture-frame")
                    try dismiss(open)
                    guard open.windowCount == count, shape.count >= 4, shape[3] > 1,
                          frame.count == 1, frame[0] >= Double(Settings.defaultPanelDelay) else { throw TestIssue.panelUnavailable }
                    let afterDelay = frame[0] - Double(Settings.defaultPanelDelay)
                    if ordinal == 0 { cold = afterDelay } else { warm.append(afterDelay) }
                }
                _ = try worker.ask("allow-pictures")
                try record(frameCase, percentile(warm, 50) <= 16 && percentile(warm, 95) <= 50,
                           ["coldAfterDelayMs": cold, "warmSamples": Double(warm.count),
                            "warmP50Ms": percentile(warm, 50), "warmP95Ms": percentile(warm, 95)])
            }
            report.phase = renderCase; try save()
            guard try worker.ask("render-style glass light pictures 128") == [1] else { throw TestIssue.missingSignal }
            let open = try hold()
            try wait { try pictureMetrics()["allAvailableMs"]! >= 0 }
            let result = try worker.ask("render-hidden-rows")
            try dismiss(open)
            guard result.count == count + 2 else { throw TestIssue.panelUnavailable }
            let rows = result.dropFirst(2)
            var numbers = ["pictureHeight": result[0], "width": result[1]]
            for row in Set(rows) { numbers["row\(Int(row) + 1)"] = Double(rows.filter { $0 == row }.count) }
            try record(renderCase, open.windowCount == count && result[0] == 128 &&
                       (count == 3 ? Set(rows).count == 1 : Set(rows).count > 1), numbers)
        }
    }
    func panelRenders() throws {
        var renders = 0, heights = 0, wrappedRows = 0.0
        func render(_ material: String, _ appearance: String, _ mode: String, _ height: Int, _ count: Int) throws {
            report.phase = "render-\(material)-\(appearance)-\(mode)-\(height)-\(count)"
            try save()
            guard try worker.ask("render-style \(material) \(appearance) \(mode) \(height)") == [1] else { throw TestIssue.missingSignal }
            _ = try worker.ask("clear-pictures")
            let s = try hold()
            guard s.windowCount == count else {
                report.diagnostics["renderExpectedWindows"] = Double(count)
                report.diagnostics["renderListedWindows"] = Double(s.windowCount)
                let observed = try fixtureInventory(fixture, "renderCountMismatch")
                report.diagnostics["renderFixtureWindowsAfterMismatch"] = Double(observed.targets.count)
                try save()
                throw TestIssue.fixtureUnavailable
            }
            if mode == "pictures" {
                do { try wait { try pictureMetrics()["allAvailableMs"]! >= 0 } }
                catch {
                    report.diagnostics.merge(try pictureMetrics()) { _,v in v }
                    let geometry = try worker.ask("picture-geometry")
                    for (i, value) in geometry.enumerated() { report.diagnostics["renderGeometry\(i)"] = value }
                    throw error
                }
            }
            let result = try worker.ask("render")
            guard result.count == 3 else { throw TestIssue.missingSignal }
            renders += Int(result[0]); if result[1] == (mode == "icons" ? 0 : Double(height)) { heights += 1 }
            if count == 12 { wrappedRows = result[2] }
            try dismiss(s)
        }
        _ = try prepareRenderFixtures()
        for material in ["glass","blurred"] {
            for appearance in ["light","dark"] {
                for mode in ["pictures","icons"] { try render(material, appearance, mode, 128, 3) }
            }
        }
        for height in [64,256] { try render("glass","light","pictures",height,3) }
        try fixtureCount(12)
        _ = try fixture.ask("illustrate")
        try render("glass","light","pictures",128,12)
        try record("pictureRenders", renders == 11 && heights == 11 && wrappedRows > 1,
                   ["renders":Double(renders), "requestedHeightMatched":Double(heights), "wrappedRows":wrappedRows])
    }
}
#endif
