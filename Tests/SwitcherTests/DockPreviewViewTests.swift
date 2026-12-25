import AppKit
import DesktopModel
@testable import Switcher
import Testing

/// The view alone, in no window, with made-up clicks handed to it.
@MainActor
@Suite struct DockPreviewViewTests {
    private let windows = SwitcherSample.windows(3)
    private let view = DockPreviewView()
    /// In the panel's own coordinates, y growing downward: the middle of the first tile's picture, its close button, and
    /// the panel's padding.
    private let picture = CGPoint(x: 100, y: 100), closeButton = CGPoint(x: 21, y: 23), padding = CGPoint(x: 3, y: 3)

    private func show() {
        _ = view.show(
            windows.map { TileContent($0, icon: nil, capture: nil) }, look: .dockPreview(isDark: false, scale: 2),
            layout: DockPreviewLayout(size: .medium),
            room: CGSize(width: 2000, height: 1000))
    }

    /// Presses the left button at one point and lets go of it at another. Returns what the view announced.
    private func click(from start: CGPoint, to end: CGPoint, between: () -> Void = {}) throws -> [String] {
        var announced: [String] = []
        view.onPick = { announced.append("pick \($0)") }
        view.onCommand = { announced.append("\($0) \($1)") }
        view.mouseDown(with: try event(.leftMouseDown, at: start))
        between()
        view.mouseUp(with: try event(.leftMouseUp, at: end))
        return announced
    }

    /// An event's own y grows upward.
    private func event(_ type: NSEvent.EventType, at point: CGPoint) throws -> NSEvent {
        try #require(NSEvent.mouseEvent(
            with: type, location: CGPoint(x: point.x, y: view.bounds.height - point.y), modifierFlags: [], timestamp: 0, windowNumber: 0,
            context: nil, eventNumber: 0, clickCount: 1, pressure: 1))
    }

    @Test func aClickOnATilePicksItsWindowAndOneOnAButtonIsACommand() throws {
        show()
        #expect(try click(from: picture, to: picture) == ["pick \(windows[0].id)"])
        #expect(try click(from: closeButton, to: closeButton) == ["close \(windows[0].id)"])
    }

    @Test func aPressThatEndsSomewhereElseDoesNothing() throws {
        show()
        #expect(try click(from: picture, to: closeButton).isEmpty)
        #expect(try click(from: padding, to: picture).isEmpty)
        #expect(try click(from: padding, to: padding).isEmpty)
        // Outside the panel, where a click closes the switcher.
        #expect(try click(from: CGPoint(x: -50, y: -50), to: CGPoint(x: -50, y: -50)).isEmpty)
    }

    @Test func theTileUnderAPointerThatComesInLightsUpBeforeItMovesAgain() throws {
        show()
        let entered = try #require(NSEvent.enterExitEvent(
            with: .mouseEntered, location: CGPoint(x: picture.x, y: view.bounds.height - picture.y), modifierFlags: [], timestamp: 0,
            windowNumber: 0, context: nil, eventNumber: 0, trackingNumber: 0, userData: nil))
        view.mouseEntered(with: entered)
        #expect(view.hovered == .tile(windows[0].id))
    }

    @Test func aPressIsForgottenWhenThePreviewGoes() throws {
        show()
        let announced = try click(from: picture, to: picture) {
            view.clear()
            show()
        }
        #expect(announced.isEmpty)
    }
}
