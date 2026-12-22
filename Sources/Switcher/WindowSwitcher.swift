import CoreGraphics
import DesktopModel
import Foundation
import Input
import os
import Synchronization

/// The window switcher. It hears the keys, `SwitcherKeyPolicy` decides, and this carries the decision out on the
/// main thread: it shows the panel with the list of windows, moves the selection, and brings the picked window
/// forward.
@MainActor
public final class WindowSwitcher {
    /// Called after each thing heard, with whether Command read as down and what was decided. For probes.
    public var onHeard: (SwitcherKeyPolicy.Event, _ commandIsDown: Bool, [SwitcherKeyPolicy.Effect]) -> Void = { _, _, _ in }

    private let taps: EventTapService?
    private var tap: EventTapService.Tap?
    private var settings: SwitcherSettings
    private var policy: SwitcherKeyPolicy
    private let desktop: SwitcherDesktop
    private let presenter: SwitcherPresenter
    private let keys = KeyMonitor()
    private let watch = CommandWatch()
    private var refreshIsPending = false
    private let log = Logger(subsystem: Bundle.main.bundleIdentifier ?? "Glazier", category: "switcher")

    /// How long changes to the windows are gathered before the open panel is laid out again. Windows change many
    /// times a second while one is dragged or an app starts.
    private static let refreshDelay = DispatchTimeInterval.milliseconds(50)

    /// With `taps`, a tap is added that listens for modifier keys going down and coming up and swallows nothing:
    /// it hears no other key. Nil when macOS will not create it. Without `taps` the release of Command is never
    /// heard, which is enough for a switcher that is opened by `triggerPressed` alone and stays open.
    public init?(taps: EventTapService?, settings: SwitcherSettings, desktop: SwitcherDesktop = .live) {
        (self.taps, self.settings, self.desktop) = (taps, settings, desktop)
        policy = SwitcherKeyPolicy(staysOpenOnRelease: settings.staysOpenOnRelease)
        presenter = SwitcherPresenter(settings: settings)
        if let taps {
            let events = CGEventMask(1) << CGEventType.flagsChanged.rawValue
            tap = taps.add(at: .cgSessionEventTap, events: events, canSwallow: false) { [watch, weak self] type, event in
                guard type == .flagsChanged, let isDown = watch.change(to: event.flags.contains(.maskCommand)) else { return event }
                DispatchQueue.main.async { MainActor.assumeIsolated { self?.handle(.commandChanged(isDown: isDown)) } }
                return event
            }
            guard tap != nil else { return nil }
        }
        keys.start { [weak self] press in self?.takes(press) ?? false }
    }

    public func update(_ settings: SwitcherSettings) {
        self.settings = settings
        policy.staysOpenOnRelease = settings.staysOpenOnRelease
        presenter.settings = settings
    }

    public func stop() {
        tap.map { taps?.remove($0) }
        tap = nil
        keys.stop()
        close()
    }

    /// Command Tab went down.
    public func triggerPressed() { handle(.triggerPressed) }

    /// Tab came up after Command Tab.
    public func triggerReleased() { handle(.triggerReleased) }

    /// Takes the panel away without picking a window: for a click outside it, and for whoever started the
    /// switcher when it has to go.
    public func close() {
        policy.closed()
        watch.setOpen(false)
        desktop.stopObserving()
        presenter.hide()
    }

    /// Every key that goes to the panel is the switcher's, whether it has a use for it or not: a key that went on
    /// to the panel itself would only make it beep. That holds too while a picked window is coming forward and
    /// the panel still has the keyboard.
    private func takes(_ press: KeyMonitor.KeyPress) -> Bool {
        guard press.window === presenter.window else { return false }
        handle(.key(code: press.keyCode, modifiers: press.modifiers, isRepeat: press.isRepeat))
        return true
    }

    private func handle(_ event: SwitcherKeyPolicy.Event) {
        // Asked of the session and not of AppKit: the answer holds for any thread and waits on no other process.
        let commandIsDown = CGEventSource.flagsState(.combinedSessionState).contains(.maskCommand)
        let effects = policy.handle(event, commandIsDown: commandIsDown)
        watch.setOpen(policy.isOpen)
        for effect in effects {
            log.info("\(String(describing: event), privacy: .public): \(String(describing: effect), privacy: .public)")
            run(effect)
        }
        onHeard(event, commandIsDown, effects)
    }

    private func run(_ effect: SwitcherKeyPolicy.Effect) {
        switch effect {
        case .open:
            guard desktop.prepareToShow() else { return close() }
            presenter.show(list(), hasFrontmostApp: desktop.hasFrontmostApp())
            desktop.observe { [weak self] in self?.windowsChanged() }
        case .move(let direction, let isRepeat):
            presenter.move(direction, isRepeat: isRepeat)
        case .pick:
            desktop.stopObserving()
            guard let picked = presenter.selectedWindow else { return presenter.hide() }
            desktop.focus(picked.id, presenter.hideOnceFronted())
        case .close:
            close()
        case .closeWindow, .toggleMinimized, .toggleFullScreen, .quitApp:
            break
        }
    }

    private func list() -> [DesktopWindow] {
        SwitcherListResolver.list(of: desktop.windows(), exceptions: settings.exceptions)
    }

    private func windowsChanged() {
        guard policy.isOpen, !refreshIsPending else { return }
        refreshIsPending = true
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.refreshDelay) { MainActor.assumeIsolated { self.refresh() } }
    }

    private func refresh() {
        refreshIsPending = false
        guard policy.isOpen else { return }
        guard desktop.prepareToShow() else { return close() }
        presenter.update(list(), hasFrontmostApp: desktop.hasFrontmostApp())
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
