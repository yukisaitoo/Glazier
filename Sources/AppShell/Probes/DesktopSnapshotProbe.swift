#if DEBUG
import AppKit
import PrivateAPI

/// Reads a `DesktopSnapshot` from the live system. Read-only: it changes nothing and shows nothing.
@MainActor
enum DesktopSnapshotProbe {
    struct Result: Encodable {
        var snapshot: DesktopSnapshot
        /// Nil when no earlier snapshot was given to compare against.
        var differences: [String]?
    }

    static func run(compareTo earlierPath: String?, ignoringProcesses: Set<Int32>) -> Result {
        let snapshot = DesktopSnapshot(displays: displays(), displaySpaces: displaySpaces(), windows: windows(), frontmost: frontmost())
        guard let earlierPath else { return Result(snapshot: snapshot) }
        guard let data = FileManager.default.contents(atPath: earlierPath),
              let earlier = try? JSONDecoder().decode(EarlierResult.self, from: data) else {
            return Result(snapshot: snapshot, differences: ["could not read the earlier snapshot at \(earlierPath)"])
        }
        return Result(snapshot: snapshot, differences: snapshot.differences(from: earlier.snapshot, ignoringProcesses: ignoringProcesses))
    }

    private struct EarlierResult: Decodable {
        var snapshot: DesktopSnapshot
    }

    private static func frontmost() -> String {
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
