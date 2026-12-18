import Carbon.HIToolbox
import Settings

/// The shortcuts macOS itself owns, listed in System Settings under Keyboard, Keyboard Shortcuts.
public enum SystemShortcuts {
    /// The ones that are turned on.
    public static func enabled() -> Set<Shortcut> {
        var list: Unmanaged<CFArray>?
        guard CopySymbolicHotKeys(&list) == noErr, let entries = list?.takeRetainedValue() as? [[String: Any]] else { return [] }
        return Set(entries.compactMap { entry in
            guard entry[kHISymbolicHotKeyEnabled] as? Bool == true,
                  let keyCode = entry[kHISymbolicHotKeyCode] as? Int,
                  let modifiers = entry[kHISymbolicHotKeyModifiers] as? Int else { return nil }
            return shortcut(keyCode: keyCode, modifiers: modifiers)
        })
    }

    /// macOS reports arrow, function and navigation keys with the Fn flag set. A `Shortcut` never carries it.
    static func shortcut(keyCode: Int, modifiers: Int) -> Shortcut {
        let reported = Shortcut.Modifiers(rawValue: UInt32(truncatingIfNeeded: modifiers))
        return Shortcut(keyCode: UInt32(keyCode), modifiers: reported.intersection([.command, .option, .control, .shift]))
    }
}
