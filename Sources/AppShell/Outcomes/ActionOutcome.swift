import CoreGraphics

/// What one thing the user did came to, as one line of the log: `{"snap":{"app":"com.apple.TextEdit",...}}`. It holds
/// no window title and no key that was typed. `scripts/report.py` reads the lines back: keep the names in step with it.
///
/// Times are whole milliseconds and frames are `[x, y, width, height]`, origin at the top left of the main display. A
/// value that is not known is left out.
enum ActionOutcome: Encodable, Equatable, Sendable {
    /// `ended` is how the snap went. `later` is where the tracking has the window a moment after.
    case snap(
        layout: String, trigger: String, app: String?, window: UInt32?, before: [Int]?, asked: [Int]?, reached: [Int]?, later: [Int]?,
        fixedSize: Bool, ended: String, took: Int)
    /// `shownAfter` is left out when the panel went before it was visible. `focused` is whether the picked window had
    /// the focus a moment later.
    case switcher(
        ended: String, windows: Int, shownAfter: Int?, missingPictures: Int, trigger: String?, app: String?, window: UInt32?,
        focused: Bool?)

    static func milliseconds(_ seconds: Double) -> Int { Int((seconds * 1000).rounded()) }

    static func frame(_ rect: CGRect) -> [Int] {
        [rect.minX, rect.minY, rect.width, rect.height].map { Int($0.rounded()) }
    }
}
