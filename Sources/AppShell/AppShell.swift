import Actions
import AppKit
import DesktopModel
import Input
import os
import Permissions
import ServiceManagement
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
    private let onboarding = OnboardingWindow(menuBarGlyph: MenuBarGlyph.image)
    private let settingsWindow = SettingsWindow()
    private var permissions: PermissionTracker?
    var hotkeys: HotkeyRegistry?
    var eventTaps: EventTapService?
    var spaceSwitcher: SpaceSwitcher?
    let snapper = Snapper()
    var dragSnapper: DragSnapper?
    var windowSwitcher: WindowSwitcher?
    var dockPreviews: DockPreviews?
    private lazy var spaceNumber = SpaceNumberPanel(settings: SpaceSettings(from: settings))
    private var menuBarItem: MenuBarItem?
    /// Whether the features have been started in this run. They start once, when the permissions allow it.
    var hasStarted = false
    /// The step the onboarding window last came up for. See `PermissionChangePolicy`.
    private var offeredStep: PermissionFlow.Step?
    #if DEBUG
    private var preview: PreviewSession?
    #endif

    func applicationDidFinishLaunching(_ notification: Notification) {
        #if DEBUG
        if runProbeIfRequested() { return }
        if CommandLine.arguments.contains("--preview") {
            preview = PreviewSession(dispatcher: dispatcher, onboarding: onboarding, settingsWindow: settingsWindow)
            return
        }
        // The test copy has the app's bundle ID and settings. Started as the app, it would be a second Glazier on
        // the same keys, beside the one in use.
        FileHandle.standardError.write(Data("The test copy only runs with --probe or --preview.\n".utf8))
        exit(2)
        #else
        repairSystemCommandTab()
        menuBarItem = MenuBarItem(
            dispatcher: dispatcher,
            showSetup: { [weak self] in self?.showOnboarding() },
            showAbout: { [weak self] in
                self?.settingsWindow.model.page = .about
                self?.dispatcher.dispatch(.openSettings, from: .menu)
            }
        )
        menuBarItem?.isShown = settings.value(MenuBarItem.isShownKey)
        menuBarItem?.allowScreenRecording = { [weak self] in self?.permissions?.request(.screenRecording) }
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
            offeredStep: offeredStep
        )
        switch effect {
        case .start:
            hasStarted = true
            onboarding.close()
            eventTaps = EventTapService()
            startWindowTracking()
            startSpaceSwitching()
            startSnapping()
            startSwitcher()
            startDockPreviews()
            hotkeys = registerHotkeys()
            takeSystemCommandTab()
        case .showOnboarding:
            offerStep()
        case .relaunch:
            // Every event tap and hotkey stops before anything else happens.
            eventTaps?.removeAll()
            hotkeys = nil
            relaunch()
        case .nothing:
            break
        }
        menuBarItem?.offersSetup = !hasStarted
        menuBarItem?.offersScreenRecording = hasStarted && permissions.screenRecording != .granted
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
        SystemCommandTab.giveBack()
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.createsNewApplicationInstance = true
        // @Sendable: the completion runs off the main thread, and without it Swift takes the block for main-actor
        // code and stops the app there.
        NSWorkspace.shared.openApplication(at: Bundle.main.bundleURL, configuration: configuration) { @Sendable _, _ in
            Task { @MainActor in NSApp.terminate(nil) }
        }
    }

    private func connectSettings() {
        let model = settingsWindow.model
        let info = Bundle.main.infoDictionary ?? [:]
        model.version = "Version \(info["CFBundleShortVersionString"] ?? "?")"
        #if DEBUG
        if let commit = info["GitCommitHash"] { model.version += " (\(commit))" }
        #endif
        model.setLoginItem = { [weak self] in self?.setLoginItem($0) }
        model.setShowsMenuBarItem = { [weak self] in self?.setShowsMenuBarItem($0) }
        model.setShortcut = { [weak self] id, shortcut in
            guard let self, let action = Action(rawValue: id) else { return }
            settings.set(shortcut, for: action.shortcutKey)
            shortcutsChanged()
        }
        model.restoreDefaultShortcuts = { [weak self] in
            guard let self else { return }
            Action.allCases.forEach { self.settings.reset($0.shortcutKey) }
            shortcutsChanged()
        }
        model.setSpaces = { [weak self] in self?.applySpaceSettings($0) }
        model.setSnapping = { [weak self] in self?.applySnapSettings($0) }
        model.setSwitcher = { [weak self] in self?.applySwitcherSettings($0) }
        model.setRecording = { [weak self] in self?.hotkeys?.isPaused = $0 }
        model.grant = { [weak self] in self?.permissions?.request($0) }
        dispatcher.setHandler(for: .openSettings) { [weak self] in
            self?.refreshSettings()
            self?.settingsWindow.show()
        }
    }

    private func refreshSettings() {
        let model = settingsWindow.model
        model.loginItem = loginItem
        model.showsMenuBarItem = settings.value(MenuBarItem.isShownKey)
        model.spaces = SpaceSettings(from: settings)
        model.snapping = SnapSettings(from: settings)
        model.switcher = SwitcherSettings(from: settings)
        // Read from the settings, not from the table: the table leaves out a feature that is off.
        let problems = hotkeyTable.problems(systemShortcuts: SystemShortcuts.enabled())
        model.shortcutRows = ShortcutAdvice.adding(
            to: HotkeyPlan.rows(settings, features: enabledFeatures), problems: problems, failures: hotkeys?.failures ?? [:],
            fixedTitles: HotkeyPlan.fixedTitles
        ) + HotkeyPlan.fixedRows(features: enabledFeatures)
    }

    func shortcutsChanged() {
        hotkeys?.table = hotkeyTable
        refreshSettings()
    }

    private func setShowsMenuBarItem(_ isShown: Bool) {
        settings.set(isShown, for: MenuBarItem.isShownKey)
        menuBarItem?.isShown = isShown
        settingsWindow.model.showsMenuBarItem = isShown
    }

    private var loginItem: SettingsModel.LoginItem {
        #if DEBUG
        // The test copy must never become the login item: it has the app's bundle ID.
        .unavailable
        #else
        switch SMAppService.mainApp.status {
        case .enabled: .enabled
        case .requiresApproval: .needsApproval
        default: .off
        }
        #endif
    }

    private func setLoginItem(_ isOn: Bool) {
        #if !DEBUG
        do {
            if isOn { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
        } catch {
            Logger(subsystem: Bundle.main.bundleIdentifier ?? "Glazier", category: "settings")
                .error("login item change failed: \(String(describing: error), privacy: .public)")
        }
        if isOn, SMAppService.mainApp.status == .requiresApproval { SMAppService.openSystemSettingsLoginItems() }
        #endif
        settingsWindow.model.loginItem = loginItem
    }

    private func startWindowTracking() {
        guard Desktop.start() else { return }
        // The click tap names the window a click is about to activate. It listens and swallows nothing.
        _ = eventTaps?.add(at: .cgAnnotatedSessionEventTap, events: Desktop.clickEvents, canSwallow: false) { _, event in
            Desktop.handleClickEvent(event)
            return event
        }
    }

    private func startSpaceSwitching() {
        let spaceSettings = SpaceSettings(from: settings)
        guard spaceSettings.isEnabled, let eventTaps else { return }
        let log = Logger(subsystem: Bundle.main.bundleIdentifier ?? "Glazier", category: "spaces")
        guard let switcher = SpaceSwitcher(taps: eventTaps, settings: spaceSettings) else {
            return log.error("macOS refused the gesture tap, so Space switching is off")
        }
        spaceSwitcher = switcher
        let spaceNumber = spaceNumber
        switcher.onWillSwitch = { spaceNumber.switchWillStart() }
        switcher.onDidSwitch = { spaceNumber.switchDidLand(index: $0, isMissionControlOpen: $1) }
        dispatcher.setHandler(for: .previousSpace) { switcher.switchSpace(.left) }
        dispatcher.setHandler(for: .nextSpace) { switcher.switchSpace(.right) }
        log.info("space switching started")
    }

    /// Saves the settings and makes the running app match them: the gesture tap, the two handlers, the Space number
    /// box and the hotkeys.
    private func applySpaceSettings(_ spaceSettings: SpaceSettings) {
        spaceSettings.write(to: settings)
        spaceNumber.update(spaceSettings)
        if !spaceSettings.isEnabled, let spaceSwitcher {
            spaceSwitcher.stop()
            self.spaceSwitcher = nil
            dispatcher.removeHandler(for: .previousSpace)
            dispatcher.removeHandler(for: .nextSpace)
        }
        if let spaceSwitcher { spaceSwitcher.update(spaceSettings) } else if hasStarted { startSpaceSwitching() }
        shortcutsChanged()
    }

    /// The features whose switch is on.
    private var enabledFeatures: Set<Action.Feature> {
        var features = Set<Action.Feature>()
        if SpaceSettings(from: settings).isEnabled { features.insert(.spaces) }
        if SnapSettings(from: settings).isEnabled { features.insert(.snapping) }
        if SwitcherSettings(from: settings).isEnabled { features.insert(.switcher) }
        return features
    }

    /// The shortcuts to register: those of the features that are on. The switcher only counts once it has started,
    /// and not while an app the exceptions leave Command Tab to is in front.
    private var hotkeyTable: HotkeyTable {
        var features = enabledFeatures
        if windowSwitcher?.isShortcutOff ?? true { features.remove(.switcher) }
        return HotkeyPlan.table(settings, features: features)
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
        for (id, failure) in registry.failures {
            log.error("\(id, privacy: .public) was not registered: \(String(describing: failure), privacy: .public)")
        }
        let wanted = registry.table.shortcuts.count + registry.table.fixed.count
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
