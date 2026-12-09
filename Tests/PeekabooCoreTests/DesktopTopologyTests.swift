import Testing
import PeekabooCore

@Test func twoLiveDesktopsUseTheirDisplayIdentities() {
    let topology = DesktopTopology([.init("B", currentSpace: 22, currentType: 0),
                                    .init("A", currentSpace: 11, currentType: 0)])
    #expect(topology.admission(on: "a", primary: true, memberships: [11]) == .included)
    #expect(topology.admission(on: "b", primary: false, memberships: [22]) == .included)
    #expect(topology.admission(on: "b", primary: false, memberships: [11]) == .otherDesktop)
}

@Test func mainRecordRepresentsASharedDesktopOrThePrimaryDisplay() {
    let main = ManagedDisplay("Main", currentSpace: 7, currentType: 0)
    #expect(DesktopTopology([main]).admission(on: "secondary", primary: false, memberships: [7]) == .included)
    let split = DesktopTopology([main, .init("secondary", currentSpace: 9, currentType: 0)])
    #expect(split.admission(on: "primary", primary: true, memberships: [7]) == .included)
    #expect(split.admission(on: "secondary", primary: false, memberships: [7]) == .otherDesktop)
}

@Test func uncertainOrFullscreenDesktopsExplainTheirExclusions() {
    let display = ManagedDisplay("A", currentSpace: 7, currentType: 0)
    #expect(DesktopTopology([display]).admission(on: "b", primary: false, memberships: [7]) == .unknownDisplay)
    #expect(DesktopTopology([display, display]).admission(on: "a", primary: true, memberships: [7]) == .unknownDisplay)
    #expect(DesktopTopology([display]).admission(on: "a", primary: true, memberships: []) == .unknownMembership)
    #expect(DesktopTopology([display]).admission(on: "", primary: true, memberships: [7]) == .unknownDisplay)
    let incomplete = ManagedDisplay("A", currentSpace: nil, currentType: 0)
    #expect(DesktopTopology([incomplete]).admission(on: "a", primary: true, memberships: [7]) == .unknownDesktop)
    let fullscreen = ManagedDisplay("A", currentSpace: 8, currentType: 4)
    #expect(DesktopTopology([fullscreen]).admission(on: "a", primary: true, memberships: [8]) == .nonDesktop)
}
