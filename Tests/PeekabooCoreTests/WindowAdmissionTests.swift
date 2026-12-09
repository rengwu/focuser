import CoreGraphics
import Testing
import PeekabooCore

private func validFacts() -> WindowFacts {
    var w = WindowFacts()
    w.ownerPID = 2; w.windowNumber = 17; w.layer = 0
    w.ownerRunning = true; w.ownerHidden = false; w.onScreen = true
    w.bounds = CGRect(x: -300, y: 30, width: 275, height: 400); w.alpha = 1
    w.ownerBundle = .identifier("test.fixture"); w.accessibilityGranted = true
    w.exactAXMatches = 1; w.desktop = .included
    w.role = "AXWindow"; w.subrole = "AXStandardWindow"; w.minimized = false; w.fullscreen = false
    return w
}

private func decision(_ change: (inout WindowFacts) -> Void = { _ in }) -> WindowAdmission {
    var w = validFacts()
    change(&w)
    return w.admission(ownPID: 1, excludedBundleIDs: ["test.skipped"])
}

@Test func standardWindowIsAdmitted() {
    #expect(decision() == .included)
}

private let knownExclusions: [WindowExclusion] = [
    .ownProcess, .otherLayer, .ownerGone, .hiddenOwner, .offScreen, .emptyBounds, .transparent,
    .excludedApp, .accessibilityDenied, .noExactWindow, .ambiguousWindow,
    .desktop(.unknownDisplay), .desktop(.unknownDesktop), .desktop(.nonDesktop),
    .desktop(.unknownMembership), .desktop(.otherDesktop),
    .otherRole, .otherSubrole, .minimized, .fullscreen
]

@Test(arguments: knownExclusions) func knownRejectionIdentifiesReason(_ reason: WindowExclusion) {
    let result = decision { w in
        switch reason {
        case .ownProcess: w.ownerPID = 1
        case .otherLayer: w.layer = -1
        case .ownerGone: w.ownerRunning = false
        case .hiddenOwner: w.ownerHidden = true
        case .offScreen: w.onScreen = false
        case .emptyBounds: w.bounds = .zero
        case .transparent: w.alpha = 0
        case .excludedApp: w.ownerBundle = .identifier("test.skipped")
        case .accessibilityDenied: w.accessibilityGranted = false
        case .noExactWindow: w.exactAXMatches = 0
        case .ambiguousWindow: w.exactAXMatches = 2
        case let .desktop(desktop): w.desktop = desktop
        case .otherRole: w.role = "AXSheet"
        case .otherSubrole: w.subrole = "AXDialog"
        case .minimized: w.minimized = true
        case .fullscreen: w.fullscreen = true
        case .unknown: Issue.record("Unknown facts have their own parameterized test.")
        }
    }
    #expect(result == .excluded(reason))
}

@Test(arguments: WindowFact.allCases) func missingFactIdentified(_ fact: WindowFact) {
    let result = decision { w in
        switch fact {
        case .ownerPID: w.ownerPID = nil
        case .windowNumber: w.windowNumber = nil
        case .layer: w.layer = nil
        case .ownerRunning: w.ownerRunning = nil
        case .ownerHidden: w.ownerHidden = nil
        case .onScreen: w.onScreen = nil
        case .bounds: w.bounds = nil
        case .alpha: w.alpha = nil
        case .bundleIdentifier: w.ownerBundle = .unobserved
        case .accessibilityGranted: w.accessibilityGranted = nil
        case .exactAXMatches: w.exactAXMatches = nil
        case .desktop: w.desktop = nil
        case .role: w.role = nil
        case .subrole: w.subrole = nil
        case .minimized: w.minimized = nil
        case .fullscreen: w.fullscreen = nil
        }
    }
    #expect(result == .excluded(.unknown(fact)))
}

@Test func invalidNumericFactsCannotAdmit() {
    #expect(decision { $0.alpha = .nan } == .excluded(.unknown(.alpha)))
    #expect(decision { $0.windowNumber = 0 } == .excluded(.unknown(.windowNumber)))
    #expect(decision { $0.bounds = .infinite } == .excluded(.unknown(.bounds)))
}

@Test func unreadOwnerBundleRemainsUnknown() {
    #expect(decision { $0.ownerBundle = .unobserved } == .excluded(.unknown(.bundleIdentifier)))
    #expect(decision { $0.ownerBundle = .identifier("") } == .excluded(.unknown(.bundleIdentifier)))
}

@Test func unbundledOwnerContinuesThroughAdmission() {
    #expect(decision { $0.ownerBundle = .unbundled } == .included)
    #expect(decision { $0.ownerBundle = .unbundled; $0.minimized = true } == .excluded(.minimized))
}

@Test func ownOrdinaryWindowRequiresExactRegisteredNumberAndNormalLayer() {
    var facts = validFacts()
    facts.ownerPID = 1
    facts.exactAXMatches = nil
    facts.ownPreferenceWindow = 18
    #expect(facts.admission(ownPID: 1, excludedBundleIDs: []) == .excluded(.ownProcess))
    facts.ownPreferenceWindow = 17
    #expect(facts.admission(ownPID: 1, excludedBundleIDs: []) == .included)
    facts.layer = 9
    #expect(facts.admission(ownPID: 1, excludedBundleIDs: []) == .excluded(.otherLayer))
    facts.layer = 0; facts.minimized = true
    #expect(facts.admission(ownPID: 1, excludedBundleIDs: []) == .excluded(.minimized))
    facts.ownerPID = 2
    #expect(facts.admission(ownPID: 1, excludedBundleIDs: []) == .excluded(.unknown(.exactAXMatches)))
}
