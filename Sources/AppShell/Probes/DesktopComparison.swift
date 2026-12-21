#if DEBUG
import CoreGraphics
import DesktopModel

/// Whether what the app tracks agrees with what macOS lists. The tracking leaves many of macOS's windows out
/// on purpose (panels, sheets, menus, the surfaces of a transition), so only three things count as a fault:
/// an ordinary window on screen that is not tracked, a tracked window macOS no longer has, and a tracked window
/// on screen in another place than macOS says. The Spaces must be the same outright.
struct DesktopComparison: Encodable, Equatable {
    /// One window from the public window list.
    struct SystemWindow: Encodable, Equatable {
        let id: CGWindowID
        let processID: pid_t
        let owner: String
        let title: String
        let frame: CGRect
        let layer: Int
        let alpha: Double
        let isOnScreen: Bool
        let isOfRegularApp: Bool
    }

    let untracked: [CGWindowID]
    let gone: [CGWindowID]
    let misplaced: [CGWindowID]
    let spacesAgree: Bool
    let passed: Bool

    init(model: [DesktopWindow], system: [SystemWindow], modelSpaces: DesktopSpaces, systemSpaces: DesktopSpaces, ownProcess: pid_t) {
        let tracked = Dictionary(model.map { ($0.id, $0) }) { first, _ in first }
        let listed = Dictionary(system.map { ($0.id, $0) }) { first, _ in first }
        untracked = system.filter { Self.isOrdinary($0, ownProcess) && tracked[$0.id] == nil }.map(\.id).sorted()
        gone = model.filter { listed[$0.id] == nil }.map(\.id).sorted()
        misplaced = model.filter { window in
            guard let theirs = listed[window.id], theirs.isOnScreen, let ours = window.frame else { return false }
            return !Self.isWithinAPoint(ours, theirs.frame)
        }.map(\.id).sorted()
        spacesAgree = modelSpaces == systemSpaces
        passed = untracked.isEmpty && gone.isEmpty && misplaced.isEmpty && spacesAgree
    }

    /// A window a person would call a window: at the ordinary level, visible, of an app with a Dock icon.
    private static func isOrdinary(_ window: SystemWindow, _ ownProcess: pid_t) -> Bool {
        window.layer == 0 && window.isOnScreen && window.alpha > 0 && window.isOfRegularApp && window.processID != ownProcess
    }

    private static func isWithinAPoint(_ one: CGRect, _ other: CGRect) -> Bool {
        abs(one.minX - other.minX) <= 1 && abs(one.minY - other.minY) <= 1
            && abs(one.width - other.width) <= 1 && abs(one.height - other.height) <= 1
    }
}
#endif
