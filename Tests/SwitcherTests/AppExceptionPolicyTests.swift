@testable import Switcher
import Testing

@Suite struct AppExceptionPolicyTests {
    private func entry(
        _ bundle: String, hidden: Bool = false, getsCommandTab: Bool = false, dock: Bool = false
    ) -> AppException {
        AppException(
            bundleIdentifier: bundle, isHiddenFromSwitcher: hidden, getsCommandTab: getsCommandTab, isLeftOutOfDockPreviews: dock)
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
        let exceptions = [entry("com.foo", hidden: true, getsCommandTab: true, dock: true)]
        #expect(!AppExceptionPolicy.hidesFromSwitcher(bundleID: nil, exceptions: exceptions))
        #expect(!AppExceptionPolicy.getsCommandTab(bundleID: nil, exceptions: exceptions))
        #expect(!AppExceptionPolicy.leavesOutOfDockPreviews(bundleID: nil, exceptions: exceptions))
    }

    @Test func theShortcutIsOffForACoveredAppWhoseEntrySaysSo() {
        let receiving = [entry("com.foo", getsCommandTab: true)]
        #expect(AppExceptionPolicy.getsCommandTab(bundleID: "com.foo.bar", exceptions: receiving))
        #expect(!AppExceptionPolicy.getsCommandTab(bundleID: "com.foo", exceptions: [entry("com.foo")]))
        #expect(!AppExceptionPolicy.getsCommandTab(bundleID: "com.bar", exceptions: receiving))
    }

    @Test func aCoveredAppIsLeftOutOfDockPreviewsWhenItsEntrySaysSo() {
        let faceTime = [entry("com.apple.FaceTime", dock: true)], two = [entry("com.foo.bar"), entry("com.foo", dock: true)]
        #expect(AppExceptionPolicy.leavesOutOfDockPreviews(bundleID: "com.apple.FaceTime", exceptions: faceTime))
        #expect(AppExceptionPolicy.leavesOutOfDockPreviews(bundleID: "com.foo.bar", exceptions: two))
        #expect(!AppExceptionPolicy.leavesOutOfDockPreviews(bundleID: "com.foobar", exceptions: [entry("com.foo", dock: true)]))
        #expect(!AppExceptionPolicy.leavesOutOfDockPreviews(
            bundleID: "com.foo", exceptions: [entry("com.foo", hidden: true, getsCommandTab: true)]))
    }

    @Test func theThreeRulesAreSeparate() {
        let dockOnly = [entry("com.foo", dock: true)]
        #expect(!AppExceptionPolicy.hidesFromSwitcher(bundleID: "com.foo", exceptions: dockOnly))
        #expect(!AppExceptionPolicy.getsCommandTab(bundleID: "com.foo", exceptions: dockOnly))
    }

    @Test func theBuiltInListLeavesRemoteDesktopsTheirCommandTab() {
        let builtIn = AppException.builtIn
        #expect(AppExceptionPolicy.getsCommandTab(bundleID: "com.parallels.desktop.console", exceptions: builtIn))
        #expect(AppExceptionPolicy.getsCommandTab(bundleID: "com.utmapp.UTM", exceptions: builtIn))
        #expect(!AppExceptionPolicy.getsCommandTab(bundleID: "com.apple.FaceTime", exceptions: builtIn))
        #expect(AppExceptionPolicy.leavesOutOfDockPreviews(bundleID: "com.apple.FaceTime", exceptions: builtIn))
        #expect(AppExceptionPolicy.hidesFromSwitcher(bundleID: "com.apple.FaceTime", exceptions: builtIn))
        #expect(!AppExceptionPolicy.hidesFromSwitcher(bundleID: "com.apple.finder", exceptions: builtIn))
    }
}
