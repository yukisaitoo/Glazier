import CoreGraphics

/// What it means that a window is missing from the list its app publishes. The list holds the windows on the Spaces
/// in front when the app answers, plus the app's key and main window, and no background tab. So the absence proves a
/// close only when nothing else can explain it.
enum MissingWindowPolicy {
    enum Weight: Equatable {
        case counts
        /// A Space changed since the app was asked, so nobody knows which Spaces the answer is about.
        case askAgainOnceTheSpaceSettles
        /// A locked screen makes every app publish zero windows (measured on macOS 26).
        case askAgainOnUnlock
    }

    /// Asked when the answer lands: a lock or a switch can come while the app is being asked.
    static func weight(isScreenLocked: Bool, spaceHeldStill: Bool) -> Weight {
        if isScreenLocked { return .askAgainOnUnlock }
        return spaceHeldStill ? .counts : .askAgainOnceTheSpaceSettles
    }

    enum Verdict: Equatable {
        case closed
        case keep
    }

    /// For an absence that counts, of a window whose element no longer answers.
    static func verdict(_ membership: SpaceMembershipObservation, visibleSpaces: [UInt64], appHidden: Bool) -> Verdict {
        if appHidden { return .keep }
        return listCovers(membership, visibleSpaces: visibleSpaces) ? .closed : .keep
    }

    /// Whether the list would hold the window if it were open. Only a completed observation can say so: a Space
    /// guessed at the start is not one. A window on no Space counts as covered, though a background tab is in no list
    /// while it lives: one dropped by mistake was hidden anyway, and is found again when the user goes to it.
    static func listCovers(_ membership: SpaceMembershipObservation, visibleSpaces: [UInt64]) -> Bool {
        guard case .known(let ids) = membership else { return false }
        return ids.isEmpty || ids.contains { visibleSpaces.contains($0) }
    }
}
