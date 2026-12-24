import XCTest
@testable import WindowTracking

/// The WindowServer's fields against values read from windows in known states on macOS 26 (docs/research/window-tracking-facts.md has
/// the full matrix). Guards our decoding. It cannot notice a macOS that moves the bits.
final class WsWindowStateTests: XCTestCase {
    private func raw(attributes: UInt64 = 0x3, spaceTypeMask: UInt64 = 0x1, tags: UInt64 = 0x0300000100482001) -> WsRawWindow {
        WsRawWindow(wid: 42, pid: 7, attributes: attributes, level: 0, spaceTypeMask: spaceTypeMask, title: "x", tags: tags)
    }

    /// Cleared by a minimize, a hide and a close alike, so it says nothing about being minimized.
    func testAWindowIsVisibleWhileItIsOrderedIn() {
        XCTAssertTrue(WsWindowState.isVisible(raw(attributes: 0x3)))
        XCTAssertFalse(WsWindowState.isVisible(raw(attributes: 0x1)))
    }

    func testAWindowIsFullscreenOnAFullscreenSpace() {
        XCTAssertTrue(WsWindowState.isFullscreen(raw(spaceTypeMask: 0x20)))
        XCTAssertFalse(WsWindowState.isFullscreen(raw(spaceTypeMask: 0x1)))
    }

    /// The states that look like minimized in the other fields differ in this one, and a hidden app's window carries both
    /// bits when it is minimized too.
    func testOnlyAMinimizedWindowIsMinimized() {
        for (state, tags, isMinimized) in [
            ("on screen", 0x0300000100482001, false),
            ("ordered out, or a background tab", 0x0300000100480001, false),
            ("fullscreen", 0x0300048100082401, false),
            ("of a hidden app", 0x0300008100480001, false),
            ("minimized", 0x1300000100480001, true),
            ("minimized, of a hidden app", 0x1300008100480001, true)
        ] as [(String, UInt64, Bool)] {
            XCTAssertEqual(WsWindowState.isMinimized(raw(tags: tags)), isMinimized, state)
        }
    }
}
