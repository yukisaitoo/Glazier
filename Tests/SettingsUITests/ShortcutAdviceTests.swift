import Input
@testable import SettingsUI
import Testing

@Suite struct ShortcutAdviceTests {
    private let titles = ["left": "Move left a Space", "right": "Move right a Space"]

    @Test func aShortcutWithNoProblemGetsNoAdvice() {
        #expect(ShortcutAdvice.text(problems: [], failure: nil, titles: titles) == nil)
    }

    @Test func aSharedShortcutNamesTheOtherActionsByTitle() {
        let one = ShortcutAdvice.text(problems: [.sharedWith(["left"])], failure: nil, titles: titles)
        #expect(one == "“Move left a Space” uses this shortcut too. Change one of them.")
        let two = ShortcutAdvice.text(problems: [.sharedWith(["left", "right"])], failure: nil, titles: titles)
        #expect(two == "“Move left a Space” and “Move right a Space” use this shortcut too. Change one of them.")
    }

    @Test func aRefusalByMacOSIsReportedBeforeASystemShortcut() {
        let advice = ShortcutAdvice.text(problems: [.usedBySystem], failure: .claimedByAnotherApp, titles: titles)
        #expect(advice?.hasPrefix("Another app uses this shortcut.") == true)
        let refused = ShortcutAdvice.text(problems: [], failure: .refused(-50), titles: titles)
        #expect(refused == "This shortcut can’t be used. Choose another.")
    }

    @Test func aSystemShortcutSaysWhereToTurnItOff() {
        let advice = ShortcutAdvice.text(problems: [.usedBySystem], failure: nil, titles: titles)
        #expect(advice?.contains("System Settings > Keyboard > Keyboard Shortcuts") == true)
    }

    @Test func aProblemInTheTableIsReportedBeforeARefusal() {
        let advice = ShortcutAdvice.text(problems: [.needsCommandOrControl], failure: .refused(-50), titles: titles)
        #expect(advice?.hasPrefix("Include Command or Control") == true)
    }

    @Test func aTypedKeyWithNoNameIsTurnedDownWhateverIsHeldWithIt() {
        #expect(ShortcutAdvice.rejection(keyHasName: false, problems: []) == "This shortcut can’t be used. Choose another.")
        #expect(ShortcutAdvice.rejection(keyHasName: false, problems: [.needsCommandOrControl]) == ShortcutAdvice.cannotBeUsed)
        #expect(ShortcutAdvice.rejection(keyHasName: true, problems: [.needsCommandOrControl])?.hasPrefix("Include Command") == true)
        #expect(ShortcutAdvice.rejection(keyHasName: true, problems: []) == nil)
    }

    @Test func rowsGetTheirAdviceAndNameEachOtherByTitle() {
        let rows = [
            SettingsModel.ShortcutRow(id: "left", title: "Move left a Space", page: .spaces, shortcut: nil),
            SettingsModel.ShortcutRow(id: "right", title: "Move right a Space", page: .spaces, shortcut: nil),
            SettingsModel.ShortcutRow(id: "fill", title: "Fill the screen", page: .windowSnapping, shortcut: nil)
        ]
        let problems: [String: [HotkeyTable.Problem]] = ["left": [.sharedWith(["right"])]]
        let advised = ShortcutAdvice.adding(to: rows, problems: problems, failures: ["right": .claimedByAnotherApp])
        #expect(advised.map(\.advice) == [
            "“Move right a Space” uses this shortcut too. Change one of them.",
            "Another app uses this shortcut. Choose another, or change it in that app.",
            nil
        ])
        #expect(advised.map(\.page) == [.spaces, .spaces, .windowSnapping])
    }
}
