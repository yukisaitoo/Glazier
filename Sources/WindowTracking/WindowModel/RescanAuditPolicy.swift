import CoreGraphics

/// Whether the model was wrong about a window, told from a rescan that has just read them all. The model lives on
/// events, and an event can be missed: the rescan's answer is the one moment both are at hand.
///
/// The two are read a moment apart, so a difference alone proves nothing. A fault is one that two looks half a second
/// apart find with the very same values: a window that is being moved differs in another way each time.
enum RescanAuditPolicy {
    /// What the model has of one window.
    struct Held {
        let wid: CGWindowID
        var frame: CGRect?
        var isOnScreen = false
        var isMinimized = false
        /// A background tab. The window server sends no events for one, so its facts are not expected to hold.
        var isBackgroundTab = false
    }

    enum Fault: Hashable {
        case frame(CGWindowID, held: CGRect, actual: CGRect)
        case onScreen(CGWindowID, held: Bool)
        /// The window server has no such window.
        case gone(CGWindowID)
        /// The window was not in the model, and the rescan put it there.
        case missed(CGWindowID)
        case space(CGWindowID, held: [UInt64], actual: [UInt64])

        var wid: CGWindowID {
            switch self {
            case .frame(let wid, _, _), .onScreen(let wid, _), .gone(let wid), .missed(let wid), .space(let wid, _, _): return wid
            }
        }
    }

    /// Seconds between the two looks.
    static let secondLook = 0.5
    /// Seconds given to the app of a window the rescan found to describe it.
    static let acquisitionTime = 1.5
    /// A window created this short a time ago is still on its way in by its own event.
    static let arrivalTime = 2.0
    static let mostReported = 5

    /// The windows an event was missed for, of those the rescan asks their apps for (`wanted`), and what to pass as
    /// `asked` the next time. One an earlier rescan asked for was found by that one, and only its app's answer is late:
    /// no event was missed. So a missed window whose app needs a second question is never told.
    static func firstAsked(_ wanted: [CGWindowID], asked: Set<CGWindowID>, listed: Set<CGWindowID>)
        -> (new: [CGWindowID], asked: Set<CGWindowID>) {
        (wanted.filter { !asked.contains($0) }, asked.intersection(listed).union(wanted))
    }

    static func differences(_ held: [Held], rows: [CGWindowID: WsRawWindow]) -> [Fault] {
        held.compactMap { window in
            guard !window.isBackgroundTab else { return nil }
            guard let row = rows[window.wid] else { return .gone(window.wid) }
            let isOnScreen = WsWindowState.isVisible(row)
            // The minimized bit is late to clear when a window comes back, and the model waits for it on purpose.
            guard !window.isMinimized, !WsWindowState.isMinimized(row) else { return nil }
            guard isOnScreen == window.isOnScreen else { return .onScreen(window.wid, held: window.isOnScreen) }
            guard isOnScreen, let frame = window.frame, !isClose(frame, row.bounds) else { return nil }
            return .frame(window.wid, held: frame, actual: row.bounds)
        }
    }

    /// The Spaces are corrected by the very answer that shows them wrong, so there is no second look at them. The
    /// answer counts when the model held the same before the question was asked as it does now.
    static func spaceDifferences(
        asked: [CGWindowID: [UInt64]], held: [CGWindowID: [UInt64]], answered: [CGWindowID: [UInt64]]
    ) -> [Fault] {
        held.keys.sorted().compactMap { wid in
            guard let now = held[wid], now == asked[wid], let answer = answered[wid], !answer.isEmpty, !now.isEmpty,
                  Set(answer) != Set(now) else { return nil }
            return .space(wid, held: now, actual: answer)
        }
    }

    private static func isClose(_ one: CGRect, _ other: CGRect) -> Bool {
        abs(one.minX - other.minX) <= 1 && abs(one.minY - other.minY) <= 1
            && abs(one.width - other.width) <= 1 && abs(one.height - other.height) <= 1
    }
}
