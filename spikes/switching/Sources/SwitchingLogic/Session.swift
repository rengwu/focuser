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
    public var consume: Bool
    public var gesture: Gesture?
}

public struct KeySession: Sendable {
    public static let revealDelay: UInt64 = 80_000_000
    public private(set) var active: UInt64?
    private var sequence: UInt64 = 0
    private var ownedDowns = Set<ControlKey>()
    public init() {}

    public mutating func key(_ key: ControlKey, down: Bool, held: Bool, shift: Bool, extra: Bool,
                             repeatKey: Bool = false, secureInput: Bool = false) -> KeyResponse {
        if !down {
            let owned = ownedDowns.remove(key) != nil
            return KeyResponse(consume: owned || active != nil, gesture: nil)
        }
        let direction: Move = shift ? .previous : .next
        let event: Gesture?
        if let id = active {
            ownedDowns.insert(key)
            if secureInput { return KeyResponse(consume: true, gesture: cancel()) }
            guard held, !extra else { return KeyResponse(consume: true, gesture: nil) }
            switch key {
            case .tab: event = .move(id, direction)
            case .left: event = .move(id, .previous)
            case .right: event = .move(id, .next)
            case .up: event = .move(id, .above)
            case .down: event = .move(id, .below)
            case .escape: active = nil; event = .cancel(id)
            case .enter, .keypadEnter: active = nil; event = .choose(id)
            default: event = nil
            }
        } else {
            guard key == .tab, held, !extra, !repeatKey, !secureInput else {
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
        guard !held, let id = active else { return nil }
        active = nil
        return .choose(id)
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

    public func canReveal(_ id: UInt64, began: UInt64, now: UInt64) -> Bool {
        active == id && now >= began && now - began >= Self.revealDelay
    }
}

public struct Selection<ID: Hashable> {
    public let order: [ID]
    public private(set) var index: Int?

    public init(order: [ID], current: ID?, direction: Move) {
        self.order = order
        guard !order.isEmpty else { return }
        if let current, let start = order.firstIndex(of: current) {
            index = start
            move(direction, columns: 1)
        } else {
            index = direction == .previous ? order.count - 1 : 0
        }
    }

    public var selected: ID? { index.map { order[$0] } }

    public mutating func hover(_ candidate: ID) {
        if let position = order.firstIndex(of: candidate) { index = position }
    }

    public mutating func move(_ direction: Move, columns: Int) {
        guard let index else { return }
        let step: Int = switch direction {
        case .next: 1
        case .previous: -1
        case .above: -max(1, columns)
        case .below: max(1, columns)
        }
        self.index = ((index + step) % order.count + order.count) % order.count
    }
}

public struct Recency<ID: Hashable> {
    private var recent: [ID] = []
    public init() {}
    public mutating func focused(_ window: ID) {
        recent.removeAll { $0 == window }
        recent.insert(window, at: 0)
    }
    public mutating func reconcile(_ stacking: [ID]) -> [ID] {
        let present = Set(stacking)
        recent.removeAll { !present.contains($0) }
        let known = Set(recent)
        recent.append(contentsOf: stacking.filter { !known.contains($0) })
        return recent
    }
}
