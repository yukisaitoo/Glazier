#if DEBUG
import AppKit
import PrivateAPI

/// Reads a `DesktopSnapshot` from the live system. Read-only: it changes nothing and shows nothing.
@MainActor
enum DesktopSnapshotReader {
    static func read() -> DesktopSnapshot {
        DesktopSnapshot(displays: displays(), displaySpaces: displaySpaces(), windows: windows(), frontmost: frontmostApp())
    }

    /// The front app's name and process ID, or "none". The test copy and the app in use share a name, so only the
    /// process ID tells them apart.
    private static func frontmostApp() -> String {
        guard let app = NSWorkspace.shared.frontmostApplication else { return "none" }
        return "\(app.localizedName ?? "?") (\(app.processIdentifier))"
    }

    private static func displays() -> [DesktopSnapshot.Display] {
        var count: UInt32 = 0
        CGGetActiveDisplayList(0, nil, &count)
        var ids = [CGDirectDisplayID](repeating: 0, count: Int(count))
        CGGetActiveDisplayList(count, &ids, &count)
        let main = CGMainDisplayID()
        return ids.prefix(Int(count)).map { DesktopSnapshot.Display(id: $0, frame: rect(CGDisplayBounds($0)), isMain: $0 == main) }
    }

    private static func windows() -> [DesktopSnapshot.Window] {
        let all = CGWindowListCopyWindowInfo([.optionAll], kCGNullWindowID) as? [[String: Any]] ?? []
        return all.compactMap { window in
            guard (window[kCGWindowLayer as String] as? Int) == 0,
                  let id = window[kCGWindowNumber as String] as? Int,
                  let pid = window[kCGWindowOwnerPID as String] as? Int32,
                  let bounds = window[kCGWindowBounds as String] as? NSDictionary,
                  let frame = CGRect(dictionaryRepresentation: bounds) else { return nil }
            return DesktopSnapshot.Window(
                id: id,
                pid: pid,
                owner: window[kCGWindowOwnerName as String] as? String ?? "?",
                frame: rect(frame),
                isOnScreen: window[kCGWindowIsOnscreen as String] as? Bool ?? false
            )
        }
    }

    // The dictionary keys are the window server's own: docs/research/spaces.md "The Space list is an array of per-display dictionaries".
    private static func displaySpaces() -> [DesktopSnapshot.DisplaySpaces] {
        guard SpaceCallsAreAvailable() else { return [] }
        let raw = CGSCopyManagedDisplaySpaces(CGSMainConnectionID()) as? [[String: Any]] ?? []
        return raw.map { display in
            let spaces = (display["Spaces"] as? [[String: Any]] ?? []).map(space)
            return DesktopSnapshot.DisplaySpaces(
                displayIdentifier: display["Display Identifier"] as? String ?? "?",
                currentSpace: (display["Current Space"] as? [String: Any]).map(space)?.id ?? -1,
                spaces: spaces
            )
        }
    }

    private static func space(_ raw: [String: Any]) -> DesktopSnapshot.Space {
        DesktopSnapshot.Space(id: raw["ManagedSpaceID"] as? Int ?? -1, type: raw["type"] as? Int ?? -1)
    }

    private static func rect(_ rect: CGRect) -> DesktopSnapshot.Rect {
        DesktopSnapshot.Rect(x: rect.origin.x, y: rect.origin.y, width: rect.width, height: rect.height)
    }
}
#endif
