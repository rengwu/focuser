import CoreGraphics

public enum OwnerBundle: Equatable, Sendable {
    case unobserved, unbundled, identifier(String)
}

/// Each field can be filled independently by the window inventory. Nil means unobserved.
public struct WindowFacts: Sendable {
    public var ownerPID: Int32?
    public var windowNumber: UInt32?
    public var layer: Int?
    public var ownerRunning: Bool?
    public var ownerHidden: Bool?
    public var onScreen: Bool?
    public var bounds: CGRect?
    public var alpha: Double?
    public var ownerBundle: OwnerBundle = .unobserved
    public var accessibilityGranted: Bool?
    public var ownPreferenceWindow: UInt32?
    public var exactAXMatches: Int?
    public var desktop: DesktopAdmission?
    public var role: String?
    public var subrole: String?
    public var minimized: Bool?
    public var fullscreen: Bool?

    public init() {}

    public func admission(ownPID: Int32, excludedBundleIDs: Set<String>) -> WindowAdmission {
        guard let ownerPID, ownerPID > 0 else { return .excluded(.unknown(.ownerPID)) }
        guard let windowNumber, windowNumber > 0 else { return .excluded(.unknown(.windowNumber)) }
        if ownerPID == ownPID && ownPreferenceWindow != windowNumber { return .excluded(.ownProcess) }
        guard let layer else { return .excluded(.unknown(.layer)) }
        if layer != 0 { return .excluded(.otherLayer) }
        guard let ownerRunning else { return .excluded(.unknown(.ownerRunning)) }
        if !ownerRunning { return .excluded(.ownerGone) }
        guard let ownerHidden else { return .excluded(.unknown(.ownerHidden)) }
        if ownerHidden { return .excluded(.hiddenOwner) }
        guard let onScreen else { return .excluded(.unknown(.onScreen)) }
        if !onScreen { return .excluded(.offScreen) }
        guard let bounds, !bounds.isNull, !bounds.isInfinite, bounds.origin.x.isFinite, bounds.origin.y.isFinite,
              bounds.size.width.isFinite, bounds.size.height.isFinite else { return .excluded(.unknown(.bounds)) }
        if bounds.size.width <= 0 || bounds.size.height <= 0 { return .excluded(.emptyBounds) }
        guard let alpha, alpha.isFinite else { return .excluded(.unknown(.alpha)) }
        if alpha <= 0 { return .excluded(.transparent) }
        switch ownerBundle {
        case .unobserved: return .excluded(.unknown(.bundleIdentifier))
        case .unbundled: break
        case let .identifier(id):
            guard !id.isEmpty else { return .excluded(.unknown(.bundleIdentifier)) }
            if excludedBundleIDs.contains(id) { return .excluded(.excludedApp) }
        }
        guard let accessibilityGranted else { return .excluded(.unknown(.accessibilityGranted)) }
        if !accessibilityGranted { return .excluded(.accessibilityDenied) }
        if ownerPID != ownPID {
            guard let exactAXMatches, exactAXMatches >= 0 else { return .excluded(.unknown(.exactAXMatches)) }
            if exactAXMatches == 0 { return .excluded(.noExactWindow) }
            if exactAXMatches > 1 { return .excluded(.ambiguousWindow) }
        }
        guard let desktop else { return .excluded(.unknown(.desktop)) }
        if desktop != .included { return .excluded(.desktop(desktop)) }
        guard let role else { return .excluded(.unknown(.role)) }
        if role != "AXWindow" { return .excluded(.otherRole) }
        guard let subrole else { return .excluded(.unknown(.subrole)) }
        if subrole != "AXStandardWindow" { return .excluded(.otherSubrole) }
        guard let minimized else { return .excluded(.unknown(.minimized)) }
        if minimized { return .excluded(.minimized) }
        guard let fullscreen else { return .excluded(.unknown(.fullscreen)) }
        if fullscreen { return .excluded(.fullscreen) }
        return .included
    }
}

public enum WindowFact: String, CaseIterable, Sendable {
    case ownerPID, windowNumber, layer, ownerRunning, ownerHidden, onScreen, bounds, alpha
    case bundleIdentifier, accessibilityGranted, exactAXMatches, desktop, role, subrole, minimized, fullscreen
}

public enum WindowExclusion: Equatable, Sendable {
    case unknown(WindowFact)
    case ownProcess, otherLayer, ownerGone, hiddenOwner, offScreen, emptyBounds, transparent
    case excludedApp, accessibilityDenied, noExactWindow, ambiguousWindow, desktop(DesktopAdmission)
    case otherRole, otherSubrole, minimized, fullscreen
}

public enum WindowAdmission: Equatable, Sendable {
    case included
    case excluded(WindowExclusion)
}
