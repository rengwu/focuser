import AppKit
import FocuserCore

@MainActor private class FlippedView: NSView { override var isFlipped: Bool { true } }

@MainActor private final class Tile: FlippedView {
    let key: WindowKey
    let icon = NSImageView(), placeholder = NSImageView(), well = NSView()
    let title = NSTextField(labelWithString: "")
    var pointer: ((WindowKey, Bool) -> Void)?
    private var tracking: NSTrackingArea?
    init(_ key: WindowKey) {
        self.key = key
        super.init(frame: .zero)
        wantsLayer = true; layer?.cornerRadius = 8
        well.wantsLayer = true; well.layer?.cornerRadius = 5
        well.layer?.backgroundColor = NSColor.secondaryLabelColor.withAlphaComponent(0.09).cgColor
        title.lineBreakMode = .byTruncatingMiddle
        title.maximumNumberOfLines = 1
        title.font = .systemFont(ofSize: 12)
        placeholder.imageScaling = .scaleProportionallyUpOrDown
        for child in [well,icon,title,placeholder] { addSubview(child) }
        setAccessibilityElement(true); setAccessibilityRole(.button)
    }
    required init?(coder: NSCoder) { nil }
    func configure(_ target: Target, geometry g: PanelTile) {
        frame = g.frame
        let caption = g.caption.offsetBy(dx: -frame.minX, dy: -frame.minY)
        let picture = g.picture.offsetBy(dx: -frame.minX, dy: -frame.minY)
        let name = target.app.localizedName ?? ""
        title.stringValue = target.title.isEmpty ? name : target.title
        setAccessibilityLabel([target.title,name].filter { !$0.isEmpty }.joined(separator: ", "))
        if icon.image == nil { icon.image = target.app.icon; placeholder.image = icon.image }
        icon.frame = NSRect(x: caption.minX, y: caption.midY - 8, width: 16, height: 16)
        title.frame = NSRect(x: caption.minX + 20, y: caption.minY, width: max(0,caption.width - 20), height: 20)
        well.frame = picture
        let side = min(48, picture.height * 0.65, picture.width * 0.7)
        placeholder.frame = NSRect(x: picture.midX-side/2, y: picture.midY-side/2, width: side, height: side)
    }
    func highlight(_ selected: Bool) {
        layer?.backgroundColor = selected ? NSColor.controlAccentColor.withAlphaComponent(0.16).cgColor : nil
        layer?.borderWidth = selected ? 2 : 0; layer?.borderColor = NSColor.controlAccentColor.cgColor
        setAccessibilitySelected(selected)
    }
    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let tracking { removeTrackingArea(tracking) }
        tracking = NSTrackingArea(rect: .zero, options: [.activeAlways,.inVisibleRect,.mouseMoved], owner: self)
        addTrackingArea(tracking!)
    }
    override func hitTest(_ point: NSPoint) -> NSView? { super.hitTest(point) == nil ? nil : self }
    override func mouseMoved(with event: NSEvent) { pointer?(key,false) }
    override func mouseDown(with event: NSEvent) { pointer?(key,true) }
}

@MainActor final class SwitchPanel {
    private let window = NSPanel(contentRect: .zero, styleMask: [.borderless,.nonactivatingPanel], backing: .buffered, defer: true)
    private let scroll = NSScrollView(), document = FlippedView()
    private var tiles: [WindowKey: Tile] = [:]
    private var previousPoint = NSPoint.zero
    private var selected: WindowKey?
    private var backdrop: String?
    private(set) var layout: PanelLayout?
    var isVisible: Bool { window.isVisible }
    var onPointer: ((WindowKey, Bool) -> Void)?
    init() {
        window.level = .statusBar
        window.isFloatingPanel = true; window.hidesOnDeactivate = false
        window.collectionBehavior = [.canJoinAllSpaces,.transient,.ignoresCycle,.fullScreenAuxiliary]
        window.isOpaque = false; window.backgroundColor = .clear
        window.hasShadow = true; window.animationBehavior = .none
        window.acceptsMouseMovedEvents = true; window.isRestorable = false
        scroll.drawsBackground = false; scroll.borderType = .noBorder
        scroll.scrollerStyle = .overlay; scroll.autohidesScrollers = true
        scroll.documentView = document
    }
    private func material(_ setting: PanelMaterial) {
        let style = NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency ? "opaque" : setting.rawValue
        guard backdrop != style else { return }
        backdrop = style
        scroll.removeFromSuperview()
        if style == "glass" {
            let glass = NSGlassEffectView(); glass.cornerRadius = 14; glass.contentView = scroll
            window.contentView = glass
        } else {
            let base: NSView
            if style == "opaque" {
                base = NSView(); base.wantsLayer = true
                base.layer?.backgroundColor = NSColor.windowBackgroundColor.cgColor
            } else {
                let effect = NSVisualEffectView(); effect.material = .popover; effect.blendingMode = .behindWindow; effect.state = .active
                base = effect
            }
            base.wantsLayer = true; base.layer?.cornerRadius = 14; base.layer?.masksToBounds = true
            window.contentView = base; base.addSubview(scroll)
            scroll.frame = base.bounds; scroll.autoresizingMask = [.width,.height]
        }
    }
    func show(_ targets: [Target], selected: WindowKey?, screen: NSScreen, settings: Settings, held: () -> Bool) -> Bool {
        guard !targets.isEmpty else { return false }
        let geometry = PanelLayout(windowSizes: targets.map(\.size), preferredPictureHeight: settings.pictureHeight, visibleFrame: screen.visibleFrame)
        layout = geometry; material(settings.panelMaterial)
        window.setFrame(geometry.panelFrame, display: false)
        scroll.frame.size = geometry.panelFrame.size
        scroll.hasVerticalScroller = geometry.contentSize.height > geometry.panelFrame.height
        scroll.hasHorizontalScroller = geometry.contentSize.width > geometry.panelFrame.width
        document.frame = NSRect(origin: .zero,size: geometry.contentSize)
        let current = Set(targets.map(\.key))
        for key in tiles.keys where !current.contains(key) { tiles.removeValue(forKey: key)?.removeFromSuperview() }
        for (target,g) in zip(targets,geometry.tiles) {
            let tile: Tile
            if let existing = tiles[target.key] { tile = existing }
            else {
                tile = Tile(target.key); tiles[target.key] = tile; document.addSubview(tile)
                tile.pointer = { [weak self] key,click in
                    guard let self else { return }
                    let point = NSEvent.mouseLocation
                    guard click || point != previousPoint else { return }
                    previousPoint = point; onPointer?(key,click)
                }
            }
            tile.configure(target, geometry: g)
        }
        previousPoint = NSEvent.mouseLocation
        select(selected)
        guard held() else { close(); return false }
        window.orderFrontRegardless(); window.displayIfNeeded()
        return true
    }
    func select(_ key: WindowKey?) {
        if let old = selected { tiles[old]?.highlight(false) }
        selected = key
        if let key, let tile = tiles[key] { tile.highlight(true); document.scrollToVisible(tile.frame) }
    }
    func close() { if window.isVisible { window.orderOut(nil) }; layout = nil }
    #if FOCUSER_TESTING
    func flush() { window.displayIfNeeded() }
    var surfaceNumber: Int { window.windowNumber }
    func testPoint(_ key: WindowKey) -> CGPoint? {
        guard isVisible, let tile = tiles[key], let primary = NSScreen.screens.first else { return nil }
        let p = window.convertPoint(toScreen: tile.convert(NSPoint(x: tile.bounds.midX,y: tile.bounds.midY), to: nil))
        return CGPoint(x: p.x,y: primary.frame.maxY-p.y)
    }
    #endif
}
