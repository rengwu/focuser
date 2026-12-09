#if PEEKABOO_TESTING
import AppKit

extension SelfTest {
    func retentionMeasurements() throws {
        guard try worker.ask("grants")[1] == 1, NSScreen.screens.count > 1 else { throw TestIssue.preflight }
        let builtIn = NSScreen.screens.firstIndex { $0.displayNumber.map { CGDisplayIsBuiltin($0) != 0 } == true } ?? 0
        for mirrored in [false, true] {
            // Match the earlier paired measurement: the worker shows 30
            // captured windows once, then keeps the same ten through session 300.
            try startWorker()
            if mirrored { _ = try worker.ask("measure-place-all") }
            try fixtureCount(30)
            guard try fixture.ask("render-display \(builtIn)") == [1] else { throw TestIssue.fixtureUnavailable }
            try focus(requireAll: true)
            let prefix = mirrored ? "retentionMirrored" : "retentionSingle"
            let panelCount = mirrored ? NSScreen.screens.count : 1
            try pictureBatch(30, warm: false, displayCount: panelCount, prefix: prefix)
            try fixtureCount(10)
            let expected = try fixture.ask("ids")
            for end in [100,200,300] {
                let stage = prefix + String(end)
                report.phase = stage; try save()
                let before = try pictureMetrics()
                for _ in 0..<100 {
                    let open = try hold()
                    guard open.windowCount == 10, try worker.ask("measure-placement").count == panelCount else {
                        throw TestIssue.panelUnavailable
                    }
                    // Let each discovery and any due refresh complete, including
                    // sessions that initially have ten cached pictures.
                    try wait(4) {
                        let m = try pictureMetrics()
                        return m["discoveryMs"]! >= 0 && m["allAvailableMs"]! >= 0 && m["inFlight"] == 0
                    }
                    try dismiss(open)
                }
                let lastDismissal = now()
                try pause(1)
                let retained = try worker.ask("footprint")[0]
                try pause(max(0, Switcher.hiddenViewRetention + 0.25 - elapsed(lastDismissal) / 1000))
                // An inactive app's one-shot timer may be coalesced. Observe
                // the actual release before taking the settled sample.
                let observation = now()
                while try worker.ask("measure-views") != [0] {
                    guard elapsed(observation) < 5_000 else { throw TestIssue.missingSignal }
                    try pause(0.1)
                }
                let idle = try worker.ask("footprint")[0], seconds = elapsed(lastDismissal) / 1000
                let after = try pictureMetrics()
                let requests = after["totalRequests"]! - before["totalRequests"]!
                let discoveries = after["totalDiscoveries"]! - before["totalDiscoveries"]!
                let same = try fixture.ask("ids") == expected
                try record(stage, same && discoveries == 100 && requests >= 10 && idle > 0, [
                    "sessions":Double(end), "sameFixtureWindows":same ? 1 : 0, "visiblePanels":Double(panelCount),
                    "discoveriesInBatch":discoveries, "requestsInBatch":requests, "afterOneSecondBytes":retained,
                    "idleAfterBytes":idle, "idleSeconds":seconds, "cacheBytes":after["cacheBytes"]!])
                try profilePictures(stage)
            }
            try checkRetainedAllocations(prefix)
        }
    }
    private func checkRetainedAllocations(_ prefix: String) throws {
        try gate.check()
        guard worker.process.isRunning, binaryPath(worker.pid) == executable.path else { throw TestIssue.childUnavailable }
        let process = Process(), pipe = Pipe()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/leaks")
        process.arguments = ["--noContent", String(worker.pid)]
        process.standardOutput = pipe; process.standardError = pipe
        try process.run()
        let output = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        try gate.check()
        // Raw diagnostic output remains in ignored local storage. The shared
        // receipt contains only the allocation count, size and tool status.
        let run = reportURL.deletingPathExtension().lastPathComponent
        let file = reportURL.deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("m7/\(run)-\(prefix)-leaks.txt")
        try output.write(to: file, options: .atomic)
        let text = String(decoding: output, as: UTF8.self)
        let pattern = try NSRegularExpression(pattern: #"([0-9]+) leaks? for ([0-9,]+) total leaked bytes"#)
        let source = text as NSString
        guard let match = pattern.firstMatch(in: text, range: NSRange(location: 0, length: source.length)),
              let count = Double(source.substring(with: match.range(at: 1))),
              let bytes = Double(source.substring(with: match.range(at: 2)).replacingOccurrences(of: ",", with: "")) else {
            try untested(prefix + "Leaks", "leaksSummaryUnavailable"); return
        }
        try record(prefix + "Leaks", count == 0 && process.terminationStatus == 0, [
            "leakedAllocations":count, "leakedBytes":bytes, "toolStatus":Double(process.terminationStatus)])
    }

}
#endif
