import CoreGraphics
@testable import Snapping
import Testing

/// A window that, like a real one, cannot be larger than the display its top left corner is on.
private final class WindowOnDisplays: SnapWindow {
    enum Call: Equatable {
        case size(CGSize)
        case position(CGPoint)
    }

    let displays: [CGRect]
    var current: CGRect
    var isAnswering = true
    var calls: [Call] = []

    init(displays: [CGRect], frame: CGRect) {
        self.displays = displays
        current = frame
    }

    func frame() -> CGRect? { isAnswering ? current : nil }

    func setPosition(_ position: CGPoint) -> Bool {
        calls.append(.position(position))
        guard isAnswering else { return false }
        current.origin = position
        return true
    }

    func setSize(_ size: CGSize) -> Bool {
        calls.append(.size(size))
        guard isAnswering, let display = displays.first(where: { $0.contains(current.origin) }) else { return false }
        current.size = CGSize(width: min(size.width, display.width), height: min(size.height, display.height))
        return true
    }
}

struct FrameWriterTests {
    private let small = CGRect(x: 0, y: 0, width: 1000, height: 800)
    private let large = CGRect(x: 1000, y: 0, width: 2000, height: 1200)

    @Test func aFrameIsWrittenAsSizeThenPositionThenSize() {
        let window = WindowOnDisplays(displays: [small], frame: CGRect(x: 100, y: 100, width: 300, height: 200))
        let target = CGRect(x: 0, y: 0, width: 500, height: 800)
        #expect(FrameWriter.write(target, to: window) == target)
        #expect(window.calls == [.size(target.size), .position(target.origin), .size(target.size)])
    }

    @Test func aWindowMovedToALargerDisplayGetsTheSizeItsOldDisplayRefused() {
        let window = WindowOnDisplays(displays: [small, large], frame: CGRect(x: 100, y: 100, width: 300, height: 200))
        let target = CGRect(x: 1000, y: 0, width: 1800, height: 1000)
        #expect(FrameWriter.write(target, to: window) == target)
    }

    @Test func theFrameReturnedIsTheOneTheWindowTook() {
        let window = WindowOnDisplays(displays: [small], frame: CGRect(x: 100, y: 100, width: 300, height: 200))
        let result = FrameWriter.write(CGRect(x: 0, y: 0, width: 1400, height: 900), to: window)
        #expect(result == small)
    }

    @Test func nothingIsReturnedWhenTheAppDoesNotAnswer() {
        let window = WindowOnDisplays(displays: [small], frame: CGRect(x: 100, y: 100, width: 300, height: 200))
        window.isAnswering = false
        #expect(FrameWriter.write(CGRect(x: 0, y: 0, width: 500, height: 800), to: window) == nil)
    }
}
