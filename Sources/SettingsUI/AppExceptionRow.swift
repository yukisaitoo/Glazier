import AppKit
import Switcher

/// One row of the app exceptions list as the Window Switcher page shows it, and the changes the page makes to
/// the list.
struct AppExceptionRow: Identifiable, Equatable {
    let exception: AppException

    var id: String { exception.bundleIdentifier }

    /// What the exception does, in a few words, for the row's trailing edge. All three rules in words would leave the
    /// app's name no room, so they are counted.
    var summary: String {
        switch (exception.isHiddenFromSwitcher, exception.ignoresCommandTab, exception.isLeftOutOfDockPreviews) {
        case (false, false, false): "Nothing set"
        case (true, false, false): "Not in switcher"
        case (false, true, false): "Gets Command Tab"
        case (false, false, true): "No Dock preview"
        case (true, true, false): "Not in switcher, gets Command Tab"
        case (true, false, true): "Not in switcher, no Dock preview"
        case (false, true, true): "Gets Command Tab, no Dock preview"
        case (true, true, true): "3 exceptions"
        }
    }

    static func rows(for exceptions: [AppException]) -> [AppExceptionRow] {
        exceptions.map(AppExceptionRow.init)
    }

    /// The list with an entry for `bundleID` at its end. An app that has an entry keeps the one it has.
    static func adding(_ bundleID: String, to exceptions: [AppException]) -> [AppException] {
        guard !bundleID.isEmpty, !exceptions.contains(where: { $0.bundleIdentifier == bundleID }) else { return exceptions }
        return exceptions + [AppException(bundleIdentifier: bundleID)]
    }

    static func removing(_ bundleID: String, from exceptions: [AppException]) -> [AppException] {
        exceptions.filter { $0.bundleIdentifier != bundleID }
    }

    /// The list with the built-in entries that were removed back in it. The built-in ones come first, in their own
    /// order, so that a list with nothing else in it is the built-in list again and is not stored. An entry the
    /// user changed or added stays as it is.
    static func restoringBuiltIn(in exceptions: [AppException]) -> [AppException] {
        let builtInIDs = Set(AppException.builtIn.map(\.bundleIdentifier))
        return AppException.builtIn.map { entry in exceptions.first { $0.bundleIdentifier == entry.bundleIdentifier } ?? entry }
            + exceptions.filter { !builtInIDs.contains($0.bundleIdentifier) }
    }

    static func lacksBuiltIn(_ exceptions: [AppException]) -> Bool {
        !Set(AppException.builtIn.map(\.bundleIdentifier)).isSubset(of: exceptions.map(\.bundleIdentifier))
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

    /// The app's name as Finder shows it, or else the name it is known by. An app the user added and has since
    /// removed from the Mac is shown by its bundle ID.
    @MainActor var name: String {
        guard let appURL else { return Self.knownNames[id] ?? id }
        return FileManager.default.displayName(atPath: appURL.path).replacingOccurrences(of: ".app", with: "")
    }

    /// The names of the apps on the built-in list that do not come with macOS. They are not kept in `AppException`,
    /// which is what gets stored and compared with that list.
    static let knownNames = [
        // Microsoft Remote Desktop until 2024. The bundle ID is still the old one.
        "com.microsoft.rdc.macos": "Windows App",
        "com.teamviewer.TeamViewer": "TeamViewer",
        "org.virtualbox.app.VirtualBoxVM": "VirtualBox",
        // The beginning of the bundle IDs of several apps, so it is never found as an installed one.
        "com.parallels.": "Parallels",
        "com.citrix.XenAppViewer": "Citrix XenApp Viewer",
        "com.citrix.receiver.icaviewer.mac": "Citrix Viewer",
        "com.nicesoftware.dcvviewer": "Amazon DCV",
        "com.vmware.fusion": "VMware Fusion",
        "com.utmapp.UTM": "UTM"
    ]

    @MainActor var icon: NSImage {
        appURL.map { NSWorkspace.shared.icon(forFile: $0.path) } ?? NSWorkspace.shared.icon(for: .applicationBundle)
    }

    @MainActor private var appURL: URL? { NSWorkspace.shared.urlForApplication(withBundleIdentifier: id) }
}
