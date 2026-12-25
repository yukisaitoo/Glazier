import CoreGraphics
import DesktopModel
@testable import Switcher
import Testing
import TestSupport

@Suite struct SwitcherSelectionTests {
    private func window(_ id: CGWindowID, rank: Int = 9, pid: pid_t = 500, x: CGFloat = 0, height: CGFloat = 600) -> DesktopWindow {
        .madeUp(id, processID: pid, frame: CGRect(x: x, y: 40, width: 800, height: height), focusRank: rank)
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

    @Test func afterAWindowIsClosedTheTileInItsPlaceIsSelected() {
        let list = [window(1, rank: 0), window(2), window(3)]
        var selection = opened(on: list)
        selection.commitToAction(in: list, closes: true, at: 10)
        selection.reconcile(with: [window(2), window(3)], hasFrontmostApp: true)
        #expect(selection.windowID == 2)
    }

    @Test func theNextTileIsTheSameWhicheverNewsComesFirst() {
        // The front app's window closes and the app focuses its other window. The focus can be heard first.
        let list = [window(10, rank: 0), window(11, rank: 1), window(20, rank: 2)]
        var removalFirst = opened(on: list), focusFirst = opened(on: list)
        removalFirst.commitToAction(in: list, closes: true, at: 10)
        focusFirst.commitToAction(in: list, closes: true, at: 10)
        removalFirst.reconcile(with: [window(11, rank: 1), window(20, rank: 2)], hasFrontmostApp: true)
        removalFirst.reconcile(with: [window(11, rank: 0), window(20, rank: 1)], hasFrontmostApp: true)
        focusFirst.reconcile(with: [window(10, rank: 1), window(11, rank: 0), window(20, rank: 2)], hasFrontmostApp: true)
        focusFirst.reconcile(with: [window(11, rank: 0), window(20, rank: 1)], hasFrontmostApp: true)
        #expect(removalFirst.windowID == 11)
        #expect(focusFirst.windowID == 11)
    }

    @Test func withNothingAfterItTheTileBeforeIsSelected() {
        let list = [window(1), window(2), window(3, rank: 0)]
        var selection = opened(on: list)
        selection.commitToAction(in: list, closes: true, at: 10)
        selection.reconcile(with: [window(1), window(2)], hasFrontmostApp: true)
        #expect(selection.windowID == 2)
    }

    @Test func closingOneTabHandsTheSelectionToTheTabThatNowShowsTheWindow() {
        let list = [window(1), window(2, rank: 0, x: 90), window(3)]
        var together = opened(on: list), late = opened(on: list)
        together.commitToAction(in: list, closes: true, at: 10)
        late.commitToAction(in: list, closes: true, at: 10)
        // Two tabs were left of three, or one, and then the window has no tab bar.
        let after = [window(1), window(3), window(8, x: 90, height: 572)]
        together.reconcile(with: after, hasFrontmostApp: true)
        #expect(together.windowID == 8)
        late.reconcile(with: [window(1), window(3)], hasFrontmostApp: true)
        #expect(late.windowID == 3)
        late.reconcile(with: after, hasFrontmostApp: true)
        #expect(late.windowID == 8)
    }

    /// Windows snapped to one place, or opened there by another app, are not the closed window's next tab.
    @Test func closingHandsTheSelectionToNoOtherWindow() {
        let list = [window(1, x: 90), window(2, rank: 0, x: 90), window(3)]
        var selection = opened(on: list)
        selection.commitToAction(in: list, closes: true, at: 10)
        selection.reconcile(with: [window(1, x: 90), window(3), window(7, pid: 9, x: 90), window(8, x: 30)], hasFrontmostApp: true)
        #expect(selection.windowID == 3)
    }

    /// W pressed again before the next tab is listed: what is selected then is another window.
    @Test func noCommandGoesToAnotherWindowBetweenTwoTabs() {
        let list = [window(1), window(2, rank: 0, x: 90), window(3)]
        var selection = opened(on: list)
        #expect(selection.mayAct(at: 10))
        selection.commitToAction(in: list, closes: true, at: 10)
        // The app may ask to save first, and then the window is still there to be told again.
        #expect(selection.mayAct(at: 10.1))
        selection.reconcile(with: [window(1), window(3)], hasFrontmostApp: true)
        #expect(!selection.mayAct(at: 10.3))
        #expect(selection.mayAct(at: 10.8), "the window had no other tab")
        selection.reconcile(with: [window(1), window(3), window(8, x: 90)], hasFrontmostApp: true)
        #expect(selection.windowID == 8 && selection.mayAct(at: 10.3))
    }

    @Test func aMoveByTheUserEndsTheWaitForTheNextTab() {
        let list = [window(1), window(2, rank: 0, x: 90), window(3)]
        var selection = opened(on: list)
        selection.commitToAction(in: list, closes: true, at: 10)
        selection.reconcile(with: [window(1), window(3)], hasFrontmostApp: true)
        selection.pick(0, in: [window(1), window(3)])
        selection.reconcile(with: [window(1), window(3), window(8, x: 90)], hasFrontmostApp: true)
        #expect(selection.windowID == 1)
    }

    @Test func aWindowThatGoesLeavesTheSelectionInItsPlace() {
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
