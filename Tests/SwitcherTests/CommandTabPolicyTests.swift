import Switcher
import Testing

@Suite struct CommandTabPolicyTests {
    private func effect(
        running: Bool = true, hotkeysOn: Bool = true, refused: Bool = false, leftToFront: Bool = false, givenUp: Bool = false
    ) -> CommandTabPolicy.Effect {
        CommandTabPolicy.effect(CommandTabPolicy.Facts(
            isSwitcherRunning: running, hotkeysAreOn: hotkeysOn, hotkeyWasRefused: refused, frontAppGetsCommandTab: leftToFront,
            isGivenUp: givenUp))
    }

    @Test func itIsTheSwitchersWhileItsHotkeyAnswers() {
        #expect(effect() == .take)
        // The app that had the keys has let go of them.
        #expect(effect(givenUp: true) == .take)
    }

    @Test func withoutASwitcherItIsMacOSs() {
        #expect(effect(running: false) == .giveBack)
        #expect(effect(running: false, hotkeysOn: false) == .giveBack)
    }

    @Test func aHotkeyAnotherAppHasTakenGivesItBackToMacOS() {
        #expect(effect(refused: true) == .giveUp)
        #expect(effect(refused: true, givenUp: true) == .giveUp)
    }

    /// A new copy of the app has been given Command Tab, or a shortcut is being recorded.
    @Test func whileTheHotkeysAreOffNothingChanges() {
        #expect(effect(hotkeysOn: false) == .nothing)
        #expect(effect(hotkeysOn: false, refused: true) == .nothing)
    }

    /// macOS's stays off, or the keys would open its switcher and not reach the app.
    @Test func anAppThatGetsCommandTabItselfKeepsMacOSsOff() {
        #expect(effect(leftToFront: true) == .take)
        #expect(effect(leftToFront: true, givenUp: true) == .nothing)
    }
}
