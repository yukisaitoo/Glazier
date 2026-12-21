@testable import Snapping
import Testing

/// The cases of Rectangle's `EnhancedUITests` for its automatic mode, which is the only one here.
struct EnhancedUserInterfacePolicyTests {
    @Test(arguments: [
        "com.google.Chrome", "com.google.Chrome.canary", "org.chromium.Chromium", "com.microsoft.edgemac",
        "com.microsoft.edgemac.Beta", "com.brave.Browser", "com.brave.Browser.nightly", "com.vivaldi.Vivaldi",
        "com.operasoftware.Opera", "com.operasoftware.OperaNext", "com.operasoftware.OperaDeveloper",
        "com.operasoftware.OperaNightly", "com.operasoftware.OperaGX", "com.operasoftware.OperaGXNext",
        "com.operasoftware.OperaGXDeveloper", "com.operasoftware.OperaGXNightly", "company.thebrowser.Browser",
        "company.thebrowser.dia", "ai.perplexity.comet", "com.openai.atlas"
    ])
    func aChromiumBrowserIsKnownByItsBundleID(bundleID: String) {
        #expect(EnhancedUserInterfacePolicy.isChromiumBrowser(bundleID))
    }

    @Test(arguments: [nil, "com.apple.Safari", "com.google.Chromecast", "com.google.ChromeHelper", "com.brave.BrowserHelper"] as [String?])
    func anAppWhoseNameOnlyStartsTheSameIsNotOne(bundleID: String?) {
        #expect(!EnhancedUserInterfacePolicy.isChromiumBrowser(bundleID))
    }

    @Test func theFlagIsSwitchedBackOnExceptInAChromiumBrowser() {
        #expect(EnhancedUserInterfacePolicy.restores(bundleIdentifier: "com.apple.Safari", assistiveTechnologyIsOn: false))
        #expect(EnhancedUserInterfacePolicy.restores(bundleIdentifier: nil, assistiveTechnologyIsOn: false))
        #expect(!EnhancedUserInterfacePolicy.restores(bundleIdentifier: "com.google.Chrome", assistiveTechnologyIsOn: false))
    }

    @Test func withVoiceOverOrSwitchControlRunningItIsSwitchedBackOnEverywhere() {
        #expect(EnhancedUserInterfacePolicy.restores(bundleIdentifier: "com.google.Chrome", assistiveTechnologyIsOn: true))
    }
}
