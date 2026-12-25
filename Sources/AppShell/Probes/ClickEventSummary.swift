#if DEBUG
import CoreGraphics

/// One event of the kind that announces a click on another app's window, beside the window that was under the pointer.
struct ClickEventReading: Encodable, Equatable, Sendable {
    struct Window: Encodable, Equatable, Sendable {
        let id: Int64
        let processID: Int64
        let app: String
    }

    /// The numbers `WindowAttentionEvents` reads an event by, written out again so that the check does not rest on the
    /// code it checks.
    private enum Field {
        static let processID = 40
        static let recordLength = 50
        static let windowID = 51
        static let subtype = 83
    }

    /// The subtype of a click that activates another app's window.
    private static let clickSubtype: Int64 = 9

    /// Every field that is not zero, by its number.
    let fields: [Int: Int64]
    let underPointer: Window?

    var recordLength: Int64 { fields[Field.recordLength] ?? 0 }
    var isClick: Bool { fields[Field.subtype] == Self.clickSubtype }

    var namesTheWindowUnderThePointer: Bool {
        guard let underPointer else { return false }
        return fields[Field.windowID] == underPointer.id && fields[Field.processID] == underPointer.processID
    }

    /// The fields that hold the number of the window under the pointer: where to look if the layout has moved.
    var fieldsWithTheWindowID: [Int] {
        guard let underPointer else { return [] }
        return fields.filter { $0.value == underPointer.id }.keys.sorted()
    }
}

/// Whether the events still say which window was clicked, in the fields the app reads.
struct ClickEventSummary: Encodable, Equatable {
    let mouseClicks: Int
    let events: Int
    let recordLengths: [Int64]
    let clicksAnnounced: Int
    let clicksThatNamedTheRightWindow: Int
    /// How many events held the right window's number in each field, whatever their subtype.
    let eventsWithTheWindowIDByField: [Int: Int]

    init(_ readings: [ClickEventReading], mouseClicks: Int) {
        let clicks = readings.filter(\.isClick)
        self.mouseClicks = mouseClicks
        events = readings.count
        recordLengths = Set(readings.map(\.recordLength)).sorted()
        clicksAnnounced = clicks.count
        clicksThatNamedTheRightWindow = clicks.filter(\.namesTheWindowUnderThePointer).count
        eventsWithTheWindowIDByField = readings.flatMap(\.fieldsWithTheWindowID).reduce(into: [:]) { $0[$1, default: 0] += 1 }
    }
}
#endif
