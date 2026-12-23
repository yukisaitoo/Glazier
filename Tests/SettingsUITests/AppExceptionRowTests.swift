@testable import SettingsUI
import Switcher
import Testing

@Suite struct AppExceptionRowTests {
    private func summary(hidden: Bool = false, ignoresCommandTab: Bool = false) -> String {
        let exception = AppException(bundleIdentifier: "com.foo", isHiddenFromSwitcher: hidden, ignoresCommandTab: ignoresCommandTab)
        return AppExceptionRow(exception: exception).summary
    }

    @Test func theSummarySaysWhatTheExceptionDoes() {
        #expect(summary() == "Nothing set")
        #expect(summary(hidden: true) == "Not in switcher")
        #expect(summary(ignoresCommandTab: true) == "Gets Command Tab")
        #expect(summary(hidden: true, ignoresCommandTab: true) == "Not in switcher, gets Command Tab")
    }

    @Test func anEntryThatIsOnlyAboutDockPreviewsIsListedAndSaysSo() {
        let dockOnly = AppException(bundleIdentifier: "com.example.dock", isLeftOutOfDockPreviews: true)
        let rows = AppExceptionRow.rows(for: AppException.builtIn + [dockOnly])
        #expect(rows.last?.summary == "No Dock preview")
        #expect(rows.count == AppException.builtIn.count + 1)
    }

    @Test func faceTimeIsListedAsHiddenAndLeftOutOfDockPreviews() {
        let row = AppExceptionRow.rows(for: AppException.builtIn).first { $0.id == "com.apple.FaceTime" }
        #expect(row?.summary == "Not in switcher, no Dock preview")
    }

    @Test func everyBuiltInAppThatDoesNotComeWithMacOSHasAName() {
        let others = AppException.builtIn.map(\.bundleIdentifier).filter { !$0.hasPrefix("com.apple.") }
        #expect(Set(others) == Set(AppExceptionRow.knownNames.keys))
        #expect(Set(AppExceptionRow.knownNames.values).count == others.count)
    }

    @MainActor
    @Test func anAppThatIsNotInstalledAndNotKnownIsShownByItsBundleID() {
        #expect(AppExceptionRow(exception: AppException(bundleIdentifier: "com.example.gone")).name == "com.example.gone")
        #expect(AppExceptionRow(exception: AppException(bundleIdentifier: "com.parallels.")).name == "Parallels")
    }

    @Test func anAppAddedIsListedThoughItHasNoRuleYet() {
        let added = AppExceptionRow.adding("com.example.new", to: AppException.builtIn)
        #expect(AppExceptionRow.rows(for: added).last?.id == "com.example.new")
        #expect(AppExceptionRow.rows(for: added).last?.summary == "Nothing set")
    }

    @Test func anAppThatHasAnEntryIsNotAddedAgain() {
        let once = AppExceptionRow.adding("com.example.new", to: [])
        #expect(AppExceptionRow.adding("com.example.new", to: once) == once)
        #expect(AppExceptionRow.adding("", to: once) == once)
    }

    @Test func restoringPutsBackOnlyWhatWasRemoved() {
        let own = AppException(bundleIdentifier: "com.example.own", isHiddenFromSwitcher: true)
        let removed = AppExceptionRow.removing("com.parallels.", from: AppException.builtIn + [own])
        let changed = AppExceptionRow.changing("com.apple.FaceTime", in: removed) { $0.isHiddenFromSwitcher = false }
        #expect(AppExceptionRow.lacksBuiltIn(changed))
        let restored = AppExceptionRow.restoringBuiltIn(in: changed)
        #expect(!AppExceptionRow.lacksBuiltIn(restored))
        #expect(restored.map(\.bundleIdentifier) == AppException.builtIn.map(\.bundleIdentifier) + ["com.example.own"])
        #expect(restored.first?.isHiddenFromSwitcher == false)
        #expect(restored.last == own)
    }

    /// The settings store the exceptions only while they differ from the built-in list.
    @Test func restoringAListWithNothingElseInItGivesTheBuiltInList() {
        let few = Array(AppException.builtIn.reversed().prefix(3))
        #expect(AppExceptionRow.restoringBuiltIn(in: few) == AppException.builtIn)
        #expect(AppExceptionRow.restoringBuiltIn(in: []) == AppException.builtIn)
        #expect(!AppExceptionRow.lacksBuiltIn(AppException.builtIn))
    }

    @Test func changingAndRemovingTouchOnlyTheirOwnEntry() {
        let list = [AppException(bundleIdentifier: "com.a"), AppException(bundleIdentifier: "com.b", isLeftOutOfDockPreviews: true)]
        let changed = AppExceptionRow.changing("com.b", in: list) { $0.ignoresCommandTab = true }
        #expect(changed[0] == list[0])
        #expect(changed[1] == AppException(bundleIdentifier: "com.b", ignoresCommandTab: true, isLeftOutOfDockPreviews: true))
        #expect(AppExceptionRow.removing("com.a", from: list).map(\.bundleIdentifier) == ["com.b"])
    }
}
