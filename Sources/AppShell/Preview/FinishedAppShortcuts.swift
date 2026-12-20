#if DEBUG
import Actions
import Carbon.HIToolbox
import Settings

extension PreviewState.ShortcutSlot {
    /// Every shortcut the finished app is planned to have, for the sketch of the whole Shortcuts page. The snapping
    /// defaults are Rectangle's recommended set. The switcher's are the AltTab fork's.
    static let finishedApp: [PreviewState.ShortcutSlot] = {
        let controlOption: Shortcut.Modifiers = [.control, .option]
        func snap(_ group: String, _ title: String, _ key: Int? = nil, _ modifiers: Shortcut.Modifiers = [.control, .option]) -> Self {
            let shortcut = key.map { Shortcut(keyCode: UInt32($0), modifiers: modifiers) }
            return Self(id: "\(group).\(title)", title: title, group: group, shortcut: shortcut)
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
            snap("Halves", "Move window to the left half", kVK_LeftArrow),
            snap("Halves", "Move window to the right half", kVK_RightArrow),
            snap("Halves", "Move window to the top half", kVK_UpArrow),
            snap("Halves", "Move window to the bottom half", kVK_DownArrow),
            snap("Halves", "Move window to the center half"),
            snap("Quarters", "Move window to the top left quarter", kVK_ANSI_U),
            snap("Quarters", "Move window to the top right quarter", kVK_ANSI_I),
            snap("Quarters", "Move window to the bottom left quarter", kVK_ANSI_J),
            snap("Quarters", "Move window to the bottom right quarter", kVK_ANSI_K),
            snap("Thirds", "Move window to the left third", kVK_ANSI_D),
            snap("Thirds", "Move window to the center third", kVK_ANSI_F),
            snap("Thirds", "Move window to the right third", kVK_ANSI_G),
            snap("Thirds", "Move window to the left two thirds", kVK_ANSI_E),
            snap("Thirds", "Move window to the center two thirds", kVK_ANSI_R),
            snap("Thirds", "Move window to the right two thirds", kVK_ANSI_T),
            snap("Size", "Fill the screen", kVK_Return),
            snap("Size", "Almost fill the screen"),
            snap("Size", "Fill the screen’s height", kVK_UpArrow, controlOption.union(.shift)),
            snap("Size", "Center window", kVK_ANSI_C),
            snap("Size", "Return to previous size", kVK_Delete),
            snap("Size", "Make window larger", kVK_ANSI_Equal),
            snap("Size", "Make window smaller", kVK_ANSI_Minus),
            snap("Move", "Move window to the left edge"),
            snap("Move", "Move window to the right edge"),
            snap("Move", "Move window to the top edge"),
            snap("Move", "Move window to the bottom edge"),
            snap("Displays", "Move window to the previous display", kVK_LeftArrow, controlOption.union(.command)),
            snap("Displays", "Move window to the next display", kVK_RightArrow, controlOption.union(.command)),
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
