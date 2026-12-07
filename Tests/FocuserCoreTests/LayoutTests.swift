import CoreGraphics
import Dispatch
import Testing
import FocuserCore

private let desktop = CGRect(x: -1440, y: 120, width: 1280, height: 900)
private let square = CGSize(width: 100, height: 100)

@Test func oneWindowHasPictureBelowCaptionAndCentredPanel() throws {
    let layout = PanelLayout(windowSizes: [.init(width: 800, height: 400)], visibleFrame: desktop)
    let tile = try #require(layout.tiles.first)
    #expect(layout.pictureHeight == 128)
    #expect(tile.row == 0)
    #expect(tile.frame == CGRect(x: 28, y: 28, width: 272, height: 166))
    #expect(tile.caption == CGRect(x: 36, y: 36, width: 256, height: 22))
    #expect(tile.picture == CGRect(x: 36, y: 62, width: 256, height: 128))
    #expect(tile.picture.insetBy(dx: -4, dy: -4).minY == tile.caption.maxY)
    #expect(PanelLayout.iconSize == 20)
    #expect(layout.contentSize == CGSize(width: 328, height: 222))
    #expect(layout.panelFrame.midX == desktop.midX && layout.panelFrame.midY == desktop.midY)
    #expect(layout.panelFrame.size == layout.contentSize)
    let other = PanelLayout(windowSizes: [.init(width: 800, height: 400)], visibleFrame: desktop.offsetBy(dx: 1600, dy: -210))
    #expect(other.panelFrame == layout.panelFrame.offsetBy(dx: 1600, dy: -210))
    #expect(other.tiles[0].frame == tile.frame)
}

@Test func centredRowsAndAspectLimits() {
    let screen = CGRect(x: 0, y: 0, width: 500, height: 1000)
    let sizes = [CGSize(width: 10000, height: 1), square, CGSize(width: 1, height: 10000), square]
    let layout = PanelLayout(windowSizes: sizes, preferredPictureHeight: 100, visibleFrame: screen)
    #expect(layout.tiles.map(\.row) == [0, 1, 1, 1])
    #expect(abs(layout.tiles[0].picture.width - 220) < 1e-8)
    #expect(layout.tiles[2].picture.width == 60)
    for row in [0, 1] {
        let tiles = layout.tiles.filter { $0.row == row }
        #expect(abs(tiles[0].frame.minX - (layout.contentSize.width - tiles.last!.frame.maxX)) < 1e-8)
        for (left, right) in zip(tiles, tiles.dropFirst()) { #expect(abs(right.frame.minX - left.frame.maxX - 8) < 1e-8) }
    }
    #expect(layout.tiles[2].frame.minY == layout.tiles[0].frame.maxY + 8)
    #expect(screen.contains(layout.panelFrame))
}

@Test func shrinkToLargestWholePointAndPreserveFloorOverflow() {
    // One row gives 200 × .85 - 56 panel inset - 38 tile chrome = 76 picture points.
    let measured = PanelLayout(windowSizes: [square], preferredPictureHeight: 160,
                               visibleFrame: .init(x: 0, y: 0, width: 1000, height: 200))
    #expect(measured.pictureHeight == 76)
    #expect(measured.contentSize.height == 170)
    let packed = PanelLayout(windowSizes: Array(repeating: square, count: 5), preferredPictureHeight: 200,
                             visibleFrame: .init(x: 0, y: 0, width: 500, height: 400))
    #expect(packed.pictureHeight == 100)
    #expect(packed.tiles.map(\.row) == [0, 0, 0, 1, 1])
    let screen = CGRect(x: 10, y: 30, width: 120, height: 100)
    let many = PanelLayout(windowSizes: Array(repeating: square, count: 100), visibleFrame: screen)
    #expect(many.pictureHeight == 40 && many.tiles.count == 100)
    #expect(many.contentSize.height > many.panelFrame.height && many.panelFrame.height == 85)
    #expect(many.tiles.last?.frame.maxY == many.contentSize.height - 28)
    #expect(PanelLayout(windowSizes: [], visibleFrame: desktop).tiles.isEmpty)
}

@Test func nearestTileInAdjacentRowAndStableTie() {
    // With 300 inner points, two 116-point tiles fit per row. The final single
    // tile is centred exactly between the two above it.
    let layout = PanelLayout(windowSizes: Array(repeating: square, count: 5), preferredPictureHeight: 100,
                             visibleFrame: .init(x: 0, y: 0, width: 396, height: 900))
    var s = Selection(order: Array(0..<5), current: nil, direction: .next)
    #expect(layout.tiles.map(\.row) == [0, 0, 1, 1, 2])
    s.move(.above, layout: layout); #expect(s.selected == 0)
    s.move(.previous, layout: layout); #expect(s.selected == 4)
    s.move(.below, layout: layout); #expect(s.selected == 4)
    s.move(.above, layout: layout); #expect(s.selected == 2)
    s.hover(1); s.move(.below, layout: layout); #expect(s.selected == 3)
    s.move(.below, layout: layout); #expect(s.selected == 4)
    s.move(.next, layout: layout); #expect(s.selected == 0)
    s.hover(99); #expect(s.selected == 0)

    let variable = PanelLayout(windowSizes: [.init(width: 60, height: 100), .init(width: 200, height: 100),
                                              square, square, square], preferredPictureHeight: 100,
                               visibleFrame: .init(x: 0, y: 0, width: 476, height: 900))
    // Rows of two and three tiles. The wide tile's centre is closest to
    // the middle tile below, even though the rightmost tile is also underneath it.
    #expect(variable.tiles.map(\.row) == [0, 0, 1, 1, 1])
    s.hover(1); s.move(.below, layout: variable); #expect(s.selected == 3)
}

private func rowCounts(_ layout: PanelLayout) -> [Int] {
    Dictionary(grouping: layout.tiles, by: \.row).sorted { $0.key < $1.key }.map { $0.value.count }
}

@Test func tenSquaresAndEstimatedWindowShapes() {
    // Ratios estimated from the user's photo, in switcher order.
    let estimates = [1.40, 1.30, 1.35, 0.85, 1.50, 1.60, 1.20, 1.90, 1.40, 1.30]
    for ratios in [Array(repeating: 1.0, count: 10), estimates] {
        let widths = ratios.map { 100 * $0 + 16 }
        let firstNine = widths.prefix(9).reduce(0, +) + 8 * 8
        let screen = CGRect(x: 0, y: 0, width: (firstNine + 57) / 0.9, height: 900)
        let sizes = ratios.map { CGSize(width: $0 * 100, height: 100) }
        let layout = PanelLayout(windowSizes: sizes, preferredPictureHeight: 100, visibleFrame: screen)
        #expect(rowCounts(layout) == [5, 5])
        #expect(layout.pictureHeight == 100)
        #expect(layout.tiles.map { Double($0.frame.width) } == widths)
        let widest = max(widths.prefix(5).reduce(0, +), widths.suffix(5).reduce(0, +)) + 4 * 8
        #expect(abs(Double(layout.contentSize.width) - (widest + 56)) < 1e-8)
        #expect(layout.contentSize.width <= screen.width * 0.9)
        let one = PanelLayout(windowSizes: Array(sizes.prefix(9)), preferredPictureHeight: 100, visibleFrame: screen)
        #expect(rowCounts(one) == [9])
        #expect(one.contentSize == CGSize(width: firstNine + 56, height: 194))
        #expect(one.tiles.first?.frame.minX == 28 && one.tiles.last?.frame.maxX == one.contentSize.width - 28)
    }
}

@Test func widthDecidesWhichRowGetsExtraWindows() {
    let sizes = [220, 220, 60, 60, 60, 60, 60].map { CGSize(width: $0, height: 100) }
    let screen = CGRect(x: 0, y: 0, width: 800, height: 900)
    let layout = PanelLayout(windowSizes: sizes, preferredPictureHeight: 100, visibleFrame: screen)
    #expect(rowCounts(layout) == [2, 5])
    #expect(rowCounts(PanelLayout(windowSizes: sizes.reversed(), preferredPictureHeight: 100, visibleFrame: screen)) == [5, 2])

    var selection = Selection(order: Array(0..<7), current: 0, direction: .next)
    selection.move(.below, layout: layout); #expect(selection.selected == 5)
    selection.move(.above, layout: layout); #expect(selection.selected == 1)
    selection.move(.next); #expect(selection.selected == 2)
    selection.move(.previous); #expect(selection.selected == 1)
    selection.hover(0); selection.move(.previous); #expect(selection.selected == 6)
    selection.move(.next); #expect(selection.selected == 0)
}

@Test func threeRowsMinimizeSpreadBeforeFavoringTheTopRow() {
    let sizes = [50, 50, 50, 50, 100, 150, 100].map { CGSize(width: $0, height: 80) }
    let layout = PanelLayout(windowSizes: sizes, preferredPictureHeight: 80,
                             visibleFrame: CGRect(x: 0, y: 0, width: 400, height: 1000))
    // Both 3+2+2 and 4+2+1 have a 290-point widest row. The shortest rows
    // measure 190 and 116 respectively.
    #expect(rowCounts(layout) == [3, 2, 2])
    #expect(layout.contentSize.width == 346)
}

@Test func aSingleVeryWideWindowKeepsItsOwnRow() {
    let sizes = [square, square, CGSize(width: 10000, height: 1), square]
    let layout = PanelLayout(windowSizes: sizes, preferredPictureHeight: 100,
                             visibleFrame: CGRect(x: 0, y: 0, width: 350, height: 1000))
    #expect(layout.pictureHeight == 100)
    #expect(rowCounts(layout) == [2, 1, 1])
    #expect(abs(layout.tiles[2].picture.width - 220) < 1e-8)
    #expect(layout.contentSize.width <= 315)
}

@Test func layoutTimingFor100Windows() {
    let sizes = (0..<100).map { i -> CGSize in
        let width = 260 + (i * 47) % 920
        let height = 300 + (i * 31) % 650
        return CGSize(width: width, height: height)
    }
    let screen = CGRect(x: 0, y: 0, width: 1728, height: 1050)
    let iterations = 300
    let start = DispatchTime.now().uptimeNanoseconds
    var tileCount = 0
    for _ in 0..<iterations {
        let layout = PanelLayout(windowSizes: sizes, visibleFrame: screen)
        tileCount += layout.tiles.count
    }
    let meanMs = Double(DispatchTime.now().uptimeNanoseconds - start) / 1e6 / Double(iterations)
    print("100-window layout, \(iterations) iterations, mean \(meanMs) ms")
    #expect(tileCount == 100 * iterations)
    #expect(meanMs < 1)
}

@Test func iconTilesHaveFixedGeometryAndOneRowWhenTheyFit() {
    let sizes = [square, CGSize(width: 1200, height: 200)]
    let layout = PanelLayout(windowSizes: sizes, preferredPictureHeight: 200, showPictures: false, visibleFrame: desktop)
    #expect(layout.pictureHeight == 0)
    #expect(rowCounts(layout) == [2])
    #expect(layout.contentSize == CGSize(width: 256, height: 156))
    for tile in layout.tiles {
        #expect(tile.frame.size == CGSize(width: 96, height: 100))
        #expect(tile.icon.size == CGSize(width: 64, height: 64))
        #expect(tile.caption.size == CGSize(width: 88, height: 16))
        #expect(tile.caption.midX == tile.frame.midX && tile.icon.midX == tile.frame.midX)
        #expect(tile.icon.minY == tile.frame.minY + 8 && tile.caption.minY == tile.icon.maxY + 4)
        #expect(tile.icon.insetBy(dx: -4, dy: -4).maxY == tile.caption.minY)
        #expect(tile.picture.isEmpty)
    }
}

@Test func iconTilesBalanceWrappedRowsAndScrollWhenNeeded() {
    let layout = PanelLayout(windowSizes: Array(repeating: square, count: 10), showPictures: false,
                             visibleFrame: CGRect(x: 0, y: 0, width: 1080, height: 230))
    #expect(rowCounts(layout) == [5, 5])
    #expect(layout.contentSize == CGSize(width: 568, height: 264))
    #expect(layout.panelFrame.height == 230 * 0.85)
    #expect(layout.tiles[5].frame.minY == layout.tiles[0].frame.maxY + 8)
    #expect(layout.tiles[0].frame.minX == layout.tiles[5].frame.minX)
}
