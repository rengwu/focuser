#if PEEKABOO_TESTING
import Darwin
import AppKit
import PeekabooCore

func footprint() -> UInt64? {
    var info = task_vm_info_data_t()
    var count = mach_msg_type_number_t(MemoryLayout.size(ofValue: info) / MemoryLayout<integer_t>.size)
    let status = withUnsafeMutablePointer(to: &info) {
        $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
            task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count)
        }
    }
    return status == KERN_SUCCESS ? info.phys_footprint : nil
}

extension SelfTest {
    func displayMemory() throws {
        guard try worker.ask("grants")[1] == 1 else {
            try untested("displayMemory","screenRecordingMissing")
            return
        }
        try fixtureCount(10)
        for display in 0..<min(2, NSScreen.screens.count) {
            if display == 1 {
                for index in 0..<10 {
                    guard try fixture.ask("second \(index)") == [1] else { throw TestIssue.fixtureUnavailable }
                }
                try focus(0, requireAll: true)
                try startWorker()
            }
            let stage = "display\(display)"
            try profilePictures(stage + "Launch")
            _ = try worker.ask("pictures-off")
            let icons = try hold()
            let placement = try worker.ask("panel-display")
            guard placement.count == 4, Int(placement[0]) == display else { throw TestIssue.panelUnavailable }
            try pause(0.12)
            try profilePictures(stage + "IconsVisible")
            let iconsMetrics = try pictureMetrics()
            let iconStats = try worker.ask("icon-stats")
            try dismiss(icons)
            _ = try worker.ask("pictures-on")
            let images = try hold()
            try wait { try pictureMetrics()["allFreshMs"]! >= 0 }
            let metrics = try pictureMetrics()
            let picturePlacement = try worker.ask("panel-display")
            guard picturePlacement.count == 4, picturePlacement.prefix(2) == placement.prefix(2) else { throw TestIssue.panelUnavailable }
            try profilePictures(stage + "PicturesVisible")
            try dismiss(images)
            try pause(1)
            let idle = try worker.ask("footprint")[0]
            try profilePictures(stage + "Idle")
            let expectedIcon = ceil(PanelLayout.largeIconSize * placement[1])
            guard iconStats.count == 3 else { throw TestIssue.missingSignal }
            let correctIcons = iconStats == [10, 1, expectedIcon]
            let pass = iconsMetrics["discoveries"] == 0 && metrics["published"] == 10 && correctIcons &&
                idle > 0 && idle <= 40 * 1048576
            try record(stage + "Memory", pass, ["backingScale": placement[1], "panelWidth": picturePlacement[2],
                       "panelHeight": picturePlacement[3], "iconPanelWidth": placement[2], "iconPanelHeight": placement[3], "cacheBytes": metrics["cacheBytes"]!,
                       "pictureRequests": metrics["requests"]!, "idleBytes": idle,
                       "fixtureIconCount": iconStats[0], "uniqueIcons": iconStats[1], "largestIconPixels": iconStats[2]])
        }
        if NSScreen.screens.count < 2 { try untested("display1Memory","oneDisplay") }
    }
    /// Inspect only the registered switcher child. Keep dirty byte
    /// counts by VM category, never the command header or process identifiers.
    func profilePictures(_ stage: String) throws {
        try gate.check()
        guard worker.process.isRunning else { throw TestIssue.childUnavailable }
        let tool = Process(), pipe = Pipe()
        tool.executableURL = URL(fileURLWithPath: "/usr/bin/footprint")
        tool.arguments = ["-p", String(worker.pid), "-f", "bytes"]
        tool.standardOutput = pipe
        do { try tool.run() } catch {
            try untested("pictureFootprints","footprintUnavailable")
            return
        }
        let output = pipe.fileHandleForReading.readDataToEndOfFile()
        tool.waitUntilExit()
        var categories: [String: Double] = [:]
        for line in String(decoding: output, as: UTF8.self).split(separator: "\n") {
            let fields = line.split(whereSeparator: \.isWhitespace)
            guard fields.count >= 8, fields[1] == "B", fields[3] == "B", fields[5] == "B",
                  let dirty = Double(fields[0]) else { continue }
            categories[fields.dropFirst(7).joined(separator: " ")] = dirty
        }
        guard tool.terminationStatus == 0, categories["TOTAL"] != nil else {
            try untested("pictureFootprints","footprintSummaryUnavailable")
            return
        }
        report.pictureFootprints[stage] = categories
        try save()
    }
}
#endif
