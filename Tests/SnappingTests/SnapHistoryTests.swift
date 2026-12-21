import CoreGraphics
@testable import Snapping
import Testing

struct SnapHistoryTests {
    private let left = CGRect(x: 0, y: 0, width: 840, height: 1050)
    private let wide = CGRect(x: 0, y: 0, width: 1120, height: 1050)

    @Test func aWindowNeverSnappedHasNoLastSnap() {
        #expect(SnapHistory().last(of: 7, nowAt: left) == nil)
    }

    @Test func aSnapIsRememberedWhileTheWindowStaysWhereItWasLeft() {
        let history = SnapHistory()
        history.record(.leftHalf, endingAt: left, for: 7)
        #expect(history.last(of: 7, nowAt: left) == SnapHistory.Entry(layout: .leftHalf, frame: left, count: 1))
        #expect(history.last(of: 8, nowAt: left) == nil)
    }

    @Test func theSameLayoutAgainCountsUpAndAnotherLayoutStartsAtOne() {
        let history = SnapHistory()
        history.record(.leftHalf, endingAt: left, for: 7)
        history.record(.leftHalf, endingAt: wide, for: 7)
        #expect(history.last(of: 7, nowAt: wide)?.count == 2)
        history.record(.rightHalf, endingAt: left, for: 7)
        #expect(history.last(of: 7, nowAt: left) == SnapHistory.Entry(layout: .rightHalf, frame: left, count: 1))
    }

    @Test func aWindowThatMovedSinceIsForgotten() {
        let history = SnapHistory()
        history.record(.leftHalf, endingAt: left, for: 7)
        #expect(history.last(of: 7, nowAt: left.offsetBy(dx: 1, dy: 0)) == nil)
        // Moving it back by hand does not bring the snap back.
        #expect(history.last(of: 7, nowAt: left) == nil)
    }

    @Test func aWindowThatChangedSizeSinceIsForgotten() {
        let history = SnapHistory()
        history.record(.leftHalf, endingAt: left, for: 7)
        #expect(history.last(of: 7, nowAt: left.insetBy(dx: 0, dy: 1)) == nil)
    }

    @Test func windowsThatAreGoneAreForgotten() {
        let history = SnapHistory()
        history.record(.leftHalf, endingAt: left, for: 7)
        history.record(.fill, endingAt: wide, for: 8)
        history.keep(only: [8])
        #expect(history.last(of: 7, nowAt: left) == nil)
        #expect(history.last(of: 8, nowAt: wide) != nil)
    }
}
