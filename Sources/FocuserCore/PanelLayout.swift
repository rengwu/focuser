import CoreGraphics

/// Tile rectangles use panel-content coordinates, with the origin at the upper left.
public struct PanelTile: Sendable {
    public let frame: CGRect
    public let caption: CGRect
    public let picture: CGRect
    public let row: Int
}

public struct PanelLayout: Sendable {
    public static let tileInset = 8.0
    public static let captionHeight = 20.0
    public static let iconSize = 16.0
    public static let gap = 8.0
    public static let panelInset = 14.0
    public static let minimumHeight = 40

    /// In the display coordinate system. Size is the viewport; content may scroll at the floor.
    public let panelFrame: CGRect
    public let contentSize: CGSize
    public let tiles: [PanelTile]
    public let pictureHeight: Int

    public init(windowSizes: [CGSize], preferredPictureHeight: Int = Settings.defaultPictureHeight, visibleFrame: CGRect) {
        guard !windowSizes.isEmpty, !visibleFrame.isNull, !visibleFrame.isInfinite,
              visibleFrame.origin.x.isFinite, visibleFrame.origin.y.isFinite,
              visibleFrame.size.width.isFinite, visibleFrame.size.height.isFinite,
              visibleFrame.size.width > 0, visibleFrame.size.height > 0 else {
            panelFrame = .zero; contentSize = .zero; tiles = []; pictureHeight = 0
            return
        }
        let widthLimit = visibleFrame.width * 0.9
        let heightLimit = visibleFrame.height * 0.85
        let innerWidth = max(0, widthLimit - 2 * Self.panelInset)
        let ratios = windowSizes.map { size -> Double in
            guard size.width > 0, size.height > 0, size.width.isFinite, size.height.isFinite else { return 1 }
            return min(2.2, max(0.6, size.width / size.height))
        }
        func tileHeight(_ h: Int) -> Double { Double(h) + Self.captionHeight + 2 * Self.tileInset }
        func contentHeight(_ rows: Int, _ h: Int) -> Double {
            2 * Self.panelInset + Double(rows) * tileHeight(h) + Double(rows - 1) * Self.gap
        }

        // Widths and row count are monotone in height. Count rows without allocating
        // geometry during the search, then place tiles once at the chosen height.
        func fits(_ h: Int) -> Bool {
            var width = 0.0, rows = 1
            for ratio in ratios {
                let tile = Double(h) * ratio + 2 * Self.tileInset
                if tile > innerWidth { return false }
                if width > 0 && width + Self.gap + tile > innerWidth {
                    rows += 1; width = 0
                }
                width += (width > 0 ? Self.gap : 0) + tile
            }
            return contentHeight(rows, h) <= heightLimit
        }

        let preferred = max(Self.minimumHeight, preferredPictureHeight)
        var height = preferred
        if !fits(preferred) {
            var low = Self.minimumHeight, high = preferred
            while low < high {
                let middle = high - (high - low) / 2
                if fits(middle) { low = middle } else { high = middle - 1 }
            }
            height = low
        }
        pictureHeight = height
        let widths = ratios.map { Double(height) * $0 + 2 * Self.tileInset }
        var rows: [(indices: Range<Int>, width: Double)] = []
        var start = 0, used = 0.0
        for (i, width) in widths.enumerated() {
            if i > start && used + Self.gap + width > innerWidth {
                rows.append((start..<i, used))
                start = i; used = 0
            }
            used += (i > start ? Self.gap : 0) + width
        }
        rows.append((start..<widths.count, used))
        let size = CGSize(width: (rows.map(\.width).max() ?? 0) + 2 * Self.panelInset,
                          height: contentHeight(rows.count, height))
        contentSize = size
        let viewport = CGSize(width: min(size.width, widthLimit), height: min(size.height, heightLimit))
        panelFrame = CGRect(x: visibleFrame.midX - viewport.width / 2, y: visibleFrame.midY - viewport.height / 2,
                            width: viewport.width, height: viewport.height)
        let fullHeight = tileHeight(height)
        var result: [PanelTile] = []
        result.reserveCapacity(widths.count)
        for (row, line) in rows.enumerated() {
            let y = Self.panelInset + Double(row) * (fullHeight + Self.gap)
            var x = (size.width - line.width) / 2
            for i in line.indices {
                let width = widths[i], inner = width - 2 * Self.tileInset
                let frame = CGRect(x: x, y: y, width: width, height: fullHeight)
                let caption = CGRect(x: x + Self.tileInset, y: y + Self.tileInset, width: inner, height: Self.captionHeight)
                let picture = CGRect(x: caption.minX, y: caption.maxY, width: inner, height: Double(height))
                result.append(PanelTile(frame: frame, caption: caption, picture: picture, row: row))
                x += width + Self.gap
            }
        }
        tiles = result
    }
}
