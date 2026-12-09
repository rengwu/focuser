#if PEEKABOO_TESTING
import AppKit
import PeekabooCore

extension SelfTest {
    func iconPanelChecks() throws {
        try fixtureCount(10)
        guard try fixture.ask("long-titles") == [1],
              try worker.ask("render-style glass light icons 128") == [1] else { throw TestIssue.fixtureUnavailable }

        report.phase = "iconFrames"; try save()
        let delay = Double(Settings.defaultPanelDelay)
        var frames: [Double] = []
        for _ in 0...10 {
            let open = try hold()
            let frame = try worker.ask("picture-frame")
            try dismiss(open)
            guard open.windowCount == 10, frame.count == 1, frame[0] >= delay else { throw TestIssue.panelUnavailable }
            frames.append(frame[0] - delay)
        }
        let cold = frames.removeFirst()
        try record("iconFrames", percentile(frames, 50) <= 16 && percentile(frames, 95) <= 50,
                   ["coldAfterDelayMs": cold, "warmSamples": Double(frames.count),
                    "warmP50Ms": percentile(frames, 50), "warmP95Ms": percentile(frames, 95)])

        func cpuOverTenSeconds() throws -> Double {
            let start = now()
            guard let first = processUsage(worker.pid) else { throw TestIssue.childUnavailable }
            try pause(10)
            guard let last = processUsage(worker.pid) else { throw TestIssue.childUnavailable }
            return idleUsage(first, last, seconds: elapsed(start) / 1000)["percentOfOneCore"]!
        }

        report.phase = "iconMarquee"; try save()
        guard try worker.ask("preferences-keep-open-on") == [1] else { throw TestIssue.missingSignal }
        try wait { try worker.ask("preferences-keep-open-ready") == [1] }
        try focus(requireAll: true)
        let open = try hold()
        try end()
        try wait { try state().visible }
        try pause(1.75)
        let offsets = try worker.ask("marquee-offsets")
        let movingCPU = try cpuOverTenSeconds()
        let metrics = try pictureMetrics()
        try press(.tab)
        try wait { try state().selection != open.selection }
        let restarted = try worker.ask("marquee-offsets")
        try press(.escape)
        _ = try completed(open.samples)
        let hidden = try worker.ask("marquee-offsets")
        let hiddenCPU = try cpuOverTenSeconds()
        let reduced = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        let motionOK = reduced ? offsets.isEmpty && restarted.isEmpty
                               : offsets.count == 1 && offsets[0] > 5 && restarted == [0]
        try record("iconMarquee", motionOK && hidden.isEmpty && hiddenCPU < 1 &&
                   metrics["totalDiscoveries"] == 0 && metrics["totalRequests"] == 0,
                   ["reduceMotion": reduced ? 1 : 0, "visibleOffsetPt": offsets.first ?? 0,
                    "resetOffsetPt": restarted.first ?? 0, "hiddenAnimations": Double(hidden.count),
                    "visibleCPUPercent": movingCPU, "hiddenCPUPercent": hiddenCPU])
    }
}
#endif
