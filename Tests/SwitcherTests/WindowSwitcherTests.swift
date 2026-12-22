import CoreGraphics
@testable import Switcher
import Testing

@MainActor
@Suite struct WindowSwitcherTests {
    /// A desktop whose app in front the test sets, and whose focus changes the test announces.
    private final class Front {
        var bundleID: String? = "com.apple.finder"
        var isFullScreen = false
        var announce: @MainActor () -> Void = {}
        var isObserved = false

        @MainActor var desktop: SwitcherDesktop {
            var desktop = SwitcherDesktop(windows: { [] })
            desktop.frontApp = { (self.bundleID, self.isFullScreen) }
            desktop.observeFocus = { handler in
                (self.announce, self.isObserved) = (handler, true)
                return { self.isObserved = false }
            }
            return desktop
        }
    }

    private let settings = SwitcherSettings(isEnabled: true, exceptions: [
        AppException(bundleIdentifier: "com.vmware.fusion", shortcutOff: .inFullScreen),
        AppException(bundleIdentifier: "com.example.remote", shortcutOff: .always)
    ])

    @Test func commandTabIsLeftToAListedAppWhileItIsInFront() throws {
        let front = Front()
        let switcher = try #require(WindowSwitcher(taps: nil, settings: settings, desktop: front.desktop))
        var changes = 0
        switcher.onShortcutOffChanged = { changes += 1 }
        #expect(!switcher.isShortcutOff)
        front.bundleID = "com.example.remote"
        front.announce()
        #expect(switcher.isShortcutOff && changes == 1)
        // The same answer again is no change.
        front.announce()
        #expect(changes == 1)
        front.bundleID = "com.apple.finder"
        front.announce()
        #expect(!switcher.isShortcutOff && changes == 2)
        switcher.stop()
    }

    @Test func anAppListedForFullScreenOnlyCountsWhileItIsInFullScreen() throws {
        let front = Front()
        front.bundleID = "com.vmware.fusion"
        let switcher = try #require(WindowSwitcher(taps: nil, settings: settings, desktop: front.desktop))
        #expect(!switcher.isShortcutOff)
        front.isFullScreen = true
        front.announce()
        #expect(switcher.isShortcutOff)
        switcher.stop()
    }

    @Test func theAppInFrontWhenTheSwitcherStartsCountsAtOnce() throws {
        let front = Front()
        front.bundleID = "com.example.remote"
        let switcher = try #require(WindowSwitcher(taps: nil, settings: settings, desktop: front.desktop))
        #expect(switcher.isShortcutOff)
        switcher.stop()
    }

    @Test func aChangedExceptionsListIsAppliedToTheAppInFront() throws {
        let front = Front()
        front.bundleID = "com.example.remote"
        let switcher = try #require(WindowSwitcher(taps: nil, settings: settings, desktop: front.desktop))
        switcher.update(SwitcherSettings(isEnabled: true, exceptions: []))
        #expect(!switcher.isShortcutOff)
        switcher.stop()
    }

    @Test func stoppingEndsTheWatchOnTheAppInFront() throws {
        let front = Front()
        let switcher = try #require(WindowSwitcher(taps: nil, settings: settings, desktop: front.desktop))
        #expect(front.isObserved)
        switcher.stop()
        #expect(!front.isObserved)
    }
}
