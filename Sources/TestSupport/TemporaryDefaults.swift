import Foundation

public enum TemporaryDefaults {
    /// An empty preferences domain for one test. Tests run in parallel, so `name` must be the test's own.
    public static func empty(_ name: String) throws -> UserDefaults {
        // A suite name that is an absolute path is stored at that path, not in the user's Preferences folder.
        // See docs/research/ui-and-build.md "A suite name that is an absolute path is stored at that path".
        let suite = FileManager.default.temporaryDirectory.appending(path: "GlazierTests/\(name)").path
        guard let defaults = UserDefaults(suiteName: suite) else { throw CocoaError(.fileWriteUnknown) }
        defaults.removePersistentDomain(forName: suite)
        return defaults
    }
}
