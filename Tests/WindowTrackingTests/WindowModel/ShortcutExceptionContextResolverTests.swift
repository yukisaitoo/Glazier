import XCTest
@testable import WindowTracking

final class ShortcutExceptionContextResolverTests: XCTestCase {
    private let process = ProcessGeneration(pid: 7, generation: 1)

    private func window(_ wid: UInt32, fullscreen: Bool, currentSpace: Bool = true, display: String? = "A",
                        visibleSpace: Bool? = nil) -> FullscreenWindowEvidence {
        FullscreenWindowEvidence(pid: process.pid, wid: wid, isFullscreen: fullscreen,
            isOnCurrentSpace: currentSpace, display: display, isOnVisibleSpace: visibleSpace ?? currentSpace)
    }

    func testExactAttentionIgnoresTheActiveFlagAndAFullscreenSiblingElsewhere() {
        let context = CurrentUserContext.window(WindowIdentity(process: process, wid: 1))
        XCTAssertFalse(ShortcutExceptionContextResolver.isFullscreen(context, appPid: process.pid,
            activeWindowIsFullscreen: true,
            windows: [window(1, fullscreen: false), window(2, fullscreen: true, currentSpace: false)]))
    }

    /// The fact can still name the windowed Connection Center after a swipe back to the fullscreen
    /// session's Space.
    func testAStaleExactFactStillSeesTheFullscreenWindowOnTheCurrentSpace() {
        let context = CurrentUserContext.window(WindowIdentity(process: process, wid: 1))
        XCTAssertTrue(ShortcutExceptionContextResolver.isFullscreen(context, appPid: process.pid,
            activeWindowIsFullscreen: false,
            windows: [window(1, fullscreen: false, currentSpace: false), window(2, fullscreen: true)]))
    }

    /// Clicking from a fullscreen Space on display A into the app's windowed window on display B: B is where
    /// the user is, whatever `Spaces.currentSpaceId` still says.
    func testAFullscreenSiblingShownOnAnotherDisplayDoesNotCount() {
        let context = CurrentUserContext.window(WindowIdentity(process: process, wid: 1))
        XCTAssertFalse(ShortcutExceptionContextResolver.isFullscreen(context, appPid: process.pid,
            activeWindowIsFullscreen: false,
            windows: [window(1, fullscreen: false, display: "B"), window(2, fullscreen: true, display: "A")]))
    }

    /// The same stale fact on two displays: it names Connection Center on the session's display.
    func testAStaleExactFactSeesTheFullscreenWindowShownOnItsOwnDisplay() {
        let context = CurrentUserContext.window(WindowIdentity(process: process, wid: 1))
        XCTAssertTrue(ShortcutExceptionContextResolver.isFullscreen(context, appPid: process.pid,
            activeWindowIsFullscreen: false,
            windows: [window(1, fullscreen: false, currentSpace: false, display: "A"),
                      window(2, fullscreen: true, currentSpace: false, display: "A", visibleSpace: true),
                      window(3, fullscreen: false, display: "B")]))
    }

    /// A fullscreen window whose Space membership was never observed carries `Window.init`'s current-Space
    /// guess, which says nothing about where it is.
    func testAFullscreenSiblingWithUnknownMembershipDoesNotCount() {
        let context = CurrentUserContext.window(WindowIdentity(process: process, wid: 1))
        XCTAssertFalse(ShortcutExceptionContextResolver.isFullscreen(context, appPid: process.pid,
            activeWindowIsFullscreen: false,
            windows: [window(1, fullscreen: false, currentSpace: false),
                      window(2, fullscreen: true, display: nil, visibleSpace: false)]))
    }

    func testExactAttentionRecognizesFullscreenOutsideCurrentSpaceCache() {
        let context = CurrentUserContext.window(WindowIdentity(process: process, wid: 1))
        XCTAssertTrue(ShortcutExceptionContextResolver.isFullscreen(context, appPid: process.pid,
            activeWindowIsFullscreen: false, windows: [window(1, fullscreen: true, currentSpace: false)]))
    }

    func testUnknownAndAppOnlyAttentionKeepConservativeFallback() {
        XCTAssertTrue(ShortcutExceptionContextResolver.isFullscreen(.unknown, appPid: process.pid,
            activeWindowIsFullscreen: false, windows: [window(2, fullscreen: true)]))
        XCTAssertTrue(ShortcutExceptionContextResolver.isFullscreen(.application(process), appPid: process.pid,
            activeWindowIsFullscreen: true, windows: []))
    }

    func testMissingExactWindowKeepsConservativeFallback() {
        let context = CurrentUserContext.window(WindowIdentity(process: process, wid: 99))
        XCTAssertTrue(ShortcutExceptionContextResolver.isFullscreen(context, appPid: process.pid,
            activeWindowIsFullscreen: false, windows: [window(2, fullscreen: true)]))
    }

    /// The fallback's second half: a fullscreen window of the app counts only on the current Space.
    func testFallbackCountsAFullscreenWindowOnlyOnTheCurrentSpace() {
        XCTAssertTrue(ShortcutExceptionContextResolver.isFullscreen(.application(process), appPid: process.pid,
            activeWindowIsFullscreen: false, windows: [window(2, fullscreen: true)]))
        XCTAssertFalse(ShortcutExceptionContextResolver.isFullscreen(.application(process), appPid: process.pid,
            activeWindowIsFullscreen: false, windows: [window(2, fullscreen: true, currentSpace: false)]))
    }

    func testFallbackIgnoresAnotherAppsFullscreenWindow() {
        let other = FullscreenWindowEvidence(pid: process.pid + 1, wid: 2, isFullscreen: true, isOnCurrentSpace: true)
        XCTAssertFalse(ShortcutExceptionContextResolver.isFullscreen(.application(process), appPid: process.pid,
            activeWindowIsFullscreen: false, windows: [other]))
    }

    /// Exact attention naming another process is no evidence about this app: the fallback answers.
    func testExactAttentionForAnotherProcessFallsBackToTheActiveFlag() {
        let elsewhere = CurrentUserContext.window(WindowIdentity(process: ProcessGeneration(pid: 8, generation: 1), wid: 1))
        XCTAssertTrue(ShortcutExceptionContextResolver.isFullscreen(elsewhere, appPid: process.pid,
            activeWindowIsFullscreen: true, windows: [window(1, fullscreen: false)]))
    }
}
