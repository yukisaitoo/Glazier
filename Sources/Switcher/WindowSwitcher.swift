import AppKit
import DesktopModel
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
    /// True while the app in front is one the exceptions leave Command Tab to. Whoever registers the hotkey for
    /// Command Tab leaves it out meanwhile, and the keys then reach that app: macOS's own Command Tab stays off.
    public private(set) var isShortcutOff = false
    /// Called after `isShortcutOff` has changed.
    public var onShortcutOffChanged: () -> Void = {}
    /// Called when the panel is about to come up, for whatever has to make way for it.
    public var onWillOpen: () -> Void = {}
    /// Called when the panel has gone, or could not come up, with how it went.
    public var onEnded: (SwitcherSession) -> Void = { _ in }
    public var isOpen: Bool { policy.isOpen }

    private let taps: EventTapService?
    private var tap: EventTapService.Tap?
    private var clickTap: EventTapService.Tap?
    private let pointer = PointerWatch()
    private var settings: SwitcherSettings
    private var policy: SwitcherKeyPolicy
    private let desktop: SwitcherDesktop
    private let presenter: SwitcherPresenter
    private let keys = KeyMonitor()
    private let quitter: AppQuitter
    private let watch = CommandWatch()
    private var refreshIsPending = false
    /// The opening under way.
    private var session: SwitcherSession?
    private var screenObservation: (any NSObjectProtocol)?
    private var endFocusObservation: () -> Void = {}
    /// Ends the watch on the desktop that stands while the panel is up.
    private var endObservation: () -> Void = {}
    private let log = Logger(subsystem: Bundle.main.bundleIdentifier ?? "Glazier", category: "switcher")

    /// With `taps`, a tap is added that listens for modifier keys going down and coming up and swallows nothing:
    /// it hears no other key. Nil when macOS will not create it. Without `taps` the release of Command is never
    /// heard, which is enough for a switcher that is opened by `triggerPressed` alone and stays open. A second
    /// tap, for the mouse buttons, is on only while the panel is up. Without it the switcher works by key alone.
    public init?(taps: EventTapService?, settings: SwitcherSettings, desktop: SwitcherDesktop = .live) {
        (self.taps, self.settings, self.desktop) = (taps, settings, desktop)
        policy = SwitcherKeyPolicy(staysOpenOnRelease: settings.staysOpenOnRelease)
        presenter = SwitcherPresenter(settings: settings, desktop: desktop)
        quitter = AppQuitter(send: desktop.quit)
        if let taps {
            let events = CGEventMask(1) << CGEventType.flagsChanged.rawValue
            tap = taps.add("switcher keys", at: .cgSessionEventTap, events: events, canSwallow: false) { [watch, weak self] type, event in
                guard type == .flagsChanged, let isDown = watch.change(to: event.flags.contains(.maskCommand)) else { return event }
                DispatchQueue.main.async { MainActor.assumeIsolated { self?.handle(.commandChanged(isDown: isDown)) } }
                return event
            }
            guard tap != nil else { return nil }
            clickTap = taps.add(
                "switcher clicks", at: .cgSessionEventTap, events: Self.buttonEvents, canSwallow: true, startsEnabled: false
            ) { [pointer, weak self] type, event in
                guard let press = PointerPolicy.Event(type) else { return event }
                let verdict = pointer.decide(press, at: event.location)
                if let effect = verdict.effect { DispatchQueue.main.async { MainActor.assumeIsolated { self?.clicked(effect) } } }
                return verdict.swallows ? nil : event
            }
            if clickTap == nil { log.error("macOS refused the mouse button tap, so clicks in the switcher do nothing") }
        }
        presenter.onPointerMap = { [pointer] in pointer.publish($0) }
        presenter.onReveal = { [weak self] windows, missing in
            self?.session?.shown(at: ProcessInfo.processInfo.systemUptime, windows: windows, missingPictures: missing)
        }
        desktop.setPictureMaxPixelSize(.switcher, presenter.maxPicturePixelSize)
        // A display added, taken away or set to another resolution changes how large a picture can be drawn, and can
        // leave an open panel where there is no screen.
        screenObservation = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.displaysChanged() }
        }
        keys.start { [weak self] press in self?.takes(press) ?? false }
        endFocusObservation = desktop.observeFocus { [weak self] in self?.frontAppChanged() }
        // The app in front when the switcher starts has not announced itself.
        frontAppChanged()
    }

    private func displaysChanged() {
        desktop.setPictureMaxPixelSize(.switcher, presenter.maxPicturePixelSize)
        if !presenter.displaysChanged() { close() }
    }

    private func frontAppChanged() {
        let isOff = AppExceptionPolicy.switchesShortcutOff(bundleID: desktop.frontAppBundleID(), exceptions: settings.exceptions)
        guard isOff != isShortcutOff else { return }
        isShortcutOff = isOff
        log.info("Command Tab is \(isOff ? "left to the app in front" : "the switcher's again", privacy: .public)")
        if isOff, policy.isOpen { close() }
        onShortcutOffChanged()
    }

    private static let buttonEvents = [
        CGEventType.leftMouseDown, .leftMouseUp, .rightMouseDown, .rightMouseUp, .otherMouseDown, .otherMouseUp
    ].reduce(CGEventMask(0)) { $0 | 1 << $1.rawValue }

    public func update(_ settings: SwitcherSettings) {
        self.settings = settings
        policy.staysOpenOnRelease = settings.staysOpenOnRelease
        presenter.settings = settings
        desktop.setPictureMaxPixelSize(.switcher, presenter.maxPicturePixelSize)
        frontAppChanged()
    }

    public func stop() {
        [tap, clickTap].forEach { $0.map { taps?.remove($0) } }
        (tap, clickTap) = (nil, nil)
        screenObservation.map(NotificationCenter.default.removeObserver)
        screenObservation = nil
        endFocusObservation()
        endFocusObservation = {}
        keys.stop()
        close()
        desktop.setPictureMaxPixelSize(.switcher, .zero)
    }

    /// Command Tab went down.
    public func triggerPressed() { handle(.triggerPressed) }

    /// Command Shift Tab went down.
    public func backTriggerPressed() { handle(.backTriggerPressed) }

    /// Tab came up after Command Tab.
    public func triggerReleased() { handle(.triggerReleased) }

    /// Takes the panel away without picking a window: for a click outside it, and for whoever started the
    /// switcher when it has to go.
    public func close() {
        policy.closed()
        openChanged()
        stopObserving()
        presenter.hide()
        end(.closed)
    }

    private func end(_ ending: SwitcherSession.Ending) {
        guard var ended = session else { return }
        session = nil
        ended.ending = ending
        onEnded(ended)
    }

    private func stopObserving() {
        endObservation()
        endObservation = {}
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
        openChanged()
        for effect in effects {
            log.info("\(event.logName, privacy: .public): \(String(describing: effect), privacy: .public)")
            run(effect)
        }
        onHeard(event, commandIsDown, effects)
    }

    private func run(_ effect: SwitcherKeyPolicy.Effect) {
        switch effect {
        case .open:
            session = SwitcherSession(start: ProcessInfo.processInfo.systemUptime)
            guard desktop.prepareToShow() else {
                end(.refused)
                return close()
            }
            onWillOpen()
            presenter.show(list(), hasFrontmostApp: desktop.hasFrontmostApp())
            stopObserving()
            endObservation = desktop.observe { [weak self] in self?.desktopChanged($0) }
            // The events the list is kept from can miss a window, a title or a closing. Asked for here and not in
            // `prepareToShow`, which every refresh of the open panel calls.
            desktop.rescan()
        case .move(let direction, let isRepeat):
            presenter.move(direction, isRepeat: isRepeat)
        case .pick(let reason):
            pick(by: reason)
        case .close:
            close()
        case .closeWindow: act(.close)
        case .toggleMinimized: act(.toggleMinimized)
        case .toggleFullScreen: act(.toggleFullScreen)
        case .quitApp: quitSelectedApp(isForced: false)
        case .forceQuitApp: quitSelectedApp(isForced: true)
        }
    }

    /// A command on the selected window. The panel stays up, and the list follows when macOS says the window has
    /// changed. A command can move the focus to another window, and an untouched selection follows the focus, so from
    /// here the selection is held to this window.
    private func act(_ command: DesktopWindow.Command) {
        guard let window = presenter.commitToAction(closesOneTab: command == .close) else { return }
        desktop.perform(command, window.id)
    }

    private func quitSelectedApp(isForced: Bool) {
        guard let processID = presenter.selectedWindow?.processID else { return }
        quitter.press(
            processID: processID, isForced: isForced,
            isStillSelected: { [weak self] in self?.policy.isOpen == true && self?.presenter.selectedWindow?.processID == processID },
            willAct: { [weak self] in _ = self?.presenter.commitToAction(closesOneTab: false) })
    }

    /// Tells both taps whether the panel is up. The click tap swallows mouse buttons, so it is off the moment
    /// the panel is let go, on every way out.
    private func openChanged() {
        watch.setOpen(policy.isOpen)
        clickTap.map { taps?.setEnabled($0, policy.isOpen) }
        desktop.setPictureUiOpen(.switcher, policy.isOpen)
    }

    /// `reason` is nil for a click.
    private func pick(by reason: SwitcherKeyPolicy.PickReason?) {
        stopObserving()
        guard let picked = presenter.selectedWindow else {
            presenter.hide()
            return end(.closed)
        }
        desktop.focus(picked.id, presenter.hideOnceFronted())
        end(.picked(picked.id, bundleIdentifier: picked.bundleIdentifier, reason: reason))
    }

    /// The click tap decided on a snapshot, and the panel may have changed or gone since.
    private func clicked(_ effect: PointerPolicy.Effect) {
        guard policy.isOpen else { return }
        log.info("click: \(String(describing: effect), privacy: .public)")
        switch effect {
        case .close:
            close()
        case .pick(let windowID):
            guard presenter.select(windowID) else { return }
            policy.closed()
            openChanged()
            pick(by: nil)
        case .command(let command, let windowID):
            guard presenter.window(windowID) != nil else { return }
            if windowID == presenter.selectedWindow?.id { act(command) } else { desktop.perform(command, windowID) }
        }
    }

    private func list() -> [DesktopWindow] {
        SwitcherListResolver.list(of: desktop.windows(), exceptions: settings.exceptions)
    }

    /// A picture that lands while the panel is still invisible is the presenter's to show.
    private func desktopChanged(_ change: DesktopChange) {
        if case .picture(let windowID) = change, presenter.pictureArrived(of: windowID) { return }
        if case .noPicture(let windowID) = change { return presenter.pictureFailed(of: windowID) }
        guard policy.isOpen else { return }
        switch SwitcherRefreshPolicy.timing(after: change) {
        case .nextTurn:
            DispatchQueue.main.async { MainActor.assumeIsolated { self.refresh() } }
        case .gathered(let delay):
            guard !refreshIsPending else { return }
            refreshIsPending = true
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
                MainActor.assumeIsolated {
                    self.refreshIsPending = false
                    self.refresh()
                }
            }
        }
    }

    private func refresh() {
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
