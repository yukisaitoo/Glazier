@testable import SettingsUI
import Switcher
import Testing

@Suite struct AppExceptionRowTests {
    private func summary(hidden: Bool = false, _ shortcutOff: AppException.ShortcutOff = .never) -> String {
        let exception = AppException(bundleIdentifier: "com.foo", isHiddenFromSwitcher: hidden, shortcutOff: shortcutOff)
        return AppExceptionRow(exception: exception).summary
    }

    @Test func theSummarySaysWhatTheExceptionDoes() {
        #expect(summary() == "No exception")
        #expect(summary(hidden: true) == "Hidden")
        #expect(summary(.always) == "Command Tab off")
        #expect(summary(.inFullScreen) == "Command Tab off in full screen")
        #expect(summary(hidden: true, .inFullScreen) == "Hidden, Command Tab off in full screen")
    }

    @Test func anEntryThatIsOnlyAboutDockPreviewsIsListedAndSaysSo() {
        let dockOnly = AppException(bundleIdentifier: "com.example.dock", isLeftOutOfDockPreviews: true)
        let rows = AppExceptionRow.rows(for: AppException.builtIn + [dockOnly])
        #expect(rows.last?.summary == "No Dock preview")
        #expect(rows.count == AppException.builtIn.count + 1)
    }

    @Test func faceTimeIsListedAsHiddenAndLeftOutOfDockPreviews() {
        let row = AppExceptionRow.rows(for: AppException.builtIn).first { $0.id == "com.apple.FaceTime" }
        #expect(row?.summary == "Hidden, No Dock preview")
    }

    @Test func anAppAddedIsListedThoughItHasNoRuleYet() {
        let added = AppExceptionRow.adding("com.example.new", to: AppException.builtIn)
        #expect(AppExceptionRow.rows(for: added).last?.id == "com.example.new")
        #expect(AppExceptionRow.rows(for: added).last?.summary == "No exception")
    }

    @Test func anAppThatHasAnEntryIsNotAddedAgain() {
        let once = AppExceptionRow.adding("com.example.new", to: [])
        #expect(AppExceptionRow.adding("com.example.new", to: once) == once)
        #expect(AppExceptionRow.adding("", to: once) == once)
    }

    @Test func changingAndRemovingTouchOnlyTheirOwnEntry() {
        let list = [AppException(bundleIdentifier: "com.a"), AppException(bundleIdentifier: "com.b", isLeftOutOfDockPreviews: true)]
        let changed = AppExceptionRow.changing("com.b", in: list) { $0.shortcutOff = .always }
        #expect(changed[0] == list[0])
        #expect(changed[1] == AppException(bundleIdentifier: "com.b", shortcutOff: .always, isLeftOutOfDockPreviews: true))
        #expect(AppExceptionRow.removing("com.a", from: list).map(\.bundleIdentifier) == ["com.b"])
    }
}
