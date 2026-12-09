import CoreGraphics
import Testing
import PeekabooCore

private let left = CGRect(x: -160, y: 40, width: 120, height: 70)
private let right = CGRect(x: 100, y: 120, width: 120, height: 70)
private let outside = CGPoint(x: 20, y: 50)

@Test func outsidePressCancelsHeldLatchedAndLoneSessions() throws {
    let lone = try Shortcut.record(ControlKey(code: 105), flags: [])
    for (shortcut, keepOpen) in [(Shortcut.commandTab, false), (.commandTab, true), (lone, false)] {
        var keys = KeySession(shortcut: shortcut, keepPanelOpen: keepOpen)
        var clicks = PanelClicks()
        #expect(keys.key(shortcut.key, down: true, flags: shortcut.modifiers).gesture == .begin(1, .next))
        #expect(!clicks.button(0, down: true, at: outside, session: &keys).consume)
        #expect(!clicks.needsTap && keys.active == 1)
        keys.panelVisible(true, for: 1)
        clicks.show([left, right], for: 1)
        if keepOpen { #expect(keys.flags(held: false) == nil) }
        for rect in [left, right] {
            #expect(!clicks.button(0, down: true, at: CGPoint(x: rect.midX, y: rect.midY), session: &keys).consume)
        }
        let down = clicks.button(4, down: true, at: outside, session: &keys)
        #expect(down.consume && down.gesture == .cancel(1))
        #expect(keys.flags(held: false) == nil)
        clicks.hide(1)
        #expect(clicks.needsTap)
        #expect(!clicks.button(1, down: true, at: outside, session: &keys).consume)
        #expect(!clicks.button(1, down: false, at: outside, session: &keys).consume)
        #expect(clicks.button(4, down: false, at: left.origin, session: &keys).consume)
        #expect(!clicks.needsTap)
    }
}

@Test func screenshotClicksPassAndPairingSurvivesTheNextSession() {
    var keys = KeySession(keepPanelOpen: true)
    var clicks = PanelClicks()
    _ = keys.key(.tab, down: true, flags: .maskCommand)
    clicks.show([right], for: 1)
    keys.panelVisible(true, for: 1)
    _ = keys.key(ControlKey(code: 21), down: true, flags: [.maskCommand, .maskShift])
    #expect(keys.screenshotInProgress(for: 1))
    #expect(!clicks.button(0, down: true, at: outside, session: &keys).consume)
    keys.finishedScreenshot(for: 1)
    #expect(!clicks.button(0, down: false, at: outside, session: &keys).consume)
    #expect(clicks.button(1, down: true, at: outside, session: &keys).gesture == .cancel(1))
    _ = keys.key(.tab, down: true, flags: .maskCommand)
    clicks.show([right], for: 2)
    clicks.hide(1)
    #expect(clicks.button(1, down: false, at: outside, session: &keys).consume)
    #expect(clicks.needsTap && keys.active == 2)
    #expect(clicks.button(0, down: true, at: outside, session: &keys).gesture == .cancel(2))
    #expect(clicks.button(0, down: false, at: outside, session: &keys).consume)
    #expect(!clicks.needsTap)
}
