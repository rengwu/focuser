import AppKit
import PeekabooCore
import UniformTypeIdentifiers

@MainActor final class ExcludedApps: NSObject, NSTableViewDataSource, NSTableViewDelegate {
    private let defaults: UserDefaults
    private let table = NSTableView(), removeButton = NSButton()
    private(set) var ids: [String] = []
    let view: NSView
    init(_ defaults: UserDefaults) {
        self.defaults = defaults
        let heading = PreferencesStyle.label("Apps to leave out")
        let detail = PreferencesStyle.label("Their windows never appear in the switcher.", secondary: true)
        let header = PreferencesStyle.vertical([heading,detail], spacing: 3)
        let list = NSScrollView()
        let add = NSButton()
        let buttons = PreferencesStyle.horizontal([add,removeButton])
        let body = PreferencesStyle.vertical([header,list,buttons], spacing: 8)
        body.edgeInsets = NSEdgeInsets(top: 12, left: 12, bottom: 12, right: 12)
        view = PreferencesCard([body])
        super.init()
        for (button, glyph, name, action) in [(add,"plus","Add app",#selector(addMenu(_:))),
                                               (removeButton,"minus","Remove app",#selector(removeSelected))] {
            button.image = NSImage(systemSymbolName: glyph, accessibilityDescription: name)
            button.setAccessibilityLabel(name); button.bezelStyle = .rounded
            button.target = self; button.action = action
        }
        let column = NSTableColumn(identifier: .init("app"))
        table.addTableColumn(column); table.headerView = nil; table.rowHeight = 28
        table.style = .plain; table.columnAutoresizingStyle = .uniformColumnAutoresizingStyle
        table.dataSource = self; table.delegate = self; table.allowsMultipleSelection = false
        table.setAccessibilityLabel("Apps to leave out")
        list.documentView = table; list.hasVerticalScroller = true; list.autohidesScrollers = true
        list.wantsLayer = true; list.layer?.cornerRadius = 6
        list.widthAnchor.constraint(equalTo: body.widthAnchor, constant: -24).isActive = true
        list.heightAnchor.constraint(equalToConstant: 112).isActive = true
        refresh()
    }
    private func url(_ id: String) -> URL? { NSWorkspace.shared.urlForApplication(withBundleIdentifier: id) }
    private func name(_ id: String) -> String {
        guard let url = url(id) else { return id }
        let display = FileManager.default.displayName(atPath: url.path)
        return display.hasSuffix(".app") ? String(display.dropLast(4)) : display
    }
    func refresh() {
        let excluded = Settings(defaults: defaults).excludedBundleIDs
        if Set(ids) != excluded {
            let previous = ids.indices.contains(table.selectedRow) ? ids[table.selectedRow] : nil
            ids = excluded.sorted { name($0).localizedStandardCompare(name($1)) == .orderedAscending }
            table.reloadData()
            table.selectRowIndexes(previous.flatMap { ids.firstIndex(of: $0) }.map { IndexSet(integer: $0) } ?? [], byExtendingSelection: false)
        }
        removeButton.isEnabled = ids.indices.contains(table.selectedRow)
    }
    func numberOfRows(in tableView: NSTableView) -> Int { ids.count }
    func tableView(_ tableView: NSTableView, viewFor column: NSTableColumn?, row: Int) -> NSView? {
        let id = ids[row], image = NSImageView()
        image.image = url(id).map { NSWorkspace.shared.icon(forFile: $0.path) } ?? NSImage(systemSymbolName: "app", accessibilityDescription: nil)
        image.widthAnchor.constraint(equalToConstant: 20).isActive = true
        image.heightAnchor.constraint(equalToConstant: 20).isActive = true
        return PreferencesStyle.horizontal([image,NSTextField(labelWithString: name(id)), NSView()])
    }
    func tableViewSelectionDidChange(_ notification: Notification) { removeButton.isEnabled = ids.indices.contains(table.selectedRow) }
    func add(_ id: String) {
        guard !id.isEmpty else { return }
        var excluded = Settings(defaults: defaults).excludedBundleIDs
        excluded.insert(id); defaults.set(excluded.sorted(), forKey: Settings.Key.excludedBundleIDs.rawValue)
        refresh()
        if let row = ids.firstIndex(of: id) { table.selectRowIndexes(IndexSet(integer: row), byExtendingSelection: false) }
    }
    @objc func removeSelected() {
        guard ids.indices.contains(table.selectedRow) else { return }
        var excluded = Settings(defaults: defaults).excludedBundleIDs
        excluded.remove(ids[table.selectedRow]); defaults.set(excluded.sorted(), forKey: Settings.Key.excludedBundleIDs.rawValue)
        refresh()
    }
    func availableMenu() -> NSMenu {
        let menu = NSMenu()
        var seen = Set(ids)
        let apps = NSWorkspace.shared.runningApplications.filter { $0.activationPolicy == .regular }
            .sorted { ($0.localizedName ?? "").localizedStandardCompare($1.localizedName ?? "") == .orderedAscending }
        for app in apps {
            guard let id = app.bundleIdentifier, seen.insert(id).inserted else { continue }
            let item = menu.addItem(withTitle: app.localizedName ?? id, action: #selector(addRunning(_:)), keyEquivalent: "")
            item.target = self; item.representedObject = id
        }
        if menu.numberOfItems > 0 { menu.addItem(.separator()) }
        menu.addItem(withTitle: "Choose Other App…", action: #selector(chooseOther), keyEquivalent: "").target = self
        return menu
    }
    @objc private func addMenu(_ sender: NSButton) { availableMenu().popUp(positioning: nil, at: NSPoint(x: 0, y: sender.bounds.height + 2), in: sender) }
    @objc func addRunning(_ sender: NSMenuItem) { if let id = sender.representedObject as? String { add(id) } }
    @objc private func chooseOther() {
        guard let window = view.window, window.isVisible else { return }
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.applicationBundle]; panel.allowsMultipleSelection = false
        panel.canChooseFiles = true; panel.canChooseDirectories = false; panel.treatsFilePackagesAsDirectories = false
        panel.directoryURL = URL(fileURLWithPath: "/Applications", isDirectory: true)
        panel.beginSheetModal(for: window) { [weak self] response in
            guard response == .OK, let url = panel.url, let id = Bundle(url: url)?.bundleIdentifier else { return }
            self?.add(id)
        }
    }
}
