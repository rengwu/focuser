import CoreGraphics

/// Tile rectangles use panel-content coordinates, with the origin at the upper left.
public struct PanelTile: Sendable {
    public let frame: CGRect
    public let caption: CGRect
    public let icon: CGRect
    public let picture: CGRect
    public let row: Int
}

public struct PanelLayout: Sendable {
    public static let tileInset = 8.0
    public static let selectionInset = 4.0
    public static let captionHeight = 22.0
    public static let iconSize = 20.0
    public static let largeIconSize = 64.0
    public static let iconTileSize = CGSize(width: 96, height: 100)
    public static let gap = 8.0
    public static let panelInset = 28.0
    public static let minimumHeight = 40

    /// In the display coordinate system. Size is the viewport; content may scroll at the floor.
    public let panelFrame: CGRect
    public let contentSize: CGSize
    public let tiles: [PanelTile]
    public let pictureHeight: Int

    public init(windowSizes: [CGSize], preferredPictureHeight: Int = Settings.defaultPictureHeight,
                showPictures: Bool = true, visibleFrame: CGRect) {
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
        let ratios = showPictures ? windowSizes.map { size -> Double in
            guard size.width > 0, size.height > 0, size.width.isFinite, size.height.isFinite else { return 1 }
            return min(2.2, max(0.6, size.width / size.height))
        } : []
        func tileHeight(_ h: Int) -> Double { Double(h) + Self.captionHeight + 2 * Self.tileInset }
        func contentHeight(_ rows: Int, tileHeight: Double) -> Double {
            2 * Self.panelInset + Double(rows) * tileHeight + Double(rows - 1) * Self.gap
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
            return contentHeight(rows, tileHeight: tileHeight(h)) <= heightLimit
        }

        let preferred = max(Self.minimumHeight, preferredPictureHeight)
        var height = preferred
        if showPictures && !fits(preferred) {
            var low = Self.minimumHeight, high = preferred
            while low < high {
                let middle = high - (high - low) / 2
                if fits(middle) { low = middle } else { high = middle - 1 }
            }
            height = low
        }
        pictureHeight = showPictures ? height : 0
        let fullHeight = showPictures ? tileHeight(height) : Self.iconTileSize.height
        let widths = showPictures ? ratios.map { Double(height) * $0 + 2 * Self.tileInset }
            : Array(repeating: Self.iconTileSize.width, count: windowSizes.count)
        var rows: [Row] = []
        var start = 0, used = 0.0
        for (i, width) in widths.enumerated() {
            if i > start && used + Self.gap + width > innerWidth {
                rows.append((start..<i, used))
                start = i; used = 0
            }
            used += (i > start ? Self.gap : 0) + width
        }
        rows.append((start..<widths.count, used))
        rows = Self.balancedRows(widths, greedy: rows, limit: innerWidth)
        let size = CGSize(width: (rows.map(\.width).max() ?? 0) + 2 * Self.panelInset,
                          height: contentHeight(rows.count, tileHeight: fullHeight))
        contentSize = size
        let viewport = CGSize(width: min(size.width, widthLimit), height: min(size.height, heightLimit))
        panelFrame = CGRect(x: visibleFrame.midX - viewport.width / 2, y: visibleFrame.midY - viewport.height / 2,
                            width: viewport.width, height: viewport.height)
        var result: [PanelTile] = []
        result.reserveCapacity(widths.count)
        for (row, line) in rows.enumerated() {
            let y = Self.panelInset + Double(row) * (fullHeight + Self.gap)
            var x = (size.width - line.width) / 2
            for i in line.indices {
                let width = widths[i], inner = width - 2 * Self.tileInset
                let frame = CGRect(x: x, y: y, width: width, height: fullHeight)
                let caption: CGRect, icon: CGRect, picture: CGRect
                if showPictures {
                    caption = CGRect(x: x + Self.tileInset, y: y + Self.tileInset, width: inner, height: Self.captionHeight)
                    icon = CGRect(x: caption.minX, y: caption.midY - Self.iconSize / 2, width: Self.iconSize, height: Self.iconSize)
                    picture = CGRect(x: caption.minX, y: caption.maxY + Self.selectionInset, width: inner, height: Double(height))
                } else {
                    icon = CGRect(x: frame.midX - Self.largeIconSize / 2, y: y + Self.tileInset,
                                  width: Self.largeIconSize, height: Self.largeIconSize)
                    caption = CGRect(x: x + 4, y: icon.maxY + 4, width: width - 8, height: 16)
                    picture = .zero
                }
                result.append(PanelTile(frame: frame, caption: caption, icon: icon, picture: picture, row: row))
                x += width + Self.gap
            }
        }
        tiles = result
    }

    private typealias Row = (indices: Range<Int>, width: Double)

    private static func balancedRows(_ widths: [Double], greedy: [Row], limit innerWidth: Double) -> [Row] {
        let count = greedy.count
        guard count > 1, count < widths.count else { return greedy }
        // The fit comparison and the accumulated row width can round a point
        // fraction differently at an exact boundary. Keep every original cut feasible.
        let limit = greedy.reduce(innerWidth) { $1.indices.count > 1 ? max($0, $1.width) : $0 }

        // Greedy packing from the front gives the latest possible cut after each
        // row. Packing from the back gives its earliest cut. Sum every candidate
        // left to right, just as we do when placing the tiles.
        func width(_ indices: Range<Int>) -> Double {
            var sum = widths[indices.lowerBound]
            var i = indices.lowerBound + 1
            while i < indices.upperBound {
                sum += gap + widths[i]
                i += 1
            }
            return sum
        }
        var cuts = [0...0] + greedy.map { $0.indices.upperBound...$0.indices.upperBound }
        var end = widths.count
        for row in (1..<count).reversed() {
            var start = end - 1
            while start > row && width((start - 1)..<end) <= limit { start -= 1 }
            cuts[row] = start...greedy[row].indices.lowerBound
            end = start
        }

        func candidates(row: Int, start: Int, visit: (Int, Double) -> Void) {
            let next = cuts[row + 1]
            let first = max(start + 1, next.lowerBound)
            guard first <= next.upperBound else { return }
            var used = width(start..<first)
            for end in first...next.upperBound {
                if end > first { used += gap + widths[end - 1] }
                // At the picture-height floor a single tile may overflow the viewport.
                if used > limit && end > start + 1 { break }
                visit(end, used)
            }
        }

        // First minimize the maximum row width. With that ceiling fixed, maximizing
        // the minimum row width minimizes the spread across the entire partition.
        func suffixScores(ceiling: Double?) -> [[Double]] {
            let empty = ceiling == nil ? Double.infinity : -Double.infinity
            var scores = cuts.map { Array(repeating: empty, count: $0.count) }
            scores[count][0] = ceiling == nil ? 0 : .infinity
            for row in (0..<count).reversed() {
                for start in cuts[row] {
                    var best = empty
                    candidates(row: row, start: start) { end, used in
                        let tail = scores[row + 1][end - cuts[row + 1].lowerBound]
                        if let ceiling {
                            if used <= ceiling { best = max(best, min(used, tail)) }
                        } else {
                            best = min(best, max(used, tail))
                        }
                    }
                    scores[row][start - cuts[row].lowerBound] = best
                }
            }
            return scores
        }
        let widest = suffixScores(ceiling: nil)[0][0]
        let narrowest = suffixScores(ceiling: widest)
        let floor = narrowest[0][0]
        var result: [Row] = []
        var start = 0
        for row in 0..<count {
            // The last feasible cut gives the heaviest earlier row on a tie.
            var choice: Row?
            candidates(row: row, start: start) { end, used in
                if used >= floor, used <= widest, narrowest[row + 1][end - cuts[row + 1].lowerBound] >= floor {
                    choice = (start..<end, used)
                }
            }
            guard let choice else { return greedy }
            result.append(choice)
            start = choice.indices.upperBound
        }
        return result
    }
}
