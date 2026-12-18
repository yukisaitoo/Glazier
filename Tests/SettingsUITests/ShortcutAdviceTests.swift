import Input
import SettingsUI
import Testing

@Suite struct ShortcutAdviceTests {
    private let titles = ["left": "Previous Space", "right": "Next Space"]

    @Test func aShortcutWithNoProblemGetsNoAdvice() {
        #expect(ShortcutAdvice.text(problems: [], failure: nil, titles: titles) == nil)
    }

    @Test func aSharedShortcutNamesTheOtherActionsByTitle() {
        let one = ShortcutAdvice.text(problems: [.sharedWith(["left"])], failure: nil, titles: titles)
        #expect(one == "“Previous Space” uses this shortcut too. Change one of them.")
        let two = ShortcutAdvice.text(problems: [.sharedWith(["left", "right"])], failure: nil, titles: titles)
        #expect(two == "“Previous Space” and “Next Space” use this shortcut too. Change one of them.")
    }

    @Test func aRefusalByMacOSIsReportedBeforeASystemShortcut() {
        let advice = ShortcutAdvice.text(problems: [.usedBySystem], failure: .claimedByAnotherApp, titles: titles)
        #expect(advice?.hasPrefix("Another app has claimed this shortcut.") == true)
        let refused = ShortcutAdvice.text(problems: [], failure: .refused(-50), titles: titles)
        #expect(refused == "macOS refused this shortcut (error -50). Choose another.")
    }

    @Test func aSystemShortcutSaysWhereToTurnItOff() {
        let advice = ShortcutAdvice.text(problems: [.usedBySystem], failure: nil, titles: titles)
        #expect(advice?.contains("System Settings, under Keyboard, Keyboard Shortcuts") == true)
    }

    @Test func aProblemInTheTableIsReportedBeforeARefusal() {
        let advice = ShortcutAdvice.text(problems: [.needsCommandOrControl], failure: .refused(-50), titles: titles)
        #expect(advice?.hasPrefix("A shortcut needs Command or Control") == true)
    }
}
