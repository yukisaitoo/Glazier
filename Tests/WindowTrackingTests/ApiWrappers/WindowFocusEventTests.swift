import CoreGraphics
import XCTest
@testable import WindowTracking

final class WindowFocusEventTests: XCTestCase {
    private func records(windowId: CGWindowID) -> [[UInt8]] {
        var records = [[UInt8]]()
        WindowFocusEvent.post(windowId: windowId) { pointer in
            records.append(Array(UnsafeBufferPointer(start: pointer, count: WindowFocusEvent.bufferSize)))
        }
        return records
    }

    /// Every byte of the press: a point off the window's content, twice, the window, and zeroes up to the length the
    /// WindowServer reads, past the 0xF8 the record declares.
    func testThePressIsExactlyTheRecordTheWindowServerReads() {
        var expected = [UInt8](repeating: 0, count: 0x100)
        func put<T>(_ value: T, at offset: Int) {
            withUnsafeBytes(of: value) { expected.replaceSubrange(offset ..< offset + $0.count, with: $0) }
        }
        put(UInt32(0xF8), at: 0x04)
        put(UInt32(1), at: 0x08)
        put(CGPoint(x: 300_000, y: 300_000), at: 0x10)
        put(CGPoint(x: 300_000, y: 300_000), at: 0x20)
        put(UInt8(0x10), at: 0x3A)
        put(UInt32(0xFEDC_BA98), at: 0x3C)
        XCTAssertEqual(records(windowId: 0xFEDC_BA98).first, expected)
    }

    func testAReleaseFollowsAndDiffersOnlyInTheEventType() {
        let events = records(windowId: 7)
        XCTAssertEqual(events.count, 2)
        XCTAssertEqual(events.map { $0[0x08] }, [1, 2])
        var release = events[1]
        release[0x08] = events[0][0x08]
        XCTAssertEqual(release, events[0])
    }
}
