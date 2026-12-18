import Actions
import Foundation
import Input
import Settings
import Testing

@Suite struct ActionTests {
    @Test func eachShortcutIsStoredUnderItsActionsName() {
        for action in Action.allCases {
            #expect(action.shortcutKey.name == "shortcuts.\(action.rawValue)")
        }
    }

    @Test func theDefaultShortcutsHaveNoProblems() {
        let defaults = Action.allCases.compactMap { action in action.shortcutKey.defaultValue.map { (action.rawValue, $0) } }
        #expect(HotkeyTable(Dictionary(uniqueKeysWithValues: defaults)).problems().isEmpty)
    }

    @Test func theTestActionIsOnControlOptionCommandG() {
        #expect(Action.test.shortcutKey.defaultValue == Shortcut(keyCode: 5, modifiers: [.control, .option, .command]))
    }
}
