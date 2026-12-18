#if DEBUG
import ApplicationServices
import Foundation

/// Reads the outline of another app's first window through Accessibility: each element's role and frame, to a
/// given depth. Changes nothing. For measuring how a system app lays its window out.
@MainActor
enum AccessibilityOutlineProbe {
    struct Node: Encodable {
        var role = ""
        var identifier: String?
        var x = 0.0, y = 0.0, width = 0.0, height = 0.0
        var children: [Node] = []
    }

    struct Result: Encodable {
        var window: Node?
        var errors: [String] = []
    }

    static func run(pid: pid_t, depth: Int) -> Result {
        var windows: CFTypeRef?
        let status = AXUIElementCopyAttributeValue(AXUIElementCreateApplication(pid), kAXWindowsAttribute as CFString, &windows)
        guard status == .success, let window = (windows as? [AXUIElement])?.first else {
            return Result(errors: ["could not read the window list: AXError \(status.rawValue)"])
        }
        return Result(window: node(window, depth: depth))
    }

    private static func node(_ element: AXUIElement, depth: Int) -> Node {
        var node = Node(role: string(element, kAXRoleAttribute) ?? "?", identifier: string(element, kAXIdentifierAttribute))
        var position = CGPoint.zero
        var size = CGSize.zero
        if let value = value(element, kAXPositionAttribute) { AXValueGetValue(value, .cgPoint, &position) }
        if let value = value(element, kAXSizeAttribute) { AXValueGetValue(value, .cgSize, &size) }
        (node.x, node.y, node.width, node.height) = (position.x, position.y, size.width, size.height)
        guard depth > 0 else { return node }
        var children: CFTypeRef?
        AXUIElementCopyAttributeValue(element, kAXChildrenAttribute as CFString, &children)
        node.children = (children as? [AXUIElement] ?? []).prefix(12).map { self.node($0, depth: depth - 1) }
        return node
    }

    private static func string(_ element: AXUIElement, _ attribute: String) -> String? {
        var value: CFTypeRef?
        AXUIElementCopyAttributeValue(element, attribute as CFString, &value)
        return value as? String
    }

    private static func value(_ element: AXUIElement, _ attribute: String) -> AXValue? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attribute as CFString, &value) == .success, let value,
              CFGetTypeID(value) == AXValueGetTypeID() else { return nil }
        // swiftlint:disable:next force_cast
        return (value as! AXValue)
    }
}
#endif
