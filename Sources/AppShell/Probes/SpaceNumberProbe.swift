#if DEBUG
import AppKit
import SpaceSwitching

/// Shows the real Space number box as landed switches do, captures it, lets it fade, and reports where it went and
/// whether it took focus. Unlike the other probes' windows the box is in front of everything, in the middle of the
/// screen the pointer is on, for about two seconds.
@MainActor
enum SpaceNumberProbe {
    struct Result: Encodable {
        var frame = ""
        /// Where `SpaceNumberLayout` puts the box for the pointer's position just after it was shown.
        var layoutFrame = ""
        var level = 0
        var statusBarLevel = NSWindow.Level.statusBar.rawValue
        var isOnActiveSpace = false
        var isKey = false
        var alphaWhileShown = 0.0
        var alphaAfterFade = 0.0
        var pixelWidth = 0
        var pixelHeight = 0
        var path = ""
        /// A picture of the screen around the box, with whatever is behind it.
        var onScreenPath = ""
        var frontmostBefore = ""
        var frontmostAfter = ""
        var errors: [String] = []
    }

    static func run(capturePath: String, untilOwnerIsBack: Bool) async -> Result {
        var result = Result(frontmostBefore: SystemReading.frontmostApp())
        let box = SpaceNumberPanel(
            settings: SpaceSettings(isEnabled: true, overridesSwipe: false, detectsOverlays: true, showsNumber: true)
        )
        box.switchDidLand(index: 1, isMissionControlOpen: false)
        guard let window = NSApp.windows.first(where: { $0.contentView is SpaceNumberView }) else {
            result.errors.append("the app has no window that holds the Space number")
            return result
        }
        ProbeRun.current.windowIsUp(untilOwnerIsBack: untilOwnerIsBack)
        let screens = NSScreen.screens.map { SpaceNumberLayout.Screen(frame: $0.frame, visibleFrame: $0.visibleFrame) }
        let layout = SpaceNumberLayout.frame(display: nil, pointer: NSEvent.mouseLocation, screens: screens, fallback: screens.first)
        (result.frame, result.layoutFrame) = ("\(window.frame)", layout.map { "\($0)" } ?? "none")
        (result.level, result.isOnActiveSpace, result.isKey) = (window.level.rawValue, window.isOnActiveSpace, window.isKeyWindow)
        // The window server takes longer to list a new window than a number stays up, so the box is kept up the way
        // switches made one after another keep it up.
        // See docs/research/testing-facts.md "The window server needs a moment to list a new window".
        let keepingUp = Task {
            while !Task.isCancelled, !ProbeRun.current.ownerIsBack {
                try? await Task.sleep(for: .milliseconds(250))
                guard !ProbeRun.current.ownerIsBack else { return }
                box.switchWillStart()
                box.switchDidLand(index: 1, isMissionControlOpen: false)
            }
        }
        do {
            try await Task.sleep(for: .milliseconds(700))
            result.alphaWhileShown = window.alphaValue
            let number = window.windowNumber
            guard let bitmap = try await WindowCapture.image(where: { Int($0.windowID) == number }) else {
                throw CocoaError(.fileReadNoSuchFile)
            }
            (result.pixelWidth, result.pixelHeight, result.path) = (bitmap.pixelsWide, bitmap.pixelsHigh, capturePath)
            try bitmap.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: capturePath))
            if let onScreen = try await WindowCapture.image(ofScreenIn: window.frame.insetBy(dx: -40, dy: -40)) {
                result.onScreenPath = capturePath.replacingOccurrences(of: ".png", with: "-on-screen.png")
                try onScreen.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: result.onScreenPath))
            }
        } catch {
            result.errors.append("capture: \(error)")
        }
        keepingUp.cancel()
        try? await Task.sleep(for: .seconds(SpaceNumberPolicy.showTime + SpaceNumberPolicy.fadeTime + 0.15))
        result.alphaAfterFade = window.alphaValue
        result.frontmostAfter = SystemReading.frontmostApp()
        return result
    }
}
#endif
