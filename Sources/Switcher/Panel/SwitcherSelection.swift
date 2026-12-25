import CoreGraphics
import DesktopModel
import Foundation

/// Which tile is selected, and how that follows the keys and the list changing under the open switcher.
///
/// The selection means two things. Until the user moves it, it is where the default landed, the window they are
/// on, and it is worked out again on every change of the list: the switcher opens while windows are still being
/// found, and a default that held on to its first window would trail that window across the list. Once the user
/// has moved it, it is their choice and follows that one window by its ID however the list is reordered.
struct SwitcherSelection: Equatable, Sendable {
    /// The selected tile's place in the list last given to `reconcile`. Nil while the list is empty.
    private(set) var index: Int?
    private(set) var windowID: CGWindowID?
    private(set) var isUsersPick = false
    private var closing: Closing?

    /// The tile a close was aimed at. When the window has tabs, only the one in front closes, and the next tab comes up as
    /// a new tile of the same app in the same place. It takes the selection over, or pressing the key again would close
    /// another window.
    private struct Closing: Equatable, Sendable {
        let window: DesktopWindow
        let listed: Set<CGWindowID>
        let time: TimeInterval

        /// The height is left out: a window whose last but one tab closes loses its tab bar.
        func isSucceeded(by other: DesktopWindow) -> Bool {
            guard !listed.contains(other.id), other.processID == window.processID, let new = other.frame, let old = window.frame
            else { return false }
            return new.origin == old.origin && new.width == old.width
        }
    }

    /// Brings the selection in line with the list as it is now. Call when the switcher opens and whenever the
    /// list has changed.
    mutating func reconcile(with list: [DesktopWindow], hasFrontmostApp: Bool) {
        guard !list.isEmpty else { return self = SwitcherSelection() }
        guard isUsersPick, let windowID else {
            return select(SwitcherListResolver.startIndex(in: list, hasFrontmostApp: hasFrontmostApp) ?? 0, in: list)
        }
        // Asked at every change, since the next tab can come a moment after the closed one has gone.
        if let successor = closing.flatMap({ list.firstIndex(where: $0.isSucceeded) }) {
            closing = nil
            return select(successor, in: list)
        }
        // A window that is gone leaves the selection to the tile that now has its place, or the last tile.
        select(list.firstIndex { $0.id == windowID } ?? min(index ?? 0, list.count - 1), in: list)
    }

    /// Moves to the next tile (`by` 1) or the one before (-1), around the end of the list to its other end. A move
    /// made by a key that is held down stops at the end.
    mutating func step(by step: Int, in list: [DesktopWindow], isRepeat: Bool) {
        guard !list.isEmpty else { return }
        let from = min(index ?? 0, list.count - 1)
        let next = ((from + step) % list.count + list.count) % list.count
        if isRepeat, (step > 0) == (next < from), next != from { return }
        pick(next, in: list)
    }

    /// Selects the tile at `index` as the user's own choice: a move by row, or a click.
    mutating func pick(_ index: Int, in list: [DesktopWindow]) {
        guard list.indices.contains(index) else { return }
        isUsersPick = true
        closing = nil
        select(index, in: list)
    }

    /// How long after a close the next tab may take to come up. Closing takes the app a moment, and finding a tab that
    /// nobody has seen in front takes about a quarter of a second.
    static let nextTabTime: TimeInterval = 0.7

    /// Whether a command may go to the selected window. Not in the moment between two tabs: the closed one is gone, the
    /// next is not listed yet, and what is selected meanwhile is another window. Without this, pressing W twice on a
    /// window with tabs could close that one.
    func mayAct(at now: TimeInterval) -> Bool {
        guard let closing, closing.window.id != windowID else { return true }
        return now - closing.time >= Self.nextTabTime
    }

    /// Call before an action that may take the selected window out of the list: close, minimise, full screen,
    /// quit. The selection becomes the user's choice.
    mutating func commitToAction(in list: [DesktopWindow], closes: Bool, at now: TimeInterval) {
        guard let index, list.indices.contains(index) else { return }
        isUsersPick = true
        closing = closes ? Closing(window: list[index], listed: Set(list.map(\.id)), time: now) : nil
    }

    private mutating func select(_ index: Int, in list: [DesktopWindow]) {
        self.index = index
        windowID = list[index].id
    }
}
