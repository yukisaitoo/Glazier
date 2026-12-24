#if DEBUG
import AppKit

@MainActor
enum ProbeRunner {
    private struct Nothing: Encodable {}

    static func run(_ command: ProbeCommand) async {
        let output = command.output
        // The first use takes the picture of the desktop that the result is compared with.
        let run = ProbeRun.current
        if command.onlyWhenAway, !(await run.waitUntilAway()) { return write(Nothing(), to: output) }
        switch command.kind {
        case .permissions(let request):
            write(await PermissionProbe.run(request: request), to: output)
        case .desktopSnapshot(let earlier, let ignored):
            write(DesktopSnapshotProbe.run(compareTo: earlier, ignoringProcesses: ignored.map { [$0] } ?? []), to: output)
        case .accessibilityOutline(let pid, let depth):
            write(AccessibilityOutlineProbe.run(pid: pid, depth: depth), to: output)
        case .desktopModel:
            write(await DesktopModelProbe.run(), to: output)
        case .doctor(let keyTap):
            write(await DoctorProbe.run(keyTap: keyTap), to: output)
        case .switcher(let probe):
            await Self.run(probe, output: output)
        case .window(let probe):
            await Self.run(probe, output: output, untilOwnerIsBack: command.onlyWhenAway)
        }
    }

    private static func run(_ probe: ProbeCommand.SwitcherProbe, output: String) async {
        switch probe {
        case .dockHover(let seconds):
            write(await DockHoverProbe.run(seconds: seconds), to: output)
        case .switcherList:
            write(await SwitcherListProbe.run(), to: output)
        case .pictureTimes:
            write(await PictureTimesProbe.run(), to: output)
        case .commandTab(let step):
            await CommandTabProbe.run(step: step) { write($0, to: output) }
        case .switcherKeys(let seconds):
            write(await SwitcherKeysProbe.run(seconds: seconds), to: output)
        }
    }

    private static func run(_ probe: ProbeCommand.WindowProbe, output: String, untilOwnerIsBack: Bool) async {
        switch probe {
        case .settingsWindow(let page):
            write(await SettingsWindowProbe.run(page: page, capturePath: output + ".png", untilOwnerIsBack: untilOwnerIsBack), to: output)
        case .windowCaptures(let folder):
            let folder = URL(fileURLWithPath: folder)
            write(await SettingsWindowProbe.captureEveryPage(into: folder, untilOwnerIsBack: untilOwnerIsBack), to: output)
        case .windowWatch(let bundleID, let seconds, let folder):
            write(await WindowWatchProbe.run(bundleID: bundleID, seconds: seconds, folder: URL(fileURLWithPath: folder)), to: output)
        case .settingsFocus(let seconds, let folder):
            write(await SettingsFocusProbe.run(seconds: seconds, folder: URL(fileURLWithPath: folder)), to: output)
        case .spaceNumber:
            write(await SpaceNumberProbe.run(capturePath: output + ".png", untilOwnerIsBack: untilOwnerIsBack), to: output)
        case .windowMove(let pid):
            write(await WindowMoveProbe.run(pid: pid, capturePath: output + ".png", untilOwnerIsBack: untilOwnerIsBack), to: output)
        case .snap(let windowID, let pid):
            write(await SnapProbe.run(windowID: windowID, pid: pid, untilOwnerIsBack: untilOwnerIsBack), to: output)
        }
    }

    private static func write(_ result: some Encodable, to path: String) {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        encoder.dateEncodingStrategy = .iso8601
        ProbeRun.current.takeWindowAway()
        do {
            try encoder.encode(ProbeResult(result: result, run: ProbeRun.current.facts())).write(to: URL(fileURLWithPath: path))
        } catch {
            FileHandle.standardError.write(Data("probe: could not write \(path): \(error)\n".utf8))
        }
    }
}
#endif
