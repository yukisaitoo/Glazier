import Settings

/// Everything a user can ask Glazier to do. A hotkey, a menu item and the control channel each name one of these.
public enum Action: String, CaseIterable, Sendable {
    case openSettings
    #if DEBUG
    /// Does nothing but count its runs. It shows that a hotkey, the menu and the control channel reach the dispatcher.
    case test
    #endif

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
        #if DEBUG
        // Key code 5 is the G key.
        case .test: Shortcut(keyCode: 5, modifiers: [.control, .option, .command])
        #endif
        }
    }
}
