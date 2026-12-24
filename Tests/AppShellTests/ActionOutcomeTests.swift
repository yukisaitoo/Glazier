@testable import AppShell
import CoreGraphics
import Snapping
import Testing

/// `scripts/report.py` reads these lines, so their names are part of a format and not only of the code.
@Suite struct ActionOutcomeTests {
    @Test func aSnapIsOneLineWithWhatIsNotKnownLeftOut() {
        let outcome = ActionOutcome.snap(
            layout: "leftHalf", trigger: "drag", app: "com.example.App", window: 7, before: [1, 2, 3, 4], asked: [0, 0, 840, 1050],
            reached: nil, later: nil, fixedSize: false, ended: "noAnswer", took: 1012)
        #expect(outcome.line == """
            {"snap":{"app":"com.example.App","asked":[0,0,840,1050],"before":[1,2,3,4],"ended":"noAnswer",\
            "fixedSize":false,"layout":"leftHalf","took":1012,"trigger":"drag","window":7}}
            """)
    }

    @Test func aSwitcherOpeningIsOneLine() {
        let outcome = ActionOutcome.switcher(
            ended: "picked", windows: 4, shownAfter: 92, missingPictures: 0, trigger: "commandReleased", app: "com.example.App", window: 9,
            focused: true)
        #expect(outcome.line == """
            {"switcher":{"app":"com.example.App","ended":"picked","focused":true,"missingPictures":0,\
            "shownAfter":92,"trigger":"commandReleased","window":9,"windows":4}}
            """)
    }

    @Test func theOtherKindsAreOneLineEach() {
        #expect(ActionOutcome.space(way: "step", ended: "atEdge", space: nil, took: nil).line
            == #"{"space":{"ended":"atEdge","way":"step"}}"#)
        #expect(ActionOutcome.dock(ended: "shown", app: "a.b", shownAfter: 310, missingPictures: 1).line
            == #"{"dock":{"app":"a.b","ended":"shown","missingPictures":1,"shownAfter":310}}"#)
        #expect(ActionOutcome.tap(name: "swipes", byTimeout: true, times: 2).line
            == #"{"tap":{"byTimeout":true,"name":"swipes","times":2}}"#)
        #expect(ActionOutcome.stall(longest: 412, times: 3).line == #"{"stall":{"longest":412,"times":3}}"#)
    }

    /// The log cuts a line at 1,024 bytes.
    @Test func theLongestLineFits() throws {
        let frame = [-10_000, -10_000, 10_000, 10_000]
        let outcome = ActionOutcome.snap(
            layout: "bottomHalf", trigger: "shortcut", app: String(repeating: "a", count: 255), window: .max, before: frame, asked: frame,
            reached: frame, later: frame, fixedSize: true, ended: "missionControlIsUp", took: 60_000)
        #expect(try #require(outcome.line).utf8.count < 1000)
    }

    @Test func timesAndFramesAreWholeNumbers() {
        #expect(ActionOutcome.milliseconds(0.0916) == 92)
        #expect(ActionOutcome.frame(CGRect(x: -0.4, y: 25.5, width: 840, height: 1024.6)) == [0, 26, 840, 1025])
    }

    @Test func aLayoutGoesByItsActionsName() {
        #expect(SnapLayout.bottomHalf.actionName == "bottomHalf")
        #expect(SnapLayout.fill.actionName == "fillScreen")
    }

    @Test func aResultCanOnlyBeToldUntilTheNextAction() {
        var checks = OutcomeCheckPolicy()
        let first = checks.began()
        #expect(checks.canStillBeTold(first))
        let second = checks.began()
        #expect(!checks.canStillBeTold(first) && checks.canStillBeTold(second))
    }
}
