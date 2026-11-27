import Foundation
import CoreFoundation

public enum Shortcut: String, Sendable { case commandTab, optionTab }
public enum DisplayScope: String, Sendable { case allDisplays, thisDisplay }
public enum PanelMaterial: String, Sendable { case glass, blurred }

public struct Settings: Equatable, Sendable {
    public enum Key: String, CaseIterable, Sendable {
        case shortcut, displayScope, showPictures, pictureHeight, panelMaterial, panelDelayMilliseconds, hideMenuBarIcon, excludedBundleIDs
    }
    public static let pictureHeights = 64...256
    public static let panelDelays = 0...250
    public static let defaultPictureHeight = 128
    public static let defaultPanelDelay = 80

    public var shortcut = Shortcut.commandTab
    public var displayScope = DisplayScope.allDisplays
    public var showPictures = true
    public var pictureHeight = defaultPictureHeight {
        didSet { pictureHeight = Self.pictureHeights.clamp(pictureHeight) }
    }
    public var panelMaterial = PanelMaterial.glass
    public var panelDelayMilliseconds = defaultPanelDelay {
        didSet { panelDelayMilliseconds = Self.panelDelays.clamp(panelDelayMilliseconds) }
    }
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
        shortcut = (value(.shortcut) as? String).flatMap(Shortcut.init(rawValue:)) ?? shortcut
        displayScope = (value(.displayScope) as? String).flatMap(DisplayScope.init(rawValue:)) ?? displayScope
        showPictures = boolean(.showPictures) ?? showPictures
        pictureHeight = integer(.pictureHeight, in: Self.pictureHeights, fallback: pictureHeight)
        panelMaterial = (value(.panelMaterial) as? String).flatMap(PanelMaterial.init(rawValue:)) ?? panelMaterial
        panelDelayMilliseconds = integer(.panelDelayMilliseconds, in: Self.panelDelays, fallback: panelDelayMilliseconds)
        hideMenuBarIcon = boolean(.hideMenuBarIcon) ?? hideMenuBarIcon
        excludedBundleIDs = Set(value(.excludedBundleIDs) as? [String] ?? [])
    }

    public func save(to defaults: UserDefaults) {
        defaults.set(shortcut.rawValue, forKey: Key.shortcut.rawValue)
        defaults.set(displayScope.rawValue, forKey: Key.displayScope.rawValue)
        defaults.set(showPictures, forKey: Key.showPictures.rawValue)
        defaults.set(pictureHeight, forKey: Key.pictureHeight.rawValue)
        defaults.set(panelMaterial.rawValue, forKey: Key.panelMaterial.rawValue)
        defaults.set(panelDelayMilliseconds, forKey: Key.panelDelayMilliseconds.rawValue)
        defaults.set(hideMenuBarIcon, forKey: Key.hideMenuBarIcon.rawValue)
        defaults.set(excludedBundleIDs.sorted(), forKey: Key.excludedBundleIDs.rawValue)
    }
}

private extension ClosedRange where Bound == Int {
    func clamp(_ value: Int) -> Int { Swift.min(upperBound, Swift.max(lowerBound, value)) }
}
