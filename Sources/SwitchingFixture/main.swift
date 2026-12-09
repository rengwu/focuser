import AppKit
import Carbon

@MainActor final class FixtureContent: NSView {
    var clicks = 0
    override func mouseDown(with event: NSEvent) { clicks += 1 }
}

@MainActor private final class FixtureBackdrop: NSView {
    var solidColor: NSColor?
    override var isOpaque: Bool { true }
    override func draw(_ dirtyRect: NSRect) {
        if let solidColor { solidColor.setFill(); bounds.fill(); return }
        let colors: [NSColor] = [.systemTeal,.systemIndigo,.systemPink,.systemOrange,.systemYellow]
        NSGradient(colors: colors)?.draw(in: bounds, angle: 17)
    }
}

// All IDs are private pipe replies to the owner. Neither side persists them.
@MainActor final class Fixture: NSObject, NSApplicationDelegate, NSWindowDelegate {
    private var windows: [NSWindow] = []
    private var renderScreen: NSScreen?
    private var backdrop: NSWindow?
    private var palette: NSPanel?
    private var alert: NSAlert?
    private var alertSession: NSApplication.ModalSession?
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
    private var spacesDown = 0, spacesUp = 0
    private var plainTab = (count: 0, at: UInt64(0))
    private var plainArrow = (count: 0, at: UInt64(0))
    private let tag = ProcessInfo.processInfo.environment["PEEKABOO_TEST_TAG"].flatMap(Int64.init)
    private var openedSettingsPID = 0
    private var clicks = 0, clickUps = 0
    private var recipient = 0
    let accessory = CommandLine.arguments.contains("--accessory")

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSWindow.allowsAutomaticWindowTabbing = false
        _ = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .keyUp, .leftMouseDown, .leftMouseUp]) { event in
            MainActor.assumeIsolated {
                // Record counts, receipt time and fixture recipient only. Never inspect text.
                if event.type == .keyUp {
                    if let tag = self.tag, event.cgEvent?.getIntegerValueField(.eventSourceUserData) == tag,
                       event.keyCode == 49, event.modifierFlags.intersection([.command,.option,.shift,.control]).isEmpty {
                        self.spacesUp += 1
                    }
                } else if event.type == .keyDown {
                    guard let tag = self.tag, event.cgEvent?.getIntegerValueField(.eventSourceUserData) == tag else { return }
                    self.received += 1
                    self.receivedAt = DispatchTime.now().uptimeNanoseconds
                    if event.modifierFlags.intersection([.command,.option,.shift,.control]).isEmpty {
                        if event.keyCode == 49 { self.spacesDown += 1 }
                        if event.keyCode == 48 { self.plainTab = (self.plainTab.count + 1, self.receivedAt) }
                        if event.keyCode == 124 { self.plainArrow = (self.plainArrow.count + 1, self.receivedAt) }
                    }
                    self.recipient = NSApp.keyWindow?.windowNumber ?? 0
                } else if event.type == .leftMouseUp { self.clickUps += 1 }
                else { self.clicks += 1 }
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
        let frame = (renderScreen ?? NSScreen.screens[0]).visibleFrame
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
        case "new-key":
            let window = newWindow()
            window.makeKeyAndOrderFront(nil)
            return [window.windowNumber, window.isKeyWindow ? 1 : 0]
        case "stack-fixtures":
            guard palette == nil, alert == nil, let screen = windows.first?.screen else { return [] }
            let panel = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 260, height: 140),
                                styleMask: [.titled, .utilityWindow, .nonactivatingPanel], backing: .buffered, defer: false)
            panel.title = "Fixture palette"; panel.isFloatingPanel = true
            panel.worksWhenModal = true; panel.hidesOnDeactivate = false
            panel.orderFront(nil); palette = panel
            let dialog = NSAlert(); dialog.messageText = "Fixture alert"; dialog.addButton(withTitle: "Close")
            dialog.layout()
            let window = dialog.window
            window.level = .modalPanel
            let session = NSApp.beginModalSession(for: window)
            _ = NSApp.runModalSession(session)
            alert = dialog; alertSession = session
            // Beginning the modal session can reposition the alert. Place both
            // visible fixture surfaces at the centre used by the real switcher.
            for surface in [panel as NSWindow, window] {
                surface.setFrameOrigin(NSPoint(x: screen.visibleFrame.midX - surface.frame.width / 2,
                                               y: screen.visibleFrame.midY - surface.frame.height / 2))
            }
            return [panel.windowNumber, window.windowNumber]
        case "close-stack-fixtures":
            if let alertSession { NSApp.endModalSession(alertSession) }
            alert?.window.orderOut(nil); palette?.orderOut(nil)
            alertSession = nil; alert = nil; palette = nil
        case "render-display":
            guard NSScreen.screens.indices.contains(index) else { return [0] }
            let screen = NSScreen.screens[index]
            renderScreen = screen
            let frame = screen.visibleFrame
            for (i, window) in windows.enumerated() {
                let offset = CGFloat(i % 6) * 20
                window.setFrameOrigin(NSPoint(x: frame.minX + 100 + offset, y: frame.midY + offset))
            }
        case "backdrop":
            guard parts.count == 4, let top = Int(parts[1]), top > 0, ["gradient","white","black"].contains(parts[2]),
                  let panelLayer = Int(parts[3]), (0...NSWindow.Level.statusBar.rawValue).contains(panelLayer),
                  let screen = windows.first?.screen else { return [] }
            let panel = NSWindow(contentRect: screen.frame, styleMask: [.borderless],
                                backing: .buffered, defer: false)
            panel.hidesOnDeactivate = false; panel.ignoresMouseEvents = true; panel.hasShadow = false
            panel.isOpaque = true; panel.backgroundColor = .systemIndigo
            // An ordinary user window may float above a normal-level backdrop.
            // Place the fixture directly under the actual switcher level.
            panel.level = NSWindow.Level(rawValue: max(NSWindow.Level.normal.rawValue, panelLayer - 1))
            panel.collectionBehavior = [.canJoinAllSpaces,.fullScreenAuxiliary,.ignoresCycle]
            let background = FixtureBackdrop(frame: NSRect(origin: .zero,size: screen.frame.size))
            if parts[2] == "white" { background.solidColor = .white }
            if parts[2] == "black" { background.solidColor = .black }
            panel.contentView = background
            panel.setFrame(screen.frame, display: false)
            panel.order(.below, relativeTo: top); panel.displayIfNeeded()
            backdrop = panel
            return [panel.windowNumber]
        case "hide-backdrop": backdrop?.orderOut(nil); backdrop = nil
        case "row-shapes":
            // Width/height percentages estimated from the ten-window example.
            // Window eleven repeats the first shape.
            let widths = [140, 130, 135, 85, 150, 160, 120, 190, 140, 130, 140]
            guard windows.count <= widths.count else { return [0] }
            for (window, width) in zip(windows, widths) {
                window.setFrame(NSRect(origin: window.frame.origin, size: NSSize(width: width * 2, height: 200)), display: true)
            }
        case "long-titles":
            for (i, window) in windows.enumerated() {
                window.title = "Project notes for the spring planning meeting — session \(i + 1)"
            }
        case "illustrate":
            let names = ["Weekly schedule","Travel notes","Quarterly budget","Meeting notes"]
            let colors: [NSColor] = [.systemBlue,.systemTeal,.systemOrange,.systemPurple]
            for (i, window) in windows.enumerated() {
                window.title = names[i % names.count]
                guard let view = window.contentView else { continue }
                for child in view.subviews { child.removeFromSuperview() }
                view.wantsLayer = true; view.layer?.backgroundColor = NSColor.white.cgColor
                for line in 0..<5 {
                    let bar = NSView(frame: NSRect(x: 18, y: 18 + line * 26, width: 72 + (line * 33 + i * 17) % 175, height: 9))
                    bar.wantsLayer = true; bar.layer?.cornerRadius = 3
                    bar.layer?.backgroundColor = colors[i % colors.count].withAlphaComponent(0.32 + Double(line) * 0.11).cgColor
                    view.addSubview(bar)
                }
            }
        case "resize":
            guard (1...30).contains(index) else { return [0] }
            while windows.count > index { windows.removeLast().close() }
            while windows.count < index { _ = newWindow() }
            for window in windows { window.orderFront(nil) }
        case "ids": return windows.map(\.windowNumber)
        case "active-key": return [NSApp.isActive ? (NSApp.keyWindow?.windowNumber ?? 0) : 0]
        case "audit-ids": return (windows + [sheet].compactMap { $0 }).map(\.windowNumber)
        case "visibility":
            return (windows + [sheet].compactMap { $0 }).flatMap { w in [w.isVisible ? 1 : 0, w.isOnActiveSpace ? 1 : 0, w.isKeyWindow ? 1 : 0] }
        case "open-settings":
            let url = Bundle.main.bundleURL.deletingLastPathComponent().deletingLastPathComponent()
                .appendingPathComponent("local/m4/PeekabooPreferencesFixture.app")
            guard NSApp.isActive, let app = NSRunningApplication(processIdentifier: pid_t(index)),
                  app.bundleIdentifier == "local.peekaboo.preferences-fixture", app.bundleURL?.standardizedFileURL.path == url.standardizedFileURL.path else { return [0] }
            openedSettingsPID = 0
            let config = NSWorkspace.OpenConfiguration()
            config.activates = true; config.createsNewApplicationInstance = false
            NSWorkspace.shared.openApplication(at: url, configuration: config) { opened, _ in
                let pid = opened.map { Int($0.processIdentifier) } ?? -1
                DispatchQueue.main.async { self.openedSettingsPID = pid }
            }
        case "opened-settings": return [openedSettingsPID]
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
        case "plain-space": return [spacesDown, spacesUp]
        case "plain": return [plainTab.count, Int(plainTab.at), plainArrow.count, Int(plainArrow.at)]
        case "events": return [received, Int(receivedAt), recipient, windows.reduce(0) { $0 + (($1.contentView as? FixtureContent)?.clicks ?? 0) }, clicks, clickUps]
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
