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

    @Test func theMenuHasAboutSettingsAndQuitUnderItsOneOffer() {
        let always: [MenuBarItem.Entry] = [.about, .separator, .settings, .separator, .quit]
        #expect(MenuBarItem.entries(offersSetup: false, offersScreenRecording: false) == always)
        #expect(MenuBarItem.entries(offersSetup: false, offersScreenRecording: true) == [.allowScreenRecording, .separator] + always)
        // Setup asks for Screen Recording too.
        #expect(MenuBarItem.entries(offersSetup: true, offersScreenRecording: true) == [.finishSetup, .separator] + always)
    }
}
