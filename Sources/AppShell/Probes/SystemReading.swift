#if DEBUG
import AppKit

/// What several probes read of the system in the same way, so that their reports can be compared.
@MainActor
enum SystemReading {
    /// The front app's name and process ID, or "none". The test copy and the app in use share a name, so only the
    /// process ID tells them apart.
    static func frontmostApp() -> String {
        guard let app = NSWorkspace.shared.frontmostApplication else { return "none" }
        return "\(app.localizedName ?? "?") (\(app.processIdentifier))"
    }

    /// Where the window server has a window, whether or not it is on screen.
    static func windowFrame(of windowID: CGWindowID) -> CGRect? {
        let listed = CGWindowListCopyWindowInfo([.optionIncludingWindow], windowID) as? [[String: Any]] ?? []
        return (listed.first?[kCGWindowBounds as String] as? NSDictionary).flatMap { CGRect(dictionaryRepresentation: $0) }
    }
}
#endif
