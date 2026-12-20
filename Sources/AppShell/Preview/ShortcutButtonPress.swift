#if DEBUG
import AppKit

extension NSView {
    /// Presses the button of the shortcut row with this title, which starts it listening for keys. The button is
    /// found by its accessibility label, which is the row's title.
    func pressShortcutButton(titled title: String) {
        if let button = self as? NSButton, button.accessibilityLabel() == title { return button.performClick(nil) }
        subviews.forEach { $0.pressShortcutButton(titled: title) }
    }
}
#endif
