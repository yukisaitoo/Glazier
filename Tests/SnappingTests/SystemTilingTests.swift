@testable import Snapping
import Testing

@Suite struct SystemTilingTests {
    @Test func aKeyThatWasNeverWrittenCountsAsOn() {
        #expect(SystemTiling.isOn { _ in nil })
        #expect(SystemTiling.isOn { $0 == "EnableTilingByEdgeDrag" ? false : nil })
    }

    @Test func itIsOffOnlyWhenBothEdgesAreOff() {
        #expect(!SystemTiling.isOn { _ in false })
        #expect(SystemTiling.isOn { $0 == "EnableTopTilingByEdgeDrag" })
    }
}
