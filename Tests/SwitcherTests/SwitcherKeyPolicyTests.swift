import Carbon.HIToolbox
import Settings
@testable import Switcher
import Testing

@Suite struct SwitcherKeyPolicyTests {
    private typealias Effect = SwitcherKeyPolicy.Effect

    private let tab = UInt32(kVK_Tab), escape = UInt32(kVK_Escape), enter = UInt32(kVK_Return), left = UInt32(kVK_LeftArrow)
    private let right = UInt32(kVK_RightArrow), down = UInt32(kVK_DownArrow), upArrow = UInt32(kVK_UpArrow)
    private let keyW = UInt32(kVK_ANSI_W), keyM = UInt32(kVK_ANSI_M), keyF = UInt32(kVK_ANSI_F), keyQ = UInt32(kVK_ANSI_Q)
    private let numberPadEnter = UInt32(kVK_ANSI_KeypadEnter)

    /// Runs the events through one policy, with Command read as down unless said otherwise.
    private func run(staysOpen: Bool, _ events: [(SwitcherKeyPolicy.Event, commandIsDown: Bool)]) -> [Effect] {
        var policy = SwitcherKeyPolicy(staysOpenOnRelease: staysOpen)
        return events.flatMap { policy.handle($0.0, commandIsDown: $0.commandIsDown) }
    }

    @Test func commandTabOpensAndEachFurtherTabMovesOn() {
        let effects = run(staysOpen: true, [(.triggerPressed, true), (.triggerReleased, true), (.triggerPressed, true)])
        #expect(effects == [.open, .move(.next, isRepeat: false)])
    }

    @Test func lettingGoOfCommandPicksWhenThePanelDoesNotStay() {
        let effects = run(staysOpen: false, [(.triggerPressed, true), (.triggerReleased, true), (.commandChanged(isDown: false), false)])
        #expect(effects == [.open, .pick(.commandReleased)])
    }

    @Test func lettingGoOfCommandLeavesAPanelThatStays() {
        let events: [(SwitcherKeyPolicy.Event, commandIsDown: Bool)] = [
            (.triggerPressed, true), (.triggerReleased, true), (.commandChanged(isDown: false), false), (.key(code: tab), false),
            (.key(code: enter), false)
        ]
        #expect(run(staysOpen: true, events) == [.open, .move(.next, isRepeat: false), .pick(.key)])
    }

    @Test func aPanelThatStaysTakesCommandTabAgainAsAMove() {
        let events: [(SwitcherKeyPolicy.Event, commandIsDown: Bool)] = [
            (.triggerPressed, true), (.commandChanged(isDown: false), false), (.commandChanged(isDown: true), true), (.triggerPressed, true)
        ]
        #expect(run(staysOpen: true, events) == [.open, .move(.next, isRepeat: false)])
    }

    @Test func aCommandReleaseThatNeverCameIsMadeUpForWhenTabComesUp() {
        #expect(run(staysOpen: false, [(.triggerPressed, true), (.triggerReleased, false)]) == [.open, .pick(.lostRelease)])
    }

    @Test func whileCommandReadsAsHeldNothingIsMadeUp() {
        #expect(run(staysOpen: false, [(.triggerPressed, true), (.triggerReleased, true)]) == [.open])
    }

    @Test func aPanelLeftOpenByALostReleaseIsSettledBeforeTheNextKeyMovesIt() {
        var policy = SwitcherKeyPolicy(staysOpenOnRelease: false)
        #expect(policy.handle(.triggerPressed, commandIsDown: true) == [.open])
        // Command came up unreported, and the next thing to arrive is a Tab with nothing held.
        #expect(policy.handle(.key(code: tab), commandIsDown: false) == [.pick(.lostRelease)])
        #expect(!policy.isOpen)
    }

    @Test func aHotkeyThatArrivesAfterCommandCameUpOpensAndPicksAtOnce() {
        #expect(run(staysOpen: false, [(.triggerPressed, false)]) == [.open, .pick(.lostRelease)])
    }

    @Test func aReleaseReportedIsNotPickedASecondTime() {
        let events: [(SwitcherKeyPolicy.Event, commandIsDown: Bool)] = [
            (.triggerPressed, true), (.commandChanged(isDown: false), false), (.triggerReleased, false)
        ]
        #expect(run(staysOpen: false, events) == [.open, .pick(.commandReleased)])
    }

    @Test func escapeClosesWithoutPicking() {
        var policy = SwitcherKeyPolicy(staysOpenOnRelease: true)
        _ = policy.handle(.triggerPressed, commandIsDown: true)
        #expect(policy.handle(.key(code: escape, modifiers: [.command]), commandIsDown: true) == [.close])
        #expect(!policy.isOpen)
        #expect(policy.handle(.key(code: escape), commandIsDown: false).isEmpty)
    }

    @Test func theKeysWorkWithCommandHeldAndWithNothingHeld() {
        for modifiers: Shortcut.Modifiers in [[], [.command]] {
            var policy = SwitcherKeyPolicy(staysOpenOnRelease: true)
            _ = policy.handle(.triggerPressed, commandIsDown: true)
            #expect(policy.handle(.key(code: keyW, modifiers: modifiers), commandIsDown: true) == [.closeWindow])
            #expect(policy.handle(.key(code: keyM, modifiers: modifiers), commandIsDown: true) == [.toggleMinimized])
            #expect(policy.handle(.key(code: keyF, modifiers: modifiers), commandIsDown: true) == [.toggleFullScreen])
            #expect(policy.handle(.key(code: left, modifiers: modifiers), commandIsDown: true) == [.move(.previous, isRepeat: false)])
            #expect(policy.handle(.key(code: right, modifiers: modifiers), commandIsDown: true) == [.move(.next, isRepeat: false)])
            #expect(policy.handle(.key(code: down, modifiers: modifiers), commandIsDown: true) == [.move(.rowBelow, isRepeat: false)])
            #expect(policy.handle(.key(code: upArrow, modifiers: modifiers), commandIsDown: true) == [.move(.rowAbove, isRepeat: false)])
            #expect(policy.isOpen)
        }
    }

    @Test func aKeyWithAnotherModifierIsNotOneOfTheSwitchersKeys() {
        var policy = SwitcherKeyPolicy(staysOpenOnRelease: true)
        _ = policy.handle(.triggerPressed, commandIsDown: true)
        for modifiers: Shortcut.Modifiers in [[.shift], [.option], [.control], [.command, .shift]] {
            #expect(policy.handle(.key(code: keyW, modifiers: modifiers), commandIsDown: true).isEmpty)
        }
        // Shift Tab is a key of its own: see `shiftTabGoesBackWithCommandHeldAndWithNothingHeld`.
        for modifiers: Shortcut.Modifiers in [[.option], [.control], [.shift, .option]] {
            #expect(policy.handle(.key(code: tab, modifiers: modifiers), commandIsDown: true).isEmpty)
        }
    }

    @Test func aKeyTheSwitcherHasNoUseForDoesNothing() {
        var policy = SwitcherKeyPolicy(staysOpenOnRelease: true)
        _ = policy.handle(.triggerPressed, commandIsDown: true)
        #expect(policy.handle(.key(code: UInt32(kVK_ANSI_H)), commandIsDown: true).isEmpty)
        #expect(policy.handle(.key(code: UInt32(kVK_Space)), commandIsDown: true).isEmpty)
    }

    @Test func noKeyDoesAnythingWhileThePanelIsDown() {
        var policy = SwitcherKeyPolicy(staysOpenOnRelease: true)
        for code in [tab, escape, enter, left, keyW, keyQ] { #expect(policy.handle(.key(code: code), commandIsDown: false).isEmpty) }
    }

    @Test func aHeldKeyRepeatsOnlyWhereItMoves() {
        var policy = SwitcherKeyPolicy(staysOpenOnRelease: true)
        _ = policy.handle(.triggerPressed, commandIsDown: true)
        #expect(policy.handle(.key(code: tab, isRepeat: true), commandIsDown: false) == [.move(.next, isRepeat: true)])
        #expect(policy.handle(.key(code: left, isRepeat: true), commandIsDown: false) == [.move(.previous, isRepeat: true)])
        for code in [keyW, keyM, keyF, escape, enter] {
            #expect(policy.handle(.key(code: code, isRepeat: true), commandIsDown: false).isEmpty)
        }
        #expect(policy.isOpen)
    }

    @Test func onlyOptionQForceQuitsAndQAsksHoweverOftenItIsPressed() {
        var policy = SwitcherKeyPolicy(staysOpenOnRelease: true)
        _ = policy.handle(.triggerPressed, commandIsDown: true)
        for _ in 0..<3 { #expect(policy.handle(.key(code: keyQ), commandIsDown: false) == [.quitApp]) }
        #expect(policy.handle(.key(code: keyQ, modifiers: [.command]), commandIsDown: true) == [.quitApp])
        #expect(policy.handle(.key(code: keyQ, modifiers: [.option]), commandIsDown: false) == [.forceQuitApp])
        #expect(policy.handle(.key(code: keyQ, modifiers: [.option, .command]), commandIsDown: true) == [.forceQuitApp])
        #expect(policy.handle(.key(code: keyQ, modifiers: [.option, .shift]), commandIsDown: false).isEmpty)
        #expect(policy.isOpen)
    }

    @Test func aHeldQQuitsNothingMore() {
        var policy = SwitcherKeyPolicy(staysOpenOnRelease: true)
        _ = policy.handle(.triggerPressed, commandIsDown: true)
        #expect(policy.handle(.key(code: keyQ, isRepeat: true), commandIsDown: false).isEmpty)
        #expect(policy.handle(.key(code: keyQ, modifiers: [.option], isRepeat: true), commandIsDown: false).isEmpty)
    }

    @Test func theListOfKeysNamesEveryKeyTheSwitcherAnswersTo() {
        let listed = SwitcherKeyPolicy.listedKeys
        let expected: [[Effect]] = [
            [.move(.next, isRepeat: false), .move(.next, isRepeat: false)],
            [.move(.previous, isRepeat: false), .move(.previous, isRepeat: false)],
            [.move(.rowAbove, isRepeat: false), .move(.rowBelow, isRepeat: false)], [.pick(.key)], [.close], [.closeWindow],
            [.toggleMinimized], [.toggleFullScreen], [.quitApp], [.forceQuitApp]
        ]
        func press(_ key: Shortcut) -> [Effect] {
            Array(run(staysOpen: true, [(.triggerPressed, true), (.key(code: key.keyCode, modifiers: key.modifiers), true)]).dropFirst())
        }
        #expect(listed.map { $0.keys.flatMap(press) } == expected)
        // Enter on the number pad is the one key that works and is not listed.
        let answered = (UInt32(0)..<128).filter { !press(Shortcut(keyCode: $0, modifiers: [])).isEmpty }
        let plainKeys = listed.flatMap(\.keys).filter { $0.modifiers.isEmpty }.map(\.keyCode)
        #expect(Set(answered) == Set(plainKeys + [numberPadEnter]))
    }

    @Test func commandShiftTabOpensAndThenGoesBack() {
        #expect(run(staysOpen: false, [(.backTriggerPressed, true)]) == [.open])
        let effects = run(staysOpen: false, [(.triggerPressed, true), (.triggerPressed, true), (.backTriggerPressed, true)])
        #expect(effects == [.open, .move(.next, isRepeat: false), .move(.previous, isRepeat: false)])
    }

    @Test func shiftTabGoesBackWithCommandHeldAndWithNothingHeld() {
        let held = run(staysOpen: true, [(.triggerPressed, true), (.key(code: tab, modifiers: [.command, .shift]), true)])
        let letGo = run(staysOpen: true, [(.triggerPressed, true), (.key(code: tab, modifiers: [.shift]), false)])
        #expect(held == [.open, .move(.previous, isRepeat: false)])
        #expect(letGo == [.open, .move(.previous, isRepeat: false)])
    }

    @Test func enterOnTheNumberPadPicksToo() {
        var policy = SwitcherKeyPolicy(staysOpenOnRelease: true)
        _ = policy.handle(.triggerPressed, commandIsDown: true)
        #expect(policy.handle(.key(code: numberPadEnter), commandIsDown: false) == [.pick(.key)])
    }

    @Test func aPanelClosedByAClickOpensAgainOnTheNextCommandTab() {
        var policy = SwitcherKeyPolicy(staysOpenOnRelease: true)
        _ = policy.handle(.triggerPressed, commandIsDown: true)
        policy.closed()
        #expect(policy.handle(.triggerPressed, commandIsDown: true) == [.open])
    }

    @Test func commandGoingDownDoesNothing() {
        var policy = SwitcherKeyPolicy(staysOpenOnRelease: false)
        #expect(policy.handle(.commandChanged(isDown: true), commandIsDown: true).isEmpty)
        #expect(policy.handle(.commandChanged(isDown: false), commandIsDown: false).isEmpty)
    }

    /// A letter typed after a lost release arrives here on its way to nowhere, and the log is kept.
    @Test func theLogSaysThatAKeyWasPressedAndNotWhich() {
        #expect(SwitcherKeyPolicy.Event.key(code: keyW, modifiers: [.command]).logName == "key")
        #expect(SwitcherKeyPolicy.Event.triggerPressed.logName == "triggerPressed")
    }
}
