@testable import AppShell
import Foundation
@testable import Snapping
import SpaceSwitching
import Switcher
import Testing

/// `scripts/report.py` picks lines out by how a thing ended. The names come from the cases in the code, so a case that is
/// renamed there alone would drop its lines from the report without a word.
@Suite struct OutcomeRecorderTests {
    /// Whether the script has this name as a text of its own.
    private func isInTheReport(_ name: String) throws -> Bool {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appending(path: "../..")
        let script = try String(contentsOf: root.appending(path: "scripts/report.py"), encoding: .utf8)
        return script.contains("\"\(name)\"") || script.contains("'\(name)'")
    }

    @Test(arguments: [SnapOutcome.notSnappable, .noAnswer, .refused, .noWindow, .notTracked])
    func theReportCountsEverySnapThatCouldNotBeMade(outcome: SnapOutcome) throws {
        #expect(outcome.isFailure)
        #expect(try isInTheReport(outcome.name))
    }

    @Test func theReportKnowsTheSwitchesAndPreviewsThatWorked() throws {
        for way in [SpaceSwitchReport.Way.step, .jump] { #expect(try isInTheReport(way.rawValue)) }
        #expect(try isInTheReport(SpaceSwitchReport.Ending.landed.rawValue))
        #expect(try isInTheReport(DockPreviewReport.Ending.shown.rawValue))
    }

    @Test func aPlacedSnapIsNamedWithoutItsFrame() {
        #expect(SnapOutcome.placed(CGRect(x: 1, y: 2, width: 3, height: 4)).name == "placed")
    }
}
