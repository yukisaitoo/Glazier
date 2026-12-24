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

    /// Fill, Center and Return to Previous Size. The user's own Control F has nothing to do with them.
    @Test func aShortcutWithTheGlobeKeyIsNotTheOneWithoutIt() {
        for key in [kVK_ANSI_F, kVK_ANSI_C, kVK_ANSI_R] {
            #expect(SystemShortcuts.shortcut(keyCode: key, modifiers: 0x21000) == nil)
            #expect(SystemShortcuts.shortcut(keyCode: key, modifiers: 0x1000) != nil)
        }
    }

    @Test func theFourModifiersAreKept() {
        let all = cmdKey | optionKey | controlKey | shiftKey
        #expect(SystemShortcuts.shortcut(keyCode: kVK_ANSI_A, modifiers: all)?.modifiers == [.command, .option, .control, .shift])
    }
}
