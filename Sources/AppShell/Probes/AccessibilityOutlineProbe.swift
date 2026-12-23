#if DEBUG
import ApplicationServices
import Foundation

/// Reads the outline of another app's first window through Accessibility: each element's role and frame, to a
/// given depth and for the first few of each element's children. Changes nothing. For measuring how a system app lays
/// its window out.
@MainActor
enum AccessibilityOutlineProbe {
    struct Node: Encodable {
        var role = ""
        var identifier: String?
        var x = 0.0, y = 0.0, width = 0.0, height = 0.0
        var children: [Node] = []
        /// How many children were left out. Nil when none were.
        var omittedChildren: Int?
    }

    struct Result: Encodable {
        var window: Node?
        var errors: [String] = []
    }

    /// Each element costs several round trips to the other app, so a long list is cut.
    private static let mostChildren = 12

    static func run(pid: pid_t, depth: Int) -> Result {
        var windows: CFTypeRef?
        let status = AXUIElementCopyAttributeValue(AXUIElementCreateApplication(pid), kAXWindowsAttribute as CFString, &windows)
        guard status == .success, let window = (windows as? [AXUIElement])?.first else {
            return Result(errors: ["could not read the window list: AXError \(status.rawValue)"])
        }
        return Result(window: node(window, depth: depth))
    }

    private static func node(_ element: AXUIElement, depth: Int) -> Node {
        var node = Node(
            role: ElementReader.string(element, kAXRoleAttribute) ?? "?",
            identifier: ElementReader.string(element, kAXIdentifierAttribute))
        let position = ElementReader.position(of: element) ?? .zero, size = ElementReader.size(of: element) ?? .zero
        (node.x, node.y, node.width, node.height) = (position.x, position.y, size.width, size.height)
        guard depth > 0 else { return node }
        let children = ElementReader.elements(element, kAXChildrenAttribute)
        node.children = children.prefix(mostChildren).map { self.node($0, depth: depth - 1) }
        if children.count > mostChildren { node.omittedChildren = children.count - mostChildren }
        return node
    }
}
#endif
