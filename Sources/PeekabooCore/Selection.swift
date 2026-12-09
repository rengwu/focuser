import CoreGraphics

public struct Selection<ID: Hashable> {
    public let order: [ID]
    public private(set) var index: Int?

    public init(order: [ID], current: ID?, direction: Move) {
        self.order = order
        guard !order.isEmpty else { return }
        if let current, let start = order.firstIndex(of: current) {
            index = start
            move(direction)
        } else {
            index = direction == .previous ? order.count - 1 : 0
        }
    }

    public var selected: ID? { index.map { order[$0] } }

    public mutating func hover(_ candidate: ID) {
        if let position = order.firstIndex(of: candidate) { index = position }
    }

    /// Layout tiles and window IDs share the same frozen session order.
    public mutating func move(_ direction: Move, layout: PanelLayout? = nil) {
        guard let index else { return }
        switch direction {
        case .next: self.index = (index + 1) % order.count
        case .previous: self.index = (index + order.count - 1) % order.count
        case .above, .below:
            guard let layout, layout.tiles.count == order.count else { return }
            let current = layout.tiles[index]
            let row = current.row + (direction == .above ? -1 : 1)
            var nearest = index
            var distance = Double.infinity
            for (i, tile) in layout.tiles.enumerated() where tile.row == row {
                let delta = abs(tile.frame.midX - current.frame.midX)
                if delta < distance { nearest = i; distance = delta }
            }
            self.index = nearest
        }
    }
}

public struct Recency<ID: Hashable> {
    public private(set) var order: [ID]

    public init(onScreen: [ID] = [], existing: [ID] = []) {
        var known = Set<ID>()
        order = (onScreen + existing).filter { known.insert($0).inserted }
    }

    public mutating func focused(_ window: ID) {
        guard order.first != window else { return }
        order.removeAll { $0 == window }
        order.insert(window, at: 0)
    }

    /// Discover against the previous front, then apply the focus that triggered the read.
    public mutating func observe(onScreen: [ID], focused window: ID?) {
        var known = Set(order)
        let newcomers = onScreen.filter { known.insert($0).inserted }
        order.insert(contentsOf: newcomers, at: order.isEmpty ? 0 : 1)
        if let window { focused(window) }
    }

    public mutating func prune(existing: Set<ID>) {
        order.removeAll { !existing.contains($0) }
    }

    /// Admitted windows missing from the history follow the ranked windows in stacking order.
    public func listedOrder(_ admitted: [ID]) -> [ID] {
        var remaining = Set(admitted)
        var listed = order.filter { remaining.remove($0) != nil }
        if !remaining.isEmpty {
            listed.append(contentsOf: admitted.filter { remaining.remove($0) != nil })
        }
        return listed
    }

    public mutating func reconcile(_ stacking: [ID]) -> [ID] {
        observe(onScreen: stacking, focused: nil)
        return order.filter(Set(stacking).contains)
    }
}
