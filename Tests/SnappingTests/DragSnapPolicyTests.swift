import CoreGraphics
import DesktopModel
@testable import Snapping
import Testing

struct DragSnapPolicyTests {
    private let display = DesktopDisplay(id: 1, frame: rect(0, 0, 1680, 1050), visibleFrame: rect(0, 0, 1680, 1050))
    private let press = DragSnapPolicy.Press(windowID: 7, frame: rect(300, 200, 700, 500), point: CGPoint(x: 600, y: 215))
    private let middle = CGPoint(x: 800, y: 500)
    private let leftEdge = CGPoint(x: 2, y: 500)
    private let topEdge = CGPoint(x: 800, y: 1)

    private func area(_ layout: SnapLayout) -> SnapArea { SnapArea(display: display, layout: layout) }

    /// Feeds the events to a new policy and returns the effects of each.
    private func run(_ events: [DragSnapPolicy.Event]) -> [[DragSnapPolicy.Effect]] {
        var policy = DragSnapPolicy()
        return events.map { policy.effects(of: $0, displays: [display]) }
    }

    @Test func aWindowDraggedToTheLeftEdgeShowsItsPreviewAndSnapsWhenLetGo() {
        let effects = run([
            .mouseDown(press), .dragged(middle, .none), .dragged(middle, .move), .dragged(leftEdge, .move),
            .dragged(leftEdge, .move), .mouseUp(leftEdge, .move)
        ])
        #expect(effects == [
            [], [], [.dragBegan(press)], [.showPreview(area(.leftHalf), under: 7)], [], [.hidePreview, .snap(7, area(.leftHalf))]
        ])
    }

    @Test func aWindowDraggedAndLetGoAwayFromAnyEdgeIsNotSnapped() {
        let effects = run([.mouseDown(press), .dragged(middle, .move), .mouseUp(middle, .move)])
        #expect(effects == [[], [.dragBegan(press)], []])
    }

    @Test func thePreviewFollowsThePointerFromAreaToAreaAndGoesWhenItLeaves() {
        let effects = run([
            .mouseDown(press), .dragged(leftEdge, .move), .dragged(CGPoint(x: 2, y: 100), .move),
            .dragged(middle, .move), .dragged(topEdge, .move), .mouseUp(middle, .move)
        ])
        #expect(effects == [
            [], [.dragBegan(press), .showPreview(area(.leftHalf), under: 7)], [.showPreview(area(.topHalf), under: 7)], [.hidePreview],
            [.showPreview(area(.fill), under: 7)], [.hidePreview]
        ])
    }

    @Test func theAreaIsWorkedOutAgainWhereTheButtonComesUp() {
        let effects = run([.mouseDown(press), .dragged(middle, .move), .mouseUp(topEdge, .move)])
        #expect(effects.last == [.snap(7, area(.fill))])
    }

    @Test func aQuickFlickToAnEdgeStillSnaps() {
        let effects = run([.mouseDown(press), .mouseUp(leftEdge, .move)])
        #expect(effects == [[], [.dragBegan(press), .snap(7, area(.leftHalf))]])
    }

    @Test func aClickWithoutMovingDoesNothing() {
        #expect(run([.mouseDown(press), .mouseUp(leftEdge, .none)]) == [[], []])
        #expect(run([.mouseDown(press), .dragged(leftEdge, .none), .mouseUp(leftEdge, .none)]) == [[], [], []])
    }

    @Test func aResizeNeverSnapsAndForgetsTheWindowsSnap() {
        let resize = DragSnapPolicy.Event.dragged(leftEdge, .resize)
        #expect(run([.mouseDown(press), resize, resize, .mouseUp(leftEdge, .resize)]) == [[], [.forgetSnap(7)], [], []])
        #expect(run([.mouseDown(press), .mouseUp(leftEdge, .resize)]) == [[], [.forgetSnap(7)]])
    }

    @Test func aPressOnNothingThatCanBeSnappedIsIgnored() {
        let effects = run([.mouseDown(nil), .dragged(leftEdge, .move), .mouseUp(leftEdge, .move)])
        #expect(effects == [[], [], []])
    }

    @Test func aMouseUpThatNeverCameIsClearedByTheNextMouseDown() {
        let effects = run([.mouseDown(press), .dragged(leftEdge, .move), .mouseDown(nil), .mouseUp(leftEdge, .move)])
        #expect(effects == [[], [.dragBegan(press), .showPreview(area(.leftHalf), under: 7)], [.hidePreview], []])
    }

    @Test func aFlickThatChangedTheWindowsSizeOnTheWayIsLeftAlone() {
        #expect(run([.mouseDown(press), .mouseUp(leftEdge, .moveWithNewSize)]) == [[], []])
    }

    @Test func eachDragStartsAfresh() {
        var policy = DragSnapPolicy()
        for _ in 0..<2 {
            #expect(policy.effects(of: .mouseDown(press), displays: [display]).isEmpty)
            let begun = policy.effects(of: .dragged(leftEdge, .move), displays: [display])
            #expect(begun == [.dragBegan(press), .showPreview(area(.leftHalf), under: 7)])
            #expect(policy.effects(of: .mouseUp(leftEdge, .move), displays: [display]) == [.hidePreview, .snap(7, area(.leftHalf))])
        }
    }
}
