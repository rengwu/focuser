import Testing
import SwitchingLogic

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
@Test func dockActivationAndClosedWindows() {
    var history = Recency<Int>()
    _ = history.reconcile([1, 2, 3])
    history.focused(3)
    history.focused(1)
    #expect(history.reconcile([1, 2, 3]) == [1, 3, 2])
    #expect(history.reconcile([2, 1, 4]) == [1, 2, 4])
}
@Test func wrappedRowsHoverAndIndependentSessions() {
    var keys = KeySession()
    _ = keys.key(.tab, down: true, held: true, shift: false, extra: false)
    #expect(keys.key(.down, down: true, held: true, shift: false, extra: false).gesture == .move(1, .below))
    var list = Selection(order: [1, 2, 3, 4], current: nil, direction: .previous)
    #expect(list.selected == 4)
    list.move(.below, columns: 2)
    #expect(list.selected == 2)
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
