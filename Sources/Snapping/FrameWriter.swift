import CoreGraphics

/// Puts a window at a frame, through the separate position and size writes Accessibility has.
enum FrameWriter {
    /// Puts a window that is at `before` into a layout's frame on the display with the visible frame `bounds`,
    /// and deals with a window that takes another size than the layout's: such a window ends against the edge
    /// its layout touches, and on its display. A window of fixed size is moved and never resized.
    /// Returns the frame the window ended with, or nil when the app did not answer.
    static func place(_ window: some SnapWindow, in layout: CGRect, from before: CGRect, bounds: CGRect, isFixedSize: Bool) -> CGRect? {
        let placement = FramePlacement(for: layout, in: bounds)
        // Where the window was last told to go. Every write but the last is made not knowing the size it will end with.
        var aimed = layout.origin
        if isFixedSize {
            aimed = placement.frame(taking: before.size).origin
            if aimed != before.origin { window.setPosition(aimed) }
        } else if before.size != layout.size, FrameWriteOrder.sizeFirst(from: before, to: layout, in: bounds) {
            aimed = resizeThenMove(window, placement)
        } else {
            if before.origin != layout.origin { window.setPosition(layout.origin) }
            if before.size != layout.size { window.setSize(layout.size) }
        }
        guard let after = window.frame() else { return nil }
        // An axis whose length fits stays where the app put it, unless the window took that length only after it had
        // been placed for another.
        let settled = placement.frame(taking: after.size).origin
        var origin = placement.corrected(after).origin
        if settled.x != aimed.x { origin.x = settled.x }
        if settled.y != aimed.y { origin.y = settled.y }
        guard origin != after.origin else { return after }
        window.setPosition(origin)
        return window.frame()
    }

    /// Gives a window that a drag has just taken out of its layout the size it had before it was snapped. It keeps
    /// its top left corner unless that would leave the pointer off it. Nothing is done for a window that was not
    /// where a snap had left it when the button went down.
    /// `tabs` are the background tabs of the window's app, as for `SnapHistory`.
    static func giveBackSize(
        to window: some SnapWindow, draggedFrom press: DragSnapPolicy.Press, tabs: [CGWindowID] = [], history: SnapHistory,
        restoresFlag: Bool
    ) {
        guard let size = history.takeSizeBeforeSnap(of: press.windowID, tabs: tabs, draggedFrom: press.frame), let current = window.frame(),
            current.size != size else { return }
        let grab = DragRestorePlacement.grabPoint(in: current, initial: press.frame, mouseDown: press.point)
        let target = DragRestorePlacement.frame(from: current, size: size, pointer: grab)
        window.withEnhancedUserInterfaceOff(restoresFlag: restoresFlag) {
            if target.origin != current.origin { window.setPosition(target.origin) }
            window.setSize(size)
        }
    }

    /// Returns where the window was told to go.
    private static func resizeThenMove(_ window: some SnapWindow, _ placement: FramePlacement) -> CGPoint {
        let layout = placement.layout
        window.setSize(layout.size)
        guard let resized = window.frame() else {
            window.setPosition(layout.origin)
            window.setSize(layout.size)
            return layout.origin
        }
        // A window that came back smaller is placed as if it had the layout's size, which it is asked for again below.
        let size = CGSize(width: max(resized.width, layout.width), height: max(resized.height, layout.height))
        let destination = placement.frame(taking: size).origin
        guard resized.origin != destination else { return destination }
        window.setPosition(destination)
        guard differs(resized.size, from: layout.size) else { return destination }
        // Where the window was, the display's edge or the Dock may have limited its size. See
        // docs/research/windows.md "A window's size depends on whether size or position is written first".
        let minimum = window.minimumSize() ?? .zero
        let feasible = CGSize(width: max(layout.width, minimum.width), height: max(layout.height, minimum.height))
        if differs(resized.size, from: feasible) { window.setSize(feasible) }
        return destination
    }

    private static func differs(_ size: CGSize, from other: CGSize) -> Bool {
        abs(size.width - other.width) > EdgeAlignment.tolerance || abs(size.height - other.height) > EdgeAlignment.tolerance
    }
}
