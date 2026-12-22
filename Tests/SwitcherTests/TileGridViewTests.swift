import AppKit
@testable import Switcher
import Testing
import TestSupport

@MainActor
@Suite struct TileGridViewTests {
    private let metrics = SwitcherMetrics(
        size: .medium, displaySize: CGSize(width: 1680, height: 1050), physicalWidth: nil, titleHeight: 17)

    /// A flat rounded square, standing in for an app's icon.
    private func icon(_ color: NSColor) -> CGImage? {
        let image = NSImage(size: NSSize(width: 128, height: 128), flipped: false) { rect in
            color.setFill()
            NSBezierPath(roundedRect: rect.insetBy(dx: 8, dy: 8), xRadius: 26, yRadius: 26).fill()
            return true
        }
        return image.cgImage(forProposedRect: nil, context: nil, hints: nil)
    }

    private func contents(_ count: Int) -> [TileContent] {
        let apps: [(String, NSColor)] = [
            ("Budget 2027.numbers", .systemGreen), ("Inbox (3)", .systemBlue), ("Glazier: project/HANDOFF.md", .systemOrange),
            ("A very long window title that cannot fit the tile it is shown in", .systemPurple), ("Terminal", .darkGray)
        ]
        return (0..<count).map { index in
            let (title, color) = apps[index % apps.count]
            return TileContent(windowID: CGWindowID(100 + index), title: title, icon: icon(color), picture: .icon, isDimmed: index % 4 == 3)
        }
    }

    private func render(
        _ count: Int, selected: Int?, hovered: Int? = nil, appearance: NSAppearance.Name, name: String
    ) throws -> NSBitmapImageRep {
        let view = TileGridView()
        let size = view.show(contents(count), TileStyle(metrics: metrics, isDark: appearance == .darkAqua, scale: 2))
        view.select(selected, scrollsIntoView: true)
        view.hover(hovered)
        let bitmap = try #require(OffscreenRenderer.render(view, size: size, appearance: appearance))
        if let folder = ProcessInfo.processInfo.environment["GLAZIER_RENDER_DIR"] {
            try OffscreenRenderer.writePng(bitmap, to: URL(fileURLWithPath: folder).appendingPathComponent("\(name).png"))
        }
        return bitmap
    }

    @Test func thePanelGrowsWithTheTilesUntilTheRowIsFull() throws {
        let view = TileGridView()
        let one = view.show(contents(1), TileStyle(metrics: metrics, isDark: false, scale: 2))
        let three = view.show(contents(3), TileStyle(metrics: metrics, isDark: false, scale: 2))
        let many = view.show(contents(40), TileStyle(metrics: metrics, isDark: false, scale: 2))
        #expect(one.width < three.width && one.height == three.height)
        #expect(many.width <= metrics.maxGridWidth + 2 * SwitcherMetrics.panelPadding)
        #expect(many.height == metrics.maxGridHeight + 2 * SwitcherMetrics.panelPadding)
    }

    @Test func anEmptyListStillHasAPanel() {
        let view = TileGridView()
        let size = view.show([], TileStyle(metrics: metrics, isDark: false, scale: 2))
        #expect(size.width == 320 + 2 * SwitcherMetrics.panelPadding)
        #expect(view.grid.frames.isEmpty)
    }

    @Test func tilesAreReusedAndTheGridFollowsTheLastList() {
        let view = TileGridView()
        view.show(contents(9), TileStyle(metrics: metrics, isDark: false, scale: 2))
        #expect(view.grid.frames.count == 9 && view.grid.rows.count > 1)
        view.show(contents(2), TileStyle(metrics: metrics, isDark: false, scale: 2))
        #expect(view.grid.frames.count == 2 && view.grid.rows == [[0, 1]])
    }

    @Test func drawsTheTilesWithTheSelectedOneHighlighted() throws {
        for (name, appearance) in [("light", NSAppearance.Name.aqua), ("dark", .darkAqua)] {
            let bitmap = try render(7, selected: 1, appearance: appearance, name: "switcher-tiles-\(name)")
            #expect(bitmap.pixelsWide > 0)
        }
        _ = try render(0, selected: nil, appearance: .aqua, name: "switcher-empty-light")
    }

    @Test func drawsTheTileUnderThePointerLighterThanTheSelectedOne() throws {
        for (name, appearance) in [("light", NSAppearance.Name.aqua), ("dark", .darkAqua)] {
            let plain = try render(7, selected: 1, appearance: appearance, name: "switcher-tiles-\(name)")
            let hovered = try render(7, selected: 1, hovered: 3, appearance: appearance, name: "switcher-hover-\(name)")
            #expect(plain.tiffRepresentation != hovered.tiffRepresentation)
        }
    }

    @Test func theViewportIsTheGridInsideThePadding() {
        let view = TileGridView()
        let size = view.show(contents(40), TileStyle(metrics: metrics, isDark: false, scale: 2))
        let padding = SwitcherMetrics.panelPadding
        #expect(view.viewport == CGRect(x: padding, y: padding, width: size.width - 2 * padding, height: size.height - 2 * padding))
        #expect(view.scrollOffset == 0)
    }

    @Test func scrollingToATileIsReportedAndMovesTheOffset() {
        let view = TileGridView()
        view.show(contents(40), TileStyle(metrics: metrics, isDark: false, scale: 2))
        var reports = 0
        view.onScroll = { reports += 1 }
        view.select(39, scrollsIntoView: true)
        #expect(view.scrollOffset > 0)
        #expect(reports > 0)
    }
}
