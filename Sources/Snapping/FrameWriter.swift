import CoreGraphics

/// Puts a window at a frame, through the separate position and size writes Accessibility has.
enum FrameWriter {
    /// Writes `target` as it is. Returns the frame the window ended with, which is the app's choice and may not
    /// be `target`, or nil when the app did not answer.
    static func write(_ target: CGRect, to window: some SnapWindow) -> CGRect? {
        // macOS limits a window's size to the display it is on, so the size is written before the move and again
        // after it. See docs/research/accessibility.md "Setting a frame takes size, then position, then size again".
        window.setSize(target.size)
        window.setPosition(target.origin)
        window.setSize(target.size)
        return window.frame()
    }

    /// Puts a window that is at `before` into a layout's frame on the display with the visible frame `bounds`,
    /// and deals with a window that takes another size than the layout's: such a window ends against the edge
    /// its layout touches, and on its display. A window of fixed size is moved and never resized.
    /// Returns the frame the window ended with, or nil when the app did not answer.
    static func place(_ window: some SnapWindow, in layout: CGRect, from before: CGRect, bounds: CGRect, isFixedSize: Bool) -> CGRect? {
        let placement = FramePlacement(for: layout, in: bounds)
        if isFixedSize {
            let destination = placement.frame(in: layout, taking: before.size).origin
            if destination != before.origin { window.setPosition(destination) }
        } else if before.size != layout.size, FrameWriteOrder.sizeFirst(from: before, to: layout, in: bounds) {
            resizeThenMove(window, into: layout, placement)
        } else {
            if before.origin != layout.origin { window.setPosition(layout.origin) }
            if before.size != layout.size { window.setSize(layout.size) }
        }
        guard let after = window.frame() else { return nil }
        let corrected = placement.corrected(after, in: layout)
        guard corrected.origin != after.origin else { return after }
        window.setPosition(corrected.origin)
        return window.frame()
    }

    /// Gives a window that a drag has just taken out of its layout the size it had before it was snapped. It keeps
    /// its top left corner unless that would leave the pointer off it. Nothing is done for a window that was not
    /// where a snap had left it when the button went down.
    static func giveBackSize(
        to window: some SnapWindow, draggedFrom press: DragSnapPolicy.Press, history: SnapHistory, restoresFlag: Bool
    ) {
        guard let size = history.takeSizeBeforeSnap(of: press.windowID, draggedFrom: press.frame), let current = window.frame(),
            current.size != size else { return }
        let grab = DragRestorePlacement.grabPoint(in: current, initial: press.frame, mouseDown: press.point, fallback: press.point)
        let target = DragRestorePlacement.frame(from: current, size: size, pointer: grab)
        window.withEnhancedUserInterfaceOff(restoresFlag: restoresFlag) {
            if target.origin != current.origin { window.setPosition(target.origin) }
            window.setSize(size)
        }
    }

    private static func resizeThenMove(_ window: some SnapWindow, into layout: CGRect, _ placement: FramePlacement) {
        window.setSize(layout.size)
        guard let resized = window.frame() else {
            window.setPosition(layout.origin)
            window.setSize(layout.size)
            return
        }
        // A window that came back smaller is placed as if it had the layout's size, which it is asked for again below.
        let size = CGSize(width: max(resized.width, layout.width), height: max(resized.height, layout.height))
        let destination = placement.frame(in: layout, taking: size).origin
        guard resized.origin != destination else { return }
        window.setPosition(destination)
        guard differs(resized.size, from: layout.size) else { return }
        // Where the window was, the display's edge or the Dock may have limited its size. See
        // docs/research/accessibility.md "A size the app refuses may be accepted once the window has moved".
        let minimum = window.minimumSize() ?? .zero
        let feasible = CGSize(width: max(layout.width, minimum.width), height: max(layout.height, minimum.height))
        if differs(resized.size, from: feasible) { window.setSize(feasible) }
    }

    private static func differs(_ size: CGSize, from other: CGSize) -> Bool {
        abs(size.width - other.width) > EdgeAlignment.tolerance || abs(size.height - other.height) > EdgeAlignment.tolerance
    }
}
