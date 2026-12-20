import SpaceSwitching
import Testing

@Suite struct SlideEndPolicyTests {
    /// Feeds one reading per entry and returns whether the slide counted as over after each.
    private func answers(_ readings: [(isAnimating: Bool, milliseconds: Int)]) -> [Bool] {
        var policy = SlideEndPolicy()
        return readings.map { policy.isOver(isAnimating: $0.isAnimating, after: .milliseconds($0.milliseconds)) }
    }

    @Test func aSlideIsOverAtTheFirstReadingThatIsStill() {
        #expect(answers([(true, 0), (true, 8), (true, 200), (false, 208)]) == [false, false, false, true])
    }

    @Test func aDisplayThatIsStillIsGivenTimeToStart() {
        #expect(answers([(false, 0), (false, 50), (true, 60), (true, 300), (false, 308)]) == [false, false, false, false, true])
    }

    @Test func aDisplayThatNeverStartsCountsAsOverAfterTheGrace() {
        #expect(answers([(false, 0), (false, 92), (false, 100)]) == [false, false, true])
    }

    @Test func aSlideThatNeverEndsIsGivenUpOn() {
        #expect(answers([(true, 0), (true, 1499), (true, 1500)]) == [false, false, true])
    }
}
