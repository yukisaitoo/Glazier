#if DEBUG
import Foundation

/// The run of one probe: the facts about it that go into its result. Make it before the probe starts: it takes the picture
/// of the desktop that the end is compared with.
@MainActor
struct ProbeRun {
    /// Goes into the result under `run`.
    struct Facts: Encodable {
        let commit: String
        let macOS: String
        let date: Date
        let arguments: [String]
        let seconds: Double
        /// What is different on the desktop from before the run. Whatever the owner did meanwhile is in it too.
        let changedOnTheDesktop: [String]
    }

    private let began = Date()
    private let before = DesktopSnapshotReader.read()

    func facts() -> Facts {
        Facts(
            commit: Bundle.main.infoDictionary?["GitCommitHash"] as? String ?? "not bundled",
            macOS: ProcessInfo.processInfo.operatingSystemVersionString, date: began, arguments: Array(CommandLine.arguments.dropFirst()),
            seconds: Date().timeIntervalSince(began),
            changedOnTheDesktop: DesktopSnapshotReader.read().differences(from: before))
    }
}

/// A probe's result with the facts of its run beside its own fields.
struct ProbeResult<Result: Encodable>: Encodable {
    let result: Result
    let run: ProbeRun.Facts

    private enum CodingKeys: String, CodingKey {
        case run
    }

    func encode(to encoder: any Encoder) throws {
        try result.encode(to: encoder)
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(run, forKey: .run)
    }
}
#endif
