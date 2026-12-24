import CoreGraphics
import Testing
@testable import WindowTracking

struct TabGroupsTableTests {
    /// The last remaining member, so that a wrong pick is not hidden by the fallback to the first.
    private static let pickLast: TabGroupsTable.RepresentativePicker = { remaining, _ in remaining.last }

    private func table(_ wids: [CGWindowID], countOnly: Bool = false) -> TabGroupsTable {
        var table = TabGroupsTable()
        _ = table.form(wids, representative: wids[0], reason: "test", countOnly: countOnly, repPicker: Self.pickLast)
        return table
    }

    private func isCountOnly(_ table: TabGroupsTable, _ wid: CGWindowID) -> Bool {
        table.groupId(of: wid).map(table.countOnlyGroups.contains) ?? false
    }

    // MARK: - form

    @Test func aGroupTakesItsMembersOnceAndShowsItsRepresentative() {
        var table = TabGroupsTable()
        let formed = table.form([1, 2, 1], representative: 2, reason: "test", repPicker: Self.pickLast)
        #expect(formed.changed)
        #expect(table.siblingWids(of: 1) == [1, 2])
        #expect(table.isTabbed(1) && !table.isTabbed(2))
        #expect(table.activeTabSibling(of: 1) == 2 && table.activeTabSibling(of: 2) == nil)
    }

    @Test(arguments: [([1], 1), ([1, 1], 1), ([1, 2], 3)] as [([CGWindowID], CGWindowID)])
    func oneWindowOrAnOutsideRepresentativeMakesNoGroup(_ wids: [CGWindowID], _ representative: CGWindowID) {
        var table = TabGroupsTable()
        #expect(!table.form(wids, representative: representative, reason: "test", repPicker: Self.pickLast).changed)
        #expect(table == TabGroupsTable())
    }

    @Test func theSameMembersAgainKeepTheGroupAndItsId() {
        var table = table([1, 2, 3])
        let id = table.groupId(of: 1)
        let again = table.form([3, 2, 1], representative: 1, reason: "test", repPicker: Self.pickLast)
        #expect(!again.changed && again.logs.isEmpty)
        #expect(table.groupId(of: 1) == id)
        #expect(table.siblingWids(of: 1) == [3, 2, 1])
        #expect(table.form([1, 2, 3], representative: 2, reason: "test", repPicker: Self.pickLast).changed)
        #expect(!table.isTabbed(2) && table.groupId(of: 2) == id)
    }

    @Test func takingMembersShrinksOrDissolvesTheGroupTheyWereIn() {
        var table = table([1, 2, 3])
        _ = table.form([1, 9], representative: 9, reason: "test", repPicker: Self.pickLast)
        #expect(table.siblingWids(of: 1) == [1, 9])
        #expect(table.siblingWids(of: 2) == [2, 3])
        #expect(!table.isTabbed(3), "the group lost the tab it showed, so the picker chose")
        _ = table.form([2, 9], representative: 9, reason: "test", repPicker: Self.pickLast)
        #expect(table.siblingWids(of: 1) == nil && table.siblingWids(of: 3) == nil)
        #expect(table.membersByGroup.count == 1)
    }

    /// A count-only group is a guess. It becomes confirmed once, and a guess never takes that back.
    @Test func aGroupFormedOnTheTabCountStaysAGuessUntilSomethingConfirmsIt() {
        var guess = table([1, 2], countOnly: true)
        #expect(isCountOnly(guess, 1))
        _ = guess.form([1, 2, 3], representative: 1, reason: "test", countOnly: true, repPicker: Self.pickLast)
        #expect(isCountOnly(guess, 1), "a guess that grows by a guess")
        _ = guess.form([1, 2, 3], representative: 1, reason: "test", repPicker: Self.pickLast)
        #expect(!isCountOnly(guess, 1), "the same members, confirmed")
        _ = guess.form([1, 2], representative: 1, reason: "test", countOnly: true, repPicker: Self.pickLast)
        #expect(!isCountOnly(guess, 1), "it keeps members of a confirmed group")
        #expect(guess.countOnlyGroups.isEmpty)
    }
}
