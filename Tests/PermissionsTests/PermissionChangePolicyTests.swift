import Permissions
import Testing

@Suite struct PermissionChangePolicyTests {
    private typealias Status = PermissionStatus

    private func effect(
        _ accessibility: Status, _ screenRecording: Status, started: Bool, offered: PermissionFlow.Step? = nil
    ) -> PermissionChangePolicy.Effect {
        PermissionChangePolicy.effect(
            accessibility: accessibility, screenRecording: screenRecording, hasStarted: started, offeredStep: offered)
    }

    @Test func beforeStartAMissingPermissionShowsOnboarding() {
        #expect(effect(.notGranted, .notGranted, started: false) == .showOnboarding)
        #expect(effect(.notGranted, .granted, started: false) == .showOnboarding)
        #expect(effect(.granted, .notGranted, started: false) == .showOnboarding)
    }

    /// The reading comes after a change to some other app's permission, or a check that timed out.
    @Test func aReadingOnTheSameStepLeavesTheWindowAlone() {
        #expect(effect(.notGranted, .notGranted, started: false, offered: .accessibility) == .nothing)
        #expect(effect(.notGranted, .granted, started: false, offered: .accessibility) == .nothing)
        #expect(effect(.granted, .notGranted, started: false, offered: .screenRecording) == .nothing)
    }

    @Test func aStepNotOfferedYetBringsTheWindowUp() {
        #expect(effect(.granted, .notGranted, started: false, offered: .accessibility) == .showOnboarding)
        #expect(effect(.notGranted, .notGranted, started: false, offered: .screenRecording) == .showOnboarding)
    }

    @Test func beforeStartACompleteReadingStarts() {
        #expect(effect(.granted, .granted, started: false, offered: .screenRecording) == .start)
        #expect(effect(.granted, .granted, started: false) == .start)
    }

    @Test func afterStartNothingStartsOrShowsAgain() {
        #expect(effect(.granted, .granted, started: true) == .nothing)
    }

    @Test func afterStartLosingAccessibilityRelaunches() {
        #expect(effect(.notGranted, .granted, started: true) == .relaunch)
        #expect(effect(.notGranted, .notGranted, started: true) == .relaunch)
    }

    @Test func afterStartLosingScreenRecordingDoesNothing() {
        #expect(effect(.granted, .notGranted, started: true) == .nothing)
    }
}
