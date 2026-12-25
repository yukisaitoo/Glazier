import CoreGraphics
import DesktopModel
@testable import Switcher
import Testing

@MainActor
@Suite struct WindowSwitcherTests {
    /// A desktop whose app in front the test sets, and whose focus changes the test announces.
    private final class Front {
        var bundleID: String? = "com.apple.finder"
        var announce: @MainActor () -> Void = {}
        var isObserved = false

        @MainActor var desktop: SwitcherDesktop {
            var desktop = SwitcherDesktop(windows: { [] })
            desktop.frontAppBundleID = { self.bundleID }
            desktop.observeFocus = { handler in
                (self.announce, self.isObserved) = (handler, true)
                return { self.isObserved = false }
            }
            return desktop
        }
    }

    private let settings = SwitcherSettings(isEnabled: true, exceptions: [
        AppException(bundleIdentifier: "com.example.remote", getsCommandTab: true)
    ])

    @Test func commandTabIsLeftToAListedAppWhileItIsInFront() throws {
        let front = Front()
        let switcher = try #require(WindowSwitcher(taps: nil, settings: settings, desktop: front.desktop))
        var changes = 0
        switcher.onFrontAppGetsCommandTabChanged = { changes += 1 }
        #expect(!switcher.frontAppGetsCommandTab)
        front.bundleID = "com.example.remote"
        front.announce()
        #expect(switcher.frontAppGetsCommandTab && changes == 1)
        // The same answer again is no change.
        front.announce()
        #expect(changes == 1)
        front.bundleID = "com.apple.finder"
        front.announce()
        #expect(!switcher.frontAppGetsCommandTab && changes == 2)
        switcher.stop()
    }

    @Test func theAppInFrontWhenTheSwitcherStartsCountsAtOnce() throws {
        let front = Front()
        front.bundleID = "com.example.remote"
        let switcher = try #require(WindowSwitcher(taps: nil, settings: settings, desktop: front.desktop))
        #expect(switcher.frontAppGetsCommandTab)
        switcher.stop()
    }

    @Test func aChangedExceptionsListIsAppliedToTheAppInFront() throws {
        let front = Front()
        front.bundleID = "com.example.remote"
        let switcher = try #require(WindowSwitcher(taps: nil, settings: settings, desktop: front.desktop))
        switcher.update(SwitcherSettings(isEnabled: true, exceptions: []))
        #expect(!switcher.frontAppGetsCommandTab)
        switcher.stop()
    }

    @Test func picturesAreAskedForAtTheLargestSizeAnyDisplayDrawsThemAt() throws {
        let frame = CGRect(x: 0, y: 0, width: 1680, height: 1050)
        func largest(_ displays: [DesktopDisplay]) throws -> CGSize {
            var (desktop, asked) = (SwitcherDesktop(windows: { [] }), CGSize.zero)
            desktop.displays = { displays }
            desktop.setPictureMaxPixelSize = { asked = $1 }
            let switcher = try #require(WindowSwitcher(taps: nil, settings: settings, desktop: desktop))
            defer { switcher.stop() }
            return asked
        }
        // 0 is no display. Any other ID may be a connected one, whose real width would count.
        let one = DesktopDisplay(id: 0, frame: frame, visibleFrame: frame, scale: 1)
        let two = DesktopDisplay(id: 0, frame: frame, visibleFrame: frame, scale: 2)
        let single = try largest([one])
        #expect(single.height > 0)
        #expect(try largest([one, two]) == CGSize(width: single.width * 2, height: single.height * 2))
    }

    @Test func stoppingEndsTheWatchOnTheAppInFront() throws {
        let front = Front()
        let switcher = try #require(WindowSwitcher(taps: nil, settings: settings, desktop: front.desktop))
        #expect(front.isObserved)
        switcher.stop()
        #expect(!front.isObserved)
    }

    @Test func anOpeningThatMissionControlRefusesIsReportedOnce() throws {
        let desktop = SwitcherDesktop(prepareToShow: { false }, windows: { [] })
        let switcher = try #require(WindowSwitcher(taps: nil, settings: settings, desktop: desktop))
        var ended: [SwitcherSession] = []
        switcher.onEnded = { ended.append($0) }
        switcher.triggerPressed()
        #expect(ended.map(\.ending) == [.refused] && ended.first?.secondsUntilShown == nil)
        switcher.stop()
        #expect(ended.count == 1)
    }
}
