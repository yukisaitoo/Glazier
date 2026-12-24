import Cocoa

struct WindowQueryGuard {
    private let requested: Set<CGWindowID>
    private(set) var rowsRead = 0
    private var seen = Set<CGWindowID>()

    init(_ requested: [CGWindowID]) {
        self.requested = Set(requested)
    }

    var requestedCount: Int { requested.count }
    var canReadAnotherRow: Bool { rowsRead < requested.count }

    mutating func beginRow() -> Bool {
        guard canReadAnotherRow else { return false }
        rowsRead += 1
        return true
    }

    mutating func accepts(_ wid: CGWindowID) -> Bool {
        requested.contains(wid) && seen.insert(wid).inserted
    }
}

struct WindowParentChain {
    enum Stop: Equatable {
        case root
        case missing
        case cycle
        case crossProcess
        case depthLimit
    }

    struct Resolution: Equatable {
        let rows: [WsRawWindow]
        let stop: Stop
    }

    static let maxDepth = 32

    /// Follow private WindowServer parent ids without trusting them to be a finite, same-process tree. The
    /// final row is the last trustworthy representative; a malformed next edge never discards the rows that
    /// were already validated.
    static func resolve(_ start: CGWindowID, fetch: (CGWindowID) -> WsRawWindow?) -> Resolution {
        var rows = [WsRawWindow]()
        var visited = Set<CGWindowID>()
        var current = start
        var owner: pid_t?
        for _ in 0..<maxDepth {
            guard visited.insert(current).inserted else { return Resolution(rows: rows, stop: .cycle) }
            guard let row = fetch(current) else { return Resolution(rows: rows, stop: .missing) }
            guard owner == nil || owner == row.pid else { return Resolution(rows: rows, stop: .crossProcess) }
            owner = row.pid
            rows.append(row)
            guard row.parentWid != 0 else { return Resolution(rows: rows, stop: .root) }
            current = row.parentWid
        }
        return Resolution(rows: rows, stop: .depthLimit)
    }
}

/// The screen area a ScreenCaptureKit capture of a window covers. The capture draws the window's child
/// windows too (`SCStreamConfiguration.includeChildWindows` defaults to true), so a sheet hanging past the
/// window's edge makes the area larger than the window's own frame. Measured on macOS 27: a 389x188 TextEdit
/// window with a 390x218 Save sheet captured as 390x286, the exact union of the two frames. Asked for at the
/// window's own shape, the capture comes back with the picture shrunk to fit and empty pixels beside it.
enum CaptureArea {
    static func bounds(_ windowFrame: CGRect, _ wid: CGWindowID, _ pid: pid_t, _ surfaces: [WsRawWindow]) -> CGRect {
        let byWid = Dictionary(surfaces.map { ($0.wid, $0) }, uniquingKeysWith: { first, _ in first })
        return surfaces.reduce(windowFrame) { area, surface in
            isDrawnWith(surface, wid, pid, byWid) ? area.union(surface.bounds) : area
        }
    }

    /// A visible same-process descendant of `wid`. `wid` itself is never fetched, so the chain stops as
    /// `.missing` right where it reaches it.
    private static func isDrawnWith(_ surface: WsRawWindow, _ wid: CGWindowID, _ pid: pid_t, _ byWid: [CGWindowID: WsRawWindow]) -> Bool {
        guard surface.wid != wid, surface.pid == pid, WsWindowState.isVisible(surface), !surface.bounds.isEmpty else { return false }
        let chain = WindowParentChain.resolve(surface.wid) { $0 == wid ? nil : byWid[$0] }
        return chain.stop == .missing && chain.rows.last?.parentWid == wid
    }
}

/// Main-thread inventory of every WindowServer surface from the latest all-Space snapshot. Keeping this
/// separate from `Windows.byWindowId` is essential: a physical background-tab row is not yet a tracked
/// switch destination and must not prevent inactive-tab AX adoption from looking for it.
enum WindowSurfaceInventory {
    private(set) static var byWindowId = [CGWindowID: WsRawWindow]()
    private static var mutationSequence: UInt64 = 0
    /// Fences against an older snapshot landing over a newer targeted change. `replace` drops every entry at
    /// or below the snapshot it applied: no later snapshot can be older than that one, so they fence nothing.
    private(set) static var lastMutation = [CGWindowID: UInt64]()
    private(set) static var lastProcessRemoval = [pid_t: UInt64]()
    private static var latestAppliedSnapshot: UInt64 = 0
    /// Targeted queries whose answer is still to come. `replace` cannot say when a removal has outlived its use for
    /// them, so what is removed while any is out is kept apart from the fences above, until none is.
    private static var openQueries = Set<UInt64>()
    private static var removedSinceQuery = [CGWindowID: UInt64]()
    private static var exitedSinceQuery = [pid_t: UInt64]()

    /// Whether a whole-machine sweep has ever landed here. Until it has, this holds only the handful of rows
    /// single-window discoveries happened to upsert, so it cannot answer "what else does this app have on
    /// screen?". After the first `replace` it is a SUPERSET of the on-screen list: every app-level surface on
    /// every Space, not just the current one.
    private(set) static var hasFullSnapshot = false
    private static var pendingAcquisitions = Set<CGWindowID>()

    /// Pending until every requested description has landed or failed, not until the list is nonempty: a first
    /// window arriving does not mean the other windows of the same inventory are ready.
    static var isDiscoveryPending: Bool { !hasFullSnapshot || !pendingAcquisitions.isEmpty }

    /// Each full sweep's batch REPLACES the pending set rather than adding to it. The scheduler keeps only a
    /// key's latest pending call, so a batch that a newer sweep supersedes before it starts never runs and
    /// never finishes its wids; a wid still owed is in the newer batch anyway.
    static func beginAcquisitions(_ wids: [CGWindowID]) {
        pendingAcquisitions = Set(wids)
    }

    static func finishAcquisition(_ wid: CGWindowID) {
        pendingAcquisitions.remove(wid)
    }

    /// Stamp a full snapshot when it is issued, before its WindowServer call leaves main. A targeted upsert
    /// or removal that happens after this token must survive even when the older full answer lands later.
    static func beginSnapshot() -> UInt64 {
        mutationSequence += 1
        return mutationSequence
    }

    /// `issuedAt` comes from `beginSnapshot()`, taken BEFORE the query left main.
    static func replace(_ rows: [WsRawWindow], issuedAt: UInt64) {
        guard issuedAt >= latestAppliedSnapshot else { return }
        latestAppliedSnapshot = issuedAt
        let answer = Dictionary(uniqueKeysWithValues: rows.map { ($0.wid, $0) })
        for (wid, row) in answer where (lastMutation[wid] ?? 0) <= issuedAt
            && (lastProcessRemoval[row.pid] ?? 0) <= issuedAt {
            byWindowId[wid] = row
            lastMutation[wid] = issuedAt
        }
        for wid in byWindowId.keys where answer[wid] == nil && (lastMutation[wid] ?? 0) <= issuedAt {
            byWindowId.removeValue(forKey: wid)
            lastMutation[wid] = issuedAt
        }
        pendingAcquisitions.formIntersection(byWindowId.keys)
        hasFullSnapshot = true
        lastMutation = lastMutation.filter { $0.value > issuedAt }
        lastProcessRemoval = lastProcessRemoval.filter { $0.value > issuedAt }
    }

    /// The visible surfaces of one process, for the callers that need to reason about an app's own window
    /// layout. Returns nil before the first full sweep rather than a misleadingly short list.
    static func visibleSurfaces(pid: pid_t) -> [WsRawWindow]? {
        guard hasFullSnapshot else { return nil }
        return byWindowId.values.filter { $0.pid == pid && WsWindowState.isVisible($0) }
    }

    /// Stamp a targeted query when it is issued, before it leaves main. Each needs one `endQuery`, whatever its answer.
    static func beginQuery() -> UInt64 {
        mutationSequence += 1
        openQueries.insert(mutationSequence)
        return mutationSequence
    }

    static func endQuery(_ issuedAt: UInt64) {
        openQueries.remove(issuedAt)
        guard openQueries.isEmpty else { return }
        removedSinceQuery = [:]
        exitedSinceQuery = [:]
    }

    /// `issuedAt` comes from `beginQuery()`. A row whose window or process was removed after that is dropped: written
    /// back, a closed window would be tracked again. Nil for rows the inventory itself gave out.
    static func upsert(_ rows: [WsRawWindow], issuedAt: UInt64?) {
        mutationSequence += 1
        for row in rows {
            if let issuedAt, max(removedSinceQuery[row.wid] ?? 0, exitedSinceQuery[row.pid] ?? 0) > issuedAt { continue }
            byWindowId[row.wid] = row
            lastMutation[row.wid] = mutationSequence
        }
    }

    static func remove(pid: pid_t) {
        mutationSequence += 1
        lastProcessRemoval[pid] = mutationSequence
        if !openQueries.isEmpty { exitedSinceQuery[pid] = mutationSequence }
        for wid in byWindowId.values.filter({ $0.pid == pid }).map({ $0.wid }) {
            byWindowId.removeValue(forKey: wid)
            pendingAcquisitions.remove(wid)
            lastMutation[wid] = mutationSequence
        }
    }

    static func remove(_ wid: CGWindowID) {
        mutationSequence += 1
        byWindowId.removeValue(forKey: wid)
        pendingAcquisitions.remove(wid)
        lastMutation[wid] = mutationSequence
        if !openQueries.isEmpty { removedSinceQuery[wid] = mutationSequence }
    }

    static func raw(_ wid: CGWindowID) -> WsRawWindow? {
        byWindowId[wid]
    }

    /// Follow WindowServer parent links while they stay inside one process. Cycles and missing/cross-process parents
    /// stop at the last trustworthy surface instead of inventing a relationship. Look a window up once and never the
    /// result again: in a cycle a representative has a representative of its own.
    static func representativeWid(_ wid: CGWindowID) -> CGWindowID {
        guard let first = byWindowId[wid] else { return wid }
        var current = first
        var visited = Set([wid])
        while current.parentWid != 0,
              !visited.contains(current.parentWid),
              let parent = byWindowId[current.parentWid], parent.pid == first.pid {
            visited.insert(parent.wid)
            current = parent
        }
        return current.wid
    }

    /// The row that stands for `observed`: its own, or its representative's. Looked up once, not until a row stands for
    /// itself: in a cycle of parent links each row's representative is another one.
    static func representative(of observed: WsRawWindow) -> WsRawWindow? {
        let wid = representativeWid(observed.wid)
        guard wid != observed.wid else { return observed }
        return byWindowId[wid].flatMap { $0.pid == observed.pid ? $0 : nil }
    }
}
