import Settings

/// Everything a user can ask Glazier to do. A hotkey, a menu item and the control channel each name one of these.
public enum Action: String, CaseIterable, Sendable {
    case openSettings
    case previousSpace
    case nextSpace
    #if DEBUG
    /// Does nothing but count its runs. It shows that a hotkey, the menu and the control channel reach the dispatcher.
    case test
    #endif

    /// A part of the app that can be switched off as a whole. An action that belongs to one only has a hotkey
    /// while that part is on.
    public enum Feature: Sendable {
        case spaces
    }

    public var feature: Feature? {
        switch self {
        case .previousSpace, .nextSpace: .spaces
        default: nil
        }
    }

    /// What asked for an action.
    public enum Source: String, Sendable {
        case hotkey
        case menu
        case controlChannel
    }

    /// The name shown in menus and on the Shortcuts page.
    public var title: String {
        switch self {
        case .openSettings: "Open Settings"
        case .previousSpace: "Move Left a Space"
        case .nextSpace: "Move Right a Space"
        #if DEBUG
        case .test: "Run Test Action"
        #endif
        }
    }

    /// Where the user's shortcut for this action is stored, and the shortcut it has until they choose one.
    public var shortcutKey: SettingKey<Shortcut?> {
        SettingKey(.shortcuts, rawValue, default: defaultShortcut)
    }

    private var defaultShortcut: Shortcut? {
        switch self {
        case .openSettings: nil
        // Key codes 123 and 124 are the left and right arrow keys.
        case .previousSpace: Shortcut(keyCode: 123, modifiers: [.control, .command])
        case .nextSpace: Shortcut(keyCode: 124, modifiers: [.control, .command])
        #if DEBUG
        // Key code 5 is the G key.
        case .test: Shortcut(keyCode: 5, modifiers: [.control, .option, .command])
        #endif
        }
    }
}
