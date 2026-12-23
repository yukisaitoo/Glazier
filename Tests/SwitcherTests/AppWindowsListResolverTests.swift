import CoreGraphics
import DesktopModel
@testable import Switcher
import Testing

@Suite struct AppWindowsListResolverTests {
    private func window(
        _ id: CGWindowID, pid: pid_t = 1, focus: Int = 0, creation: Int = 0, isMinimized: Bool = false, isTab: Bool = false,
        spaces: [UInt64] = [10], appHidden: Bool = false
    ) -> DesktopWindow {
        DesktopWindow(
            id: id, processID: pid, bundleIdentifier: nil, title: "\(id)", frame: nil, spaceIDs: spaces, isMinimized: isMinimized,
            isFullscreen: false, isOfHiddenApp: appHidden, isInactiveTab: isTab, focusRank: focus, creationOrder: creation)
    }

    private func list(
        _ windows: [DesktopWindow], pid: pid_t = 1, currentSpaceOnly: Bool = false, visible: [UInt64] = [10]
    ) -> [CGWindowID] {
        AppWindowsListResolver.list(of: windows, processID: pid, currentSpaceOnly: currentSpaceOnly, visibleSpaces: visible).map(\.id)
    }

    @Test func onlyTheAppsOwnWindowsAreListed() {
        #expect(list([window(1), window(2, pid: 2), window(3, focus: 1)]) == [1, 3])
        #expect(list([window(1)], pid: 9).isEmpty)
    }

    @Test func aTabThatIsNotShowingIsLeftOut() {
        #expect(list([window(1), window(2, focus: 1, isTab: true)]) == [1])
    }

    @Test func windowsOnEverySpaceAreListedUnlessOnlyTheCurrentOneIsAskedFor() {
        let windows = [window(1, spaces: [10]), window(2, focus: 1, spaces: [20])]
        #expect(list(windows) == [1, 2])
        #expect(list(windows, currentSpaceOnly: true) == [1])
    }

    @Test func aMinimisedWindowIsKeptThoughItHasNoSpace() {
        let windows = [window(1), window(2, focus: 1, isMinimized: true, spaces: [])]
        #expect(list(windows, currentSpaceOnly: true) == [1, 2])
    }

    @Test func theCurrentSpaceIsEveryDisplaysOwn() {
        let windows = [window(1, spaces: [10]), window(2, focus: 1, spaces: [20]), window(3, focus: 2, spaces: [30])]
        #expect(list(windows, currentSpaceOnly: true, visible: [10, 20]) == [1, 2])
    }

    @Test func theWindowFocusedLastComesFirst() {
        #expect(list([window(1, focus: 2), window(2, focus: 0), window(3, focus: 1)]) == [2, 3, 1])
    }

    @Test func minimisedWindowsComeLast() {
        #expect(list([window(1, focus: 0, isMinimized: true), window(2, focus: 1), window(3, focus: 2)]) == [2, 3, 1])
    }

    @Test func aHiddenAppsWindowsKeepTheirOrder() {
        #expect(list([window(1, focus: 1, appHidden: true), window(2, focus: 0, appHidden: true)]) == [2, 1])
    }

    @Test func theOlderOfTwoWindowsFocusedAtOnceComesFirst() {
        #expect(list([window(1, creation: 2), window(2, creation: 1)]) == [2, 1])
    }
}
