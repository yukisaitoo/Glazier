import AppKit
@testable import SettingsUI
import Testing

@MainActor
@Suite struct ShortcutRecorderTests {
    /// A window that is never put on screen, with a recorder in it that notes when it starts and stops listening.
    private func recorder(_ heard: @escaping (Bool) -> Void) -> (ShortcutRecorderControl, NSWindow) {
        _ = NSApplication.shared
        let frame = CGRect(x: 0, y: 0, width: 200, height: 60)
        let window = NSWindow(contentRect: frame, styleMask: [.titled], backing: .buffered, defer: true)
        window.isReleasedWhenClosed = false
        let control = ShortcutRecorderControl(frame: CGRect(x: 10, y: 10, width: 130, height: 24))
        control.onRecording = heard
        window.contentView?.addSubview(control)
        return (control, window)
    }

    @Test func recordingEndsWhenItsWindowLosesTheKeyboard() {
        var heard: [Bool] = []
        let (control, window) = recorder { heard.append($0) }
        control.performClick(nil)
        #expect(heard == [true])
        NotificationCenter.default.post(name: NSWindow.didResignKeyNotification, object: window)
        #expect(heard == [true, false])
        #expect(control.title == "Record Shortcut")
        // Nothing is left listening once it has ended.
        NotificationCenter.default.post(name: NSWindow.didResignKeyNotification, object: window)
        #expect(heard == [true, false])
    }

    @Test func aSecondPressThroughAccessibilityCancels() {
        var heard: [Bool] = []
        let (control, window) = recorder { heard.append($0) }
        control.performClick(nil)
        #expect(control.state == .on)
        control.performClick(nil)
        #expect(heard == [true, false])
        #expect(control.state == .off && control.title == "Record Shortcut")
        _ = window
    }

    @Test func anotherWindowLosingTheKeyboardDoesNotEndIt() {
        var heard: [Bool] = []
        let (control, _) = recorder { heard.append($0) }
        control.performClick(nil)
        NotificationCenter.default.post(name: NSWindow.didResignKeyNotification, object: NSWindow())
        #expect(heard == [true])
        control.removeFromSuperview()
        #expect(heard == [true, false])
    }
}
