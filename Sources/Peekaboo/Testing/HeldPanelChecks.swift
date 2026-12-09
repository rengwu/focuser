#if PEEKABOO_TESTING
import AppKit
import Carbon
import PeekabooCore

extension SelfTest {
    func heldPanelChecks() throws {
        for name in ["quickReleaseDefault", "quickReleaseKeepOpen", "heldScreenshot", "heldClick", "heldCapture"] {
            try untested(name, "pending")
        }
        try fixtureCount(2)
        for enabled in [false, true] {
            let name = enabled ? "quickReleaseKeepOpen" : "quickReleaseDefault"
            report.phase = name; try save()
            guard try worker.ask(enabled ? "preferences-keep-open-on" : "preferences-keep-open-off") == [1] else { throw TestIssue.missingSignal }
            try wait { try worker.ask(enabled ? "preferences-keep-open-ready" : "preferences-keep-open-disabled") == [1] }
            try focus(1); try focus(0)
            var latencies: [Double] = [], verified = 0, frames = 0, pictures = 0
            for _ in 0..<50 {
                let previous = focusedID(), sample = try quick()
                if sample.verified && focusedID() == ids.first(where: { $0 != previous }) { verified += 1 }
                if sample.panel >= 0 { frames += 1 }
                pictures += Int(sample.shots + sample.discoveries)
                latencies.append(sample.latency)
            }
            let median = percentile(latencies,50), p95 = percentile(latencies,95)
            try record(name, verified == 50 && frames == 0 && pictures == 0 && median <= 100 && p95 <= 150,
                       ["samples":50, "verified":Double(verified), "frames":Double(frames), "pictureWork":Double(pictures),
                        "p50Ms":median, "p95Ms":p95])
        }

        report.phase = "heldScreenshot"; try save()
        _ = try prepareRenderFixtures()
        guard try worker.ask("render-style glass light icons 128") == [1] else { throw TestIssue.missingSignal }
        let session = try hold()
        try end()
        try wait { let s = try state(); return s.visible && s.active && s.selection == session.selection }
        try verifyHeldCapture()
        try interactiveScreenshot(session)
        // Even if the host has disabled screenshot shortcuts, check both ways to choose.
        try press(.tab)
        try wait { try state().selection != session.selection }
        let target = try state().selection
        try press(.enter)
        let chosen = try completed(session.samples)
        let exact = chosen.verified && focusedID() == target
        let clickSession = try hold()
        try end()
        let point = try worker.ask("point")
        guard point.count == 4 else { throw TestIssue.panelUnavailable }
        try gate.pointer(CGPoint(x: point[0], y: point[1]), click: true, panel: CGWindowID(point[3]))
        pointerMoved = true
        let clicked = try completed(clickSession.samples)
        try record("heldClick", exact && clicked.verified && focusedID() == Int(point[2]),
                   ["returnVerified":exact ? 1 : 0, "clickVerified":clicked.verified ? 1 : 0])
    }

    private func interactiveScreenshot(_ session: SwitchState) throws {
        // Read the selected-area action and reject any conflicting saved binding.
        // This test must never invoke the full-screen capture action.
        let bindings = CFPreferencesCopyAppValue("AppleSymbolicHotKeys" as CFString, "com.apple.symbolichotkeys" as CFString) as? [String: [String: Any]] ?? [:]
        let modifiers = Int(CGEventFlags.maskCommand.union(.maskShift).rawValue)
        func matches(_ entry: [String: Any]) -> Bool {
            guard (entry["enabled"] as? Bool) == true, let value = entry["value"] as? [String: Any],
                  let parameters = value["parameters"] as? [Int], parameters.count == 3 else { return false }
            return parameters[1] == Int(TestKey.four.rawValue) && parameters[2] == modifiers
        }
        var symbols: Unmanaged<CFArray>?
        let read = CopySymbolicHotKeys(&symbols) == noErr
        let enabled = (symbols?.takeRetainedValue() as? [[String: Any]])?.contains {
            $0["kHISymbolicHotKeyCode"] as? Int == Int(TestKey.four.rawValue) &&
            $0["kHISymbolicHotKeyModifiers"] as? Int == cmdKey | shiftKey && $0["kHISymbolicHotKeyEnabled"] as? Bool == true
        } == true
        guard read, enabled, bindings["30"].map(matches) != false, !bindings.contains(where: { $0.key != "30" && matches($0.value) }) else {
            try untested("heldScreenshot", "selectedAreaShortcutUnavailable")
            return
        }
        func controls() -> Set<SurfaceShape> { surfaces("com.apple.screencaptureui") }
        guard controls().isEmpty else { throw TestIssue.unsafeBaseline }
        func toolKey(_ key: TestKey) throws {
            try gate.key(key, down: true, screenshotTool: true)
            try gate.key(key, down: false, screenshotTool: true)
        }
        var survived = 0
        for pickWindow in [false, true] {
            report.phase = pickWindow ? "systemScreenshotWindowPicker" : "systemScreenshotArea"; try save()
            try gate.key(.command, down: true); try gate.key(.shift, down: true)
            try gate.key(.four, down: true); try gate.key(.four, down: false, screenshotTool: true)
            try gate.key(.shift, down: false, screenshotTool: true); try gate.key(.command, down: false, screenshotTool: true)
            func snapshot(_ label: String) throws {
                let shapes = controls()
                report.diagnostics[label + "SurfaceCount"] = Double(shapes.count)
                if let largest = shapes.max(by: { $0.width * $0.height < $1.width * $1.height }) {
                    report.diagnostics[label + "Width"] = Double(largest.width)
                    report.diagnostics[label + "Height"] = Double(largest.height)
                    report.diagnostics[label + "Level"] = Double(largest.layer)
                }
                report.diagnostics[label + "InputPassed"] = try worker.ask("screenshot-interaction").first
                report.diagnostics[label + "FixtureFocused"] = gate.foregroundIsFixture() ? 1 : 0
                try save()
            }
            do {
                try wait(4) { !controls().isEmpty }
                try pause(pickWindow ? 0.25 : 6)
                try snapshot("beforeToolInput")
                if pickWindow { try toolKey(.space); try pause(0.1) }
                let during = try state()
                report.diagnostics["screenshotControlSurfaces"] = Double(controls().count)
                report.diagnostics["workerSawInteractiveChord"] = try worker.ask("screenshot-interaction").first
                report.phase += "-cancel"; try save()
                try toolKey(.escape)
                try pause(0.12)
                try snapshot("afterCancel")
                try wait(6) { controls().isEmpty }
                report.phase += "-resume"; try save()
                try wait { try worker.ask("screenshot-interaction") == [0] }
                let after = try state()
                if during.visible && after.visible && after.active && after.samples == session.samples &&
                   after.selection == session.selection { survived += 1 }
                guard after.active && after.visible else { throw TestIssue.panelUnavailable }
            } catch {
                try? snapshot("atFailure")
                if !gate.interrupted && (!controls().isEmpty || gate.foregroundIsFixture()) { try? toolKey(.escape) }
                throw error
            }
        }
        try record("heldScreenshot", survived == 2, ["canceledNativeOverlays":2, "unchangedSessions":Double(survived), "windowPickerSpace":1])
    }
}
#endif
