import Foundation
import os

/// The fork's logging calls on top of the system log, so that its call sites read as they do there.
/// A line is built only when the system log collects its level. It collects debug lines only while something listens,
/// as `log stream --level debug` does, and keeps info lines in memory for minutes. Warnings and errors are written to
/// disk. See docs/research/ui-and-build.md "Notice lines last a day or two, info lines minutes".
/// Lines are public in the log, window titles included: they are how a fault in a release build is read back.
enum Logger {
    private static let osLog = OSLog(subsystem: Bundle.main.bundleIdentifier ?? "Glazier", category: "windows")
    private static let log = os.Logger(osLog)

    /// Callers use this to skip building an expensive line.
    static var debugEnabled: Bool { osLog.isEnabled(type: .debug) }

    static func debug(_ message: () -> Any?, file: String = #fileID, line: Int = #line) {
        guard osLog.isEnabled(type: .debug) else { return }
        let text = rendered(message, file, line)
        log.debug("\(text, privacy: .public)")
    }

    static func info(_ message: () -> Any?, file: String = #fileID, line: Int = #line) {
        guard osLog.isEnabled(type: .info) else { return }
        let text = rendered(message, file, line)
        log.info("\(text, privacy: .public)")
    }

    static func warning(_ message: () -> Any?, file: String = #fileID, line: Int = #line) {
        let text = rendered(message, file, line)
        log.notice("\(text, privacy: .public)")
    }

    static func error(_ message: () -> Any?, file: String = #fileID, line: Int = #line) {
        let text = rendered(message, file, line)
        log.error("\(text, privacy: .public)")
    }

    private static func rendered(_ message: () -> Any?, _ file: String, _ line: Int) -> String {
        "\((file as NSString).lastPathComponent):\(line) \(message() ?? "nil")"
    }
}
