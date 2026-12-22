import CoreGraphics

/// Which tile the Up and Down arrows go to.
enum TileRowResolver {
    /// The tiles as they are laid out: their indexes row by row, their frames in the grid one per tile, and the
    /// grid's width.
    struct Grid: Equatable {
        var rows: [[Int]] = [[]]
        var frames: [CGRect] = []
        var width: CGFloat = 0
    }

    /// The tile in the row above (`rowStep` -1) or below (1) the tile at `index` that sits over or under its
    /// middle. From the left half of the grid the row is searched from its left end, from the right half from
    /// its right end, so that a move up and back down returns to where it began. Past the first or the last row
    /// the move goes around to the other end, unless `wraps` is false. Nil when there is nowhere to go.
    static func index(from index: Int, rowStep: Int, in grid: Grid, wraps: Bool) -> Int? {
        let (rows, frames) = (grid.rows, grid.frames)
        guard frames.indices.contains(index), let row = rows.firstIndex(where: { $0.contains(index) }) else { return nil }
        let raw = row + rowStep
        guard rows.indices.contains(raw) || wraps else { return nil }
        let target = rows[(raw + rows.count) % rows.count].filter(frames.indices.contains)
        guard !target.isEmpty, target != rows[row] else { return nil }
        let middle = frames[index].midX
        guard middle < grid.width / 2 else { return target.last { frames[$0].minX < middle } ?? target.first }
        return target.first { frames[$0].maxX > middle } ?? target.last
    }
}
