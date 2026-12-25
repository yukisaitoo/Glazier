import Testing
@testable import WindowTracking

struct OriginSpacePolicyTests {
    /// Spaces 1 and 2 on the first display with 1 showing, 5 and 6 on the second with 5 showing.
    private func leavesSpaceOne(for target: [UInt64]) -> Bool {
        OriginSpacePolicy.leaves(1, for: target, visible: [1, 5], displays: [[1, 2], [5, 6]])
    }

    @Test func aWindowOnAHiddenSpaceOfTheSameDisplayLeavesTheSpace() {
        #expect(leavesSpaceOne(for: [2]))
    }

    @Test func aWindowAlreadyOnScreenLeavesNothing() {
        #expect(!leavesSpaceOne(for: [1]))
        #expect(!leavesSpaceOne(for: [5]))
        #expect(!leavesSpaceOne(for: [2, 1]))
    }

    @Test func aHiddenSpaceOfAnotherDisplayDoesNotLeaveThisOne() {
        #expect(!leavesSpaceOne(for: [6]))
    }

    @Test func anUnknownSpaceLeavesNothing() {
        #expect(!leavesSpaceOne(for: []))
    }
}
