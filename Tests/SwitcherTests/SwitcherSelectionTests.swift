import CoreGraphics
import DesktopModel
@testable import Switcher
import Testing

@Suite struct SwitcherSelectionTests {
    private func window(_ id: CGWindowID, rank: Int = 9, tabs: [CGWindowID] = []) -> DesktopWindow {
        DesktopWindow(
            id: id, processID: 500, bundleIdentifier: nil, title: "", frame: nil, spaceIDs: [4], isMinimized: false,
            isFullscreen: false, isOfHiddenApp: false, isInactiveTab: false, focusRank: rank, tabSiblingIDs: tabs)
    }

    private func opened(on list: [DesktopWindow]) -> SwitcherSelection {
        var selection = SwitcherSelection()
        selection.reconcile(with: list, hasFrontmostApp: true)
        return selection
    }

    @Test func itOpensOnTheWindowTheUserIsOn() {
        let selection = opened(on: [window(1), window(2, rank: 0), window(3)])
        #expect(selection.index == 1)
        #expect(selection.windowID == 2)
        #expect(!selection.isUsersPick)
    }

    @Test func anEmptyListHasNoSelection() {
        var selection = opened(on: [window(1)])
        selection.reconcile(with: [], hasFrontmostApp: true)
        #expect(selection == SwitcherSelection())
    }

    @Test func untilTheUserMovesItTheDefaultIsWorkedOutAgainOnEveryChange() {
        var selection = opened(on: [window(1, rank: 0), window(2)])
        // The window the user is really on is found a moment later.
        selection.reconcile(with: [window(1, rank: 1), window(2), window(3, rank: 0)], hasFrontmostApp: true)
        #expect(selection.windowID == 3)
    }

    @Test func aChoiceOfTheUsersFollowsItsWindowThroughAReorderedList() {
        let list = [window(1, rank: 0), window(2), window(3)]
        var selection = opened(on: list)
        selection.step(by: 1, in: list, isRepeat: false)
        #expect(selection.windowID == 2 && selection.isUsersPick)
        selection.reconcile(with: [window(7), window(1, rank: 0), window(3), window(2)], hasFrontmostApp: true)
        #expect(selection.index == 3)
        #expect(selection.windowID == 2)
    }

    @Test func steppingGoesAroundTheEnds() {
        let list = [window(1, rank: 0), window(2), window(3)]
        var selection = opened(on: list)
        selection.step(by: -1, in: list, isRepeat: false)
        #expect(selection.index == 2)
        selection.step(by: 1, in: list, isRepeat: false)
        #expect(selection.index == 0)
    }

    @Test func aHeldKeyStopsAtTheEnds() {
        let list = [window(1), window(2), window(3, rank: 0)]
        var selection = opened(on: list)
        selection.step(by: 1, in: list, isRepeat: true)
        #expect(selection.index == 2)
        selection.step(by: -1, in: list, isRepeat: true)
        selection.step(by: -1, in: list, isRepeat: true)
        selection.step(by: -1, in: list, isRepeat: true)
        #expect(selection.index == 0)
    }

    @Test func aStepThroughAListThatShrankStartsFromItsLastTile() {
        var selection = opened(on: [window(1), window(2), window(3, rank: 0)])
        // From 2, which is gone, it would go to 1.
        selection.step(by: -1, in: [window(1), window(2)], isRepeat: false)
        #expect(selection.index == 0)
    }

    @Test func aPickOutsideTheListIsIgnored() {
        let list = [window(1, rank: 0), window(2)]
        var selection = opened(on: list)
        selection.pick(5, in: list)
        #expect(selection.index == 0 && !selection.isUsersPick)
        selection.pick(1, in: list)
        #expect(selection.windowID == 2 && selection.isUsersPick)
    }

    @Test func afterAWindowIsClosedTheNextTileInherits() {
        let list = [window(1, rank: 0), window(2), window(3)]
        var selection = opened(on: list)
        selection.commitToAction(in: list, closesOneTab: false)
        selection.reconcile(with: [window(2), window(3)], hasFrontmostApp: true)
        #expect(selection.windowID == 2)
    }

    @Test func theHeirIsTheSameWhicheverNewsComesFirst() {
        // The front app's window closes and the app focuses its other window. The focus can be heard first.
        let list = [window(10, rank: 0), window(11, rank: 1), window(20, rank: 2)]
        var removalFirst = opened(on: list), focusFirst = opened(on: list)
        removalFirst.commitToAction(in: list, closesOneTab: false)
        focusFirst.commitToAction(in: list, closesOneTab: false)
        removalFirst.reconcile(with: [window(11, rank: 1), window(20, rank: 2)], hasFrontmostApp: true)
        removalFirst.reconcile(with: [window(11, rank: 0), window(20, rank: 1)], hasFrontmostApp: true)
        focusFirst.reconcile(with: [window(10, rank: 1), window(11, rank: 0), window(20, rank: 2)], hasFrontmostApp: true)
        focusFirst.reconcile(with: [window(11, rank: 0), window(20, rank: 1)], hasFrontmostApp: true)
        #expect(removalFirst.windowID == 11)
        #expect(focusFirst.windowID == 11)
    }

    @Test func withNothingAfterItTheTileBeforeInherits() {
        let list = [window(1), window(2), window(3, rank: 0)]
        var selection = opened(on: list)
        selection.commitToAction(in: list, closesOneTab: false)
        selection.reconcile(with: [window(1), window(2)], hasFrontmostApp: true)
        #expect(selection.windowID == 2)
    }

    /// Three windows go at once, as when their app quits. The tile now in the lost one's place would be 5 or 7.
    @Test func whenSeveralWindowsGoTheNearestOneLeftInherits() {
        let list = [window(1), window(2), window(3, rank: 0), window(4), window(5)]
        var selection = opened(on: list)
        selection.commitToAction(in: list, closesOneTab: false)
        selection.reconcile(with: [window(4), window(5)], hasFrontmostApp: true)
        #expect(selection.windowID == 4)
        let short = Array(list.prefix(3))
        selection = opened(on: short)
        selection.commitToAction(in: short, closesOneTab: false)
        selection.reconcile(with: [window(1), window(2), window(7)], hasFrontmostApp: true)
        #expect(selection.windowID == 2)
    }

    @Test func closingOneTabHandsTheSelectionToTheTabThatNowShowsTheWindow() {
        let list = [window(1), window(2, rank: 0, tabs: [2, 8, 9]), window(3)]
        var selection = opened(on: list)
        selection.commitToAction(in: list, closesOneTab: true)
        selection.reconcile(with: [window(1), window(3), window(8, tabs: [8, 9])], hasFrontmostApp: true)
        #expect(selection.windowID == 8)
    }

    @Test func minimisingAWindowWithTabsDoesNotHandItToATab() {
        let list = [window(1), window(2, rank: 0, tabs: [2, 8]), window(3)]
        var selection = opened(on: list)
        selection.commitToAction(in: list, closesOneTab: false)
        selection.reconcile(with: [window(1), window(3), window(8)], hasFrontmostApp: true)
        #expect(selection.windowID == 3)
    }

    @Test func aMoveByTheUserForgetsTheHeirs() {
        let list = [window(1, rank: 0), window(2), window(3)]
        var selection = opened(on: list)
        selection.commitToAction(in: list, closesOneTab: false)
        selection.step(by: 1, in: list, isRepeat: false)
        selection.step(by: -1, in: list, isRepeat: false)
        // Window 1 is selected again and goes. What was noted for it was forgotten, so the tile in its place is selected.
        selection.reconcile(with: [window(7), window(2), window(3)], hasFrontmostApp: true)
        #expect(selection.windowID == 7)
    }

    @Test func aWindowThatGoesWithNoHeirsLeavesTheSelectionInItsPlace() {
        let list = [window(1), window(2), window(3)]
        var selection = opened(on: list)
        selection.pick(1, in: list)
        selection.reconcile(with: [window(1), window(3)], hasFrontmostApp: true)
        #expect(selection.index == 1 && selection.windowID == 3)
    }

    @Test func withNoAppInFrontItOpensOnTheFirstTile() {
        var selection = SwitcherSelection()
        selection.reconcile(with: [window(1), window(2, rank: 0)], hasFrontmostApp: false)
        #expect(selection.index == 0)
    }
}
