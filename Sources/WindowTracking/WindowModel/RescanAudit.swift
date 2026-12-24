import Cocoa

/// Checks the model against each full rescan and writes a line to the log for every window it was wrong about: see
/// `RescanAuditPolicy`. It corrects nothing. Everything here runs on the main thread, and the only call it adds is one
/// query for the windows in doubt, when there are any.
enum RescanAudit {
    typealias Fault = RescanAuditPolicy.Fault

    static var recentInputs = RecentInputs()
    /// Told once each: a fault that stays would be told again at every rescan.
    private static var reported = Set<Fault>()
    /// The windows rescans have asked for that are still listed, answered or not.
    private static var asked = Set<CGWindowID>()
    /// The first rescan is not judged: it compares with a model still being filled. One made behind a
    /// locked screen finds none, because apps show none there, so it does not count as the first.
    private static var hasLanded = false

    /// `rows` are what the window server just answered. `wanted` are the windows not
    /// in the model whose apps are about to be asked for them.
    static func rescanLanded(_ rows: [WsRawWindow], wanted: [CGWindowID]) {
        defer { if !ScreenLockEvents.isScreenLocked { hasLanded = true } }
        let byWid = Dictionary(rows.map { ($0.wid, $0) }) { first, _ in first }
        let new: [CGWindowID]
        (new, asked) = RescanAuditPolicy.firstAsked(wanted, asked: asked, listed: Set(byWid.keys))
        guard hasLanded, canJudge else { return }
        let suspects = RescanAuditPolicy.differences(held(), rows: byWid)
        if !suspects.isEmpty { lookAgain(at: suspects) }
        let since = ProcessInfo.processInfo.systemUptime - RescanAuditPolicy.arrivalTime
        let missing = new.filter { Windows.byWindowId[$0] == nil && !recentInputs.wasCreated($0, since: since) }
        guard !missing.isEmpty else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + RescanAuditPolicy.acquisitionTime) {
            report(missing.filter { Windows.byWindowId[$0]?.semanticSurface != nil }.map(Fault.missed))
        }
    }

    /// What the model holds of each window's Spaces and is sure of.
    static func heldSpaces() -> [CGWindowID: [UInt64]] {
        Dictionary(Windows.list.compactMap { window in
            guard let wid = window.cgWindowId, !window.isTabbed, !window.spaceIsBorrowed else { return nil }
            return (wid, window.spaceIds)
        }) { first, _ in first }
    }

    static func spacesLanded(_ answered: [CGWindowID: [UInt64]], asked: [CGWindowID: [UInt64]]) {
        guard hasLanded, canJudge else { return }
        report(RescanAuditPolicy.spaceDifferences(asked: asked, held: heldSpaces(), answered: answered))
    }

    /// A Space change moves every window for a moment, and behind a locked screen apps show none.
    private static var canJudge: Bool { !WindowServerEvents.inSpaceTransition && !ScreenLockEvents.isScreenLocked }

    private static func held() -> [RescanAuditPolicy.Held] {
        Windows.list.compactMap { window in
            guard let wid = window.cgWindowId, !window.isWindowlessApp else { return nil }
            return .init(wid: wid, frame: window.frame, isOnScreen: window.isOrderedIn, isMinimized: window.isMinimized,
                         isBackgroundTab: window.isTabbed)
        }
    }

    private static func lookAgain(at suspects: [Fault]) {
        let wids = suspects.map(\.wid)
        DispatchQueue.main.asyncAfter(deadline: .now() + RescanAuditPolicy.secondLook) {
            CgsCallScheduler.run {
                let rows = Dictionary(WindowServerQuery.query(wids).map { ($0.wid, $0) }) { first, _ in first }
                DispatchQueue.main.async {
                    guard canJudge else { return }
                    let lasting = Set(RescanAuditPolicy.differences(held().filter { wids.contains($0.wid) }, rows: rows))
                    report(suspects.filter(lasting.contains))
                }
            }
        }
    }

    private static func report(_ faults: [Fault]) {
        let new = faults.filter { !reported.contains($0) }
        // Old ones are of windows long gone. Forgetting them all at worst tells one twice.
        if reported.count > 500 { reported = [] }
        reported.formUnion(new)
        guard !new.isEmpty else { return }
        let inputs = recentInputs.described(before: ProcessInfo.processInfo.systemUptime)
        for fault in new.prefix(RescanAuditPolicy.mostReported) {
            let app = Windows.byWindowId[fault.wid]?.application.bundleIdentifier ?? "?"
            let before = RecentInputs.lines(inputs, about: fault.wid, limit: 12)
            Logger.warning { "rescan fault \(describe(fault)) app=\(app) | before: \(before.joined(separator: ", "))" }
        }
        if new.count > RescanAuditPolicy.mostReported {
            Logger.warning { "rescan fault more=\(new.count - RescanAuditPolicy.mostReported)" }
        }
    }

    private static func describe(_ fault: Fault) -> String {
        func frame(_ rect: CGRect) -> String { "[\(Int(rect.minX)),\(Int(rect.minY)),\(Int(rect.width)),\(Int(rect.height))]" }
        switch fault {
        case .frame(let wid, let held, let actual): return "frame #\(wid) held=\(frame(held)) actual=\(frame(actual))"
        case .onScreen(let wid, let held): return "onScreen #\(wid) held=\(held) actual=\(!held)"
        case .gone(let wid): return "gone #\(wid)"
        case .missed(let wid): return "missed #\(wid)"
        case .space(let wid, let held, let actual): return "space #\(wid) held=\(held) actual=\(actual)"
        }
    }
}
