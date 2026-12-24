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
        let parts: [StartFailure.Part] = [.switcher, .dockPreviews, .snapping, .dragToSnap, .spaces]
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
        #expect(gone { $0.snapping.isEnabled = false } == [.snapping, .dragToSnap])
        #expect(gone { $0.snapping.snapsOnDrag = false } == [.dragToSnap])
        #expect(gone { $0.spaces.isEnabled = false } == [.spaces])
    }

    @Test func theLoginItemGoesOnAndOff() {
        var state = PreviewState()
        state.setLoginItem(true)
        #expect(state.loginItem == .enabled)
        state.setLoginItem(false)
        #expect(state.loginItem == .off)
    }

    @Test func theDefaultShortcutsGetNoAdvice() {
        #expect(PreviewState().shortcutRows.allSatisfy { $0.advice == nil })
        #expect(PreviewState().shortcutRows.map(\.title) == [
            "Move window to the left half", "Move window to the right half", "Move window to the top half",
            "Move window to the bottom half", "Fill the screen", "Show the window switcher", "Move left a Space", "Move right a Space"
        ] + SwitcherKeyPolicy.listedKeys.map(\.title))
        let snapping = Array(repeating: "Window Snapping", count: 5)
        let inSwitcher = Array(repeating: HotkeyPlan.inSwitcherTitle, count: 10)
        let groups = snapping + ["Window Switcher", "Spaces", "Spaces"] + inSwitcher
        #expect(PreviewState().shortcutRows.map(\.group) == groups)
        #expect(PreviewState().shortcutRows.filter { !$0.fixedKeys.isEmpty }.count == 11)
    }

    @Test func recordingAnotherActionsShortcutNamesThatAction() {
        var state = PreviewState()
        state.setShortcut("nextSpace", state.shortcuts[0].shortcut)
        #expect(advice(for: "nextSpace", in: state) == "“Move left a Space” uses this shortcut too. Change one of them.")
        #expect(advice(for: "previousSpace", in: state) == "“Move right a Space” uses this shortcut too. Change one of them.")
        state.restoreDefaultShortcuts()
        #expect(state == PreviewState())
    }

    @Test func commandTabIsKeptForTheSwitcherWhileThatIsOn() {
        var state = PreviewState()
        state.setShortcut("nextSpace", Shortcut(keyCode: UInt32(kVK_Tab), modifiers: [.command]))
        #expect(advice(for: "nextSpace", in: state) == "“Show the window switcher” always uses this shortcut. Choose another.")
        state.switcher.isEnabled = false
        #expect(advice(for: "nextSpace", in: state) == nil)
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

    @Test func nothingIsReportedAgainstTheShortcutsOfAFeatureThatIsOff() {
        var state = PreviewState()
        state.setShortcut("nextSpace", state.shortcuts[0].shortcut)
        state.spaces.isEnabled = false
        #expect(state.shortcutRows.allSatisfy { $0.advice == nil })
    }

    @Test func onlyTheShortcutsOfAFeatureThatIsOnCanBeUsed() {
        var state = PreviewState()
        #expect(state.shortcutRows.allSatisfy { $0.isEnabled })
        state.snapping.isEnabled = false
        #expect(Set(state.shortcutRows.filter { !$0.isEnabled }.map(\.group)) == ["Window Snapping"])
        state.switcher.isEnabled = false
        #expect(Set(state.shortcutRows.filter { !$0.isEnabled }.map(\.group))
            == ["Window Snapping", "Window Switcher", HotkeyPlan.inSwitcherTitle])
        #expect(Set(state.shortcutRows.filter { $0.isEnabled }.map(\.group)) == ["Spaces"])
    }

    @Test func aSnappingShortcutSharedWithAnotherActionIsOnlyReportedWhileSnappingIsOn() {
        var state = PreviewState()
        state.setShortcut("leftHalf", state.shortcuts[0].shortcut)
        #expect(state.shortcutRows.contains { $0.advice != nil })
        state.snapping.isEnabled = false
        #expect(state.shortcutRows.allSatisfy { $0.advice == nil })
    }
}
