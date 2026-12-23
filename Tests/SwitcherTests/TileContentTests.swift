import CoreGraphics
import DesktopModel
@testable import Switcher
import Testing

@Suite struct TileContentTests {
    private func window(
        title: String = "Report", isMinimized: Bool = false, isOfHiddenApp: Bool = false,
        offers commands: Set<DesktopWindow.Command> = Set(DesktopWindow.Command.allCases)
    ) -> DesktopWindow {
        var window = DesktopWindow(
            id: 5, processID: 1, bundleIdentifier: nil, appName: "Pages", title: title, frame: nil, spaceIDs: [1],
            isMinimized: isMinimized, isFullscreen: false, isOfHiddenApp: isOfHiddenApp, isInactiveTab: false, focusRank: 0,
            creationOrder: 0)
        window.offeredCommands = commands
        return window
    }

    private func content(_ window: DesktopWindow) -> TileContent { TileContent(window, icon: nil, picture: .icon, capture: nil) }

    @Test func aMinimisedWindowAndOneOfAHiddenAppAreDimmed() {
        #expect(!content(window()).isDimmed)
        #expect(content(window(isMinimized: true)).isDimmed && content(window(isMinimized: true)).isMinimized)
        #expect(content(window(isOfHiddenApp: true)).isDimmed && !content(window(isOfHiddenApp: true)).isMinimized)
    }

    @Test func theButtonsAreTheOnesTheWindowOffersInATitleBarsOrder() {
        #expect(content(window()).buttons == [.close, .toggleMinimized, .toggleFullScreen])
        #expect(content(window(offers: [.toggleFullScreen, .close])).buttons == [.close, .toggleFullScreen])
        #expect(content(window(offers: [])).buttons.isEmpty)
    }

    @Test func aWindowWithNoTitleGoesByItsAppsName() {
        #expect(content(window()).title == "Report")
        #expect(content(window(title: "")).title == "Pages")
    }
}
