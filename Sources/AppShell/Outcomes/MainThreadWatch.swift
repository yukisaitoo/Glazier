import Foundation

/// Tells of each turn of the main run loop that took long enough for the user to feel it. It hears of a turn's start
/// and end from the run loop, so it costs two looks at the clock a turn and wakes nothing.
@MainActor
final class MainThreadWatch {
    /// Seconds.
    static let longTurn = 0.1

    private var began: TimeInterval?
    private let onLongTurn: (TimeInterval) -> Void

    /// Watches for as long as the app runs.
    init(onLongTurn: @escaping (TimeInterval) -> Void) {
        self.onLongTurn = onLongTurn
        observe(.afterWaiting, order: CFIndex.min) { $0.began = ProcessInfo.processInfo.systemUptime }
        // Last, so that the time to send the frame counts too.
        // See docs/research/main-thread.md "A frame is sent just before the run loop sleeps".
        observe(.beforeWaiting, order: CFIndex.max) { $0.ended() }
    }

    private func ended() {
        guard let began else { return }
        self.began = nil
        let took = ProcessInfo.processInfo.systemUptime - began
        if took >= Self.longTurn { onLongTurn(took) }
    }

    private func observe(_ activity: CFRunLoopActivity, order: CFIndex, _ body: @escaping @MainActor (MainThreadWatch) -> Void) {
        let observer = CFRunLoopObserverCreateWithHandler(nil, activity.rawValue, true, order) { [weak self] _, _ in
            MainActor.assumeIsolated { if let self { body(self) } }
        }
        CFRunLoopAddObserver(CFRunLoopGetMain(), observer, .commonModes)
    }
}
