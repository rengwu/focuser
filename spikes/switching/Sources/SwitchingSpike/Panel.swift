import AppKit

@MainActor private final class Tile: NSView {
    let key: WindowKey
    let picture = NSImageView()
    let fallback: NSImage?
    var pointer: ((WindowKey, Bool) -> Void)?
    private var tracking: NSTrackingArea?
    init(target: Target, size: NSSize, cached: CGImage?) {
        key = target.key
        fallback = target.app.icon
        super.init(frame: NSRect(origin: .zero, size: size))
        wantsLayer = true
        layer?.cornerRadius = 8
        let icon = NSImageView(frame: NSRect(x: 7, y: size.height - 23, width: 16, height: 16))
        icon.image = fallback
        addSubview(icon)
        let label = NSTextField(labelWithString: target.title.isEmpty ? target.app.localizedName ?? "" : target.title)
        label.lineBreakMode = .byTruncatingMiddle
        label.frame = NSRect(x: 28, y: size.height - 25, width: size.width - 35, height: 20)
        addSubview(label)
        picture.frame = NSRect(x: 7, y: 7, width: size.width - 14, height: size.height - 36)
        picture.imageScaling = .scaleProportionallyDown
        addSubview(picture)
        update(cached)
        setAccessibilityElement(true)
        setAccessibilityLabel(label.stringValue)
    }
    required init?(coder: NSCoder) { nil }
    func update(_ image: CGImage?) {
        picture.image = image.map { NSImage(cgImage: $0, size: .zero) } ?? fallback
    }
    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let tracking { removeTrackingArea(tracking) }
        let area = NSTrackingArea(rect: .zero, options: [.activeAlways, .inVisibleRect, .mouseMoved], owner: self)
        addTrackingArea(area)
        tracking = area
    }
    override func hitTest(_ point: NSPoint) -> NSView? { super.hitTest(point) == nil ? nil : self }
    override func mouseMoved(with event: NSEvent) { pointer?(key, false) }
    override func mouseDown(with event: NSEvent) { pointer?(key, true) }
}

@MainActor final class SwitchPanel {
    private let window = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel],
                                 backing: .buffered, defer: true)
    private var tiles: [WindowKey: Tile] = [:]
    private var previousPoint = NSPoint.zero
    private(set) var columns = 1
    private(set) var pixelBox = CGSize(width: 384, height: 256)
    var isVisible: Bool { window.isVisible }
    var onPointer: ((WindowKey, Bool) -> Void)?
    init() {
        window.level = .floating
        window.isFloatingPanel = true
        window.hidesOnDeactivate = false
        window.collectionBehavior = [.canJoinAllSpaces, .transient, .ignoresCycle, .fullScreenAuxiliary]
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = true
        window.animationBehavior = .none
        window.acceptsMouseMovedEvents = true
        window.isRestorable = false
    }

    func show(_ targets: [Target], selected: WindowKey?, on screen: NSScreen, cached: (WindowKey) -> CGImage?, stillHeld: () -> Bool) -> Bool {
        guard !targets.isEmpty else { return false }
        let area = screen.visibleFrame
        let gap: CGFloat = 6, inset: CGFloat = 10
        let widthLimit = max(100, area.width * 0.9 - inset * 2)
        let heightLimit = max(100, area.height * 0.85 - inset * 2)
        columns = min(targets.count, max(1, Int((widthLimit + gap) / (192 + gap))))
        // Add columns until all rows fit without making their labels taller than the tiles.
        while columns < targets.count && CGFloat((targets.count + columns - 1) / columns) * 70 > heightLimit {
            columns += 1
        }
        let rows = (targets.count + columns - 1) / columns
        let tileWidth = min(192, (widthLimit - CGFloat(columns - 1) * gap) / CGFloat(columns))
        let tileHeight = min(164, (heightLimit - CGFloat(rows - 1) * gap) / CGFloat(rows))
        let size = NSSize(width: max(40, tileWidth), height: max(40, tileHeight))
        pixelBox = CGSize(width: max(1, (size.width - 14) * screen.backingScaleFactor),
                          height: max(1, (size.height - 36) * screen.backingScaleFactor))
        let frame = NSSize(width: 2 * inset + CGFloat(columns) * (size.width + gap) - gap,
                           height: 2 * inset + CGFloat(rows) * (size.height + gap) - gap)
        let content = NSView(frame: NSRect(origin: .zero, size: frame))
        let glass = NSGlassEffectView(frame: content.bounds)
        glass.cornerRadius = 14
        glass.contentView = content
        tiles.removeAll()
        for (index, target) in targets.enumerated() {
            let tile = Tile(target: target, size: size, cached: cached(target.key))
            tile.setFrameOrigin(NSPoint(x: inset + CGFloat(index % columns) * (size.width + gap),
                                        y: inset + CGFloat(rows - 1 - index / columns) * (size.height + gap)))
            tile.pointer = { [weak self] key, click in
                guard let self else { return }
                let point = NSEvent.mouseLocation
                guard click || point != previousPoint else { return }
                previousPoint = point
                onPointer?(key, click)
            }
            content.addSubview(tile)
            tiles[target.key] = tile
        }
        window.contentView = glass
        window.setFrame(NSRect(x: area.midX - frame.width / 2, y: area.midY - frame.height / 2,
                               width: frame.width, height: frame.height), display: false)
        previousPoint = NSEvent.mouseLocation
        select(selected)
        guard stillHeld() else { close(); return false }
        window.orderFrontRegardless()
        window.displayIfNeeded()
        return true
    }
    func testPoint(_ key: WindowKey) -> CGPoint? {
        guard window.isVisible, let tile = tiles[key], let primary = NSScreen.screens.first else { return nil }
        let p = window.convertPoint(toScreen: tile.convert(NSPoint(x: tile.bounds.midX, y: tile.bounds.midY), to: nil))
        return CGPoint(x: p.x, y: primary.frame.maxY - p.y)
    }
    var surfaceNumber: Int { window.windowNumber }

    func select(_ key: WindowKey?) {
        for (id, tile) in tiles {
            tile.layer?.borderColor = NSColor.controlAccentColor.cgColor
            tile.layer?.borderWidth = id == key ? 3 : 0
        }
    }
    func update(_ key: WindowKey, _ picture: CGImage?) { tiles[key]?.update(picture) }
    func close() {
        window.orderOut(nil)
        window.contentView = nil
        tiles.removeAll()
    }
}

@MainActor final class AuditWindow {
    private let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 740, height: 480),
                                  styleMask: [.titled, .closable, .resizable], backing: .buffered, defer: true)
    private let text = NSTextView()
    init() {
        window.title = "Window list"
        window.isReleasedWhenClosed = false
        window.isRestorable = false
        let view = NSScrollView(frame: window.contentView!.bounds)
        view.autoresizingMask = [.width, .height]
        view.hasVerticalScroller = true
        text.isEditable = false
        text.isSelectable = false
        text.isAutomaticTextCompletionEnabled = false
        text.autoresizingMask = [.width]
        text.isVerticallyResizable = true
        text.textContainer?.widthTracksTextView = true
        text.textContainerInset = NSSize(width: 8, height: 8)
        view.documentView = text
        window.contentView = view
        window.center()
    }
    func show(thisDisplay: Bool) {
        let audit = WindowInventory.read(audit: true)
        let included = Set(audit.scopedTargets(thisDisplay: thisDisplay).map(\.key))
        let lines = audit.auditRows.map { row in
            let reason = row.reason.isEmpty ? (included.contains(row.key) ? "Included" : "Other display") : row.reason
            return "\(reason)  ·  \(row.label)  [\(row.key.id)]"
        }
        text.string = (["Included \(included.count) of \(lines.count) surfaces", ""] + lines).joined(separator: "\n")
        window.makeKeyAndOrderFront(nil)
        NSApp.activate()
    }
}
