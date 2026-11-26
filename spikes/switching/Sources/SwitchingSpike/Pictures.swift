import AppKit
import ScreenCaptureKit

@MainActor final class Pictures {
    private let limit = 16 * 1024 * 1024
    private var cache: [WindowKey: CGImage] = [:]
    private var age: [WindowKey] = []
    private(set) var bytes = 0
    private var generation: UInt64?
    private var pending: [WindowKey] = []
    private var windows: [WindowKey: SCWindow] = [:]
    private var slots = 0
    private var activeShots = 0
    private var box = CGSize.zero
    var eligible: (UInt64) -> Bool = { _ in false }
    var startingDiscovery: (() -> Void)?
    var discovered: ((Double) -> Void)?
    var evicted: ((WindowKey) -> Void)?
    var submitted: ((Int) -> Void)?
    var received: ((WindowKey, CGImage?) -> Void)?

    func image(_ key: WindowKey) -> CGImage? { cache[key] }
    private func remove(_ key: WindowKey) {
        if let image = cache.removeValue(forKey: key) { bytes -= image.bytesPerRow * image.height; evicted?(key) }
        age.removeAll { $0 == key }
    }
    func prune(_ current: Set<WindowKey>) {
        for key in age where !current.contains(key) { remove(key) }
    }
    func clear() { for key in age { remove(key) } }
    private func store(_ key: WindowKey, _ image: CGImage) {
        remove(key)
        let cost = image.bytesPerRow * image.height
        guard cost <= limit else { return }
        while bytes + cost > limit, let oldest = age.first { remove(oldest) }
        cache[key] = image
        age.append(key)
        bytes += cost
    }
    func stop() { discoveryReady = false; generation = nil; pending.removeAll(); windows.removeAll() }
    func start(_ id: UInt64, order: [WindowKey], selected: WindowKey?, box: CGSize) {
        stop()
        guard eligible(id), !order.isEmpty else { return }
        generation = id
        pending = order
        self.box = box
        prioritize(selected)
        Task {
            guard generation == id, eligible(id) else { return }
            startingDiscovery?()
            let begin = now()
            let content = try? await SCShareableContent.excludingDesktopWindows(true, onScreenWindowsOnly: true)
            guard generation == id, eligible(id) else { return }
            discovered?(elapsed(begin))
            for window in content?.windows ?? [] {
                guard let app = window.owningApplication else { continue }
                windows[WindowKey(pid: app.processID, id: window.windowID)] = window
            }
            discoveryReady = true
            pump()
        }
    }
    func prioritize(_ key: WindowKey?) {
        if let key, let index = pending.firstIndex(of: key) {
            pending.remove(at: index)
            pending.insert(key, at: 0)
        }
    }
    private func pump() {
        guard let id = generation, eligible(id) else { return }
        while slots < 2, !pending.isEmpty {
            let key = pending.removeFirst()
            guard let window = windows[key], window.frame.width > 0, window.frame.height > 0 else {
                remove(key)
                received?(key, nil)
                continue
            }
            slots += 1
            let config = SCScreenshotConfiguration()
            let scale = min(box.width / window.frame.width, box.height / window.frame.height)
            config.width = max(1, Int(window.frame.width * scale))
            config.height = max(1, Int(window.frame.height * scale))
            config.showsCursor = false
            config.ignoreShadows = true
            config.dynamicRange = .sdr
            config.fileURL = nil
            Task {
                defer { slots -= 1; if discoveryReady { pump() } }
                guard generation == id, eligible(id) else { return }
                activeShots += 1
                submitted?(activeShots)
                let filter = SCContentFilter(desktopIndependentWindow: window)
                let output = try? await SCScreenshotManager.captureScreenshot(contentFilter: filter, configuration: config)
                activeShots -= 1
                guard generation == id, eligible(id) else { return }
                if let image = output?.sdrImage { store(key, image) } else { remove(key) }
                received?(key, output?.sdrImage)
            }
        }
    }
    private var discoveryReady = false
}
