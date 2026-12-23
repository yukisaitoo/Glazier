import Actions
@testable import AppShell
import Carbon.HIToolbox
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

    @Test func aFeaturesShortcutsGoUnderTheNameOfItsSettingsPage() {
        #expect(Action.Feature.spaces.title == SettingsPage.spaces.title)
        #expect(Action.Feature.snapping.title == SettingsPage.windowSnapping.title)
        #expect(Action.Feature.switcher.title == SettingsPage.windowSwitcher.title)
    }
}
