import Settings
@testable import Snapping
import Testing
import TestSupport

struct SnapSettingsTests {
    @Test func aNewUserHasEverythingOn() throws {
        let store = SettingsStore(defaults: try TemporaryDefaults.empty())
        #expect(SnapSettings(from: store) == SnapSettings(isEnabled: true, cyclesSizes: true, snapsOnDrag: true))
    }

    @Test func everySettingIsReadBackAsWritten() throws {
        let defaults = try TemporaryDefaults.empty()
        let both = [
            SnapSettings(isEnabled: true, cyclesSizes: false, snapsOnDrag: true),
            SnapSettings(isEnabled: false, cyclesSizes: true, snapsOnDrag: false)
        ]
        for written in both {
            written.write(to: SettingsStore(defaults: defaults))
            #expect(SnapSettings(from: SettingsStore(defaults: defaults)) == written)
        }
        #expect(defaults.object(forKey: "snapping.enabled") != nil)
        #expect(defaults.bool(forKey: "snapping.cyclesSizes"))
    }
}
