import Carbon.HIToolbox
import Foundation
import Settings
import Testing

@Suite struct ShortcutTests {
    @Test func modifierValuesAreCarbonMasks() {
        #expect(Shortcut.Modifiers.command.rawValue == UInt32(cmdKey))
        #expect(Shortcut.Modifiers.shift.rawValue == UInt32(shiftKey))
        #expect(Shortcut.Modifiers.option.rawValue == UInt32(optionKey))
        #expect(Shortcut.Modifiers.control.rawValue == UInt32(controlKey))
    }

    @Test func survivesEncodingAndDecoding() throws {
        let shortcut = Shortcut(keyCode: UInt32(kVK_LeftArrow), modifiers: [.control, .command])
        let decoded = try JSONDecoder().decode(Shortcut.self, from: JSONEncoder().encode(shortcut))
        #expect(decoded == shortcut)
    }

    @Test func modifierOrderDoesNotMatter() {
        #expect(Shortcut(keyCode: 0, modifiers: [.control, .command]) == Shortcut(keyCode: 0, modifiers: [.command, .control]))
    }
}
