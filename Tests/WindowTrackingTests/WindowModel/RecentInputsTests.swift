import CoreGraphics
import Testing
@testable import WindowTracking

struct RecentInputsTests {
    @Test func theLastInputsAreKeptInOrderAndNamed() {
        var recent = RecentInputs()
        for step in 0..<(RecentInputs.capacity + 3) {
            recent.append(.windowMovedOrResized(wid: CGWindowID(step), inSpaceTransition: false), at: Double(step))
        }
        recent.append(.windowFocused(wid: 202, now: 203), at: 203)
        #expect(recent.count == RecentInputs.capacity)
        let lines = recent.described(before: 204)
        #expect(lines.first == "-200.0s windowMovedOrResized #4")
        // Window 20 is not window 202.
        #expect(RecentInputs.lines(lines, about: 20, limit: 5) == ["-184.0s windowMovedOrResized #20"])
        #expect(RecentInputs.lines(lines, about: 202, limit: 5) == ["-2.0s windowMovedOrResized #202", "-1.0s windowFocused #202"])
        #expect(RecentInputs.lines(lines, about: 202, limit: 1) == ["-1.0s windowFocused #202"])
    }

    @Test func aWindowJustCreatedIsStillOnItsWay() {
        var recent = RecentInputs()
        recent.append(.windowCreated(wid: 9, now: 50, inSpaceTransition: false), at: 50)
        #expect(recent.wasCreated(9, since: 49) && !recent.wasCreated(9, since: 51) && !recent.wasCreated(8, since: 49))
    }
}
