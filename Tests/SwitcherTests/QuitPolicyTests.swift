@testable import Switcher
import XCTest

final class QuitPolicyTests: XCTestCase {
    private func action(isForced: Bool = false, isOwnProcess: Bool = false, isFinder: Bool = false) -> QuitPolicy.Action {
        QuitPolicy.action(isForced: isForced, isOwnProcess: isOwnProcess, isFinder: isFinder)
    }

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

    /// An ordinary quit would not bring it back, and would take the desktop's icons away.
    func testFinderIsRefusedEitherWay() {
        XCTAssertEqual(action(isFinder: true), .refuse)
        XCTAssertEqual(action(isForced: true, isFinder: true), .refuse)
    }
}
