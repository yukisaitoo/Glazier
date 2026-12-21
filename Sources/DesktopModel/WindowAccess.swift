import CoreGraphics
import WindowTracking

/// The calls `WindowAccess` makes. A tracked window's element is the real one.
protocol WindowCalls: Sendable {
    func frame() -> TrackingEngine.Answer<CGRect>
    func setPosition(_ position: CGPoint) -> TrackingEngine.Answer<Void>
    func setSize(_ size: CGSize) -> TrackingEngine.Answer<Void>
}

extension TrackingEngine.WindowElement: WindowCalls {}

/// What the block of `Desktop.act(on:)` may read and write on its window. Each call waits for the window's app,
/// for as long as the Accessibility timeout when the app is hung.
///
/// Once the app has failed to answer one call in time, no later call is sent: each returns at once as failed.
/// A block that carried on would hold its worker for a timeout per call.
///
/// One block uses it, on one thread: that is what makes the unchecked `Sendable` true.
public final class WindowAccess: @unchecked Sendable {
    private let window: any WindowCalls
    /// Whether the app failed to answer a call in time.
    public private(set) var appIsBusy = false

    init(_ window: any WindowCalls) {
        self.window = window
    }

    /// Origin at the top left of the main display. Nil when the app did not answer or has no frame for the window.
    public func frame() -> CGRect? {
        ask { window.frame() }
    }

    /// False when the write did not go through.
    @discardableResult
    public func setPosition(_ position: CGPoint) -> Bool {
        ask { window.setPosition(position) } != nil
    }

    /// False when the write did not go through. True does not mean the window took the size: read `frame`.
    @discardableResult
    public func setSize(_ size: CGSize) -> Bool {
        ask { window.setSize(size) } != nil
    }

    private func ask<Value>(_ call: () -> TrackingEngine.Answer<Value>) -> Value? {
        guard !appIsBusy else { return nil }
        switch call() {
        case .value(let value): return value
        case .busy:
            appIsBusy = true
            return nil
        case .refused: return nil
        }
    }
}
