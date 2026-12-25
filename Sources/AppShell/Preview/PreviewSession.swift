#if DEBUG
import Actions
import AppKit
import Permissions
import SettingsUI
import SpaceSwitching
import Switcher

/// What the test copy of the app runs when it is started with `--preview`: the app's real windows and menu on made-up data,
/// for looking at states that are hard to reach for real. It starts no permission tracking, hotkeys, event taps
/// or Space switching, reads and writes no setting, and leaves a running copy of the app alone. Every click
/// changes a `PreviewState` and nothing else.
@MainActor
final class PreviewSession {
    private let onboarding: OnboardingWindow
    private let settingsWindow: SettingsWindow
    private var menuBarItem: MenuBarItem?
    private var picker: PreviewPicker?
    private var state = PreviewState()
    private lazy var spaceNumber = SpaceNumberPanel(settings: state.spaces)
    /// The made-up switcher of the scenario picked last. Picking another replaces it.
    private var windowSwitcher: WindowSwitcher?
    /// Takes the made-up Dock preview of the scenario picked last off the screen.
    private var hideDockPreview: () -> Void = {}

    init(dispatcher: Dispatcher, onboarding: OnboardingWindow, settingsWindow: SettingsWindow) {
        self.onboarding = onboarding
        self.settingsWindow = settingsWindow
        dispatcher.setHandler(for: .openSettings) {
            settingsWindow.model.leaveAbout()
            settingsWindow.show()
        }
        menuBarItem = MenuBarItem(
            dispatcher: dispatcher,
            showSetup: { [weak self] in self?.showOnboarding() },
            showAbout: {
                settingsWindow.model.showAbout()
                settingsWindow.show()
            },
            allowScreenRecording: { [weak self] in self?.changePermissions { $0.grant(.screenRecording) } }
        )
        connectWindows()
        refresh()
        picker = PreviewPicker { [weak self] in self?.show($0) }
        picker?.show()
    }

    private func connectWindows() {
        let model = settingsWindow.model
        model.setLoginItem = { [weak self] isOn in self?.change { $0.setLoginItem(isOn) } }
        // Only the page changes. macOS keeps a menu bar item's visibility in the app's settings, which the running
        // app shares. See docs/research/ui-and-build.md "macOS keeps a menu bar item's visibility in the app's settings".
        model.setShowsMenuBarItem = { [weak self] isShown in self?.change { $0.showsMenuBarItem = isShown } }
        model.setSpaces = { [weak self] spaces in self?.change { $0.spaces = spaces } }
        model.setSnapping = { [weak self] snapping in self?.change { $0.snapping = snapping } }
        model.setSwitcher = { [weak self] switcher in self?.change { $0.switcher = switcher } }
        model.setShortcut = { [weak self] id, shortcut in self?.change { $0.setShortcut(id, shortcut) } }
        model.restoreDefaultShortcuts = { [weak self] ids in self?.change { $0.restoreDefaultShortcuts(ids) } }
        model.grant = { [weak self] step in self?.changePermissions { $0.grant(step) } }
        onboarding.actions = OnboardingView.Actions(grant: model.grant)
    }

    private func change(_ apply: (inout PreviewState) -> Void) {
        apply(&state)
        refresh()
    }

    /// Carries out what the app does when its permissions change: onboarding closes itself once nothing is left,
    /// and comes up when the user has moved on a step.
    private func changePermissions(_ apply: (inout PreviewState) -> PermissionChangePolicy.Effect) {
        let effect = apply(&state)
        refresh()
        if effect == .start { onboarding.close() }
        guard effect == .showOnboarding else { return }
        onboarding.showWithoutFocus(accessibility: state.accessibility, screenRecording: state.screenRecording)
    }

    private func refresh() {
        state.show(in: settingsWindow.model)
        onboarding.showsMenuBarItem = state.showsMenuBarItem
        onboarding.update(accessibility: state.accessibility, screenRecording: state.screenRecording)
        menuBarItem?.offersSetup = state.offersSetup
        menuBarItem?.offersScreenRecording = state.offersScreenRecording
    }

    private func showOnboarding() {
        onboarding.show(accessibility: state.accessibility, screenRecording: state.screenRecording)
    }

    private func show(_ scenario: PreviewScenario) {
        // The app closes it too once both permissions are there. Left open it would show two done steps and no button.
        if scenario.surface != .onboarding { onboarding.close() }
        state = scenario.state
        refresh()
        windowSwitcher?.stop()
        windowSwitcher = nil
        hideDockPreview()
        hideDockPreview = {}
        switch scenario.surface {
        case .onboarding:
            showOnboarding()
        case .settings(let page):
            settingsWindow.model.page = page
            settingsWindow.show()
            guard let title = state.shortcuts.first(where: { $0.id == scenario.recordsShortcutOf })?.title else { return }
            // The page's buttons exist once SwiftUI has drawn the page, on a later turn of the run loop.
            Task { [settingsWindow] in
                try? await Task.sleep(for: .milliseconds(200))
                settingsWindow.window?.contentView?.pressShortcutButton(titled: title)
            }
        case .spaceNumber(let isBlank):
            spaceNumber.update(state.spaces)
            spaceNumber.switchDidLand(index: 1, isMissionControlOpen: false)
            if isBlank { spaceNumber.switchWillStart() }
        case .dockPreview(let windows, let withSheet):
            hideDockPreview = SwitcherSample.showDockPreview(windows: windows, withSheet: withSheet, settings: state.switcher)
        case .switcher(let windows, let pictures):
            windowSwitcher = SwitcherSample.switcher(windows: windows, settings: state.switcher, pictures: pictures)
            // On a later turn: the picker's click must finish first, or its window takes the keyboard back.
            Task { [windowSwitcher] in windowSwitcher?.triggerPressed() }
        case .menu:
            // On a later turn: the menu takes over the run loop until it closes, and the picker's click must finish first.
            Task { [menuBarItem] in menuBarItem?.openMenu() }
        }
    }
}
#endif
