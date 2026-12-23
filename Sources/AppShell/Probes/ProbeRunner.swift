#if DEBUG
import AppKit
import SettingsUI
import Switcher

@MainActor
enum ProbeRunner {
    static func run(_ command: ProbeCommand) async {
        switch command {
        case .permissions(let request, let output):
            write(await PermissionProbe.run(request: request), to: output)
        case .desktopSnapshot(let earlier, let ignored, let output):
            write(DesktopSnapshotProbe.run(compareTo: earlier, ignoringProcesses: ignored.map { [$0] } ?? []), to: output)
        case .accessibilityOutline(let pid, let depth, let output):
            write(AccessibilityOutlineProbe.run(pid: pid, depth: depth), to: output)
        case .desktopModel(let output):
            write(await DesktopModelProbe.run(), to: output)
        case .doctor(let keyTap, let output):
            write(await DoctorProbe.run(keyTap: keyTap), to: output)
        case .dragWatch(let seconds, let output):
            write(await DragWatchProbe.run(seconds: seconds), to: output)
        case .dockHover, .switcherList, .pictureTimes, .commandTab, .switcherKeys:
            await runSwitcherProbe(command)
        case .settingsWindow, .windowCaptures, .windowWatch, .settingsFocus, .spaceNumber, .windowMove, .snap:
            await runWindowProbe(command)
        }
    }

    /// The probes for the window switcher and the Dock.
    private static func runSwitcherProbe(_ command: ProbeCommand) async {
        switch command {
        case .dockHover(let seconds, let output):
            write(await DockHoverProbe.run(seconds: seconds), to: output)
        case .switcherList(let output):
            write(await SwitcherListProbe.run(), to: output)
        case .pictureTimes(let output):
            write(await PictureTimesProbe.run(), to: output)
        case .commandTab(let step, let output):
            await CommandTabProbe.run(step: step) { write($0, to: output) }
        case .switcherKeys(let seconds, let output):
            write(await SwitcherKeysProbe.run(seconds: seconds), to: output)
        default:
            break
        }
    }

    /// The probes that put a window on screen or watch one.
    private static func runWindowProbe(_ command: ProbeCommand) async {
        switch command {
        case .settingsWindow(let page, let output):
            guard let known = SettingsPage(rawValue: page) else {
                let pages = SettingsPage.allCases.map(\.rawValue).joined(separator: ", ")
                return write(SettingsWindowProbe.Result(page: page, errors: ["unknown page, use one of: \(pages)"]), to: output)
            }
            write(await SettingsWindowProbe.run(page: known, capturePath: output + ".png"), to: output)
        case .windowCaptures(let folder, let output):
            write(await SettingsWindowProbe.captureEveryPage(into: URL(fileURLWithPath: folder)), to: output)
        case .windowWatch(let bundleID, let seconds, let folder, let output):
            write(await WindowWatchProbe.run(bundleID: bundleID, seconds: seconds, folder: URL(fileURLWithPath: folder)), to: output)
        case .settingsFocus(let seconds, let folder, let output):
            write(await SettingsFocusProbe.run(seconds: seconds, folder: URL(fileURLWithPath: folder)), to: output)
        case .spaceNumber(let output):
            write(await SpaceNumberProbe.run(capturePath: output + ".png"), to: output)
        case .windowMove(let pid, let output):
            write(await WindowMoveProbe.run(pid: pid, capturePath: output + ".png"), to: output)
        case .snap(let windowID, let output):
            write(await SnapProbe.run(windowID: windowID), to: output)
        default:
            break
        }
    }

    private static func write(_ result: some Encodable, to path: String) {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        do {
            try encoder.encode(result).write(to: URL(fileURLWithPath: path))
        } catch {
            FileHandle.standardError.write(Data("probe: could not write \(path): \(error)\n".utf8))
        }
    }
}
#endif
