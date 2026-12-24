@testable import AppShell
import Foundation
import Testing

@Suite struct ProbeRunTests {
    private func verdict(quietFor seconds: Double, _ change: (inout AwayPolicy.Facts) -> Void = { _ in }) -> AwayPolicy.Verdict {
        var facts = AwayPolicy.Facts(secondsWithoutInput: seconds)
        change(&facts)
        return AwayPolicy.verdict(facts)
    }

    @Test func aWindowIsShownOnlyToAnEmptyChair() {
        #expect(verdict(quietFor: 25) == .show)
        #expect(verdict(quietFor: 5) == .wait)
        #expect(verdict(quietFor: 25) { $0.isAppInFullScreen = true } == .wait)
        #expect(verdict(quietFor: 25) { $0.isScreenLocked = true } == .wait)
    }

    @Test func theWaitEndsWithoutAWindowWhenSomebodyIsAlwaysThere() {
        #expect(verdict(quietFor: 5) { $0.secondsWaited = 600 } == .giveUp)
        #expect(verdict(quietFor: 25) { $0.secondsWaited = 600 } == .show)
    }

    @Test func givingUpNamesWhatWasInTheWay() {
        #expect(AwayPolicy.Facts(isAppInFullScreen: true, isScreenLocked: true).obstacle == "the screen was locked")
        #expect(AwayPolicy.Facts(isAppInFullScreen: true).obstacle == "an app was in full screen")
        #expect(AwayPolicy.Facts(secondsWithoutInput: 5).obstacle == "the Mac was in use")
    }

    private struct Sample: Encodable {
        let snapshot = "kept"
    }

    /// The scripts read a result's own fields from the top of the file.
    @Test func theFactsOfTheRunGoBesideTheResultsOwnFields() throws {
        let run = ProbeRun.Facts(
            commit: "abc", macOS: "27", date: Date(timeIntervalSince1970: 0), arguments: ["--probe"], seconds: 1, windowSeconds: nil,
            inconclusive: nil, changedOnTheDesktop: [])
        let data = try JSONEncoder().encode(ProbeResult(result: Sample(), run: run))
        let object = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        #expect(object["snapshot"] as? String == "kept" && Set(object.keys) == ["snapshot", "run"])
        #expect((object["run"] as? [String: Any])?["commit"] as? String == "abc")
    }
}
