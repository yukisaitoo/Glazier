@testable import AppShell
import CoreGraphics
import DesktopModel
import Testing

@Suite struct DesktopComparisonTests {
    private let spaces = DesktopSpaces(current: 4, visible: [4], all: [4, 44, 61])
    private let frame = CGRect(x: 100, y: 50, width: 800, height: 600)

    private func tracked(
        _ id: CGWindowID, frame: CGRect? = CGRect(x: 100, y: 50, width: 800, height: 600), isFullscreen: Bool = false
    ) -> DesktopWindow {
        DesktopWindow(
            id: id, processID: 500, bundleIdentifier: "com.example.notes", title: "Notes", frame: frame, spaceIDs: [4],
            isMinimized: false, isFullscreen: isFullscreen, isOfHiddenApp: false, isInactiveTab: false, focusRank: 0)
    }

    private func listed(
        _ id: CGWindowID, pid: pid_t = 500, frame: CGRect = CGRect(x: 100, y: 50, width: 800, height: 600), layer: Int = 0,
        alpha: Double = 1, isOnScreen: Bool = true, isOfRegularApp: Bool = true
    ) -> DesktopComparison.SystemWindow {
        .init(
            id: id, processID: pid, owner: "Notes", title: "Notes", frame: frame, layer: layer, alpha: alpha, isOnScreen: isOnScreen,
            isOfRegularApp: isOfRegularApp)
    }

    private func compare(_ model: [DesktopWindow], _ system: [DesktopComparison.SystemWindow], systemSpaces: DesktopSpaces? = nil)
        -> DesktopComparison {
        DesktopComparison(model: model, system: system, modelSpaces: spaces, systemSpaces: systemSpaces ?? spaces, ownProcess: 999)
    }

    @Test func theSameWindowsAndSpacesPass() {
        #expect(compare([tracked(10)], [listed(10)]).passed)
    }

    @Test func anOrdinaryWindowOnScreenThatIsNotTrackedIsAFault() {
        let comparison = compare([tracked(10)], [listed(10), listed(11)])
        #expect(comparison.untracked == [11])
        #expect(!comparison.passed)
    }

    @Test func whatTheTrackingLeavesOutOnPurposeIsNoFault() {
        let leftOut = [
            listed(11, layer: 25), listed(12, alpha: 0), listed(13, isOnScreen: false), listed(14, isOfRegularApp: false),
            listed(15, pid: 999)
        ]
        #expect(compare([tracked(10)], [listed(10)] + leftOut).passed)
    }

    @Test func aSheetIsNoFault() {
        var sheet = listed(11, frame: CGRect(x: 200, y: 80, width: 400, height: 200))
        sheet.parentID = 10
        #expect(compare([tracked(10)], [listed(10), sheet]).passed)
    }

    @Test func aFullScreenWindowsToolbarIsNoFaultAndAnotherWindowOverItIs() {
        let content = CGRect(x: 0, y: 122, width: 2560, height: 1318)
        let toolbar = listed(11, frame: CGRect(x: 0, y: 0, width: 2560, height: 158))
        let model = [tracked(10, frame: content, isFullscreen: true)]
        #expect(compare(model, [listed(10, frame: content), toolbar]).passed)
        #expect(compare(model, [listed(10, frame: content), listed(12)]).untracked == [12])
        #expect(compare([tracked(10, frame: content)], [listed(10, frame: content), toolbar]).untracked == [11])
    }

    @Test func aTrackedWindowTheSystemNoLongerListsIsAFault() {
        let comparison = compare([tracked(10), tracked(11)], [listed(10)])
        #expect(comparison.gone == [11])
        #expect(!comparison.passed)
    }

    @Test func aFrameMoreThanAPointOffIsAFaultOnlyOnScreen() {
        let moved = frame.offsetBy(dx: 3, dy: 0)
        #expect(compare([tracked(10)], [listed(10, frame: moved)]).misplaced == [10])
        #expect(compare([tracked(10)], [listed(10, frame: frame.offsetBy(dx: 1, dy: 1))]).passed)
        #expect(compare([tracked(10)], [listed(10, frame: moved, isOnScreen: false)]).passed)
        #expect(compare([tracked(10, frame: nil)], [listed(10)]).passed)
    }

    @Test func anyDifferenceInTheSpacesIsAFault() {
        let comparison = compare([tracked(10)], [listed(10)], systemSpaces: DesktopSpaces(current: 44, visible: [44], all: [4, 44, 61]))
        #expect(!comparison.spacesAgree)
        #expect(!comparison.passed)
    }
}
