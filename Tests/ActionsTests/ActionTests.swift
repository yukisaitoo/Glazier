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

    @Test func theSpaceActionsAreOnControlCommandArrows() {
        #expect(Action.previousSpace.shortcutKey.defaultValue == Shortcut(keyCode: 123, modifiers: [.control, .command]))
        #expect(Action.nextSpace.shortcutKey.defaultValue == Shortcut(keyCode: 124, modifiers: [.control, .command]))
        #expect(Action.previousSpace.feature == .spaces)
        #expect(Action.openSettings.feature == nil)
    }

    @Test func theTestActionIsOnControlOptionCommandG() {
        #expect(Action.test.shortcutKey.defaultValue == Shortcut(keyCode: 5, modifiers: [.control, .option, .command]))
    }
}
