import XCTest
@testable import WindowTracking

/// Pins which windows are phantoms (`PhantomWindowDetector`): group A on every read, group B by the authoritative CGS
/// pass, group C the two EXACT WindowServer facts, each paired with the case an inference gets wrong. See
/// docs/window-tracking/spaces-and-visibility.md.
final class PhantomWindowDetectorTests: XCTestCase {

    private func window(latched: Bool = false, isMinimized: Bool = false, spaceIds: [UInt64] = [], isOrderedIn: Bool = false,
                        alpha: Float = 1) -> TrackedWindow {
        var window = trackedWindow(7, 1, order: 0, isMinimized: isMinimized, spaceIds: spaceIds, cgsPhantomLatch: latched,
                                   isOrderedIn: isOrderedIn)
        window.alpha = alpha
        return window
    }

    private func verdict(_ window: TrackedWindow, appIsHidden: Bool = false, inVisibleList: Bool = false, inAllList: Bool = true,
                         visibleSpaceIds: [UInt64] = [1]) -> Bool {
        PhantomWindowDetector.cgsVerdict(window, appIsHidden: appIsHidden, inVisibleList: inVisibleList, inAllList: inAllList,
                                         visibleSpaceIds: visibleSpaceIds)
    }

    // MARK: - A. On every read

    /// A background tab, and it stays one while its window is in the Dock: macOS marks every tab minimized then, and only
    /// the tab in front keeps the Space (`docs/window-tracking/tabs.md`).
    func testAWindowOnNoSpaceIsAPhantomMinimizedOrNot() {
        XCTAssertTrue(window(spaceIds: []).isPhantom)
        XCTAssertTrue(window(isMinimized: true, spaceIds: []).isPhantom)
    }

    func testAWindowOffScreenWithASpaceIsNone() {
        XCTAssertFalse(window(spaceIds: [1]).isPhantom)
        XCTAssertFalse(window(isMinimized: true, spaceIds: [1]).isPhantom)
    }

    /// Latched by the CGS pass, the window keeps a Space, which must not clear the latch on the next show.
    func testASpaceDoesNotClearTheLatch() {
        XCTAssertTrue(window(latched: true, spaceIds: [4]).isPhantom)
    }

    // MARK: - B. The CGS pass

    /// Joplin / Sprig: CGS dropped the wid from every Space.
    func testMissingFromAllListsIsPhantom() {
        XCTAssertTrue(verdict(window(spaceIds: []), inAllList: false))
    }

    /// Codex / Slack: on the current visible Space, alive otherwise, but the WindowServer is not showing it — the
    /// `orderOut:` / `show:false` family.
    func testOrderedOutOnVisibleSpaceIsPhantom() {
        XCTAssertTrue(verdict(window(spaceIds: [1])))
        XCTAssertFalse(verdict(window(spaceIds: [1], isOrderedIn: true)))
        XCTAssertFalse(verdict(window(spaceIds: [1]), inVisibleList: true))
    }

    func testAWindowOffScreenForAReasonIsNotPhantom() {
        XCTAssertFalse(verdict(window(spaceIds: [2])), "on another Space")
        XCTAssertFalse(verdict(window(spaceIds: [1]), appIsHidden: true))
        XCTAssertFalse(verdict(window(isMinimized: true, spaceIds: [1]), inAllList: false))
    }

    // MARK: - C. the two exact facts, each against the case the inference got wrong

    /// Outlook reminders: the window is genuinely ordered in and on a visible Space, and it is still invisible to the
    /// user. Only alpha says so — AX lists it as an ordinary AXStandardWindow.
    func testAlphaZeroIsPhantomEvenOnScreen() {
        let transparent = window(spaceIds: [1], isOrderedIn: true, alpha: 0)
        XCTAssertTrue(transparent.isPhantom)
        XCTAssertTrue(verdict(transparent, inVisibleList: true))
    }

    /// Slack reopened from the Dock is on screen and focused while CGS still tags it invisible and reports no Space for
    /// it. The ordered-in bit settles it as a fact about the window.
    func testOnScreenWindowIsNeverPhantomWhateverCgsSaysAboutItsSpaces() {
        let reopened = window(spaceIds: [], isOrderedIn: true)
        XCTAssertFalse(reopened.isPhantom)
        XCTAssertFalse(verdict(reopened))
    }

    /// A wid CGS dropped from every list is gone, and a stale ordered-in bit must not bring it back.
    func testOnScreenExemptionDoesNotResurrectAWindowCgsForgot() {
        XCTAssertTrue(verdict(window(spaceIds: [], isOrderedIn: true), inAllList: false))
    }
}
