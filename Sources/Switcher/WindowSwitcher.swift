import CoreGraphics
import Foundation
import Input
import os
import Synchronization

/// The window switcher. It hears the keys, `SwitcherKeyPolicy` decides, and this carries the decision out on the
/// main thread. It has no panel: each decision is written to the log.
@MainActor
public final class WindowSwitcher {
    /// Called after each thing heard, with whether Command read as down and what was decided. For probes.
    public var onHeard: (SwitcherKeyPolicy.Event, _ commandIsDown: Bool, [SwitcherKeyPolicy.Effect]) -> Void = { _, _, _ in }

    private let taps: EventTapService
    private var tap: EventTapService.Tap?
    private var policy: SwitcherKeyPolicy
    private let watch = CommandWatch()
    private let log = Logger(subsystem: Bundle.main.bundleIdentifier ?? "Glazier", category: "switcher")

    /// Nil when macOS will not create the tap, which listens for modifier keys going down and coming up and
    /// swallows nothing. It hears no other key.
    public init?(taps: EventTapService, settings: SwitcherSettings) {
        self.taps = taps
        policy = SwitcherKeyPolicy(staysOpenOnRelease: settings.staysOpenOnRelease)
        let events = CGEventMask(1) << CGEventType.flagsChanged.rawValue
        tap = taps.add(at: .cgSessionEventTap, events: events, canSwallow: false) { [watch, weak self] type, event in
            guard type == .flagsChanged, let isDown = watch.change(to: event.flags.contains(.maskCommand)) else { return event }
            DispatchQueue.main.async { MainActor.assumeIsolated { self?.handle(.commandChanged(isDown: isDown)) } }
            return event
        }
        guard tap != nil else { return nil }
    }

    public func update(_ settings: SwitcherSettings) {
        policy.staysOpenOnRelease = settings.staysOpenOnRelease
    }

    public func stop() {
        tap.map(taps.remove)
        tap = nil
        policy.closed()
        watch.setOpen(false)
    }

    /// Command Tab went down.
    public func triggerPressed() { handle(.triggerPressed) }

    /// Tab came up after Command Tab.
    public func triggerReleased() { handle(.triggerReleased) }

    private func handle(_ event: SwitcherKeyPolicy.Event) {
        // Asked of the session and not of AppKit: the answer holds for any thread and waits on no other process.
        let commandIsDown = CGEventSource.flagsState(.combinedSessionState).contains(.maskCommand)
        let effects = policy.handle(event, commandIsDown: commandIsDown)
        watch.setOpen(policy.isOpen)
        for effect in effects {
            log.info("\(String(describing: event), privacy: .public): \(String(describing: effect), privacy: .public)")
        }
        onHeard(event, commandIsDown, effects)
    }
}

/// What the tap thread keeps of Command: whether it was down at the last change, and whether the panel is up, so
/// that the main thread is only woken for a change that can matter.
private final class CommandWatch: Sendable {
    private let wasDown = Atomic<Bool>(false)
    private let isOpen = Atomic<Bool>(false)

    func setOpen(_ isOpen: Bool) {
        self.isOpen.store(isOpen, ordering: .relaxed)
    }

    /// The new state of Command when it changed while the panel is up, or else nil. The tap hears every modifier
    /// key, so most of what it hears is no change to Command.
    func change(to isDown: Bool) -> Bool? {
        let changed = wasDown.exchange(isDown, ordering: .relaxed) != isDown
        return changed && isOpen.load(ordering: .relaxed) ? isDown : nil
    }
}
