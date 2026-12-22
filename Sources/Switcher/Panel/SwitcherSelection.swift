import CoreGraphics
import DesktopModel

/// Which tile is selected, and how that follows the keys and the list changing under the open switcher.
///
/// The selection means two things. Until the user moves it, it is where the default landed, the window they are
/// on, and it is worked out again on every change of the list: the switcher opens while windows are still being
/// found, and a default that held on to its first window would trail that window across the list. Once the user
/// has moved it, it is their choice and follows that one window by its ID however the list is reordered.
public struct SwitcherSelection: Equatable, Sendable {
    /// The selected tile's place in the list last given to `reconcile`. Nil while the list is empty.
    public private(set) var index: Int?
    public private(set) var windowID: CGWindowID?
    public private(set) var isUsersPick = false
    private var heirs: Heirs?

    /// Who takes the selection over if the window an action was aimed at leaves the list, as the list stood when
    /// the key was pressed. When the front app's window closes, the app focuses another of its windows, and the
    /// news of that can come before or after the news of the closing. Following IDs through both orders ends on
    /// different windows, so the heir is decided beforehand.
    private struct Heirs: Equatable, Sendable {
        let lost: CGWindowID
        let candidates: [CGWindowID]
    }

    public init() {}

    /// Brings the selection in line with the list as it is now. Call when the switcher opens and whenever the
    /// list has changed.
    public mutating func reconcile(with list: [DesktopWindow], hasFrontmostApp: Bool) {
        guard !list.isEmpty else { return self = SwitcherSelection() }
        guard isUsersPick, let windowID else {
            heirs = nil
            return select(SwitcherListResolver.startIndex(in: list, hasFrontmostApp: hasFrontmostApp) ?? 0, in: list)
        }
        if let found = list.firstIndex(where: { $0.id == windowID }) { return select(found, in: list) }
        let inherited = heirs.flatMap { heirs in
            heirs.lost == windowID ? heirs.candidates.lazy.compactMap { id in list.firstIndex { $0.id == id } }.first : nil
        }
        // With no heir, the tile that now has the place the lost one had, or the last tile.
        select(inherited ?? min(index ?? 0, list.count - 1), in: list)
    }

    /// Moves to the next tile (`by` 1) or the one before (-1), around the end of the list to its other end. A move
    /// made by a key that is held down stops at the end.
    public mutating func step(by step: Int, in list: [DesktopWindow], isRepeat: Bool) {
        guard !list.isEmpty else { return }
        let from = min(index ?? 0, list.count - 1)
        let next = ((from + step) % list.count + list.count) % list.count
        if isRepeat, (step > 0) == (next < from), next != from { return }
        pick(next, in: list)
    }

    /// Selects the tile at `index` as the user's own choice: a move by row, or a click.
    public mutating func pick(_ index: Int, in list: [DesktopWindow]) {
        guard list.indices.contains(index) else { return }
        isUsersPick = true
        heirs = nil
        select(index, in: list)
    }

    /// Call before an action that may take the selected window out of the list: close, minimise, full screen,
    /// quit. The selection becomes the user's choice, and its heirs are noted. `closesOneTab` is for closing a
    /// window that is one tab of several: the window stays, shown by another of its tabs, which inherits first.
    /// Then come the tiles after it, then the ones before it, nearest first.
    public mutating func commitToAction(in list: [DesktopWindow], closesOneTab: Bool) {
        guard let index, list.indices.contains(index) else { return }
        isUsersPick = true
        let window = list[index]
        let shown = Set(list.map(\.id))
        let tabs = closesOneTab ? window.tabSiblingIDs.filter { $0 != window.id && !shown.contains($0) } : []
        heirs = Heirs(lost: window.id, candidates: tabs + list[(index + 1)...].map(\.id) + list[..<index].reversed().map(\.id))
    }

    private mutating func select(_ index: Int, in list: [DesktopWindow]) {
        self.index = index
        windowID = list[index].id
    }
}
