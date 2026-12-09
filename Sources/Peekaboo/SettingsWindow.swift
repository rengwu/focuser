import AppKit
import PeekabooCore
import ServiceManagement

@MainActor final class SettingsWindow: NSObject, NSToolbarDelegate, NSWindowDelegate {
    enum Tab: String, CaseIterable { case general = "General", appearance = "Appearance", apps = "Apps", permissions = "Permissions" }
    let window: PreferencesNativeWindow
    let steps: PermissionSteps
    let apps: ExcludedApps
    private let toolbar = NSToolbar(identifier: "PeekabooSettings")
    private(set) var tab = Tab.general
    private var pages: [Tab: [NSView]] = [:]
    let shortcut = ShortcutRecorder()
    let scope = NSSegmentedControl(labels: ["Active display only","All displays"], trackingMode: .selectOne, target: nil, action: nil)
    let placement = NSPopUpButton()
    let material = NSSegmentedControl(labels: ["Glass","Blurred"], trackingMode: .selectOne, target: nil, action: nil)
    let keepPanelOpen = NSSwitch(), pictures = NSSwitch(), login = NSSwitch(), menuIcon = NSSwitch()
    let size = NSSlider(), delay = NSSlider()
    private let sizeValue = NSTextField(labelWithString: ""), delayValue = NSTextField(labelWithString: "")
    private var loginRow: PreferencesRow!
    private var loginError: String?
    private lazy var access = PermissionControl(step: .accessibility, target: self, action: #selector(allowAccessibility))
    private lazy var capture = PermissionControl(step: .screenRecording, target: self, action: #selector(allowRecording))

    init(_ steps: PermissionSteps, presentationAllowed: Bool) {
        self.steps = steps; apps = ExcludedApps(steps.defaults)
        window = PreferencesNativeWindow(title: "Peekaboo Settings", size: NSSize(width: 480, height: 350), presentationAllowed: presentationAllowed)
        super.init()
        window.delegate = self; window.toolbarStyle = .preference
        toolbar.delegate = self; toolbar.displayMode = .iconAndLabel
        toolbar.allowsUserCustomization = false; window.toolbar = toolbar; window.titleVisibility = .hidden
        let shortcutRow = PreferencesRow("Switch windows with", control: shortcut)
        shortcut.detailChanged = { [weak self, weak shortcutRow] in
            guard let self else { return }
            shortcutRow?.describe(shortcut.detail)
            window.fitPage()
        }
        shortcut.saved = { [weak self] value in self?.steps.defaults.set(value.stored, forKey: Settings.Key.shortcut.rawValue) }
        placement.addItems(withTitles: ["Active display", "Display with the cursor", "All displays"])
        loginRow = row("Launch at login", login)
        let screenRow = PreferencesRow("Screen Recording", control: capture)
        screenRow.describe("Needed for window pictures.")
        pages[.general] = [PreferencesCard([shortcutRow, row("Show windows from",scope), row("Show switcher panel on",placement)]),
                           PreferencesCard([loginRow, row("Show menu bar icon",menuIcon)])]
        pages[.permissions] = [PreferencesCard([PreferencesRow("Accessibility", control: access), screenRow])]
        let keepOpenRow = row("Keep panel open until a window is chosen", keepPanelOpen)
        keepOpenRow.describe("Useful for taking screenshots of the panel.")
        pages[.appearance] = [PreferencesCard([row("Show window pictures",pictures),
                                                sliderRow("Picture size",size,Settings.pictureHeights,sizeValue)]),
                              PreferencesCard([row("Panel",material),
                                               sliderRow("Delay before the panel appears",delay,Settings.panelDelays,delayValue), keepOpenRow])]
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
        let icon = switch tab { case .general: "gearshape"; case .appearance: "rectangle.lefthalf.filled"; case .apps: "square.grid.2x2"; case .permissions: "lock.shield" }
        let item = NSToolbarItem(itemIdentifier: id)
        item.label = tab.rawValue; item.image = NSImage(systemSymbolName: icon, accessibilityDescription: tab.rawValue)
        item.target = self; item.action = #selector(clickTab(_:)); return item
    }
    @objc private func clickTab(_ sender: NSToolbarItem) { if let selected = Tab(rawValue: sender.itemIdentifier.rawValue) { select(selected) } }
    func select(_ selected: Tab) {
        shortcut.endRecording()
        tab = selected; toolbar.selectedItemIdentifier = .init(tab.rawValue)
        refresh(); window.showPage(pages[selected] ?? [])
    }
    func refresh() {
        let values = Settings(defaults: steps.defaults)
        shortcut.value = values.shortcut
        placement.selectItem(at: PanelPlacement.allCases.firstIndex(of: values.panelPlacement)!)
        scope.selectedSegment = values.displayScope == .thisDisplay ? 0 : 1
        material.selectedSegment = values.panelMaterial == .glass ? 0 : 1
        menuIcon.state = values.hideMenuBarIcon ? .off : .on
        keepPanelOpen.state = values.keepPanelOpen ? .on : .off
        pictures.state = values.showPictures ? .on : .off
        size.integerValue = values.pictureHeight; sizeValue.stringValue = "\(values.pictureHeight) pt"
        delay.integerValue = values.panelDelayMilliseconds; delayValue.stringValue = "\(values.panelDelayMilliseconds) ms"
        let status = steps.services.login
        login.state = status == .requiresApproval ? .mixed : status == .enabled ? .on : .off
        loginRow.describe(loginError ?? (status == .requiresApproval ? "Approve Peekaboo in Login Items." : ""))
        access.update(steps.accessibility ? .allowed : .needsGrant); capture.update(steps.recording)
        if tab == .apps { apps.refresh() }
        window.fitPage()
    }
    func windowDidBecomeKey(_ notification: Notification) { steps.becameKey(window) }
    func windowDidResignKey(_ notification: Notification) { shortcut.endRecording() }
    func windowWillClose(_ notification: Notification) { shortcut.endRecording(); steps.closed(window) }
    @objc private func allowAccessibility() { steps.request(.accessibility, in: window) }
    @objc func allowRecording() { steps.request(.screenRecording, in: window) }
    @objc private func change(_ sender: NSControl) {
        let defaults = steps.defaults
        switch sender {
        case placement: defaults.set(PanelPlacement.allCases[placement.indexOfSelectedItem].rawValue, forKey: Settings.Key.panelPlacement.rawValue)
        case scope: defaults.set((scope.selectedSegment == 0 ? DisplayScope.thisDisplay : .allDisplays).rawValue, forKey: Settings.Key.displayScope.rawValue)
        case material: defaults.set((material.selectedSegment == 0 ? PanelMaterial.glass : .blurred).rawValue, forKey: Settings.Key.panelMaterial.rawValue)
        case pictures: defaults.set(pictures.state == .on, forKey: Settings.Key.showPictures.rawValue)
        case keepPanelOpen: defaults.set(keepPanelOpen.state == .on, forKey: Settings.Key.keepPanelOpen.rawValue)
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
