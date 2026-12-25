import Actions
@testable import AppShell
import Carbon.HIToolbox
import Input
import Settings
import SettingsUI
import Testing

@Suite struct HotkeyPlanTests {
    private let every: Set<Action.Feature> = [.spaces, .snapping, .switcher]

    private func byDefault(_ action: Action) -> Shortcut? { action.shortcutKey.defaultValue }

    @Test func theSwitchersTwoShortcutsAreFixedHotkeys() {
        let table = HotkeyPlan.table(features: every, shortcut: byDefault)
        #expect(table.fixed == [
            "showSwitcher": Shortcut(keyCode: UInt32(kVK_Tab), modifiers: [.command]),
            "showSwitcherBackward": Shortcut(keyCode: UInt32(kVK_Tab), modifiers: [.command, .shift])
        ])
        #expect(Set(table.shortcuts.keys) == Set(Action.changeable.map(\.rawValue)))
    }

    @Test func aFeatureThatIsLeftOutHasNoHotkey() {
        let snappingOnly = HotkeyPlan.table(features: [.snapping], shortcut: byDefault)
        #expect(Set(snappingOnly.shortcuts.keys) == ["leftHalf", "rightHalf", "topHalf", "bottomHalf", "fillScreen"])
    }

    @Test func theTableHoldsTheUsersShortcutsAndNoneForAnActionWithout() {
        let own = Shortcut(keyCode: UInt32(kVK_ANSI_F), modifiers: [.command])
        let table = HotkeyPlan.table(features: every) { action in
            switch action {
            case .fillScreen: own
            case .leftHalf: nil
            default: byDefault(action)
            }
        }
        #expect(table.shortcuts["fillScreen"] == own)
        #expect(table.shortcuts["leftHalf"] == nil)
        #expect(table.shortcuts["rightHalf"] == byDefault(.rightHalf))
    }

    @Test func onlyTheSwitchersActionsHaveAFixedTitle() {
        #expect(HotkeyPlan.fixedTitles
            == ["showSwitcher": Action.showSwitcher.title, "showSwitcherBackward": Action.showSwitcherBackward.title])
    }

    /// The rows as the app shows them, with the user's own shortcuts in `own`.
    private func rows(
        _ features: Set<Action.Feature>, own: [Action: Shortcut] = [:], systemShortcuts: Set<Shortcut> = [],
        failures: [String: HotkeyRegistry.Failure] = [:]
    ) -> [SettingsModel.ShortcutRow] {
        let shortcut = { (action: Action) in own[action] ?? byDefault(action) }
        return HotkeyPlan.rows(
            HotkeyPlan.table(features: features, shortcut: shortcut), systemShortcuts: systemShortcuts, failures: failures,
            shortcut: shortcut)
    }

    private func advice(for action: Action, in rows: [SettingsModel.ShortcutRow]) -> String? {
        rows.first { $0.id == action.rawValue }?.advice
    }

    @Test(arguments: [[], [.spaces, .snapping, .switcher]] as [Set<Action.Feature>])
    func eachFeaturesPageHasItsShortcutsWhetherItIsOnOrNot(features: Set<Action.Feature>) {
        let rows = rows(features)
        let ids = { (page: SettingsPage) in rows.filter { $0.page == page }.map(\.id) }
        #expect(ids(.windowSnapping) == ["leftHalf", "rightHalf", "topHalf", "bottomHalf", "fillScreen"])
        #expect(ids(.spaces) == ["previousSpace", "nextSpace"])
        #expect(ids(.windowSwitcher) == ["showSwitcher"])
        #expect(rows.count == Action.changeable.count + 1)
        #expect(rows.first { $0.id == "fillScreen" }?.shortcut == byDefault(.fillScreen))
        #expect(rows.allSatisfy { $0.advice == nil })
    }

    @Test func onlyCommandTabIsShownWithoutAWayToChangeIt() {
        let fixed = rows(every).filter { !$0.fixedKeys.isEmpty }
        #expect(fixed.map(\.fixedKeys) == [[Shortcut(keyCode: UInt32(kVK_Tab), modifiers: [.command])]])
    }

    @Test func twoActionsOnOneShortcutNameEachOtherWhileBothFeaturesAreOn() throws {
        let own = [Action.nextSpace: try #require(byDefault(.leftHalf))]
        let both = rows(every, own: own)
        #expect(advice(for: .nextSpace, in: both) == "“Move window to the left half” uses this shortcut too. Change one of them.")
        #expect(advice(for: .leftHalf, in: both) == "“Move right a Space” uses this shortcut too. Change one of them.")
        #expect(rows([.spaces, .switcher], own: own).allSatisfy { $0.advice == nil })
    }

    @Test func commandTabIsKeptForTheSwitcherWhileThatIsOn() {
        let own = [Action.nextSpace: Shortcut(keyCode: UInt32(kVK_Tab), modifiers: [.command])]
        #expect(advice(for: .nextSpace, in: rows(every, own: own))
            == "“Show the window switcher” always uses this shortcut. Choose another.")
        #expect(advice(for: .nextSpace, in: rows([.spaces, .snapping], own: own)) == nil)
    }

    @Test func whatMacOSUsesOrTurnsDownIsToldOnItsRow() throws {
        let left = try #require(byDefault(.previousSpace))
        let used = rows(every, systemShortcuts: [left])
        #expect(advice(for: .previousSpace, in: used)?.hasPrefix("macOS also uses this shortcut.") == true)
        let claimed = rows(every, systemShortcuts: [left], failures: ["previousSpace": .claimedByAnotherApp])
        #expect(advice(for: .previousSpace, in: claimed)?.hasPrefix("Another app uses this shortcut.") == true)
        #expect(claimed.filter { $0.advice != nil }.count == 1)
    }
}
