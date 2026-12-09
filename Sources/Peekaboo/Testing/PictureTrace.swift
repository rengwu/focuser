#if PEEKABOO_TESTING
import AppKit

@MainActor final class PictureTrace {
    struct Shot {
        let session: Int
        let tile: Int
    }
    var session = 0
    var keyDown: UInt64 = 0
    var revealed: UInt64 = 0
    private var discovering: UInt64 = 0
    private var dismissed = true
    private var order: [WindowKey] = []
    private var selected: WindowKey?
    private var available = Set<WindowKey>()
    private var flights = 0
    private var publishedAt: [WindowKey: UInt64] = [:]
    private var requestsWithinTwoSeconds = 0
    var discoveries = 0, starts = 0, late = 0, totalStarts = 0, totalDiscoveries = 0
    var peakFlights = 0, maxBytes = 0, hits = 0, fresh = 0
    var discoveryMs = -1.0, selectedMs = -1.0, fiveMs = -1.0, allMs = -1.0
    var selectedFreshMs = -1.0, firstFiveFreshMs = -1.0, allFreshMs = -1.0
    var firstWasSelected = false
    var peakFootprint: UInt64 = 0
    // Only an explicitly requested indicator exercise writes timing events.
    var timeline: FileHandle?
    private func event(_ name: String, at time: UInt64 = now(), shot: Shot? = nil) {
        guard let timeline else { return }
        let line = "\(time) \(shot?.session ?? session) \(name) \(shot?.tile ?? -1)\n"
        _ = try? timeline.seekToEnd()
        try? timeline.write(contentsOf: Data(line.utf8))
    }
    func begin(at time: UInt64) {
        session += 1; keyDown = time; revealed = 0; dismissed = false
        requestsWithinTwoSeconds = 0
        discoveries = 0; starts = 0; peakFlights = 0; maxBytes = 0; hits = 0; fresh = 0
        order = []; available.removeAll(); selected = nil
        discoveryMs = -1; selectedMs = -1; fiveMs = -1; allMs = -1
        selectedFreshMs = -1; firstFiveFreshMs = -1; allFreshMs = -1
        firstWasSelected = false; peakFootprint = 0
        event("keydown", at: time)
    }
    func reveal(order: [WindowKey], selected: WindowKey?, hits keys: [WindowKey]) {
        revealed = now(); self.order = order; self.selected = selected
        let admitted = Set(order)
        publishedAt = publishedAt.filter { admitted.contains($0.key) }
        hits = keys.count; available = Set(keys)
        updateTimes(0)
        event("reveal", at: revealed)
    }
    private func updateTimes(_ ms: Double) {
        if selectedMs < 0, let selected, available.contains(selected) { selectedMs = ms }
        if fiveMs < 0, available.count >= min(5, order.count) { fiveMs = ms }
        if allMs < 0, available.count == order.count { allMs = ms }
    }
    func resetCaptureHistory() { publishedAt.removeAll() }
    func discoveryStart() { discovering = now(); discoveries += 1; totalDiscoveries += 1 }
    func discoveryEnd() { discoveryMs = elapsed(discovering) }
    func started(_ key: WindowKey) -> Shot {
        if let previous = publishedAt[key], elapsed(previous) < 2000 { requestsWithinTwoSeconds += 1 }
        if starts == 0 { firstWasSelected = key == selected }
        starts += 1; totalStarts += 1
        flights += 1; peakFlights = max(peakFlights, flights)
        let shot = Shot(session: session, tile: order.firstIndex(of: key) ?? -1)
        event("capture-start", shot: shot)
        return shot
    }
    func ended(_ shot: Shot?, live: Bool) {
        flights -= 1
        if !live { late += 1 }
        event("capture-end", shot: shot)
    }
    func published(_ key: WindowKey, bytes: Int) {
        publishedAt[key] = now()
        fresh += 1; available.insert(key)
        let ms = elapsed(revealed)
        updateTimes(ms)
        if key == selected { selectedFreshMs = ms }
        if fresh == min(5, order.count) { firstFiveFreshMs = ms }
        if fresh == order.count { allFreshMs = ms }
        maxBytes = max(maxBytes, bytes)
        peakFootprint = max(peakFootprint, footprint() ?? 0)
    }
    func dismiss() {
        if !dismissed { event("dismiss"); dismissed = true }
    }
    func metrics(cacheBytes: Int) -> [Double] {
        [Double(discoveries), discoveryMs, Double(hits), Double(starts), Double(fresh), selectedMs, fiveMs, allMs,
         Double(peakFlights), Double(max(maxBytes, cacheBytes)), Double(peakFootprint), firstWasSelected ? 1 : 0,
         Double(totalStarts), Double(totalDiscoveries), Double(late), Double(flights), Double(cacheBytes), selectedFreshMs, firstFiveFreshMs, allFreshMs,
         Double(requestsWithinTwoSeconds)]
    }
}
#endif
