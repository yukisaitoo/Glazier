import Carbon.HIToolbox
import Settings

/// The shortcuts macOS itself owns, listed in System Settings under Keyboard, Keyboard Shortcuts.
public enum SystemShortcuts {
    private static let fnFlag = 0x20000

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

    /// macOS reports arrow, function and navigation keys with the Fn flag set. A `Shortcut` never carries it. On a key
    /// one types with, the flag is the Globe key: Globe Control F is not Control F. Nil for those.
    /// See docs/research/input.md "macOS lists its own shortcuts through `CopySymbolicHotKeys`".
    static func shortcut(keyCode: Int, modifiers: Int) -> Shortcut? {
        // The typing keys, with Return, Tab, Space, Delete and Escape, come before every other key.
        guard modifiers & fnFlag == 0 || keyCode > kVK_Escape else { return nil }
        let reported = Shortcut.Modifiers(rawValue: UInt32(truncatingIfNeeded: modifiers))
        return Shortcut(keyCode: UInt32(keyCode), modifiers: reported.intersection([.command, .option, .control, .shift]))
    }
}
