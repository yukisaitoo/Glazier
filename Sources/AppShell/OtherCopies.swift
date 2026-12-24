import AppKit

/// The other running processes that have this app's bundle ID.
@MainActor
enum OtherCopies {
    /// `scripts/build.sh --test` sets this in the Info.plist of the test copy.
    static let testCopyKey = "GlazierTestCopy"

    /// Whether the app itself runs in another process. A test copy does not count: it runs beside the app in use, and
    /// the preview and most probes leave Command Tab alone. A probe that takes Command Tab is not seen here, so an app
    /// started during it switches Command Tab back on under it.
    static var includeTheApp: Bool {
        NSRunningApplication.runningApplications(withBundleIdentifier: Bundle.main.bundleIdentifier ?? "").contains { other in
            // An app that has quit can still be listed, with -1 for its process.
            guard other.processIdentifier > 0, other.processIdentifier != ProcessInfo.processInfo.processIdentifier else { return false }
            let isTestCopy = other.bundleURL.flatMap(Bundle.init(url:))?.object(forInfoDictionaryKey: testCopyKey) as? Bool
            return isTestCopy != true
        }
    }
}
