import Settings
@testable import Snapping
import Testing
import TestSupport

struct SnapSettingsTests {
    @Test func aRepeatedShortcutCyclesSizesUntilTurnedOff() throws {
        let store = SettingsStore(defaults: try TemporaryDefaults.empty("SnapSettingsTests.aRepeatedShortcutCyclesSizesUntilTurnedOff"))
        #expect(SnapSettings(from: store).cyclesSizes)
    }

    @Test func draggingToAnEdgeSnapsAndDraggingAwayRestoresUntilTurnedOff() throws {
        let store = SettingsStore(defaults: try TemporaryDefaults.empty("SnapSettingsTests.draggingToAnEdgeSnaps"))
        #expect(SnapSettings(from: store).snapsOnDrag)
        #expect(SnapSettings(from: store).restoresSizeOnDrag)
    }

    @Test func everySettingIsReadBackAsWritten() throws {
        let defaults = try TemporaryDefaults.empty("SnapSettingsTests.everySettingIsReadBackAsWritten")
        let both = [
            SnapSettings(isEnabled: true, cyclesSizes: false, snapsOnDrag: true, restoresSizeOnDrag: false),
            SnapSettings(isEnabled: false, cyclesSizes: true, snapsOnDrag: false, restoresSizeOnDrag: true)
        ]
        for written in both {
            written.write(to: SettingsStore(defaults: defaults))
            #expect(SnapSettings(from: SettingsStore(defaults: defaults)) == written)
        }
        #expect(defaults.object(forKey: "snapping.enabled") != nil)
        #expect(defaults.bool(forKey: "snapping.cyclesSizes"))
    }

    @Test func onlyASnapThatCouldNotBeDoneIsAFailure() {
        #expect(SnapOutcome.notSnappable.isFailure && SnapOutcome.noAnswer.isFailure)
        #expect(!SnapOutcome.placed(.zero).isFailure && !SnapOutcome.alreadyThere.isFailure && !SnapOutcome.missionControlIsUp.isFailure)
    }
}
