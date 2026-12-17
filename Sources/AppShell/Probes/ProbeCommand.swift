#if DEBUG
import Foundation

/// A one-shot check a dev build runs instead of starting the menu bar app:
/// `open -n -g -W "build/Glazier Dev.app" --args --probe <name> --out <file> ...`.
/// The result is written to the file as JSON, because an app started through `open` has no terminal to print to.
enum ProbeCommand: Equatable {
    case permissions(request: Bool, output: String)
    case windowMove(pid: Int32, output: String)
    case desktopSnapshot(compareTo: String?, ignoringProcess: Int32?, output: String)

    struct ArgumentError: Error, Equatable {
        let message: String
    }

    /// Returns nil when the arguments do not ask for a probe at all.
    static func parse(_ arguments: [String]) throws(ArgumentError) -> ProbeCommand? {
        guard let name = value(after: "--probe", in: arguments) else {
            if arguments.contains("--probe") { throw ArgumentError(message: "--probe needs a name") }
            return nil
        }
        guard let output = value(after: "--out", in: arguments) else { throw ArgumentError(message: "--out <file> is required") }
        switch name {
        case "permissions":
            return .permissions(request: arguments.contains("--request"), output: output)
        case "window-move":
            guard let pid = value(after: "--pid", in: arguments).flatMap(Int32.init) else {
                throw ArgumentError(message: "window-move needs --pid <process id>")
            }
            return .windowMove(pid: pid, output: output)
        case "desktop-snapshot":
            let ignored = value(after: "--ignore-pid", in: arguments).flatMap(Int32.init)
            return .desktopSnapshot(compareTo: value(after: "--compare-to", in: arguments), ignoringProcess: ignored, output: output)
        default:
            throw ArgumentError(message: "unknown probe \(name)")
        }
    }

    private static func value(after flag: String, in arguments: [String]) -> String? {
        guard let index = arguments.firstIndex(of: flag), index + 1 < arguments.count else { return nil }
        let value = arguments[index + 1]
        return value.hasPrefix("--") ? nil : value
    }
}
#endif
