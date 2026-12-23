import Cocoa
import ExceptionCatcher

@dynamicMemberLookup
class Application: NSObject {
    private var kvObservers: [NSKeyValueObservation]?
    /// Canonical data record this application exposes to the switcher's logic kernels; the subscript below
    /// forwards its fields.
    var state: ApplicationState
    var runningApplication: NSRunningApplication
    var axUiElement: AXUIElement?
    var bundleURL: URL?
    var executableURL: URL?
    /// The text of the red badge on the app's Dock icon, as last read: an unread count, most often.
    var dockLabel: String?
    /// Mirrors of the two `NSRunningApplication` properties this class reads repeatedly. Reading either one
    /// off `runningApplication` triggers a full LaunchServices dynamic-property refresh, and
    /// `canShowWindowlessPlaceholder` reads both of them per call. Both are KVO-compliant, so the observers
    /// below keep these exact instead of re-fetching. Seeded before `ensureAxUiElement()`, which reads
    /// `activationPolicy` during `init`.
    private(set) var activationPolicy: NSApplication.ActivationPolicy
    private(set) var isTerminated: Bool
    var focusedWindow: Window? = nil
    /// The tracking pipeline's identity for this process, so a late teardown cannot hit a replacement that
    /// reused the pid (`AxObserverRegistry.processExited`).
    var trackingGeneration: UInt64 = 0
    var debugId: String

    /// Forwards every `ApplicationState` field by name — `app.pid` resolves to `state.pid`,
    /// `app.isHidden = true` writes through.
    subscript<T>(dynamicMember keyPath: WritableKeyPath<ApplicationState, T>) -> T {
        get { state[keyPath: keyPath] }
        set { state[keyPath: keyPath] = newValue }
    }

    init(_ runningApplication: NSRunningApplication, pid: pid_t) {
        self.runningApplication = runningApplication
        state = ApplicationState(
            pid: pid,
            bundleIdentifier: runningApplication.bundleIdentifier,
            localizedName: runningApplication.localizedName,
            isHidden: runningApplication.isHidden)
        activationPolicy = runningApplication.activationPolicy
        isTerminated = runningApplication.isTerminated
        bundleURL = runningApplication.bundleURL
        executableURL = runningApplication.executableURL
        debugId = "(pid:\(state.pid) \(state.bundleIdentifier ?? bundleURL?.absoluteString ?? executableURL?.absoluteString ?? state.localizedName))"
        super.init()
        // debug, not info: this fires for EVERY running process AltTab tracks, ~50 at launch, mostly daemons
        // and agents that can never appear in the switcher (PowerChime, loginwindow, AXVisualSupportAgent…).
        // `RunningApplicationsEvents` logs launches and quits.
        Logger.debug { self.debugId }
        // Here rather than at a call site: a process reaches the model through `Applications.createActualApp`
        // AND through the synchronous `findOrCreate` an AX/WindowServer event for an unknown pid takes, and
        // hooking only the first leaves every app discovered by the second with no AX observer at all.
        AttentionEngine.processStarted(state.pid)
        trackingGeneration = AttentionEngine.generation(of: state.pid)
        AxObserverRegistry.shared.processStarted(state.pid)
        ensureAxUiElement()
        kvObservers = [
            observeMirror(\.activationPolicy) { [weak self] app, _ in
                guard let self else { return }
                self.activationPolicy = app.activationPolicy
                if self.canShowWindowlessPlaceholder() { self.addWindowlessWindowIfNeeded() }
                else { self.removeWindowlessAppWindow() }
                self.ensureAxUiElement()
            },
            observeMirror(\.isTerminated) { [weak self] app, _ in
                self?.isTerminated = app.isTerminated
            },
        ].compactMap { $0 }
    }

    /// Observing an `NSRunningApplication` property makes AppKit subscribe to a LaunchServices notification callback,
    /// and when that subscription fails AppKit raises NSInternalInconsistencyException ("Failed to register for
    /// runningApplicationNotificationCallback") instead of returning, which would terminate AltTab from `init`, so
    /// registration runs inside an ObjC try/catch. Losing an observer only costs the mirror's freshness: the value
    /// seeded above stands, and `RunningApplicationsEvents` still sees launches and quits.
    private func observeMirror<Value>(_ keyPath: KeyPath<NSRunningApplication, Value>,
                                      _ handler: @escaping (NSRunningApplication, NSKeyValueObservedChange<Value>) -> Void) -> NSKeyValueObservation? {
        var observation: NSKeyValueObservation?
        guard ObjCExceptionCatcher.attempt({
            observation = self.runningApplication.observe(keyPath, options: [.new], changeHandler: handler)
        }) else {
            Logger.warning { "KVO registration refused by LaunchServices \(self.debugId)" }
            return nil
        }
        return observation
    }

    deinit {
        Logger.debug { self.debugId }
        // Safety net for paths that skip `Applications.removeRunningApplications`.
        AxObserverRegistry.shared.processExited(state.pid, generation: trackingGeneration)
        // Removing the observation raises the same AppKit exception as registering it (see `observeMirror`),
        // here when the notification XPC service has gone away: the observed app terminated, or we are
        // quitting. Invalidate inside an ObjC try/catch, so the automatic ivar destroy below is a no-op.
        let observers = kvObservers
        kvObservers = nil
        ObjCExceptionCatcher.catching {
            observers?.forEach { $0.invalidate() }
        }
    }

    func ensureAxUiElement() {
        // The app-level observer registry owns semantic notifications. This element is the separate handle
        // used for discovery reads (subrole/title/tabs), the focused-window seed, and window actions.
        if activationPolicy != .prohibited && axUiElement == nil {
            axUiElement = AXUIElementCreateApplication(self.pid)
        }
    }

    /// Adds the placeholder row that stands for an app with no window, and holds the app's place in the focus order.
    /// Nothing is drawn for it: `TrackingEngine.record` leaves it out of every list of windows.
    @discardableResult
    func addWindowlessWindowIfNeeded(replacing removed: [TrackedWindow] = []) -> Window? {
        guard canShowWindowlessPlaceholder() else { return nil }
        let window = Window(self)
        Windows.appendWindow(window)
        var state = TrackedWindowStateBridge.snapshot()
        state.inheritWindowlessFocus(window.id, replacing: removed)
        TrackedWindowStateBridge.apply(state)
        focusedWindow = nil
        // Logged because the placeholder is added while an app's only window looks phantom, and a missed
        // removal leaves the app two places in the focus order.
        Logger.debug { "windowless + \(self.localizedName ?? "?") pid=\(self.pid) (no non-phantom window)" }
        TrackingHooks.windowsChanged([], false)
        return window
    }

    private func canShowWindowlessPlaceholder() -> Bool {
        let ownWindows = Windows.list.filter { $0.application.pid == state.pid }
        return WindowlessApplicationResolver.shouldCreate(
            isRegular: activationPolicy == .regular,
            isTerminated: isTerminated,
            hasExistingPlaceholder: ownWindows.contains { $0.isWindowlessApp },
            hasNonPhantomWindow: ownWindows.contains { !$0.isWindowlessApp && !$0.isPhantom })
    }

    func removeWindowlessAppWindow() {
        guard let windowlessAppWindow = (Windows.list.first { $0.isWindowlessApp && $0.application.pid == self.pid }) else { return }
        Windows.removeWindows([windowlessAppWindow], false)
        Logger.debug { "windowless - \(self.localizedName ?? "?") pid=\(self.pid)" }
        TrackingHooks.windowsChanged([], false)
    }

    /// `hide` and `unhide` return false when the request could not be sent.
    func hideOrShow() {
        if !(runningApplication.isHidden ? runningApplication.unhide() : runningApplication.hide()) { NSSound.beep() }
    }
}
