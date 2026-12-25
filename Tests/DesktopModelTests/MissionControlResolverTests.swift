import CoreGraphics
@testable import DesktopModel
import XCTest

final class MissionControlResolverTests: XCTestCase {
    private let screen = CGSize(width: 2560, height: 1440)

    private func wm(_ layer: Int, _ bounds: CGRect) -> OnScreenWindow {
        OnScreenWindow(ownerName: MissionControl.windowManagerProcessName, layer: layer, bounds: bounds)
    }

    private func fullScreen(_ layer: Int) -> OnScreenWindow {
        wm(layer, CGRect(origin: .zero, size: screen))
    }

    private func gesture(_ surfaces: [OnScreenWindow]) -> MissionControl.Gesture {
        MissionControlResolver.gesture(surfaces, screenSizes: [screen])
    }

    func testNothingUpIsNoGesture() {
        XCTAssertEqual(gesture([fullScreen(0)]), MissionControl.Gesture.none)
    }

    func testFullScreenShieldIsAppExpose() {
        XCTAssertEqual(gesture([fullScreen(MissionControlResolver.exposeShieldLevel)]), .appExpose)
    }

    func testShieldWithSpacesBarIsMissionControl() {
        let bar = wm(MissionControlResolver.spacesBarLevel, CGRect(x: 0, y: 0, width: 2560, height: 120))
        XCTAssertEqual(gesture([fullScreen(MissionControlResolver.exposeShieldLevel), bar]), .missionControl)
    }

    func testShowDesktopOverlayIsShowDesktop() {
        XCTAssertEqual(gesture([fullScreen(MissionControlResolver.showDesktopOverlayLevel)]), .showDesktop)
    }

    func testSmallSurfaceAtShieldLevelIsNotAGesture() {
        let observed = wm(MissionControlResolver.exposeShieldLevel, CGRect(x: 2823, y: 771, width: 66, height: 82))
        XCTAssertEqual(gesture([observed]), MissionControl.Gesture.none)
    }

    func testShieldMatchesAnyScreenSize() {
        let small = CGSize(width: 1512, height: 982)
        let shield = wm(MissionControlResolver.exposeShieldLevel, CGRect(x: 2560, y: 0, width: small.width, height: small.height))
        XCTAssertEqual(MissionControlResolver.gesture([shield], screenSizes: [screen, small]), .appExpose)
    }

    func testOtherOwnersAtShieldLevelAreIgnored() {
        let other = OnScreenWindow(ownerName: "SomeApp", layer: MissionControlResolver.exposeShieldLevel,
            bounds: CGRect(origin: .zero, size: screen))
        XCTAssertEqual(gesture([other]), MissionControl.Gesture.none)
    }

    func testShieldWithoutBoundsIsNotAGesture() {
        let shield = OnScreenWindow(ownerName: MissionControl.windowManagerProcessName,
            layer: MissionControlResolver.exposeShieldLevel, bounds: nil)
        XCTAssertEqual(gesture([shield]), MissionControl.Gesture.none)
    }
}
