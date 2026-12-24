import Actions
import Carbon.HIToolbox
import Foundation
import Input
import Settings
import Testing

@Suite struct ActionTests {
    /// Under any other name a shortcut the user has chosen is lost.
    @Test func theNamesShortcutsAreStoredUnderDoNotChange() {
        #expect(Action.changeable.map(\.shortcutKey.name) == [
            "shortcuts.previousSpace", "shortcuts.nextSpace", "shortcuts.leftHalf", "shortcuts.rightHalf", "shortcuts.topHalf",
            "shortcuts.bottomHalf", "shortcuts.fillScreen"
        ])
    }

    @Test func theDefaultShortcutsHaveNoProblems() {
        let defaults = Action.allCases.compactMap { action in action.shortcutKey.defaultValue.map { (action.rawValue, $0) } }
        #expect(HotkeyTable(Dictionary(uniqueKeysWithValues: defaults)).problems().isEmpty)
    }

    @Test func theSpaceActionsAreOnControlCommandArrows() {
        #expect(Action.previousSpace.shortcutKey.defaultValue == Shortcut(keyCode: UInt32(kVK_LeftArrow), modifiers: [.control, .command]))
        #expect(Action.nextSpace.shortcutKey.defaultValue == Shortcut(keyCode: UInt32(kVK_RightArrow), modifiers: [.control, .command]))
        #expect(Action.previousSpace.feature == .spaces)
        #expect(Action.openSettings.feature == nil)
    }

    @Test func theSnappingActionsAreOnControlOptionWithTheArrowsAndReturn() {
        let keys: [Action: Int] = [
            .leftHalf: kVK_LeftArrow, .rightHalf: kVK_RightArrow, .bottomHalf: kVK_DownArrow, .topHalf: kVK_UpArrow, .fillScreen: kVK_Return
        ]
        for (action, key) in keys {
            #expect(action.shortcutKey.defaultValue == Shortcut(keyCode: UInt32(key), modifiers: [.control, .option]))
            #expect(action.feature == .snapping)
        }
    }

    @Test func anActionOfAFeatureThatIsOffHasNoHotkey() {
        let none = Action.available(with: [])
        #expect(none.isEmpty)
        let snappingOnly = Action.available(with: [.snapping])
        #expect(snappingOnly.contains(.fillScreen) && !snappingOnly.contains(.previousSpace))
        #expect(!Action.available(with: [.spaces, .snapping]).contains(.showSwitcher))
        #expect(Action.available(with: [.spaces, .snapping, .switcher]) == Action.allCases.filter { $0 != .openSettings })
    }

    @Test func theSwitcherIsOnCommandTabAndThatCannotBeChanged() {
        #expect(Action.showSwitcher.fixedShortcut == Shortcut(keyCode: UInt32(kVK_Tab), modifiers: [.command]))
        #expect(Action.showSwitcher.shortcutKey.defaultValue == nil)
        #expect(Action.showSwitcher.feature == .switcher)
        #expect(Action.showSwitcherBackward.fixedShortcut == Shortcut(keyCode: UInt32(kVK_Tab), modifiers: [.command, .shift]))
        #expect(Action.showSwitcherBackward.feature == .switcher)
        #expect(Action.allCases.filter { $0.fixedShortcut != nil } == [.showSwitcher, .showSwitcherBackward])
    }
}
