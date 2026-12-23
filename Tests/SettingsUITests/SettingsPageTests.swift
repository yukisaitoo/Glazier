import SettingsUI
import Testing

@Suite struct SettingsPageTests {
    @Test func theSidebarGroupsHoldEveryPageOnceInOrder() {
        #expect(SettingsPage.groups.flatMap(\.self) == SettingsPage.allCases)
    }
}
