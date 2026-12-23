#if DEBUG
import ApplicationServices

/// Reads the attributes of another app's element with raw Accessibility calls, so that a probe shows what macOS
/// answers and not what window tracking makes of it. Every read is a round trip to the app's process. A read that
/// fails gives nil or an empty list.
enum ElementReader {
    static func value(_ element: AXUIElement, _ attribute: String) -> CFTypeRef? {
        var value: CFTypeRef?
        return AXUIElementCopyAttributeValue(element, attribute as CFString, &value) == .success ? value : nil
    }

    static func string(_ element: AXUIElement, _ attribute: String) -> String? {
        value(element, attribute) as? String
    }

    static func elements(_ element: AXUIElement, _ attribute: String) -> [AXUIElement] {
        value(element, attribute) as? [AXUIElement] ?? []
    }

    static func position(of element: AXUIElement) -> CGPoint? {
        var position = CGPoint.zero
        guard let value = structure(element, kAXPositionAttribute), AXValueGetValue(value, .cgPoint, &position) else { return nil }
        return position
    }

    static func size(of element: AXUIElement) -> CGSize? {
        var size = CGSize.zero
        guard let value = structure(element, kAXSizeAttribute), AXValueGetValue(value, .cgSize, &size) else { return nil }
        return size
    }

    /// Nil when either the position or the size cannot be read.
    static func frame(of element: AXUIElement) -> CGRect? {
        guard let position = position(of: element), let size = size(of: element) else { return nil }
        return CGRect(origin: position, size: size)
    }

    private static func structure(_ element: AXUIElement, _ attribute: String) -> AXValue? {
        guard let value = value(element, attribute), CFGetTypeID(value) == AXValueGetTypeID() else { return nil }
        // swiftlint:disable:next force_cast
        return (value as! AXValue)
    }
}
#endif
