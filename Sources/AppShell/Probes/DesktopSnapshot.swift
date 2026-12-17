#if DEBUG
import Foundation

/// What the desktop looks like at one moment: displays, Spaces, normal windows and the front app.
/// A live test takes one before and one after, and `differences` says what it disturbed.
struct DesktopSnapshot: Codable, Equatable {
    struct Rect: Codable, Equatable {
        var x, y, width, height: Double
    }

    struct Display: Codable, Equatable {
        var id: UInt32
        var frame: Rect
        var isMain: Bool
    }

    struct Space: Codable, Equatable {
        var id: Int
        /// 0 is an ordinary desktop Space and 4 is a full-screen Space, as the window server reports them.
        var type: Int
    }

    struct DisplaySpaces: Codable, Equatable {
        var displayIdentifier: String
        var currentSpace: Int
        var spaces: [Space]
    }

    struct Window: Codable, Equatable {
        var id: Int
        var pid: Int32
        var owner: String
        var frame: Rect
        var isOnScreen: Bool
    }

    var displays: [Display] = []
    var displaySpaces: [DisplaySpaces] = []
    var windows: [Window] = []
    var frontmost = ""

    /// What changed since `earlier`, one plain sentence per change. Windows owned by `ignoredProcesses`
    /// (the test's own fixture) are left out, so an empty answer means the test disturbed nothing else.
    func differences(from earlier: DesktopSnapshot, ignoringProcesses ignoredProcesses: Set<Int32> = []) -> [String] {
        displayDifferences(from: earlier) + spaceDifferences(from: earlier)
            + windowDifferences(from: earlier, ignoring: ignoredProcesses)
            + (frontmost == earlier.frontmost ? [] : ["front app changed from \(earlier.frontmost) to \(frontmost)"])
    }

    private func displayDifferences(from earlier: DesktopSnapshot) -> [String] {
        var changes: [String] = []
        let before = Dictionary(earlier.displays.map { ($0.id, $0) }) { first, _ in first }
        let after = Dictionary(displays.map { ($0.id, $0) }) { first, _ in first }
        for id in after.keys.sorted() where before[id] == nil { changes.append("display \(id) was added") }
        for id in before.keys.sorted() where after[id] == nil { changes.append("display \(id) was removed") }
        for id in after.keys.sorted() {
            guard let old = before[id], let new = after[id] else { continue }
            if old.frame != new.frame { changes.append("display \(id) moved or resized") }
            if old.isMain != new.isMain { changes.append("display \(id) \(new.isMain ? "became" : "stopped being") the main display") }
        }
        return changes
    }

    private func spaceDifferences(from earlier: DesktopSnapshot) -> [String] {
        var changes: [String] = []
        let before = Dictionary(earlier.displaySpaces.map { ($0.displayIdentifier, $0) }) { first, _ in first }
        let after = Dictionary(displaySpaces.map { ($0.displayIdentifier, $0) }) { first, _ in first }
        for identifier in after.keys.sorted() {
            guard let old = before[identifier], let new = after[identifier] else { continue }
            if old.spaces != new.spaces { changes.append("the Space list of display \(identifier) changed") }
            if old.currentSpace != new.currentSpace { changes.append("the current Space of display \(identifier) changed") }
        }
        return changes
    }

    private func windowDifferences(from earlier: DesktopSnapshot, ignoring ignoredProcesses: Set<Int32>) -> [String] {
        var changes: [String] = []
        let before = Dictionary(earlier.windows.filter { !ignoredProcesses.contains($0.pid) }.map { ($0.id, $0) }) { first, _ in first }
        let after = Dictionary(windows.filter { !ignoredProcesses.contains($0.pid) }.map { ($0.id, $0) }) { first, _ in first }
        for id in after.keys.sorted() where before[id] == nil { changes.append("window \(id) of \(after[id]?.owner ?? "?") appeared") }
        for id in before.keys.sorted() where after[id] == nil { changes.append("window \(id) of \(before[id]?.owner ?? "?") disappeared") }
        for id in after.keys.sorted() {
            guard let old = before[id], let new = after[id] else { continue }
            if old.frame != new.frame { changes.append("window \(id) of \(new.owner) moved or resized") }
            guard old.isOnScreen != new.isOnScreen else { continue }
            changes.append("window \(id) of \(new.owner) \(new.isOnScreen ? "came on" : "went off") screen")
        }
        return changes
    }
}
#endif
