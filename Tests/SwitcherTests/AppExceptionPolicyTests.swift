@testable import Switcher
import Testing

@Suite struct AppExceptionPolicyTests {
    private func entry(
        _ bundle: String, hidden: Bool = false, shortcutOff: AppException.ShortcutOff = .never, dock: Bool = false
    ) -> AppException {
        AppException(bundleIdentifier: bundle, isHiddenFromSwitcher: hidden, shortcutOff: shortcutOff, isLeftOutOfDockPreviews: dock)
    }

    @Test func anEntryCoversItsOwnIDAndTheIDsUnderItAtADot() {
        #expect(AppExceptionPolicy.covers("com.foo", bundleID: "com.foo"))
        #expect(AppExceptionPolicy.covers("com.foo", bundleID: "com.foo.bar"))
        #expect(!AppExceptionPolicy.covers("com.foo", bundleID: "com.foobar"))
        #expect(!AppExceptionPolicy.covers("com.foo.bar", bundleID: "com.foo"))
    }

    @Test func anEntryEndingInADotCoversEveryIDUnderIt() {
        #expect(AppExceptionPolicy.covers("com.parallels.", bundleID: "com.parallels.desktop.console"))
        #expect(!AppExceptionPolicy.covers("com.parallels.", bundleID: "com.parallelsx.app"))
    }

    @Test func anEmptyEntryCoversNothing() {
        #expect(!AppExceptionPolicy.covers("", bundleID: "com.foo"))
        #expect(!AppExceptionPolicy.hidesFromSwitcher(bundleID: "com.foo", exceptions: [entry("", hidden: true)]))
    }

    @Test func aCoveredAppIsHiddenWhenItsEntrySaysSo() {
        #expect(AppExceptionPolicy.hidesFromSwitcher(bundleID: "com.foo.bar", exceptions: [entry("com.foo", hidden: true)]))
        #expect(!AppExceptionPolicy.hidesFromSwitcher(bundleID: "com.foo", exceptions: [entry("com.foo")]))
        #expect(!AppExceptionPolicy.hidesFromSwitcher(bundleID: "com.bar", exceptions: [entry("com.foo", hidden: true)]))
    }

    @Test func anyEntryInTheListIsEnough() {
        let exceptions = [entry("com.other", hidden: true), entry("com.foo", hidden: true)]
        #expect(AppExceptionPolicy.hidesFromSwitcher(bundleID: "com.foo", exceptions: exceptions))
    }

    @Test func anAppWithNoBundleIDIsNeverAnException() {
        let exceptions = [entry("com.foo", hidden: true, shortcutOff: .always, dock: true)]
        #expect(!AppExceptionPolicy.hidesFromSwitcher(bundleID: nil, exceptions: exceptions))
        #expect(!AppExceptionPolicy.switchesShortcutOff(bundleID: nil, isFullScreen: true, exceptions: exceptions))
        #expect(!AppExceptionPolicy.leavesOutOfDockPreviews(bundleID: nil, exceptions: exceptions))
    }

    @Test func anIDThatOnlySharesTheEntrysLettersIsNotCovered() {
        #expect(!AppExceptionPolicy.hidesFromSwitcher(
            bundleID: "com.apple.SafariTechnologyPreview", exceptions: [entry("com.apple.Safari", hidden: true)]))
        let code = [entry("com.microsoft.VSCode", shortcutOff: .always)]
        #expect(!AppExceptionPolicy.switchesShortcutOff(bundleID: "com.microsoft.VSCodeInsiders", isFullScreen: false, exceptions: code))
    }

    @Test func theShortcutIsOffAlwaysOrOnlyInFullScreen() {
        let always = [entry("com.foo", shortcutOff: .always)], inFullScreen = [entry("com.foo", shortcutOff: .inFullScreen)]
        #expect(AppExceptionPolicy.switchesShortcutOff(bundleID: "com.foo.bar", isFullScreen: false, exceptions: always))
        #expect(AppExceptionPolicy.switchesShortcutOff(bundleID: "com.foo", isFullScreen: true, exceptions: inFullScreen))
        #expect(!AppExceptionPolicy.switchesShortcutOff(bundleID: "com.foo", isFullScreen: false, exceptions: inFullScreen))
        #expect(!AppExceptionPolicy.switchesShortcutOff(bundleID: "com.foo", isFullScreen: true, exceptions: [entry("com.foo")]))
        #expect(!AppExceptionPolicy.switchesShortcutOff(bundleID: "com.bar", isFullScreen: true, exceptions: always))
    }

    @Test func aCoveredAppIsLeftOutOfDockPreviewsWhenItsEntrySaysSo() {
        let faceTime = [entry("com.apple.FaceTime", dock: true)], two = [entry("com.foo.bar"), entry("com.foo", dock: true)]
        #expect(AppExceptionPolicy.leavesOutOfDockPreviews(bundleID: "com.apple.FaceTime", exceptions: faceTime))
        #expect(AppExceptionPolicy.leavesOutOfDockPreviews(bundleID: "com.foo.bar", exceptions: two))
        #expect(!AppExceptionPolicy.leavesOutOfDockPreviews(bundleID: "com.foobar", exceptions: [entry("com.foo", dock: true)]))
        #expect(!AppExceptionPolicy.leavesOutOfDockPreviews(
            bundleID: "com.foo", exceptions: [entry("com.foo", hidden: true, shortcutOff: .always)]))
    }

    @Test func theThreeRulesAreSeparate() {
        let dockOnly = [entry("com.foo", dock: true)]
        #expect(!AppExceptionPolicy.hidesFromSwitcher(bundleID: "com.foo", exceptions: dockOnly))
        #expect(!AppExceptionPolicy.switchesShortcutOff(bundleID: "com.foo", isFullScreen: true, exceptions: dockOnly))
    }

    @Test func theBuiltInListLeavesFullScreenRemoteDesktopsTheirCommandTab() {
        let builtIn = AppException.builtIn
        #expect(AppExceptionPolicy.switchesShortcutOff(bundleID: "com.parallels.desktop.console", isFullScreen: true, exceptions: builtIn))
        #expect(!AppExceptionPolicy.switchesShortcutOff(bundleID: "com.utmapp.UTM", isFullScreen: false, exceptions: builtIn))
        #expect(AppExceptionPolicy.leavesOutOfDockPreviews(bundleID: "com.apple.FaceTime", exceptions: builtIn))
        #expect(AppExceptionPolicy.hidesFromSwitcher(bundleID: "com.apple.FaceTime", exceptions: builtIn))
        #expect(!AppExceptionPolicy.hidesFromSwitcher(bundleID: "com.apple.finder", exceptions: builtIn))
    }
}
