import Permissions
import Testing

@Suite struct PermissionChangePolicyTests {
    private typealias Status = PermissionStatus

    private func effect(_ accessibility: Status, _ screenRecording: Status, started: Bool) -> PermissionChangePolicy.Effect {
        PermissionChangePolicy.effect(accessibility: accessibility, screenRecording: screenRecording, hasStarted: started)
    }

    @Test func beforeStartAMissingPermissionShowsOnboarding() {
        #expect(effect(.notGranted, .notGranted, started: false) == .showOnboarding)
        #expect(effect(.notGranted, .granted, started: false) == .showOnboarding)
        #expect(effect(.granted, .notGranted, started: false) == .showOnboarding)
    }

    @Test func beforeStartACompleteReadingStarts() {
        #expect(effect(.granted, .granted, started: false) == .start)
        #expect(effect(.granted, .skipped, started: false) == .start)
    }

    @Test func afterStartNothingStartsOrShowsAgain() {
        #expect(effect(.granted, .granted, started: true) == .nothing)
        #expect(effect(.granted, .skipped, started: true) == .nothing)
    }

    @Test func afterStartLosingAccessibilityRelaunches() {
        #expect(effect(.notGranted, .granted, started: true) == .relaunch)
        #expect(effect(.notGranted, .skipped, started: true) == .relaunch)
    }

    @Test func afterStartLosingScreenRecordingDoesNothing() {
        #expect(effect(.granted, .notGranted, started: true) == .nothing)
    }
}
