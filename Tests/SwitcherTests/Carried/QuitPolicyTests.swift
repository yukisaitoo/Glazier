import XCTest
@testable import Switcher

final class QuitPolicyTests: XCTestCase {
    private func action(isForced: Bool = false, isOwnProcess: Bool = false, isRestartedByMacos: Bool = false) -> QuitPolicy.Action {
        QuitPolicy.action(isForced: isForced, isOwnProcess: isOwnProcess, isRestartedByMacos: isRestartedByMacos)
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

    // MARK: - Which apps macOS restarts

    private static let finder = "/System/Library/CoreServices/Finder.app/Contents/MacOS/Finder"

    private func restarts(_ job: [String: Any], _ path: String = finder) -> Bool {
        QuitPolicy.restartsAfterKill(job, executablePath: path)
    }

    /// Finder's own job file, as read on macOS 27.
    func testFindersJobRestartsIt() {
        XCTAssertTrue(restarts(["Label": "com.apple.Finder", "Program": Self.finder,
                                "KeepAlive": ["SuccessfulExit": false, "AfterInitialDemand": true]]))
    }

    func testKeepAliveTrueRestarts() {
        XCTAssertTrue(restarts(["Program": Self.finder, "KeepAlive": true]))
    }

    func testTheProgramCanBeTheFirstArgument() {
        XCTAssertTrue(restarts(["ProgramArguments": [Self.finder, "--flag"], "KeepAlive": true]))
    }

    func testAJobThatIsNotKeptAliveDoesNotRestart() {
        XCTAssertFalse(restarts(["Program": Self.finder]))
        XCTAssertFalse(restarts(["Program": Self.finder, "KeepAlive": false]))
    }

    /// Restarted only after a clean exit, which a kill is not.
    func testRestartOnlyAfterACleanExitDoesNotCount() {
        XCTAssertFalse(restarts(["Program": Self.finder, "KeepAlive": ["SuccessfulExit": true]]))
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
