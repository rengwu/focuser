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
    private var recent: [ID] = []
    public init() {}
    public mutating func focused(_ window: ID) {
        recent.removeAll { $0 == window }
        recent.insert(window, at: 0)
    }
    public mutating func reconcile(_ stacking: [ID]) -> [ID] {
        let present = Set(stacking)
        recent.removeAll { !present.contains($0) }
        var known = Set(recent)
        recent.append(contentsOf: stacking.filter { known.insert($0).inserted })
        return recent
    }
}
