import Foundation

/// When a Dock preview shows, when it goes, and when an app whose preview has gone may have one again. It is told what
/// the Dock, the pointer and the panel did and answers with what to do. The rules it goes by are `DockPreviewsPolicy`'s.
///
/// Whether an app has a window to list is only known once its preview has been asked for, so `show` is answered with
/// `shown`, or with `hid` when there was nothing to show. The panel says `hid` from inside the call that takes it away:
/// carry an effect out only after `effects` has returned.
struct DockHoverPolicy {
    /// A preview and where it goes.
    struct Preview: Equatable {
        let hover: DockPreviewsPolicy.Hover
        let edge: DockEdge
        /// The visible frame of the screen it goes on.
        let screen: CGRect
    }

    /// The app the Dock says the pointer is on, as the preview it would get, and what the mouse was doing then.
    struct Reading {
        let preview: Preview
        let pointer: CGPoint
        /// How long ago a mouse button last went down, in seconds.
        let mouseDownAge: Double
        let buttonHeld: Bool
    }

    enum Event {
        /// The Dock told of the pointer coming onto an icon or leaving one.
        case hovered
        /// The read with this number is back. Nil when the pointer is on no app that may have a preview.
        case read(number: Int, Reading?)
        /// The preview that was asked for is up, or will be once its pictures have landed.
        case shown(Preview)
        /// The panel has gone, whatever took it away.
        case hid
        case pointerMoved(CGPoint, panel: CGRect)
        case leaveCheckDue(CGPoint, panel: CGRect)
        /// The previews are switched off.
        case stopped
    }

    enum Effect: Equatable {
        /// Ask the Dock what the pointer is on, `DockPreviewsPolicy.hoverDelay` from now, in place of a read not yet made.
        case scheduleRead(number: Int)
        case cancelRead
        case show(Preview)
        case hide
        /// Tell of `leaveCheckDue` in `DockPreviewsPolicy.leaveGrace` from now.
        case scheduleLeaveCheck
        case cancelLeaveCheck
        case watchPointer
        case stopWatchingPointer
        /// Nothing shows for this app, though the pointer rests on it: it has not left its icon since the last preview.
        case keepAway(DockPreviewsPolicy.Hover)
    }

    /// Uptime of the latest hover the Dock told of, until its read comes back.
    private var hoverStart: TimeInterval?
    /// Counts the hovers, so that the read of an older one leaves a newer one pending.
    private var hoverNumber = 0
    private var shown: Preview?
    /// An app that was clicked or whose preview went: it is not shown again until the pointer leaves its icon.
    private var dismissed: DockPreviewsPolicy.Hover?
    private var awaitsLeaveCheck = false

    /// `now` is the system's uptime.
    mutating func effects(of event: Event, at now: TimeInterval) -> [Effect] {
        switch event {
        case .hovered:
            hoverNumber += 1
            hoverStart = now
            return [.scheduleRead(number: hoverNumber)]
        case .read(let number, let reading): return readIsBack(number, reading, now)
        case .shown(let preview):
            shown = preview
            return cancelLeaveCheck() + [.watchPointer]
        case .hid: return panelHasGone()
        case .pointerMoved(let pointer, let panel): return pointerIsAt(pointer, panel)
        case .leaveCheckDue(let pointer, let panel):
            awaitsLeaveCheck = false
            guard keepsPreview(pointer, panel, now) else { return [.hide] }
            // A pointer that has stopped moving sends nothing more, so while a new hover is still being read the check is
            // made again.
            return isHoverPending(now) ? scheduleLeaveCheck() : []
        case .stopped:
            // Forgotten before the panel goes: `hid` takes an app that is `shown` for dismissed.
            (hoverStart, shown, dismissed) = (nil, nil, nil)
            return [.cancelRead, .hide] + cancelLeaveCheck() + [.stopWatchingPointer]
        }
    }

    private mutating func readIsBack(_ number: Int, _ reading: Reading?, _ now: TimeInterval) -> [Effect] {
        let waited = hoverStart.map { now - $0 } ?? 0
        if number == hoverNumber { hoverStart = nil }
        guard let reading else { return [] }
        let hover = reading.preview.hover
        let isOnIcon = DockPreviewsPolicy.isPointer(reading.pointer, onItem: hover.icon)
        let outcome = DockPreviewsPolicy.outcome(
            hoveredPid: hover.pid, pointerOnItem: isOnIcon,
            mouseDownAge: reading.mouseDownAge, waited: waited, buttonHeld: reading.buttonHeld, dismissedPid: dismissed?.pid,
            shownPid: shown?.hover.pid)
        switch outcome {
        case .ignore:
            return isOnIcon && hover.pid == dismissed?.pid && hover.pid != shown?.hover.pid ? [.keepAway(hover)] : []
        case .dismiss:
            dismissed = hover
            return [.watchPointer]
        case .show:
            // An app with no window hides the panel, which must not dismiss the app shown before it.
            shown = nil
            return [.show(reading.preview)]
        }
    }

    private mutating func panelHasGone() -> [Effect] {
        if let shown { dismissed = shown.hover }
        shown = nil
        return cancelLeaveCheck() + stopWatchingUnlessDismissed()
    }

    private mutating func pointerIsAt(_ pointer: CGPoint, _ panel: CGRect) -> [Effect] {
        if let dismissed, !DockPreviewsPolicy.isPointer(pointer, onItem: dismissed.icon) { self.dismissed = nil }
        guard let shown else { return stopWatchingUnlessDismissed() }
        // From where the pointer is alone. A hover still being read keeps the preview when the check comes due, but must
        // not call the check off: the read can come back with nothing, or never, once the pointer has stopped.
        guard !keepsOpen(shown, pointer, panel, hoverPending: false) else { return cancelLeaveCheck() }
        return awaitsLeaveCheck ? [] : scheduleLeaveCheck()
    }

    private func isHoverPending(_ now: TimeInterval) -> Bool {
        hoverStart.map { now - $0 < DockPreviewsPolicy.hoverPendingTimeout } ?? false
    }

    private func keepsPreview(_ pointer: CGPoint, _ panel: CGRect, _ now: TimeInterval) -> Bool {
        guard let shown else { return false }
        return keepsOpen(shown, pointer, panel, hoverPending: isHoverPending(now))
    }

    private func keepsOpen(_ shown: Preview, _ pointer: CGPoint, _ panel: CGRect, hoverPending: Bool) -> Bool {
        DockPreviewsPolicy.keepsOpen(
            pointer: pointer, icon: shown.hover.icon, panel: panel, edge: shown.edge, hoverPending: hoverPending)
    }

    private mutating func scheduleLeaveCheck() -> [Effect] {
        awaitsLeaveCheck = true
        return [.scheduleLeaveCheck]
    }

    private mutating func cancelLeaveCheck() -> [Effect] {
        defer { awaitsLeaveCheck = false }
        return awaitsLeaveCheck ? [.cancelLeaveCheck] : []
    }

    /// With no preview up, the pointer is followed only for an app that waits for it to leave its icon.
    private func stopWatchingUnlessDismissed() -> [Effect] {
        dismissed == nil ? [.stopWatchingPointer] : []
    }
}
