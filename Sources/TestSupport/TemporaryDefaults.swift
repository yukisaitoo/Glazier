import Foundation

public enum TemporaryDefaults {
    /// An empty preferences domain for one test. Tests run in parallel, so its name is that of the test that asks.
    public static func empty(for test: String = #function, in file: String = #fileID) throws -> UserDefaults {
        let name = "\(file)-\(test)".replacing(/[\/.]/, with: "-")
        // A suite name that is an absolute path is stored at that path, not in the user's Preferences folder.
        // See docs/research/ui-and-build.md "A suite name that is an absolute path is stored at that path".
        let suite = FileManager.default.temporaryDirectory.appending(path: "GlazierTests/\(name)").path
        guard let defaults = UserDefaults(suiteName: suite) else { throw CocoaError(.fileWriteUnknown) }
        defaults.removePersistentDomain(forName: suite)
        return defaults
    }
}
