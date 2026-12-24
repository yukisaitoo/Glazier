import XCTest
@testable import Switcher

final class QuitPolicyTests: XCTestCase {
    private func action(isForced: Bool = false, isOwnProcess: Bool = false, isFinder: Bool = false,
                        isRestartedByMacos: Bool = false) -> QuitPolicy.Action {
        QuitPolicy.action(isForced: isForced, isOwnProcess: isOwnProcess, isFinder: isFinder, isRestartedByMacos: isRestartedByMacos)
    }

    // MARK: - What a press does

    func testAnOrdinaryPressAsksTheAppToQuit() {
        XCTAssertEqual(action(), .quit)
    }

    func testAForcedPressKills() {
        XCTAssertEqual(action(isForced: true), .kill)
    }

    func testThisAppItselfQuitsNormallyAndIsNeverKilled() {
        XCTAssertEqual(action(isOwnProcess: true), .quitOwnProcess)
        XCTAssertEqual(action(isForced: true, isOwnProcess: true), .quitOwnProcess)
    }

    func testAnAppMacosRestartsIsRefusedEitherWay() {
        XCTAssertEqual(action(isRestartedByMacos: true), .refuse)
        XCTAssertEqual(action(isForced: true, isRestartedByMacos: true), .refuse)
    }

    /// An ordinary quit would not bring it back, and would take the desktop's icons away.
    func testFinderIsRefusedEitherWay() {
        XCTAssertEqual(action(isFinder: true), .refuse)
        XCTAssertEqual(action(isForced: true, isFinder: true), .refuse)
    }

    // MARK: - Which apps macOS restarts

    private static let finder = "/System/Library/CoreServices/Finder.app/Contents/MacOS/Finder"

    private func restarts(_ job: [String: Any], _ path: String = finder, afterKill: Bool = true) -> Bool {
        QuitPolicy.restarts(job, executablePath: path, afterKill: afterKill)
    }

    /// Finder's own job file, as read on macOS 27.
    func testFindersJobRestartsIt() {
        XCTAssertTrue(restarts(["Label": "com.apple.Finder", "Program": Self.finder,
                                "KeepAlive": ["SuccessfulExit": false, "AfterInitialDemand": true]]))
    }

    func testKeepAliveTrueRestartsAfterEveryExit() {
        XCTAssertTrue(restarts(["Program": Self.finder, "KeepAlive": true]))
        XCTAssertTrue(restarts(["Program": Self.finder, "KeepAlive": true], afterKill: false))
    }

    func testRestartOnlyAfterAnUncleanExitLeavesAnOrdinaryQuitAlone() {
        XCTAssertTrue(restarts(["Program": Self.finder, "KeepAlive": ["SuccessfulExit": false]]))
        XCTAssertFalse(restarts(["Program": Self.finder, "KeepAlive": ["SuccessfulExit": false]], afterKill: false))
    }

    func testTheProgramCanBeTheFirstArgument() {
        XCTAssertTrue(restarts(["ProgramArguments": [Self.finder, "--flag"], "KeepAlive": true]))
    }

    func testAJobThatIsNotKeptAliveDoesNotRestart() {
        XCTAssertFalse(restarts(["Program": Self.finder]))
        XCTAssertFalse(restarts(["Program": Self.finder, "KeepAlive": false]))
    }

    /// Restarted only after a clean exit, which a kill is not.
    func testRestartOnlyAfterACleanExitCountsForAnOrdinaryQuit() {
        XCTAssertFalse(restarts(["Program": Self.finder, "KeepAlive": ["SuccessfulExit": true]]))
        XCTAssertTrue(restarts(["Program": Self.finder, "KeepAlive": ["SuccessfulExit": true]], afterKill: false))
    }

    func testTheOtherConditionsDoNotCount() {
        XCTAssertFalse(restarts(["Program": Self.finder, "KeepAlive": ["PathState": ["/private/var/run/wifi": true]]]))
        XCTAssertFalse(restarts(["Program": Self.finder, "KeepAlive": ["Crashed": true]]))
    }

    func testAJobForAnotherProgramDoesNotCount() {
        XCTAssertFalse(restarts(["Program": "/System/Library/CoreServices/Dock.app/Contents/MacOS/Dock", "KeepAlive": true]))
        XCTAssertFalse(restarts(["KeepAlive": true]))
    }
}
