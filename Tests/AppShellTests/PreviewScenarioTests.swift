@testable import AppShell
import Permissions
import Testing

@Suite struct PreviewScenarioTests {
    private func scenario(_ id: String) throws -> PreviewScenario {
        try #require(PreviewScenario.all.first { $0.id == id })
    }

    private func liveStep(_ id: String) throws -> PermissionFlow.Step? {
        let state = try scenario(id).state
        return PermissionFlow.liveStep(accessibility: state.accessibility, screenRecording: state.screenRecording)
    }

    private func advice(in id: String) throws -> [String] {
        try scenario(id).state.shortcutRows.compactMap(\.advice)
    }

    @Test func everyScenarioHasItsOwnID() {
        #expect(Set(PreviewScenario.all.map(\.id)).count == PreviewScenario.all.count)
    }

    @Test func aGroupsScenariosAreListedTogether() {
        let groups = PreviewScenario.all.map(\.group)
        let runs = groups.indices.filter { $0 == 0 || groups[$0] != groups[$0 - 1] }
        #expect(runs.count == Set(groups).count)
    }

    @Test func theOnboardingScenariosAreOnTheStepTheirNameSays() throws {
        #expect(try liveStep("onboarding-accessibility-missing") == .accessibility)
        #expect(try liveStep("onboarding-screen-recording-missing") == .screenRecording)
        #expect(try liveStep("onboarding-all-allowed") == nil)
        #expect(try scenario("onboarding-skipped").state.screenRecording == .skipped)
    }

    @Test func theMenuOffersSetupOnlyWhileAPermissionIsMissing() throws {
        #expect(try !scenario("menu-normal").state.offersSetup)
        #expect(try scenario("menu-finish-setup").state.offersSetup)
    }

    @Test func eachShortcutScenarioShowsTheProblemItIsNamedFor() throws {
        #expect(try advice(in: "shortcuts-fine").isEmpty)
        #expect(try scenario("shortcuts-fine").state.shortcuts.allSatisfy { $0.shortcut != nil })
        #expect(try advice(in: "shortcuts-none").isEmpty)
        #expect(try scenario("shortcuts-none").state.shortcuts.contains { $0.shortcut == nil })
        #expect(try advice(in: "shortcuts-shared").count == 2)
        #expect(try advice(in: "shortcuts-system").map { $0.hasPrefix("macOS also uses") } == [true])
        #expect(try advice(in: "shortcuts-claimed").map { $0.hasPrefix("Another app uses") } == [true])
        #expect(try advice(in: "shortcuts-refused") == ["This shortcut can’t be used. Choose another."])
    }

    @Test func theFinishedAppsShortcutsHaveNoProblemsAndNoRepeatedRow() throws {
        let state = try scenario("sketch-shortcuts").state
        #expect(state.shortcutRows.allSatisfy { $0.advice == nil })
        #expect(Set(state.shortcuts.map(\.id)).count == state.shortcuts.count)
        #expect(state.shortcuts.count == 37)
    }

    @Test func theRecordingScenarioNamesARowThatExists() throws {
        let recording = try scenario("shortcuts-recording")
        #expect(recording.state.shortcuts.contains { $0.id == recording.recordsShortcutOf })
    }
}
