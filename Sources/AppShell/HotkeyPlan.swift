import Actions
import Input
import Settings
import SettingsUI
import Switcher

/// Which hotkeys the app asks macOS for and which rows the Shortcuts page shows, worked out from the features that are
/// on and the user's shortcuts. `shortcut` looks up the user's shortcut for an action.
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

    /// One row for each action whose shortcut the user can change, whether its feature is on or not: a table would
    /// leave out one that is off. The row of a feature that is not among `features` cannot be used.
    static func rows(features: Set<Action.Feature>, shortcut: (Action) -> Shortcut?) -> [SettingsModel.ShortcutRow] {
        Action.changeable.map { action in
            SettingsModel.ShortcutRow(
                id: action.rawValue, title: action.title, group: action.feature?.title, shortcut: shortcut(action),
                isEnabled: action.feature.map(features.contains) ?? true)
        }
    }

    /// The heading of the keys that work while the switcher is open and nowhere else.
    static let inSwitcherTitle = "While the Window Switcher Is Open"

    /// Every row of the Shortcuts page, with the advice on what is wrong with its shortcut. `table` holds the hotkeys the
    /// app asks macOS for, so nothing is reported against the shortcuts of a feature that is not running. `failures`
    /// is keyed by action.
    static func page(
        _ table: HotkeyTable, features: Set<Action.Feature>, systemShortcuts: Set<Shortcut>,
        failures: [String: HotkeyRegistry.Failure], shortcut: (Action) -> Shortcut?
    ) -> [SettingsModel.ShortcutRow] {
        let advised = ShortcutAdvice.adding(
            to: rows(features: features, shortcut: shortcut), problems: table.problems(systemShortcuts: systemShortcuts),
            failures: failures, fixedTitles: fixedTitles)
        return page(advised, features: features)
    }

    /// The features in the order of the sidebar, and last the long box of keys that only work while the switcher is
    /// open. `changeable` are the rows from `rows`. The others only show their keys. Command Shift Tab has no row of its
    /// own: it is the trigger held with Shift, and the list has Shift Tab.
    private static func page(_ changeable: [SettingsModel.ShortcutRow], features: Set<Action.Feature>) -> [SettingsModel.ShortcutRow] {
        let (group, isEnabled) = (Action.Feature.switcher.title, features.contains(.switcher))
        let trigger = SettingsModel.ShortcutRow(
            id: Action.showSwitcher.rawValue, title: Action.showSwitcher.title, group: group, shortcut: nil,
            fixedKeys: Action.showSwitcher.fixedShortcut.map { [$0] } ?? [], isEnabled: isEnabled)
        let inSwitcher = SwitcherKeyPolicy.listedKeys.map { row in
            SettingsModel.ShortcutRow(
                id: "switcher.\(row.title)", title: row.title, group: inSwitcherTitle, shortcut: nil, fixedKeys: row.keys,
                isEnabled: isEnabled)
        }
        let isSpaces = { (row: SettingsModel.ShortcutRow) in row.group == Action.Feature.spaces.title }
        return changeable.filter { !isSpaces($0) } + [trigger] + changeable.filter(isSpaces) + inSwitcher
    }

    /// The names of the actions whose shortcut cannot be changed, for the advice on a row that asks for one of them.
    static var fixedTitles: [String: String] {
        Dictionary(uniqueKeysWithValues: Action.allCases.filter { $0.fixedShortcut != nil }.map { ($0.rawValue, $0.title) })
    }
}
