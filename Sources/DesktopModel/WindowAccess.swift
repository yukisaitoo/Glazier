import CoreGraphics
import WindowTracking

/// The calls `WindowAccess` makes. A tracked window's element is the real one.
protocol WindowCalls: Sendable {
    func frame() -> TrackingEngine.Answer<CGRect>
    func frameAndRoles() -> TrackingEngine.Answer<TrackingEngine.FrameAndRoles>
    func isResizable() -> TrackingEngine.Answer<Bool>
    func minimumSize() -> TrackingEngine.Answer<CGSize>
    func enhancedUserInterface() -> TrackingEngine.Answer<Bool>
    func setEnhancedUserInterface(_ isOn: Bool) -> TrackingEngine.Answer<Void>
    func setPosition(_ position: CGPoint) -> TrackingEngine.Answer<Void>
    func setSize(_ size: CGSize) -> TrackingEngine.Answer<Void>
}

extension TrackingEngine.WindowElement: WindowCalls {}

/// A window's frame and what kind of window it is, read together.
public struct WindowReading: Equatable, Sendable {
    /// Origin at the top left of the main display.
    public let frame: CGRect
    /// The Accessibility role, such as `AXWindow` or `AXSheet`.
    public let role: String?
    /// The Accessibility subrole, such as `AXStandardWindow` or `AXSystemDialog`.
    public let subrole: String?

    public init(frame: CGRect, role: String?, subrole: String?) {
        self.frame = frame
        self.role = role
        self.subrole = subrole
    }
}

/// What the block of `Desktop.act(on:)` may read and write on its window. Each call waits for the window's app,
/// for as long as the Accessibility timeout when the app is hung.
///
/// Once the app has failed to answer one call in time, no later call is sent: each returns at once as failed.
/// A block that carried on would hold its worker for a timeout per call. The one exception is switching
/// `AXEnhancedUserInterface` on.
///
/// One block uses it, on one thread: that is what makes the unchecked `Sendable` true.
public final class WindowAccess: @unchecked Sendable {
    private let window: any WindowCalls
    /// Whether the app failed to answer a call in time.
    public var appIsBusy: Bool { contact == .timedOut }
    private(set) var contact = TrackingEngine.Contact.notAsked
    private var takenWrites = 0, failedWrites = 0

    init(_ window: any WindowCalls) {
        self.window = window
    }

    /// Whether the window was asked to move or resize, and refused each time. A window that took a write and stayed
    /// where it was did not refuse: it may be at its smallest size.
    public var refusedEveryWrite: Bool { failedWrites > 0 && takenWrites == 0 && !appIsBusy }

    /// Origin at the top left of the main display. Nil when the app did not answer or has no frame for the window.
    public func frame() -> CGRect? {
        ask { window.frame() }
    }

    /// The frame with the role and the subrole, in one round trip to the app.
    public func reading() -> WindowReading? {
        ask { window.frameAndRoles() }.map { WindowReading(frame: $0.frame, role: $0.role, subrole: $0.subrole) }
    }

    /// Whether the app says the window's size can be set. True when it does not say, and when it is busy.
    public func isResizable() -> Bool {
        ask { window.isResizable() } ?? true
    }

    /// The smallest size the window takes. Nil when the app does not say.
    public func minimumSize() -> CGSize? {
        ask { window.minimumSize() }
    }

    /// The app's `AXEnhancedUserInterface` flag, which assistive apps switch on. Nil when the app does not say.
    public func enhancedUserInterface() -> Bool? {
        ask { window.enhancedUserInterface() }
    }

    /// False when the write did not go through. Switching the flag on is sent to a busy app too. It puts back what an
    /// assistive app had switched on, for the whole app, and nothing else would.
    @discardableResult
    public func setEnhancedUserInterface(_ isOn: Bool) -> Bool {
        guard !isOn else { return value(of: window.setEnhancedUserInterface(true)) != nil }
        return ask { window.setEnhancedUserInterface(false) } != nil
    }

    /// False when the write did not go through.
    @discardableResult
    public func setPosition(_ position: CGPoint) -> Bool {
        noteWrite(ask { window.setPosition(position) } != nil)
    }

    /// False when the write did not go through. True does not mean the window took the size: read `frame`.
    @discardableResult
    public func setSize(_ size: CGSize) -> Bool {
        noteWrite(ask { window.setSize(size) } != nil)
    }

    private func noteWrite(_ wasTaken: Bool) -> Bool {
        if wasTaken { takenWrites += 1 } else { failedWrites += 1 }
        return wasTaken
    }

    private func ask<Value>(_ call: () -> TrackingEngine.Answer<Value>) -> Value? {
        appIsBusy ? nil : value(of: call())
    }

    private func value<Value>(of answer: TrackingEngine.Answer<Value>) -> Value? {
        switch answer {
        case .value(let value):
            noteAnswer()
            return value
        case .busy:
            contact = .timedOut
            return nil
        case .refused:
            noteAnswer()
            return nil
        }
    }

    /// A timeout stands: the one call still sent after it is no proof that the app is well.
    private func noteAnswer() {
        if contact == .notAsked { contact = .answered }
    }
}
