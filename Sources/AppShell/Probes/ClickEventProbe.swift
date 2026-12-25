#if DEBUG
import AppKit
import DesktopModel
import Input
import Synchronization

/// Listens for the events that announce a click on another app's window while the owner clicks around, and notes which
/// window was under the pointer at each. It hears that one kind of event, swallows nothing and moves nothing.
@MainActor
enum ClickEventProbe {
    struct Result: Encodable {
        let tapCreated: Bool
        let summary: ClickEventSummary
        let readings: [ClickEventReading]
    }

    private final class Readings: Sendable {
        let all = Mutex<[ClickEventReading]>([])
    }

    /// Past every field number known to be in use.
    private nonisolated static let fieldNumbers: Range<UInt32> = 0..<256

    static func run(seconds: Int) async -> Result {
        let taps = EventTapService(), readings = Readings()
        let tap = taps.add("click events", at: .cgAnnotatedSessionEventTap, events: Desktop.clickEvents, canSwallow: false) { type, event in
            guard type != .tapDisabledByTimeout, type != .tapDisabledByUserInput else { return event }
            let reading = ClickEventReading(fields: fields(of: event), underPointer: windowUnderPointer())
            readings.all.withLock { $0.append(reading) }
            return event
        }
        let clicksBefore = clickCount()
        if tap != nil { try? await Task.sleep(for: .seconds(seconds)) }
        let clicks = Int(clickCount() &- clicksBefore)
        tap.map(taps.remove)
        let all = readings.all.withLock { $0 }
        return Result(tapCreated: tap != nil, summary: ClickEventSummary(all, mouseClicks: clicks), readings: all)
    }

    /// macOS's own count of presses, which needs no tap that hears them.
    private static func clickCount() -> UInt32 {
        CGEventSource.counterForEventType(.combinedSessionState, eventType: .leftMouseDown)
    }

    private nonisolated static func fields(of event: CGEvent) -> [Int: Int64] {
        fieldNumbers.reduce(into: [:]) { found, number in
            guard let field = CGEventField(rawValue: number) else { return }
            let value = event.getIntegerValueField(field)
            if value != 0 { found[Int(number)] = value }
        }
    }

    /// The list is ordered from front to back.
    private nonisolated static func windowUnderPointer() -> ClickEventReading.Window? {
        guard let pointer = CGEvent(source: nil)?.location else { return nil }
        let listed = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []
        for window in listed {
            guard window[kCGWindowLayer as String] as? Int == 0, (window[kCGWindowAlpha as String] as? Double ?? 0) > 0,
                let bounds = window[kCGWindowBounds as String] as? NSDictionary,
                CGRect(dictionaryRepresentation: bounds)?.contains(pointer) == true,
                let id = window[kCGWindowNumber as String] as? Int64, let processID = window[kCGWindowOwnerPID as String] as? Int64
            else { continue }
            return ClickEventReading.Window(id: id, processID: processID, app: window[kCGWindowOwnerName as String] as? String ?? "?")
        }
        return nil
    }
}
#endif
