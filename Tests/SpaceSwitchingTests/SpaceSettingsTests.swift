import Settings
import SpaceSwitching
import Testing
import TestSupport

@Suite struct SpaceSettingsTests {
    @Test func theSpaceNumberIsOffUntilTurnedOn() throws {
        let store = SettingsStore(defaults: try TemporaryDefaults.empty("SpaceSettingsTests.theSpaceNumberIsOffUntilTurnedOn"))
        #expect(!SpaceSettings(from: store).showsNumber)
    }

    @Test func everySettingIsReadBackAsWritten() throws {
        let defaults = try TemporaryDefaults.empty("SpaceSettingsTests.everySettingIsReadBackAsWritten")
        let written = SpaceSettings(isEnabled: true, isSmooth: true, overridesSwipe: true, detectsOverlays: false, showsNumber: true)
        written.write(to: SettingsStore(defaults: defaults))
        #expect(SpaceSettings(from: SettingsStore(defaults: defaults)) == written)
        #expect(defaults.bool(forKey: "spaces.showsNumber"))
    }
}
