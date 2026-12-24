@testable import Switcher
import Testing

@Suite struct PreviewWaitTests {
    /// What each of these landings answers, in turn.
    private func land(_ items: [PreviewWait.Item], on wait: inout PreviewWait) -> [Bool] {
        var answers: [Bool] = []
        for item in items { answers.append(wait.landed(item)) }
        return answers
    }

    @Test func itIsOverOnlyWhenTheLastThingHasLanded() {
        var wait = PreviewWait()
        #expect(!wait.isOn)
        wait.begin([.picture(1), .picture(2), .icon(7)])
        // The second picture lands twice, and neither the ninth nor the other app's icon was waited for.
        let answers = land([.picture(2), .picture(2), .picture(9), .icon(8), .icon(7), .picture(1)], on: &wait)
        #expect(answers == [false, false, false, false, false, true])
    }

    @Test func itCountsThePicturesStillToComeAndNotTheIcons() {
        var wait = PreviewWait()
        #expect(wait.missingPictures == 0)
        wait.begin([.picture(1), .picture(2), .icon(7)])
        #expect(wait.missingPictures == 2)
        _ = land([.picture(1)], on: &wait)
        #expect(wait.missingPictures == 1)
        wait.end()
        #expect(wait.missingPictures == 0)
    }

    @Test func aNewWaitForgetsTheOneBefore() {
        var wait = PreviewWait()
        wait.begin([.picture(1), .icon(7)])
        let first = wait.number
        wait.begin([.picture(5)])
        #expect(wait.number != first)
        let answers = land([.icon(7), .picture(5)], on: &wait)
        #expect(answers == [false, true])
    }

    @Test func aWaitThatIsOverIgnoresWhatLandsLate() {
        var wait = PreviewWait()
        wait.begin([.picture(1)])
        wait.end()
        #expect(!wait.isOn)
        let answers = land([.picture(1)], on: &wait)
        #expect(answers == [false])
    }
}
