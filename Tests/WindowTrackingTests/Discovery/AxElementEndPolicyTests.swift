import XCTest
@testable import WindowTracking

final class AxElementEndPolicyTests: XCTestCase {
    func testAxNodeReplacementAlwaysKeepsTheWindow() {
        XCTAssertEqual(AxElementEndPolicy.decide(ax: .foundReplacement, surfacePresent: false,
            axQueryCoversWindow: true, appHidden: false), .replacementFound)
    }

    func testAxDestroyAndWindowServerAbsenceConfirmClose() {
        XCTAssertEqual(AxElementEndPolicy.decide(ax: .noAnswer, surfacePresent: false,
            axQueryCoversWindow: false, appHidden: false), .confirmedClosed)
    }

    func testRetainedSurfaceDoesNotShieldSemanticClose() {
        XCTAssertEqual(AxElementEndPolicy.decide(ax: .absent, surfacePresent: true,
            axQueryCoversWindow: true, appHidden: false), .confirmedClosed)
    }

    func testAnAbsenceTheListDoesNotCoverRemainsPending() {
        XCTAssertEqual(AxElementEndPolicy.decide(ax: .absent, surfacePresent: true,
            axQueryCoversWindow: false, appHidden: false), .inconclusive)
    }

    func testHiddenAppAbsenceRemainsPending() {
        XCTAssertEqual(AxElementEndPolicy.decide(ax: .absent, surfacePresent: true,
            axQueryCoversWindow: true, appHidden: true), .inconclusive)
        XCTAssertEqual(AxElementEndPolicy.decide(ax: .absent, surfacePresent: false,
            axQueryCoversWindow: true, appHidden: true), .confirmedClosed)
    }

    /// The app was busy when asked once whether the window still exists, and its surface is one the app keeps.
    func testAnUnansweredEndIsAskedAgain() {
        XCTAssertTrue(asksAgain(.inconclusive, .noAnswer))
        XCTAssertTrue(asksAgain(.inconclusive, nil))
        XCTAssertFalse(asksAgain(.inconclusive, .absent))
        XCTAssertFalse(asksAgain(.confirmedClosed, .noAnswer))
        XCTAssertFalse(asksAgain(.replacementFound, nil))
    }

    func testAWindowAlreadyAskedAboutIsNotAskedAgain() {
        XCTAssertFalse(asksAgain(.inconclusive, .noAnswer, isAskedAgainAlready: true))
    }

    private func asksAgain(_ verdict: AxElementEndVerdict, _ ax: AxElementEndAvailability?,
                           isAskedAgainAlready: Bool = false) -> Bool {
        AxElementEndPolicy.asksAgain(verdict, ax: ax, isAskedAgainAlready: isAskedAgainAlready)
    }
}
