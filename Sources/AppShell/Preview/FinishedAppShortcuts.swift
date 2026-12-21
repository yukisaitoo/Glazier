#if DEBUG
import Actions
import Carbon.HIToolbox
import Settings

extension PreviewState.ShortcutSlot {
    /// Every shortcut the finished app is planned to have, for the sketch of the whole Shortcuts page. The snapping
    /// defaults are those of Rectangle's recommended set for the five layouts kept. The switcher's are the AltTab fork's.
    static let finishedApp: [PreviewState.ShortcutSlot] = {
        func snap(_ title: String, _ key: Int) -> Self {
            let shortcut = Shortcut(keyCode: UInt32(key), modifiers: [.control, .option])
            return Self(id: title, title: title, group: "Window Snapping", shortcut: shortcut)
        }
        func switcher(_ title: String, _ key: Int) -> Self {
            let shortcut = Shortcut(keyCode: UInt32(key), modifiers: [])
            return Self(id: title, title: title, group: "While the Switcher Is Open", isGlobal: false, shortcut: shortcut)
        }
        let spaces = [Action.previousSpace, .nextSpace].map { action in
            Self(id: action.rawValue, title: action.title, group: "Spaces", feature: .spaces, shortcut: action.shortcutKey.defaultValue)
        }
        let showSwitcher = Self(
            id: "showSwitcher", title: "Show window switcher", group: "Window Switcher", isGlobal: false,
            shortcut: Shortcut(keyCode: UInt32(kVK_Tab), modifiers: [.option])
        )
        return [Self(.openSettings)] + spaces + [
            snap("Move window to the left half", kVK_LeftArrow),
            snap("Move window to the right half", kVK_RightArrow),
            snap("Move window to the top half", kVK_UpArrow),
            snap("Move window to the bottom half", kVK_DownArrow),
            snap("Fill the screen", kVK_Return),
            showSwitcher,
            switcher("Close window", kVK_ANSI_W),
            switcher("Minimize or restore window", kVK_ANSI_M),
            switcher("Enter or exit full screen", kVK_ANSI_F),
            switcher("Hide or show app", kVK_ANSI_H),
            switcher("Quit app", kVK_ANSI_Q)
        ]
    }()
}
#endif
