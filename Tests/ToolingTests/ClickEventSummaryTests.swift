import Testing

@testable import AppShell

struct ClickEventSummaryTests {
    private static let clicked = ClickEventReading.Window(id: 700, processID: 42, app: "Notes")

    private static func reading(_ fields: [Int: Int64], under window: ClickEventReading.Window? = clicked) -> ClickEventReading {
        ClickEventReading(fields: fields, underPointer: window)
    }

    @Test func aClickThatNamesItsWindowAndProcessIsRight() {
        let summary = ClickEventSummary([Self.reading([40: 42, 50: 288, 51: 700, 83: 9])], mouseClicks: 3)
        #expect(summary.clicksAnnounced == 1)
        #expect(summary.clicksThatNamedTheRightWindow == 1)
        #expect(summary.recordLengths == [288])
        #expect(summary.mouseClicks == 3)
    }

    @Test func anotherWindowOrAnotherProcessIsWrong() {
        let summary = ClickEventSummary(
            [
                Self.reading([40: 42, 51: 701, 83: 9]), Self.reading([40: 43, 51: 700, 83: 9]),
                Self.reading([40: 42, 51: 700, 83: 9], under: nil)
            ],
            mouseClicks: 3)
        #expect(summary.clicksAnnounced == 3)
        #expect(summary.clicksThatNamedTheRightWindow == 0)
    }

    @Test func aWindowNumberThatMovedIsFoundWhateverTheSubtype() {
        let summary = ClickEventSummary([Self.reading([40: 42, 60: 700, 90: 9]), Self.reading([60: 700])], mouseClicks: 2)
        #expect(summary.clicksAnnounced == 0)
        #expect(summary.eventsWithTheWindowIDByField == [60: 2])
    }
}
