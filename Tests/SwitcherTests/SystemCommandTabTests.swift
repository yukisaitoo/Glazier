@testable import Switcher
import Testing

@Suite struct SystemCommandTabTests {
    @Test func theReleaseBuildAndTheDevBuildAreEachOthersSibling() {
        #expect(SystemCommandTab.siblingBundleID(of: "com.yukisaitoo.Glazier") == "com.yukisaitoo.Glazier.dev")
        #expect(SystemCommandTab.siblingBundleID(of: "com.yukisaitoo.Glazier.dev") == "com.yukisaitoo.Glazier")
    }
}
