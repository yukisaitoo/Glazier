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
    private let settingsWindow = SettingsWindow()
    private var permissions: PermissionTracker?
    private var hotkeys: HotkeyRegistry?
    private var eventTaps: EventTapService?
    private var spaceSwitcher: SpaceSwitcher?
    private let snapper = Snapper()
    private var dragSnapper: DragSnapper?
    private lazy var spaceNumber = SpaceNumberPanel(settings: SpaceSettings(from: settings))
    private var menuBarItem: MenuBarItem?
    /// Whether the features have been started in this run. They start once, when the permissions allow it.
    private var hasStarted = false
    #if DEBUG
    private var controlChannel: ControlChannel?
    private var preview: PreviewSession?
    private var testRuns = 0
    #endif

    func applicationDidFinishLaunching(_ notification: Notification) {
        #if DEBUG
        if runProbeIfRequested() { return }
        // Before the control channel exists, so a preview never answers a request meant for the running app.
        if CommandLine.arguments.contains("--preview") {
            preview = PreviewSession(dispatcher: dispatcher, onboarding: onboarding, settingsWindow: settingsWindow)
            return
        }
        dispatcher.setHandler(for: .test) { [weak self] in self?.testRuns += 1 }
        controlChannel = ControlChannel(dispatcher: dispatcher) { [weak self] in self?.testRuns ?? 0 }
        #endif
        menuBarItem = MenuBarItem(
            dispatcher: dispatcher,
            showSetup: { [weak self] in self?.showOnboarding() },
            showAbout: { [weak self] in
                self?.settingsWindow.model.page = .about
                self?.dispatcher.dispatch(.openSettings, from: .menu)
            }
        )
        menuBarItem?.isShown = settings.value(MenuBarItem.isShownKey)
        connectSettings()
        trackPermissions()
    }

    /// Opening the app while it runs is the way back to Settings when the menu bar item is hidden.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        dispatcher.dispatch(.openSettings, from: .menu)
        return false
    }

    private func trackPermissions() {
        let tracker = PermissionTracker(settings: settings)
        permissions = tracker
        onboarding.actions = OnboardingView.Actions(
            grant: { [weak self] in self?.grant($0) },
            continueWithoutScreenRecording: { tracker.setScreenRecordingSkipped(true) }
        )
        tracker.onReading = { [weak self] in self?.permissionsWereRead() }
        tracker.start()
    }

    private func permissionsWereRead() {
        guard let permissions else { return }
        onboarding.update(accessibility: permissions.accessibility, screenRecording: shownScreenRecording)
        settingsWindow.model.accessibility = permissions.accessibility
        settingsWindow.model.screenRecording = permissions.screenRecording
        let effect = PermissionChangePolicy.effect(
            accessibility: permissions.accessibility, screenRecording: permissions.screenRecording, hasStarted: hasStarted
        )
        switch effect {
        case .start:
            hasStarted = true
            menuBarItem?.offersSetup = false
            onboarding.close()
            eventTaps = EventTapService()
            startWindowTracking()
            startSpaceSwitching()
            startSnapping()
            hotkeys = registerHotkeys()
        case .showOnboarding:
            menuBarItem?.offersSetup = true
            if !onboarding.isVisible { showOnboarding() }
        case .relaunch:
            // Every event tap and hotkey stops before anything else happens.
            eventTaps?.removeAll()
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
        model.setRecording = { [weak self] in self?.hotkeys?.isPaused = $0 }
        model.grant = { [weak self] in self?.grant($0) }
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
        // Read from the settings, not from the table: the table leaves out a feature that is off.
        let rows = Action.allCases.map { action in
            SettingsModel.ShortcutRow(
                id: action.rawValue, title: action.title, group: action.feature?.title, shortcut: settings.value(action.shortcutKey))
        }
        let problems = hotkeyTable.problems(systemShortcuts: SystemShortcuts.enabled())
        model.shortcutRows = ShortcutAdvice.adding(to: rows, problems: problems, failures: hotkeys?.failures ?? [:])
    }

    private func shortcutsChanged() {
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
        // A dev build must never become a login item: it would start at login next to the release build.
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

    /// The shortcuts to register: every action that has one, leaving out those of a feature that is off.
    private var hotkeyTable: HotkeyTable {
        var features = Set<Action.Feature>()
        if SpaceSettings(from: settings).isEnabled { features.insert(.spaces) }
        if SnapSettings(from: settings).isEnabled { features.insert(.snapping) }
        let shortcuts = Action.available(with: features).compactMap { action in
            settings.value(action.shortcutKey).map { (action.rawValue, $0) }
        }
        return HotkeyTable(Dictionary(uniqueKeysWithValues: shortcuts))
    }

    private func registerHotkeys() -> HotkeyRegistry {
        let registry = HotkeyRegistry()
        registry.onFire = { [dispatcher] id in
            guard let action = Action(rawValue: id) else { return }
            dispatcher.dispatch(action, from: .hotkey)
        }
        registry.table = hotkeyTable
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

/// Window snapping.
extension AppDelegate {
    /// Gives each snapping action its handler, and starts drag to snap if it is on. With snapping off the actions
    /// have no handler, as the Space actions have none with Space switching off.
    fileprivate func startSnapping() {
        let snapSettings = SnapSettings(from: settings)
        guard snapSettings.isEnabled else { return }
        for action in Action.allCases {
            guard let layout = action.snapLayout else { continue }
            dispatcher.setHandler(for: action) { [weak self] in
                guard let self else { return }
                snapper.press(layout, cyclesSizes: SnapSettings(from: settings).cyclesSizes)
            }
        }
        dragSnapper?.restoresSize = snapSettings.restoresSizeOnDrag
        guard snapSettings.snapsOnDrag, dragSnapper == nil, let eventTaps else { return }
        dragSnapper = DragSnapper(taps: eventTaps, snapper: snapper, restoresSize: snapSettings.restoresSizeOnDrag)
        if dragSnapper == nil {
            Logger(subsystem: Bundle.main.bundleIdentifier ?? "Glazier", category: "snapping")
                .error("macOS refused the mouse tap, so drag to snap is off")
        }
    }

    /// Saves the settings and makes the running app match them: the handlers, the mouse tap and the hotkeys.
    fileprivate func applySnapSettings(_ snapSettings: SnapSettings) {
        snapSettings.write(to: settings)
        if !snapSettings.isEnabled { Action.allCases.filter { $0.snapLayout != nil }.forEach(dispatcher.removeHandler) }
        if !snapSettings.isEnabled || !snapSettings.snapsOnDrag {
            dragSnapper?.stop()
            dragSnapper = nil
        }
        if hasStarted { startSnapping() }
        shortcutsChanged()
    }
}
