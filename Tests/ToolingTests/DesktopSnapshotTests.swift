@testable import AppShell
import Testing

@Suite struct DesktopSnapshotTests {
    private typealias Rect = DesktopSnapshot.Rect

    private let builtIn = DesktopSnapshot.Display(id: 1, frame: Rect(x: 0, y: 0, width: 1280, height: 800), isMain: true)
    private let extra = DesktopSnapshot.Display(id: 9, frame: Rect(x: 1280, y: 0, width: 1280, height: 800), isMain: false)

    private var base: DesktopSnapshot {
        DesktopSnapshot(
            displays: [builtIn],
            displaySpaces: [.init(displayIdentifier: "A", currentSpace: 3, spaces: [.init(id: 3, type: 0), .init(id: 4, type: 0)])],
            windows: [
                .init(id: 10, pid: 100, owner: "Notes", frame: Rect(x: 10, y: 20, width: 600, height: 400), isOnScreen: true),
                .init(id: 11, pid: 200, owner: "Fixture", frame: Rect(x: 50, y: 50, width: 320, height: 220), isOnScreen: true)
            ],
            frontmost: "Notes (100)"
        )
    }

    @Test func identicalSnapshotsHaveNoDifferences() {
        #expect(base.differences(from: base).isEmpty)
    }

    @Test func reportsAMovedWindow() {
        var after = base
        after.windows[0].frame.x = 99
        #expect(after.differences(from: base) == ["window 10 of Notes moved or resized"])
    }

    @Test func leavesOutWindowsOfIgnoredProcesses() {
        var after = base
        after.windows[1].frame.x = 99
        after.windows.append(.init(id: 12, pid: 200, owner: "Fixture", frame: Rect(x: 0, y: 0, width: 1, height: 1), isOnScreen: true))
        #expect(after.differences(from: base, ignoringProcesses: [200]).isEmpty)
        #expect(after.differences(from: base).count == 2)
    }

    @Test func reportsWindowsThatAppearDisappearOrLeaveTheScreen() {
        var after = base
        after.windows.removeFirst()
        after.windows[0].isOnScreen = false
        after.windows.append(.init(id: 12, pid: 300, owner: "Mail", frame: Rect(x: 0, y: 0, width: 1, height: 1), isOnScreen: true))
        #expect(after.differences(from: base) == [
            "window 12 of Mail appeared",
            "window 10 of Notes disappeared",
            "window 11 of Fixture went off screen"
        ])
    }

    @Test func reportsAnAddedDisplayAndAChangeOfMainDisplay() {
        var after = base
        after.displays = [DesktopSnapshot.Display(id: 1, frame: builtIn.frame, isMain: false), extra]
        after.displays[1].isMain = true
        #expect(after.differences(from: base) == ["display 9 was added", "display 1 stopped being the main display"])
        #expect(base.differences(from: after) == ["display 9 was removed", "display 1 became the main display"])
    }

    @Test func reportsSpaceChangesOnlyForDisplaysPresentInBoth() {
        var after = base
        after.displaySpaces[0].currentSpace = 4
        after.displaySpaces[0].spaces.append(.init(id: 5, type: 4))
        after.displaySpaces.append(.init(displayIdentifier: "B", currentSpace: 7, spaces: [.init(id: 7, type: 0)]))
        #expect(after.differences(from: base) == [
            "the Space list of display A changed",
            "the current Space of display A changed"
        ])
    }

    @Test func reportsAChangeOfFrontApp() {
        var after = base
        after.frontmost = "Fixture (200)"
        #expect(after.differences(from: base) == ["front app changed from Notes (100) to Fixture (200)"])
    }
}
