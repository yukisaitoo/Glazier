import CoreGraphics
import DesktopModel
import Foundation
import os
import Snapping
import SpaceSwitching
import Switcher

/// Writes one line to the log for each thing the user did, with how it ended, so that everyday use shows what works and
/// what does not. It is written at the level macOS keeps on disk, a while after the action and off the main thread.
/// See docs/research/ui-and-build.md "Notice lines last a day or two, info lines minutes".
@MainActor
final class OutcomeRecorder {
    /// How long things that can come in a burst are gathered into one line, in seconds.
    private static let gatheringTime = 10.0

    private var checks = OutcomeCheckPolicy()
    private var disabledTaps: [DisabledTap: Int] = [:]
    private var longTurns: [Double] = []
    private var mainThread: MainThreadWatch?

    private struct DisabledTap: Hashable {
        let name: String
        let byTimeout: Bool
    }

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

    /// A step is an action of its own. A jump is part of a pick, whose result is still to be looked at.
    func spaceSwitchEnded(_ report: SpaceSwitchReport) {
        if report.way == .step { _ = checks.began() }
        Self.write(.space(
            way: report.way.rawValue, ended: report.ending.rawValue, space: report.space,
            took: report.seconds.map(ActionOutcome.milliseconds)))
    }

    func dockPreviewEnded(_ report: DockPreviewReport) {
        Self.write(.dock(
            ended: report.ending.rawValue, app: report.bundleIdentifier, shownAfter: report.seconds.map(ActionOutcome.milliseconds),
            missingPictures: report.missingPictures))
    }

    func tapDisabled(_ name: String, byTimeout: Bool) {
        if disabledTaps.isEmpty {
            afterGathering { recorder in
                for (tap, times) in recorder.disabledTaps { Self.write(.tap(name: tap.name, byTimeout: tap.byTimeout, times: times)) }
                recorder.disabledTaps = [:]
            }
        }
        disabledTaps[DisabledTap(name: name, byTimeout: byTimeout), default: 0] += 1
    }

    /// Call once the features have started: starting takes long, and the user waits for nothing then.
    func watchMainThread() {
        guard mainThread == nil else { return }
        mainThread = MainThreadWatch { [weak self] in self?.mainThreadWasBusy(for: $0) }
    }

    private func mainThreadWasBusy(for seconds: Double) {
        if longTurns.isEmpty {
            afterGathering { recorder in
                let longest = ActionOutcome.milliseconds(recorder.longTurns.max() ?? 0)
                Self.write(.stall(longest: longest, times: recorder.longTurns.count))
                recorder.longTurns = []
            }
        }
        longTurns.append(seconds)
    }

    private func afterGathering(_ body: @escaping @MainActor (OutcomeRecorder) -> Void) {
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.gatheringTime) { MainActor.assumeIsolated { body(self) } }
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
    /// The case without the frame it carries. `scripts/report.py` reads it back: `OutcomeRecorderTests` keeps them in step.
    var name: String {
        if case .placed = self { return "placed" }
        return "\(self)"
    }
}
