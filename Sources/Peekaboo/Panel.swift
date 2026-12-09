import AppKit
import PeekabooCore

@MainActor private class FlippedView: NSView { override var isFlipped: Bool { true } }

@MainActor private final class CaptionLabel: NSTextField {
    override var allowsVibrancy: Bool { false }
}

/// A single wash between the native glass and the tile content.
@MainActor private final class GlassBacking: NSView {
    private let selectedStrength: CGFloat = 0.46
    #if PEEKABOO_TESTING
    var comparisonStrength: CGFloat? { didSet { needsDisplay = true } }
    #endif
    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        needsDisplay = true
    }
    override var wantsUpdateLayer: Bool { true }
    override func updateLayer() {
        guard let layer else { return }
        let dark = effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        let shade: CGFloat = dark ? 0.12 : 0.88
        #if PEEKABOO_TESTING
        let strength = comparisonStrength ?? selectedStrength
        #else
        let strength = selectedStrength
        #endif
        // The wash is uniform. A layer fill avoids a panel-sized raster backing.
        layer.backgroundColor = NSColor(srgbRed: shade, green: shade, blue: shade, alpha: strength).cgColor
        layer.cornerRadius = 14
        layer.borderWidth = 1
        layer.borderColor = (dark ? NSColor.white : .black).withAlphaComponent(0.20).cgColor
    }
}

/// Cache display-sized rasters so the tile's image views never decode a full-size app icon.
@MainActor private struct TileIcons {
    let primary: NSImage
    let placeholder: NSImage?
    static let placeholderSize: CGFloat = 48

    init?(source: NSImage, scale: CGFloat, showPictures: Bool) {
        let side = showPictures ? PanelLayout.iconSize : PanelLayout.largeIconSize
        guard source.size.width > 0, source.size.height > 0,
              let primary = Self.rasterize(source, side: side, scale: scale) else { return nil }
        self.primary = primary
        placeholder = showPictures ? Self.rasterize(source, side: Self.placeholderSize, scale: scale) : nil
    }

    private static func rasterize(_ source: NSImage, side: CGFloat, scale: CGFloat) -> NSImage? {
        let pixels = Int(ceil(side * scale))
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let bitmap = CGContext(data: nil, width: pixels, height: pixels, bitsPerComponent: 8, bytesPerRow: 0,
                                     space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        bitmap.clear(CGRect(x: 0, y: 0, width: pixels, height: pixels))
        let fit = side / max(source.size.width, source.size.height)
        let width = source.size.width * fit, height = source.size.height * fit
        bitmap.scaleBy(x: scale, y: scale)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: bitmap, flipped: false)
        source.draw(in: NSRect(x: (side-width)/2, y: (side-height)/2, width: width, height: height),
                    from: .zero, operation: .copy, fraction: 1)
        NSGraphicsContext.restoreGraphicsState()
        guard let image = bitmap.makeImage() else { return nil }
        let size = NSSize(width: side, height: side)
        let representation = NSBitmapImageRep(cgImage: image)
        representation.size = size
        let result = NSImage(size: size)
        result.cacheMode = .never
        result.addRepresentation(representation)
        return result
    }
}

/// Only the selected, overflowing caption needs these two copies. The compositor
/// translates them together so the second copy meets the start of the next loop.
@MainActor private final class CaptionMarquee: FlippedView {
    private let track = FlippedView()
    private let labels: [CaptionLabel]

    init(label: CaptionLabel) {
        labels = (0..<2).map { _ in CaptionLabel(labelWithString: label.stringValue) }
        super.init(frame: label.frame)
        wantsLayer = true
        setAccessibilityElement(false)
        let textWidth = ceil(label.intrinsicContentSize.width)
        let stride = textWidth + 24
        track.frame = NSRect(x: 0, y: 0, width: stride + textWidth, height: bounds.height)
        track.wantsLayer = true
        addSubview(track)
        for (i, copy) in labels.enumerated() {
            copy.font = label.font
            copy.textColor = label.textColor
            copy.maximumNumberOfLines = 1
            copy.alignment = .left
            copy.setAccessibilityElement(false)
            copy.frame = NSRect(x: CGFloat(i) * stride, y: 0, width: textWidth, height: bounds.height)
            track.addSubview(copy)
        }

        let mask = CAGradientLayer()
        mask.frame = bounds
        mask.startPoint = CGPoint(x: 0, y: 0.5)
        mask.endPoint = CGPoint(x: 1, y: 0.5)
        let ink = CGColor(gray: 1, alpha: 1), clear = CGColor(gray: 1, alpha: 0)
        let edge = NSNumber(value: 5 / bounds.width)
        mask.colors = [clear, ink, ink, clear]
        mask.locations = [0, edge, NSNumber(value: 1 - edge.doubleValue), 1]
        layer?.mask = mask

        let scroll = CAKeyframeAnimation(keyPath: "transform.translation.x")
        scroll.duration = 1 + stride / 30
        scroll.values = [0, 0, -stride]
        scroll.keyTimes = [0, NSNumber(value: 1 / scroll.duration), 1]
        scroll.repeatCount = .infinity
        track.layer?.add(scroll, forKey: "captionScroll")
    }

    required init?(coder: NSCoder) { nil }

    func setTextColor(_ color: NSColor?) {
        labels.forEach { $0.textColor = color }
    }

    #if PEEKABOO_TESTING
    var scrollOffset: Double {
        -Double(track.layer?.presentation()?.transform.m41 ?? 0)
    }
    #endif

    func stop() {
        track.layer?.removeAnimation(forKey: "captionScroll")
        removeFromSuperview()
    }
}

@MainActor private final class PictureWell: NSView {
    let placeholder = NSImageView()
    private let preview = NSImageView()
    var hasPicture: Bool { preview.image != nil }

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.cornerRadius = 5
        layer?.masksToBounds = true
        layer?.backgroundColor = NSColor.secondaryLabelColor.withAlphaComponent(0.09).cgColor
        preview.imageScaling = .scaleProportionallyUpOrDown
        preview.autoresizingMask = [.width, .height]
        placeholder.imageScaling = .scaleProportionallyUpOrDown
        addSubview(preview)
        addSubview(placeholder)
    }

    required init?(coder: NSCoder) { nil }

    func configure(frame: NSRect, icon: NSImage?) {
        self.frame = frame
        preview.frame = bounds
        let side = min(TileIcons.placeholderSize, bounds.height * 0.65, bounds.width * 0.7)
        placeholder.frame = NSRect(x: bounds.midX - side / 2, y: bounds.midY - side / 2, width: side, height: side)
        placeholder.image = icon
    }

    func setPicture(_ image: CGImage?, animate: Bool = false) {
        if animate, image != nil, !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            // Transition the whole well so the first capture also fades out the placeholder.
            let fade = CATransition()
            fade.type = .fade
            fade.duration = hasPicture ? 0.2 : 0.05
            fade.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            layer?.add(fade, forKey: kCATransition)
        } else {
            layer?.removeAnimation(forKey: kCATransition)
        }
        preview.image = image.map {
            let bitmap = NSImage(cgImage: $0, size: NSSize(width: $0.width, height: $0.height))
            bitmap.cacheMode = .never
            return bitmap
        }
        placeholder.isHidden = image != nil
    }
}

@MainActor private final class Tile: FlippedView {
    let key: WindowKey
    let icon = NSImageView()
    let well: PictureWell?
    private var marquee: CaptionMarquee?
    private var glassCaption = false
    let title = CaptionLabel(labelWithString: "")
    var pointer: ((WindowKey, Bool) -> Void)?
    private var tracking: NSTrackingArea?
    init(_ key: WindowKey, showPictures: Bool) {
        self.key = key
        well = showPictures ? PictureWell(frame: .zero) : nil
        super.init(frame: .zero)
        wantsLayer = true; layer?.cornerRadius = 8
        title.lineBreakMode = .byTruncatingTail
        title.maximumNumberOfLines = 1
        title.font = .systemFont(ofSize: 12)
        title.alignment = showPictures ? .natural : .center
        if let well { addSubview(well) }
        addSubview(icon)
        addSubview(title)
        setAccessibilityElement(true); setAccessibilityRole(.button)
    }
    required init?(coder: NSCoder) { nil }
    func configure(_ target: Target, geometry g: PanelTile, glass: Bool, icons: TileIcons?) {
        glassCaption = glass
        updateCaptionColors()
        frame = g.frame
        let caption = g.caption.offsetBy(dx: -frame.minX, dy: -frame.minY)
        let picture = g.picture.offsetBy(dx: -frame.minX, dy: -frame.minY)
        let name = target.app.localizedName ?? ""
        title.stringValue = tileCaption(appName: name, windowTitle: target.title, showAppName: well != nil)
        setAccessibilityLabel([target.title,name].filter { !$0.isEmpty }.joined(separator: ", "))
        icon.image = icons?.primary
        icon.frame = g.icon.offsetBy(dx: -frame.minX, dy: -frame.minY)
        let titleX = well == nil ? caption.minX : icon.frame.maxX + 4
        let titleHeight = title.fittingSize.height
        title.frame = NSRect(x: titleX, y: caption.midY - titleHeight / 2,
                             width: max(0, caption.maxX - titleX), height: titleHeight)
        well?.configure(frame: picture, icon: icons?.placeholder)
    }
    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        updateCaptionColors()
    }
    private func updateCaptionColors() {
        let dark = effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        title.textColor = glassCaption ? (dark ? .white : .black) : .labelColor
        marquee?.setTextColor(title.textColor)
    }
    func setMarqueeActive(_ active: Bool) {
        guard active, well == nil, title.frame.width > 0, title.intrinsicContentSize.width > title.frame.width,
              !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else {
            marquee?.stop()
            marquee = nil
            title.isHidden = false
            return
        }
        guard marquee == nil else { return }
        let scrolling = CaptionMarquee(label: title)
        addSubview(scrolling)
        title.isHidden = true
        marquee = scrolling
    }
    #if PEEKABOO_TESTING
    var marqueeOffset: Double? { marquee?.scrollOffset }
    #endif

    func highlight(_ selected: Bool) {
        layer?.backgroundColor = selected ? NSColor.controlAccentColor.withAlphaComponent(0.16).cgColor : nil
        layer?.borderWidth = selected ? 2 : 0; layer?.borderColor = NSColor.controlAccentColor.cgColor
        setAccessibilitySelected(selected)
    }
    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let tracking { removeTrackingArea(tracking) }
        tracking = NSTrackingArea(rect: .zero, options: [.activeAlways,.inVisibleRect,.mouseMoved,.mouseEnteredAndExited], owner: self)
        addTrackingArea(tracking!)
    }
    override func hitTest(_ point: NSPoint) -> NSView? { super.hitTest(point) == nil ? nil : self }
    override func mouseMoved(with event: NSEvent) { pointer?(key,false) }
    override func mouseEntered(with event: NSEvent) { pointer?(key,false) }
    override func mouseDown(with event: NSEvent) { pointer?(key,true) }
}

@MainActor final class SwitchPanel {
    private let window = NSPanel(contentRect: .zero, styleMask: [.borderless,.nonactivatingPanel], backing: .buffered, defer: true)
    private let scroll = NSScrollView(), document = FlippedView()
    private var tiles: [WindowKey: Tile] = [:]
    private var appIcons: [NSRunningApplication: TileIcons] = [:]
    private var iconScale: CGFloat = 0
    private var showPictures = true
    private var previousPoint = NSPoint.zero
    private var selected: WindowKey?
    private var backdrop: String?
    #if PEEKABOO_TESTING
    private var testGlassStrength: CGFloat?
    func setGlassStrength(_ value: CGFloat) {
        testGlassStrength = value
        window.contentView?.subviews.compactMap { $0 as? GlassBacking }.first?.comparisonStrength = value
    }
    #endif
    private var viewportConstraints: [NSLayoutConstraint] = []
    private(set) var layout: PanelLayout?
    var visibleFrame: NSRect? { window.isVisible ? window.frame : nil }
    var onFrameChange: (() -> Void)?
    var isVisible: Bool { window.isVisible }
    var onScroll: (() -> Void)?
    private var order: [WindowKey] = []
    var visibleByPriority: [WindowKey] {
        let index = selected.flatMap(order.firstIndex) ?? 0
        return order.indices.filter { i in
            tiles[order[i]].map { document.visibleRect.intersects($0.frame) } == true
        }.sorted { (abs($0-index), $0) < (abs($1-index), $1) }.map { order[$0] }
    }
    func setPicture(_ key: WindowKey, _ image: CGImage?) { tiles[key]?.well?.setPicture(image, animate: isVisible) }
    var onPointer: ((WindowKey, Bool) -> Void)?
    init() {
        window.isReleasedWhenClosed = false
        window.isFloatingPanel = true
        window.level = NSWindow.Level(rawValue: NSWindow.Level.modalPanel.rawValue + 1)
        window.hidesOnDeactivate = false
        window.collectionBehavior = [.canJoinAllSpaces,.transient,.ignoresCycle,.fullScreenAuxiliary]
        window.isOpaque = false; window.backgroundColor = .clear
        window.hasShadow = true; window.animationBehavior = .none
        window.acceptsMouseMovedEvents = true; window.isRestorable = false
        scroll.drawsBackground = false; scroll.borderType = .noBorder
        scroll.scrollerStyle = .overlay; scroll.autohidesScrollers = true
        scroll.documentView = document
        scroll.contentView.postsBoundsChangedNotifications = true
        NotificationCenter.default.addObserver(self, selector: #selector(scrolled), name: NSView.boundsDidChangeNotification, object: scroll.contentView)
        NotificationCenter.default.addObserver(self, selector: #selector(frameMoved), name: NSWindow.didMoveNotification, object: window)
        NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(motionPreferenceChanged),
            name: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification, object: nil)
    }
    @objc private func frameMoved() { if window.isVisible { onFrameChange?() } }
    @objc private func motionPreferenceChanged() {
        if let selected { tiles[selected]?.setMarqueeActive(isVisible) }
    }
    @objc private func scrolled() { if isVisible { onScroll?() } }
    private func material(_ setting: PanelMaterial) {
        let style = NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency ? "opaque" : setting.rawValue
        guard backdrop != style else { return }
        backdrop = style
        NSLayoutConstraint.deactivate(viewportConstraints)
        viewportConstraints.removeAll()
        scroll.removeFromSuperview()
        let base: NSView
        if style == "glass" {
            base = NSView()
            let glass = NSGlassEffectView()
            glass.cornerRadius = 14
            glass.frame = base.bounds
            glass.autoresizingMask = [.width, .height]
            // Keep the tile content out of the glass compositor. Its adaptive
            // foreground treatment can turn even opaque black or white ink grey.
            base.addSubview(glass)
            let backing = GlassBacking(frame: base.bounds)
            backing.wantsLayer = true
            backing.autoresizingMask = [.width, .height]
            #if PEEKABOO_TESTING
            if let testGlassStrength { backing.comparisonStrength = testGlassStrength }
            #endif
            base.addSubview(backing)
        } else if style == "opaque" {
            base = NSView(); base.wantsLayer = true
            base.layer?.backgroundColor = NSColor.windowBackgroundColor.cgColor
        } else {
            let effect = NSVisualEffectView()
            effect.material = .popover; effect.blendingMode = .behindWindow; effect.state = .active
            base = effect
        }
        base.wantsLayer = true; base.layer?.cornerRadius = 14; base.layer?.masksToBounds = true
        window.contentView = base
        base.addSubview(scroll)
        scroll.translatesAutoresizingMaskIntoConstraints = false
        viewportConstraints = [scroll.leadingAnchor.constraint(equalTo: base.leadingAnchor),
                               scroll.trailingAnchor.constraint(equalTo: base.trailingAnchor),
                               scroll.topAnchor.constraint(equalTo: base.topAnchor),
                               scroll.bottomAnchor.constraint(equalTo: base.bottomAnchor)]
        NSLayoutConstraint.activate(viewportConstraints)
    }
    private func icons(for app: NSRunningApplication) -> TileIcons? {
        if let cached = appIcons[app] { return cached }
        guard let source = app.icon, let icons = TileIcons(source: source, scale: iconScale, showPictures: showPictures) else { return nil }
        appIcons[app] = icons
        return icons
    }
    #if PEEKABOO_TESTING
    private(set) var frameStages: [Double] = []
    private(set) var preparedPictureFades = 0
    #endif
    func prepare(_ targets: [Target], screen: NSScreen, settings: Settings, cached: (WindowKey) -> CGImage?, held: () -> Bool) -> Bool {
        guard !targets.isEmpty else { return false }
        #if PEEKABOO_TESTING
        let started = now()
        #endif
        let geometry = PanelLayout(windowSizes: targets.map(\.size), preferredPictureHeight: settings.pictureHeight,
            showPictures: settings.showPictures, visibleFrame: screen.visibleFrame)
        layout = geometry; material(settings.panelMaterial)
        window.setFrame(geometry.panelFrame, display: false)
        window.contentView?.layoutSubtreeIfNeeded()
        scroll.hasVerticalScroller = geometry.contentSize.height > geometry.panelFrame.height
        scroll.hasHorizontalScroller = geometry.contentSize.width > geometry.panelFrame.width
        document.frame = NSRect(origin: .zero,size: geometry.contentSize)
        if showPictures != settings.showPictures || iconScale != screen.backingScaleFactor {
            appIcons.removeAll()
            showPictures = settings.showPictures
            iconScale = screen.backingScaleFactor
        }
        #if PEEKABOO_TESTING
        let tilesStarted = now()
        #endif
        let owners = Set(targets.map(\.app))
        appIcons = appIcons.filter { owners.contains($0.key) }
        order = targets.map(\.key)
        let current = Set(order)
        for key in tiles.keys where !current.contains(key) { tiles.removeValue(forKey: key)?.removeFromSuperview() }
        for (target,g) in zip(targets,geometry.tiles) {
            guard held() else { close(); return false }
            let tile: Tile
            if let existing = tiles[target.key], (existing.well != nil) == showPictures { tile = existing }
            else {
                tiles[target.key]?.removeFromSuperview()
                tile = Tile(target.key, showPictures: showPictures)
                tiles[target.key] = tile; document.addSubview(tile)
                tile.pointer = { [weak self] key,click in
                    guard let self else { return }
                    let point = NSEvent.mouseLocation
                    guard click || point != previousPoint else { return }
                    previousPoint = point; onPointer?(key,click)
                }
            }
            tile.configure(target, geometry: g, glass: backdrop == "glass", icons: icons(for: target.app))
            tile.well?.setPicture(cached(target.key))
        }
        #if PEEKABOO_TESTING
        preparedPictureFades = pictureFadeCounts().attached
        frameStages = [Double(tilesStarted - started) / 1e6, elapsed(tilesStarted), 0]
        #endif
        return true
    }
    func present(_ selected: WindowKey?, held: () -> Bool) -> Bool {
        previousPoint = NSEvent.mouseLocation
        select(selected)
        guard held() else { close(); return false }
        #if PEEKABOO_TESTING
        let displayStarted = now()
        #endif
        window.orderFrontRegardless()
        onFrameChange?()
        if let selected { tiles[selected]?.setMarqueeActive(window.isVisible) }
        window.displayIfNeeded()
        #if PEEKABOO_TESTING
        frameStages[2] = elapsed(displayStarted)
        #endif
        return window.isVisible
    }
    func select(_ key: WindowKey?) {
        if key != selected, let old = selected {
            tiles[old]?.highlight(false)
            tiles[old]?.setMarqueeActive(false)
        }
        selected = key
        if let key, let tile = tiles[key] {
            tile.highlight(true)
            tile.setMarqueeActive(isVisible)
            document.scrollToVisible(tile.frame)
        }
    }
    func close() {
        select(nil)
        if window.isVisible { window.orderOut(nil) }
        // Hidden mirrors must release their previews when the shared cache is pruned.
        for key in order { tiles[key]?.well?.setPicture(nil) }
        layout = nil; order.removeAll()
    }
    var hasTileViews: Bool { !tiles.isEmpty }
    func discardHiddenViews() {
        guard !window.isVisible else { return }
        NSLayoutConstraint.deactivate(viewportConstraints)
        viewportConstraints.removeAll()
        scroll.removeFromSuperview()
        tiles.values.forEach { $0.removeFromSuperview() }
        tiles.removeAll()
        appIcons.removeAll()
        window.contentView = nil
        window.close()
        backdrop = nil
    }
    #if PEEKABOO_TESTING
    /// Move only the test panel, keeping its size and its display. Production
    /// layout always uses the centred frame supplied by PanelLayout.
    func positionForFixtureCapture(atTop: Bool) -> Bool {
        guard isVisible, let screen = window.screen else { return false }
        let safe = screen.visibleFrame.insetBy(dx: 24, dy: 32)
        let frame = window.frame
        guard frame.width <= safe.width, frame.height <= safe.height else { return false }
        window.setFrameOrigin(NSPoint(x: safe.midX - frame.width / 2, y: atTop ? safe.maxY - frame.height : safe.minY))
        window.displayIfNeeded()
        return true
    }
    var testMarqueeOffsets: [Double] { tiles.values.compactMap(\.marqueeOffset) }
    var testIcons: [Double] {
        let images = tiles.values.compactMap { $0.icon.image }
        let maxPixels = images.flatMap(\.representations).map { max($0.pixelsWide, $0.pixelsHigh) }.max() ?? 0
        return [Double(images.count), Double(Set(images.map(ObjectIdentifier.init)).count), Double(maxPixels)]
    }
    func pictureFadeCounts() -> (attached: Int, running: Int) {
        let time = CACurrentMediaTime()
        var attached = 0, running = 0
        for tile in tiles.values {
            guard let layer = tile.well?.layer, let fade = layer.animation(forKey: kCATransition) else { continue }
            attached += 1
            // A quiet layer can retain the model key after the timed effect has ended.
            if fade.beginTime == 0 || layer.convertTime(time, from: nil) < fade.beginTime + fade.duration { running += 1 }
        }
        return (attached, running)
    }
    var pictureCount: Int { tiles.values.filter { $0.well?.hasPicture == true }.count }
    var selectedWindow: WindowKey? { selected }
    var testDisplay: [Double] {
        guard isVisible, let screen = window.screen, let index = NSScreen.screens.firstIndex(of: screen) else { return [] }
        return [Double(index), window.backingScaleFactor, window.frame.width, window.frame.height]
    }
    var testCaptionBounds: [Double] {
        guard isVisible, let view = window.contentView else { return [] }
        let rects = order.compactMap { key -> NSRect? in
            guard let label = tiles[key]?.title else { return nil }
            let r = label.convert(label.bounds, to: view)
            let width = min(label.intrinsicContentSize.width, r.width)
            let x = label.alignment == .center ? r.midX - width / 2 : r.minX
            return NSRect(x: x, y: view.isFlipped ? r.minY : view.bounds.maxY - r.maxY, width: width, height: r.height)
        }
        return rects.flatMap { [$0.minX, $0.minY, $0.width, $0.height] }
    }
    var usesRequestedBlur: Bool { backdrop == (NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency ? "opaque" : "blurred") }
    var testGeometry: [Double] {
        [Double(visibleByPriority.count), document.visibleRect.width, document.visibleRect.height,
         Double(layout?.tiles.last?.row ?? -1) + 1, scroll.frame.width, scroll.frame.height,
         window.frame.width, window.frame.height, Double(window.contentView?.bounds.width ?? 0), Double(window.contentView?.bounds.height ?? 0)]
    }
    func appearance(dark: Bool) {
        window.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
    }
    /// Render only this panel's view tree. The desktop is never a bitmap source.
    func renderFixturePanel(to url: URL, hidden: Bool = false, owns: (pid_t) -> Bool) -> Bool {
        guard isVisible == !hidden, !order.isEmpty, order.allSatisfy({ owns($0.pid) }),
              let view = window.contentView, let bitmap = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return false }
        window.displayIfNeeded()
        view.cacheDisplay(in: view.bounds, to: bitmap)
        guard let data = bitmap.representation(using: .png, properties: [:]) else { return false }
        do { try data.write(to: url, options: .atomic); return true } catch { return false }
    }
    func flush() { window.displayIfNeeded() }
    var sharing: NSWindow.SharingType { window.sharingType }
    var surfaceNumber: Int { window.windowNumber }
    func testPoint(_ key: WindowKey) -> CGPoint? {
        guard isVisible, let tile = tiles[key], let primary = NSScreen.screens.first else { return nil }
        let p = window.convertPoint(toScreen: tile.convert(NSPoint(x: tile.bounds.midX,y: tile.bounds.midY), to: nil))
        return CGPoint(x: p.x,y: primary.frame.maxY-p.y)
    }
    #endif
}
