import Foundation
import Testing
@testable import WindowTracking

struct SpaceTransitionPolicyTests {
    /// Feeds each wake-up back in the order of its time, as the owner's timers do, and lists what came due and when.
    private func fire(_ wakeUps: [TimeInterval], on policy: inout SpaceTransitionPolicy) -> [String] {
        wakeUps.sorted().flatMap { wakeUp in policy.due(atWakeUp: wakeUp).map { "\($0) at \(String(format: "%.2f", wakeUp))" } }
    }

    @Test func oneSwitchSettlesAfterAQuarterSecondAndEndsAfterAHalf() {
        var policy = SpaceTransitionPolicy()
        let reaction = policy.spaceChanged(at: 10)
        #expect(reaction == .init(settleWakeUp: 10.25, endWakeUp: 10.5))
        #expect(policy.isInTransition(at: 10.49))
        #expect(!policy.isInTransition(at: 10.5))
        #expect(fire([reaction.settleWakeUp, reaction.endWakeUp], on: &policy) == ["settled at 10.25", "ended at 10.50"])
    }

    @Test func nothingIsInTransitionBeforeTheFirstSpaceChange() {
        var policy = SpaceTransitionPolicy()
        #expect(!policy.isInTransition(at: 10))
        #expect(policy.due(atWakeUp: 10).isEmpty)
    }

    @Test func theSpaceHeldStillOnlyWithNoChangeSinceTheStartAndNoneStillRunning() {
        var policy = SpaceTransitionPolicy()
        #expect(policy.heldStill(since: 9, at: 10))
        _ = policy.spaceChanged(at: 10)
        #expect(!policy.heldStill(since: 10.1, at: 10.4))
        #expect(!policy.heldStill(since: 9.9, at: 12))
        #expect(policy.heldStill(since: 10.1, at: 10.6))
        _ = policy.switchPosted(at: 20)
        #expect(!policy.heldStill(since: 19.9, at: 20.01))
        #expect(!policy.heldStill(since: 19.9, at: 22))
    }

    @Test func tenSwitchesInARowSettleOnce() {
        var policy = SpaceTransitionPolicy()
        var wakeUps = [TimeInterval]()
        for step in 0..<10 {
            let reaction = policy.spaceChanged(at: 10 + Double(step) * 0.06)
            wakeUps += [reaction.settleWakeUp, reaction.endWakeUp]
        }
        #expect(policy.isInTransition(at: 11.03))
        #expect(fire(wakeUps, on: &policy) == ["settled at 10.79", "ended at 11.04"])
    }

    @Test func theTwoNotificationsOfOneSwitchSettleOnce() {
        var policy = SpaceTransitionPolicy()
        let first = policy.spaceChanged(at: 10), second = policy.spaceChanged(at: 10.002)
        let wakeUps = [first.settleWakeUp, first.endWakeUp, second.settleWakeUp, second.endWakeUp]
        #expect(fire(wakeUps, on: &policy) == ["settled at 10.25", "ended at 10.50"])
    }

    @Test func aSecondSwitchAfterTheFirstSettledSettlesAgain() {
        var policy = SpaceTransitionPolicy()
        let first = policy.spaceChanged(at: 10)
        #expect(policy.due(atWakeUp: first.settleWakeUp) == [.settled])
        let second = policy.spaceChanged(at: 10.3)
        #expect(policy.due(atWakeUp: first.endWakeUp).isEmpty)
        #expect(fire([second.settleWakeUp, second.endWakeUp], on: &policy) == ["settled at 10.55", "ended at 10.80"])
    }

    @Test func aPostedSwitchStartsTheTransitionWithoutReadingOrSettling() {
        var policy = SpaceTransitionPolicy()
        let wakeUp = policy.switchPosted(at: 10)
        #expect(wakeUp == 11)
        #expect(policy.isInTransition(at: 10.9))
        #expect(policy.due(atWakeUp: 10.25).isEmpty)
    }

    @Test func aPostedSwitchThatIsNeverAnnouncedEndsByItselfAndSettlesNothing() {
        var policy = SpaceTransitionPolicy()
        let wakeUp = policy.switchPosted(at: 10)
        #expect(policy.due(atWakeUp: wakeUp) == [.ended])
        #expect(!policy.isInTransition(at: wakeUp))
    }

    @Test func theAnnouncementOfAPostedSwitchReplacesItsTimeout() {
        var policy = SpaceTransitionPolicy()
        let timeout = policy.switchPosted(at: 10)
        let reaction = policy.spaceChanged(at: 10.05)
        #expect(!policy.isInTransition(at: 10.55))
        #expect(fire([timeout, reaction.settleWakeUp, reaction.endWakeUp], on: &policy) == ["settled at 10.30", "ended at 10.55"])
    }
}
