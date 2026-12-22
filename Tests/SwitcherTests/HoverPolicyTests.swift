import CoreGraphics
@testable import Switcher
import Testing

@Suite struct HoverPolicyTests {
    /// The policy behind a reference, so that a call that changes it can stand inside `#expect`.
    private final class Hover {
        private var policy = HoverPolicy()
        var isAwake: Bool { policy.isAwake }

        func moved(to point: CGPoint) -> Bool { policy.moved(to: point) }
        func rest() { policy.rest() }
    }

    @Test func aNudgeOfTheRestingPointerLightsNothing() {
        let policy = Hover()
        #expect(!policy.moved(to: CGPoint(x: 500, y: 500)))
        #expect(!policy.moved(to: CGPoint(x: 510, y: 510)))
        #expect(!policy.isAwake)
    }

    @Test func travelPastTheWakeDistanceLightsTilesFromThenOn() {
        let policy = Hover()
        _ = policy.moved(to: CGPoint(x: 500, y: 500))
        #expect(!policy.moved(to: CGPoint(x: 525, y: 500)))
        #expect(policy.moved(to: CGPoint(x: 526, y: 500)))
        // Back where it started: it stays awake.
        #expect(policy.moved(to: CGPoint(x: 500, y: 500)))
    }

    @Test func theDistanceIsMeasuredFromWhereThePointerRestedNotFromTheLastMove() {
        let policy = Hover()
        _ = policy.moved(to: .zero)
        for step in 1...4 { #expect(!policy.moved(to: CGPoint(x: step * 6, y: 0))) }
        #expect(policy.moved(to: CGPoint(x: 30, y: 0)))
    }

    @Test func aKeyPutsItBackToRest() {
        let policy = Hover()
        _ = policy.moved(to: .zero)
        _ = policy.moved(to: CGPoint(x: 100, y: 0))
        policy.rest()
        #expect(!policy.isAwake)
        #expect(!policy.moved(to: CGPoint(x: 100, y: 0)))
        #expect(!policy.moved(to: CGPoint(x: 110, y: 0)))
        #expect(policy.moved(to: CGPoint(x: 100, y: 40)))
    }
}
