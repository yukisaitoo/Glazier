import CoreGraphics
@testable import Snapping
import Testing

struct SnapHistoryTests {
    private let free = rect(200, 150, 700, 500)
    private let left = rect(0, 0, 840, 1050)
    private let wide = rect(0, 0, 1120, 1050)

    @Test func aWindowNeverSnappedHasNoLastSnap() {
        #expect(SnapHistory().last(of: 7, nowAt: left) == nil)
    }

    @Test func aSnapIsRememberedWhileTheWindowStaysWhereItWasLeft() {
        let history = SnapHistory()
        history.record(.leftHalf, endingAt: left, from: free, for: 7)
        #expect(history.last(of: 7, nowAt: left) == SnapHistory.Entry(layout: .leftHalf, frame: left, count: 1, sizeBefore: free.size))
        #expect(history.last(of: 8, nowAt: left) == nil)
    }

    @Test func theSameLayoutAgainCountsUpAndAnotherLayoutStartsAtOne() {
        let history = SnapHistory()
        history.record(.leftHalf, endingAt: left, from: free, for: 7)
        history.record(.leftHalf, endingAt: wide, from: left, for: 7)
        #expect(history.last(of: 7, nowAt: wide)?.count == 2)
        history.record(.rightHalf, endingAt: left, from: wide, for: 7)
        #expect(history.last(of: 7, nowAt: left)?.count == 1)
    }

    @Test func aWindowThatMovedSinceIsForgotten() {
        let history = SnapHistory()
        history.record(.leftHalf, endingAt: left, from: free, for: 7)
        #expect(history.last(of: 7, nowAt: left.offsetBy(dx: 1, dy: 0)) == nil)
        // Moving it back by hand does not bring the snap back.
        #expect(history.last(of: 7, nowAt: left) == nil)
    }

    @Test func aWindowThatChangedSizeSinceIsForgotten() {
        let history = SnapHistory()
        history.record(.leftHalf, endingAt: left, from: free, for: 7)
        #expect(history.last(of: 7, nowAt: left.insetBy(dx: 0, dy: 1)) == nil)
    }

    @Test func theSizeBeforeTheFirstSnapIsKeptThroughLaterOnes() {
        let history = SnapHistory()
        history.record(.leftHalf, endingAt: left, from: free, for: 7)
        history.record(.leftHalf, endingAt: wide, from: left, for: 7)
        history.record(.fill, endingAt: rect(0, 0, 1680, 1050), from: wide, for: 7)
        #expect(history.takeSizeBeforeSnap(of: 7, draggedFrom: rect(0, 0, 1680, 1050)) == free.size)
    }

    @Test func aSnapOfAWindowMovedByHandStartsFromTheSizeItHasThen() {
        let history = SnapHistory()
        history.record(.leftHalf, endingAt: left, from: free, for: 7)
        let moved = rect(300, 300, 900, 600)
        history.record(.rightHalf, endingAt: rect(840, 0, 840, 1050), from: moved, for: 7)
        #expect(history.takeSizeBeforeSnap(of: 7, draggedFrom: rect(840, 0, 840, 1050)) == moved.size)
    }

    @Test func theSizeIsGivenOnceAndOnlyToAWindowStillWhereItsSnapLeftIt() {
        let history = SnapHistory()
        history.record(.leftHalf, endingAt: left, from: free, for: 7)
        // The window server and Accessibility can be a point apart.
        #expect(history.takeSizeBeforeSnap(of: 7, draggedFrom: left.offsetBy(dx: 1, dy: -1)) == free.size)
        #expect(history.takeSizeBeforeSnap(of: 7, draggedFrom: left) == nil)
        history.record(.leftHalf, endingAt: left, from: free, for: 8)
        #expect(history.takeSizeBeforeSnap(of: 8, draggedFrom: left.offsetBy(dx: 40, dy: 0)) == nil)
        #expect(history.last(of: 8, nowAt: left) == nil)
    }

    /// Snapped with tab 7 in front, then used with tab 8 in front, and then with 7 again.
    @Test func aSnapCountsForTheWindowWhicheverTabIsInFront() {
        let history = SnapHistory()
        history.record(.leftHalf, endingAt: left, from: free, for: 7)
        #expect(history.last(of: 8, nowAt: left) == nil)
        #expect(history.last(of: 8, tabs: [7], nowAt: left)?.count == 1)
        history.record(.leftHalf, endingAt: wide, from: left, for: 8, tabs: [7])
        #expect(history.last(of: 7, tabs: [8], nowAt: wide)?.count == 2)
        #expect(history.takeSizeBeforeSnap(of: 7, tabs: [8], draggedFrom: wide) == free.size)
        #expect(history.last(of: 8, nowAt: wide) == nil)
    }

    /// The background tabs are those of every window of the app.
    @Test func aTabOfAnotherWindowKeepsItsSnap() {
        let history = SnapHistory()
        history.record(.fill, endingAt: wide, from: free, for: 9)
        history.record(.leftHalf, endingAt: left, from: free, for: 7, tabs: [9])
        #expect(history.takeSizeBeforeSnap(of: 7, tabs: [9], draggedFrom: left) == free.size)
        #expect(history.last(of: 9, nowAt: wide)?.layout == .fill)
    }

    @Test func aTabThatWasASnappedWindowElsewhereBringsNothing() {
        let history = SnapHistory()
        history.record(.rightHalf, endingAt: rect(840, 0, 840, 1050), from: free, for: 8)
        #expect(history.last(of: 7, tabs: [8], nowAt: left) == nil)
        history.record(.leftHalf, endingAt: left, from: wide, for: 7, tabs: [8])
        #expect(history.takeSizeBeforeSnap(of: 7, tabs: [8], draggedFrom: left) == wide.size)
    }

    @Test func aForgottenWindowHasNoLastSnap() {
        let history = SnapHistory()
        history.record(.leftHalf, endingAt: left, from: free, for: 7)
        history.forget(7)
        #expect(history.last(of: 7, nowAt: left) == nil)
    }

    @Test func windowsThatAreGoneAreForgotten() {
        let history = SnapHistory()
        history.record(.leftHalf, endingAt: left, from: free, for: 7)
        history.record(.fill, endingAt: wide, from: free, for: 8)
        history.keep(only: [8])
        #expect(history.last(of: 7, nowAt: left) == nil)
        #expect(history.last(of: 8, nowAt: wide) != nil)
    }
}
