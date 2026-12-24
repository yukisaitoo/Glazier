@testable import Snapping
import Testing

struct EnhancedUserInterfacePolicyTests {
    @Test func aChromiumBrowserIsKnownByItsBundleIDAndSoAreItsReleaseChannels() {
        #expect(EnhancedUserInterfacePolicy.isChromiumBrowser("com.google.Chrome"))
        #expect(EnhancedUserInterfacePolicy.isChromiumBrowser("com.google.Chrome.canary"))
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
