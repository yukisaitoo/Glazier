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

    /// Notes that the window was snapped to `layout` and ended at `frame`.
    func record(_ layout: SnapLayout, endingAt frame: CGRect, for window: CGWindowID) {
        entries.withLock { entries in
            let before = entries[window].flatMap { $0.layout == layout ? $0.count : nil } ?? 0
            entries[window] = Entry(layout: layout, frame: frame, count: before + 1)
        }
    }

    /// Forgets every window that is not in `windows`.
    func keep(only windows: Set<CGWindowID>) {
        entries.withLock { entries in entries = entries.filter { windows.contains($0.key) } }
    }
}
