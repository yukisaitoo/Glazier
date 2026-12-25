/// Why a part of the app that is switched on does not run, or not all of it.
public enum StartFailure: Equatable, Sendable {
    /// Something with a switch of its own that can fail to start.
    public enum Part: Hashable, Sendable {
        case switcher
        case dockPreviews
        case snapping
        case spaces
    }

    /// No feature starts before both permissions are there.
    case setupUnfinished
    case otherCopyRunning
    /// macOS no longer has a private call the part depends on.
    case missingInMacOS
    /// macOS turned down an event tap.
    case refusedByMacOS
    /// macOS turned down the tap that watches window drags. Snapping by shortcut runs without it.
    case dragRefusedByMacOS
    /// Command Tab could not be registered.
    case commandTabTaken

    /// Shown under the part's switch, in place of what is said there otherwise.
    public var text: String {
        switch self {
        case .setupUnfinished: "Not running: Glazier needs both permissions. See the Permissions page."
        case .otherCopyRunning: "Not running: another copy of Glazier is open. Quit that one, and this starts by itself."
        case .missingInMacOS: "Not running: this version of macOS no longer allows it."
        case .refusedByMacOS: "Not running: macOS turned it down. Quit Glazier and open it again."
        case .dragRefusedByMacOS:
            "Dragging to a screen edge does not work: macOS turned it down. Shortcuts still do. Quit Glazier and open it again."
        case .commandTabTaken: "Not running: another app uses Command Tab. Quit that app, then open Glazier again."
        }
    }
}
