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

    /// The same once the window has kept still for a tenth of a second, or after a second however it is.
    static func windowFrameAtRest(of windowID: CGWindowID) async -> CGRect? {
        var frame = windowFrame(of: windowID), looksAlike = 0
        for _ in 0..<100 where looksAlike < 10 {
            try? await Task.sleep(for: .milliseconds(10))
            let now = windowFrame(of: windowID)
            looksAlike = now == frame ? looksAlike + 1 : 0
            frame = now
        }
        return frame
    }
}
#endif
