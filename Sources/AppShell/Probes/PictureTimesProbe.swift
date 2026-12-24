#if DEBUG
import AppKit
import DesktopModel

/// Asks for fresh pictures of each app's windows the way a Dock preview does as it opens, and writes how long each
/// took to land. It shows nothing and moves nothing. The result names apps and no window titles.
@MainActor
enum PictureTimesProbe {
    struct Round: Encodable {
        /// Milliseconds from the request to each picture, in the order they landed.
        var landedAfter: [Int] = []
        /// What macOS says of each window whose picture had not landed when the round was given up.
        var missing: [String] = []
    }

    struct AppTimes: Encodable {
        let app: String
        let windows: Int
        var rounds: [Round] = []
    }

    struct Result: Encodable {
        var started = false
        var capturesPictures = false
        var apps: [AppTimes] = []
        /// The longest any app waited for its last picture, leaving out each app's first round and what never landed.
        var slowestLast = 0
    }

    private static let roundLimit = 2.0

    static func run() async -> Result {
        Desktop.capturesPictures = CGPreflightScreenCaptureAccess()
        let isStarted = Desktop.start()
        guard isStarted, Desktop.capturesPictures else { return Result(started: isStarted, capturesPictures: Desktop.capturesPictures) }
        await DesktopModelProbe.settle()
        return await measure(rounds: 3)
    }

    /// Window tracking must have started and settled, and pictures be allowed.
    static func measure(rounds: Int) async -> Result {
        var result = Result(started: true, capturesPictures: true)
        // A Dock preview's picture box, in the pixels of a Retina display.
        Desktop.pictureDemand.setMaxPixelSize(CGSize(width: 560, height: 360), for: .dockPreviews)
        Desktop.pictureDemand.setOpen(true, for: .dockPreviews)
        let byApp = Dictionary(grouping: Desktop.windows.filter { !$0.isInactiveTab }, by: \.processID)
        for windows in byApp.values.sorted(by: { $0.count > $1.count }) {
            var times = AppTimes(app: windows[0].appName ?? "process \(windows[0].processID)", windows: windows.count)
            for _ in 0..<rounds {
                times.rounds.append(await round(windows))
                // Past the engine's limit of one capture per window every 200 ms.
                try? await Task.sleep(for: .milliseconds(400))
            }
            result.slowestLast = max(result.slowestLast, times.rounds.dropFirst().compactMap(\.landedAfter.last).max() ?? 0)
            result.apps.append(times)
        }
        return result
    }

    private static func round(_ windows: [DesktopWindow]) async -> Round {
        var round = Round()
        var waiting: Set<CGWindowID> = []
        let start = ProcessInfo.processInfo.systemUptime
        let observation = Desktop.observe { change in
            guard case .picture(let id) = change, waiting.remove(id) != nil else { return }
            round.landedAfter.append(Int((ProcessInfo.processInfo.systemUptime - start) * 1000))
        }
        waiting = Desktop.capturePictures(windows.map(\.id), prioritized: [])
        while !waiting.isEmpty, ProcessInfo.processInfo.systemUptime - start < roundLimit { try? await Task.sleep(for: .milliseconds(5)) }
        Desktop.stopObserving(observation)
        round.missing = windows.filter { waiting.contains($0.id) }.map { window in
            window.isMinimized ? "minimised" : window.isFullscreen ? "full screen" : window.isOfHiddenApp ? "app hidden" : "ordinary"
        }
        return round
    }
}
#endif
