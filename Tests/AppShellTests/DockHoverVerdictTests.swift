@testable import AppShell
import Testing

@Suite struct DockHoverVerdictTests {
    private func verdict(subscribed: Bool = true, notifications: Int = 0, named: Int = 0, selection: Int = 0, hitTest: Int = 0) -> String {
        DockHoverVerdict.verdict(
            subscribed: subscribed, notifications: notifications, hoversNamed: named, selectionChanges: selection, hitTestChanges: hitTest)
    }

    @Test func aNotificationThatNamesTheAppUnderThePointerMeansItWorks() {
        #expect(verdict(notifications: 6, named: 4, selection: 5, hitTest: 5).hasPrefix("works"))
    }

    @Test func notificationsThatNameNothingAreUnclear() {
        #expect(verdict(notifications: 6, selection: 5).hasPrefix("unclear"))
    }

    @Test func noNotificationIsSilentWhateverTheSamplesSaw() {
        #expect(verdict(selection: 3, hitTest: 3).hasPrefix("silent: no notification came, but the list's selected icon"))
        #expect(verdict(hitTest: 3).hasPrefix("silent: no notification came and nothing was selected"))
    }

    @Test func aRunThatSawNothingSaysSo() {
        #expect(verdict().hasPrefix("nothing seen"))
    }

    @Test func aListThatCouldNotBeWatchedGivesNoAnswer() {
        #expect(verdict(subscribed: false, hitTest: 3).hasPrefix("no answer"))
    }
}
