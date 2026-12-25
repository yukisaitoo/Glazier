#if DEBUG
import AppKit

/// A window's layers as indented text: each layer's class, its frame in the window, and what decides how it is
/// composited (filters, a compositing filter, opacity, a mask), with the view or object that owns it. For finding
/// out how AppKit or SwiftUI draws something, when two things that look alike behave differently on screen.
@MainActor
enum LayerOutline {
    static func text(of window: NSWindow) -> String {
        // The frame view is the content view's parent, and holds the title bar's layers too.
        guard let root = window.contentView?.superview?.layer ?? window.contentView?.layer else { return "" }
        var lines: [String] = []
        add(root, depth: 0, to: &lines)
        return lines.joined(separator: "\n") + "\n"
    }

    private static func add(_ layer: CALayer, depth: Int, to lines: inout [String]) {
        let frame = layer.convert(layer.bounds, to: nil)
        var notes = ["\(Int(frame.minX)),\(Int(frame.minY)) \(Int(frame.width))x\(Int(frame.height))"]
        if let compositing = layer.compositingFilter { notes.append("compositing=\(compositing)") }
        if let filters = layer.filters, !filters.isEmpty { notes.append("filters=\(filters)") }
        if let filters = layer.backgroundFilters, !filters.isEmpty { notes.append("backgroundFilters=\(filters)") }
        if let contents = layer.contents { notes.append("contents=\(type(of: contents))") }
        if layer.opacity != 1 { notes.append("opacity=\(layer.opacity)") }
        if layer.mask != nil { notes.append("mask") }
        if let owner = layer.delegate { notes.append("owner=\(type(of: owner))") }
        lines.append(String(repeating: "  ", count: depth) + "\(type(of: layer)) " + notes.joined(separator: " "))
        layer.sublayers?.forEach { add($0, depth: depth + 1, to: &lines) }
    }
}
#endif
