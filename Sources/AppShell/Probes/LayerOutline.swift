#if DEBUG
import AppKit

/// A window's layers as indented text: each layer's class, its frame in the window, and what decides how it is
/// composited (filters, a compositing filter, opacity, a mask), with the view or object that owns it. For finding
/// out how AppKit or SwiftUI draws something, when two things that look alike behave differently on screen.
@MainActor
enum LayerOutline {
    /// With `detailed`, each line also tells one drawing of a layer from the next: which object its contents are,
    /// whether it is hidden, and the numbers its colour matrix filters hold.
    static func text(of window: NSWindow, detailed: Bool = false) -> String {
        // The frame view is the content view's parent, and holds the title bar's layers too.
        guard let root = window.contentView?.superview?.layer ?? window.contentView?.layer else { return "" }
        var lines: [String] = []
        add(root, depth: 0, detailed: detailed, to: &lines)
        return lines.joined(separator: "\n") + "\n"
    }

    private static func add(_ layer: CALayer, depth: Int, detailed: Bool, to lines: inout [String]) {
        let frame = layer.convert(layer.bounds, to: nil)
        var notes = ["\(Int(frame.minX)),\(Int(frame.minY)) \(Int(frame.width))x\(Int(frame.height))"]
        if let compositing = layer.compositingFilter { notes.append("compositing=\(compositing)") }
        if let filters = layer.filters, !filters.isEmpty { notes.append("filters=\(filters)") }
        if let filters = layer.backgroundFilters, !filters.isEmpty { notes.append("backgroundFilters=\(filters)") }
        if let contents = layer.contents { notes.append("contents=\(type(of: contents))") }
        if layer.opacity != 1 { notes.append("opacity=\(layer.opacity)") }
        if layer.mask != nil { notes.append("mask") }
        if let owner = layer.delegate { notes.append("owner=\(type(of: owner))") }
        if detailed { notes += details(of: layer) }
        lines.append(String(repeating: "  ", count: depth) + "\(type(of: layer)) " + notes.joined(separator: " "))
        layer.sublayers?.forEach { add($0, depth: depth + 1, detailed: detailed, to: &lines) }
    }

    private static func details(of layer: CALayer) -> [String] {
        var notes: [String] = []
        if layer.isHidden { notes.append("hidden") }
        if let contents = layer.contents { notes.append("contentsAt=\(Unmanaged.passUnretained(contents as AnyObject).toOpaque())") }
        // A filter is a CAFilter or just its name as a string. A CAFilter answers nil for a key it does not have,
        // and a string throws an Objective-C exception, which would end the outline without a word.
        // See docs/research/swiftui.md "A layer's filter can be a name instead of a CAFilter".
        for case let filter as NSObject in (layer.filters ?? []) + [layer.compositingFilter].compactMap(\.self) {
            guard filter.className == "CAFilter", let matrix = filter.value(forKey: "inputColorMatrix") else { continue }
            // A colour matrix is four rows of five numbers: red, green, blue and alpha, each with an offset.
            // Some filters hold it as a value and some as plain bytes.
            var numbers = [Float](repeating: 0, count: 20)
            let size = MemoryLayout<Float>.size * 20
            if let value = matrix as? NSValue { value.getValue(&numbers, size: size) }
            if let data = matrix as? Data, data.count == size { numbers = data.withUnsafeBytes { Array($0.bindMemory(to: Float.self)) } }
            notes.append("matrix=" + numbers.map { String(format: "%.2f", $0) }.joined(separator: ","))
        }
        return notes
    }
}
#endif
