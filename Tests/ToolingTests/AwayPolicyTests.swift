@testable import AppShell
import Testing

@Suite struct AwayPolicyTests {
    private func verdict(quietFor seconds: Double, _ change: (inout AwayPolicy.Facts) -> Void = { _ in }) -> AwayPolicy.Verdict {
        var facts = AwayPolicy.Facts(secondsWithoutInput: seconds)
        change(&facts)
        return AwayPolicy.verdict(facts)
    }

    @Test func aWindowIsShownOnlyToAnEmptyChair() {
        #expect(verdict(quietFor: 25) == .show)
        #expect(verdict(quietFor: 5) == .wait)
        #expect(verdict(quietFor: 25) { $0.isAppInFullScreen = true } == .wait)
        #expect(verdict(quietFor: 25) { $0.isScreenLocked = true } == .wait)
    }

    @Test func theWaitEndsWithoutAWindowWhenSomebodyIsAlwaysThere() {
        #expect(verdict(quietFor: 5) { $0.secondsWaited = 600 } == .giveUp)
        #expect(verdict(quietFor: 25) { $0.secondsWaited = 600 } == .show)
    }

    @Test func givingUpNamesWhatWasInTheWay() {
        #expect(AwayPolicy.Facts(isAppInFullScreen: true, isScreenLocked: true).obstacle == "the screen was locked")
        #expect(AwayPolicy.Facts(isAppInFullScreen: true).obstacle == "an app was in full screen")
        #expect(AwayPolicy.Facts(secondsWithoutInput: 5).obstacle == "the Mac was in use")
    }
}
