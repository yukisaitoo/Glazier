import Actions
@testable import AppShell
import Carbon.HIToolbox
import Input
import Settings
import SettingsUI
import Switcher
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
        let withoutSwitcher = HotkeyPlan.table(features: [.spaces, .snapping], shortcut: byDefault)
        #expect(withoutSwitcher.fixed.isEmpty)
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

    @Test func anActionThatCanBeChangedHasARowThoughItsFeatureIsOff() {
        let rows = HotkeyPlan.rows(features: [.spaces], shortcut: byDefault)
        #expect(rows.map(\.id)
            == ["previousSpace", "nextSpace", "leftHalf", "rightHalf", "topHalf", "bottomHalf", "fillScreen"])
        #expect(rows.filter(\.isEnabled).map(\.id) == ["previousSpace", "nextSpace"])
        #expect(rows.last?.shortcut == byDefault(.fillScreen))
    }

    @Test func onlyTheSwitchersActionsHaveAFixedTitle() {
        #expect(HotkeyPlan.fixedTitles
            == ["showSwitcher": Action.showSwitcher.title, "showSwitcherBackward": Action.showSwitcherBackward.title])
    }

    /// The page as the app shows it, with the user's own shortcuts in `own`.
    private func page(
        _ features: Set<Action.Feature>, own: [Action: Shortcut] = [:], systemShortcuts: Set<Shortcut> = [],
        failures: [String: HotkeyRegistry.Failure] = [:]
    ) -> [SettingsModel.ShortcutRow] {
        let shortcut = { (action: Action) in own[action] ?? byDefault(action) }
        return HotkeyPlan.page(
            HotkeyPlan.table(features: features, shortcut: shortcut), features: features, systemShortcuts: systemShortcuts,
            failures: failures, shortcut: shortcut)
    }

    private func advice(for action: Action, in page: [SettingsModel.ShortcutRow]) -> String? {
        page.first { $0.id == action.rawValue }?.advice
    }

    @Test func thePageHasTheFeaturesInTheOrderOfTheSidebarAndTheSwitchersKeysLast() {
        let page = page(every)
        #expect(page.map(\.title) == [
            "Move window to the left half", "Move window to the right half", "Move window to the top half",
            "Move window to the bottom half", "Fill the screen", "Show the window switcher", "Move left a Space", "Move right a Space"
        ] + SwitcherKeyPolicy.listedKeys.map(\.title))
        #expect(page.map(\.group) == Array(repeating: "Window Snapping", count: 5) + ["Window Switcher", "Spaces", "Spaces"]
            + SwitcherKeyPolicy.listedKeys.map { _ in HotkeyPlan.inSwitcherTitle })
        #expect(page.allSatisfy { $0.advice == nil && $0.isEnabled })
    }

    @Test func onlyTheRowsOfAFeatureThatIsOnCanBeUsed() {
        let isOff = { (features: Set<Action.Feature>) in Set(self.page(features).filter { !$0.isEnabled }.map(\.group)) }
        #expect(isOff([.spaces, .switcher]) == ["Window Snapping"])
        #expect(isOff([.spaces]) == ["Window Snapping", "Window Switcher", HotkeyPlan.inSwitcherTitle])
    }

    @Test func twoActionsOnOneShortcutNameEachOtherWhileBothFeaturesAreOn() throws {
        let own = [Action.nextSpace: try #require(byDefault(.leftHalf))]
        let both = page(every, own: own)
        #expect(advice(for: .nextSpace, in: both) == "“Move window to the left half” uses this shortcut too. Change one of them.")
        #expect(advice(for: .leftHalf, in: both) == "“Move right a Space” uses this shortcut too. Change one of them.")
        #expect(page([.spaces, .switcher], own: own).allSatisfy { $0.advice == nil })
    }

    @Test func commandTabIsKeptForTheSwitcherWhileThatIsOn() {
        let own = [Action.nextSpace: Shortcut(keyCode: UInt32(kVK_Tab), modifiers: [.command])]
        #expect(advice(for: .nextSpace, in: page(every, own: own))
            == "“Show the window switcher” always uses this shortcut. Choose another.")
        #expect(advice(for: .nextSpace, in: page([.spaces, .snapping], own: own)) == nil)
    }

    @Test func whatMacOSUsesOrTurnsDownIsToldOnItsRow() throws {
        let left = try #require(byDefault(.previousSpace))
        let used = page(every, systemShortcuts: [left])
        #expect(advice(for: .previousSpace, in: used)?.hasPrefix("macOS also uses this shortcut.") == true)
        let claimed = page(every, systemShortcuts: [left], failures: ["previousSpace": .claimedByAnotherApp])
        #expect(advice(for: .previousSpace, in: claimed)?.hasPrefix("Another app uses this shortcut.") == true)
        #expect(claimed.filter { $0.advice != nil }.count == 1)
    }

    @Test func aFeaturesShortcutsGoUnderTheNameOfItsSettingsPage() {
        #expect(Action.Feature.spaces.title == SettingsPage.spaces.title)
        #expect(Action.Feature.snapping.title == SettingsPage.windowSnapping.title)
        #expect(Action.Feature.switcher.title == SettingsPage.windowSwitcher.title)
    }
}
