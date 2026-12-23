import Carbon.HIToolbox
import Input
import Settings

/// What a key typed while a shortcut is being recorded does.
enum ShortcutRecordingPolicy {
    enum Outcome: Equatable {
        /// Recording ends and the shortcut stays as it was.
        case cancel
        /// Recording ends with no shortcut.
        case clear
        /// Recording goes on, and the user is told this.
        case reject(String)
        /// Recording ends with what was typed.
        case save
    }

    /// `keyHasName` is whether the key can be shown: see `ShortcutLabel.keyName`.
    static func outcome(of typed: Shortcut, keyHasName: Bool) -> Outcome {
        if typed.modifiers.isEmpty {
            switch Int(typed.keyCode) {
            case kVK_Escape: return .cancel
            case kVK_Delete, kVK_ForwardDelete: return .clear
            default: break
            }
        }
        let problems = HotkeyTable(["typed": typed]).problems()["typed"] ?? []
        return ShortcutAdvice.rejection(keyHasName: keyHasName, problems: problems).map(Outcome.reject) ?? .save
    }
}
