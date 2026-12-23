import Carbon.HIToolbox
import Input
import Settings
@testable import SettingsUI
import Testing

@Suite struct ShortcutRecordingPolicyTests {
    private func outcome(_ key: Int, _ modifiers: Shortcut.Modifiers = [], keyHasName: Bool = true) -> ShortcutRecordingPolicy.Outcome {
        ShortcutRecordingPolicy.outcome(of: Shortcut(keyCode: UInt32(key), modifiers: modifiers), keyHasName: keyHasName)
    }

    @Test func escapeAloneCancels() {
        #expect(outcome(kVK_Escape) == .cancel)
        #expect(outcome(kVK_Escape, .command) == .save)
    }

    @Test func eitherDeleteKeyAloneClears() {
        #expect(outcome(kVK_Delete) == .clear)
        #expect(outcome(kVK_ForwardDelete) == .clear)
        #expect(outcome(kVK_Delete, .command) == .save)
    }

    @Test func aShortcutWithCommandOrControlIsSaved() {
        #expect(outcome(kVK_LeftArrow, [.control, .option]) == .save)
        #expect(outcome(kVK_ANSI_K, .command) == .save)
    }

    @Test func aLetterWithoutCommandOrControlIsTurnedDown() {
        let advice = ShortcutRecordingPolicy.Outcome.reject("Include Command or Control in the shortcut.")
        #expect(outcome(kVK_ANSI_K) == advice)
        #expect(outcome(kVK_ANSI_K, .shift) == advice)
    }

    @Test func aKeyThatCannotBeShownIsTurnedDownWhateverIsHeld() {
        #expect(outcome(200, .command, keyHasName: false) == .reject(ShortcutAdvice.cannotBeUsed))
    }
}
