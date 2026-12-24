import Testing
@testable import WindowTracking

struct RestoreHoldsTests {
    @Test func aRestoredWindowIsCapturedWhenItsAnimationIsOver() {
        var holds = RestoreHolds()
        let hold = holds.begin(1)
        #expect(holds.holds(1) && !holds.holds(2))
        #expect(holds.looked(hold, 1, isMinimized: false, isLastLook: false) == .capture)
        #expect(!holds.holds(1))
    }

    /// Minimized again, it is being drawn into the Dock, and its good picture stays.
    @Test func aWindowMinimizedAgainIsLookedAtTwiceAndNotCaptured() {
        var holds = RestoreHolds()
        let hold = holds.begin(1)
        #expect(holds.looked(hold, 1, isMinimized: true, isLastLook: false) == .lookAgain)
        #expect(holds.holds(1))
        #expect(holds.looked(hold, 1, isMinimized: true, isLastLook: true) == .letGo)
        #expect(!holds.holds(1))
    }

    @Test func theTimerOfAnEarlierRestoreDoesNotEndALaterHold() {
        var holds = RestoreHolds()
        let first = holds.begin(1), second = holds.begin(1)
        #expect(!holds.isCurrent(first, 1))
        #expect(holds.looked(first, 1, isMinimized: false, isLastLook: false) == nil)
        #expect(holds.holds(1))
        #expect(holds.looked(second, 1, isMinimized: false, isLastLook: false) == .capture)
    }

    @Test func aWindowThatWentIsForgotten() {
        var holds = RestoreHolds()
        let hold = holds.begin(1)
        holds.forget(1)
        #expect(!holds.holds(1) && holds.looked(hold, 1, isMinimized: false, isLastLook: true) == nil)
    }
}
