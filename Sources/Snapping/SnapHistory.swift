import CoreGraphics
import Synchronization

/// What the last snap of each window was. Read and written on the threads that snap, which are not the main
/// thread: two presses in quick succession must each see what the one before did, and the main thread hears of
/// a snap too late for that.
///
/// macOS gives every tab of a window a window ID of its own, and the one asked about here is that of the tab in front.
/// The snap may have been noted under another tab of the window, which is in the background now. So `tabs` are the
/// background tabs of the window's app, and what was noted under one of them counts when its frame is the window's: which
/// window a background tab belongs to, macOS does not say.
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
    func last(of window: CGWindowID, tabs: [CGWindowID] = [], nowAt frame: CGRect) -> Entry? {
        entries.withLock { entries in
            if entries[window]?.frame != frame { entries[window] = nil }
            return ([window] + tabs).compactMap { entries[$0] }.first { $0.frame == frame }
        }
    }

    /// Notes that the window, which was at `before`, was snapped to `layout` and ended at `frame`. A window that
    /// was still where its last snap left it keeps the size it had before that one.
    func record(_ layout: SnapLayout, endingAt frame: CGRect, from before: CGRect, for window: CGWindowID, tabs: [CGWindowID] = []) {
        entries.withLock { entries in
            let kept = Self.take(window, tabs, from: &entries) { $0 == before }
            let count = kept.flatMap { $0.layout == layout ? $0.count : nil } ?? 0
            entries[window] = Entry(layout: layout, frame: frame, count: count + 1, sizeBefore: kept?.sizeBefore ?? before.size)
        }
    }

    /// For a window that a drag takes away from `frame`: the size it had before it was snapped, if `frame` is
    /// where its last snap left it. Its snap is forgotten either way. The frames are compared to within a point:
    /// this one comes from the window server and the remembered one from Accessibility.
    func takeSizeBeforeSnap(of window: CGWindowID, tabs: [CGWindowID] = [], draggedFrom frame: CGRect) -> CGSize? {
        entries.withLock { entries in
            Self.take(window, tabs, from: &entries) {
                abs($0.minX - frame.minX) <= 1 && abs($0.minY - frame.minY) <= 1
                    && abs($0.width - frame.width) <= 1 && abs($0.height - frame.height) <= 1
            }?.sizeBefore
        }
    }

    func forget(_ window: CGWindowID) {
        entries.withLock { $0[window] = nil }
    }

    /// The entry of the window, or else of a tab, whose frame `matches`. It is taken out, and so is one of the window's own
    /// that does not match.
    private static func take(
        _ window: CGWindowID, _ tabs: [CGWindowID], from entries: inout [CGWindowID: Entry], where matches: (CGRect) -> Bool
    ) -> Entry? {
        if let own = entries.removeValue(forKey: window), matches(own.frame) { return own }
        return tabs.first { entries[$0].map { matches($0.frame) } ?? false }.flatMap { entries.removeValue(forKey: $0) }
    }

    /// Forgets every window that is not in `windows`.
    func keep(only windows: Set<CGWindowID>) {
        entries.withLock { entries in entries = entries.filter { windows.contains($0.key) } }
    }
}
