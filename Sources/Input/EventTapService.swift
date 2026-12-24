import CoreGraphics
import Foundation
import Synchronization

/// The app's only owner of event taps. Every tap runs on this service's one thread, never on the main run loop:
/// a tap that can swallow events stalls them system-wide while its callback waits.
/// See docs/research/main-thread.md "A stalled main thread kills every tap that runs on it".
@MainActor
public final class EventTapService {
    /// Called on the tap thread for every event the tap sees. Return the event to let it through, or nil to
    /// swallow it. It must return fast: see docs/research/input.md "An active event tap is disabled by macOS if its callback is slow".
    /// It is also called, with what it returns ignored, when macOS has disabled the tap and the service has
    /// switched it back on: the type is then `.tapDisabledByTimeout` or `.tapDisabledByUserInput`.
    public typealias Handler = @Sendable (CGEventType, CGEvent) -> CGEvent?

    /// One running tap.
    public struct Tap {
        fileprivate let port: CFMachPort
        fileprivate let source: CFRunLoopSource
        fileprivate let context: Unmanaged<TapContext>
    }

    /// Called with a tap's name after macOS has switched it off and the service has switched it back on.
    public var onDisabled: (_ name: String, _ byTimeout: Bool) -> Void = { _, _ in }

    private let runLoop: CFRunLoop
    private var taps: [Tap] = []

    public init() {
        let ready = DispatchSemaphore(value: 0)
        let started = StartedRunLoop()
        // @Sendable: this runs on the new thread. See docs/architecture.md "Threads".
        let thread = Thread { @Sendable in
            started.runLoop = CFRunLoopGetCurrent()
            // A run loop with nothing to wait on returns at once. This port keeps it waiting until a tap is added.
            RunLoop.current.add(NSMachPort(), forMode: .common)
            ready.signal()
            CFRunLoopRun()
        }
        thread.name = "Glazier event taps"
        thread.qualityOfService = .userInteractive
        thread.start()
        ready.wait()
        // The thread sets the run loop before it signals.
        guard let runLoop = started.runLoop else { preconditionFailure("the tap thread signalled before it set its run loop") }
        self.runLoop = runLoop
    }

    /// Starts a tap, or returns nil when macOS will not create it. That is what happens without Accessibility:
    /// see docs/research/permissions.md "An event tap cannot be created before Accessibility is granted".
    /// With `startsEnabled` false the tap sees nothing until `setEnabled` switches it on. `name` is for `onDisabled`.
    public func add(
        _ name: String, at location: CGEventTapLocation, events: CGEventMask, canSwallow: Bool, startsEnabled: Bool = true,
        handler: @escaping Handler
    ) -> Tap? {
        // @Sendable: this runs on the tap thread. See docs/architecture.md "Threads".
        let wasDisabled: @Sendable (Bool) -> Void = { [weak self] byTimeout in
            DispatchQueue.main.async { MainActor.assumeIsolated { self?.onDisabled(name, byTimeout) } }
        }
        let context = Unmanaged.passRetained(TapContext(handler, isWanted: startsEnabled, wasDisabled: wasDisabled))
        let port = CGEvent.tapCreate(
            tap: location, place: .headInsertEventTap, options: canSwallow ? .defaultTap : .listenOnly,
            eventsOfInterest: events, callback: eventTapCallback, userInfo: context.toOpaque()
        )
        guard let port, let source = CFMachPortCreateRunLoopSource(nil, port, 0) else {
            context.release()
            return nil
        }
        // macOS hands a new tap over switched on.
        if !startsEnabled { CGEvent.tapEnable(tap: port, enable: false) }
        // Set before the source is added, so the callback never runs without it.
        context.takeUnretainedValue().port = port
        CFRunLoopAddSource(runLoop, source, .commonModes)
        CFRunLoopWakeUp(runLoop)
        let tap = Tap(port: port, source: source, context: context)
        taps.append(tap)
        return tap
    }

    /// Switches a tap on or off. A tap that is off costs nothing and sees nothing. Asking for the state it is
    /// already in does nothing.
    public func setEnabled(_ tap: Tap, _ isEnabled: Bool) {
        // A removed tap's context is freed.
        guard taps.contains(where: { $0.port === tap.port }) else { return }
        let context = tap.context.takeUnretainedValue()
        guard context.isWanted.exchange(isEnabled, ordering: .relaxed) != isEnabled else { return }
        CGEvent.tapEnable(tap: tap.port, enable: isEnabled)
    }

    public func remove(_ tap: Tap) {
        guard let index = taps.firstIndex(where: { $0.port === tap.port }) else { return }
        taps.remove(at: index)
        CGEvent.tapEnable(tap: tap.port, enable: false)
        CFRunLoopRemoveSource(runLoop, tap.source, .commonModes)
        // Without this the tap can linger. See docs/research/input.md "Invalidate a tap's port before releasing it".
        CFMachPortInvalidate(tap.port)
        // Released on the tap thread, after any callback already running there has returned.
        // @Sendable: this runs on the tap thread. See docs/architecture.md "Threads".
        let context = tap.context
        CFRunLoopPerformBlock(runLoop, CFRunLoopMode.commonModes.rawValue) { @Sendable in context.release() }
        CFRunLoopWakeUp(runLoop)
    }

    /// Runs `work` on the tap thread, after anything already waiting there.
    public func perform(_ work: @escaping @Sendable () -> Void) {
        CFRunLoopPerformBlock(runLoop, CFRunLoopMode.commonModes.rawValue, work)
        CFRunLoopWakeUp(runLoop)
    }

    public func removeAll() {
        taps.forEach(remove)
    }

    public var count: Int { taps.count }
}

/// What the C callback needs: the handler, and the tap's own port so it can switch the tap back on.
private final class TapContext: @unchecked Sendable {
    let handler: EventTapService.Handler
    let wasDisabled: @Sendable (_ byTimeout: Bool) -> Void
    /// Written once on the main actor before the tap's source joins the run loop, then only read on the tap thread.
    var port: CFMachPort?

    /// False while the tap's owner has it switched off. The callback then leaves it off.
    let isWanted: Atomic<Bool>

    init(_ handler: @escaping EventTapService.Handler, isWanted: Bool, wasDisabled: @escaping @Sendable (Bool) -> Void) {
        (self.handler, self.wasDisabled) = (handler, wasDisabled)
        self.isWanted = Atomic(isWanted)
    }
}

/// Carries the tap thread's run loop back to the thread that started it.
private final class StartedRunLoop: @unchecked Sendable {
    var runLoop: CFRunLoop?
}

private func eventTapCallback(
    proxy: CGEventTapProxy, type: CGEventType, event: CGEvent, userInfo: UnsafeMutableRawPointer?
) -> Unmanaged<CGEvent>? {
    guard let userInfo else { return Unmanaged.passUnretained(event) }
    let context = Unmanaged<TapContext>.fromOpaque(userInfo).takeUnretainedValue()
    // macOS switches a tap off when its callback was too slow, or on some user input, and tells the tap so.
    // Nothing switches it back on but the tap itself. A tap its owner switched off stays off: the news of a
    // timeout can arrive after the owner's call.
    if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
        if let port = context.port, context.isWanted.load(ordering: .relaxed) {
            CGEvent.tapEnable(tap: port, enable: true)
            context.wasDisabled(type == .tapDisabledByTimeout)
        }
        _ = context.handler(type, event)
        return Unmanaged.passUnretained(event)
    }
    return context.handler(type, event).map(Unmanaged.passUnretained)
}
