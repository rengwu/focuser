#if FOCUSER_TESTING
import AppKit

private func counters() -> rusage_info_v4? {
    var value = rusage_info_v4()
    let rc = withUnsafeMutablePointer(to: &value) { p in
        p.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) { proc_pid_rusage(getpid(), RUSAGE_INFO_V4, $0) }
    }
    return rc == 0 ? value : nil
}

@MainActor func measureIdle(_ id: UUID) {
    DispatchQueue.main.asyncAfter(deadline: .now() + 5) {
        guard let first = counters(), AXIsProcessTrusted(), tapEnabled(getpid()) == true else { NSApp.terminate(nil); return }
        func inputCounters() -> [UInt32] {
            [CGEventType.keyDown,.keyUp,.flagsChanged,.mouseMoved,.leftMouseDown,.rightMouseDown,.scrollWheel].map {
                CGEventSource.counterForEventType(.hidSystemState, eventType: $0)
            }
        }
        let inputBefore = inputCounters()
        let start = now()
        DispatchQueue.main.asyncAfter(deadline: .now() + 300) {
            defer { NSApp.terminate(nil) }
            guard let last = counters() else { return }
            let wallSeconds = elapsed(start) / 1000
            var timebase = mach_timebase_info_data_t()
            mach_timebase_info(&timebase)
            let ticks = last.ri_user_time - first.ri_user_time + last.ri_system_time - first.ri_system_time
            let cpuSeconds = Double(ticks) * Double(timebase.numer) / Double(timebase.denom) / 1e9
            let values: [String: Double] = ["wallSeconds": wallSeconds, "cpuSeconds": cpuSeconds,
                "percentOfOneCore": 100 * cpuSeconds / wallSeconds, "interruptWakeups": Double(last.ri_interrupt_wkups - first.ri_interrupt_wkups),
                "packageIdleWakeups": Double(last.ri_pkg_idle_wkups - first.ri_pkg_idle_wkups),
                "physicalInputCount": Double(zip(inputCounters(), inputBefore).reduce(UInt64(0)) { $0 + UInt64($1.0 &- $1.1) }),
                "startFootprintBytes": Double(first.ri_phys_footprint), "endFootprintBytes": Double(last.ri_phys_footprint)]
            let dir = Bundle.main.bundleURL.deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("local/m2")
            do {
                try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
                try JSONSerialization.data(withJSONObject: values, options: [.prettyPrinted,.sortedKeys])
                    .write(to: dir.appendingPathComponent("idle-\(id.uuidString).json"), options: .atomic)
            } catch { FileHandle.standardError.write(Data("Idle measurement write failed.\n".utf8)) }
        }
    }
}
#endif
