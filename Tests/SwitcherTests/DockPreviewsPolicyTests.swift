@testable import Switcher
import XCTest

final class DockPreviewsPolicyTests: XCTestCase {
    private let screen = CGRect(x: 0, y: 0, width: 1440, height: 900)
    private let leftIcon = CGRect(x: 4, y: 400, width: 40, height: 40)
    private let leftPanel = CGRect(x: 52, y: 300, width: 300, height: 240)

    private func outcome(hovered: pid_t = 1, onItem: Bool = true, mouseDownAge: Double = 10, waited: Double = 0.2,
                         buttonHeld: Bool = false, dismissed: pid_t? = nil, shown: pid_t? = nil) -> DockPreviewsPolicy.Outcome {
        DockPreviewsPolicy.outcome(hoveredPid: hovered, pointerOnItem: onItem, mouseDownAge: mouseDownAge, waited: waited,
            buttonHeld: buttonHeld, dismissedPid: dismissed, shownPid: shown)
    }

    // MARK: - Dock edge

    func testWideDockIsAtTheBottom() {
        XCTAssertEqual(DockPreviewsPolicy.dockEdge(listFrame: CGRect(x: 400, y: 0, width: 600, height: 60), screen: screen), .bottom)
    }

    func testTallDockOnTheLeftHalfIsLeft() {
        XCTAssertEqual(DockPreviewsPolicy.dockEdge(listFrame: CGRect(x: 0, y: 200, width: 50, height: 500), screen: screen), .left)
    }

    func testTallDockOnTheRightHalfIsRight() {
        XCTAssertEqual(DockPreviewsPolicy.dockEdge(listFrame: CGRect(x: 1390, y: 200, width: 50, height: 500), screen: screen), .right)
    }

    func testHiddenSideDocksKeepTheirEdge() {
        XCTAssertEqual(DockPreviewsPolicy.dockEdge(listFrame: CGRect(x: -48, y: 200, width: 50, height: 500), screen: screen), .left)
        XCTAssertEqual(DockPreviewsPolicy.dockEdge(listFrame: CGRect(x: 1438, y: 200, width: 50, height: 500), screen: screen), .right)
    }

    // MARK: - Pointer on an icon

    func testPointerWithinTheSlopIsOnTheIcon() {
        XCTAssertTrue(DockPreviewsPolicy.isPointer(CGPoint(x: 50, y: 420), onItem: leftIcon))
        XCTAssertTrue(DockPreviewsPolicy.isPointer(CGPoint(x: 20, y: 395), onItem: leftIcon))
    }

    func testPointerBeyondTheSlopIsOff() {
        XCTAssertFalse(DockPreviewsPolicy.isPointer(CGPoint(x: 60, y: 420), onItem: leftIcon))
        XCTAssertFalse(DockPreviewsPolicy.isPointer(CGPoint(x: 20, y: 380), onItem: leftIcon))
    }

    // MARK: - Keeping the panel open

    private struct Preview {
        let edge: DockEdge
        let icon: CGRect
        let panel: CGRect

        func isKept(by pointer: CGPoint, hoverPending: Bool = false) -> Bool {
            DockPreviewsPolicy.keepsOpen(pointer: pointer, icon: icon, panel: panel, edge: edge, hoverPending: hoverPending)
        }
    }

    private var atTheLeft: Preview { Preview(edge: .left, icon: leftIcon, panel: leftPanel) }

    func testPointerInThePanelKeepsItOpen() {
        XCTAssertTrue(atTheLeft.isKept(by: CGPoint(x: 200, y: 310)))
    }

    /// Each panel is 20pt from its icon and each pointer 10pt, so neither the panel nor the slop around the icon has it.
    /// The strip between them is only as wide as the icon.
    func testPointerInTheGapBetweenIconAndPanelKeepsItOpen() {
        let left = Preview(edge: .left, icon: leftIcon, panel: leftPanel.offsetBy(dx: 12, dy: 0))
        XCTAssertTrue(left.isKept(by: CGPoint(x: 54, y: 405)))
        XCTAssertFalse(left.isKept(by: CGPoint(x: 54, y: 460)))
        let right = Preview(
            edge: .right, icon: CGRect(x: 1396, y: 400, width: 40, height: 40), panel: CGRect(x: 1076, y: 300, width: 300, height: 240))
        XCTAssertTrue(right.isKept(by: CGPoint(x: 1386, y: 405)))
        XCTAssertFalse(right.isKept(by: CGPoint(x: 1386, y: 460)))
        let bottom = Preview(
            edge: .bottom, icon: CGRect(x: 600, y: 4, width: 40, height: 40), panel: CGRect(x: 470, y: 64, width: 300, height: 240))
        XCTAssertTrue(bottom.isKept(by: CGPoint(x: 605, y: 54)))
        XCTAssertFalse(bottom.isKept(by: CGPoint(x: 660, y: 54)))
    }

    func testPointerElsewhereLetsItClose() {
        XCTAssertFalse(atTheLeft.isKept(by: CGPoint(x: 700, y: 450)))
        XCTAssertFalse(atTheLeft.isKept(by: CGPoint(x: 20, y: 200)))
    }

    func testPendingHoverKeepsItOpen() {
        XCTAssertTrue(atTheLeft.isKept(by: CGPoint(x: 20, y: 200), hoverPending: true))
    }

    // MARK: - Read outcome

    func testRunningAppUnderThePointerShows() {
        XCTAssertEqual(outcome(), .show)
    }

    func testStaleReadIsIgnored() {
        XCTAssertEqual(outcome(onItem: false), .ignore)
    }

    func testAlreadyShownAppIsIgnored() {
        XCTAssertEqual(outcome(shown: 1), .ignore)
        XCTAssertEqual(outcome(shown: 2), .show)
    }

    func testDismissedAppIsIgnored() {
        XCTAssertEqual(outcome(dismissed: 1), .ignore)
        XCTAssertEqual(outcome(dismissed: 2), .show)
    }

    func testRecentClickDismisses() {
        XCTAssertEqual(outcome(mouseDownAge: 0.1), .dismiss)
        XCTAssertEqual(outcome(mouseDownAge: 0.45, waited: 0.2), .dismiss)
        XCTAssertEqual(outcome(mouseDownAge: 0.6, waited: 0.2), .show)
    }

    func testHeldButtonDismisses() {
        XCTAssertEqual(outcome(buttonHeld: true), .dismiss)
    }
}
