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
    }

    @Test func theMenuOffersSetupOnlyWhileAPermissionIsMissing() throws {
        #expect(try !scenario("menu-normal").state.offersSetup)
        #expect(try scenario("menu-finish-setup").state.offersSetup)
    }

    @Test func eachShortcutScenarioShowsTheProblemItIsNamedFor() throws {
        #expect(try advice(in: "snapping-shortcut-none").isEmpty)
        #expect(try scenario("snapping-shortcut-none").state.shortcuts.contains { $0.shortcut == nil })
        #expect(try advice(in: "spaces-shortcut-shared").count == 2)
        #expect(try advice(in: "spaces-shortcut-shared-snapping").contains { $0.hasPrefix("“Move window to the left half” uses") })
        #expect(try advice(in: "spaces-shortcut-system").map { $0.hasPrefix("macOS also uses") } == [true])
        #expect(try advice(in: "spaces-shortcut-claimed").map { $0.hasPrefix("Another app uses") } == [true])
        #expect(try advice(in: "spaces-shortcut-refused") == ["This shortcut can’t be used. Choose another."])
    }

    @Test func theRecordingScenarioNamesARowThatExists() throws {
        let recording = try scenario("spaces-shortcut-recording")
        #expect(recording.state.shortcuts.contains { $0.id == recording.recordsShortcutOf })
    }
}
