#if PEEKABOO_TESTING
import AppKit
import PeekabooCore

extension SelfTest {
    func switchingMeasurements() throws {
        report.phase = "quickAndWarm"; try save()
        _ = try worker.ask("pictures-on")
        let before = try pictureMetrics(), reads = try worker.ask("measure-inventory-reads")
        let idleStart = now()
        try pause(5)
        let idleMs = elapsed(idleStart)
        let after = try pictureMetrics(), idleReads = try worker.ask("measure-inventory-reads")[0] - reads[0]
        let captures = after["totalRequests"]! - before["totalRequests"]!
        let discoveries = after["totalDiscoveries"]! - before["totalDiscoveries"]!
        try record("idleWork", idleReads == 0 && captures == 0 && discoveries == 0, [
            "quietMs":idleMs, "inventoryReads":idleReads, "captures":captures, "discoveries":discoveries])
        try memory()
        _ = try worker.ask("pictures-off")
        try performance()
        for windows in [2,10,24,30] {
            report.phase = "firstFrame\(windows)"; try save()
            try startWorker()
            _ = try worker.ask("pictures-off")
            // Launching a fresh AppKit worker can change focus. Re-establish the
            // known fixture only from a participant or the enrolled original window.
            let owner = frontPID()
            let originalIsFront = original.map { owner == $0.key.pid && focusedID() == Int($0.key.id) } == true
            guard owner == fixture.pid || owner == worker.pid || originalIsFront else { throw TestIssue.noFixtureFocus }
            try fixtureCount(windows)
            try wait { gate.foregroundIsFixture() }
            let open = try hold()
            let stages = try worker.ask("frame-stages")
            try dismiss(open)
            let result = try state()
            guard stages.count == 3 else { throw TestIssue.missingSignal }
            try record("firstFrame\(windows)", open.windowCount == windows && result.panel >= 80,
                       ["windows":Double(windows), "afterDelayMs":result.panel - 80,
                        "layoutAndMaterialMs":stages[0], "tilesMs":stages[1], "orderAndDisplayMs":stages[2]])
        }

        try fixtureCount(10)
        guard try fixture.ask("render-display 0") == [1] else { throw TestIssue.fixtureUnavailable }
        try focus(requireAll: true)
        guard try worker.ask("measure-f13") == [1] else { throw TestIssue.missingSignal }
        try wait { try worker.ask("measure-f13-ready") == [1] }
        try placementMeasurements("functionTiming", functionKey: true, displays: [0])
        _ = try worker.ask("live-command")
        try wait { try worker.ask("command-ready") == [1] }

        let screenCount = NSScreen.screens.count
        guard screenCount >= 2, let primary = NSScreen.screens.first, let originalPoint else {
            for name in ["cursorTiming", "mirroredTiming", "mirroredPictures"] { try untested(name, "secondDisplayUnavailable") }
            return
        }
        let other = NSScreen.screens[1].visibleFrame
        try gate.pointer(CGPoint(x: other.midX, y: primary.frame.maxY - other.midY), click: false)
        pointerMoved = true
        try wait { NSScreen.screens[1].frame.contains(NSEvent.mouseLocation) }
        _ = try worker.ask("measure-place-cursor")
        try placementMeasurements("cursorTiming", functionKey: false, displays: [1])
        _ = try worker.ask("measure-place-all")
        try placementMeasurements("mirroredTiming", functionKey: false, displays: Set(0..<screenCount))
        try gate.pointer(originalPoint, click: false)

        report.phase = "mirroredPictures"; try save()
        guard try worker.ask("grants")[1] == 1 else { try untested("mirroredPictures", "screenRecordingMissing"); return }
        _ = try worker.ask("pictures-on")
        try profilePictures("beforeMirroredPictures")
        for count in [10,24,30] {
            try fixtureCount(count)
            try pictureBatch(count, warm: false, displayCount: screenCount, prefix: "mirroredPictures")
            try pictureBatch(count, warm: true, displayCount: screenCount, prefix: "mirroredPictures")
            try pause(2.1)
            try pictureBatch(count, warm: true, displayCount: screenCount, prefix: "mirroredPictures", refresh: true)
        }
        try wait(Switcher.hiddenViewRetention + 3) { try worker.ask("measure-views") == [0] }
        try pause(0.25)
        try profilePictures("afterMirroredPictures")
        for mirrored in [false, true] {
            report.phase = mirrored ? "mirroredMemoryAfter100" : "singleMemoryAfter100"; try save()
            try startWorker()
            if mirrored { _ = try worker.ask("measure-place-all") }
            try fixtureCount(30)
            let display = NSScreen.screens.firstIndex { $0.displayNumber.map { CGDisplayIsBuiltin($0) != 0 } == true } ?? 0
            guard try fixture.ask("render-display \(display)") == [1] else { throw TestIssue.fixtureUnavailable }
            try focus(requireAll: true)
            let profile = mirrored ? "pairedMirrored" : "pairedSingle"
            try profilePictures(profile + "Launch")
            try pictureBatch(30, warm: false, displayCount: mirrored ? screenCount : 1, prefix: profile, profile: profile + "Visible30")
            try pictureMemory(heavyFirst: false, mirrored: mirrored)
        }
    }

    // A Return key-down can commit exact-window focus before its matching
    // key-up. AX may briefly have no focused window during that transition.
    private func measurementKey(_ key: TestKey, down: Bool) throws {
        let started = now()
        while true {
            do { try gate.key(key, down: down); return }
            catch TestIssue.noFixtureFocus {
                guard frontPID() == fixture.pid, elapsed(started) < 500 else {
                    report.diagnostics["measurementFixtureFront"] = frontPID() == fixture.pid ? 1 : 0
                    report.diagnostics["measurementHadExactFocus"] = focusedID() > 0 ? 1 : 0
                    report.diagnostics["measurementKeyCode"] = Double(key.rawValue)
                    report.diagnostics["measurementKeyDown"] = down ? 1 : 0
                    try save()
                    throw TestIssue.noFixtureFocus
                }
                try pause(0.01)
            }
        }
    }
    private func measurementPress(_ key: TestKey) throws {
        try measurementKey(key, down: true)
        try measurementKey(key, down: false)
    }
    private func placementMeasurements(_ name: String, functionKey: Bool, displays: Set<Int>) throws {
        report.phase = name; try save()
        var frames: [Double] = [], moves: [Double] = [], focusTimes: [Double] = [], listings: [Double] = []
        let delay = functionKey ? 0.0 : Double(Settings.defaultPanelDelay)
        // The first reveal creates the native panels. Keep its cost separate from the warm distribution.
        var coldFrame = -1.0
        var drawTimes: [Double] = []
        var verified = 0
        for ordinal in 0...50 {
            let open: SwitchState
            report.diagnostics["measurementOrdinal"] = Double(ordinal)
            if functionKey {
                try measurementPress(.f13)
                try wait { let s = try state(); return s.active && s.visible }
                open = try state()
            } else {
                try measurementKey(trigger, down: true)
                try measurementPress(.tab)
                try wait { let s = try state(); return s.active && s.visible }
                open = try state()
            }
            let shown = Set(try worker.ask("measure-placement").map(Int.init))
            let drawing = try worker.ask("measure-frame-costs").reduce(0, +)
            guard shown == displays, open.windowCount == 10 else {
                report.diagnostics["measurementWindowCount"] = Double(open.windowCount)
                report.diagnostics["measurementPanelCount"] = Double(shown.count)
                for display in shown { report.diagnostics["measurementOnDisplay\(display)"] = 1 }
                try save()
                throw TestIssue.panelUnavailable
            }
            try measurementPress(.tab)
            try wait { try state().selection != open.selection }
            let chosen = try state().selection
            if functionKey { try measurementPress(.enter) } else { try measurementKey(trigger, down: false) }
            let result = try completed(open.samples)
            let timings = try worker.ask("timing")
            guard timings.count == 9, timings[1] >= 0, result.panel >= delay else { throw TestIssue.missingSignal }
            if ordinal == 0 { coldFrame = result.panel - delay; continue }
            frames.append(result.panel - delay); moves.append(timings[1]); listings.append(timings[0])
            drawTimes.append(drawing)
            if result.verified && focusedID() == chosen {
                focusTimes.append(result.latency); verified += 1
            }
        }
        let p95Frame = percentile(frames,95)
        guard let frameIndex = frames.firstIndex(of: p95Frame) else { throw TestIssue.missingSignal }
        try record(name, verified == 50 && frames.count == 50, [
            "samples":Double(frames.count), "visiblePanels":Double(displays.count), "verified":Double(verified),
            "delayMs":delay, "firstSessionAfterDelayMs":coldFrame,
            "frameAfterDelayP50Ms":percentile(frames,50), "frameAfterDelayP95Ms":p95Frame,
            "drawingAtP95FrameMs":drawTimes[frameIndex], "listingAtP95FrameMs":listings[frameIndex],
            "moveP50Ms":percentile(moves,50), "moveP95Ms":percentile(moves,95),
            "chooseToVerifiedP50Ms":percentile(focusTimes,50), "chooseToVerifiedP95Ms":percentile(focusTimes,95),
            "listingP50Ms":percentile(listings,50), "listingP95Ms":percentile(listings,95)])
    }
}
#endif
