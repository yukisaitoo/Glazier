import CoreGraphics
import Synchronization

/// What the last snap of each window was. Read and written on the threads that snap, which are not the main
/// thread: two presses in quick succession must each see what the one before did, and the main thread hears of
/// a snap too late for that.
final class SnapHistory: Sendable {
    struct Entry: Equatable, Sendable {
        let layout: SnapLayout
        /// The frame the window ended with, which is its app's choice and may not be the one asked for.
        let frame: CGRect
        /// How many times in a row the layout was snapped to, counting this one.
        let count: Int
        /// The size the window had before it was first snapped, to give back when it is dragged away.
        let sizeBefore: CGSize
    }

    private let entries = Mutex<[CGWindowID: Entry]>([:])

    /// The window's last snap, if the window is still exactly where that snap left it. A window that has moved
    /// or changed size since is forgotten.
    func last(of window: CGWindowID, nowAt frame: CGRect) -> Entry? {
        entries.withLock { entries in
            guard let entry = entries[window] else { return nil }
            guard entry.frame == frame else {
                entries[window] = nil
                return nil
            }
            return entry
        }
    }

    /// Notes that the window, which was at `before`, was snapped to `layout` and ended at `frame`. A window that
    /// was still where its last snap left it keeps the size it had before that one.
    func record(_ layout: SnapLayout, endingAt frame: CGRect, from before: CGRect, for window: CGWindowID) {
        entries.withLock { entries in
            let kept = entries[window].flatMap { $0.frame == before ? $0 : nil }
            let count = kept.flatMap { $0.layout == layout ? $0.count : nil } ?? 0
            entries[window] = Entry(layout: layout, frame: frame, count: count + 1, sizeBefore: kept?.sizeBefore ?? before.size)
        }
    }

    /// For a window that a drag takes away from `frame`: the size it had before it was snapped, if `frame` is
    /// where its last snap left it. Its snap is forgotten either way. The frames are compared to within a point:
    /// this one comes from the window server and the remembered one from Accessibility.
    func takeSizeBeforeSnap(of window: CGWindowID, draggedFrom frame: CGRect) -> CGSize? {
        entries.withLock { entries in
            guard let entry = entries.removeValue(forKey: window) else { return nil }
            let isWhereLeft = abs(entry.frame.minX - frame.minX) <= 1 && abs(entry.frame.minY - frame.minY) <= 1
                && abs(entry.frame.width - frame.width) <= 1 && abs(entry.frame.height - frame.height) <= 1
            return isWhereLeft ? entry.sizeBefore : nil
        }
    }

    func forget(_ window: CGWindowID) {
        entries.withLock { $0[window] = nil }
    }

    /// Forgets every window that is not in `windows`.
    func keep(only windows: Set<CGWindowID>) {
        entries.withLock { entries in entries = entries.filter { windows.contains($0.key) } }
    }
}
