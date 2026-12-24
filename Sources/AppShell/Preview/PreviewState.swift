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
        var shortcut: Shortcut?
        let defaultShortcut: Shortcut?

        init(_ action: Action) {
            (id, title) = (action.rawValue, action.title)
            defaultShortcut = action.shortcutKey.defaultValue
            shortcut = defaultShortcut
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
    /// The shortcut of each action the user can change. The page puts the rows in its own order.
    var shortcuts = Action.changeable.map(ShortcutSlot.init)
    /// The shortcuts macOS is taken to use itself.
    var systemShortcuts: Set<Shortcut> = []
    /// The shortcuts macOS is taken to turn down, and how.
    var failures: [Shortcut: HotkeyRegistry.Failure] = [:]

    /// What happens to a part when it is switched on.
    var startFailures: [StartFailure.Part: StartFailure] = [:]
    /// What has happened to the parts that are on. As in the app, a part that is switched off has not failed.
    var shownFailures: [StartFailure.Part: StartFailure] {
        startFailures.filter { part, _ in
            switch part {
            case .switcher: switcher.isEnabled
            case .dockPreviews: switcher.showsDockPreviews
            case .snapping: snapping.isEnabled
            case .dragToSnap: snapping.isEnabled && snapping.snapsOnDrag
            case .spaces: spaces.isEnabled
            }
        }
    }
    var macOSTilesOnDrag = false

    /// Whether the menu offers "Finish Setting Up Glazier…".
    var offersSetup: Bool { MenuBarItem.offers(hasStarted: hasStarted, screenRecording: screenRecording).setup }
    var offersScreenRecording: Bool { MenuBarItem.offers(hasStarted: hasStarted, screenRecording: screenRecording).screenRecording }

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
        let typed = { (action: Action) in shortcuts.first { $0.id == action.rawValue }?.shortcut }
        let table = HotkeyPlan.table(features: features, shortcut: typed)
        let advised = ShortcutAdvice.adding(
            to: HotkeyPlan.rows(features: features, shortcut: typed), problems: table.problems(systemShortcuts: systemShortcuts),
            failures: table.registrable.compactMapValues { failures[$0] }, fixedTitles: HotkeyPlan.fixedTitles)
        return HotkeyPlan.page(advised, features: features)
    }

    /// Puts the values on the settings window's model.
    @MainActor
    func show(in model: SettingsModel) {
        (model.loginItem, model.showsMenuBarItem, model.spaces, model.snapping) = (loginItem, showsMenuBarItem, spaces, snapping)
        model.switcher = switcher
        (model.accessibility, model.screenRecording) = (accessibility, screenRecording)
        (model.startFailures, model.macOSTilesOnDrag) = (shownFailures, macOSTilesOnDrag)
        model.shortcutRows = shortcutRows
        model.version = "Version 1.0"
    }
}
#endif
