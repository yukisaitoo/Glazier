import Carbon.HIToolbox
import Settings

/// How a shortcut is written in the UI: the modifier symbols in Apple's order, then the key's name.
public enum ShortcutLabel {
    @MainActor
    public static func text(for shortcut: Shortcut) -> String {
        symbols(for: shortcut.modifiers) + (keyName(shortcut.keyCode) ?? "Key \(shortcut.keyCode)")
    }

    /// The key's name in the current keyboard layout, or nil if it has none.
    @MainActor
    public static func keyName(_ keyCode: UInt32) -> String? {
        if let name = namedKeys[Int(keyCode)] { return name }
        guard let character = character(for: keyCode) else { return nil }
        // The keycap mark keeps a keypad key apart from the key with the same character in the main rows.
        return keypadKeys.contains(Int(keyCode)) ? character + "\u{20E3}" : keycap(character)
    }

    /// Letters are capitals on a key. "ß" stays as it is: its capital is "SS", which reads as two keys.
    static func keycap(_ character: String) -> String {
        let capital = character.uppercased()
        return capital.count == 1 ? capital : character
    }

    public static func symbols(for modifiers: Shortcut.Modifiers) -> String {
        let symbols: [(Shortcut.Modifiers, String)] = [(.control, "⌃"), (.option, "⌥"), (.shift, "⇧"), (.command, "⌘")]
        return symbols.filter { modifiers.contains($0.0) }.map(\.1).joined()
    }

    // The keyboard layout calls must run on the main thread.
    // See docs/research/input.md "Keyboard layout lookups are main-thread only".
    @MainActor
    private static func character(for keyCode: UInt32) -> String? {
        guard let source = TISCopyCurrentASCIICapableKeyboardLayoutInputSource()?.takeRetainedValue(),
              let property = TISGetInputSourceProperty(source, kTISPropertyUnicodeKeyLayoutData) else { return nil }
        let data = Unmanaged<CFData>.fromOpaque(property).takeUnretainedValue()
        guard let bytes = CFDataGetBytePtr(data) else { return nil }
        let layout = UnsafeRawPointer(bytes).assumingMemoryBound(to: UCKeyboardLayout.self)
        var deadKeys: UInt32 = 0
        var length = 0
        var characters = [UniChar](repeating: 0, count: 4)
        let status = UCKeyTranslate(
            layout, UInt16(keyCode), UInt16(kUCKeyActionDisplay), 0, UInt32(LMGetKbdType()),
            OptionBits(kUCKeyTranslateNoDeadKeysBit), &deadKeys, characters.count, &length, &characters
        )
        guard status == noErr else { return nil }
        let text = String(utf16CodeUnits: characters, count: length)
        guard text.count == 1, let first = text.first else { return nil }
        return first.isLetter || first.isNumber || first.isPunctuation || first.isSymbol ? text : nil
    }

    private static let namedKeys: [Int: String] = [
        kVK_LeftArrow: "←", kVK_RightArrow: "→", kVK_UpArrow: "↑", kVK_DownArrow: "↓",
        kVK_Return: "↩", kVK_ANSI_KeypadEnter: "⌅", kVK_Tab: "⇥", kVK_Space: "Space", kVK_Escape: "⎋",
        kVK_Delete: "⌫", kVK_ForwardDelete: "⌦", kVK_ANSI_KeypadClear: "⌧",
        kVK_Home: "↖", kVK_End: "↘", kVK_PageUp: "⇞", kVK_PageDown: "⇟",
        kVK_F1: "F1", kVK_F2: "F2", kVK_F3: "F3", kVK_F4: "F4", kVK_F5: "F5", kVK_F6: "F6",
        kVK_F7: "F7", kVK_F8: "F8", kVK_F9: "F9", kVK_F10: "F10", kVK_F11: "F11", kVK_F12: "F12",
        kVK_F13: "F13", kVK_F14: "F14", kVK_F15: "F15", kVK_F16: "F16",
        kVK_F17: "F17", kVK_F18: "F18", kVK_F19: "F19", kVK_F20: "F20"
    ]

    private static let keypadKeys: Set<Int> = [
        kVK_ANSI_Keypad0, kVK_ANSI_Keypad1, kVK_ANSI_Keypad2, kVK_ANSI_Keypad3, kVK_ANSI_Keypad4,
        kVK_ANSI_Keypad5, kVK_ANSI_Keypad6, kVK_ANSI_Keypad7, kVK_ANSI_Keypad8, kVK_ANSI_Keypad9,
        kVK_ANSI_KeypadDecimal, kVK_ANSI_KeypadMultiply, kVK_ANSI_KeypadPlus, kVK_ANSI_KeypadDivide,
        kVK_ANSI_KeypadMinus, kVK_ANSI_KeypadEquals
    ]
}
