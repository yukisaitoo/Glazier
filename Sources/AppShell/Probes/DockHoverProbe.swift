#if DEBUG
import AppKit
import ApplicationServices

/// What a run of `DockHoverProbe` showed, in one sentence.
enum DockHoverVerdict {
    static func verdict(subscribed: Bool, notifications: Int, hoversNamed: Int, selectionChanges: Int, hitTestChanges: Int) -> String {
        guard subscribed else { return "no answer: the Dock's icon list could not be watched" }
        if hoversNamed > 0 {
            return "works: \(hoversNamed) of \(notifications) notifications named a running app with the pointer on its icon"
        }
        if notifications > 0 { return "unclear: \(notifications) notifications came, none named a running app under the pointer" }
        if selectionChanges > 0 {
            return "silent: no notification came, but the list's selected icon followed the pointer \(selectionChanges) times"
        }
        if hitTestChanges > 0 { return "silent: no notification came and nothing was selected, only the hit test saw the icons" }
        return "nothing seen: no notification, no selection, no icon under the pointer. Was the pointer rested on Dock icons?"
    }
}

/// Watches the Dock's icon list for a while and writes out what the Dock says while the pointer rests on its
/// icons: each "selected children changed" notification with the icon it names, and, sampled ten times a second,
/// the list's selected icon and the Dock element under the pointer. The two samples are what a hover could be
/// read from if the notification never comes. It shows nothing, clicks nothing and moves nothing: whoever runs
/// it moves the pointer over the Dock themselves. Run through `scripts/probe-dock-hover.sh`.
@MainActor
enum DockHoverProbe {
    struct Notification: Encodable, Sendable {
        var seconds = 0.0
        var roleOfTheElementHandedOver = ""
        var item: DockTree.Item?
        var pointerX = 0.0, pointerY = 0.0
        var pointerIsOnTheItem = false
        var millisecondsToRead = 0.0
        var listY = 0.0
        var listIsStillTheOneWatched = false
    }

    /// A moment when a sampled answer became another one. A nil item is "none".
    struct Change: Encodable, Sendable {
        var seconds = 0.0
        var item: DockTree.Item?
    }

    struct Result: Encodable, Sendable {
        var dockFound = false
        var listFound = false
        /// The raw `AXError` of watching the list. 0 is success.
        var subscriptionError: Int32?
        var seconds = 0
        var iconsAtStart = 0
        var listYAtStart = 0.0
        var notifications: [Notification] = []
        var selectionChanges: [Change] = []
        var hitTestChanges: [Change] = []
        var verdict = ""
    }

    static func run(seconds: Int) async -> Result {
        NSSound.beep()
        var result = await withCheckedContinuation { continuation in
            Thread.detachNewThread { continuation.resume(returning: Watch.run(seconds: seconds)) }
        }
        NSSound.beep()
        result.verdict = DockHoverVerdict.verdict(
            subscribed: result.subscriptionError == 0, notifications: result.notifications.count,
            hoversNamed: result.notifications.filter { $0.item?.isARunningApp == true && $0.pointerIsOnTheItem }.count,
            selectionChanges: result.selectionChanges.filter { $0.item != nil }.count,
            hitTestChanges: result.hitTestChanges.filter { $0.item != nil }.count)
        return result
    }
}

/// One run, all of it on one thread of its own with its own run loop: the observer's callback, the sampling timer
/// and every read of the Dock.
private final class Watch {
    private static let mostRecords = 300
    private let dock: AXUIElement
    private let list: AXUIElement
    private let began = ProcessInfo.processInfo.systemUptime
    private var result: DockHoverProbe.Result
    private var selected: String?
    private var underPointer: String?

    private init(dock: AXUIElement, list: AXUIElement, result: DockHoverProbe.Result) {
        (self.dock, self.list, self.result) = (dock, list, result)
    }

    static func run(seconds: Int) -> DockHoverProbe.Result {
        var result = DockHoverProbe.Result(seconds: seconds)
        guard let pid = DockTree.dockProcess() else { return result }
        result.dockFound = true
        let dock = DockTree.application(pid)
        guard let list = DockTree.iconList(of: dock) else { return result }
        result.listFound = true
        result.iconsAtStart = ElementReader.elements(list, kAXChildrenAttribute).count
        result.listYAtStart = (ElementReader.frame(of: list) ?? .zero).minY
        let watch = Watch(dock: dock, list: list, result: result)
        var created: AXObserver?
        let callback: AXObserverCallback = { _, element, _, context in
            guard let context else { return }
            Unmanaged<Watch>.fromOpaque(context).takeUnretainedValue().notified(by: element)
        }
        var status = AXObserverCreate(pid, callback, &created)
        if status == .success, let observer = created {
            let context = Unmanaged.passUnretained(watch).toOpaque()
            status = AXObserverAddNotification(observer, list, kAXSelectedChildrenChangedNotification as CFString, context)
            CFRunLoopAddSource(CFRunLoopGetCurrent(), AXObserverGetRunLoopSource(observer), .defaultMode)
        }
        watch.result.subscriptionError = status.rawValue
        let timer = CFRunLoopTimerCreateWithHandler(nil, CFAbsoluteTimeGetCurrent() + 0.1, 0.1, 0, 0) { _ in watch.sample() }
        CFRunLoopAddTimer(CFRunLoopGetCurrent(), timer, .defaultMode)
        // The observer and the timer live as long as this run loop does, and `watch` outlives both.
        withExtendedLifetime((created, watch)) { _ = CFRunLoopRunInMode(.defaultMode, Double(seconds), false) }
        CFRunLoopTimerInvalidate(timer)
        return watch.result
    }

    private var now: Double { ProcessInfo.processInfo.systemUptime - began }

    private func notified(by element: AXUIElement) {
        guard result.notifications.count < Self.mostRecords else { return }
        let started = ProcessInfo.processInfo.systemUptime
        var record = DockHoverProbe.Notification(
            seconds: now, roleOfTheElementHandedOver: ElementReader.string(element, kAXRoleAttribute) ?? "")
        record.item = ElementReader.elements(list, kAXSelectedChildrenAttribute).first.map(DockTree.item)
        record.listY = (ElementReader.frame(of: list) ?? .zero).minY
        record.listIsStillTheOneWatched = DockTree.iconList(of: dock).map { CFEqual($0, list) } ?? false
        record.millisecondsToRead = (ProcessInfo.processInfo.systemUptime - started) * 1000
        // A pointer position from a new event has the same origin as an Accessibility frame: the main display's top left.
        let pointer = CGEvent(source: nil)?.location ?? .zero
        (record.pointerX, record.pointerY) = (pointer.x, pointer.y)
        record.pointerIsOnTheItem = record.item.map { $0.frame.insetBy(dx: -8, dy: -8).contains(pointer) } ?? false
        result.notifications.append(record)
    }

    /// Records the two fallbacks' answers when either has changed since the last tick.
    private func sample() {
        let nowSelected = ElementReader.elements(list, kAXSelectedChildrenAttribute).first.map(DockTree.item)
        if key(nowSelected) != selected, result.selectionChanges.count < Self.mostRecords {
            selected = key(nowSelected)
            result.selectionChanges.append(.init(seconds: now, item: nowSelected))
        }
        let pointer = CGEvent(source: nil)?.location ?? .zero
        var hit: AXUIElement?
        AXUIElementCopyElementAtPosition(dock, Float(pointer.x), Float(pointer.y), &hit)
        let nowUnderPointer = hit.map(DockTree.item).flatMap { $0.subrole.isEmpty ? nil : $0 }
        if key(nowUnderPointer) != underPointer, result.hitTestChanges.count < Self.mostRecords {
            underPointer = key(nowUnderPointer)
            result.hitTestChanges.append(.init(seconds: now, item: nowUnderPointer))
        }
    }

    /// Which icon it is, without its frame: the frame changes while a hidden Dock slides in.
    private func key(_ item: DockTree.Item?) -> String? {
        item.map { "\($0.subrole)|\($0.title)|\($0.path ?? "")" }
    }
}
#endif
