#if DEBUG
import Foundation

/// A one-shot job the test copy of the app does and then quits:
/// `open -n -g -W "build/test/Glazier.app" --args --probe <name> --out <file> ...`.
/// The result is written to the file as JSON, because an app started through `open` has no terminal to print to.
struct ProbeCommand: Equatable {
    enum Kind: Equatable {
        case doctor(keyTap: Bool)
        case commandTab(step: String)
        case clickEvents(seconds: Int)
    }

    struct ArgumentError: Error, Equatable {
        let message: String
    }

    let kind: Kind
    let output: String

    /// Returns nil when the arguments ask for no probe.
    static func parse(_ arguments: [String]) throws(ArgumentError) -> ProbeCommand? {
        guard arguments.contains("--probe") else { return nil }
        guard let name = value(after: "--probe", in: arguments) else { throw ArgumentError(message: "--probe needs a name") }
        guard let output = value(after: "--out", in: arguments) else { throw ArgumentError(message: "--out <file> is required") }
        switch name {
        case "doctor":
            return ProbeCommand(kind: .doctor(keyTap: arguments.contains("--key-tap")), output: output)
        case "command-tab":
            guard let step = value(after: "--step", in: arguments) else { throw ArgumentError(message: "command-tab needs --step") }
            return ProbeCommand(kind: .commandTab(step: step), output: output)
        case "click-events":
            guard let seconds = value(after: "--seconds", in: arguments).flatMap(Int.init), seconds > 0 else {
                throw ArgumentError(message: "click-events needs --seconds")
            }
            return ProbeCommand(kind: .clickEvents(seconds: seconds), output: output)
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
