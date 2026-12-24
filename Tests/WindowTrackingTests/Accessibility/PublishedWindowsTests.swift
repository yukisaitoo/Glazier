import XCTest
@testable import WindowTracking

/// Pins `PublishedWindows` (docs/window-tracking/discovery.md). Pure data in, list out: no AX, no IPC, no globals,
/// so `AXUIElement` is stood in for by `String`.
final class PublishedWindowsTests: XCTestCase {

    private static let currentSpaceWindow = "wid115300"
    private static let otherSpaceWindow = "wid115299" // the measured off-Space root kAXWindows omits

    // MARK: - A. The attribute list is the contract

    func testAsksForWindowsPlusTheTwoAttributesTheSpaceFilterDoesNotApplyTo() {
        XCTAssertEqual(Set(PublishedWindows.attributes),
                       [kAXWindowsAttribute, kAXFocusedWindowAttribute, kAXMainWindowAttribute])
    }

    // MARK: - B. The ordinary current-Space app

    func testKeepsWindowsOrderAndDropsFocusedAndMainAlreadyInIt() {
        XCTAssertEqual(PublishedWindows.merge(windows: ["a", "b", "c"], focused: "b", main: "b"),
                       ["a", "b", "c"])
    }

    func testDropsDuplicatesWithinWindows() {
        // bug in macOS: Mail.app starting at login returns the same window element several times.
        XCTAssertEqual(PublishedWindows.merge(windows: ["a", "a", "b"], focused: nil, main: nil), ["a", "b"])
    }

    // MARK: - C. The app with a window on another Space

    func testAppendsFocusedAndMainOnlyOnceWhenTheyAreTheSameElement() {
        XCTAssertEqual(
            PublishedWindows.merge(windows: [Self.currentSpaceWindow],
                                   focused: Self.otherSpaceWindow, main: Self.otherSpaceWindow),
            [Self.currentSpaceWindow, Self.otherSpaceWindow])
    }

    /// Measured: kAXWindows = [115300] while AXFocusedWindow = 115299, role AXWindow, on Space 3.
    func testAppendsTheFocusedAndTheMainWindowMissingFromWindows() {
        XCTAssertEqual(PublishedWindows.merge(windows: ["doc"], focused: "panel", main: "otherDoc"),
                       ["doc", "panel", "otherDoc"])
    }

    // MARK: - D. The app whose windows are ALL on another Space

    /// An app answers an empty list, or none, and still names its key window.
    func testAnEmptyOrMissingListStillGivesTheFocusedWindow() {
        for windows in [[], nil] as [[String]?] {
            XCTAssertEqual(PublishedWindows.merge(windows: windows, focused: Self.otherSpaceWindow, main: nil),
                           [Self.otherSpaceWindow])
        }
    }
}
