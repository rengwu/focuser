import AppKit
import FocuserCore
import ServiceManagement

@MainActor final class SettingsWindow: NSObject, NSToolbarDelegate, NSWindowDelegate {
    enum Tab: String, CaseIterable { case general = "General", appearance = "Appearance", apps = "Apps" }
    let window: PreferencesNativeWindow
    let steps: PermissionSteps
    let apps: ExcludedApps
    private let toolbar = NSToolbar(identifier: "FocuserSettings")
    private(set) var tab = Tab.general
    private var pages: [Tab: [NSView]] = [:]
    let shortcut = NSSegmentedControl(labels: ["⌘Tab","⌥Tab"], trackingMode: .selectOne, target: nil, action: nil)
    let scope = NSSegmentedControl(labels: ["This display","All displays"], trackingMode: .selectOne, target: nil, action: nil)
    let material = NSSegmentedControl(labels: ["Glass","Blurred"], trackingMode: .selectOne, target: nil, action: nil)
    let pictures = NSSwitch(), login = NSSwitch(), menuIcon = NSSwitch()
    let size = NSSlider(), delay = NSSlider()
    private let sizeValue = NSTextField(labelWithString: ""), delayValue = NSTextField(labelWithString: "")
    private var loginRow: PreferencesRow!
    private var loginError: String?
    private lazy var access = PermissionControl(step: .accessibility, target: self, action: #selector(allowAccessibility))
    private lazy var capture = PermissionControl(step: .screenRecording, target: self, action: #selector(allowRecording))

    init(_ steps: PermissionSteps, presentationAllowed: Bool) {
        self.steps = steps; apps = ExcludedApps(steps.defaults)
        window = PreferencesNativeWindow(title: "Focuser Settings", size: NSSize(width: 480, height: 350), presentationAllowed: presentationAllowed)
        super.init()
        window.delegate = self; window.toolbarStyle = .preference
        toolbar.delegate = self; toolbar.displayMode = .iconAndLabel
        toolbar.allowsUserCustomization = false; window.toolbar = toolbar; window.titleVisibility = .hidden
        let shortcutRow = row("Switch windows with", shortcut)
        shortcutRow.describe("⌘Tab replaces the macOS app switcher while Focuser runs.")
        loginRow = row("Launch at login", login)
        let screenRow = PreferencesRow("Screen Recording", control: capture)
        screenRow.describe("Needed for window pictures.")
        pages[.general] = [PreferencesCard([shortcutRow, row("Show windows from",scope)]),
                           PreferencesCard([loginRow, row("Show menu bar icon",menuIcon)]),
                           PreferencesCard([PreferencesRow("Accessibility", control: access), screenRow])]
        pages[.appearance] = [PreferencesCard([row("Show window pictures",pictures),
                                                sliderRow("Picture size",size,Settings.pictureHeights,sizeValue)]),
                              PreferencesCard([row("Panel",material),
                                               sliderRow("Delay before the panel appears",delay,Settings.panelDelays,delayValue)])]
        pages[.apps] = [apps.view]
        select(.general)
    }
    private func row(_ text: String, _ control: NSControl) -> PreferencesRow {
        control.target = self; control.action = #selector(change(_:)); control.setAccessibilityLabel(text)
        return PreferencesRow(text, control: control)
    }
    private func sliderRow(_ text: String, _ slider: NSSlider, _ range: ClosedRange<Int>, _ value: NSTextField) -> PreferencesRow {
        slider.minValue = Double(range.lowerBound); slider.maxValue = Double(range.upperBound); slider.isContinuous = true
        slider.target = self; slider.action = #selector(change(_:)); slider.setAccessibilityLabel(text)
        slider.widthAnchor.constraint(equalToConstant: 92).isActive = true
        value.font = .monospacedDigitSystemFont(ofSize: 12, weight: .regular); value.alignment = .right
        value.widthAnchor.constraint(equalToConstant: 48).isActive = true
        return PreferencesRow(text, control: PreferencesStyle.horizontal([slider,value]))
    }
    func toolbarAllowedItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] { Tab.allCases.map { .init($0.rawValue) } }
    func toolbarDefaultItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] { toolbarAllowedItemIdentifiers(toolbar) }
    func toolbarSelectableItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] { toolbarAllowedItemIdentifiers(toolbar) }
    func toolbar(_ toolbar: NSToolbar, itemForItemIdentifier id: NSToolbarItem.Identifier, willBeInsertedIntoToolbar: Bool) -> NSToolbarItem? {
        guard let tab = Tab(rawValue: id.rawValue) else { return nil }
        let icon = switch tab { case .general: "gearshape"; case .appearance: "rectangle.lefthalf.filled"; case .apps: "square.grid.2x2" }
        let item = NSToolbarItem(itemIdentifier: id)
        item.label = tab.rawValue; item.image = NSImage(systemSymbolName: icon, accessibilityDescription: tab.rawValue)
        item.target = self; item.action = #selector(clickTab(_:)); return item
    }
    @objc private func clickTab(_ sender: NSToolbarItem) { if let selected = Tab(rawValue: sender.itemIdentifier.rawValue) { select(selected) } }
    func select(_ selected: Tab) {
        tab = selected; toolbar.selectedItemIdentifier = .init(tab.rawValue)
        refresh(); window.showPage(pages[selected] ?? [])
    }
    func refresh() {
        let values = Settings(defaults: steps.defaults)
        shortcut.selectedSegment = values.shortcut == .commandTab ? 0 : 1
        scope.selectedSegment = values.displayScope == .thisDisplay ? 0 : 1
        material.selectedSegment = values.panelMaterial == .glass ? 0 : 1
        menuIcon.state = values.hideMenuBarIcon ? .off : .on
        pictures.state = values.showPictures ? .on : .off
        size.integerValue = values.pictureHeight; sizeValue.stringValue = "\(values.pictureHeight) pt"
        delay.integerValue = values.panelDelayMilliseconds; delayValue.stringValue = "\(values.panelDelayMilliseconds) ms"
        let status = steps.services.login
        login.state = status == .requiresApproval ? .mixed : status == .enabled ? .on : .off
        loginRow.describe(loginError ?? (status == .requiresApproval ? "Approve Focuser in Login Items." : ""))
        access.update(steps.accessibility ? .allowed : .needsGrant); capture.update(steps.recording)
        if tab == .apps { apps.refresh() }
        window.fitPage()
    }
    func windowDidBecomeKey(_ notification: Notification) { steps.becameKey(window) }
    func windowWillClose(_ notification: Notification) { steps.closed(window) }
    @objc private func allowAccessibility() { steps.request(.accessibility, in: window) }
    @objc func allowRecording() { steps.request(.screenRecording, in: window) }
    @objc private func change(_ sender: NSControl) {
        let defaults = steps.defaults
        switch sender {
        case shortcut: defaults.set((shortcut.selectedSegment == 0 ? Shortcut.commandTab : .optionTab).rawValue, forKey: Settings.Key.shortcut.rawValue)
        case scope: defaults.set((scope.selectedSegment == 0 ? DisplayScope.thisDisplay : .allDisplays).rawValue, forKey: Settings.Key.displayScope.rawValue)
        case material: defaults.set((material.selectedSegment == 0 ? PanelMaterial.glass : .blurred).rawValue, forKey: Settings.Key.panelMaterial.rawValue)
        case pictures: defaults.set(pictures.state == .on, forKey: Settings.Key.showPictures.rawValue)
        case menuIcon: defaults.set(menuIcon.state == .off, forKey: Settings.Key.hideMenuBarIcon.rawValue)
        case size: defaults.set(Int(size.doubleValue.rounded()), forKey: Settings.Key.pictureHeight.rawValue)
        case delay: defaults.set(Int(delay.doubleValue.rounded()), forKey: Settings.Key.panelDelayMilliseconds.rawValue)
        case login:
            loginError = nil
            do { try steps.services.setLogin(steps.services.login != .enabled && steps.services.login != .requiresApproval) }
            catch { loginError = error.localizedDescription }
        default: return
        }
        refresh()
    }
}
