/// Current desktops reported by WindowServer. AppKit's separate-Spaces preference
/// can disagree with the live session and does not participate in this decision.
public struct ManagedDisplay: Sendable {
    public let identifier: String
    public let currentSpace: UInt64?
    public let currentType: Int?

    public init(_ identifier: String, currentSpace: UInt64?, currentType: Int?) {
        self.identifier = identifier.lowercased()
        self.currentSpace = currentSpace
        self.currentType = currentType
    }
}

public enum DesktopAdmission: String, Sendable {
    case included = "Included"
    case unknownDisplay = "No unique current Space record for display"
    case unknownDesktop = "Current Space identity or type unavailable"
    case nonDesktop = "Current Space is not a regular desktop"
    case unknownMembership = "Window Space membership unavailable"
    case otherDesktop = "Window belongs to another desktop"
}

public struct DesktopTopology: Sendable {
    public let displays: [ManagedDisplay]

    public init(_ displays: [ManagedDisplay]) { self.displays = displays }

    public func admission(on identifier: String, primary: Bool, memberships: [UInt64]?) -> DesktopAdmission {
        guard !identifier.isEmpty else { return .unknownDisplay }
        let id = identifier.lowercased()
        let matches = displays.filter {
            $0.identifier == id || ($0.identifier == "main" && (displays.count == 1 || primary))
        }
        guard matches.count == 1, let display = matches.first else { return .unknownDisplay }
        guard let current = display.currentSpace, let type = display.currentType else { return .unknownDesktop }
        guard type == 0 else { return .nonDesktop }
        guard let memberships, !memberships.isEmpty else { return .unknownMembership }
        return memberships.contains(current) ? .included : .otherDesktop
    }
}

/// The first display provides the reference layout for keyboard navigation and display filtering.
public extension PanelPlacement {
    func panels(available: [UInt32], focused: UInt32?, cursor: UInt32?) -> [UInt32] {
        guard let first = available.first else { return [] }
        let pointer = cursor.flatMap { available.contains($0) ? $0 : nil } ?? first
        let active = focused.flatMap { available.contains($0) ? $0 : nil } ?? pointer
        switch self {
        case .active: return [active]
        case .cursor: return [pointer]
        case .allDisplays: return [active] + available.filter { $0 != active }
        }
    }
}
