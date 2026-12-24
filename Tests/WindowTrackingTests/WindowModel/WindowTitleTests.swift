import XCTest
@testable import WindowTracking

/// Pins `WindowTitle.singleLine`, the flattening `Window.bestEffortTitle` puts every title through so the
/// model never holds a line break.
final class WindowTitleTests: XCTestCase {

    // MARK: - Nothing to do

    func testPlainTitleIsUntouched() {
        XCTAssertEqual(WindowTitle.singleLine("Monitor List | Datadog - Google Chrome"),
                       "Monitor List | Datadog - Google Chrome")
    }

    func testEmptyTitleStaysEmpty() {
        XCTAssertEqual(WindowTitle.singleLine(""), "")
    }

    func testTabsAndDoubleSpacesInsideALineAreKept() {
        XCTAssertEqual(WindowTitle.singleLine("a\tb  c"), "a\tb  c")
    }

    // MARK: - The break becomes a separator

    func testLineFeedBecomesOneSpace() {
        XCTAssertEqual(WindowTitle.singleLine("Channel\nFirst line of the post"),
                       "Channel First line of the post")
    }

    func testCarriageReturnBecomesOneSpace() {
        XCTAssertEqual(WindowTitle.singleLine("a\rb"), "a b")
    }

    func testCrlfBecomesOneSpaceNotTwo() {
        XCTAssertEqual(WindowTitle.singleLine("a\r\nb"), "a b")
    }

    func testBlankLineBetweenParagraphsBecomesOneSpace() {
        XCTAssertEqual(WindowTitle.singleLine("a\n\n\nb"), "a b")
    }

    func testVerticalTabAndFormFeedAreFlattened() {
        XCTAssertEqual(WindowTitle.singleLine("a\u{000B}b\u{000C}c"), "a b c")
    }

    func testNextLineAndUnicodeSeparatorsAreFlattened() {
        XCTAssertEqual(WindowTitle.singleLine("a\u{0085}b\u{2028}c\u{2029}d"), "a b c d")
    }

    // MARK: - Whitespace around the break

    func testIndentationAfterABreakIsDropped() {
        XCTAssertEqual(WindowTitle.singleLine("wants to run\n    import os\n    os.listdir()"),
                       "wants to run import os os.listdir()")
    }

    func testTrailingSpacesBeforeABreakAreDropped() {
        XCTAssertEqual(WindowTitle.singleLine("a  \n  b"), "a b")
    }

    // MARK: - Breaks at the edges

    func testLeadingBreakProducesNoSpace() {
        XCTAssertEqual(WindowTitle.singleLine("\nTitle"), "Title")
    }

    func testIndentationAfterALeadingBreakIsDropped() {
        XCTAssertEqual(WindowTitle.singleLine("\n  import os"), "import os")
    }

    func testTrailingBreakProducesNoSpace() {
        XCTAssertEqual(WindowTitle.singleLine("Title\n"), "Title")
    }

    func testATitleOfNothingButBreaksIsEmpty() {
        XCTAssertEqual(WindowTitle.singleLine("\n\n"), "")
    }
}
