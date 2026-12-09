import CoreGraphics
import Testing
import PeekabooCore

@Test func holdForwardReverseAndRelease() {
    var keys = KeySession()
    #expect(keys.key(.tab, down: true, held: true, shift: false, extra: false).gesture == .begin(1, .next))
    #expect(keys.key(.tab, down: false, held: true, shift: false, extra: false).consume)
    #expect(keys.key(.tab, down: true, held: true, shift: true, extra: false).gesture == .move(1, .previous))
    #expect(keys.flags(held: true) == nil)
    #expect(!keys.canReveal(1, began: 0, now: 79_999_999))
    #expect(keys.canReveal(1, began: 0, now: 80_000_000))
    #expect(keys.flags(held: false) == .choose(1))
    #expect(keys.flags(held: false) == nil)
    #expect(keys.key(.tab, down: false, held: false, shift: false, extra: false).consume)
}
@Test func cancelBeforeRevealAndReleasePassThrough() {
    var keys = KeySession()
    _ = keys.key(.tab, down: true, held: true, shift: true, extra: false)
    #expect(keys.key(.escape, down: true, held: true, shift: false, extra: false).gesture == .cancel(1))
    #expect(!keys.canReveal(1, began: 0, now: 100_000_000))
    #expect(keys.flags(held: false) == nil)
    #expect(keys.key(.escape, down: false, held: false, shift: false, extra: false).consume)
    #expect(!keys.key(.escape, down: true, held: true, shift: false, extra: false).consume)
    #expect(!keys.key(.tab, down: true, held: true, shift: false, extra: true).consume)
    #expect(!keys.key(.tab, down: true, held: false, shift: false, extra: false).consume)
}
@Test func quickTapsAlternateExactWindows() {
    var keys = KeySession()
    var history = Recency<Int>()
    var current = 10
    var choices: [Int] = []
    // 10 and 11 represent distinct IDs even when both windows have identical titles and owner.
    for id: UInt64 in [1, 2] {
        let event = keys.key(.tab, down: true, held: true, shift: false, extra: false)
        #expect(event.gesture == .begin(id, .next))
        history.focused(current)
        let order = history.reconcile([10, 11, 20])
        let selected = Selection(order: order, current: current, direction: .next)
        _ = keys.key(.tab, down: false, held: true, shift: false, extra: false)
        #expect(keys.flags(held: false) == .choose(id))
        #expect(!keys.canReveal(id, began: 0, now: 100_000_000))
        current = selected.selected!
        choices.append(current)
    }
    #expect(choices == [11, 10])
}
@Test func discoverBeforeChangingFocus() {
    var history = Recency(onScreen: ["A", "B"])
    history.observe(onScreen: ["N", "A", "B"], focused: "B")
    #expect(history.order == ["B", "A", "N"])
}

@Test func unfocusedNewcomersKeepStackingOrder() {
    var history = Recency<Int>()
    history.observe(onScreen: [5, 6], focused: nil)
    #expect(history.order == [5, 6])
    history.observe(onScreen: [6, 3, 2, 3, 5], focused: nil)
    #expect(history.order == [5, 3, 2, 6])
}

@Test func focusedNewcomerGoesFirst() {
    var history = Recency(onScreen: [1, 2])
    history.observe(onScreen: [3, 1, 2], focused: 3)
    #expect(history.order == [3, 1, 2])
}

@Test func seedAndPreserveOffscreenWindowsUntilClosed() {
    var history = Recency(onScreen: [3, 1], existing: [4, 1, 2, 3])
    #expect(history.order == [3, 1, 4, 2])
    history.focused(1)
    #expect(history.reconcile([2, 3]) == [3, 2])
    history.prune(existing: [1, 2, 3, 4])
    #expect(history.reconcile([4, 1, 2, 3]) == [1, 3, 4, 2])
    history.prune(existing: [1, 2, 3])
    #expect(history.order == [1, 3, 2])
    #expect(history.reconcile([4, 1, 2, 3]) == [1, 4, 3, 2])
}

@Test func listingIncludesUnrankedAdmittedWindowsInStackingOrder() {
    let history = Recency(onScreen: [1, 2, 3])
    #expect(history.listedOrder([5, 3, 4, 1, 5]) == [1, 3, 5, 4])
    #expect(history.order == [1, 2, 3])
}

@Test func wrappedRowsHoverAndIndependentSessions() {
    var keys = KeySession()
    _ = keys.key(.tab, down: true, held: true, shift: false, extra: false)
    #expect(keys.key(.down, down: true, held: true, shift: false, extra: false).gesture == .move(1, .below))
    var list = Selection(order: [1, 2, 3, 4], current: nil, direction: .previous)
    #expect(list.selected == 4)
    list.move(.next)
    #expect(list.selected == 1)
    list.hover(3)
    #expect(list.selected == 3)
    #expect(keys.key(.enter, down: true, held: true, shift: false, extra: false).gesture == .choose(1))
    #expect(keys.flags(held: false) == nil)
    _ = keys.key(.tab, down: true, held: true, shift: false, extra: false)
    keys.end(1)
    #expect(keys.interrupted() == .cancel(2))
    #expect(keys.active == nil)
    #expect(Selection<Int>(order: [], current: nil, direction: .previous).selected == nil)
}
@Test func lateTimerAndRepeatCannotReopenCanceledGesture() {
    var keys = KeySession()
    #expect(keys.key(.tab, down: true, held: true, shift: true, extra: false).gesture == .begin(1, .previous))
    _ = keys.key(.escape, down: true, held: true, shift: false, extra: false)
    #expect(keys.key(.tab, down: true, held: true, shift: false, extra: false, repeatKey: true).gesture == nil)
    _ = keys.key(.tab, down: false, held: false, shift: false, extra: false)
    #expect(keys.key(.tab, down: true, held: true, shift: false, extra: false).gesture == .begin(2, .next))
    #expect(!keys.canReveal(1, began: 0, now: 200_000_000))
    #expect(keys.canReveal(2, began: 100_000_000, now: 200_000_000))
}

@Test func unassignedKeysAreSwallowedForTheWholeSession() {
    var keys = KeySession()
    let q = ControlKey(code: 12)
    #expect(!keys.key(q, down: true, held: true, shift: false, extra: false).consume)
    #expect(!keys.key(q, down: false, held: true, shift: false, extra: false).consume)
    #expect(keys.key(.tab, down: true, held: true, shift: false, extra: false).gesture == .begin(1, .next))
    for down in [true, false] {
        let response = keys.key(q, down: down, held: true, shift: false, extra: false)
        #expect(response.consume)
        #expect(response.gesture == nil)
    }
    #expect(keys.active == 1)
    _ = keys.key(.tab, down: false, held: true, shift: false, extra: false)
    let extraTab = keys.key(.tab, down: true, held: true, shift: false, extra: true)
    #expect(extraTab.consume)
    #expect(extraTab.gesture == nil)
    #expect(keys.flags(held: false) == .choose(1))
    #expect(keys.key(.tab, down: false, held: false, shift: false, extra: false).consume)
    #expect(!keys.key(q, down: true, held: false, shift: false, extra: false).consume)
}

@Test func suppressedKeyUpsFollowTheirOwnPhysicalKeysAfterCancel() {
    var keys = KeySession()
    let q = ControlKey(code: 12), w = ControlKey(code: 13)
    _ = keys.key(.tab, down: true, held: true, shift: false, extra: false)
    for key in [q, w] {
        #expect(keys.key(key, down: true, held: true, shift: false, extra: false).consume)
    }
    #expect(keys.key(.escape, down: true, held: true, shift: false, extra: false).gesture == .cancel(1))
    #expect(keys.key(q, down: true, held: false, shift: false, extra: false, repeatKey: true).consume)
    for key in [q, w] {
        #expect(keys.key(key, down: false, held: false, shift: false, extra: false).consume)
        #expect(!keys.key(key, down: false, held: false, shift: false, extra: false).consume)
    }
}

@Test func secureInputCancelsAtTheBoundaryAndYieldsNewKeys() {
    var keys = KeySession()
    let q = ControlKey(code: 12)
    _ = keys.key(.tab, down: true, held: true, shift: false, extra: false)
    let boundary = keys.key(q, down: true, held: true, shift: false, extra: false, secureInput: true)
    #expect(boundary.consume)
    #expect(boundary.gesture == .cancel(1))
    #expect(keys.key(q, down: false, held: true, shift: false, extra: false, secureInput: true).consume)
    #expect(!keys.key(.tab, down: true, held: true, shift: false, extra: false, secureInput: true).consume)
}

@Test func modifierLatchesOnlyAfterTheVisibleFrame() {
    var keys = KeySession(keepPanelOpen: true)
    #expect(keys.key(.tab, down: true, flags: []).gesture == nil)
    #expect(keys.key(.tab, down: true, flags: .maskCommand).gesture == .begin(1, .next))
    #expect(!keys.canReveal(1, began: 0, now: 79_999_999))
    #expect(keys.flags(held: false) == .choose(1))
    keys.panelVisible(true, for: 1)
    #expect(!keys.canReveal(1, began: 0, now: 80_000_000))

    for id: UInt64 in 2...4 {
        #expect(keys.key(.tab, down: true, flags: .maskCommand).gesture == .begin(id, .next))
        keys.panelVisible(true, for: id)
        #expect(keys.flags(held: false) == nil)
        #expect(keys.key(.tab, down: true, flags: .maskShift).gesture == .move(id, .previous))
        #expect(keys.key(.left, down: true, flags: []).gesture == .move(id, .previous))
        #expect(keys.key(.down, down: true, flags: []).gesture == .move(id, .below))
        #expect(keys.key(.tab, down: true, flags: .maskAlternate).gesture == nil)
        #expect(keys.chooseFromClick(id - 1) == nil)
        switch id {
        case 2: #expect(keys.key(.enter, down: true, flags: []).gesture == .choose(id))
        case 3: #expect(keys.chooseFromClick(id) == .choose(id))
        default: #expect(keys.key(.escape, down: true, flags: []).gesture == .cancel(id))
        }
        #expect(keys.active == nil)
    }
}

@Test func screenshotChordsAndToolControlsKeepBothKeyEdges() {
    for code: Int64 in [20, 21, 23] {
        for clipboard in [false, true] {
            var keys = KeySession(keepPanelOpen: true)
            _ = keys.key(.tab, down: true, flags: .maskCommand)
            keys.panelVisible(true, for: 1)
            _ = keys.flags(held: false)
            let digit = ControlKey(code: code)
            var flags: CGEventFlags = [.maskCommand, .maskShift]
            if clipboard { flags.insert(.maskControl) }
            #expect(keys.key(digit, down: true, flags: flags.union(.maskAlternate)).consume)
            #expect(keys.key(digit, down: false, flags: []).consume)
            let down = keys.key(digit, down: true, flags: flags)
            #expect(!down.consume && down.gesture == (code == 20 ? nil : .interactiveScreenshot(1)))
            #expect(keys.flags(held: false) == nil)
            #expect(!keys.key(digit, down: false, flags: []).consume)
            if code != 20 {
                #expect(keys.chooseFromClick(1) == nil)
                #expect(!keys.key(.space, down: true, flags: []).consume)
                #expect(!keys.key(.space, down: false, flags: []).consume)
                #expect(!keys.key(.escape, down: true, flags: []).consume)
                keys.finishedScreenshot(for: 1)
                #expect(!keys.key(.escape, down: false, flags: []).consume)
            }
            #expect(keys.active == 1)
            #expect(keys.key(.escape, down: true, flags: []).gesture == .cancel(1))
        }
    }
    var normal = KeySession()
    _ = normal.key(.tab, down: true, flags: .maskCommand)
    normal.panelVisible(true, for: 1)
    #expect(normal.key(ControlKey(code: 21), down: true, flags: [.maskCommand, .maskShift]).consume)
    #expect(normal.flags(held: false) == .choose(1))
}
