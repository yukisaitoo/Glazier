import Carbon.HIToolbox
import Settings
import Testing

@Suite struct ShortcutTests {
    @Test func modifierValuesAreCarbonMasks() {
        #expect(Shortcut.Modifiers.command.rawValue == UInt32(cmdKey))
        #expect(Shortcut.Modifiers.shift.rawValue == UInt32(shiftKey))
        #expect(Shortcut.Modifiers.option.rawValue == UInt32(optionKey))
        #expect(Shortcut.Modifiers.control.rawValue == UInt32(controlKey))
    }
}
