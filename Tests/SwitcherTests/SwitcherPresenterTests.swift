import AppKit
import DesktopModel
@testable import Switcher
import Testing

@MainActor
@Suite struct SwitcherPresenterTests {
    /// The main display, 1050 high with a menu bar of 25, and a second display to its right that starts 100 lower.
    private let main = DesktopDisplay(
        id: 1, frame: CGRect(x: 0, y: 0, width: 1680, height: 1050), visibleFrame: CGRect(x: 0, y: 25, width: 1680, height: 1025))
    private let second = DesktopDisplay(
        id: 2, frame: CGRect(x: 1680, y: 100, width: 1920, height: 1080), visibleFrame: CGRect(x: 1680, y: 100, width: 1920, height: 1080))

    @Test func thePanelIsCentredOnTheDisplaysVisiblePart() {
        let frame = SwitcherPresenter.frame(ofPanel: CGSize(width: 800, height: 300), on: main, mainHeight: 1050)
        #expect(frame.minX == 440)
        // 362.5 from the top of the visible part, which begins 25 down: AppKit measures 1050 - 387.5 - 300 up from the bottom.
        #expect(frame.minY == 362.5)
        #expect(frame.size == CGSize(width: 800, height: 300))
    }

    @Test func onASecondDisplayItIsMeasuredFromTheMainDisplaysBottom() {
        let frame = SwitcherPresenter.frame(ofPanel: CGSize(width: 920, height: 280), on: second, mainHeight: 1050)
        // The display begins at 1680 and is 1920 wide: 500 is left on each side of a panel 920 wide.
        #expect(frame.minX == 2180)
        // 400 from the display's top, which is 100 below the main display's: 1050 - 500 - 280.
        #expect(frame.minY == 270)
    }

    /// The panel is not put on screen: it is only told its place.
    @Test func thePanelsGlassFollowsTheAppearanceAtEachLayout() {
        let panel = SwitcherPanel(content: NSView()), frame = NSRect(x: 0, y: 0, width: 300, height: 200)
        panel.place(at: frame, isDark: false)
        #expect(panel.appearance?.name == .vibrantLight && panel.frame == frame)
        panel.place(at: frame, isDark: true)
        #expect(panel.appearance?.name == .vibrantDark)
    }

    @Test func aTileShowsThePictureWhenThereIsOne() throws {
        let capture = try #require(SwitcherSample.picture(of: CGSize(width: 900, height: 700), tint: 0))
        let picture = SwitcherPresenter.picture(capture, windowSize: CGSize(width: 800, height: 600), awaitsPictures: true)
        // The picture's own area, which a sheet can make larger than the window.
        #expect(picture == .captured(CGSize(width: 900, height: 700)))
    }

    @Test func aTileKeepsTheWindowsShapeWhileItsPictureIsToCome() {
        let size = CGSize(width: 800, height: 600)
        #expect(SwitcherPresenter.picture(nil, windowSize: size, awaitsPictures: true) == .awaited(windowSize: size))
    }

    @Test func aTileShowsTheIconAloneWithoutScreenRecordingOrWithoutASize() {
        #expect(SwitcherPresenter.picture(nil, windowSize: CGSize(width: 800, height: 600), awaitsPictures: false) == .icon)
        #expect(SwitcherPresenter.picture(nil, windowSize: nil, awaitsPictures: true) == .icon)
        #expect(SwitcherPresenter.picture(nil, windowSize: .zero, awaitsPictures: true) == .icon)
    }

    @Test func thePanelWaitsForTheWindowsThatCanHaveDrawnSomethingNew() {
        func window(_ id: CGWindowID, isMinimized: Bool = false, isOfHiddenApp: Bool = false) -> DesktopWindow {
            DesktopWindow(
                id: id, processID: 1, bundleIdentifier: nil, appName: nil, title: "", frame: nil, spaceIDs: [1],
                isMinimized: isMinimized, isFullscreen: false, isOfHiddenApp: isOfHiddenApp, isInactiveTab: false,
                focusRank: 0, creationOrder: 0)
        }
        let inView = [window(1), window(2, isMinimized: true), window(3, isOfHiddenApp: true), window(4)]
        #expect(SwitcherPresenter.awaited(inView) == [1, 4])
    }

    @Test func aPanelLargerThanTheDisplayStartsAtItsCorner() {
        let frame = SwitcherPresenter.frame(ofPanel: CGSize(width: 2000, height: 1200), on: main, mainHeight: 1050)
        #expect(frame.minX == 0)
        #expect(frame.maxY == 1025)
    }
}
