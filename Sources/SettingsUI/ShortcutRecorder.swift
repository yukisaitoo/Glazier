import AppKit
import Carbon.HIToolbox
import Input
import Settings
import SwiftUI

/// A button that shows a shortcut and records a new one when clicked.
struct ShortcutRecorder: NSViewRepresentable {
    /// The action the shortcut is for, read out by VoiceOver.
    let actionName: String
    let shortcut: Shortcut?
    let onChange: (Shortcut?) -> Void
    let onRecording: (Bool) -> Void
    /// Called with the reason when a typed shortcut is turned down, and with nil when that no longer applies.
    let onRejection: (String?) -> Void

    func makeNSView(context: Context) -> ShortcutRecorderControl {
        ShortcutRecorderControl()
    }

    func updateNSView(_ control: ShortcutRecorderControl, context: Context) {
        control.setAccessibilityLabel(actionName)
        control.onChange = onChange
        control.onRecording = onRecording
        control.onRejection = onRejection
        control.isEnabled = context.environment.isEnabled
        if control.shortcut != shortcut { control.shortcut = shortcut }
    }
}

/// A standard push button, so macOS draws it, gives it keyboard focus and lets VoiceOver press it.
final class ShortcutRecorderControl: NSButton {
    private static weak var active: ShortcutRecorderControl?
    /// Wide enough for "Record Shortcut", the longest title the button usually has.
    private static let minimumWidth: CGFloat = 130

    var shortcut: Shortcut? {
        didSet { refresh() }
    }

    var onChange: (Shortcut?) -> Void = { _ in }
    var onRecording: (Bool) -> Void = { _ in }
    var onRejection: (String?) -> Void = { _ in }

    private var isRecording = false {
        didSet {
            guard isRecording != oldValue else { return }
            refresh()
            onRejection(nil)
            if isRecording { startRecording() } else { stopRecording() }
        }
    }

    private var monitor: Any?

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        bezelStyle = .push
        // Stays drawn as pressed for as long as it is recording.
        setButtonType(.pushOnPushOff)
        target = self
        action = #selector(startRecordingFromClick)
        refresh()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not used")
    }

    // Shortcuts differ in length, and a column of buttons of one width reads better than a ragged one.
    override var intrinsicContentSize: NSSize {
        let size = super.intrinsicContentSize
        return NSSize(width: max(size.width, Self.minimumWidth), height: size.height)
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        // A button removed while recording would otherwise leave every hotkey paused.
        if window == nil { isRecording = false }
    }

    // A click while recording never gets here: the monitor takes it and cancels.
    @objc private func startRecordingFromClick() {
        isRecording = true
    }

    private func startRecording() {
        Self.active?.isRecording = false
        Self.active = self
        // Registered hotkeys would fire instead of being recorded.
        // See docs/research/input.md "Recording a shortcut must pause every hotkey".
        onRecording(true)
        // The monitor below only hears this app's own events, so it does not see the user leave for another app.
        NotificationCenter.default.addObserver(
            self, selector: #selector(windowLostKeyboard), name: NSWindow.didResignKeyNotification, object: window)
        let watched: NSEvent.EventTypeMask = [.keyDown, .leftMouseDown, .rightMouseDown, .otherMouseDown]
        monitor = NSEvent.addLocalMonitorForEvents(matching: watched) { [weak self] event in
            guard let self else { return event }
            guard event.type != .keyDown else {
                record(event)
                return nil
            }
            isRecording = false
            // A click on this button only cancels. Anywhere else it also does its usual job.
            return event.window == window && bounds.contains(convert(event.locationInWindow, from: nil)) ? nil : event
        }
    }

    @objc private func windowLostKeyboard() {
        isRecording = false
    }

    private func stopRecording() {
        NotificationCenter.default.removeObserver(self, name: NSWindow.didResignKeyNotification, object: nil)
        monitor.map(NSEvent.removeMonitor)
        monitor = nil
        guard Self.active === self else { return }
        Self.active = nil
        onRecording(false)
    }

    private func record(_ event: NSEvent) {
        let modifiers = Self.modifiers(of: event)
        if modifiers.isEmpty, event.keyCode == UInt16(kVK_Escape) { return isRecording = false }
        if modifiers.isEmpty, [kVK_Delete, kVK_ForwardDelete].contains(Int(event.keyCode)) {
            isRecording = false
            return onChange(nil)
        }
        let candidate = Shortcut(keyCode: UInt32(event.keyCode), modifiers: modifiers)
        let problems = HotkeyTable(["candidate": candidate]).problems()["candidate"] ?? []
        guard ShortcutLabel.keyName(candidate.keyCode) != nil, problems.isEmpty else {
            onRejection(ShortcutAdvice.text(problems: problems, failure: nil, titles: [:]))
            return NSSound.beep()
        }
        isRecording = false
        onChange(candidate)
    }

    private static func modifiers(of event: NSEvent) -> Shortcut.Modifiers {
        let flags = event.modifierFlags
        var modifiers: Shortcut.Modifiers = []
        if flags.contains(.command) { modifiers.insert(.command) }
        if flags.contains(.option) { modifiers.insert(.option) }
        if flags.contains(.control) { modifiers.insert(.control) }
        if flags.contains(.shift) { modifiers.insert(.shift) }
        return modifiers
    }

    private func refresh() {
        title = isRecording ? "Type Shortcut" : shortcut.map(ShortcutLabel.text) ?? "Record Shortcut"
        state = isRecording ? .on : .off
        setAccessibilityValue(isRecording ? "Recording" : shortcut.map(ShortcutLabel.text) ?? "None")
    }
}
