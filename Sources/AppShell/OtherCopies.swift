import AppKit

/// The other running processes that have this app's bundle ID.
@MainActor
enum OtherCopies {
    /// `scripts/build.sh --test` sets this in the Info.plist of the test copy.
    static let testCopyKey = "GlazierTestCopy"

    /// Whether the app itself runs in another process. A test copy does not count: it only ever does a probe or
    /// the preview, which start no feature and leave Command Tab to whoever has it.
    static var includeTheApp: Bool {
        NSRunningApplication.runningApplications(withBundleIdentifier: Bundle.main.bundleIdentifier ?? "").contains { other in
            guard other.processIdentifier != ProcessInfo.processInfo.processIdentifier else { return false }
            let isTestCopy = other.bundleURL.flatMap(Bundle.init(url:))?.object(forInfoDictionaryKey: testCopyKey) as? Bool
            return isTestCopy != true
        }
    }
}
