import AppKit
import Carbon

@MainActor final class FixtureContent: NSView {
    var clicks = 0
    override func mouseDown(with event: NSEvent) { clicks += 1 }
}

// All IDs are private pipe replies to the owner. Neither side persists them.
@MainActor final class Fixture: NSObject, NSApplicationDelegate, NSWindowDelegate {
    private var windows: [NSWindow] = []
    private var sheet: NSWindow?
    private var fullyEntered = Set<ObjectIdentifier>()
    func windowDidEnterFullScreen(_ notification: Notification) {
        if let window = notification.object as? NSWindow { fullyEntered.insert(ObjectIdentifier(window)) }
    }
    func windowDidExitFullScreen(_ notification: Notification) {
        if let window = notification.object as? NSWindow { fullyEntered.remove(ObjectIdentifier(window)) }
    }
    private var secure = false
    private var received = 0
    private var receivedAt: UInt64 = 0
    private var plainTab = (count: 0, at: UInt64(0))
    private var plainArrow = (count: 0, at: UInt64(0))
    private let tag = ProcessInfo.processInfo.environment["FOCUSER_TEST_TAG"].flatMap(Int64.init)
    private var clicks = 0
    private var recipient = 0
    let accessory = CommandLine.arguments.contains("--accessory")

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSWindow.allowsAutomaticWindowTabbing = false
        _ = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .leftMouseDown]) { event in
            MainActor.assumeIsolated {
                // Record counts, receipt time and fixture recipient only. Never inspect text.
                if event.type == .keyDown {
                    guard let tag = self.tag, event.cgEvent?.getIntegerValueField(.eventSourceUserData) == tag else { return }
                    self.received += 1
                    self.receivedAt = DispatchTime.now().uptimeNanoseconds
                    if event.modifierFlags.intersection([.command,.option,.shift,.control]).isEmpty {
                        if event.keyCode == 48 { self.plainTab = (self.plainTab.count + 1, self.receivedAt) }
                        if event.keyCode == 124 { self.plainArrow = (self.plainArrow.count + 1, self.receivedAt) }
                    }
                    self.recipient = NSApp.keyWindow?.windowNumber ?? 0
                } else { self.clicks += 1 }
            }
            return event
        }
        Thread.detachNewThread {
            while let line = readLine() {
                let parts = line.split(separator: " ").map(String.init)
                DispatchQueue.main.sync {
                    let values = self.command(parts)
                    print(values.map(String.init).joined(separator: " "))
                    fflush(stdout)
                }
            }
            DispatchQueue.main.async { NSApp.terminate(nil) }
        }
    }
    func applicationWillTerminate(_ notification: Notification) {
        if secure { DisableSecureEventInput() }
    }
    private func newWindow() -> NSWindow {
        let frame = NSScreen.screens[0].visibleFrame
        let offset = CGFloat(windows.count % 6) * 20
        let w = NSWindow(contentRect: NSRect(x: frame.minX + 100 + offset, y: frame.midY + offset,
                                              width: 320, height: 170),
                         styleMask: [.titled, .closable, .resizable, .miniaturizable], backing: .buffered, defer: false)
        w.delegate = self
        w.isReleasedWhenClosed = false
        w.isRestorable = false
        w.title = accessory ? "Fixture Settings" : "Fixture"
        let content = FixtureContent(frame: NSRect(x: 0, y: 0, width: 320, height: 170))
        let label = NSTextField(labelWithString: "Disposable window \(windows.count + 1)")
        label.frame.origin = CGPoint(x: 16, y: 16)
        content.addSubview(label)
        w.contentView = content
        w.collectionBehavior.insert(.fullScreenPrimary)
        windows.append(w)
        w.orderFront(nil)
        return w
    }
    private func command(_ parts: [String]) -> [Int] {
        guard let op = parts.first else { return [0] }
        let index = parts.count == 2 ? Int(parts[1]) ?? -1 : -1
        let w = windows.indices.contains(index) ? windows[index] : nil
        switch op {
        case "count":
            guard (1...30).contains(index) else { return [0] }
            while windows.count < index { _ = newWindow() }
        case "ids": return windows.map(\.windowNumber)
        case "audit-ids": return (windows + [sheet].compactMap { $0 }).map(\.windowNumber)
        case "visibility":
            return (windows + [sheet].compactMap { $0 }).flatMap { w in [w.isVisible ? 1 : 0, w.isOnActiveSpace ? 1 : 0, w.isKeyWindow ? 1 : 0] }
        case "focus":
            guard let w else { return [0] }
            NSApp.unhide(nil)
            NSApp.activate(ignoringOtherApps: true)
            w.makeKeyAndOrderFront(nil)
        case "minimize": w?.miniaturize(nil)
        case "restore": w?.deminiaturize(nil)
        case "hide": NSApp.hide(nil)
        case "hidden": return [NSApp.isHidden ? 1 : 0]
        case "minimized": return [w?.isMiniaturized == true ? 1 : 0]
        case "order-out": w?.orderOut(nil)
        case "sheet":
            guard let w else { return [0] }
            let s = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 180, height: 80),
                             styleMask: [.titled], backing: .buffered, defer: false)
            s.isReleasedWhenClosed = false
            sheet = s
            w.beginSheet(s)
            return [s.windowNumber]
        case "unsheet": if let sheet { sheet.sheetParent?.endSheet(sheet); sheet.orderOut(nil); self.sheet = nil }
        case "tab":
            guard windows.count >= 2 else { return [0] }
            windows[0].addTabbedWindow(windows[1], ordered: .above)
            return [windows[0].tabbedWindows?.count ?? 0]
        case "selected-tab":
            guard let selected = windows.first?.tabGroup?.selectedWindow else { return [] }
            return [selected.windowNumber]
        case "detach": if let w, w.tabbedWindows != nil { w.moveTabToNewWindow(nil) }
        case "fullscreen": w?.toggleFullScreen(nil)
        case "settled-fullscreen": return [w.map { fullyEntered.contains(ObjectIdentifier($0)) } == true ? 1 : 0]
        case "is-fullscreen": return [w?.styleMask.contains(.fullScreen) == true ? 1 : 0]
        case "second":
            guard let w, NSScreen.screens.count > 1 else { return [0] }
            let frame = NSScreen.screens[1].visibleFrame
            w.setFrameOrigin(NSPoint(x: frame.midX - 160, y: frame.midY - 80))
        case "secure":
            guard let w else { return [0] }
            let field = NSSecureTextField(frame: NSRect(x: 10, y: 10, width: 160, height: 30))
            w.contentView?.addSubview(field)
            w.makeFirstResponder(field)
            secure = EnableSecureEventInput() == noErr
            return [secure && IsSecureEventInputEnabled() ? 1 : 0]
        case "unsecure":
            w?.makeFirstResponder(nil)
            if secure { DisableSecureEventInput(); secure = false }
        case "close": w?.close()
        case "plain": return [plainTab.count, Int(plainTab.at), plainArrow.count, Int(plainArrow.at)]
        case "events": return [received, Int(receivedAt), recipient, windows.reduce(0) { $0 + (($1.contentView as? FixtureContent)?.clicks ?? 0) }, clicks]
        default: return [0]
        }
        return [1]
    }
}
guard CommandLine.arguments.contains("--owned-fixture"), isatty(STDIN_FILENO) == 0 else { exit(2) }
let application = NSApplication.shared
let delegate = Fixture()
application.setActivationPolicy(delegate.accessory ? .accessory : .regular)
application.delegate = delegate
application.run()
