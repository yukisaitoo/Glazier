import Testing
@testable import WindowTracking

struct MissingWindowPolicyTests {
    @Test func anAbsenceCountsOnlyWithTheScreenUnlockedAndTheSpaceStill() {
        #expect(MissingWindowPolicy.weight(isScreenLocked: false, spaceHeldStill: true) == .counts)
        #expect(MissingWindowPolicy.weight(isScreenLocked: false, spaceHeldStill: false) == .askAgainOnceTheSpaceSettles)
        #expect(MissingWindowPolicy.weight(isScreenLocked: true, spaceHeldStill: true) == .askAgainOnUnlock)
        #expect(MissingWindowPolicy.weight(isScreenLocked: true, spaceHeldStill: false) == .askAgainOnUnlock)
    }

    private func verdict(_ membership: SpaceMembershipObservation, appHidden: Bool = false,
                         isTabbed: Bool = false) -> MissingWindowPolicy.Verdict {
        MissingWindowPolicy.verdict(membership, visibleSpaces: [1, 7], appHidden: appHidden, isTabbed: isTabbed)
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

    /// A live background tab looks like a closed window: on no Space, in no list.
    @Test func aTabIsNeverJudgedByItsAbsenceAlone() {
        #expect(verdict(.known([]), isTabbed: true) == .askTheTabGroup)
        #expect(verdict(.known([1]), isTabbed: true) == .askTheTabGroup)
        #expect(verdict(.known([]), appHidden: true, isTabbed: true) == .keep)
    }

    @Test func aGroupIsCoveredByAMemberOnAVisibleSpace() {
        func covers(_ members: [SpaceMembershipObservation], isBackstop: Bool = false) -> Bool {
            MissingWindowPolicy.listCoversGroup(members, visibleSpaces: [1], isBackstop: isBackstop)
        }
        #expect(covers([.known([]), .known([1])]))
        #expect(!covers([.known([]), .known([2])], isBackstop: true))
        #expect(!covers([.known([]), .unavailable], isBackstop: true))
        #expect(!covers([.known([]), .known([])]))
        #expect(covers([.known([]), .known([])], isBackstop: true))
    }
}
