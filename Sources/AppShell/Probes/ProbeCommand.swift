#if DEBUG
import Foundation
import SettingsUI

/// A one-shot job the test copy of the app does and then quits:
/// `open -n -g -W "build/test/Glazier.app" --args --probe <name> --out <file> ...`.
/// The result is written to the file as JSON, because an app started through `open` has no terminal to print to.
struct ProbeCommand: Equatable {
    enum Kind: Equatable {
        case permissions(request: Bool)
        case desktopSnapshot(compareTo: String?, ignoringProcess: Int32?)
        case desktopModel
        case doctor(keyTap: Bool)
        case switcher(SwitcherProbe)
        case window(WindowProbe)
    }

    /// The probes for the window switcher.
    enum SwitcherProbe: Equatable {
        case switcherList
        case pictureTimes
        case commandTab(step: String)
        case switcherKeys(seconds: Int)
    }

    /// The probes that put a window on screen or move one.
    enum WindowProbe: Equatable {
        case settingsWindow(page: SettingsPage)
        case windowCaptures(folder: String)
        /// `pid` is the fixture's, whose window it is.
        case snap(windowID: UInt32, pid: Int32)
    }

    struct ArgumentError: Error, Equatable {
        let message: String
    }

    let kind: Kind
    let output: String
    /// Whether to show a window only while nobody is using the Mac, and to stop when somebody comes back.
    var onlyWhenAway = false

    /// Returns nil when the arguments ask for no probe.
    static func parse(_ arguments: [String]) throws(ArgumentError) -> ProbeCommand? {
        guard arguments.contains("--probe") else { return nil }
        guard let name = value(after: "--probe", in: arguments) else { throw ArgumentError(message: "--probe needs a name") }
        guard let output = value(after: "--out", in: arguments) else { throw ArgumentError(message: "--out <file> is required") }
        return ProbeCommand(kind: try kind(named: name, arguments), output: output, onlyWhenAway: arguments.contains("--when-away"))
    }

    private static func kind(named name: String, _ arguments: [String]) throws(ArgumentError) -> Kind {
        switch name {
        case "permissions":
            return .permissions(request: arguments.contains("--request"))
        case "desktop-snapshot":
            return .desktopSnapshot(
                compareTo: try optional("--compare-to", in: arguments), ignoringProcess: try number("--ignore-pid", in: arguments))
        case "desktop-model":
            return .desktopModel
        case "doctor":
            return .doctor(keyTap: arguments.contains("--key-tap"))
        default:
            if let probe = try switcherProbe(named: name, arguments) { return .switcher(probe) }
            if let probe = try windowProbe(named: name, arguments) { return .window(probe) }
            throw ArgumentError(message: "unknown probe \(name)")
        }
    }

    private static func switcherProbe(named name: String, _ arguments: [String]) throws(ArgumentError) -> SwitcherProbe? {
        switch name {
        case "switcher-list": .switcherList
        case "picture-times": .pictureTimes
        case "command-tab": .commandTab(step: try optional("--step", in: arguments) ?? "state")
        case "switcher-keys": .switcherKeys(seconds: try number("--seconds", in: arguments) ?? 30)
        default: nil
        }
    }

    private static func windowProbe(named name: String, _ arguments: [String]) throws(ArgumentError) -> WindowProbe? {
        switch name {
        case "settings-window": .settingsWindow(page: try page(in: arguments))
        case "window-captures": .windowCaptures(folder: try required("--dir", for: name, in: arguments))
        case "snap":
            .snap(
                windowID: try requiredNumber("--window", for: name, in: arguments),
                pid: try requiredNumber("--pid", for: name, in: arguments))
        default: nil
        }
    }

    private static func page(in arguments: [String]) throws(ArgumentError) -> SettingsPage {
        guard let name = try optional("--page", in: arguments) else { return .general }
        guard let page = SettingsPage(rawValue: name) else {
            let pages = SettingsPage.allCases.map(\.rawValue).joined(separator: ", ")
            throw ArgumentError(message: "unknown page \(name), use one of: \(pages)")
        }
        return page
    }

    private static func required(_ flag: String, for name: String, in arguments: [String]) throws(ArgumentError) -> String {
        guard let value = try optional(flag, in: arguments) else { throw ArgumentError(message: "\(name) needs \(flag)") }
        return value
    }

    private static func requiredNumber<Number: LosslessStringConvertible>(
        _ flag: String, for name: String, in arguments: [String]
    ) throws(ArgumentError) -> Number {
        guard let number: Number = try number(flag, in: arguments) else { throw ArgumentError(message: "\(name) needs \(flag)") }
        return number
    }

    /// Nil when the flag was not given, so that the caller's default stands. One given wrong is an error: a default
    /// in its place would answer another question than the one asked.
    private static func number<Number: LosslessStringConvertible>(
        _ flag: String, in arguments: [String]
    ) throws(ArgumentError) -> Number? {
        guard let text = try optional(flag, in: arguments) else { return nil }
        guard let number = Number(text) else { throw ArgumentError(message: "\(flag) needs a number, not \(text)") }
        return number
    }

    /// Nil when the flag was not given. One with nothing after it is an error, as in `number`.
    private static func optional(_ flag: String, in arguments: [String]) throws(ArgumentError) -> String? {
        guard arguments.contains(flag) else { return nil }
        guard let value = value(after: flag, in: arguments) else { throw ArgumentError(message: "\(flag) needs a value") }
        return value
    }

    private static func value(after flag: String, in arguments: [String]) -> String? {
        guard let index = arguments.firstIndex(of: flag), index + 1 < arguments.count else { return nil }
        let value = arguments[index + 1]
        return value.hasPrefix("--") ? nil : value
    }
}
#endif
