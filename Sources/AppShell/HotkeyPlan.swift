import Actions
import Input
import Settings
import SettingsUI

/// Which hotkeys the app asks macOS for and which rows the Shortcuts page shows, worked out from the settings.
enum HotkeyPlan {
    /// Every action that has a shortcut, leaving out those of a feature that is not among `features`. An action
    /// whose shortcut cannot be changed goes in as a fixed hotkey.
    static func table(_ settings: SettingsStore, features: Set<Action.Feature>) -> HotkeyTable {
        let available = Action.available(with: features)
        let chosen = available.filter { $0.fixedShortcut == nil }.compactMap { action in
            settings.value(action.shortcutKey).map { (action.rawValue, $0) }
        }
        let fixed = available.compactMap { action in action.fixedShortcut.map { (action.rawValue, $0) } }
        return HotkeyTable(Dictionary(uniqueKeysWithValues: chosen), fixed: Dictionary(uniqueKeysWithValues: fixed))
    }

    /// One row for each action whose shortcut the user can change. Read from the settings, not from a table: a
    /// table leaves out a feature that is off.
    static func rows(_ settings: SettingsStore) -> [SettingsModel.ShortcutRow] {
        Action.allCases.filter { $0.fixedShortcut == nil }.map { action in
            SettingsModel.ShortcutRow(
                id: action.rawValue, title: action.title, group: action.feature?.title, shortcut: settings.value(action.shortcutKey))
        }
    }

    /// The names of the actions that have no row, for the advice on a row that asks for one of their shortcuts.
    static var fixedTitles: [String: String] {
        Dictionary(uniqueKeysWithValues: Action.allCases.filter { $0.fixedShortcut != nil }.map { ($0.rawValue, $0.title) })
    }
}
