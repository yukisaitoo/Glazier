#if DEBUG
import AppKit
import ApplicationServices

/// Reads the Dock's icons through Accessibility with raw calls, so that a probe shows what macOS answers and not
/// what window tracking makes of it. Changes nothing. Every call is a round trip to the Dock's process.
enum DockTree {
    /// What the Dock says of one of its icons. The frame has its origin at the top left of the main display.
    struct Item: Encodable, Equatable, Sendable {
        var subrole = ""
        var title = ""
        var isRunning: Bool?
        var path: String?
        var statusLabel: String?
        var x = 0.0, y = 0.0, width = 0.0, height = 0.0

        var frame: CGRect { CGRect(x: x, y: y, width: width, height: height) }
        var isARunningApp: Bool { subrole == kAXApplicationDockItemSubrole && isRunning == true && path != nil }
    }

    /// The Dock's undocumented attribute for the red unread count on an icon.
    /// See docs/research/dock.md "The Dock lists its icons through Accessibility".
    static let statusLabelAttribute = "AXStatusLabel"

    /// Any app can claim the Dock's bundle ID. Only the real one runs from this protected path.
    static func dockProcess() -> pid_t? {
        NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.dock")
            .first { $0.bundleURL?.path == "/System/Library/CoreServices/Dock.app" }?.processIdentifier
    }

    /// The Dock as an element whose calls give up after a quarter of a second.
    static func application(_ pid: pid_t) -> AXUIElement {
        let dock = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(dock, 0.25)
        return dock
    }

    /// The Dock's first child with the list role: its row of icons. Its other children are its own surfaces.
    static func iconList(of dock: AXUIElement) -> AXUIElement? {
        elements(dock, kAXChildrenAttribute).first { string($0, kAXRoleAttribute) == kAXListRole }
    }

    static func item(_ element: AXUIElement) -> Item {
        var item = Item(subrole: string(element, kAXSubroleAttribute) ?? "", title: string(element, kAXTitleAttribute) ?? "")
        item.isRunning = value(element, kAXIsApplicationRunningAttribute) as? Bool
        item.path = (value(element, kAXURLAttribute) as? URL)?.path
        item.statusLabel = string(element, statusLabelAttribute)
        let frame = frame(of: element)
        (item.x, item.y, item.width, item.height) = (frame.minX, frame.minY, frame.width, frame.height)
        return item
    }

    static func frame(of element: AXUIElement) -> CGRect {
        var position = CGPoint.zero
        var size = CGSize.zero
        if let value = structure(element, kAXPositionAttribute) { AXValueGetValue(value, .cgPoint, &position) }
        if let value = structure(element, kAXSizeAttribute) { AXValueGetValue(value, .cgSize, &size) }
        return CGRect(origin: position, size: size)
    }

    static func elements(_ element: AXUIElement, _ attribute: String) -> [AXUIElement] {
        value(element, attribute) as? [AXUIElement] ?? []
    }

    static func string(_ element: AXUIElement, _ attribute: String) -> String? {
        value(element, attribute) as? String
    }

    /// The doctor's check of everything Dock previews and the unread count read, short of a hover: that needs the
    /// pointer over the Dock, which `DockHoverProbe` watches.
    static func doctorCheck() -> DoctorProbe.Check {
        let name = "dock icon list"
        guard let pid = dockProcess() else { return .init(name: name, passed: false, detail: "the Dock is not running") }
        guard let list = iconList(of: application(pid)) else {
            return .init(name: name, passed: false, detail: "none of the Dock's children is a list")
        }
        let items = elements(list, kAXChildrenAttribute).map(item)
        let apps = items.filter { $0.subrole == kAXApplicationDockItemSubrole }
        let running = apps.filter { $0.isRunning == true }
        let complete = running.filter { $0.path != nil && $0.width > 0 && $0.height > 0 }
        let subscription = hoverSubscriptionError(pid, list)
        let detail = "\(items.count) icons, \(apps.count) of them apps, \(running.count) running, \(complete.count) of those with a URL "
            + "and a frame, \(apps.filter { $0.statusLabel != nil }.count) with an unread count, "
            + "\(elements(list, kAXSelectedChildrenAttribute).count) selected now, hover subscription: AXError \(subscription.rawValue)"
        let passed = !running.isEmpty && complete.count == running.count && subscription == .success
        return .init(name: name, passed: passed, detail: detail)
    }

    /// Adds the hover notification to an observer that is on no run loop, and takes it off again.
    private static func hoverSubscriptionError(_ pid: pid_t, _ list: AXUIElement) -> AXError {
        var created: AXObserver?
        let status = AXObserverCreate(pid, { _, _, _, _ in }, &created)
        guard status == .success, let observer = created else { return status }
        let added = AXObserverAddNotification(observer, list, kAXSelectedChildrenChangedNotification as CFString, nil)
        if added == .success { AXObserverRemoveNotification(observer, list, kAXSelectedChildrenChangedNotification as CFString) }
        return added
    }

    private static func value(_ element: AXUIElement, _ attribute: String) -> CFTypeRef? {
        var value: CFTypeRef?
        return AXUIElementCopyAttributeValue(element, attribute as CFString, &value) == .success ? value : nil
    }

    private static func structure(_ element: AXUIElement, _ attribute: String) -> AXValue? {
        guard let value = value(element, attribute), CFGetTypeID(value) == AXValueGetTypeID() else { return nil }
        // swiftlint:disable:next force_cast
        return (value as! AXValue)
    }
}
#endif
