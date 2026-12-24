@testable import AppShell
import Testing

@Suite struct ProbeCommandTests {
    /// What a probe's own arguments are read as.
    private func kind(_ arguments: String...) throws -> ProbeCommand.Kind? {
        try ProbeCommand.parse(["Glazier", "--probe"] + arguments + ["--out", "/tmp/a.json"])?.kind
    }

    @Test func ordinaryLaunchIsNotAProbe() throws {
        #expect(try ProbeCommand.parse(["Glazier"]) == nil)
        #expect(try ProbeCommand.parse(["Glazier", "-NSDocumentRevisionsDebugMode", "YES"]) == nil)
    }

    @Test func theResultGoesToTheFileGiven() throws {
        let parsed = try ProbeCommand.parse(["Glazier", "--probe", "desktop-model", "--out", "/tmp/a.json"])
        #expect(parsed == ProbeCommand(kind: .desktopModel, output: "/tmp/a.json"))
    }

    /// Without it a probe's window comes up in front of somebody who is using the Mac.
    @Test func aProbeWaitsForAnEmptyChairOnlyWhenAsked() throws {
        let arguments = ["Glazier", "--probe", "space-number", "--out", "/tmp/a.json"]
        #expect(try ProbeCommand.parse(arguments)?.onlyWhenAway == false)
        #expect(try ProbeCommand.parse(arguments + ["--when-away"])?.onlyWhenAway == true)
    }

    @Test func parsesPermissions() throws {
        #expect(try kind("permissions") == .permissions(request: false))
        #expect(try kind("permissions", "--request") == .permissions(request: true))
    }

    @Test func parsesDesktopSnapshot() throws {
        #expect(try kind("desktop-snapshot") == .desktopSnapshot(compareTo: nil, ignoringProcess: nil))
        #expect(try kind("desktop-snapshot", "--compare-to", "/tmp/b.json", "--ignore-pid", "7")
            == .desktopSnapshot(compareTo: "/tmp/b.json", ignoringProcess: 7))
    }

    @Test func parsesAccessibilityOutline() throws {
        #expect(try kind("accessibility-outline", "--pid", "42") == .accessibilityOutline(pid: 42, depth: 4))
        #expect(try kind("accessibility-outline", "--pid", "42", "--depth", "6") == .accessibilityOutline(pid: 42, depth: 6))
    }

    @Test func parsesDoctor() throws {
        #expect(try kind("doctor") == .doctor(keyTap: false))
        #expect(try kind("doctor", "--key-tap") == .doctor(keyTap: true))
    }

    @Test func parsesTheSwitcherAndDockProbes() throws {
        #expect(try kind("dock-hover") == .switcher(.dockHover(seconds: 25)))
        #expect(try kind("dock-hover", "--seconds", "8") == .switcher(.dockHover(seconds: 8)))
        #expect(try kind("switcher-list") == .switcher(.switcherList))
        #expect(try kind("picture-times") == .switcher(.pictureTimes))
        #expect(try kind("command-tab") == .switcher(.commandTab(step: "state")))
        #expect(try kind("command-tab", "--step", "take-quit") == .switcher(.commandTab(step: "take-quit")))
        #expect(try kind("switcher-keys") == .switcher(.switcherKeys(seconds: 30)))
        #expect(try kind("switcher-keys", "--seconds", "12") == .switcher(.switcherKeys(seconds: 12)))
    }

    @Test func parsesTheSettingsWindowProbes() throws {
        #expect(try kind("settings-window") == .window(.settingsWindow(page: .general)))
        #expect(try kind("settings-window", "--page", "shortcuts") == .window(.settingsWindow(page: .shortcuts)))
        #expect(try kind("window-captures", "--dir", "/tmp/w") == .window(.windowCaptures(folder: "/tmp/w")))
        #expect(try kind("settings-focus", "--dir", "/tmp/w") == .window(.settingsFocus(seconds: 20, folder: "/tmp/w")))
        #expect(try kind("settings-focus", "--seconds", "9", "--dir", "/tmp/w") == .window(.settingsFocus(seconds: 9, folder: "/tmp/w")))
    }

    @Test func parsesTheOtherWindowProbes() throws {
        #expect(try kind("window-watch", "--bundle-id", "com.example.App", "--dir", "/tmp/w")
            == .window(.windowWatch(bundleID: "com.example.App", seconds: 12, folder: "/tmp/w")))
        #expect(try kind("space-number") == .window(.spaceNumber))
        #expect(try kind("window-move", "--pid", "123") == .window(.windowMove(pid: 123)))
        #expect(try kind("snap", "--window", "4711", "--pid", "123") == .window(.snap(windowID: 4711, pid: 123)))
    }

    @Test(arguments: [
        [], ["--out", "/tmp/a.json"], ["permissions"], ["nonsense", "--out", "/tmp/a.json"], ["window-move", "--out", "/tmp/a.json"],
        ["window-move", "--pid", "abc", "--out", "/tmp/a.json"], ["snap", "--out", "/tmp/a.json"],
        ["accessibility-outline", "--out", "/tmp/a.json"], ["window-captures", "--out", "/tmp/a.json"],
        ["window-watch", "--dir", "/tmp/w", "--out", "/tmp/a.json"], ["window-watch", "--bundle-id", "com.a", "--out", "/tmp/a.json"],
        ["settings-focus", "--out", "/tmp/a.json"]
    ])
    func rejectsAMalformedProbe(arguments: [String]) {
        #expect(throws: ProbeCommand.ArgumentError.self) { try ProbeCommand.parse(["Glazier", "--probe"] + arguments) }
    }

    /// The default must not stand in for an argument that was given and is wrong.
    @Test(arguments: [
        ["settings-window", "--page", "snapping"], ["settings-window", "--page"], ["dock-hover", "--seconds", "8s"],
        ["snap", "--window", "4711"],
        ["dock-hover", "--seconds"], ["switcher-keys", "--seconds", "long"], ["settings-focus", "--dir", "/tmp/w", "--seconds", "x"],
        ["window-watch", "--bundle-id", "com.a", "--dir", "/tmp/w", "--seconds", "x"],
        ["accessibility-outline", "--pid", "42", "--depth", "deep"], ["desktop-snapshot", "--ignore-pid", "Finder"],
        ["desktop-snapshot", "--compare-to"], ["command-tab", "--step"]
    ])
    func rejectsAnOptionalArgumentGivenWrong(arguments: [String]) {
        #expect(throws: ProbeCommand.ArgumentError.self) {
            try ProbeCommand.parse(["Glazier", "--probe"] + arguments + ["--out", "/tmp/a.json"])
        }
    }
}
