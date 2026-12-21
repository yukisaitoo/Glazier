import CoreGraphics
@testable import DesktopModel
import Testing

struct LastFocusedWindowResolverTests {
    private func window(
        _ id: CGWindowID, rank: Int, pid: pid_t = 500, spaces: [UInt64] = [4], minimised: Bool = false, hiddenApp: Bool = false,
        inactiveTab: Bool = false
    ) -> DesktopWindow {
        DesktopWindow(
            id: id, processID: pid, bundleIdentifier: nil, title: "", frame: nil, spaceIDs: spaces, isMinimized: minimised,
            isFullscreen: false, isOfHiddenApp: hiddenApp, isInactiveTab: inactiveTab, focusRank: rank)
    }

    private func resolve(_ windows: [DesktopWindow]) -> CGWindowID? {
        LastFocusedWindowResolver.window(among: windows, visibleSpaces: [4], ownProcess: 999)?.id
    }

    @Test func theWindowFocusedLastWins() {
        #expect(resolve([window(10, rank: 2), window(11, rank: 0), window(12, rank: 1)]) == 11)
    }

    @Test func ourOwnWindowIsPassedOver() {
        #expect(resolve([window(10, rank: 0, pid: 999), window(11, rank: 1)]) == 11)
    }

    @Test func aWindowTheUserCannotHaveInFrontIsPassedOver() {
        let behind = window(15, rank: 5)
        #expect(resolve([window(10, rank: 0, minimised: true), behind]) == 15)
        #expect(resolve([window(11, rank: 0, hiddenApp: true), behind]) == 15)
        #expect(resolve([window(12, rank: 0, inactiveTab: true), behind]) == 15)
        #expect(resolve([window(13, rank: 0, spaces: [44]), behind]) == 15)
    }

    @Test func aWindowOnSeveralSpacesCountsWhenOneOfThemShows() {
        #expect(resolve([window(10, rank: 0, spaces: [44, 4]), window(11, rank: 1)]) == 10)
    }

    @Test func aWindowWhoseSpacesAreNotKnownYetCounts() {
        #expect(resolve([window(10, rank: 0, spaces: []), window(11, rank: 1)]) == 10)
    }

    @Test func thereIsNoneWhenNothingQualifies() {
        #expect(resolve([]) == nil)
        #expect(resolve([window(10, rank: 0, pid: 999)]) == nil)
    }
}
