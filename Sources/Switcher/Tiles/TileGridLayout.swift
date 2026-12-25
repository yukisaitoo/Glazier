import Foundation

/// The grid of the switcher and of a Dock preview, as arithmetic. Tiles of a fixed height and their own widths are laid left to right until
/// the next one would cross `widthMax`, then a new row starts. The grid view owns the AppKit half (measuring a
/// tile, assigning a frame, sizing the panel) and this owns the placement, so the wrapping, the totals the panel
/// is sized from, and the row centering are pinned by `TileGridLayoutTests` at any width and any tile size.
///
/// Coordinates are the document view's: y grows downward, origin at the top left.
enum TileGridLayout {
    struct Input {
        var widths: [CGFloat]
        var tileHeight: CGFloat
        var widthMax: CGFloat
        var padding: CGFloat
    }

    struct Result: Equatable {
        /// One per input width, in the same order.
        var origins: [CGPoint]
        /// Input indexes, grouped by row. Always holds at least one row, empty input included.
        var rows: [[Int]]
        /// What the panel is sized from: the far edge of the widest run of tiles, and the bottom of the
        /// last row. Both include the padding that follows the tile.
        var maxX: CGFloat
        var maxY: CGFloat

        /// The origins with each row in the middle of `width`. `widths` and `padding` are the ones it was laid out with.
        func centredOrigins(widths: [CGFloat], padding: CGFloat, within width: CGFloat) -> [CGPoint] {
            let offsets = TileGridLayout.centeringOffsets(rowWidths: rows.map { $0.map { widths[$0] } }, padding: padding, within: width)
            var centred = origins
            for (row, indexes) in rows.enumerated() { indexes.forEach { centred[$0].x += offsets[row] } }
            return centred
        }
    }

    static func compute(_ input: Input) -> Result {
        var currentX = input.padding
        var currentY = input.padding
        var maxX = CGFloat(0)
        var maxY = currentY + input.tileHeight + input.padding
        var origins = [CGPoint]()
        var rows: [[Int]] = [[]]
        for (index, width) in input.widths.enumerated() {
            let nextX = (currentX + width + input.padding).rounded(.down)
            if nextX > input.widthMax {
                currentX = input.padding
                currentY = (currentY + input.tileHeight + input.padding).rounded(.down)
                origins.append(CGPoint(x: currentX, y: currentY))
                currentX = (currentX + width + input.padding).rounded(.down)
                maxY = max(currentY + input.tileHeight + input.padding, maxY)
                rows.append([Int]())
            } else {
                origins.append(CGPoint(x: currentX, y: currentY))
                currentX = nextX
            }
            // After every tile, a row's opener included: a lone tile on a later row can be wider than row 1.
            maxX = max(currentX, maxX)
            rows[rows.count - 1].append(index)
        }
        return Result(origins: origins, rows: rows, maxX: maxX, maxY: maxY)
    }

    /// How far each row has to move to the right to sit centered in `within`. Zero for a row that is already at
    /// least that wide, so a full row is never pulled backwards off the edge.
    static func centeringOffsets(rowWidths: [[CGFloat]], padding: CGFloat, within: CGFloat) -> [CGFloat] {
        rowWidths.map { row in
            guard !row.isEmpty else { return 0 }
            let rowWidth = padding + row.reduce(CGFloat(0)) { $0 + $1 + padding }
            return max(0, ((within - rowWidth) / 2).rounded())
        }
    }
}
