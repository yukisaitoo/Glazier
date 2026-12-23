import Settings

/// Everything a user can ask Glazier to do. A hotkey and a menu item each name one of these.
public enum Action: String, CaseIterable, Sendable {
    case openSettings
    case previousSpace
    case nextSpace
    case leftHalf
    case rightHalf
    case topHalf
    case bottomHalf
    case fillScreen
    case showSwitcher
    case showSwitcherBackward

    /// A part of the app that can be switched off as a whole. An action that belongs to one only has a hotkey
    /// while that part is on.
    public enum Feature: Hashable, Sendable {
        case spaces
        case snapping
        case switcher

        /// The name of the feature's settings page, and the heading its shortcuts go under.
        public var title: String {
            switch self {
            case .spaces: "Spaces"
            case .snapping: "Window Snapping"
            case .switcher: "Window Switcher"
            }
        }
    }

    public var feature: Feature? {
        switch self {
        case .previousSpace, .nextSpace: .spaces
        case .leftHalf, .rightHalf, .topHalf, .bottomHalf, .fillScreen: .snapping
        case .showSwitcher, .showSwitcherBackward: .switcher
        default: nil
        }
    }

    /// Whether the action can have a shortcut at all. Opening Settings cannot: it is in the app's menu.
    public var hasShortcut: Bool { self != .openSettings }

    /// The actions that have a hotkey while only the features in `features` are on.
    public static func available(with features: Set<Feature>) -> [Action] {
        allCases.filter { action in action.hasShortcut && action.feature.map(features.contains) ?? true }
    }

    /// What asked for an action.
    public enum Source: String, Sendable {
        case hotkey
        case menu
    }

    /// The name shown in menus and on the Shortcuts page.
    public var title: String {
        switch self {
        case .openSettings: "Open Settings"
        case .previousSpace: "Move left a Space"
        case .nextSpace: "Move right a Space"
        case .leftHalf: "Move window to the left half"
        case .rightHalf: "Move window to the right half"
        case .topHalf: "Move window to the top half"
        case .bottomHalf: "Move window to the bottom half"
        case .fillScreen: "Fill the screen"
        case .showSwitcher: "Show the window switcher"
        case .showSwitcherBackward: "Select the previous window"
        }
    }

    /// The shortcut of an action whose shortcut cannot be changed. Its row on the Shortcuts page only shows it,
    /// and what `shortcutKey` stores for it is never read.
    public var fixedShortcut: Shortcut? {
        // Key code 48 is Tab.
        switch self {
        case .showSwitcher: Shortcut(keyCode: 48, modifiers: [.command])
        case .showSwitcherBackward: Shortcut(keyCode: 48, modifiers: [.command, .shift])
        default: nil
        }
    }

    /// Where the user's shortcut for this action is stored, and the shortcut it has until they choose one.
    public var shortcutKey: SettingKey<Shortcut?> {
        SettingKey(.shortcuts, rawValue, default: defaultShortcut)
    }

    private var defaultShortcut: Shortcut? {
        switch self {
        case .openSettings, .showSwitcher, .showSwitcherBackward: nil
        // Key codes 123 to 126 are the left, right, down and up arrow keys, and 36 is Return.
        case .previousSpace: Shortcut(keyCode: 123, modifiers: [.control, .command])
        case .nextSpace: Shortcut(keyCode: 124, modifiers: [.control, .command])
        case .leftHalf: Shortcut(keyCode: 123, modifiers: [.control, .option])
        case .rightHalf: Shortcut(keyCode: 124, modifiers: [.control, .option])
        case .topHalf: Shortcut(keyCode: 126, modifiers: [.control, .option])
        case .bottomHalf: Shortcut(keyCode: 125, modifiers: [.control, .option])
        case .fillScreen: Shortcut(keyCode: 36, modifiers: [.control, .option])
        }
    }
}
