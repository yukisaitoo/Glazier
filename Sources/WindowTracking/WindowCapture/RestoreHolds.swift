import CoreGraphics

/// The windows being drawn back out of the Dock, which are not captured meanwhile. Each hold has a number, so that the
/// timer of an earlier restore does not end the hold of a later one.
struct RestoreHolds {
    enum Outcome: Equatable {
        case capture
        case lookAgain
        case letGo
    }

    private var current = [CGWindowID: Int]()
    private var count = 0

    mutating func begin(_ wid: CGWindowID) -> Int {
        count += 1
        current[wid] = count
        return count
    }

    func holds(_ wid: CGWindowID) -> Bool { current[wid] != nil }

    func isCurrent(_ hold: Int, _ wid: CGWindowID) -> Bool { current[wid] == hold }

    /// The window server was asked whether the window is minimized. Nil when a later restore has begun or the window
    /// has gone. Its answer is late to turn false after a restore, so the first true may only be early, and the second
    /// is of a window that went back into the Dock.
    mutating func looked(_ hold: Int, _ wid: CGWindowID, isMinimized: Bool, isLastLook: Bool) -> Outcome? {
        guard isCurrent(hold, wid) else { return nil }
        guard !isMinimized || isLastLook else { return .lookAgain }
        current[wid] = nil
        return isMinimized ? .letGo : .capture
    }

    mutating func forget(_ wid: CGWindowID) {
        current[wid] = nil
    }
}
