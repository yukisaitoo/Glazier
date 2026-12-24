import Carbon.HIToolbox
@testable import Input
import Settings
import Testing

@MainActor
@Suite struct ShortcutLabelTests {
    @Test func modifiersAreWrittenInApplesOrder() {
        #expect(ShortcutLabel.symbols(for: [.command, .shift, .option, .control]) == "⌃⌥⇧⌘")
        #expect(ShortcutLabel.symbols(for: []).isEmpty)
    }

    @Test func aNamedKeyIsWrittenWithItsSymbol() {
        let shortcut = Shortcut(keyCode: UInt32(kVK_LeftArrow), modifiers: [.control, .option, .command])
        #expect(ShortcutLabel.text(for: shortcut) == "⌃⌥⌘←")
        #expect(ShortcutLabel.text(for: Shortcut(keyCode: UInt32(kVK_F13), modifiers: [])) == "F13")
        #expect(ShortcutLabel.text(for: Shortcut(keyCode: UInt32(kVK_Escape), modifiers: [])) == "⎋")
    }

    @Test func aKeypadKeyHasAKeycapMarkThatTheMainRowsHaveNot() {
        #expect(ShortcutLabel.keyName(UInt32(kVK_ANSI_Keypad1)) == "1\u{20E3}")
        #expect(ShortcutLabel.keyName(UInt32(kVK_ANSI_1))?.contains("\u{20E3}") == false)
    }

    @Test func aKeyIsWrittenWithTheOneCharacterItHas() {
        #expect(ShortcutLabel.keycap("a") == "A" && ShortcutLabel.keycap("ü") == "Ü" && ShortcutLabel.keycap("1") == "1")
        #expect(ShortcutLabel.keycap("ß") == "ß")
    }

    @Test func aKeyWithNoNameIsWrittenByItsNumber() {
        #expect(ShortcutLabel.text(for: Shortcut(keyCode: 0xFFFF, modifiers: [.command])) == "⌘Key 65535")
    }
}
