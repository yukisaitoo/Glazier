@testable import AppShell
import Testing

@Suite struct ProbeCommandTests {
    @Test func ordinaryLaunchIsNotAProbe() throws {
        #expect(try ProbeCommand.parse(["Glazier"]) == nil)
        #expect(try ProbeCommand.parse(["Glazier", "-NSDocumentRevisionsDebugMode", "YES"]) == nil)
    }

    @Test func parsesPermissions() throws {
        #expect(try ProbeCommand.parse(["Glazier", "--probe", "permissions", "--out", "/tmp/a.json"])
            == .permissions(request: false, output: "/tmp/a.json"))
        #expect(try ProbeCommand.parse(["Glazier", "--probe", "permissions", "--request", "--out", "/tmp/a.json"])
            == .permissions(request: true, output: "/tmp/a.json"))
    }

    @Test func parsesWindowMove() throws {
        #expect(try ProbeCommand.parse(["Glazier", "--probe", "window-move", "--pid", "123", "--out", "/tmp/a.json"])
            == .windowMove(pid: 123, output: "/tmp/a.json"))
    }

    @Test func parsesSnap() throws {
        #expect(try ProbeCommand.parse(["Glazier", "--probe", "snap", "--window", "4711", "--out", "/tmp/a.json"])
            == .snap(windowID: 4711, output: "/tmp/a.json"))
    }

    @Test func parsesDragWatch() throws {
        #expect(try ProbeCommand.parse(["Glazier", "--probe", "drag-watch", "--out", "/tmp/a.json"])
            == .dragWatch(seconds: 20, output: "/tmp/a.json"))
        #expect(try ProbeCommand.parse(["Glazier", "--probe", "drag-watch", "--seconds", "8", "--out", "/tmp/a.json"])
            == .dragWatch(seconds: 8, output: "/tmp/a.json"))
    }

    @Test func parsesSwitcherList() throws {
        #expect(try ProbeCommand.parse(["Glazier", "--probe", "switcher-list", "--out", "/tmp/a.json"])
            == .switcherList(output: "/tmp/a.json"))
    }

    @Test func parsesPictureTimes() throws {
        #expect(try ProbeCommand.parse(["Glazier", "--probe", "picture-times", "--out", "/tmp/a.json"])
            == .pictureTimes(output: "/tmp/a.json"))
    }

    @Test func parsesCommandTab() throws {
        #expect(try ProbeCommand.parse(["Glazier", "--probe", "command-tab", "--out", "/tmp/a.json"])
            == .commandTab(step: "state", output: "/tmp/a.json"))
        #expect(try ProbeCommand.parse(["Glazier", "--probe", "command-tab", "--step", "take-quit", "--out", "/tmp/a.json"])
            == .commandTab(step: "take-quit", output: "/tmp/a.json"))
    }

    @Test func parsesSwitcherKeys() throws {
        #expect(try ProbeCommand.parse(["Glazier", "--probe", "switcher-keys", "--seconds", "12", "--out", "/tmp/a.json"])
            == .switcherKeys(seconds: 12, output: "/tmp/a.json"))
    }

    @Test func parsesDockHover() throws {
        #expect(try ProbeCommand.parse(["Glazier", "--probe", "dock-hover", "--out", "/tmp/a.json"])
            == .dockHover(seconds: 25, output: "/tmp/a.json"))
        #expect(try ProbeCommand.parse(["Glazier", "--probe", "dock-hover", "--seconds", "8", "--out", "/tmp/a.json"])
            == .dockHover(seconds: 8, output: "/tmp/a.json"))
    }

    @Test func parsesDesktopSnapshot() throws {
        #expect(try ProbeCommand.parse(["Glazier", "--probe", "desktop-snapshot", "--out", "/tmp/a.json"])
            == .desktopSnapshot(compareTo: nil, ignoringProcess: nil, output: "/tmp/a.json"))
        let options = ["--compare-to", "/tmp/b.json", "--ignore-pid", "7", "--out", "/tmp/a.json"]
        let compared = ["Glazier", "--probe", "desktop-snapshot"] + options
        #expect(try ProbeCommand.parse(compared) == .desktopSnapshot(compareTo: "/tmp/b.json", ignoringProcess: 7, output: "/tmp/a.json"))
    }

    @Test func parsesSettingsWindow() throws {
        let arguments = ["Glazier", "--probe", "settings-window", "--page", "shortcuts", "--out", "/tmp/a.json"]
        #expect(try ProbeCommand.parse(arguments) == .settingsWindow(page: "shortcuts", output: "/tmp/a.json"))
        let plain = ["Glazier", "--probe", "settings-window", "--out", "/tmp/a.json"]
        #expect(try ProbeCommand.parse(plain) == .settingsWindow(page: "general", output: "/tmp/a.json"))
    }

    @Test func parsesWindowCaptures() throws {
        let arguments = ["Glazier", "--probe", "window-captures", "--dir", "/tmp/shots", "--out", "/tmp/a.json"]
        #expect(try ProbeCommand.parse(arguments) == .windowCaptures(folder: "/tmp/shots", output: "/tmp/a.json"))
        #expect(throws: ProbeCommand.ArgumentError.self) {
            try ProbeCommand.parse(["Glazier", "--probe", "window-captures", "--out", "/tmp/a.json"])
        }
    }

    @Test func parsesWindowWatch() throws {
        let arguments = ["Glazier", "--probe", "window-watch", "--bundle-id", "com.example.App", "--dir", "/tmp/w", "--out", "/tmp/a.json"]
        let watch = ProbeCommand.windowWatch(bundleID: "com.example.App", seconds: 12, folder: "/tmp/w", output: "/tmp/a.json")
        #expect(try ProbeCommand.parse(arguments) == watch)
        #expect(throws: ProbeCommand.ArgumentError.self) {
            try ProbeCommand.parse(["Glazier", "--probe", "window-watch", "--dir", "/tmp/w", "--out", "/tmp/a.json"])
        }
    }

    @Test func parsesSettingsFocus() throws {
        let arguments = ["Glazier", "--probe", "settings-focus", "--seconds", "9", "--dir", "/tmp/f", "--out", "/tmp/a.json"]
        #expect(try ProbeCommand.parse(arguments) == .settingsFocus(seconds: 9, folder: "/tmp/f", output: "/tmp/a.json"))
        #expect(throws: ProbeCommand.ArgumentError.self) {
            try ProbeCommand.parse(["Glazier", "--probe", "settings-focus", "--out", "/tmp/a.json"])
        }
    }

    @Test func parsesSpaceNumber() throws {
        let arguments = ["Glazier", "--probe", "space-number", "--out", "/tmp/a.json"]
        #expect(try ProbeCommand.parse(arguments) == .spaceNumber(output: "/tmp/a.json"))
    }

    @Test func parsesAccessibilityOutline() throws {
        let arguments = ["Glazier", "--probe", "accessibility-outline", "--pid", "42", "--depth", "6", "--out", "/tmp/a.json"]
        #expect(try ProbeCommand.parse(arguments) == .accessibilityOutline(pid: 42, depth: 6, output: "/tmp/a.json"))
        #expect(throws: ProbeCommand.ArgumentError.self) {
            try ProbeCommand.parse(["Glazier", "--probe", "accessibility-outline", "--out", "/tmp/a.json"])
        }
    }

    @Test func parsesDoctor() throws {
        let plain = ["Glazier", "--probe", "doctor", "--out", "/tmp/a.json"]
        #expect(try ProbeCommand.parse(plain) == .doctor(keyTap: false, output: "/tmp/a.json"))
        let withKeyTap = ["Glazier", "--probe", "doctor", "--key-tap", "--out", "/tmp/a.json"]
        #expect(try ProbeCommand.parse(withKeyTap) == .doctor(keyTap: true, output: "/tmp/a.json"))
    }

    @Test func parsesDesktopModel() throws {
        let parsed = try ProbeCommand.parse(["Glazier", "--probe", "desktop-model", "--out", "/tmp/a.json"])
        #expect(parsed == .desktopModel(output: "/tmp/a.json"))
    }

    @Test(arguments: [
        ["Glazier", "--probe"],
        ["Glazier", "--probe", "--out", "/tmp/a.json"],
        ["Glazier", "--probe", "permissions"],
        ["Glazier", "--probe", "window-move", "--out", "/tmp/a.json"],
        ["Glazier", "--probe", "window-move", "--pid", "abc", "--out", "/tmp/a.json"],
        ["Glazier", "--probe", "snap", "--out", "/tmp/a.json"],
        ["Glazier", "--probe", "nonsense", "--out", "/tmp/a.json"]
    ])
    func rejectsAMalformedProbe(arguments: [String]) {
        #expect(throws: ProbeCommand.ArgumentError.self) { try ProbeCommand.parse(arguments) }
    }
}
