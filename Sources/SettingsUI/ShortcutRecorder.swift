import AppKit
import Carbon.HIToolbox
import Input
import Settings
import SwiftUI

/// A field that shows a shortcut and records a new one when clicked.
struct ShortcutRecorder: NSViewRepresentable {
    let title: String
    let shortcut: Shortcut?
    let onChange: (Shortcut?) -> Void
    let onRecording: (Bool) -> Void

    func makeNSView(context: Context) -> ShortcutRecorderControl {
        ShortcutRecorderControl()
    }

    func updateNSView(_ control: ShortcutRecorderControl, context: Context) {
        control.title = title
        control.onChange = onChange
        control.onRecording = onRecording
        if control.shortcut != shortcut { control.shortcut = shortcut }
    }
}

final class ShortcutRecorderControl: NSView {
    private static weak var active: ShortcutRecorderControl?

    var title = "" {
        didSet { setAccessibilityLabel(title) }
    }

    var shortcut: Shortcut? {
        didSet { refresh() }
    }

    var onChange: (Shortcut?) -> Void = { _ in }
    var onRecording: (Bool) -> Void = { _ in }

    private var isRecording = false {
        didSet {
            guard isRecording != oldValue else { return }
            refresh()
            if isRecording { startRecording() } else { stopRecording() }
        }
    }

    private var monitor: Any?

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        setAccessibilityElement(true)
        setAccessibilityRole(.button)
        refresh()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not used")
    }

    override var intrinsicContentSize: NSSize { NSSize(width: 150, height: 22) }

    // Like a standard button: it takes keyboard focus only when Keyboard navigation is on in System Settings.
    override var acceptsFirstResponder: Bool { NSApp.isFullKeyboardAccessEnabled }
    override var canBecomeKeyView: Bool { acceptsFirstResponder }
    override var focusRingMaskBounds: NSRect { bounds }

    override func drawFocusRingMask() {
        outline.fill()
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        // A field removed while recording would otherwise leave every hotkey paused.
        if window == nil { isRecording = false }
    }

    override func mouseDown(with event: NSEvent) {
        isRecording = true
    }

    override func keyDown(with event: NSEvent) {
        let starts = [kVK_Space, kVK_Return].contains(Int(event.keyCode)) && Self.modifiers(of: event).isEmpty
        if !isRecording, starts { isRecording = true } else { super.keyDown(with: event) }
    }

    override func accessibilityPerformPress() -> Bool {
        isRecording = true
        return true
    }

    private func startRecording() {
        Self.active?.isRecording = false
        Self.active = self
        // Registered hotkeys would fire instead of being recorded.
        // See docs/research/input.md "Recording a shortcut must pause every hotkey".
        onRecording(true)
        let watched: NSEvent.EventTypeMask = [.keyDown, .leftMouseDown, .rightMouseDown, .otherMouseDown]
        monitor = NSEvent.addLocalMonitorForEvents(matching: watched) { [weak self] event in
            guard let self else { return event }
            guard event.type != .keyDown else {
                record(event)
                return nil
            }
            isRecording = false
            // A click on this field only cancels. Anywhere else it also does its usual job.
            return event.window == window && bounds.contains(convert(event.locationInWindow, from: nil)) ? nil : event
        }
    }

    private func stopRecording() {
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
        let isUsable = ShortcutLabel.keyName(candidate.keyCode) != nil && HotkeyTable(["candidate": candidate]).problems().isEmpty
        guard isUsable else { return NSSound.beep() }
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

    private var text: String {
        if isRecording { return "Type Shortcut" }
        return shortcut.map(ShortcutLabel.text) ?? "Record Shortcut"
    }

    private func refresh() {
        needsDisplay = true
        setAccessibilityValue(isRecording ? "Recording" : shortcut.map(ShortcutLabel.text) ?? "None")
    }

    private var outline: NSBezierPath {
        NSBezierPath(roundedRect: bounds.insetBy(dx: 1, dy: 1), xRadius: 5, yRadius: 5)
    }

    override func draw(_ dirtyRect: NSRect) {
        (isRecording ? NSColor.selectedControlColor.withAlphaComponent(0.3) : NSColor.controlBackgroundColor).setFill()
        outline.fill()
        NSColor.separatorColor.setStroke()
        outline.stroke()
        let color = shortcut == nil && !isRecording ? NSColor.secondaryLabelColor : NSColor.labelColor
        let attributes: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: NSFont.systemFontSize), .foregroundColor: color]
        let size = text.size(withAttributes: attributes)
        text.draw(at: NSPoint(x: (bounds.width - size.width) / 2, y: (bounds.height - size.height) / 2), withAttributes: attributes)
    }
}
