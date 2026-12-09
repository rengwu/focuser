#if PEEKABOO_TESTING
import CoreGraphics
import Foundation

struct ReleaseAudit {
    var repaired = Set<TestKey>()
    var remaining = Set<TestKey>()
    var numbers: [String: Double] {
        ["repairCount": Double(repaired.count), "remainingCount": Double(remaining.count)]
    }
}

extension TestKey {
    private var opposite: CGKeyCode? {
        switch self {
        case .command: 54
        case .option: 61
        case .shift: 60
        default: nil
        }
    }
    var oppositeIsDown: Bool {
        opposite.map { CGEventSource.keyState(.hidSystemState, key: $0) } == true
    }
    var isDown: Bool {
        if CGEventSource.keyState(.hidSystemState, key: rawValue) { return true }
        // The shared modifier flag alone may belong to the user's other side.
        guard !flag.isEmpty, !oppositeIsDown else { return false }
        return CGEventSource.flagsState(.hidSystemState).contains(flag)
    }
}

/// Keyboard state is asynchronous. A flagsChanged release alone can clear the
/// session flag while leaving the virtual key held at the HID source.
func postRelease(_ keys: Set<TestKey>, tag: Int64) {
    var flags = CGEventSource.flagsState(.hidSystemState)
    for key in keys.sorted(by: { $0.rawValue < $1.rawValue }) {
        if !key.oppositeIsDown { flags.subtract(key.flag) }
        for type in key.flag.isEmpty ? [.keyUp] : [CGEventType.flagsChanged, .keyUp] {
            guard let event = CGEvent(keyboardEventSource: CGEventSource(stateID: .privateState), virtualKey: key.rawValue, keyDown: false) else { continue }
            event.type = type
            event.flags = flags
            event.setIntegerValueField(.eventSourceUserData, value: tag)
            event.post(tap: .cghidEventTap)
        }
    }
}

/// Run off the event-tap callback so WindowServer can deliver the releases.
/// The audit requires a stable clean interval after the last queued event.
func auditRelease(tag: Int64, candidates: () -> Set<TestKey>) -> ReleaseAudit {
    var audit = ReleaseAudit()
    let start = now()
    var cleanSince = now(), nextRepairMs = 45.0
    repeat {
        let stuck = candidates().filter(\.isDown)
        if stuck.isEmpty {
            if elapsed(cleanSince) >= 60 { return audit }
        } else {
            cleanSince = now()
            if elapsed(start) >= nextRepairMs {
                audit.repaired.formUnion(stuck)
                postRelease(stuck, tag: tag)
                nextRepairMs = elapsed(start) + 65
            }
        }
        Thread.sleep(forTimeInterval: 0.005)
    } while elapsed(start) < 1500
    audit.remaining = candidates().filter(\.isDown)
    return audit
}
#endif
