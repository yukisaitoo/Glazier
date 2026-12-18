import AppKit
import notify
import Settings

/// The one owner of what the app knows about its permissions.
///
/// A reading arrives on the main actor, the two statuses change and `onReading` runs, all in one step.
/// `PermissionChangePolicy` relies on that: what it decides from is what is true when its effect is carried out.
@MainActor
public final class PermissionTracker {
    /// Where the statuses come from and how a retry waits. Tests replace both.
    struct System: Sendable {
        var read: @Sendable (_ screenRecordingSkipped: Bool) async -> PermissionReader.Reading
        var sleep: @Sendable (TimeInterval) async -> Void

        static let live = System(
            read: { await PermissionReader.read(screenRecordingSkipped: $0) },
            sleep: { try? await Task.sleep(for: .seconds($0)) }
        )
    }

    /// Whether the user chose to go without Screen Recording.
    public static let screenRecordingSkipped = SettingKey(.permissions, "screenRecordingSkipped", default: false)

    /// Both read as not granted until the first reading arrives.
    public private(set) var accessibility = PermissionStatus.notGranted
    public private(set) var screenRecording = PermissionStatus.notGranted
    /// Runs after every reading, changed or not.
    public var onReading: () -> Void = {}

    private let settings: SettingsStore
    private let system: System
    private var retry = PermissionCheckRetry()
    private var checkRequested = false
    private var checking: Task<Void, Never>?
    private var retrying: Task<Void, Never>?
    private var notifyToken = NOTIFY_TOKEN_INVALID

    public convenience init(settings: SettingsStore) {
        self.init(settings: settings, system: .live)
    }

    init(settings: SettingsStore, system: System) {
        self.settings = settings
        self.system = system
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
        requestCheck()
    }

    public var screenRecordingSkipSetting: Bool {
        settings.value(Self.screenRecordingSkipped)
    }

    public func setScreenRecordingSkipped(_ skipped: Bool) {
        if skipped { settings.set(true, for: Self.screenRecordingSkipped) } else { settings.reset(Self.screenRecordingSkipped) }
        checkSoon()
    }

    /// Shows the macOS prompt for a permission. macOS only shows it while the app has no entry in that
    /// permission's list, so once it has one, this opens the list in System Settings.
    /// See docs/research/permissions.md "The permission prompt only shows while the app has no entry".
    public func request(_ step: PermissionFlow.Step) {
        Task {
            let service = step == .accessibility ? PermissionReader.accessibilityService : PermissionReader.screenRecordingService
            guard await PermissionReader.hasNoEntry(service) ?? true else { return openSettingsPane(for: step) }
            switch step {
            // The literal is the value of kAXTrustedCheckOptionPrompt, which Swift 6 rejects as shared mutable state.
            case .accessibility: _ = AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary)
            case .screenRecording: CGRequestScreenCaptureAccess()
            }
        }
    }

    private func openSettingsPane(for step: PermissionFlow.Step) {
        let pane = step == .accessibility ? "Privacy_Accessibility" : "Privacy_ScreenCapture"
        guard let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?\(pane)") else { return }
        NSWorkspace.shared.open(url)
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
        let reading = await system.read(screenRecordingSkipSetting)
        accessibility = reading.accessibility
        if let known = reading.screenRecording { screenRecording = known }
        onReading()
        guard let delay = retry.nextDelay(unknown: reading.screenRecording == nil) else { return }
        let generation = retry.generation
        retrying = Task {
            await system.sleep(delay)
            guard retry.generation == generation else { return }
            requestCheck()
        }
    }

    /// Returns once no read is running or waiting to retry.
    func settled() async {
        while let task = checking {
            await task.value
            await retrying?.value
        }
    }
}
