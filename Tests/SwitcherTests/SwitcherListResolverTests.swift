import CoreGraphics
import DesktopModel
@testable import Switcher
import Testing

@Suite struct SwitcherListResolverTests {
    private func window(
        _ id: CGWindowID, app: String? = "Notes", bundle: String? = "com.example.notes", title: String = "", rank: Int = 0,
        created: Int = 0, minimised: Bool = false, fullScreen: Bool = false, hiddenApp: Bool = false, inactiveTab: Bool = false,
        spaces: [UInt64] = [4]
    ) -> DesktopWindow {
        DesktopWindow(
            id: id, processID: 500, bundleIdentifier: bundle, appName: app, title: title, frame: nil, spaceIDs: spaces,
            isMinimized: minimised, isFullscreen: fullScreen, isOfHiddenApp: hiddenApp, isInactiveTab: inactiveTab, focusRank: rank,
            creationOrder: created)
    }

    private func ids(_ windows: [DesktopWindow], exceptions: [AppException] = []) -> [CGWindowID] {
        SwitcherListResolver.list(of: windows, exceptions: exceptions).map(\.id)
    }

    @Test func windowsAreOrderedByAppName() {
        #expect(ids([window(1, app: "Safari"), window(2, app: "Finder"), window(3, app: "Mail")]) == [2, 3, 1])
    }

    @Test func theTitleOrdersWindowsOfOneApp() {
        #expect(ids([window(1, title: "Shopping"), window(2, title: "Budget"), window(3, title: "Notes")]) == [2, 3, 1])
    }

    @Test func namesAreOrderedAsFinderOrdersThem() {
        #expect(ids([window(1, title: "Chapter 10"), window(2, title: "chapter 2"), window(3, title: "Chapter 1")]) == [3, 2, 1])
    }

    @Test func theOlderOfTwoWindowsWithTheSameNamesComesFirst() {
        #expect(ids([window(1, title: "Untitled", created: 9), window(2, title: "Untitled", created: 3)]) == [2, 1])
    }

    @Test func whichWindowWasUsedLastDoesNotChangeTheOrder() {
        #expect(ids([window(1, app: "Safari", rank: 0), window(2, app: "Finder", rank: 5)]) == [2, 1])
    }

    @Test func anAppWithNoNameSortsFirst() {
        #expect(ids([window(1, app: "Finder"), window(2, app: nil)]) == [2, 1])
    }

    @Test func aBackgroundTabIsLeftOut() {
        #expect(ids([window(1, title: "A"), window(2, title: "B", inactiveTab: true)]) == [1])
    }

    @Test func minimisedHiddenFullScreenAndOtherSpaceWindowsAreListed() {
        let windows = [
            window(1, title: "A", minimised: true), window(2, title: "B", hiddenApp: true), window(3, title: "C", fullScreen: true),
            window(4, title: "D", spaces: [9]), window(5, title: "E", spaces: [])
        ]
        #expect(ids(windows) == [1, 2, 3, 4, 5])
    }

    @Test func theWindowsOfAnAppTheExceptionsHideAreLeftOut() {
        let windows = [window(1, app: "Finder", bundle: "com.apple.finder"), window(2, app: "FaceTime", bundle: "com.apple.FaceTime")]
        #expect(ids(windows, exceptions: AppException.builtIn) == [1])
        // In order of app name: FaceTime comes before Finder.
        #expect(ids(windows, exceptions: []) == [2, 1])
    }

    @Test func theSelectionStartsOnTheWindowFocusedLast() {
        let list = [window(1, rank: 2), window(2, rank: 0), window(3, rank: 1)]
        #expect(SwitcherListResolver.startIndex(in: list, hasFrontmostApp: true) == 1)
    }

    @Test func withNoAppInFrontTheSelectionStartsOnTheFirstWindow() {
        let list = [window(1, rank: 2), window(2, rank: 0)]
        #expect(SwitcherListResolver.startIndex(in: list, hasFrontmostApp: false) == 0)
    }

    @Test func anEmptyListHasNoStart() {
        #expect(SwitcherListResolver.startIndex(in: [], hasFrontmostApp: true) == nil)
        #expect(SwitcherListResolver.startIndex(in: [], hasFrontmostApp: false) == nil)
    }
}
