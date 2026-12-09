#if PEEKABOO_TESTING
import AppKit
import ScreenCaptureKit

/// Return the precise panel frame only while the two owned windows occupy
/// the foreground of the crop. User windows are never included in the filter.
private struct FixtureScene {
    let panel, backdrop: WindowKey
    let margin: CGFloat
    private func bounds(_ row: [String: Any]) -> CGRect? {
        (row[kCGWindowBounds as String] as? NSDictionary).flatMap { CGRect(dictionaryRepresentation: $0) }
    }
    private func matches(_ row: [String: Any], _ key: WindowKey) -> Bool {
        row[kCGWindowNumber as String] as? CGWindowID == key.id && row[kCGWindowOwnerPID as String] as? pid_t == key.pid
    }
    func frame() -> CGRect? {
        let rows = visibleRows()
        guard let front = rows.firstIndex(where: { matches($0, panel) }),
              let back = rows.firstIndex(where: { matches($0, backdrop) }), front < back,
              let panelFrame = bounds(rows[front]), !panelFrame.isEmpty, let covered = bounds(rows[back]),
              covered.contains(panelFrame.insetBy(dx: -max(24, margin), dy: -max(24, margin))) else { return nil }
        let crop = panelFrame.insetBy(dx: -margin, dy: -margin)
        for (index,row) in rows.prefix(back).enumerated() where index != front {
            if (row[kCGWindowAlpha as String] as? Double ?? 1) > 0, bounds(row)?.intersects(crop) == true { return nil }
        }
        return crop
    }
    var diagnostics: [String: Double] {
        let rows = visibleRows()
        let front = rows.firstIndex { matches($0, panel) }
        let back = rows.firstIndex { matches($0, backdrop) }
        var values = ["panelOnScreen": front != nil ? 1.0 : 0.0, "backdropOnScreen": back != nil ? 1.0 : 0.0]
        if let front, let back, let crop = bounds(rows[front]), let background = bounds(rows[back]) {
            values["panelLayer"] = rows[front][kCGWindowLayer as String] as? Double ?? -1
            values["backdropLayer"] = rows[back][kCGWindowLayer as String] as? Double ?? -1
            values["panelAboveBackdrop"] = front < back ? 1 : 0
            values["backdropCoversPanel"] = background.contains(crop.insetBy(dx: -24,dy: -24)) ? 1 : 0
            let intersecting = rows.prefix(back).enumerated().filter { index,row in
                index != front && (row[kCGWindowAlpha as String] as? Double ?? 1) > 0 && bounds(row)?.intersects(crop) == true
            }
            values["otherSurfacesInCrop"] = Double(intersecting.count)
            values["otherSurfacesAbovePanel"] = Double(intersecting.filter { $0.offset < front }.count)
            values["otherFixtureSurfaces"] = Double(intersecting.filter { $0.element[kCGWindowOwnerPID as String] as? pid_t == backdrop.pid }.count)
            values["highestOtherLayer"] = intersecting.compactMap { $0.element[kCGWindowLayer as String] as? Double }.max()

        }
        return values
    }
    @MainActor func capture(_ crop: CGRect) async throws -> CGImage {
        let content = try await SCShareableContent.excludingDesktopWindows(true, onScreenWindowsOnly: true)
        func find(_ key: WindowKey) -> SCWindow? {
            content.windows.first { $0.windowID == key.id && $0.owningApplication?.processID == key.pid }
        }
        guard let top = find(panel), let gradient = find(backdrop),
              let display = content.displays.first(where: { $0.frame.contains(crop) }),
              gradient.frame.contains(display.frame), frame() == crop else { throw TestIssue.panelUnavailable }
        let filter = SCContentFilter(display: display, including: [gradient, top])
        filter.includeMenuBar = false
        let config = SCScreenshotConfiguration()
        config.sourceRect = crop.offsetBy(dx: -display.frame.minX, dy: -display.frame.minY)
        config.width = Int((crop.width * CGFloat(filter.pointPixelScale)).rounded())
        config.height = Int((crop.height * CGFloat(filter.pointPixelScale)).rounded())
        config.dynamicRange = .sdr; config.showsCursor = false; config.includeChildWindows = false
        config.ignoreShadows = true; config.fileURL = nil
        let output = try await SCScreenshotManager.captureScreenshot(contentFilter: filter, configuration: config)
        guard let image = output.sdrImage, frame() == crop,
              image.width == config.width, image.height == config.height else { throw TestIssue.panelUnavailable }
        return image
    }
}

// Measure within one rendered frame. Glass can adapt between two screenshots.
private struct CaptionPixels {
    let bytes: [UInt8]
    let width: Int
    let height: Int
    init(_ image: CGImage) throws {
        width = image.width
        height = image.height
        let stride = image.width * 4
        var data = [UInt8](repeating: 0, count: stride * image.height)
        let ok = data.withUnsafeMutableBytes { buffer -> Bool in
            guard let space = CGColorSpace(name: CGColorSpace.sRGB),
                  let context = CGContext(data: buffer.baseAddress, width: image.width, height: image.height,
                                          bitsPerComponent: 8, bytesPerRow: stride, space: space,
                                          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue)
            else { return false }
            context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
            return true
        }
        guard ok else { throw TestIssue.panelUnavailable }
        bytes = data
    }
    private static let linear = (0...255).map { channel -> Double in
        let value = Double(channel) / 255
        return value <= 0.04045 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
    }
    func luminance(x: Int, y: Int) -> Double {
        let i = (y * width + x) * 4
        return 0.2126 * Self.linear[Int(bytes[i])] + 0.7152 * Self.linear[Int(bytes[i+1])] + 0.0722 * Self.linear[Int(bytes[i+2])]
    }
    func minimumCaptionContrast(bounds: [Double], scale: CGFloat) throws -> Double {
        guard bounds.count == 12 else { throw TestIssue.panelUnavailable }
        var minimum = Double.infinity
        for i in stride(from: 0, to: bounds.count, by: 4) {
            let x0 = Int(ceil((bounds[i] + 3) * scale)), x1 = Int(floor((bounds[i] + bounds[i+2] - 3) * scale))
            let y0 = Int(round((bounds[i+1] + 1) * scale)), y1 = Int(round((bounds[i+1] + 16) * scale))
            guard x0 >= 0, x1 <= width, y0 >= 0, y1 < height, x0 < x1, y0 + 2 < y1 else { throw TestIssue.panelUnavailable }
            // Interpolate the local background between the clear rows just above
            // and below the fixture glyphs. Sample several letters independently.
            let band = max(1, Int(round(14 * scale)))
            var measured = 0
            for start in stride(from: x0, to: x1, by: band) {
                var ratios: [Double] = []
                for x in start..<min(x1, start + band) {
                    let top = luminance(x: x, y: y0), bottom = luminance(x: x, y: y1)
                    for y in (y0 + 1)..<y1 {
                        let ink = luminance(x: x, y: y)
                        let backing = top + (bottom - top) * Double(y - y0) / Double(y1 - y0)
                        if abs(ink - backing) > 0.015 {
                            ratios.append((max(ink,backing) + 0.05) / (min(ink,backing) + 0.05))
                        }
                    }
                }
                guard ratios.count >= 12 else { continue }
                ratios.sort()
                minimum = min(minimum, ratios[Int(Double(ratios.count - 1) * 0.90)])
                measured += 1
            }
            guard measured >= 2 else { throw TestIssue.panelUnavailable }
        }
        return minimum
    }
}

extension SelfTest {
    private func screenshot(_ scene: FixtureScene, crop: CGRect) throws -> CGImage {
        var result: Result<CGImage,Error>?
        let task = Task { @MainActor in
            do { result = .success(try await scene.capture(crop)) } catch { result = .failure(error) }
        }
        defer { task.cancel() }
        try wait(4) { result != nil }
        return try result!.get()
    }
    func verifyHeldCapture() throws {
        report.phase = "targetedPanelCapture"; try save()
        guard let number = try worker.ask("panel-surface").first else { throw TestIssue.panelUnavailable }
        func panelLayer() -> Int? {
            visibleRows().first(where: {
                $0[kCGWindowNumber as String] as? CGWindowID == CGWindowID(number) && $0[kCGWindowOwnerPID as String] as? pid_t == worker.pid
            })?[kCGWindowLayer as String] as? Int
        }
        try wait { panelLayer() != nil }
        guard let layer = panelLayer(), let back = try fixture.ask("backdrop \(Int(number)) gradient \(layer)").first else { throw TestIssue.panelUnavailable }
        defer { _ = try? fixture.ask("hide-backdrop") }
        let scene = FixtureScene(panel: WindowKey(pid: worker.pid, id: CGWindowID(number)),
                                 backdrop: WindowKey(pid: fixture.pid, id: CGWindowID(back)), margin: 0)
        try wait { scene.frame() != nil }
        try pause(0.2)
        let sharing = try worker.ask("panel-sharing")
        report.diagnostics["captureReadOnly"] = sharing.first
        let output = reportURL.deletingPathExtension().appendingPathExtension("panel.png")
        defer { try? FileManager.default.removeItem(at: output) }
        guard let crop = scene.frame(), try state().visible else { throw TestIssue.panelUnavailable }
        // A fixed window ID captures only the signed worker's panel. The two-window
        // scene check also places an opaque fixture behind the native Glass material.
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
        proc.arguments = ["-x", "-o", "-l", String(Int(number)), output.path]
        try proc.run()
        try wait(5) { !proc.isRunning }
        report.diagnostics["captureCommandExit"] = Double(proc.terminationStatus)
        report.diagnostics["captureSceneStable"] = scene.frame() == crop ? 1 : 0
        report.diagnostics.merge(scene.diagnostics) { _, new in new }
        try save()
        guard proc.terminationStatus == 0, scene.frame() == crop,
              let bitmap = NSBitmapImageRep(data: try Data(contentsOf: output)), let image = bitmap.cgImage else { throw TestIssue.panelUnavailable }
        let bounds = try worker.ask("caption-bounds")
        report.diagnostics["captureWidthPx"] = Double(image.width)
        report.diagnostics["captureHeightPx"] = Double(image.height)
        report.diagnostics["captionCount"] = Double(bounds.count / 4)
        try save()
        // Retain only the verified single-window PNG alongside this run's fixture renders.
        let run = reportURL.deletingPathExtension().lastPathComponent.dropFirst("selftest-".count)
        let folder = reportURL.deletingLastPathComponent().appendingPathComponent("renders-" + run)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try FileManager.default.copyItem(at: output, to: folder.appendingPathComponent("held-panel.png"))
        let contrast = (try? CaptionPixels(image).minimumCaptionContrast(bounds: bounds, scale: Double(image.width) / crop.width)) ?? 0
        try record("heldCapture", sharing == [Double(NSWindow.SharingType.readOnly.rawValue)] && contrast >= 4.5,
                   ["readOnlySharing":sharing.first ?? -1, "widthPx":Double(image.width), "heightPx":Double(image.height),
                    "minimumCaptionContrast":contrast, "captureWindowCount":1])
    }
    func livePanelRenders(compareGlass: Bool = false) throws {
        let display = try prepareRenderFixtures()
        let controls = [("glass","light","gradient"), ("glass","dark","gradient"),
                      ("blurred","light","gradient"), ("blurred","dark","gradient"),
                      ("glass","dark","white"), ("glass","light","black")]
        let styles: [(String, String, String, String?)]
        if compareGlass {
            styles = ["subtle", "medium", "strong"].flatMap { strength in
                ["light", "dark"].flatMap { appearance in
                    ["gradient", "white", "black"].map { ("glass", appearance, $0, strength) }
                }
            }
        } else {
            styles = controls.map { ($0.0, $0.1, $0.2, nil) }
        }
        var ratios: [String: Double] = [:]
        for (material, appearance, backdrop, strength) in styles {
            if let strength, try worker.ask("glass-strength \(strength)") != [1] { throw TestIssue.missingSignal }
            let name = strength.map { "glass-\($0)-\(appearance)-\(backdrop)" } ?? "live-\(material)-\(appearance)" + (backdrop == "gradient" ? "" : "-\(backdrop)")
            report.phase = name
            try save()
            guard try worker.ask("render-style \(material) \(appearance) pictures 128") == [1] else { throw TestIssue.preflight }
            let session = try hold()
            report.phase += "-held"; try save()
            try wait { try pictureMetrics()["allAvailableMs"]! >= 0 }
            let placement = try worker.ask("panel-display")
            guard placement.count == 4, placement[0] == Double(display),
                  let surface = try worker.ask("panel-surface").first else { throw TestIssue.panelUnavailable }
            report.diagnostics["livePanelBackingScale"] = placement[1]
            report.diagnostics["livePanelOnBuiltIn"] = NSScreen.screens[display].displayNumber.map { CGDisplayIsBuiltin($0) != 0 ? 1 : 0 } ?? 0
            let owned = WindowKey(pid: worker.pid, id: CGWindowID(surface))
            func panelLayer() -> Int? {
                visibleRows().first { row in
                    row[kCGWindowNumber as String] as? CGWindowID == owned.id && row[kCGWindowOwnerPID as String] as? pid_t == owned.pid
                }?[kCGWindowLayer as String] as? Int
            }
            try wait { panelLayer() != nil }
            report.phase += "-place"; try save()
            guard let layer = panelLayer(),
                  let id = try fixture.ask("backdrop \(Int(surface)) \(backdrop) \(layer)").first else { throw TestIssue.fixtureUnavailable }
            defer { _ = try? fixture.ask("hide-backdrop") }
            let gradient = WindowKey(pid: fixture.pid, id: CGWindowID(id))
            report.phase += "-backdrop"; try save()
            try pause(0.8)
            let scene = FixtureScene(panel: owned, backdrop: gradient, margin: compareGlass ? 20 : 0)
            // A cursor-level or system surface can cover the centre of an idle
            // display. Only move our fixture panel. Every candidate must pass
            // the same two-window, on-display, unobstructed-crop checks.
            if scene.frame() == nil {
                report.diagnostics.merge(scene.diagnostics) { _, v in v }
                for command in ["render-at-top", "render-at-bottom"] {
                    guard try worker.ask(command) == [1] else { throw TestIssue.panelUnavailable }
                    try pause(0.20)
                    if scene.frame() != nil { break }
                }
                try wait { scene.frame() != nil }
                report.diagnostics["relocatedLiveCaptures", default: 0] += 1
            }
            guard let crop = scene.frame() else { throw TestIssue.panelUnavailable }
            report.phase += "-capture"; try save()
            let bounds = try worker.ask("caption-bounds").enumerated().map { index, value in
                index % 4 < 2 ? value + scene.margin : value
            }
            let image = try screenshot(scene, crop: crop)
            ratios[name] = try CaptionPixels(image).minimumCaptionContrast(bounds: bounds, scale: Double(image.width) / crop.width)
            let state = try state()
            guard state.active, state.visible, state.samples == session.samples, scene.frame() == crop,
                  let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])
            else { throw TestIssue.panelUnavailable }
            let run = reportURL.deletingPathExtension().lastPathComponent.dropFirst("selftest-".count)
            let folder = reportURL.deletingLastPathComponent().appendingPathComponent("renders-\(run)")
            try gate.check()
            try png.write(to: folder.appendingPathComponent("\(name).png"), options: .atomic)
            try dismiss(session)
        }
        let passed = ratios.count == styles.count && ratios.values.allSatisfy { $0 >= 4.5 }
        ratios["captures"] = Double(ratios.count)
        ratios["allowedWindowsPerCapture"] = 2
        try record(compareGlass ? "glassComparison" : "livePanelRenders", passed, ratios)
    }
}
#endif
