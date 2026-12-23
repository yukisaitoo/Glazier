import Actions
import AppKit
import Input
import os
import ServiceManagement
import Settings
import SettingsUI
import Snapping
import SpaceSwitching
import Switcher

/// The settings window: what it shows, and what its requests change.
extension AppDelegate {
    @objc func openSettings() {
        dispatcher.dispatch(.openSettings, from: .menu)
    }

    /// About is a page of the settings window. Opening Settings after it goes back to the page it took the place of.
    func showAbout() {
        let model = settingsWindow.model
        if model.page != .about { pageBeforeAbout = model.page }
        model.page = .about
        refreshSettings()
        settingsWindow.show()
    }

    func connectSettings() {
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
        model.setRecording = { [weak self] isRecording in
            guard let self else { return }
            hotkeys?.isPaused = isRecording
            let before = startFailures
            matchSystemCommandTab()
            if startFailures != before { refreshSettings() }
        }
        model.grant = { [weak self] in self?.permissions?.request($0) }
        dispatcher.setHandler(for: .openSettings) { [weak self] in
            guard let self else { return }
            if model.page == .about, let pageBeforeAbout { model.page = pageBeforeAbout }
            pageBeforeAbout = nil
            refreshSettings()
            settingsWindow.show()
        }
        // The user may be back from System Settings, or from another app, where they put right what a page told them of.
        settingsWindow.onBecomeKey = { [weak self] in
            self?.hotkeys?.retryFailures()
            self?.matchSystemCommandTab()
            self?.refreshSettings()
        }
    }

    func refreshSettings() {
        let model = settingsWindow.model
        model.loginItem = loginItem
        model.showsMenuBarItem = settings.value(MenuBarItem.isShownKey)
        model.spaces = SpaceSettings(from: settings)
        model.snapping = SnapSettings(from: settings)
        model.switcher = SwitcherSettings(from: settings)
        model.startFailures = startFailures
        model.macOSTilesOnDrag = SystemTiling.isOn
        // Read from the settings, not from the table: the table leaves out a feature that is off.
        let problems = hotkeyTable.problems(systemShortcuts: SystemShortcuts.enabled())
        let rows = ShortcutAdvice.adding(
            to: HotkeyPlan.rows(settings, features: enabledFeatures), problems: problems, failures: hotkeys?.failures ?? [:],
            fixedTitles: HotkeyPlan.fixedTitles)
        model.shortcutRows = HotkeyPlan.page(rows, features: enabledFeatures)
    }

    func shortcutsChanged() {
        hotkeys?.table = hotkeyTable
        matchSystemCommandTab()
        refreshSettings()
    }

    private func setShowsMenuBarItem(_ isShown: Bool) {
        settings.set(isShown, for: MenuBarItem.isShownKey)
        menuBarItem?.isShown = isShown
        onboarding.showsMenuBarItem = isShown
        if let permissions { onboarding.update(accessibility: permissions.accessibility, screenRecording: permissions.screenRecording) }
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
}
