import Input

/// The sentence shown under a shortcut that has a problem: what is wrong, and what to do about it.
public enum ShortcutAdvice {
    /// The rows, each with the sentence for what is wrong with its shortcut, if anything is. `problems` and
    /// `failures` are keyed by row ID. A row that shares a shortcut is named in the other row's sentence by its title.
    /// `fixedTitles` names the hotkeys that have no row because their shortcut cannot be changed.
    public static func adding(
        to rows: [SettingsModel.ShortcutRow], problems: [String: [HotkeyTable.Problem]], failures: [String: HotkeyRegistry.Failure],
        fixedTitles: [String: String] = [:]
    ) -> [SettingsModel.ShortcutRow] {
        let titles = Dictionary(rows.map { ($0.id, $0.title) }) { first, _ in first }.merging(fixedTitles) { row, _ in row }
        return rows.map { row in
            var advised = row
            advised.advice = text(problems: problems[row.id] ?? [], failure: failures[row.id], titles: titles)
            return advised
        }
    }

    static let cannotBeUsed = "This shortcut can’t be used. Choose another."

    /// Why a shortcut just typed is turned down, or nil when it can be saved. A key with no name comes first: no
    /// modifier makes it one that can be shown.
    static func rejection(keyHasName: Bool, problems: [HotkeyTable.Problem]) -> String? {
        keyHasName ? text(problems: problems, failure: nil, titles: [:]) : cannotBeUsed
    }

    /// `titles` maps a hotkey's ID to the name the user knows it by. A problem that stops the shortcut being registered
    /// is reported first, then a registration that failed, and last a macOS shortcut on the same keys, which does not
    /// stop a registration.
    public static func text(problems: [HotkeyTable.Problem], failure: HotkeyRegistry.Failure?, titles: [String: String]) -> String? {
        for problem in problems {
            switch problem {
            case .sharedWith(let others):
                let names = others.map { "“\(titles[$0] ?? $0)”" }.joined(separator: " and ")
                return "\(names) \(others.count == 1 ? "uses" : "use") this shortcut too. Change one of them."
            case .reservedFor(let holder):
                return "“\(titles[holder] ?? holder)” always uses this shortcut. Choose another."
            case .needsCommandOrControl:
                return "Include Command or Control in the shortcut."
            case .usedBySystem:
                continue
            }
        }
        switch failure {
        case .claimedByAnotherApp: return "Another app uses this shortcut. Choose another, or change it in that app."
        case .refused: return cannotBeUsed
        case nil: break
        }
        guard problems.contains(.usedBySystem) else { return nil }
        return "macOS also uses this shortcut. Choose another, or turn it off in System Settings > Keyboard > Keyboard Shortcuts."
    }
}
