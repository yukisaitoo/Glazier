import SpaceSwitching
import Testing

@Suite struct SpaceJumpPolicyTests {
    @Test func aJumpEndsWhenTheSpaceChangeIsAnnounced() {
        var policy = SpaceJumpPolicy()
        #expect(policy.effect(of: .switched) == .startTimer(1))
        #expect(policy.effect(of: .spaceChanged) == .finish(.announced))
    }

    @Test func aJumpEndsOnItsTimerWhenNothingIsAnnounced() {
        var policy = SpaceJumpPolicy()
        _ = policy.effect(of: .switched)
        #expect(policy.effect(of: .timerFired(1)) == .finish(.timedOut))
    }

    @Test func aJumpEndsOnlyOnce() {
        var policy = SpaceJumpPolicy()
        _ = policy.effect(of: .switched)
        _ = policy.effect(of: .spaceChanged)
        #expect(policy.effect(of: .timerFired(1)) == nil)
        #expect(policy.effect(of: .spaceChanged) == nil)
    }

    @Test func aSpaceChangeWithNoJumpUnderWayIsNothing() {
        var policy = SpaceJumpPolicy()
        #expect(policy.effect(of: .spaceChanged) == nil)
        #expect(policy.effect(of: .timerFired(1)) == nil)
    }

    @Test func aNewerJumpIsNotEndedByTheOlderOnesTimer() {
        var policy = SpaceJumpPolicy()
        _ = policy.effect(of: .switched)
        #expect(policy.effect(of: .switched) == .startTimer(2))
        #expect(policy.effect(of: .timerFired(1)) == nil)
        #expect(policy.effect(of: .timerFired(2)) == .finish(.timedOut))
    }

    @Test func theUsersOwnSwitchEndsAJumpWithNoFocus() {
        var policy = SpaceJumpPolicy()
        _ = policy.effect(of: .switched)
        #expect(policy.effect(of: .cancelled) == nil)
        #expect(policy.effect(of: .spaceChanged) == nil)
        #expect(policy.effect(of: .timerFired(1)) == nil)
    }
}
