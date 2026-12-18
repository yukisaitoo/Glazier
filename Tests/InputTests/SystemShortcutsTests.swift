import Carbon.HIToolbox
@testable import Input
import Settings
import Testing

@Suite struct SystemShortcutsTests {
    @Test func theFnFlagIsDropped() {
        // 0x21000 is how macOS reports Control Left Arrow ("Move left a space"): Control plus the Fn flag.
        let reported = SystemShortcuts.shortcut(keyCode: kVK_LeftArrow, modifiers: 0x21000)
        #expect(reported == Shortcut(keyCode: UInt32(kVK_LeftArrow), modifiers: [.control]))
    }

    @Test func theFourModifiersAreKept() {
        let all = cmdKey | optionKey | controlKey | shiftKey
        #expect(SystemShortcuts.shortcut(keyCode: kVK_ANSI_A, modifiers: all).modifiers == [.command, .option, .control, .shift])
    }
}
