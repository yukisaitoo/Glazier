import CoreGraphics
import DesktopModel
@testable import Switcher
import Testing
import TestSupport

@Suite struct TileContentTests {
    private func window(
        title: String = "Report", isMinimized: Bool = false, isOfHiddenApp: Bool = false,
        offers commands: Set<DesktopWindow.Command> = Set(DesktopWindow.Command.allCases)
    ) -> DesktopWindow {
        var window = DesktopWindow.madeUp(
            5, appName: "Pages", title: title, isMinimized: isMinimized, isOfHiddenApp: isOfHiddenApp)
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
