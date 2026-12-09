import AppKit
import ScreenCaptureKit
import PeekabooCore

/// ScreenCaptureKit requests can finish after dismissal. Slots are shared across
/// switches, but a completion may publish only into the switch that submitted it.
@MainActor final class WindowPictures {
    private var cache = PictureCache<WindowKey, CGImage>()
    private var capturedAt: [WindowKey: UInt64] = [:]
    private var generation: UInt64 = 0
    private var session: UInt64?
    private var windows: [WindowKey: SCWindow] = [:]
    private var sizes: [WindowKey: CGSize] = [:]
    private var visible: [WindowKey] = []
    private var attempted = Set<WindowKey>()
    private var ready = false
    private var inFlight = 0
    var held: (UInt64) -> Bool = { _ in false }
    var changed: (WindowKey, CGImage?) -> Void = { _, _ in }
    #if PEEKABOO_TESTING
    var denyAccess = false
    var trace: PictureTrace?
    #endif

    var permitted: Bool {
        #if PEEKABOO_TESTING
        if denyAccess { return false }
        #endif
        return CGPreflightScreenCaptureAccess()
    }
    func image(_ key: WindowKey) -> CGImage? { cache[key] }

    func prune(_ current: Set<WindowKey>) {
        for key in cache.prune(to: current) { changed(key, nil) }
        capturedAt = capturedAt.filter { current.contains($0.key) && elapsed($0.value) < 2000 }
    }
    func clear() {
        stop()
        prune([])
    }
    func stop() {
        generation &+= 1
        session = nil
        windows.removeAll(); visible.removeAll(); sizes.removeAll(); attempted.removeAll()
        ready = false
    }

    func start(_ id: UInt64, sizes: [WindowKey: CGSize], visible: [WindowKey]) {
        stop()
        guard held(id), !visible.isEmpty else { return }
        session = id
        self.sizes = sizes
        self.visible = visible
        let token = generation
        Task {
            guard live(token) else { return }
            #if PEEKABOO_TESTING
            trace?.discoveryStart()
            #endif
            let content = try? await SCShareableContent.excludingDesktopWindows(true, onScreenWindowsOnly: true)
            guard live(token) else { return }
            guard permitted else { clear(); return }
            #if PEEKABOO_TESTING
            trace?.discoveryEnd()
            #endif
            for window in content?.windows ?? [] {
                guard let owner = window.owningApplication else { continue }
                let key = WindowKey(pid: owner.processID, id: window.windowID)
                if sizes[key] != nil { windows[key] = window }
            }
            ready = true
            pump()
        }
    }
    func prioritize(_ keys: [WindowKey]) {
        guard session != nil else { return }
        visible = keys
        pump()
    }
    private func live(_ token: UInt64) -> Bool {
        generation == token && session.map(held) == true
    }
    private func pump() {
        let token = generation
        guard ready, live(token) else { return }
        for key in visible {
            guard inFlight < 2 else { break }
            guard !attempted.contains(key), let window = windows[key], let size = sizes[key] else { continue }
            if let time = capturedAt[key], elapsed(time) < 2000 { continue }
            attempted.insert(key)
            inFlight += 1
            Task {
                defer { inFlight -= 1; pump() }
                guard live(token), visible.contains(key) else {
                    if token == generation { attempted.remove(key) }
                    return
                }
                let filter = SCContentFilter(desktopIndependentWindow: window)
                let config = SCScreenshotConfiguration()
                config.width = max(1, Int(size.width.rounded()))
                config.height = max(1, Int(size.height.rounded()))
                config.showsCursor = false
                config.ignoreShadows = true
                config.includeChildWindows = false
                // ScreenCaptureKit does not enlarge a small window to fill an oversized
                // output surface. Keep the native content rectangle and let the tile
                // aspect-fit it, including when the window and panel have different scales.
                let ratio = min(CGFloat(filter.pointPixelScale), size.width / max(1, window.frame.width),
                                size.height / max(1, window.frame.height))
                let contentRect = CGRect(x: 0, y: 0, width: max(1, (window.frame.width * ratio).rounded()),
                                         height: max(1, (window.frame.height * ratio).rounded()))
                config.destinationRect = contentRect
                config.dynamicRange = .sdr
                config.fileURL = nil
                #if PEEKABOO_TESTING
                let submission = trace?.started(key)
                #endif
                let result = try? await SCScreenshotManager.captureScreenshot(contentFilter: filter, configuration: config)
                #if PEEKABOO_TESTING
                trace?.ended(submission, live: live(token))
                #endif
                guard live(token), self.windows[key] === window else { return }
                guard permitted else { clear(); return }
                guard let image = result?.sdrImage else { return }
                let outputRect = CGRect(x: 0, y: 0, width: image.width, height: image.height)
                let preview: CGImage
                if outputRect == contentRect { preview = image }
                else {
                    guard let content = image.cropping(to: contentRect.intersection(outputRect)) else { return }
                    preview = content
                }
                // A cropped CGImage may retain the original allocation.
                let removed = cache.store(preview, for: key, bytesPerRow: image.bytesPerRow, height: image.height)
                for evicted in removed { changed(evicted, nil) }
                capturedAt[key] = now()
                changed(key, cache[key])
                #if PEEKABOO_TESTING
                trace?.published(key, bytes: cache.bytes)
                #endif
            }
        }
    }
    #if PEEKABOO_TESTING
    var cacheBytes: Int { cache.bytes }
    #endif
}
