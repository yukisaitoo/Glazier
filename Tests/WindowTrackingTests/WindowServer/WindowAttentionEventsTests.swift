import CoreGraphics
import Testing
@testable import WindowTracking

struct WindowAttentionEventsTests {
    /// A click on window 700 of process 42, as an event of this record length.
    private func click(recordLength: Int64) -> (CGEventField) -> Int64 {
        { field in
            switch field {
            case WindowAttentionEvents.Fields.recordLength: recordLength
            case WindowAttentionEvents.Fields.subtype: 9
            case WindowAttentionEvents.Fields.targetPid: 42
            case WindowAttentionEvents.Fields.windowId: 700
            default: 0
            }
        }
    }

    @Test(arguments: [248, 288] as [Int64])
    func aClickIsReadAtEveryRecordLengthThatWasChecked(length: Int64) throws {
        let target = try #require(WindowAttentionEvents.target(of: click(recordLength: length)))
        #expect(target.kind == .clickActivate)
        #expect(target.pid == 42)
        #expect(target.wid == 700)
    }

    @Test func aClickOfAnyOtherRecordLengthIsDropped() {
        #expect(WindowAttentionEvents.target(of: click(recordLength: 256)) == nil)
    }
}
