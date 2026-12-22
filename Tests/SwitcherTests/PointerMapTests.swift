import CoreGraphics
@testable import Switcher
import Testing

@Suite struct PointerMapTests {
    /// A panel at (100, 200) with 20 of padding, showing 300 by 100 of a grid that holds two rows of two tiles.
    private func map(scrolledBy offset: CGFloat = 0) -> PointerMap {
        PointerMap(
            isOpen: true, panel: CGRect(x: 100, y: 200, width: 340, height: 140),
            viewport: CGRect(x: 120, y: 220, width: 300, height: 100), scrollOffset: offset,
            tiles: [
                .init(windowID: 1, frame: CGRect(x: 0, y: 0, width: 140, height: 100)),
                .init(windowID: 2, frame: CGRect(x: 150, y: 0, width: 140, height: 100)),
                .init(windowID: 3, frame: CGRect(x: 0, y: 110, width: 140, height: 100)),
                .init(windowID: 4, frame: CGRect(x: 150, y: 110, width: 140, height: 100))
            ])
    }

    @Test func aPointOnATileNamesItsWindow() {
        #expect(map().place(of: CGPoint(x: 130, y: 230)) == .tile(1))
        #expect(map().place(of: CGPoint(x: 400, y: 310)) == .tile(2))
    }

    @Test func thePaddingAndTheGapsAreThePanelAndNoTile() {
        #expect(map().place(of: CGPoint(x: 105, y: 205)) == .panel)
        #expect(map().place(of: CGPoint(x: 265, y: 250)) == .panel)
        #expect(map().place(of: CGPoint(x: 415, y: 250)) == .panel)
    }

    @Test func aPointOffThePanelIsOutside() {
        #expect(map().place(of: CGPoint(x: 99, y: 250)) == .outside)
        #expect(map().place(of: CGPoint(x: 250, y: 341)) == .outside)
    }

    @Test func scrollingBringsTheSecondRowUnderThePointer() {
        #expect(map(scrolledBy: 110).place(of: CGPoint(x: 130, y: 230)) == .tile(3))
        #expect(map(scrolledBy: 110).place(of: CGPoint(x: 400, y: 310)) == .tile(4))
    }

    @Test func aTileScrolledOutOfSightCannotBeHit() {
        // The second row begins at 330 on screen, below the viewport's end at 320 and inside the panel's padding.
        #expect(map().place(of: CGPoint(x: 130, y: 335)) == .panel)
    }

    @Test func aPointOnAWindowButtonNamesTheButtonAndScrollsWithItsTile() {
        var map = map()
        map.tiles[2].buttons = [.init(command: .toggleFullScreen, frame: CGRect(x: 10, y: 120, width: 14, height: 14))]
        // Scrolled by 110, the third tile's top left is at the viewport's.
        map.scrollOffset = 110
        #expect(map.place(of: CGPoint(x: 135, y: 235)) == .button(.toggleFullScreen, 3))
        #expect(map.place(of: CGPoint(x: 160, y: 235)) == .tile(3))
    }

    @Test func aClosedMapHasNothingOnIt() {
        var closed = map()
        closed.isOpen = false
        #expect(closed.place(of: CGPoint(x: 130, y: 230)) == .outside)
        #expect(PointerMap().place(of: .zero) == .outside)
    }
}
