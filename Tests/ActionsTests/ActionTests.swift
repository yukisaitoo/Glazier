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

    @Test func theSnappingActionsAreOnControlOptionWithTheArrowsAndReturn() {
        let keys: [Action: UInt32] = [.leftHalf: 123, .rightHalf: 124, .bottomHalf: 125, .topHalf: 126, .fillScreen: 36]
        for (action, key) in keys {
            #expect(action.shortcutKey.defaultValue == Shortcut(keyCode: key, modifiers: [.control, .option]))
            #expect(action.feature == .snapping)
        }
    }

    @Test func anActionOfAFeatureThatIsOffHasNoHotkey() {
        let none = Action.available(with: [])
        #expect(none.contains(.openSettings))
        #expect(!none.contains(.nextSpace) && !none.contains(.leftHalf))
        let snappingOnly = Action.available(with: [.snapping])
        #expect(snappingOnly.contains(.fillScreen) && !snappingOnly.contains(.previousSpace))
        #expect(!Action.available(with: [.spaces, .snapping]).contains(.showSwitcher))
        #expect(Action.available(with: [.spaces, .snapping, .switcher]) == Action.allCases)
    }

    @Test func aFeaturesShortcutsGoUnderTheNameOfItsPage() {
        #expect(Action.Feature.spaces.title == "Spaces")
        #expect(Action.Feature.snapping.title == "Window Snapping")
        #expect(Action.Feature.switcher.title == "Window Switcher")
    }

    @Test func theSwitcherIsOnCommandTabAndThatCannotBeChanged() {
        #expect(Action.showSwitcher.fixedShortcut == Shortcut(keyCode: 48, modifiers: [.command]))
        #expect(Action.showSwitcher.shortcutKey.defaultValue == nil)
        #expect(Action.showSwitcher.feature == .switcher)
        #expect(Action.allCases.filter { $0.fixedShortcut != nil } == [.showSwitcher])
    }

    @Test func theTestActionIsOnControlOptionCommandG() {
        #expect(Action.test.shortcutKey.defaultValue == Shortcut(keyCode: 5, modifiers: [.control, .option, .command]))
    }
}
