/// What to do with an app's `AXEnhancedUserInterface` flag around a frame write. With the flag on, an app
/// animates or mishandles the write, so it is switched off first. See docs/research/accessibility.md "Enhanced
/// user interface must be off while a frame is written".
enum EnhancedUserInterfacePolicy {
    /// Whether a flag that was on is switched back on after the write. Not in a Chromium browser, where that
    /// turns the browser's whole accessibility tree back on, unless VoiceOver or Switch Control is running and
    /// needs it. See docs/research/accessibility.md "A Chromium browser's Enhanced UI flag is left off after a write".
    static func restores(bundleIdentifier: String?, assistiveTechnologyIsOn: Bool) -> Bool {
        assistiveTechnologyIsOn || !isChromiumBrowser(bundleIdentifier)
    }

    static func isChromiumBrowser(_ bundleIdentifier: String?) -> Bool {
        guard let bundleIdentifier else { return false }
        return chromiumBrowsers.contains { bundleIdentifier == $0 || bundleIdentifier.hasPrefix("\($0).") }
    }

    /// Each also stands for its release channels, which add a dot and a name.
    private static let chromiumBrowsers = [
        "com.google.Chrome", "org.chromium.Chromium", "com.microsoft.edgemac", "com.brave.Browser", "com.vivaldi.Vivaldi",
        "com.operasoftware.Opera", "com.operasoftware.OperaNext", "com.operasoftware.OperaDeveloper", "com.operasoftware.OperaNightly",
        "com.operasoftware.OperaGX", "com.operasoftware.OperaGXNext", "com.operasoftware.OperaGXDeveloper",
        "com.operasoftware.OperaGXNightly", "company.thebrowser.Browser", "company.thebrowser.dia", "ai.perplexity.comet",
        "com.openai.atlas"
    ]
}
