import AppKit

/// Inventory and focus observers read the last AppKit notification without waiting for the main run loop.
final class OwnWindows: NSObject, @unchecked Sendable {
    static let shared = OwnWindows()
    struct State: Sendable {
        let title: String
        let minimized: Bool
        let fullscreen: Bool
    }
    private let lock = NSLock()
    private var states: [CGWindowID: State] = [:]
    private var focused: WindowKey?
    @MainActor private var windows = [PreferencesNativeWindow]()
    @MainActor var focusChanged: (() -> Void)?

    func state(_ id: CGWindowID) -> State? { lock.withLock { states[id] } }
    var focusedKey: WindowKey? { lock.withLock { focused } }

    @MainActor func register(_ window: PreferencesNativeWindow) {
        windows.append(window)
        let names: [Notification.Name] = [NSWindow.didBecomeKeyNotification, NSWindow.didResignKeyNotification,
            NSWindow.willCloseNotification, NSWindow.didMiniaturizeNotification, NSWindow.didDeminiaturizeNotification,
            NSWindow.didEnterFullScreenNotification, NSWindow.didExitFullScreenNotification, NSWindow.didChangeOcclusionStateNotification]
        for name in names {
            NotificationCenter.default.addObserver(self, selector: #selector(changed(_:)), name: name, object: window)
        }
    }
    @MainActor @objc private func changed(_ notification: Notification) {
        guard let window = notification.object as? PreferencesNativeWindow, window.windowNumber > 0 else { return }
        let id = CGWindowID(window.windowNumber)
        let visible = notification.name != NSWindow.willCloseNotification && window.isVisible
        let state = visible ? State(title: window.title, minimized: window.isMiniaturized, fullscreen: window.styleMask.contains(.fullScreen)) : nil
        let key = WindowKey(pid: getpid(), id: id)
        let isKey = notification.name == NSWindow.didBecomeKeyNotification || (visible && window.isKeyWindow && notification.name != NSWindow.didResignKeyNotification)
        let focusDidChange = lock.withLock {
            states[id] = state
            let old = focused
            if isKey { focused = key } else if focused == key { focused = nil }
            return focused != old
        }
        if focusDidChange { focusChanged?() }
    }
    @MainActor func focus(_ id: CGWindowID) {
        guard let window = windows.first(where: { $0.isVisible && $0.windowNumber == Int(id) }),
              !window.isMiniaturized, !window.styleMask.contains(.fullScreen) else { return }
        window.present()
    }
}
