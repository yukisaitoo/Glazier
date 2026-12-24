import CoreGraphics

enum WindowLifecycleState: Equatable {
    case unverified
    case alive
    case axElementEnded
    case replacementPending
    case surfaceEnded
    case confirmedClosed
}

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

/// `groupShrank`: a still-published sibling's tab bar lost a tab. `groupGone`: no window the app publishes on
/// a Space the group was on carries the group's `AXTabGroup` identity any more. Either is the positive tab
/// evidence a retained surface needs; an inactive tab is absent from the app's window list while alive, so
/// absence alone never condemns a tab. Finder retains the closed group's last surface and sends no destroy
/// for it, so without `groupGone` a whole-group close left that window pending forever
/// (`testWholeTabGroupCloseConfirmsWhenNoPublishedWindowHostsTheGroup`).
/// `appHidden`: WeChat ends its window's element and stops publishing the window on ⌘H while the WindowServer
/// keeps the surface, so a hidden app's AX absence says "hidden", not "closed". The element comes back
/// with the window on unhide (`applyObservedWindowCreated` rebinds it).
enum AxElementEndPolicy {
    static func decide(ax: AxElementEndAvailability, surfacePresent: Bool, isTabbed: Bool,
                       groupShrank: Bool, groupGone: Bool, axQueryCoversWindow: Bool,
                       appHidden: Bool) -> AxElementEndVerdict {
        if ax == .foundReplacement { return .replacementFound }
        if !surfacePresent { return .confirmedClosed }
        if ax == .noAnswer || appHidden { return .inconclusive }
        if isTabbed { return groupShrank || groupGone ? .confirmedClosed : .inconclusive }
        if !axQueryCoversWindow { return .inconclusive }
        return .confirmedClosed
    }

    /// Whether a window is handed to the liveness probe, which keeps asking a busy app for a minute. The join's one
    /// question went unanswered, and no other event is sure to come for a surface its app keeps. Never a tab: the
    /// probe hands tabs back to the join, and the two would go round for as long as the app is silent.
    /// `isAskedAgainAlready`: the answer was void, and the next question is arranged (`MissingWindowPolicy.weight`).
    static func asksAgain(_ verdict: AxElementEndVerdict, ax: AxElementEndAvailability?, isTabbed: Bool,
                          isAskedAgainAlready: Bool) -> Bool {
        verdict == .inconclusive && (ax == nil || ax == .noAnswer) && !isTabbed && !isAskedAgainAlready
    }

    /// What an absent tab's siblings say: whether any may still live, and whether one's tab bar shrank below
    /// `previousTabCount`, the tab's own last count. Liveness is asked whatever that count is: a tab adopted
    /// by inactive-tab discovery and never selected has none, and leaving its live siblings unasked condemned
    /// it whenever the app had just rebuilt its `AXTabGroup` (`testATabWithoutItsOwnCountStillAsksItsSiblings`).
    ///
    /// The count is as old as the tab's last turn in front, so a smaller bar can be the loss of another tab. It is no
    /// shrink while the bar holds more tabs named `endedTitle` than `siblingTitles` accounts for. Counted, not just
    /// looked for: tabs can share a name.
    static func siblingEvidence(siblings: [CGWindowID], previousTabCount: Int?, endedTitle: String, siblingTitles: [String],
                                probe: (CGWindowID) -> (present: Bool, tabTitles: [String]?)) -> (mayLive: Bool, shrank: Bool) {
        let named = { (titles: [String]) in titles.count { $0 == endedTitle } }
        var mayLive = false
        for sibling in siblings {
            let answer = probe(sibling)
            mayLive = mayLive || answer.present
            if let previousTabCount, let titles = answer.tabTitles, titles.count < previousTabCount,
               endedTitle.isEmpty || named(titles) <= named(siblingTitles) { return (mayLive, true) }
            if mayLive && previousTabCount == nil { break }
        }
        return (mayLive, false)
    }
}
