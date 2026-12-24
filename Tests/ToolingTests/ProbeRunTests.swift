@testable import AppShell
import Foundation
import Testing

@Suite struct ProbeRunTests {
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
