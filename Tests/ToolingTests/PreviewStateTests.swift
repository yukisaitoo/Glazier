@testable import AppShell
import Carbon.HIToolbox
import Settings
import SettingsUI
import Switcher
import Testing

@Suite struct PreviewStateTests {
    private var newUser: PreviewState {
        var state = PreviewState()
        (state.accessibility, state.screenRecording, state.hasStarted) = (.notGranted, .notGranted, false)
        return state
    }

    private func advice(for id: String, in state: PreviewState) -> String? {
        state.shortcutRows.first { $0.id == id }?.advice
    }

    @Test func grantingBothPermissionsWalksOnboardingToItsEnd() {
        var state = newUser
        #expect(state.offersSetup)
        #expect(state.grant(.accessibility) == .showOnboarding)
        #expect(state.grant(.screenRecording) == .start)
        #expect(state.hasStarted)
        #expect(!state.offersSetup)
    }

    @Test func grantingScreenRecordingAgainWhileRunningChangesNothingElse() {
        var state = PreviewState()
        state.screenRecording = .notGranted
        #expect(state.offersScreenRecording)
        #expect(state.grant(.screenRecording) == .nothing)
        #expect(state.screenRecording == .granted)
    }

    /// The app takes the sentence away when a part is switched off, and brings it back when the part fails again.
    @Test func aPartThatIsSwitchedOffHasNotFailed() {
        var state = PreviewState()
        let parts: [StartFailure.Part] = [.switcher, .dockPreviews, .snapping, .spaces]
        for part in parts { state.startFailures[part] = .refusedByMacOS }
        #expect(state.shownFailures == state.startFailures)
        func gone(_ change: (inout PreviewState) -> Void) -> Set<StartFailure.Part> {
            var changed = state
            change(&changed)
            return Set(parts).subtracting(changed.shownFailures.keys)
        }
        // Dock previews run with the switcher off.
        #expect(gone { $0.switcher.isEnabled = false } == [.switcher])
        #expect(gone { $0.switcher.showsDockPreviews = false } == [.dockPreviews])
        #expect(gone { $0.snapping.isEnabled = false } == [.snapping])
        #expect(gone { $0.spaces.isEnabled = false } == [.spaces])
    }

    @Test func aShortcutMacOSUsesOrTurnsDownGetsItsSentence() throws {
        var state = PreviewState()
        let left = try #require(state.shortcuts[0].shortcut)
        state.systemShortcuts = [left]
        #expect(advice(for: "previousSpace", in: state)?.hasPrefix("macOS also uses this shortcut.") == true)
        state.failures = [left: .claimedByAnotherApp]
        #expect(advice(for: "previousSpace", in: state)?.hasPrefix("Another app uses this shortcut.") == true)
        #expect(advice(for: "nextSpace", in: state) == nil)
    }

    @Test func restoringTheDefaultsOfOnePageLeavesTheOthersAlone() {
        var state = PreviewState()
        state.setShortcut("fillScreen", nil)
        let snappingChanged = state
        state.setShortcut("nextSpace", nil)
        state.restoreDefaultShortcuts(["previousSpace", "nextSpace"])
        #expect(state == snappingChanged)
    }

    @Test func aChangedShortcutIsShownUntilTheDefaultsAreRestored() {
        var state = PreviewState()
        state.setShortcut("nextSpace", state.shortcuts[0].shortcut)
        #expect(advice(for: "nextSpace", in: state) != nil)
        state.restoreDefaultShortcuts(["nextSpace"])
        #expect(state == PreviewState())
    }
}
