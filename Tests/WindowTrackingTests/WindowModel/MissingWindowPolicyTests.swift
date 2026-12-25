import Testing
@testable import WindowTracking

struct MissingWindowPolicyTests {
    @Test func anAbsenceCountsOnlyWithTheScreenUnlockedAndTheSpaceStill() {
        #expect(MissingWindowPolicy.weight(isScreenLocked: false, spaceHeldStill: true) == .counts)
        #expect(MissingWindowPolicy.weight(isScreenLocked: false, spaceHeldStill: false) == .askAgainOnceTheSpaceSettles)
        #expect(MissingWindowPolicy.weight(isScreenLocked: true, spaceHeldStill: true) == .askAgainOnUnlock)
        #expect(MissingWindowPolicy.weight(isScreenLocked: true, spaceHeldStill: false) == .askAgainOnUnlock)
    }

    private func verdict(_ membership: SpaceMembershipObservation, appHidden: Bool = false) -> MissingWindowPolicy.Verdict {
        MissingWindowPolicy.verdict(membership, visibleSpaces: [1, 7], appHidden: appHidden)
    }

    @Test func aWindowTheListCoversIsClosed() {
        #expect(verdict(.known([7])) == .closed)
        #expect(verdict(.known([])) == .closed)
    }

    @Test func aWindowTheListDoesNotCoverIsKept() {
        #expect(verdict(.known([2])) == .keep)
        #expect(verdict(.unavailable) == .keep)
        #expect(verdict(.known([1]), appHidden: true) == .keep)
    }
}
