import Input

/// The sentence shown under a shortcut that has a problem: what is wrong, and what to do about it.
public enum ShortcutAdvice {
    /// `titles` maps a hotkey's ID to the name the user knows it by. The first problem that applies is the one reported.
    public static func text(problems: [HotkeyTable.Problem], failure: HotkeyRegistry.Failure?, titles: [String: String]) -> String? {
        for problem in problems {
            switch problem {
            case .sharedWith(let others):
                let names = others.map { "“\(titles[$0] ?? $0)”" }.joined(separator: " and ")
                return "\(names) \(others.count == 1 ? "uses" : "use") this shortcut too. Change one of them."
            case .needsCommandOrControl:
                return "A shortcut needs Command or Control, or it would take over a key you type with."
            case .usedBySystem:
                continue
            }
        }
        switch failure {
        case .claimedByAnotherApp: return "Another app has claimed this shortcut. Choose another, or change it in that app."
        case .refused(let status): return "macOS refused this shortcut (error \(status)). Choose another."
        case nil: break
        }
        guard problems.contains(.usedBySystem) else { return nil }
        return "macOS uses this shortcut too. Turn it off in System Settings, under Keyboard, Keyboard Shortcuts, or choose another."
    }
}
