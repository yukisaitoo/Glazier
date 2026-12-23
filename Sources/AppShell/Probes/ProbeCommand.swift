#if DEBUG
import Foundation

/// A one-shot job the test copy of the app does and then quits:
/// `open -n -g -W "build/test/Glazier.app" --args --probe <name> --out <file> ...`.
/// The result is written to the file as JSON, because an app started through `open` has no terminal to print to.
enum ProbeCommand: Equatable {
    case permissions(request: Bool, output: String)
    case windowMove(pid: Int32, output: String)
    case snap(windowID: UInt32, output: String)
    case dragWatch(seconds: Int, output: String)
    case dockHover(seconds: Int, output: String)
    case desktopSnapshot(compareTo: String?, ignoringProcess: Int32?, output: String)
    case settingsWindow(page: String, output: String)
    case windowCaptures(folder: String, output: String)
    case spaceNumber(output: String)
    case windowWatch(bundleID: String, seconds: Int, folder: String, output: String)
    case settingsFocus(seconds: Int, folder: String, output: String)
    case doctor(keyTap: Bool, output: String)
    case desktopModel(output: String)
    case switcherList(output: String)
    case pictureTimes(output: String)
    case commandTab(step: String, output: String)
    case switcherKeys(seconds: Int, output: String)
    case accessibilityOutline(pid: Int32, depth: Int, output: String)

    struct ArgumentError: Error, Equatable {
        let message: String
    }

    /// Returns nil when the arguments ask for no probe.
    static func parse(_ arguments: [String]) throws(ArgumentError) -> ProbeCommand? {
        guard arguments.contains("--probe") else { return nil }
        guard let name = value(after: "--probe", in: arguments) else { throw ArgumentError(message: "--probe needs a name") }
        guard let output = value(after: "--out", in: arguments) else { throw ArgumentError(message: "--out <file> is required") }
        return try probe(named: name, arguments, output: output)
    }

    private static func probe(named name: String, _ arguments: [String], output: String) throws(ArgumentError) -> ProbeCommand {
        switch name {
        case "permissions":
            return .permissions(request: arguments.contains("--request"), output: output)
        case "window-move":
            return .windowMove(pid: try processID(for: name, in: arguments), output: output)
        case "desktop-snapshot":
            let ignored = value(after: "--ignore-pid", in: arguments).flatMap(Int32.init)
            return .desktopSnapshot(compareTo: value(after: "--compare-to", in: arguments), ignoringProcess: ignored, output: output)
        case "accessibility-outline":
            let depth = value(after: "--depth", in: arguments).flatMap(Int.init) ?? 4
            return .accessibilityOutline(pid: try processID(for: name, in: arguments), depth: depth, output: output)
        case "desktop-model":
            return .desktopModel(output: output)
        case "doctor":
            return .doctor(keyTap: arguments.contains("--key-tap"), output: output)
        case "settings-focus":
            let seconds = value(after: "--seconds", in: arguments).flatMap(Int.init) ?? 20
            return .settingsFocus(seconds: seconds, folder: try folder(for: name, in: arguments), output: output)
        case "drag-watch":
            return .dragWatch(seconds: value(after: "--seconds", in: arguments).flatMap(Int.init) ?? 20, output: output)
        default:
            return try switcherProbe(named: name, arguments, output: output)
        }
    }

    /// The probes for the window switcher and the Dock.
    private static func switcherProbe(named name: String, _ arguments: [String], output: String) throws(ArgumentError) -> ProbeCommand {
        switch name {
        case "dock-hover":
            return .dockHover(seconds: value(after: "--seconds", in: arguments).flatMap(Int.init) ?? 25, output: output)
        case "switcher-list":
            return .switcherList(output: output)
        case "picture-times":
            return .pictureTimes(output: output)
        case "command-tab":
            return .commandTab(step: value(after: "--step", in: arguments) ?? "state", output: output)
        case "switcher-keys":
            return .switcherKeys(seconds: value(after: "--seconds", in: arguments).flatMap(Int.init) ?? 30, output: output)
        default:
            return try windowProbe(named: name, arguments, output: output)
        }
    }

    /// The probes that show or look at a window.
    private static func windowProbe(named name: String, _ arguments: [String], output: String) throws(ArgumentError) -> ProbeCommand {
        switch name {
        case "settings-window":
            return .settingsWindow(page: value(after: "--page", in: arguments) ?? "general", output: output)
        case "window-watch":
            guard let bundleID = value(after: "--bundle-id", in: arguments), let folder = value(after: "--dir", in: arguments) else {
                throw ArgumentError(message: "window-watch needs --bundle-id <id> and --dir <folder>")
            }
            let seconds = value(after: "--seconds", in: arguments).flatMap(Int.init) ?? 12
            return .windowWatch(bundleID: bundleID, seconds: seconds, folder: folder, output: output)
        case "space-number":
            return .spaceNumber(output: output)
        case "snap":
            guard let windowID = value(after: "--window", in: arguments).flatMap(UInt32.init) else {
                throw ArgumentError(message: "snap needs --window <window id>")
            }
            return .snap(windowID: windowID, output: output)
        case "window-captures":
            guard let folder = value(after: "--dir", in: arguments) else {
                throw ArgumentError(message: "window-captures needs --dir <folder>")
            }
            return .windowCaptures(folder: folder, output: output)
        default:
            throw ArgumentError(message: "unknown probe \(name)")
        }
    }

    private static func processID(for name: String, in arguments: [String]) throws(ArgumentError) -> Int32 {
        guard let pid = value(after: "--pid", in: arguments).flatMap(Int32.init) else {
            throw ArgumentError(message: "\(name) needs --pid <process id>")
        }
        return pid
    }

    private static func folder(for name: String, in arguments: [String]) throws(ArgumentError) -> String {
        guard let folder = value(after: "--dir", in: arguments) else { throw ArgumentError(message: "\(name) needs --dir <folder>") }
        return folder
    }

    private static func value(after flag: String, in arguments: [String]) -> String? {
        guard let index = arguments.firstIndex(of: flag), index + 1 < arguments.count else { return nil }
        let value = arguments[index + 1]
        return value.hasPrefix("--") ? nil : value
    }
}
#endif
