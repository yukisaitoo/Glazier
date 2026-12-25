import Actions
import Input
import Settings
import SettingsUI

/// Which hotkeys the app asks macOS for and which shortcut rows the feature pages show, worked out from the features
/// that are on and the user's shortcuts. `shortcut` looks up the user's shortcut for an action.
enum HotkeyPlan {
    /// Every action that has a shortcut, leaving out those of a feature that is not among `features`. An action
    /// whose shortcut cannot be changed goes in as a fixed hotkey.
    static func table(features: Set<Action.Feature>, shortcut: (Action) -> Shortcut?) -> HotkeyTable {
        let available = Action.available(with: features)
        let chosen = available.filter { $0.fixedShortcut == nil }.compactMap { action in
            shortcut(action).map { (action.rawValue, $0) }
        }
        let fixed = available.compactMap { action in action.fixedShortcut.map { (action.rawValue, $0) } }
        return HotkeyTable(Dictionary(uniqueKeysWithValues: chosen), fixed: Dictionary(uniqueKeysWithValues: fixed))
    }

    /// The shortcut rows of every feature's page: the actions whose shortcut the user can change, with the advice on what is
    /// wrong with it, then Command Tab, which only shows its keys. An action has its row whether its feature is on or not.
    /// Command Shift Tab has none: it is Command Tab held with Shift, and the switcher's own list of keys has Shift Tab.
    /// `table` holds the hotkeys the app asks macOS for, so nothing is reported against the shortcuts of a feature that is
    /// not running. `failures` is keyed by action.
    static func rows(
        _ table: HotkeyTable, systemShortcuts: Set<Shortcut>, failures: [String: HotkeyRegistry.Failure], shortcut: (Action) -> Shortcut?
    ) -> [SettingsModel.ShortcutRow] {
        let changeable = Action.changeable.compactMap { action in
            action.feature.map {
                SettingsModel.ShortcutRow(id: action.rawValue, title: action.title, page: page(of: $0), shortcut: shortcut(action))
            }
        }
        let trigger = SettingsModel.ShortcutRow(
            id: Action.showSwitcher.rawValue, title: Action.showSwitcher.title, page: .windowSwitcher, shortcut: nil,
            fixedKeys: Action.showSwitcher.fixedShortcut.map { [$0] } ?? [])
        return ShortcutAdvice.adding(
            to: changeable, problems: table.problems(systemShortcuts: systemShortcuts), failures: failures, fixedTitles: fixedTitles
        ) + [trigger]
    }

    private static func page(of feature: Action.Feature) -> SettingsPage {
        switch feature {
        case .spaces: .spaces
        case .snapping: .windowSnapping
        case .switcher: .windowSwitcher
        }
    }

    /// The names of the actions whose shortcut cannot be changed, for the advice on a row that asks for one of them.
    static var fixedTitles: [String: String] {
        Dictionary(uniqueKeysWithValues: Action.allCases.filter { $0.fixedShortcut != nil }.map { ($0.rawValue, $0.title) })
    }
}
