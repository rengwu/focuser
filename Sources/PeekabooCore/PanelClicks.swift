import CoreGraphics

/// Panel frames and pointer coordinates use the Quartz display coordinate system.
public struct PanelClicks: Sendable {
    private var owner: UInt64?
    private var frames: [CGRect] = []
    private var consumedDowns = Set<Int64>()

    public init() {}
    public var needsTap: Bool { owner != nil || !consumedDowns.isEmpty }

    public mutating func show(_ frames: [CGRect], for id: UInt64) {
        owner = id
        self.frames = frames
    }

    public mutating func hide(_ id: UInt64) {
        guard owner == id else { return }
        owner = nil
        frames.removeAll()
    }

    public mutating func button(_ button: Int64, down: Bool, at point: CGPoint, session: inout KeySession) -> KeyResponse {
        if !down { return KeyResponse(consume: consumedDowns.remove(button) != nil, gesture: nil) }
        // A fresh down supersedes a release that never reached this tap.
        consumedDowns.remove(button)
        guard let id = owner, session.active == id, !session.screenshotInProgress(for: id),
              !frames.contains(where: { $0.contains(point) }) else { return KeyResponse(consume: false, gesture: nil) }
        consumedDowns.insert(button)
        hide(id)
        return KeyResponse(consume: true, gesture: session.cancel())
    }
}
