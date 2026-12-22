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
        /// False for a key that only counts while the switcher is open: it is not registered with macOS, so it is
        /// not checked as a hotkey is.
        var isGlobal = true
        var shortcut: Shortcut?
        let defaultShortcut: Shortcut?

        init(
            id: String, title: String, group: String? = nil, feature: Action.Feature? = nil, isGlobal: Bool = true, shortcut: Shortcut?
        ) {
            (self.id, self.title, self.group, self.feature, self.isGlobal) = (id, title, group, feature, isGlobal)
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
    var spaces = SpaceSettings(isEnabled: true, isSmooth: false, overridesSwipe: false, detectsOverlays: true)
    var snapping = SnapSettings(isEnabled: true)
    var switcher = SwitcherSettings(isEnabled: true)
    /// The actions a release build has, in the order the Shortcuts page lists them.
    var shortcuts = [Action.openSettings, .previousSpace, .nextSpace, .leftHalf, .rightHalf, .topHalf, .bottomHalf, .fillScreen]
        .map(ShortcutSlot.init)
    /// The shortcuts macOS is taken to use itself.
    var systemShortcuts: Set<Shortcut> = []
    /// The shortcuts macOS is taken to turn down, and how.
    var failures: [Shortcut: HotkeyRegistry.Failure] = [:]

    /// Whether the menu offers "Finish Setting Up Glazier…".
    var offersSetup: Bool { !hasStarted }

    /// Stands in for the whole trip to System Settings: the permission is granted at once.
    mutating func grant(_ step: PermissionFlow.Step) -> PermissionChangePolicy.Effect {
        switch step {
        case .accessibility: accessibility = .granted
        case .screenRecording: screenRecording = .granted
        }
        return permissionsChanged()
    }

    mutating func skipScreenRecording() -> PermissionChangePolicy.Effect {
        screenRecording = .skipped
        return permissionsChanged()
    }

    private mutating func permissionsChanged() -> PermissionChangePolicy.Effect {
        let effect = PermissionChangePolicy.effect(accessibility: accessibility, screenRecording: screenRecording, hasStarted: hasStarted)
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
        let active = shortcuts.filter { slot in slot.isGlobal && (slot.feature.map(features.contains) ?? true) }
        let held = Dictionary(uniqueKeysWithValues: active.compactMap { slot in slot.shortcut.map { (slot.id, $0) } })
        let table = HotkeyTable(held)
        let rows = shortcuts.map { SettingsModel.ShortcutRow(id: $0.id, title: $0.title, group: $0.group, shortcut: $0.shortcut) }
        let problems = table.problems(systemShortcuts: systemShortcuts)
        return ShortcutAdvice.adding(to: rows, problems: problems, failures: table.registrable.compactMapValues { failures[$0] })
    }

    /// Puts the values on the settings window's model. The version reads as a release build's does.
    @MainActor
    func show(in model: SettingsModel) {
        (model.loginItem, model.showsMenuBarItem, model.spaces, model.snapping) = (loginItem, showsMenuBarItem, spaces, snapping)
        (model.accessibility, model.screenRecording) = (accessibility, screenRecording)
        model.shortcutRows = shortcutRows
        model.version = "Version 0.1.0"
    }
}
#endif
