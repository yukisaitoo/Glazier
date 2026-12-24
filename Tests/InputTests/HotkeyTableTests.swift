import Carbon.HIToolbox
@testable import Input
import Settings
import Testing

@Suite struct HotkeyTableTests {
    private func shortcut(_ modifiers: Shortcut.Modifiers, key: Int = kVK_ANSI_1) -> Shortcut {
        Shortcut(keyCode: UInt32(key), modifiers: modifiers)
    }

    @Test func aTableOfDistinctShortcutsHasNoProblems() {
        let spaces: Shortcut.Modifiers = [.control, .command]
        let table = HotkeyTable(["left": shortcut(spaces, key: kVK_LeftArrow), "right": shortcut(spaces, key: kVK_RightArrow)])
        #expect(table.problems().isEmpty)
        #expect(table.registrable == table.shortcuts)
    }

    @Test func hotkeysOnOneShortcutNameEachOther() {
        let same = shortcut([.control])
        let table = HotkeyTable(["a": same, "b": same, "c": same, "d": shortcut([.command])])
        #expect(table.problems() == ["a": [.sharedWith(["b", "c"])], "b": [.sharedWith(["a", "c"])], "c": [.sharedWith(["a", "b"])]])
        #expect(table.registrable == ["d": shortcut([.command])])
    }

    @Test func aShortcutNeedsCommandOrControl() {
        let table = HotkeyTable([
            "option": shortcut([.option]), "optionShift": shortcut([.option, .shift]), "bare": shortcut([]),
            "optionControl": shortcut([.option, .control]), "command": shortcut([.command])
        ])
        let refused: [HotkeyTable.Problem] = [.needsCommandOrControl]
        #expect(table.problems() == ["option": refused, "optionShift": refused, "bare": refused])
        #expect(Set(table.registrable.keys) == ["optionControl", "command"])
    }

    @Test(arguments: [kVK_F5, kVK_F13, kVK_F20])
    func aFunctionKeyNeedsNoModifier(key: Int) {
        #expect(HotkeyTable(["key": shortcut([], key: key)]).problems().isEmpty)
    }

    @Test func aSystemShortcutIsReportedButStillRegistered() {
        let taken = shortcut([.control], key: kVK_LeftArrow)
        let table = HotkeyTable(["left": taken, "other": shortcut([.command])])
        #expect(table.problems(systemShortcuts: [taken]) == ["left": [.usedBySystem]])
        #expect(table.registrable == table.shortcuts)
    }

    @Test func oneHotkeyCanHaveSeveralProblems() {
        let same = shortcut([.option])
        let problems = HotkeyTable(["a": same, "b": same]).problems(systemShortcuts: [same])
        #expect(problems["a"] == [.sharedWith(["b"]), .needsCommandOrControl, .usedBySystem])
    }

    @Test func aFixedHotkeyIsRegisteredAndNothingIsReportedAgainstIt() {
        let tab = shortcut([.command], key: kVK_Tab)
        let table = HotkeyTable(["a": shortcut([.control])], fixed: ["switcher": tab])
        #expect(table.problems(systemShortcuts: [tab]).isEmpty)
        #expect(table.registrable == ["a": shortcut([.control]), "switcher": tab])
    }

    /// An app that gets Command Tab itself is in front. It must not set off a snap the user once put on those keys.
    @Test func aFixedHotkeyThatIsNotRegisteredNowKeepsItsKeys() {
        let tab = shortcut([.command], key: kVK_Tab)
        let all = HotkeyTable(["a": tab, "b": shortcut([.control])], fixed: ["switcher": tab])
        var left = all
        left.registersFixed = false
        #expect(left.registrable == ["b": shortcut([.control])])
        #expect(left.problems() == ["a": [.reservedFor("switcher")]])
        #expect(left.changes(from: all) == HotkeyTable.Changes(removed: ["switcher"]))
    }

    @Test func aShortcutTheUserGivesAnotherHotkeyMustNotBeAFixedOne() {
        let tab = shortcut([.command], key: kVK_Tab)
        let table = HotkeyTable(["a": tab, "b": shortcut([.control])], fixed: ["switcher": tab])
        #expect(table.problems() == ["a": [.reservedFor("switcher")]])
        #expect(table.registrable == ["b": shortcut([.control]), "switcher": tab])
    }

    @Test func aFixedHotkeyThatComesOrGoesIsAChange() {
        let tab = shortcut([.command], key: kVK_Tab)
        let without = HotkeyTable(["a": shortcut([.control])]), with = HotkeyTable(["a": shortcut([.control])], fixed: ["switcher": tab])
        #expect(with.changes(from: without) == HotkeyTable.Changes(removed: [], added: ["switcher": tab]))
        #expect(without.changes(from: with) == HotkeyTable.Changes(removed: ["switcher"], added: [:]))
    }

    @Test func changesListOnlyWhatDiffers() {
        let old = HotkeyTable(["kept": shortcut([.command]), "moved": shortcut([.control]), "gone": shortcut([.control, .shift])])
        let new = HotkeyTable(["kept": shortcut([.command]), "moved": shortcut([.control, .option]), "new": shortcut([.command, .shift])])
        let changes = new.changes(from: old)
        #expect(changes.removed == ["moved", "gone"])
        #expect(changes.added == ["moved": shortcut([.control, .option]), "new": shortcut([.command, .shift])])
        #expect(new.changes(from: new) == HotkeyTable.Changes())
    }

    @Test func aHotkeyThatGainsAProblemIsRemoved() {
        let old = HotkeyTable(["a": shortcut([.command])])
        let new = HotkeyTable(["a": shortcut([.command]), "b": shortcut([.command])])
        #expect(new.changes(from: old) == HotkeyTable.Changes(removed: ["a"], added: [:]))
        #expect(old.changes(from: new) == HotkeyTable.Changes(removed: [], added: ["a": shortcut([.command])]))
    }
}
