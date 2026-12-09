import CoreGraphics
import Foundation

public struct Shortcut: Equatable, Sendable {
    public let key: ControlKey
    public let modifiers: CGEventFlags

    public static let primary: CGEventFlags = [.maskCommand, .maskAlternate, .maskControl]
    public static let commandTab = Shortcut(key: .tab, modifiers: .maskCommand)
    public static let optionTab = Shortcut(key: .tab, modifiers: .maskAlternate)
    // Carbon virtual key codes in F1 through F20 order.
    private static let functionKeys: [Int64] = [122,120,99,118,96,97,98,100,101,109,103,111,105,107,113,106,64,79,80,90]
    public static func functionNumber(_ key: ControlKey) -> Int? {
        functionKeys.firstIndex(of: key.code).map { $0 + 1 }
    }
    public var staysOpen: Bool { modifiers.isEmpty }

    public enum Rejection: String, Error {
        case shift = "Shift moves backward. Leave it out of the shortcut."
        case reserved = "Choose a key other than Escape, Return or an arrow."
        case modifier = "Add a key to the modifier."
        case missing = "Hold ⌘, ⌥ or ⌃, or press F1–F20."
        case functionModifier = "Leave Fn out of the shortcut."
    }
    public static func record(_ key: ControlKey, flags: CGEventFlags) throws(Rejection) -> Shortcut {
        if flags.contains(.maskShift) { throw .shift }
        if [.escape, .enter, .keypadEnter, .left, .right, .up, .down].contains(key) { throw .reserved }
        guard (0...127).contains(key.code), !(54...63).contains(key.code) else { throw .modifier }
        let function = functionNumber(key) != nil
        if flags.contains(.maskSecondaryFn) && !function { throw .functionModifier }
        let modifiers = flags.intersection(primary)
        guard function || !modifiers.isEmpty else { throw .missing }
        return Shortcut(key: key, modifiers: modifiers)
    }
    public var stored: [String: Int] {
        ["keyCode": Int(key.code), "modifiers": Int(modifiers.rawValue)]
    }
    init?(stored: Any?) {
        guard let values = stored as? [String: NSNumber],
              let code = values["keyCode"], let mask = values["modifiers"],
              let key = Int64(exactly: code), let raw = UInt64(exactly: mask),
              raw & ~Self.primary.rawValue == 0,
              CFGetTypeID(code) != CFBooleanGetTypeID(), CFGetTypeID(mask) != CFBooleanGetTypeID(),
              let shortcut = try? Self.record(ControlKey(code: key), flags: CGEventFlags(rawValue: raw)) else { return nil }
        self = shortcut
    }
    private init(key: ControlKey, modifiers: CGEventFlags) {
        self.key = key
        self.modifiers = modifiers
    }
}
