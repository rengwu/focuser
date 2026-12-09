#if PEEKABOO_TESTING
import AppKit

extension SelfTest {
    func recencyChecks() throws {
        _ = try worker.ask("pictures-off")
        try focus(1)
        try focus(0, requireAll: true)
        report.phase = "listingSamples"
        var samples: [String: Double] = [:]
        for i in 1...5 {
            let open = try hold()
            try dismiss(open)
            let timings = try worker.ask("timing")
            guard open.windowCount == 2, let ms = timings.first, ms > 0 else { throw TestIssue.missingSignal }
            samples["listingMs\(i)"] = ms
        }
        try record("twoWindowListing", true, samples)

        report.phase = "unfocusedNewcomer"
        let a = ids[0], b = ids[1]
        guard try fixture.ask("count 3") == [1], let n = try fixture.ask("ids").last.map(Int.init) else {
            throw TestIssue.fixtureUnavailable
        }
        // Wait only for admission. Asking the fixture to focus would change the ordering under test.
        try wait { WindowInventory.read(onlyOwner: fixture.pid).targets.contains { Int($0.key.id) == n } }
        let aStayedKey = try fixture.ask("active-key") == [Double(a)] && focusedID() == a
        let held = try hold()
        let order = try worker.ask("preferences-order").map(Int.init)
        try dismiss(held)
        let result = try quick()
        try record("unfocusedNewcomer", aStayedKey && order == [a, n, b] && result.verified && focusedID() == n,
                   ["aKeptFocus": aStayedKey ? 1 : 0, "nIndex": Double(order.firstIndex(of: n) ?? -1),
                    "quickFocusedN": focusedID() == n ? 1 : 0])

        report.phase = "focusedNewcomer"
        try focus(0)
        try fixtureCount(2)
        guard try worker.ask("trace-recency") == [1] else { throw TestIssue.missingSignal }
        let start = now()
        let created = try fixture.ask("new-key")
        guard created.count == 2, created[1] == 1 else { throw TestIssue.fixtureUnavailable }
        let m = Int(created[0])
        try pause(0.18)
        try gate.check()
        guard try fixture.ask("active-key") == [Double(m)], try fixture.ask("focus 0") == [1],
              try fixture.ask("active-key") == [Double(a)] else { throw TestIssue.noFixtureFocus }
        let interval = elapsed(start)
        try wait { focusedID() == a && WindowInventory.read(onlyOwner: fixture.pid).targets.count == 3 }
        let next = try hold()
        let after = try worker.ask("preferences-order").map(Int.init)
        try dismiss(next)
        guard let observation = try worker.ask("recency-read \(m)").first else { throw TestIssue.missingSignal }
        try record("focusedNewcomer", observation > 0 && after == [a, m, b],
                   ["creationThroughFocusReturnMs": interval, "quartzOnly": observation == 1 ? 1 : 0,
                    "exactOnInitialRead": observation == 2 ? 1 : 0, "exactOnRetry": observation == 3 ? 1 : 0,
                    "mIndex": Double(after.firstIndex(of: m) ?? -1)])
    }
}
#endif
