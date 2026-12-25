import Testing
@testable import WindowTracking

struct MissingWindowPolicyTests {
    @Test func anAbsenceCountsOnlyWithTheScreenUnlockedAndTheSpaceStill() {
        #expect(MissingWindowPolicy.weight(isScreenLocked: false, spaceHeldStill: true) == .counts)
        #expect(MissingWindowPolicy.weight(isScreenLocked: false, spaceHeldStill: false) == .askAgainOnceTheSpaceSettles)
        #expect(MissingWindowPolicy.weight(isScreenLocked: true, spaceHeldStill: true) == .askAgainOnUnlock)
        #expect(MissingWindowPolicy.weight(isScreenLocked: true, spaceHeldStill: false) == .askAgainOnUnlock)
    }

    private func isClosed(_ membership: SpaceMembershipObservation, appHidden: Bool = false) -> Bool {
        MissingWindowPolicy.isClosed(membership, visibleSpaces: [1, 7], appHidden: appHidden)
    }

    @Test func aWindowTheListCoversIsClosed() {
        #expect(isClosed(.known([7])))
        #expect(isClosed(.known([])))
    }

    @Test func aWindowTheListDoesNotCoverIsKept() {
        #expect(!isClosed(.known([2])))
        #expect(!isClosed(.unavailable))
        #expect(!isClosed(.known([1]), appHidden: true))
    }
}
