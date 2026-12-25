import Actions
import AppKit
import DesktopModel
import Input
import os
import Permissions
import Settings
import SettingsUI
import Snapping
import SpaceSwitching
import Switcher

/// Starts the app and never returns.
@MainActor
public func runApp() -> Never {
    ExitSignals.install()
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
    let settings = SettingsStore(defaults: .standard)
    let dispatcher = Dispatcher()
    let onboarding = OnboardingWindow()
    let settingsWindow = SettingsWindow()
    var permissions: PermissionTracker?
    var hotkeys: HotkeyRegistry?
    var eventTaps: EventTapService?
    var spaceSwitcher: SpaceSwitcher?
    let snapper = Snapper()
    let outcomes = OutcomeRecorder()
    var dragSnapper: DragSnapper?
    var windowSwitcher: WindowSwitcher?
    var dockPreviews: DockPreviews?
    /// The parts that are switched on and could not be started, for the settings window to say so.
    var startFailures: [StartFailure.Part: StartFailure] = [:]
    lazy var spaceNumber = SpaceNumberPanel(settings: SpaceSettings(from: settings))
    var menuBarItem: MenuBarItem?
    /// Whether the features have been started in this run. They start once, when the permissions allow it.
    var hasStarted = false
    /// Whether windows are tracked. The tracking does not start when macOS lacks a private call it needs, and the
    /// features that work on windows then stay off.
    private(set) var tracksWindows = false
    /// Whether a new copy of the app has been asked for and this one is about to quit.
    private(set) var isRelaunching = false
    /// Hears of apps that launch and quit, while a part of this one waits for another copy to go.
    var otherCopyWait: NSKeyValueObservation?
    /// The step the onboarding window last came up for. See `PermissionChangePolicy`.
    private var offeredStep: PermissionFlow.Step?
    #if DEBUG
    private var preview: PreviewSession?
    #endif

    func applicationDidFinishLaunching(_ notification: Notification) {
        #if DEBUG
        if runProbeIfRequested() { return }
        NSApp.mainMenu = MainMenu.make(target: self, openSettings: #selector(openSettings))
        if CommandLine.arguments.contains("--preview") {
            preview = PreviewSession(dispatcher: dispatcher, onboarding: onboarding, settingsWindow: settingsWindow)
            return
        }
        // The test copy has the app's bundle ID and settings. Started as the app, it would be a second Glazier on
        // the same keys, beside the one in use.
        FileHandle.standardError.write(Data("The test copy only runs with --probe or --preview.\n".utf8))
        exit(2)
        #else
        NSApp.mainMenu = MainMenu.make(target: self, openSettings: #selector(openSettings))
        repairSystemCommandTab()
        menuBarItem = MenuBarItem(
            dispatcher: dispatcher,
            showSetup: { [weak self] in self?.showOnboarding() },
            showAbout: { [weak self] in self?.showAbout() },
            allowScreenRecording: { [weak self] in self?.permissions?.request(.screenRecording) }
        )
        menuBarItem?.isShown = settings.value(MenuBarItem.isShownKey)
        connectSettings()
        trackPermissions()
        #endif
    }

    /// Opening the app while it runs is the way back to Settings when the menu bar item is hidden, and to setup
    /// while that is unfinished: no feature runs until it is done.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        guard menuBarItem?.offersSetup != true else {
            showOnboarding()
            return false
        }
        dispatcher.dispatch(.openSettings, from: .menu)
        return false
    }

    private func trackPermissions() {
        let tracker = PermissionTracker()
        permissions = tracker
        onboarding.actions = OnboardingView.Actions(grant: { [weak self] in self?.permissions?.request($0) })
        tracker.onReading = { [weak self] in self?.permissionsWereRead() }
        tracker.start()
    }

    private func permissionsWereRead() {
        guard let permissions else { return }
        onboarding.update(accessibility: permissions.accessibility, screenRecording: permissions.screenRecording)
        settingsWindow.model.accessibility = permissions.accessibility
        settingsWindow.model.screenRecording = permissions.screenRecording
        Desktop.capturesPictures = permissions.screenRecording == .granted
        let effect = PermissionChangePolicy.effect(
            accessibility: permissions.accessibility, screenRecording: permissions.screenRecording, hasStarted: hasStarted,
            offeredStep: offeredStep, isRelaunching: isRelaunching
        )
        switch effect {
        case .start:
            hasStarted = true
            onboarding.close()
            eventTaps = EventTapService()
            eventTaps?.onDisabled = { [outcomes] in outcomes.tapDisabled($0, byTimeout: $1) }
            startWindowTracking()
            startSpaceSwitching()
            startSnapping()
            startSwitcher()
            startDockPreviews()
            hotkeys = registerHotkeys()
            matchSystemCommandTab()
            // Settings can be open while the last permission is given.
            refreshSettings()
            outcomes.watchMainThread()
        case .showOnboarding:
            offerStep()
        case .relaunch:
            // Every event tap and hotkey stops before anything else happens, and none is made again.
            otherCopyWait = nil
            eventTaps?.removeAll()
            hotkeys = nil
            relaunch()
        case .nothing:
            break
        }
        let offers = MenuBarItem.offers(hasStarted: hasStarted, screenRecording: permissions.screenRecording)
        menuBarItem?.offersSetup = offers.setup
        menuBarItem?.offersScreenRecording = offers.screenRecording
    }

    /// Brings the window up for the step the user has come to: with the keyboard when the app has just been started,
    /// and without it when they have moved on a step in System Settings.
    private func offerStep() {
        guard let permissions else { return }
        let isFirst = offeredStep == nil
        offeredStep = PermissionFlow.liveStep(accessibility: permissions.accessibility, screenRecording: permissions.screenRecording)
        guard !isFirst else { return showOnboarding() }
        onboarding.showWithoutFocus(accessibility: permissions.accessibility, screenRecording: permissions.screenRecording)
    }

    private func showOnboarding() {
        guard let permissions else { return }
        onboarding.show(accessibility: permissions.accessibility, screenRecording: permissions.screenRecording)
    }

    /// Starts a new copy of the app, then quits this one. Command Tab goes back to macOS first: the new copy
    /// takes it again when it starts, and given back later it would be taken from under the new copy.
    private func relaunch() {
        isRelaunching = true
        SystemCommandTab.giveBack()
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.createsNewApplicationInstance = true
        // @Sendable: the completion runs off the main thread. See docs/architecture.md "Threads".
        NSWorkspace.shared.openApplication(at: Bundle.main.bundleURL, configuration: configuration) { @Sendable _, _ in
            Task { @MainActor in NSApp.terminate(nil) }
        }
    }

    /// Whether window titles are written to the system log. It has no switch in Settings: it is for whoever hunts a bug.
    private static let logsWindowTitles = SettingKey(.general, "logsWindowTitles", default: false)

    private func startWindowTracking() {
        tracksWindows = Desktop.start(logsTitles: settings.value(Self.logsWindowTitles))
        guard tracksWindows else { return }
        // The click tap names the window a click is about to activate. It listens and swallows nothing.
        _ = eventTaps?.add("window clicks", at: .cgAnnotatedSessionEventTap, events: Desktop.clickEvents, canSwallow: false) { _, event in
            Desktop.handleClickEvent(event)
            return event
        }
    }

    /// The features whose switch is on.
    var enabledFeatures: Set<Action.Feature> {
        var features = Set<Action.Feature>()
        if SpaceSettings(from: settings).isEnabled { features.insert(.spaces) }
        if SnapSettings(from: settings).isEnabled { features.insert(.snapping) }
        if SwitcherSettings(from: settings).isEnabled { features.insert(.switcher) }
        return features
    }

    /// The shortcuts to register: those of the features that are on and can run. Space switching and the switcher only
    /// count once they have started. Command Tab is only reserved while an app the exceptions leave it to is in front.
    var hotkeyTable: HotkeyTable {
        var features = enabledFeatures
        if spaceSwitcher == nil { features.remove(.spaces) }
        if !tracksWindows { features.remove(.snapping) }
        if windowSwitcher == nil { features.remove(.switcher) }
        var table = HotkeyPlan.table(features: features) { settings.value($0.shortcutKey) }
        table.registersFixed = windowSwitcher?.frontAppGetsCommandTab != true
        return table
    }

    private func registerHotkeys() -> HotkeyRegistry {
        let registry = HotkeyRegistry()
        registry.onFire = { [dispatcher] id in
            guard let action = Action(rawValue: id) else { return }
            dispatcher.dispatch(action, from: .hotkey)
        }
        registry.onRelease = { [weak self] id in
            // Tab coming up means the same after Command Tab and after Command Shift Tab.
            if Action(rawValue: id)?.feature == .switcher { self?.windowSwitcher?.triggerReleased() }
        }
        registry.table = hotkeyTable
        let log = Logger(subsystem: Bundle.main.bundleIdentifier ?? "Glazier", category: "hotkeys")
        let wanted = registry.table.shortcuts.count + (registry.table.registersFixed ? registry.table.fixed.count : 0)
        log.info("registered \(registry.table.registrable.count - registry.failures.count) of \(wanted) hotkeys")
        return registry
    }
}

#if DEBUG
extension AppDelegate {
    /// The test copy started with `--probe` does that one job and quits, with no menu bar item.
    fileprivate func runProbeIfRequested() -> Bool {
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
}
#endif

/// A quit through the menu, `terminate` or a logout. The other ways out are `ExitSignals`'.
extension AppDelegate {
    func applicationWillTerminate(_ notification: Notification) {
        SystemCommandTab.giveBack()
    }

    /// A quit waits, at most five seconds, for window captures macOS has not answered yet. Command Tab goes
    /// back first, so that it is macOS's again during the wait.
    /// See docs/research/permissions.md "A capture still out when the process dies makes macOS show a permission dialog".
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        SystemCommandTab.giveBack()
        Desktop.finishCaptures()
        return .terminateNow
    }
}
