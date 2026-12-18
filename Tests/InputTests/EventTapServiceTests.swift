import Input
import Testing

@MainActor
@Suite struct EventTapServiceTests {
    // Creating a real tap needs Accessibility and would sit in the user's input, so no test does. The live
    // check is the `doctor` probe.
    @Test func aNewServiceHasNoTaps() {
        let service = EventTapService()
        #expect(service.count == 0)
        service.removeAll()
        #expect(service.count == 0)
    }
}
