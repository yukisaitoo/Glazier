import AppKit
import Switcher

/// One row of the app exceptions list as the Window Switcher page shows it, and the changes the page makes to
/// the list.
struct AppExceptionRow: Identifiable, Equatable {
    let exception: AppException

    var id: String { exception.bundleIdentifier }

    /// What the exception does, in a few words, for the row's trailing edge.
    var summary: String {
        var parts: [String] = []
        if exception.isHiddenFromSwitcher { parts.append("Hidden") }
        switch exception.shortcutOff {
        case .always: parts.append("Command Tab off")
        case .inFullScreen: parts.append("Command Tab off in full screen")
        case .never: break
        }
        return parts.isEmpty ? "No exception" : parts.joined(separator: ", ")
    }

    /// The rows to list. An entry whose only rule is about Dock previews is kept in the list and not shown: the
    /// page has no control for that rule.
    static func rows(for exceptions: [AppException]) -> [AppExceptionRow] {
        exceptions.filter { $0.isHiddenFromSwitcher || $0.shortcutOff != .never || !$0.isLeftOutOfDockPreviews }.map(AppExceptionRow.init)
    }

    /// The list with an entry for `bundleID` at its end. An app that has an entry keeps the one it has.
    static func adding(_ bundleID: String, to exceptions: [AppException]) -> [AppException] {
        guard !bundleID.isEmpty, !exceptions.contains(where: { $0.bundleIdentifier == bundleID }) else { return exceptions }
        return exceptions + [AppException(bundleIdentifier: bundleID)]
    }

    static func removing(_ bundleID: String, from exceptions: [AppException]) -> [AppException] {
        exceptions.filter { $0.bundleIdentifier != bundleID }
    }

    /// The list with the entry for `bundleID` changed by `change`.
    static func changing(_ bundleID: String, in exceptions: [AppException], _ change: (inout AppException) -> Void) -> [AppException] {
        exceptions.map { entry in
            guard entry.bundleIdentifier == bundleID else { return entry }
            var changed = entry
            change(&changed)
            return changed
        }
    }

    /// The app's name as Finder shows it. An entry that stands for several apps, or for one that is not
    /// installed, is shown by its bundle ID.
    @MainActor var name: String {
        appURL.map { FileManager.default.displayName(atPath: $0.path).replacingOccurrences(of: ".app", with: "") } ?? id
    }

    @MainActor var icon: NSImage {
        appURL.map { NSWorkspace.shared.icon(forFile: $0.path) } ?? NSWorkspace.shared.icon(for: .applicationBundle)
    }

    @MainActor private var appURL: URL? { NSWorkspace.shared.urlForApplication(withBundleIdentifier: id) }
}
