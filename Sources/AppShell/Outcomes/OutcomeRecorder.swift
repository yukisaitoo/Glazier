import CoreGraphics
import DesktopModel
import Foundation
import os
import Snapping
import Switcher

/// Writes one line to the log for each thing the user did, with how it ended, so that everyday use shows what works and
/// what does not. It is written at the level macOS keeps on disk, a while after the action and off the main thread.
/// See docs/research/logging.md "Notice lines last a day or two, info lines minutes".
@MainActor
final class OutcomeRecorder {
    private var checks = OutcomeCheckPolicy()

    func snapped(_ report: SnapReport) {
        look { canBeTold in
            let reached: CGRect? = if case .placed(let frame) = report.outcome { frame } else { nil }
            let later = canBeTold ? report.windowID.flatMap(Desktop.window)?.frame : nil
            return .snap(
                layout: report.layout.actionName, trigger: report.isDrag ? "drag" : "shortcut", app: report.bundleIdentifier,
                window: report.windowID, before: report.before.map(ActionOutcome.frame), asked: report.target.map(ActionOutcome.frame),
                reached: reached.map(ActionOutcome.frame), later: later.map(ActionOutcome.frame), fixedSize: report.isFixedSize,
                ended: report.outcome.name, took: ActionOutcome.milliseconds(report.seconds))
        }
    }

    func switcherEnded(_ session: SwitcherSession) {
        look { canBeTold in
            let shownAfter = session.secondsUntilShown.map(ActionOutcome.milliseconds)
            func outcome(
                _ ended: String, trigger: String? = nil, app: String? = nil, window: CGWindowID? = nil, focused: Bool? = nil
            ) -> ActionOutcome {
                .switcher(
                    ended: ended, windows: session.windows, shownAfter: shownAfter, missingPictures: session.missingPictures,
                    trigger: trigger, app: app, window: window, focused: focused)
            }
            switch session.ending {
            case .refused: return outcome("refused")
            case .closed: return outcome("closed")
            case .picked(let window, let app, let reason):
                // The rank only changes when macOS says that the focus has.
                let focused = canBeTold ? Desktop.window(window).map { $0.focusRank == 0 } : nil
                return outcome("picked", trigger: reason.map { "\($0)" } ?? "click", app: app, window: window, focused: focused)
            }
        }
    }

    /// Asks for the line once the moment has passed, telling whether the result can still be told, and writes it.
    private func look(_ outcome: @escaping @MainActor (_ canBeTold: Bool) -> ActionOutcome) {
        let number = checks.began()
        DispatchQueue.main.asyncAfter(deadline: .now() + OutcomeCheckPolicy.delay) {
            MainActor.assumeIsolated { Self.write(outcome(self.checks.canStillBeTold(number))) }
        }
    }

    // @Sendable: this runs off the main thread. See docs/architecture.md "Threads".
    private static func write(_ outcome: ActionOutcome) {
        DispatchQueue.global(qos: .utility).async { @Sendable in
            guard let line = outcome.line else { return }
            Logger(subsystem: Bundle.main.bundleIdentifier ?? "Glazier", category: "outcomes").notice("\(line, privacy: .public)")
        }
    }
}

extension ActionOutcome {
    /// Nil only if it could not be encoded.
    var line: String? {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        return (try? encoder.encode(self)).flatMap { String(bytes: $0, encoding: .utf8) }
    }
}

extension SnapOutcome {
    /// The case without the frame it carries.
    fileprivate var name: String {
        if case .placed = self { return "placed" }
        return "\(self)"
    }
}
