@testable import AppShell
import Permissions
import Testing

@Suite struct MenuBarItemTests {
    @Test(arguments: [PermissionStatus.granted, .notGranted])
    func untilTheFeaturesStartTheMenuOffersSetupAlone(screenRecording: PermissionStatus) {
        let offers = MenuBarItem.offers(hasStarted: false, screenRecording: screenRecording)
        #expect(offers.setup && !offers.screenRecording)
    }

    @Test func onceStartedTheMenuOffersScreenRecordingWhileThatIsMissing() {
        let missing = MenuBarItem.offers(hasStarted: true, screenRecording: .notGranted)
        #expect(!missing.setup && missing.screenRecording)
        let granted = MenuBarItem.offers(hasStarted: true, screenRecording: .granted)
        #expect(!granted.setup && !granted.screenRecording)
    }
}
