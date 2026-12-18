import Actions
import AppKit
import Input
import os
import Permissions
import Settings

/// Starts the app and never returns.
@MainActor
public func runApp() -> Never {
    let app = NSApplication.shared
    let delegate = AppDelegate()
    // NSApplication holds its delegate weakly, so this frame keeps it alive for the life of the process.
    app.delegate = delegate
    // No Dock icon and no app menu: the menu bar item is the whole visible surface.
    // Info.plist sets LSUIElement too, so the Dock icon never flashes during launch.
    app.setActivationPolicy(.accessory)
    withExtendedLifetime(delegate) { app.run() }
    exit(0)
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let settings = SettingsStore(defaults: .standard)
    private let dispatcher = Dispatcher()
    private let onboarding = OnboardingWindow()
    private var permissions: PermissionTracker?
    private var hotkeys: HotkeyRegistry?
    private var menuBarItem: MenuBarItem?
    /// Whether the features have been started in this run. They start once, when the permissions allow it.
    private var hasStarted = false
    #if DEBUG
    private var controlChannel: ControlChannel?
    private var testRuns = 0
    #endif

    func applicationDidFinishLaunching(_ notification: Notification) {
        #if DEBUG
        if runProbeIfRequested() { return }
        dispatcher.setHandler(for: .test) { [weak self] in self?.testRuns += 1 }
        controlChannel = ControlChannel(dispatcher: dispatcher) { [weak self] in self?.testRuns ?? 0 }
        #endif
        menuBarItem = MenuBarItem(dispatcher: dispatcher) { [weak self] in self?.showOnboarding() }
        trackPermissions()
    }

    private func trackPermissions() {
        let tracker = PermissionTracker(settings: settings)
        permissions = tracker
        onboarding.actions = OnboardingView.Actions(
            grant: { [weak self] in self?.grant($0) },
            continueWithoutScreenRecording: { tracker.setScreenRecordingSkipped(true) },
            close: { [weak self] in self?.onboarding.close() }
        )
        tracker.onReading = { [weak self] in self?.permissionsWereRead() }
        tracker.start()
    }

    private func permissionsWereRead() {
        guard let permissions else { return }
        onboarding.update(accessibility: permissions.accessibility, screenRecording: shownScreenRecording)
        let effect = PermissionChangePolicy.effect(
            accessibility: permissions.accessibility, screenRecording: permissions.screenRecording, hasStarted: hasStarted
        )
        switch effect {
        case .start:
            hasStarted = true
            menuBarItem?.offersSetup = false
            onboarding.close()
            hotkeys = registerHotkeys()
        case .showOnboarding:
            menuBarItem?.offersSetup = true
            if !onboarding.isVisible { showOnboarding() }
        case .relaunch:
            // Every hotkey and, once there are any, every event tap stops before anything else happens.
            hotkeys = nil
            relaunch()
        case .nothing:
            break
        }
    }

    private var shownScreenRecording: PermissionStatus {
        guard let permissions else { return .notGranted }
        return PermissionFlow.shownScreenRecording(permissions.screenRecording, skipSetting: permissions.screenRecordingSkipSetting)
    }

    private func showOnboarding() {
        onboarding.show(accessibility: permissions?.accessibility ?? .notGranted, screenRecording: shownScreenRecording)
    }

    private func grant(_ step: PermissionFlow.Step) {
        guard let permissions else { return }
        if step == .screenRecording, permissions.screenRecordingSkipSetting {
            permissions.setScreenRecordingSkipped(false)
            onboarding.update(accessibility: permissions.accessibility, screenRecording: shownScreenRecording)
        }
        permissions.request(step)
    }

    /// Starts a new copy of the app, then quits this one.
    private func relaunch() {
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.createsNewApplicationInstance = true
        NSWorkspace.shared.openApplication(at: Bundle.main.bundleURL, configuration: configuration) { _, _ in
            Task { @MainActor in NSApp.terminate(nil) }
        }
    }

    private func registerHotkeys() -> HotkeyRegistry {
        let registry = HotkeyRegistry()
        registry.onFire = { [dispatcher] id in
            guard let action = Action(rawValue: id) else { return }
            dispatcher.dispatch(action, from: .hotkey)
        }
        let shortcuts = Action.allCases.compactMap { action in settings.value(action.shortcutKey).map { (action.rawValue, $0) } }
        registry.table = HotkeyTable(Dictionary(uniqueKeysWithValues: shortcuts))
        let log = Logger(subsystem: Bundle.main.bundleIdentifier ?? "Glazier", category: "hotkeys")
        for (id, failure) in registry.failures {
            log.error("\(id, privacy: .public) was not registered: \(String(describing: failure), privacy: .public)")
        }
        log.info("registered \(registry.table.registrable.count - registry.failures.count) of \(registry.table.shortcuts.count) hotkeys")
        return registry
    }

    #if DEBUG
    /// A dev build started with `--probe` or `--action` does that one job and quits, with no menu bar item.
    private func runProbeIfRequested() -> Bool {
        do {
            guard let command = try ProbeCommand.parse(CommandLine.arguments) else { return false }
            Task {
                await ProbeRunner.run(command)
                NSApp.terminate(nil)
            }
        } catch {
            FileHandle.standardError.write(Data("probe: \(error.message)\n".utf8))
            exit(2)
        }
        return true
    }
    #endif
}
