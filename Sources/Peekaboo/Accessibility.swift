import AppKit
import PrivateWindowAPI

func axValue(_ element: AXUIElement, _ attribute: String) -> CFTypeRef? {
    var value: CFTypeRef?
    guard AXUIElementCopyAttributeValue(element, attribute as CFString, &value) == .success else { return nil }
    return value
}

func appElement(_ pid: pid_t) -> AXUIElement {
    let app = AXUIElementCreateApplication(pid)
    AXUIElementSetMessagingTimeout(app, 0.08)
    return app
}

func axElement(_ parent: AXUIElement, _ key: String) -> AXUIElement? {
    guard let value = axValue(parent, key), CFGetTypeID(value) == AXUIElementGetTypeID() else { return nil }
    return (value as! AXUIElement)
}

func frontPID() -> pid_t? {
    guard let front = NSWorkspace.shared.frontmostApplication, !front.isTerminated else { return nil }
    return front.processIdentifier
}

func focusedKey(_ pid: pid_t) -> WindowKey? {
    if pid == getpid() { return OwnWindows.shared.focusedKey }
    guard let element = axElement(appElement(pid), kAXFocusedWindowAttribute) else { return nil }
    let id = FSWindowID(element)
    return id == 0 ? nil : WindowKey(pid: pid, id: id)
}

struct ForegroundWindow: Equatable, Sendable {
    let owner: pid_t?
    let window: WindowKey?

    func isCurrent() -> Bool {
        frontPID() == owner && owner.flatMap(focusedKey) == window && frontPID() == owner
    }
}

// AX messaging can wait on another app. Only observer installation on the main
// run loop and delivery to recency belong on the AppKit thread.
private struct ObserverHandle: @unchecked Sendable {
    let value: AXObserver?
}

struct FocusObservation: Sendable {
    let focus: ForegroundWindow
    let sampledAt: UInt64
    let onScreen: [WindowKey]
    let existing: [WindowKey]?
    let isRetry: Bool
}

@MainActor final class FocusTracker {
    var onOwnerChange: ((pid_t?) -> Void)?
    var onFocus: ((FocusObservation) -> Void)?
    private let queue = DispatchQueue(label: "Peekaboo.recency", qos: .userInitiated)
    private var observer: AXObserver?
    private var observedPID: pid_t?
    private var notification: NSObjectProtocol?
    private var generation: UInt64 = 0
    private var focusEvent: UInt64 = 0
    private var reading = false
    private var readAgain = false

    func start() {
        if notification == nil {
            OwnWindows.shared.focusChanged = { [weak self] in self?.sync() }
            notification = NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didActivateApplicationNotification,
                object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.sync() }
            }
        }
        sync()
    }
    private func detach() {
        generation &+= 1
        if let observer { CFRunLoopRemoveSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(observer), .commonModes) }
        observer = nil; observedPID = nil
        reading = false; readAgain = false
    }
    func stop() {
        if let notification { NSWorkspace.shared.notificationCenter.removeObserver(notification) }
        notification = nil
        OwnWindows.shared.focusChanged = nil
        detach()
    }
    private func sync() {
        let front = frontPID()
        if front == observedPID { readFocus(); return }
        onOwnerChange?(front)
        detach()
        guard let front else { return }
        observedPID = front
        if front == getpid() { readFocus(); return }
        let token = generation
        queue.async { [self] in
            var new: AXObserver?
            let callback: AXObserverCallback = { _, _, _, context in
                guard let context else { return }
                let tracker = Unmanaged<FocusTracker>.fromOpaque(context).takeUnretainedValue()
                MainActor.assumeIsolated { tracker.readFocus() }
            }
            let created = AXObserverCreate(front, callback, &new) == .success
            let installed = created && new.map {
                AXObserverAddNotification($0, appElement(front), kAXFocusedWindowChangedNotification as CFString,
                    Unmanaged.passUnretained(self).toOpaque()) == .success
            } == true
            let handle = ObserverHandle(value: installed ? new : nil)
            DispatchQueue.main.async { [self] in
                guard generation == token else { return }
                observer = handle.value
                if let observer { CFRunLoopAddSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(observer), .commonModes) }
                readFocus()
            }
        }
    }
    private func readFocus() {
        focusEvent &+= 1
        sampleFocus(retry: 0, until: now() + 500_000_000)
    }

    private func sampleFocus(retry: Int, until deadline: UInt64) {
        guard let pid = observedPID else { return }
        if reading { readAgain = true; return }
        reading = true
        let token = generation, event = focusEvent
        queue.async { [self] in
            let sampledAt = now()
            let key = focusedKey(pid)
            let existing = retry == 0 ? WindowKey.quartzStack(onScreenOnly: false) : nil
            let onScreen = retry == 0 ? WindowKey.quartzStack(onScreenOnly: true) ?? [] : []
            let sample = FocusObservation(focus: ForegroundWindow(owner: pid, window: key), sampledAt: sampledAt,
                                          onScreen: onScreen, existing: existing, isRetry: retry > 0)
            DispatchQueue.main.async { [self] in
                guard generation == token else { return }
                reading = false
                if readAgain { readAgain = false; readFocus(); return }
                guard frontPID() == pid else { return }
                onFocus?(sample)
                // WindowServer can publish a new window before AX exposes its exact ID.
                // A fresh notification or an owner change invalidates this chain of rereads.
                if key == nil, pid != getpid(), retry < 5, now() < deadline {
                    let nextRead = min(now() + 100_000_000, deadline)
                    DispatchQueue.main.asyncAfter(deadline: .init(uptimeNanoseconds: nextRead)) { [weak self] in
                        guard let self, generation == token, focusEvent == event, frontPID() == pid else { return }
                        sampleFocus(retry: retry + 1, until: deadline)
                    }
                }
            }
        }
    }
}
