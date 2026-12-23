import CoreGraphics
@testable import Switcher
import Testing

@Suite struct PictureWaitTests {
    /// What each of these landings answers, in turn.
    private func land(_ windowIDs: [CGWindowID], on wait: inout PictureWait) -> [Bool] {
        var answers: [Bool] = []
        for windowID in windowIDs { answers.append(wait.landed(windowID)) }
        return answers
    }

    @Test func itIsOverOnlyWhenTheLastPictureHasLanded() {
        var wait = PictureWait()
        #expect(!wait.isOn)
        wait.begin([1, 2, 3])
        // 2 lands twice, and 9 was never waited for.
        let answers = land([2, 2, 1, 9, 3], on: &wait)
        #expect(answers == [false, false, false, false, true])
    }

    @Test func aNewWaitForgetsTheWindowsOfTheOneBefore() {
        var wait = PictureWait()
        wait.begin([1, 2])
        let first = wait.number
        wait.begin([5])
        #expect(wait.number != first)
        let answers = land([1, 5], on: &wait)
        #expect(answers == [false, true])
        wait.end()
        #expect(!wait.isOn)
    }
}
