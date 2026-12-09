import CoreGraphics
import Foundation
import PeekabooCore
import Testing

@Test func recordedShortcutAcceptsExactPrimaryModifiersAndFunctionKeys() throws {
    let space = ControlKey(code: 49)
    let combo = try Shortcut.record(space, flags: [.maskControl, .maskAlternate, .maskAlphaShift])
    #expect(combo.modifiers == [.maskControl, .maskAlternate])
    #expect(!combo.staysOpen && combo.key == space)
    #expect(try Shortcut.record(.tab, flags: .maskCommand) == .commandTab)
    let functions = (0...127).map { ControlKey(code: Int64($0)) }.filter { Shortcut.functionNumber($0) != nil }
    #expect(functions.count == 20)
    for key in functions { #expect(try Shortcut.record(key, flags: .maskSecondaryFn).staysOpen) }
    for key in [ControlKey.enter, .keypadEnter, .escape, .up, .down, .left, .right, ControlKey(code: 55)] {
        #expect(throws: Shortcut.Rejection.self) { try Shortcut.record(key, flags: .maskCommand) }
    }
    #expect(throws: Shortcut.Rejection.missing) { try Shortcut.record(space, flags: []) }
    #expect(throws: Shortcut.Rejection.shift) { try Shortcut.record(space, flags: [.maskShift,.maskControl]) }
    #expect(throws: Shortcut.Rejection.functionModifier) { try Shortcut.record(space, flags: [.maskSecondaryFn,.maskCommand]) }
}

@Test func shortcutMigrationAndInvalidStoredData() throws {
    let suite = "local.peekaboo.test." + UUID().uuidString
    let defaults = try #require(UserDefaults(suiteName: suite))
    defer { defaults.removePersistentDomain(forName: suite) }
    for (raw, expected) in [("commandTab", Shortcut.commandTab), ("optionTab", .optionTab)] {
        defaults.set(raw, forKey: "shortcut")
        #expect(Settings(defaults: defaults).shortcut == expected)
        #expect(defaults.dictionary(forKey: "shortcut") as? [String: Int] == expected.stored)
    }
    for raw: [String: Any] in [["keyCode":48,"modifiers":0],["keyCode":true,"modifiers":1048576],["keyCode":127.5,"modifiers":0],["keyCode":48,"modifiers":-1]] {
        defaults.set(raw, forKey: "shortcut")
        #expect(Settings(defaults: defaults).shortcut == .commandTab)
    }
    var settings = Settings()
    settings.shortcut = try Shortcut.record(ControlKey(code: 49), flags: [.maskAlternate,.maskControl])
    settings.panelPlacement = .allDisplays
    settings.save(to: defaults)
    #expect(Settings(defaults: defaults) == settings)
}

@Test func functionSessionLatchesAndConsumesRepeatWithoutAdvancing() throws {
    let key = ControlKey(code: 105)
    var session = KeySession(shortcut: try Shortcut.record(key, flags: []))
    func press(_ k: ControlKey, shift: Bool = false, repeated: Bool = false) -> KeyResponse {
        session.key(k, down: true, held: false, shift: shift, extra: false, repeatKey: repeated)
    }
    #expect(press(key).gesture == .begin(1,.next))
    #expect(session.canReveal(1, began: 123, now: 123, delay: 250_000_000))
    #expect(session.flags(held: false) == nil)
    let repeated = press(key, repeated: true)
    #expect(repeated.consume && repeated.gesture == nil)
    #expect(session.key(key, down: false, held: true, shift: false, extra: false).consume)
    #expect(press(key, shift: true).gesture == .move(1,.previous))
    #expect(press(.tab).gesture == .move(1,.next))
    #expect(press(.up).gesture == .move(1,.above))
    #expect(press(.enter).gesture == .choose(1))
    #expect(press(key, repeated: true).gesture == nil)
    #expect(press(key).gesture == .begin(2,.next))
    #expect(press(.escape).gesture == .cancel(2))
}
@Test func displayPlacementAndReferenceDisplay() {
    #expect(PanelPlacement.active.panels(available: [10,20], focused: 10, cursor: 20) == [10])
    #expect(PanelPlacement.cursor.panels(available: [10,20], focused: 10, cursor: 20) == [20])
    #expect(PanelPlacement.allDisplays.panels(available: [10,20], focused: 20, cursor: 10) == [20,10])
    #expect(PanelPlacement.allDisplays.panels(available: [10,20], focused: nil, cursor: 20) == [20,10])
    #expect(PanelPlacement.active.panels(available: [10,20], focused: 11, cursor: 22) == [10])
    #expect(PanelPlacement.active.panels(available: [], focused: nil, cursor: nil).isEmpty)
    for placement in PanelPlacement.allCases {
        let reference = placement.panels(available: [10,20], focused: 10, cursor: 20).first
        #expect([10,20].filter { DisplayScope.thisDisplay.includes($0, active: reference) } == (placement == .cursor ? [20] : [10]))
        #expect([10,20].allSatisfy { DisplayScope.allDisplays.includes($0, active: reference) })
    }
}

@Test func pendingFunctionSessionHandsTypingBackUntilPresented() throws {
    let key = ControlKey(code: 105), letter = ControlKey(code: 0)
    var session = KeySession(shortcut: try Shortcut.record(key, flags: []))
    func send(_ key: ControlKey, down: Bool = true) -> KeyResponse {
        session.key(key, down: down, held: false, shift: false, extra: false)
    }
    #expect(send(key).gesture == .begin(1,.next))
    #expect(!send(letter, down: false).consume)
    #expect(send(.tab).gesture == .move(1,.next))
    let typing = send(letter)
    #expect(!typing.consume && typing.gesture == .cancel(1))
    #expect(!send(letter, down: false).consume)
    #expect(send(key, down: false).consume)
    #expect(send(key).gesture == .begin(2,.next))
    session.panelVisible(true, for: 1)
    #expect(send(letter).gesture == .cancel(2))
    #expect(send(key).gesture == .begin(3,.next))
    session.panelVisible(true, for: 3)
    #expect(send(letter).consume && session.active == 3)
    #expect(send(letter, down: false).consume)
    session.panelVisible(false, for: 3)
    #expect(send(letter).gesture == .cancel(3))
}
