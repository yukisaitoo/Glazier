#if DEBUG
import Actions
import Input
import Permissions
import Settings
import SettingsUI
import Snapping
import SpaceSwitching
import Switcher

/// Everything the preview shows, as plain values, and what each click in it changes. Nothing here reads or writes
/// a setting or asks macOS for anything: a click that would grant a permission or register a hotkey in the app
/// only changes these values, and the app's own pure code decides what follows.
struct PreviewState: Equatable {
    struct ShortcutSlot: Equatable {
        let id: String
        let title: String
        var group: String?
        /// Set when the shortcut only works while that feature is on.
        var feature: Action.Feature?
        var shortcut: Shortcut?
        let defaultShortcut: Shortcut?

        init(
            id: String, title: String, group: String? = nil, feature: Action.Feature? = nil, shortcut: Shortcut?
        ) {
            (self.id, self.title, self.group, self.feature) = (id, title, group, feature)
            (self.shortcut, defaultShortcut) = (shortcut, shortcut)
        }

        init(_ action: Action) {
            self.init(
                id: action.rawValue, title: action.title, group: action.feature?.title, feature: action.feature,
                shortcut: action.shortcutKey.defaultValue)
        }
    }

    var accessibility = PermissionStatus.granted
    var screenRecording = PermissionStatus.granted
    /// Whether the app has got past onboarding in this run. See `PermissionChangePolicy`.
    var hasStarted = true
    var loginItem = SettingsModel.LoginItem.off
    var showsMenuBarItem = true
    var spaces = SpaceSettings(isEnabled: true, overridesSwipe: false, detectsOverlays: true)
    var snapping = SnapSettings(isEnabled: true)
    var switcher = SwitcherSettings(isEnabled: true)
    /// The actions a release build has, in the order the Shortcuts page lists them.
    var shortcuts = [Action.previousSpace, .nextSpace, .leftHalf, .rightHalf, .topHalf, .bottomHalf, .fillScreen]
        .map(ShortcutSlot.init)
    /// The shortcuts macOS is taken to use itself.
    var systemShortcuts: Set<Shortcut> = []
    /// The shortcuts macOS is taken to turn down, and how.
    var failures: [Shortcut: HotkeyRegistry.Failure] = [:]

    var startFailures: [StartFailure.Part: StartFailure] = [:]
    var macOSTilesOnDrag = false

    /// Whether the menu offers "Finish Setting Up Glazier…".
    var offersSetup: Bool { !hasStarted }
    var offersScreenRecording: Bool { hasStarted && screenRecording != .granted }

    /// Stands in for the whole trip to System Settings: the permission is granted at once.
    mutating func grant(_ step: PermissionFlow.Step) -> PermissionChangePolicy.Effect {
        let offeredStep = PermissionFlow.liveStep(accessibility: accessibility, screenRecording: screenRecording)
        switch step {
        case .accessibility: accessibility = .granted
        case .screenRecording: screenRecording = .granted
        }
        let effect = PermissionChangePolicy.effect(
            accessibility: accessibility, screenRecording: screenRecording, hasStarted: hasStarted, offeredStep: offeredStep,
            isRelaunching: false)
        if effect == .start { hasStarted = true }
        return effect
    }

    mutating func setLoginItem(_ isOn: Bool) {
        guard loginItem != .unavailable else { return }
        loginItem = isOn ? .enabled : .off
    }

    mutating func setShortcut(_ id: String, _ shortcut: Shortcut?) {
        guard let index = shortcuts.firstIndex(where: { $0.id == id }) else { return }
        shortcuts[index].shortcut = shortcut
    }

    mutating func restoreDefaultShortcuts() {
        for index in shortcuts.indices { shortcuts[index].shortcut = shortcuts[index].defaultShortcut }
    }

    /// The Shortcuts page's rows, with the advice the app would give. As in the app, the shortcuts of a feature that
    /// is off are not registered, so nothing is reported against them.
    var shortcutRows: [SettingsModel.ShortcutRow] {
        var features = Set<Action.Feature>()
        if spaces.isEnabled { features.insert(.spaces) }
        if snapping.isEnabled { features.insert(.snapping) }
        if switcher.isEnabled { features.insert(.switcher) }
        let active = shortcuts.filter { slot in slot.feature.map(features.contains) ?? true }
        let held = Dictionary(uniqueKeysWithValues: active.compactMap { slot in slot.shortcut.map { (slot.id, $0) } })
        let table = HotkeyTable(held)
        let rows = shortcuts.map { slot in
            SettingsModel.ShortcutRow(
                id: slot.id, title: slot.title, group: slot.group, shortcut: slot.shortcut,
                isEnabled: slot.feature.map(features.contains) ?? true)
        }
        let problems = table.problems(systemShortcuts: systemShortcuts)
        let advised = ShortcutAdvice.adding(to: rows, problems: problems, failures: table.registrable.compactMapValues { failures[$0] })
        return HotkeyPlan.page(advised, features: features)
    }

    /// Puts the values on the settings window's model. The version reads as a release build's does.
    @MainActor
    func show(in model: SettingsModel) {
        (model.loginItem, model.showsMenuBarItem, model.spaces, model.snapping) = (loginItem, showsMenuBarItem, spaces, snapping)
        model.switcher = switcher
        (model.accessibility, model.screenRecording) = (accessibility, screenRecording)
        (model.startFailures, model.macOSTilesOnDrag) = (startFailures, macOSTilesOnDrag)
        model.shortcutRows = shortcutRows
        model.version = "Version 1.0"
    }
}
#endif
