import AppKit
@testable import SettingsUI
import Testing
import TestSupport

@MainActor
@Suite struct SettingsPageViewTests {
    @Test(arguments: SettingsPage.allCases)
    func everyPageDraws(page: SettingsPage) throws {
        let model = SettingsModel()
        model.page = page
        model.shortcutRows = [SettingsModel.ShortcutRow(id: "left", title: "Move left a Space", group: "Spaces", shortcut: nil)]
        let bitmap = try #require(OffscreenRenderer.render(SettingsPageView(model: model), size: CGSize(width: 520, height: 560)))
        #expect(bitmap.distinctColorCount(samplesPerAxis: 60) > 4)
    }
}
