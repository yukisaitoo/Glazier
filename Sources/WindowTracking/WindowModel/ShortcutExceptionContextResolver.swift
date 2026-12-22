import Foundation

struct FullscreenWindowEvidence: Equatable {
    let pid: Int32
    let wid: UInt32
    let isFullscreen: Bool
    let isOnCurrentSpace: Bool
    /// The display whose Spaces include the window's observed Space; nil while its membership is unknown.
    var display: String? = nil
    /// An observed Space of the window is the one some display shows now; false while membership is unknown.
    var isOnVisibleSpace = false
}

/// Is the frontmost app in a fullscreen context, for an exception that leaves the shortcut to an app in full screen? When attention names one
/// of the app's windows, that window decides; otherwise the active window or any window of the app fullscreen
/// on the current Space. See "Fullscreen context" in ExceptionMatcherSpecs.md.
enum ShortcutExceptionContextResolver {
    static func isFullscreen(_ context: CurrentUserContext, appPid: Int32,
                             activeWindowIsFullscreen: Bool,
                             windows: [FullscreenWindowEvidence]) -> Bool {
        if case .window(let identity) = context, identity.process.pid == appPid,
           let window = windows.first(where: { $0.pid == appPid && $0.wid == identity.wid }) {
            return window.isFullscreen || windows.contains {
                $0.pid == appPid && $0.isFullscreen && $0.isOnVisibleSpace && $0.display != nil
                    && $0.display == window.display
            }
        }
        return activeWindowIsFullscreen
            || windows.contains { $0.pid == appPid && $0.isFullscreen && $0.isOnCurrentSpace }
    }
}

