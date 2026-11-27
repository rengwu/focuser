public struct ControlKey: Hashable, Sendable {
    public let code: Int64
    public init(code: Int64) { self.code = code }

    public static let tab = Self(code: 48), escape = Self(code: 53)
    public static let enter = Self(code: 36), keypadEnter = Self(code: 76)
    public static let left = Self(code: 123), right = Self(code: 124)
    public static let down = Self(code: 125), up = Self(code: 126)
}
public enum Move: Sendable, Equatable { case next, previous, above, below }
public enum Gesture: Equatable, Sendable {
    case begin(UInt64, Move), move(UInt64, Move), choose(UInt64), cancel(UInt64)
}

public struct KeyResponse: Sendable {
    public init(consume: Bool, gesture: Gesture?) { self.consume = consume; self.gesture = gesture }
    public var consume: Bool
    public var gesture: Gesture?
}

public struct KeySession: Sendable {
    public static let revealDelay = UInt64(Settings.defaultPanelDelay) * 1_000_000
    private static let navigation: Set<ControlKey> = [.tab, .left, .right, .up, .down, .enter, .keypadEnter, .escape]
    public private(set) var active: UInt64?
    private var presented: UInt64?
    private var sequence: UInt64 = 0
    private var ownedDowns = Set<ControlKey>()
    public let shortcut: Shortcut
    public init(shortcut: Shortcut = .commandTab) { self.shortcut = shortcut }

    public mutating func key(_ key: ControlKey, down: Bool, held: Bool, shift: Bool, extra: Bool,
                             repeatKey: Bool = false, secureInput: Bool = false) -> KeyResponse {
        let pendingPanel = shortcut.staysOpen && active != nil && presented != active
        if !down {
            let owned = ownedDowns.remove(key) != nil
            return KeyResponse(consume: owned || (active != nil && !pendingPanel), gesture: nil)
        }
        let modifiersSatisfied = shortcut.staysOpen || held
        let direction: Move = shift ? .previous : .next
        let event: Gesture?
        if let id = active {
            if pendingPanel, key != shortcut.key, !Self.navigation.contains(key) {
                if repeatKey && ownedDowns.contains(key) { return KeyResponse(consume: true, gesture: nil) }
                ownedDowns.remove(key)
                return KeyResponse(consume: false, gesture: cancel())
            }
            ownedDowns.insert(key)
            if secureInput { return KeyResponse(consume: true, gesture: cancel()) }
            guard modifiersSatisfied, !extra else { return KeyResponse(consume: true, gesture: nil) }
            switch key {
            case shortcut.key where shortcut.staysOpen && repeatKey: event = nil
            case shortcut.key, .tab: event = .move(id, direction)
            case .left: event = .move(id, .previous)
            case .right: event = .move(id, .next)
            case .up: event = .move(id, .above)
            case .down: event = .move(id, .below)
            case .escape: active = nil; event = .cancel(id)
            case .enter, .keypadEnter: active = nil; event = .choose(id)
            default: event = nil
            }
        } else {
            guard key == shortcut.key, modifiersSatisfied, !extra, !repeatKey, !secureInput else {
                if !repeatKey { ownedDowns.remove(key) }
                return KeyResponse(consume: repeatKey && ownedDowns.contains(key), gesture: nil)
            }
            sequence += 1
            active = sequence
            ownedDowns.insert(key)
            event = .begin(sequence, direction)
        }
        return KeyResponse(consume: true, gesture: event)
    }

    public mutating func flags(held: Bool) -> Gesture? {
        guard !shortcut.staysOpen, !held, let id = active else { return nil }
        active = nil
        return .choose(id)
    }

    public mutating func panelVisible(_ visible: Bool, for id: UInt64) {
        if active == id { presented = visible ? id : nil }
    }

    public mutating func end(_ id: UInt64) {
        if active == id { active = nil }
    }

    public mutating func cancel() -> Gesture? {
        defer { active = nil }
        return active.map(Gesture.cancel)
    }

    public mutating func interrupted() -> Gesture? {
        ownedDowns.removeAll()
        return cancel()
    }

    public func canReveal(_ id: UInt64, began: UInt64, now: UInt64, delay: UInt64 = Self.revealDelay) -> Bool {
        active == id && now >= began && (shortcut.staysOpen || now - began >= delay)
    }
}
