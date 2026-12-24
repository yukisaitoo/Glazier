import XCTest
@testable import WindowTracking

/// Pins `AxTitleNotificationPolicy.verdict` (applied by `AxObserverRegistry.refreshTitle`) and
/// `pushCoversTitle` (applied by `Applications.refreshWindowTitleAndTabs`).
final class AxTitleNotificationPolicyTests: XCTestCase {
    // MARK: - A. The window's own rename

    /// an `AXWindow` naming a title records that title
    func testWindowTitleIsApplied() {
        XCTAssertEqual(AxTitleNotificationPolicy.verdict(role: kAXWindowRole, title: "Medical Spa - Chromium"),
            .apply("Medical Spa - Chromium"))
    }

    /// an empty title from the window itself is applied as empty
    func testEmptyWindowTitleIsApplied() {
        XCTAssertEqual(AxTitleNotificationPolicy.verdict(role: kAXWindowRole, title: ""), .apply(""))
    }

    // MARK: - B. Deliveries that say nothing about the window's title

    /// the window element answered no `kAXTitle` at all, which is not an answer about the title
    func testMissingTitleIsIgnored() {
        XCTAssertEqual(AxTitleNotificationPolicy.verdict(role: kAXWindowRole, title: nil), .ignoreNoTitle)
    }

    /// An element inside the window sits in the window's wid, whether its own title is empty or perfectly good
    /// (`AXGroup` is what Slack and Electron shells send). One that does not say what it is proves nothing.
    func testAnElementThatIsNotTheWindowIsIgnored() {
        for (role, title) in [(kAXStaticTextRole, ""), (kAXStaticTextRole, "Today's Specials"), (kAXGroupRole, "Threads"),
                              (nil, "Untitled")] as [(String?, String)] {
            XCTAssertEqual(AxTitleNotificationPolicy.verdict(role: role, title: title), .ignoreNotTheWindow,
                           "\(role ?? "no role") \(title)")
        }
    }

    // MARK: - C. Whether a push replaces the per-show title read

    /// the app pushes and the window has an AX title: its renames arrive on their own
    func testPushCoversAWindowWithAnAxTitle() {
        XCTAssertTrue(AxTitleNotificationPolicy.pushCoversTitle(appDeliversTitles: true, axTitleIsEmpty: false))
    }

    /// a Chrome web app subscribes fine, but its window's AX title is empty, so nothing is
    /// ever pushed for it and only the read keeps its WindowServer title current
    func testPushDoesNotCoverAWindowWithoutAnAxTitle() {
        XCTAssertFalse(AxTitleNotificationPolicy.pushCoversTitle(appDeliversTitles: true, axTitleIsEmpty: true))
    }

    /// an app that does not push leaves every title to the read
    func testNoPushCoversNothing() {
        XCTAssertFalse(AxTitleNotificationPolicy.pushCoversTitle(appDeliversTitles: false, axTitleIsEmpty: false))
    }
}
