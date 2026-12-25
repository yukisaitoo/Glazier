#if DEBUG
import CoreGraphics
import DesktopModel
import Foundation

/// Asks for fresh pictures of each app's windows the way a Dock preview does as it opens, and measures how long each
/// took to land. It shows nothing and moves nothing.
@MainActor
enum PictureTimesProbe {
    struct Result {
        var apps = 0
        /// The apps with an ordinary window whose picture had not landed when the last round was given up.
        var appsMissingPictures: [String] = []
        /// Milliseconds: the longest any app waited for its last picture, leaving out what never landed.
        var slowestLast = 0
    }

    private struct Round {
        var lastLandedAfter: Int?
        var missesAnOrdinaryWindow = false
    }

    private static let roundLimit = 2.0

    /// Window tracking must have started and settled, and pictures be allowed.
    static func measure() async -> Result {
        // A Dock preview's picture box, in the pixels of a Retina display.
        Desktop.pictureDemand.setMaxPixelSize(CGSize(width: 560, height: 360), for: .dockPreviews)
        Desktop.pictureDemand.setOpen(true, for: .dockPreviews)
        var result = Result()
        for windows in Dictionary(grouping: Desktop.windows, by: \.processID).values.sorted(by: { $0.count > $1.count }) {
            // The first round warms ScreenCaptureKit up and does not count.
            _ = await round(windows)
            // Past the engine's limit of one capture per window every 200 ms.
            try? await Task.sleep(for: .milliseconds(400))
            let counted = await round(windows)
            try? await Task.sleep(for: .milliseconds(400))
            result.apps += 1
            result.slowestLast = max(result.slowestLast, counted.lastLandedAfter ?? 0)
            if counted.missesAnOrdinaryWindow {
                result.appsMissingPictures.append(windows[0].appName ?? "process \(windows[0].processID)")
            }
        }
        return result
    }

    private static func round(_ windows: [DesktopWindow]) async -> Round {
        var round = Round()
        var waiting: Set<CGWindowID> = []
        let start = ProcessInfo.processInfo.systemUptime
        let observation = Desktop.observe { change in
            guard case .picture(let id) = change, waiting.remove(id) != nil else { return }
            round.lastLandedAfter = Int((ProcessInfo.processInfo.systemUptime - start) * 1000)
        }
        waiting = Desktop.capturePictures(windows.map(\.id), prioritized: [])
        while !waiting.isEmpty, ProcessInfo.processInfo.systemUptime - start < roundLimit { try? await Task.sleep(for: .milliseconds(5)) }
        Desktop.stopObserving(observation)
        round.missesAnOrdinaryWindow = windows.contains {
            waiting.contains($0.id) && !$0.isMinimized && !$0.isFullscreen && !$0.isOfHiddenApp
        }
        return round
    }
}
#endif
