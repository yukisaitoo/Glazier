import AppKit
import DesktopModel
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

    /// Tiles whose windows have the shapes of `SwitcherSample`'s, with their pictures or still waiting for them.
    private func pictured(_ count: Int, captured: Bool) -> [TileContent] {
        let sizes = [CGSize(width: 1280, height: 800), CGSize(width: 720, height: 900), CGSize(width: 480, height: 320)]
        return contents(count).enumerated().map { index, content in
            let size = sizes[index % sizes.count]
            let capture = captured ? SwitcherSample.picture(of: size, tint: CGFloat(index % 5) / 4) : nil
            return TileContent(
                windowID: content.windowID, title: content.title, icon: content.icon,
                picture: SwitcherPresenter.picture(capture, windowSize: size, awaitsPictures: true), capture: capture,
                isDimmed: content.isDimmed, buttons: content.buttons)
        }
    }

    private func contents(_ count: Int) -> [TileContent] {
        let apps: [(String, NSColor)] = [
            ("Budget 2027.numbers", .systemGreen), ("Inbox (3)", .systemBlue), ("Glazier: README.md", .systemOrange),
            ("A very long window title that cannot fit the tile it is shown in", .systemPurple), ("Terminal", .darkGray)
        ]
        return (0..<count).map { index in
            let (title, color) = apps[index % apps.count]
            // The third window is a dialog that can only be closed, the fifth offers no button at all.
            let buttons: [DesktopWindow.Command] = index == 2 ? [.close] : index == 4 ? [] : DesktopWindow.Command.allCases
            return TileContent(
                windowID: CGWindowID(100 + index), title: title, icon: icon(color), picture: .icon, isDimmed: index % 4 == 3,
                appName: index == 1 ? "Mail" : nil, badge: index == 1 ? "3" : index == 5 ? "128" : nil, buttons: buttons,
                isMinimized: index % 4 == 3)
        }
    }

    /// The panel drawn offscreen, in light and in dark, for telling two states of it apart.
    private func renders(
        of contents: [TileContent], selected: Int? = nil, hovered: Int? = nil, button: DesktopWindow.Command? = nil
    ) throws -> [Data] {
        try [NSAppearance.Name.aqua, .darkAqua].map { appearance in
            let view = TileGridView()
            let size = view.show(contents, TileStyle(metrics: metrics, isDark: appearance == .darkAqua, scale: 2))
            view.select(selected, scrollsIntoView: true)
            view.hover(hovered, button: button)
            let bitmap = try #require(OffscreenRenderer.render(view, size: size, appearance: appearance))
            return try #require(bitmap.representation(using: .png, properties: [:]))
        }
    }

    private func areAllDifferent(_ some: [Data], _ others: [Data]) -> Bool { zip(some, others).allSatisfy { $0 != $1 } }

    /// The presenter stops bringing the selected tile into view then, so a picture that lands does not undo the scroll.
    @Test func onlyTheUsersOwnScrollingCounts() throws {
        let view = TileGridView()
        _ = view.show(contents(60), TileStyle(metrics: metrics, isDark: false, scale: 2))
        view.select(59, scrollsIntoView: true)
        #expect(view.scrollOffset > 0 && !view.isScrolledByUser)
        func views(in view: NSView) -> [NSView] { [view] + view.subviews.flatMap(views) }
        let scrollView = try #require(views(in: view).first { $0 is NSScrollView })
        NotificationCenter.default.post(name: NSScrollView.didLiveScrollNotification, object: scrollView)
        #expect(view.isScrolledByUser)
        view.followSelection()
        #expect(!view.isScrolledByUser)
    }

    @Test func itOpensOnTheFirstTilesWhereverItWasLeft() {
        let view = TileGridView()
        view.show(contents(40), TileStyle(metrics: metrics, isDark: false, scale: 2))
        view.select(39, scrollsIntoView: true)
        #expect(view.scrollOffset > 0)
        view.scrollToTop()
        #expect(view.scrollOffset == 0 && view.tilesInView.first == 0)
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
        let before = view.tiles.map(ObjectIdentifier.init)
        view.show(contents(2), TileStyle(metrics: metrics, isDark: false, scale: 2))
        #expect(view.grid.frames.count == 2 && view.grid.rows == [[0, 1]])
        #expect(view.tiles.map(ObjectIdentifier.init) == before)
        #expect(view.tiles.map(\.isHidden) == (0..<9).map { $0 >= 2 })
    }

    @Test func theSamePanelIsDrawnTheSameEveryTime() throws {
        #expect(try renders(of: contents(7), selected: 1) == renders(of: contents(7), selected: 1))
    }

    /// The fifth tile has no buttons, which change colour on a selected or hovered tile and would hide a highlight
    /// that is not drawn.
    @Test func theSelectedTileIsHighlighted() throws {
        #expect(areAllDifferent(try renders(of: contents(7), selected: 4), try renders(of: contents(7))))
    }

    @Test func theTileUnderThePointerIsLit() throws {
        let plain = try renders(of: contents(7), selected: 1)
        #expect(areAllDifferent(try renders(of: contents(7), selected: 1, hovered: 4), plain))
    }

    @Test func aTileShowsItsWindowsPictureOnceThereIsOne() throws {
        #expect(areAllDifferent(try renders(of: pictured(7, captured: true)), try renders(of: pictured(7, captured: false))))
    }

    @Test func aTileIsAsWideAsItsPictureNeeds() {
        let view = TileGridView()
        view.show(pictured(3, captured: true), TileStyle(metrics: metrics, isDark: false, scale: 2))
        let widths = view.grid.frames.map(\.width)
        // A wide window, a tall one and a small one: the wide one's tile is the widest.
        #expect(widths[0] > widths[1])
        view.show(pictured(3, captured: false), TileStyle(metrics: metrics, isDark: false, scale: 2))
        // Waiting for its picture, a tile already has the width the picture will need.
        #expect(view.grid.frames.map(\.width) == widths)
    }

    @Test func theTilesInViewAreTheOnesTheScrollViewShows() {
        let view = TileGridView()
        view.show(contents(40), TileStyle(metrics: metrics, isDark: false, scale: 2))
        let first = view.tilesInView
        #expect(first.first == 0 && first.count < 40)
        view.select(39, scrollsIntoView: true)
        #expect(view.tilesInView.contains(39) && !view.tilesInView.contains(0))
    }

    @Test func eachTilesButtonsAreWhereItsLayoutPutsThem() {
        let view = TileGridView()
        view.show(contents(5), TileStyle(metrics: metrics, isDark: false, scale: 2))
        let buttons = view.map.tiles.map(\.buttons)
        #expect(buttons.map(\.count) == [3, 3, 1, 3, 0])
        #expect(buttons[1].map(\.command) == [.close, .toggleMinimized, .toggleFullScreen])
        let tile = view.grid.frames[1]
        #expect(buttons[1][0].frame.origin == CGPoint(x: tile.minX + 10, y: tile.minY + 13))
        #expect(buttons[1].allSatisfy { tile.contains($0.frame) })
    }

    /// The hover and the click tap both ask this map, so a tile lights up exactly where a click would take it.
    @Test func theMapFindsATileWhereItShowsOnceTheListIsScrolled() throws {
        let view = TileGridView()
        view.show(contents(40), TileStyle(metrics: metrics, isDark: false, scale: 2))
        view.select(39, scrollsIntoView: true)
        let (last, viewport) = (view.grid.frames[39], view.viewport)
        let shown = last.offsetBy(dx: viewport.minX, dy: viewport.minY - view.scrollOffset)
        #expect(viewport.contains(shown))
        #expect(view.map.place(of: CGPoint(x: shown.midX, y: shown.midY)) == .tile(139))
        let close = try #require(view.map.tiles[39].buttons.first?.frame)
            .offsetBy(dx: viewport.minX, dy: viewport.minY - view.scrollOffset)
        #expect(view.map.place(of: CGPoint(x: close.midX, y: close.midY)) == .button(.close, 139))
        #expect(view.map.place(of: CGPoint(x: viewport.minX / 2, y: shown.midY)) == .panel)
    }

    /// The tile's buttons are in colour in both, so only the symbol differs.
    @Test func theButtonUnderThePointerShowsItsSymbol() throws {
        let onTheTile = try renders(of: contents(7), selected: 1, hovered: 3)
        #expect(areAllDifferent(try renders(of: contents(7), selected: 1, hovered: 3, button: .close), onTheTile))
    }

    @Test func aTitleCutShortAndEveryWindowButtonHaveATooltip() {
        let view = TileGridView()
        view.show(contents(5), TileStyle(metrics: metrics, isDark: false, scale: 2))
        let texts = view.toolTips.map { $0.text as String }
        // Of the five titles only the long ones are cut short. The buttons: three, three, one, three, none.
        #expect(texts.contains("A very long window title that cannot fit the tile it is shown in"))
        #expect(!texts.contains("Terminal") && !texts.contains("Inbox (3)"))
        #expect(texts.filter { $0 == "Close Window" }.count == 4)
        #expect(texts.filter { $0 == "Enter Full Screen" }.count == 3)
        // The fourth window is minimised, and its yellow button brings it back.
        #expect(texts.filter { $0 == "Minimize Window" }.count == 2)
        #expect(texts.filter { $0 == "Restore Window" }.count == 1)
        #expect(view.toolTips.allSatisfy { tip in view.grid.frames.contains { $0.contains(tip.rect) } })
    }

    @Test func voiceOverReadsTheAppAndItsUnreadCountAsHelp() {
        let view = TileGridView()
        view.show(contents(6), TileStyle(metrics: metrics, isDark: false, scale: 2))
        #expect(view.tileElements[1].accessibilityHelp() == "Mail, Red badge with number 3")
        #expect(view.tileElements[5].accessibilityHelp() == "Red badge with number 128")
        #expect(view.tileElements[0].accessibilityHelp() == "")
    }

    @Test func voiceOverIsGivenOneElementPerTileWithItsTitle() throws {
        let view = TileGridView()
        view.show(contents(3), TileStyle(metrics: metrics, isDark: false, scale: 2))
        view.select(1, scrollsIntoView: false)
        let elements = view.tileElements
        #expect(elements.prefix(3).map { $0.accessibilityLabel() } == ["Budget 2027.numbers", "Inbox (3)", "Glazier: README.md"])
        #expect(elements.prefix(3).map { $0.isAccessibilitySelected() } == [false, true, false])
        #expect(elements[1].frameInParent == view.grid.frames[1])
        view.show(contents(1), TileStyle(metrics: metrics, isDark: false, scale: 2))
        // Elements are reused, and only as many as there are tiles are handed to VoiceOver.
        #expect(view.tileElements.count == 3)
        let document = try #require(elements[0].accessibilityParent() as? NSView)
        let given = try #require(document.accessibilityChildren())
        #expect(given.count == 1 && given.first as? TileAccessibilityElement === elements[0])
    }

    @Test func theViewportIsTheGridInsideThePadding() {
        let view = TileGridView()
        let size = view.show(contents(40), TileStyle(metrics: metrics, isDark: false, scale: 2))
        let padding = SwitcherMetrics.panelPadding
        #expect(view.viewport == CGRect(x: padding, y: padding, width: size.width - 2 * padding, height: size.height - 2 * padding))
        #expect(view.scrollOffset == 0)
    }

    @Test func theTilesBelowTheOnesThatShowAreCounted() {
        let view = TileGridView()
        view.show(contents(40), TileStyle(metrics: metrics, isDark: false, scale: 2))
        // Rounding lets a sliver of the next row into view, which does not make it one that shows.
        let below = view.grid.frames.filter { $0.midY > view.viewport.height }.count
        #expect(below > 0 && view.moreText == "+\(below) more")
        view.select(39, scrollsIntoView: true)
        #expect(view.moreText == nil)
        view.show(contents(3), TileStyle(metrics: metrics, isDark: false, scale: 2))
        #expect(view.moreText == nil)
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
