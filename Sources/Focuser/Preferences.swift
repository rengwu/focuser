import AppKit

@MainActor final class Preferences: NSObject {
    var recordingChanged: ((Bool) -> Void)?
    let steps: PermissionSteps
    let item: NSStatusItem
    private(set) var settings: SettingsWindow?
    private(set) var setup: SetupWindow?
    init(defaults: UserDefaults, services: any PreferenceServices) {
        steps = PermissionSteps(defaults, services: services)
        item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        super.init()
        let image = NSImage(systemSymbolName: "macwindow.on.rectangle", accessibilityDescription: "Focuser")
        image?.isTemplate = true
        item.button?.image = image; item.button?.setAccessibilityLabel("Focuser")
        let menu = NSMenu(title: "Focuser")
        menu.addItem(withTitle: "Settings…", action: #selector(showSettings), keyEquivalent: ",").target = self
        menu.addItem(.separator())
        menu.addItem(withTitle: "Quit Focuser", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q").target = NSApp
        item.menu = menu
        let main = NSMenu()
        let appMenu = NSMenuItem()
        main.addItem(appMenu)
        let applicationMenu = menu.copy() as! NSMenu
        applicationMenu.insertItem(withTitle: "Close", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w", at: 1)
        appMenu.submenu = applicationMenu
        NSApp.mainMenu = main
        steps.changed = { [weak self] in self?.settings?.refresh(); self?.setup?.update() }
    }
    func settingsWindow() -> SettingsWindow {
        if let settings { return settings }
        steps.refresh()
        let result = SettingsWindow(steps, presentationAllowed: true)
        result.shortcut.editingChanged = { [weak self] in self?.recordingChanged?($0) }
        observeClosing(result.window)
        settings = result; return result
    }
    func setupWindow() -> SetupWindow {
        if let setup { return setup }
        steps.refresh()
        let result = SetupWindow(steps: steps, presentationAllowed: true)
        observeClosing(result.window)
        setup = result; return result
    }
    private func observeClosing(_ window: PreferencesNativeWindow) {
        OwnWindows.shared.register(window)
        NotificationCenter.default.addObserver(self, selector: #selector(willClose(_:)), name: NSWindow.willCloseNotification, object: window)
    }
    @objc private func willClose(_ notification: Notification) {
        DispatchQueue.main.async { [weak self] in
            guard let self, NSApp.isActive, settings?.window.isVisible != true, setup?.window.isVisible != true else { return }
            NSApp.hide(nil)
        }
    }
    func firstLaunch() { if !steps.defaults.bool(forKey: "setupCompleted") { setupWindow().window.present() } }
    @objc func showSettings() { steps.refresh(); settingsWindow().window.present() }
}
