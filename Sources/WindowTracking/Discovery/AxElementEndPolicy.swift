enum AxElementEndAvailability: Equatable {
    case foundReplacement
    case absent
    case noAnswer
}

enum AxElementEndVerdict: Equatable {
    case replacementFound
    case inconclusive
    case confirmedClosed
}

/// `appHidden`: WeChat ends its window's element and stops publishing the window on ⌘H while the WindowServer
/// keeps the surface, so a hidden app's AX absence says "hidden", not "closed". The element comes back
/// with the window on unhide (`applyObservedWindowCreated` rebinds it).
enum AxElementEndPolicy {
    static func decide(ax: AxElementEndAvailability, surfacePresent: Bool, axQueryCoversWindow: Bool,
                       appHidden: Bool) -> AxElementEndVerdict {
        if ax == .foundReplacement { return .replacementFound }
        if !surfacePresent { return .confirmedClosed }
        if ax == .noAnswer || appHidden || !axQueryCoversWindow { return .inconclusive }
        return .confirmedClosed
    }

    /// Whether a window is handed to the liveness probe, which keeps asking a busy app for a minute. The join's one
    /// question went unanswered, and no other event is sure to come for a surface its app keeps.
    /// `isAskedAgainAlready`: the answer was void, and the next question is arranged (`MissingWindowPolicy.weight`).
    static func asksAgain(_ verdict: AxElementEndVerdict, ax: AxElementEndAvailability?, isAskedAgainAlready: Bool) -> Bool {
        verdict == .inconclusive && (ax == nil || ax == .noAnswer) && !isAskedAgainAlready
    }
}
