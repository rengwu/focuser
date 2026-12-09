import AppKit
import ScreenCaptureKit
import ServiceManagement

enum PrivacyStep { case accessibility, screenRecording }

@MainActor protocol PreferenceServices {
    var accessibility: Bool { get }
    var recording: Bool { get }
    func request(_ step: PrivacyStep)
    func confirm(windowNumber: Int) async -> Bool
    var login: SMAppService.Status { get }
    func setLogin(_ enabled: Bool) throws
}

@MainActor struct SystemPreferenceServices: PreferenceServices {
    var accessibility: Bool { AXIsProcessTrusted() }
    var recording: Bool { CGPreflightScreenCaptureAccess() }
    func request(_ step: PrivacyStep) {
        let pane: String
        switch step {
        case .accessibility:
            _ = AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary)
            pane = "Privacy_Accessibility"
        case .screenRecording:
            _ = CGRequestScreenCaptureAccess()
            pane = "Privacy_ScreenCapture"
        }
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?" + pane) {
            NSWorkspace.shared.open(url)
        }
    }
    func confirm(windowNumber: Int) async -> Bool {
        guard recording, windowNumber > 0,
              let content = try? await SCShareableContent.excludingDesktopWindows(true, onScreenWindowsOnly: true),
              let window = content.windows.first(where: {
                  $0.windowID == CGWindowID(windowNumber) && $0.owningApplication?.processID == getpid()
              }), !Task.isCancelled, recording else { return false }
        let config = SCScreenshotConfiguration()
        config.width = 32; config.height = 32; config.dynamicRange = .sdr
        config.showsCursor = false; config.includeChildWindows = false; config.ignoreShadows = true; config.fileURL = nil
        let filter = SCContentFilter(desktopIndependentWindow: window)
        let result = try? await SCScreenshotManager.captureScreenshot(contentFilter: filter, configuration: config)
        return result?.sdrImage != nil
    }
    var login: SMAppService.Status { SMAppService.mainApp.status }
    func setLogin(_ enabled: Bool) throws {
        if enabled { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
    }
}

@MainActor final class PermissionSteps {
    enum Recording: Equatable { case needsGrant, needsConfirmation, confirming, retry, allowed }
    let defaults: UserDefaults
    let services: any PreferenceServices
    var changed: (() -> Void)?
    private(set) var recording = Recording.needsGrant
    private(set) var accessibility = false
    private var attempt: Task<Void, Never>?
    private var generation = 0
    private weak var requestingWindow: NSWindow?
    private weak var captureWindow: NSWindow?

    init(_ defaults: UserDefaults, services: any PreferenceServices) {
        self.defaults = defaults
        self.services = services
    }
    func refresh() {
        accessibility = services.accessibility
        if !services.recording {
            if defaults.bool(forKey: "didConfirmWindowCapture") { defaults.removeObject(forKey: "didConfirmWindowCapture") }
            generation += 1; attempt?.cancel(); attempt = nil; captureWindow = nil
            recording = .needsGrant
        } else if defaults.bool(forKey: "didConfirmWindowCapture") {
            recording = .allowed
        } else if recording != .confirming && recording != .retry {
            recording = .needsConfirmation
        }
        changed?()
    }
    func request(_ step: PrivacyStep, in window: NSWindow) {
        guard window.isVisible else { return }
        refresh()
        if step == .accessibility {
            services.request(.accessibility)
            refresh()
            return
        }
        requestingWindow = window
        if recording == .needsGrant { services.request(.screenRecording); refresh() }
        confirm(in: window)
    }
    func becameKey(_ window: NSWindow, setup: Bool = false) {
        refresh()
        if recording == .needsConfirmation && (requestingWindow === window || (setup && requestingWindow == nil)) { confirm(in: window) }
    }
    func closed(_ window: NSWindow) {
        if requestingWindow === window { requestingWindow = nil }
        guard captureWindow === window else { return }
        generation += 1; attempt?.cancel(); attempt = nil; captureWindow = nil
        recording = .needsConfirmation
        refresh()
    }
    private func confirm(in window: NSWindow) {
        guard window.isVisible, services.recording, recording == .needsConfirmation || recording == .retry, attempt == nil else { return }
        let windowNumber = window.windowNumber
        captureWindow = window; requestingWindow = nil
        recording = .confirming; changed?()
        generation += 1
        let token = generation
        attempt = Task { [weak self, services] in
            let success = await services.confirm(windowNumber: windowNumber)
            guard let self, generation == token else { return }
            attempt = nil; captureWindow = nil
            if success && services.recording { defaults.set(true, forKey: "didConfirmWindowCapture") }
            recording = .retry
            refresh()
        }
    }
}
