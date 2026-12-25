import XCTest
@testable import WindowTracking

final class BruteForceWindowMatchTests: XCTestCase {

    private static let targetWid: CGWindowID = 42637 // a captured Finder window
    private static let otherWid: CGWindowID = 99999

    func testOnlyTheWindowElementOfTheWantedWidIsTheRoot() {
        func isRoot(_ wid: CGWindowID?, _ role: String?) -> Bool {
            BruteForceWindowMatch.isTargetWindowRoot(candidateWid: wid, candidateRole: role, targetWid: Self.targetWid)
        }
        XCTAssertTrue(isRoot(Self.targetWid, kAXWindowRole))
        // Read in Finder, Telegram and Slack, in that order.
        for role in [kAXOutlineRole, kAXMenuButtonRole, kAXGroupRole, nil] {
            XCTAssertFalse(isRoot(Self.targetWid, role), role ?? "no role")
        }
        XCTAssertFalse(isRoot(Self.otherWid, kAXWindowRole))
        XCTAssertFalse(isRoot(nil, kAXWindowRole))
    }
}
