import Settings
@testable import SpaceSwitching
import Testing
import TestSupport

@Suite struct SpaceSettingsTests {
    @Test func theSpaceNumberIsOffUntilTurnedOn() throws {
        let store = SettingsStore(defaults: try TemporaryDefaults.empty())
        #expect(!SpaceSettings(from: store).showsNumber)
    }

    @Test func everySettingIsReadBackAsWritten() throws {
        let defaults = try TemporaryDefaults.empty()
        let written = SpaceSettings(isEnabled: false, overridesSwipe: true, showsNumber: true)
        written.write(to: SettingsStore(defaults: defaults))
        #expect(SpaceSettings(from: SettingsStore(defaults: defaults)) == written)
        #expect(defaults.bool(forKey: "spaces.showsNumber"))
    }
}
