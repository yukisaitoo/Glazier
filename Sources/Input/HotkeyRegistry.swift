import Carbon.HIToolbox
import os
import Settings

/// The app's only registration of global hotkeys with macOS.
@MainActor
public final class HotkeyRegistry {
    public enum Failure: Equatable, Sendable {
        case claimedByAnotherApp
        case refused(OSStatus)
    }

    // Carbon tells one process's hotkeys apart by a signature plus a number, so the app has one signature and
    // one numbering. See docs/research/input.md "Carbon hotkeys share one ID space".
    private static let signature: OSType = 0x474C_5A52 // "GLZR"

    /// Called with a hotkey's ID each time its shortcut is pressed.
    public var onFire: (String) -> Void = { _ in }
    /// Called with a hotkey's ID when the key of its shortcut comes up again, whatever the modifiers are doing.
    public var onRelease: (String) -> Void = { _ in }

    /// The hotkeys the app wants. Setting it registers and unregisters only what changed.
    public var table = HotkeyTable() {
        didSet { apply(table.changes(from: oldValue)) }
    }

    /// While paused nothing is registered, so the keys reach a shortcut recorder.
    /// See docs/research/input.md "Recording a shortcut must pause every hotkey".
    public var isPaused = false {
        didSet {
            guard isPaused != oldValue else { return }
            if isPaused { registered.keys.forEach(unregister) } else { table.registrable.forEach(register) }
        }
    }

    /// Hotkeys in the table that macOS did not accept.
    public private(set) var failures: [String: Failure] = [:]

    private var registered: [String: (number: UInt32, ref: EventHotKeyRef)] = [:]
    private var ids: [UInt32: String] = [:]
    private var lastNumber: UInt32 = 0
    private var handler: EventHandlerRef?

    public init() {
        let kinds = [kEventHotKeyPressed, kEventHotKeyReleased].map {
            EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32($0))
        }
        InstallEventHandler(GetApplicationEventTarget(), { _, event, context in
            var pressedID = EventHotKeyID()
            let status = GetEventParameter(
                event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                nil, MemoryLayout<EventHotKeyID>.size, nil, &pressedID
            )
            guard status == noErr, pressedID.signature == HotkeyRegistry.signature, let context else { return OSStatus(eventNotHandledErr) }
            let number = pressedID.id
            let isRelease = GetEventKind(event) == UInt32(kEventHotKeyReleased)
            // The application event target delivers on the main thread.
            // See docs/research/input.md "Carbon hotkey handlers run on the main thread".
            MainActor.assumeIsolated {
                Unmanaged<HotkeyRegistry>.fromOpaque(context).takeUnretainedValue().fire(number, isRelease: isRelease)
            }
            return noErr
        }, kinds.count, kinds, Unmanaged.passUnretained(self).toOpaque(), &handler)
    }

    // The handler holds an unretained pointer to this object, so it must be gone before the object is.
    isolated deinit {
        registered.keys.forEach(unregister)
        RemoveEventHandler(handler)
    }

    /// Asks macOS again for the hotkeys it did not accept: the app that held one may have let go of it.
    public func retryFailures() {
        guard !isPaused else { return }
        for id in failures.keys { table.registrable[id].map { register(id, $0) } }
    }

    private func apply(_ changes: HotkeyTable.Changes) {
        changes.removed.forEach(unregister)
        changes.removed.forEach { failures[$0] = nil }
        guard !isPaused else { return }
        changes.added.forEach(register)
    }

    private func register(_ id: String, _ shortcut: Shortcut) {
        lastNumber += 1
        let number = lastNumber
        var ref: EventHotKeyRef?
        let attempt = { (options: Int) in
            RegisterEventHotKey(
                shortcut.keyCode, shortcut.modifiers.rawValue, EventHotKeyID(signature: Self.signature, id: number),
                GetApplicationEventTarget(), OptionBits(options), &ref
            )
        }
        // Exclusive first, so an app that registered the same keys normally does not also get them. macOS holds
        // its own shortcuts exclusively, and a normal registration still works for those.
        // See docs/research/input.md "A Carbon hotkey can be registered exclusively".
        var status = attempt(kEventHotKeyExclusive)
        if status == eventHotKeyExistsErr { status = attempt(kEventHotKeyNoOptions) }
        guard status == noErr, let ref else {
            let failure = status == eventHotKeyExistsErr ? Failure.claimedByAnotherApp : .refused(status)
            failures[id] = failure
            // The settings window does not show the status, so it is logged.
            return Logger(subsystem: Bundle.main.bundleIdentifier ?? "Glazier", category: "hotkeys")
                .error("macOS refused the hotkey \(id, privacy: .public): \(String(describing: failure), privacy: .public)")
        }
        registered[id] = (number, ref)
        ids[number] = id
        failures[id] = nil
    }

    private func unregister(_ id: String) {
        guard let entry = registered.removeValue(forKey: id) else { return }
        UnregisterEventHotKey(entry.ref)
        ids[entry.number] = nil
    }

    private func fire(_ number: UInt32, isRelease: Bool) {
        guard let id = ids[number] else { return }
        if isRelease { onRelease(id) } else { onFire(id) }
    }
}
