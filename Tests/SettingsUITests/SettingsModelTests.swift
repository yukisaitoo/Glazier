@testable import SettingsUI
import Testing

@MainActor
@Suite struct SettingsModelTests {
    @Test func leavingAboutGoesBackToThePageItReplaced() {
        let model = SettingsModel()
        model.page = .windowSwitcher
        model.showAbout()
        #expect(model.page == .about)
        model.leaveAbout()
        #expect(model.page == .windowSwitcher)
    }

    @Test func aboutChosenTwiceStillGoesBackToTheEarlierPage() {
        let model = SettingsModel()
        model.page = .spaces
        model.showAbout()
        model.showAbout()
        model.leaveAbout()
        #expect(model.page == .spaces)
    }

    @Test func aPageThatDidNotComeFromTheMenuStays() {
        let model = SettingsModel()
        model.page = .about
        model.leaveAbout()
        #expect(model.page == .about)
        model.page = .permissions
        model.leaveAbout()
        #expect(model.page == .permissions)
    }

    @Test func aboutChosenLaterStaysOpen() {
        let model = SettingsModel()
        model.page = .windowSwitcher
        model.showAbout()
        model.page = .general
        model.page = .about
        model.leaveAbout()
        #expect(model.page == .about)
    }

    @Test func beforeSetupIsFinishedEveryFeatureSaysSo() {
        let model = SettingsModel()
        model.startFailures = [.spaces: .refusedByMacOS]
        #expect(model.failure(of: .spaces) == .refusedByMacOS)
        #expect(model.failure(of: .snapping) == nil)
        model.isSetUp = false
        #expect([.spaces, .snapping, .switcher].map(model.failure) == Array(repeating: .setupUnfinished, count: 3))
    }

    @Test func aPageChosenAfterAboutStays() {
        let model = SettingsModel()
        model.showAbout()
        model.page = .windowSnapping
        model.leaveAbout()
        #expect(model.page == .windowSnapping)
    }
}
