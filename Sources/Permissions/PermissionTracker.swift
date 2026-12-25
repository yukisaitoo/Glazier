import AppKit
import notify
import PrivateAPI

/// The one owner of what the app knows about its permissions.
///
/// A reading arrives on the main actor, the statuses change and `onReading` runs, all in one step.
/// `PermissionChangePolicy` relies on that: what it decides from is what is true when its effect is carried out.
@MainActor
public final class PermissionTracker {
    /// Where the statuses come from, how a retry waits, and what a request does. Tests replace them all.
    struct System: Sendable {
        var accessibility: @Sendable () async -> PermissionStatus
        var screenRecording: @Sendable () async -> PermissionStatus?
        var sleep: @Sendable (TimeInterval) async -> Void
        var hasNoEntry: @Sendable (PermissionFlow.Step) async -> Bool?
        var ask: @MainActor (PermissionFlow.Step) -> Void
        var openList: @MainActor (PermissionFlow.Step) -> Void

        static let live = System(
            accessibility: { await PermissionReader.accessibility() },
            screenRecording: { await PermissionReader.screenRecording() },
            sleep: { try? await Task.sleep(for: .seconds($0)) },
            hasNoEntry: { step in
                await PermissionReader.hasNoEntry(
                    step == .accessibility ? PermissionReader.accessibilityService : PermissionReader.screenRecordingService)
            },
            ask: { step in
                switch step {
                case .accessibility: _ = AxIsTrustedForEveryApp(true)
                case .screenRecording: CGRequestScreenCaptureAccess()
                }
            },
            openList: { step in
                let pane = step == .accessibility ? "Privacy_Accessibility" : "Privacy_ScreenCapture"
                guard let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?\(pane)") else { return }
                NSWorkspace.shared.open(url)
            }
        )
    }

    /// Both read as not granted until the first reading arrives.
    public private(set) var accessibility = PermissionStatus.notGranted
    public private(set) var screenRecording = PermissionStatus.notGranted
    /// Runs after every reading, changed or not, and twice for one that finds Accessibility gone.
    /// Not after one that leaves Screen Recording unknown before it was ever known, while a retry is still to come:
    /// `screenRecording` would read as a denial, and setup would open for a permission the app has. When no retry brings
    /// an answer it runs after the last one, so that the user gets the setup window and not a silent app.
    public var onReading: () -> Void = {}

    private let system: System
    private let list: AccessibilityList
    private var knowsScreenRecording = false
    private var retry = PermissionCheckRetry()
    private var checkRequested = false
    private var checking: Task<Void, Never>?
    /// The wait before the next retry, until it is over or a new request has taken its place.
    private var retrying: Task<Void, Never>?
    private var notifyToken = NOTIFY_TOKEN_INVALID

    public convenience init() {
        self.init(system: .live)
    }

    init(system: System, list: AccessibilityList = .current) {
        (self.system, self.list) = (system, list)
    }

    isolated deinit {
        notify_cancel(notifyToken)
    }

    /// Reads now, and again whenever a permission changes.
    public func start() {
        // The permission daemon posts this after each change to any app's permissions, in both directions.
        // See docs/research/permissions.md "Permission changes arrive as a Darwin notification".
        notify_register_dispatch("com.apple.tcc.access.changed", &notifyToken, .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.checkSoon() }
        }
        checkSoon()
    }

    /// The daemon posts once per change, so a burst posts many times. A read that has not begun yet will see
    /// the latest state anyway, so requests made before it begins share it. A request made during a read gets
    /// a read of its own afterwards.
    public func checkSoon() {
        retry.begin()
        retrying = nil
        requestCheck()
    }

    /// Leads the user to where a permission is given: the macOS prompt while the app has no entry in that permission's
    /// list, and the list once it has one. From macOS 27.3 on the prompt may not show, so the list opens either way.
    /// Asking still helps there: it puts the app among those the list offers to add.
    /// See docs/research/permissions.md "The permission prompt only shows while the app has no entry".
    @discardableResult
    public func request(_ step: PermissionFlow.Step) -> Task<Void, Never> {
        Task {
            let hasNoEntry = await system.hasNoEntry(step) ?? true
            if hasNoEntry || list == .override { system.ask(step) }
            guard !hasNoEntry || list == .override else { return }
            system.openList(step)
            // The app may have the permission already, after a check that got no answer. The user finds the switch
            // on then and changes nothing, so no notification comes.
            checkSoon()
        }
    }

    private func requestCheck() {
        checkRequested = true
        guard checking == nil else { return }
        checking = Task {
            while checkRequested {
                checkRequested = false
                await check()
            }
            checking = nil
        }
    }

    private func check() async {
        let hasAccessibility = await system.accessibility()
        // Not kept until the slow half is there, as a grant is: without the permission the event taps have to go.
        if accessibility == .granted, hasAccessibility == .notGranted {
            accessibility = .notGranted
            onReading()
        }
        let recording = await system.screenRecording()
        accessibility = hasAccessibility
        if let recording { (screenRecording, knowsScreenRecording) = (recording, true) }
        let delay = retry.nextDelay(unknown: recording == nil)
        if knowsScreenRecording || accessibility == .notGranted || delay == nil { onReading() }
        guard let delay else { return }
        let generation = retry.generation
        retrying = Task {
            await system.sleep(delay)
            guard retry.generation == generation else { return }
            retrying = nil
            requestCheck()
        }
    }

    /// Returns once no read is running or waiting to retry.
    func settled() async {
        while checking != nil || retrying != nil {
            await checking?.value
            await retrying?.value
        }
    }
}
