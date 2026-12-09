import Foundation
import CoreFoundation

public enum PanelPlacement: String, CaseIterable, Sendable { case active, cursor, allDisplays }
public enum DisplayScope: String, Sendable {
    case allDisplays, thisDisplay
    public func includes(_ display: UInt32, active: UInt32?) -> Bool {
        self == .allDisplays || display == active
    }
}
public enum PanelMaterial: String, Sendable { case glass, blurred }

public struct Settings: Equatable, Sendable {
    public enum Key: String, CaseIterable, Sendable {
        case shortcut, displayScope, panelPlacement, showPictures, pictureHeight, panelMaterial, panelDelayMilliseconds, keepPanelOpen, hideMenuBarIcon, excludedBundleIDs
    }
    public static let pictureHeights = 64...256
    public static let panelDelays = 0...250
    public static let defaultPictureHeight = 128
    public static let defaultPanelDelay = 80

    public var shortcut = Shortcut.commandTab
    public var displayScope = DisplayScope.allDisplays
    public var panelPlacement = PanelPlacement.active
    public var showPictures = true
    public var pictureHeight = defaultPictureHeight {
        didSet { pictureHeight = Self.pictureHeights.clamp(pictureHeight) }
    }
    public var panelMaterial = PanelMaterial.glass
    public var panelDelayMilliseconds = defaultPanelDelay {
        didSet { panelDelayMilliseconds = Self.panelDelays.clamp(panelDelayMilliseconds) }
    }
    public var keepPanelOpen = false
    public var hideMenuBarIcon = false
    public var excludedBundleIDs: Set<String> = []

    public init() {}

    public init(defaults: UserDefaults) {
        self.init()
        func value(_ key: Key) -> Any? { defaults.object(forKey: key.rawValue) }
        func boolean(_ key: Key) -> Bool? {
            guard let n = value(key) as? NSNumber, CFGetTypeID(n) == CFBooleanGetTypeID() else { return nil }
            return n.boolValue
        }
        func integer(_ key: Key, in range: ClosedRange<Int>, fallback: Int) -> Int {
            guard let n = value(key) as? NSNumber, CFGetTypeID(n) != CFBooleanGetTypeID(), n.doubleValue.isFinite else { return fallback }
            return Int(min(Double(range.upperBound), max(Double(range.lowerBound), n.doubleValue)))
        }
        let stored = value(.shortcut)
        if let legacy = stored as? String, ["commandTab", "optionTab"].contains(legacy) {
            shortcut = legacy == "commandTab" ? .commandTab : .optionTab
            if defaults.volatileDomain(forName: UserDefaults.argumentDomain)[Key.shortcut.rawValue] == nil &&
                !defaults.objectIsForced(forKey: Key.shortcut.rawValue) {
                defaults.set(shortcut.stored, forKey: Key.shortcut.rawValue)
            }
        } else { shortcut = Shortcut(stored: stored) ?? shortcut }
        panelPlacement = (value(.panelPlacement) as? String).flatMap(PanelPlacement.init(rawValue:)) ?? panelPlacement
        displayScope = (value(.displayScope) as? String).flatMap(DisplayScope.init(rawValue:)) ?? displayScope
        showPictures = boolean(.showPictures) ?? showPictures
        pictureHeight = integer(.pictureHeight, in: Self.pictureHeights, fallback: pictureHeight)
        panelMaterial = (value(.panelMaterial) as? String).flatMap(PanelMaterial.init(rawValue:)) ?? panelMaterial
        panelDelayMilliseconds = integer(.panelDelayMilliseconds, in: Self.panelDelays, fallback: panelDelayMilliseconds)
        keepPanelOpen = boolean(.keepPanelOpen) ?? keepPanelOpen
        hideMenuBarIcon = boolean(.hideMenuBarIcon) ?? hideMenuBarIcon
        excludedBundleIDs = Set(value(.excludedBundleIDs) as? [String] ?? [])
    }

    public func save(to defaults: UserDefaults) {
        defaults.set(shortcut.stored, forKey: Key.shortcut.rawValue)
        defaults.set(panelPlacement.rawValue, forKey: Key.panelPlacement.rawValue)
        defaults.set(displayScope.rawValue, forKey: Key.displayScope.rawValue)
        defaults.set(showPictures, forKey: Key.showPictures.rawValue)
        defaults.set(pictureHeight, forKey: Key.pictureHeight.rawValue)
        defaults.set(panelMaterial.rawValue, forKey: Key.panelMaterial.rawValue)
        defaults.set(panelDelayMilliseconds, forKey: Key.panelDelayMilliseconds.rawValue)
        defaults.set(keepPanelOpen, forKey: Key.keepPanelOpen.rawValue)
        defaults.set(hideMenuBarIcon, forKey: Key.hideMenuBarIcon.rawValue)
        defaults.set(excludedBundleIDs.sorted(), forKey: Key.excludedBundleIDs.rawValue)
    }
}

private extension ClosedRange where Bound == Int {
    func clamp(_ value: Int) -> Int { Swift.min(upperBound, Swift.max(lowerBound, value)) }
}
