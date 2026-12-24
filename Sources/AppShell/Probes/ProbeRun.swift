#if DEBUG
import AppKit
import DesktopModel

/// The run of one probe: when it may show its window, whether the owner came back meanwhile, and the facts about the
/// run that go into every result.
@MainActor
final class ProbeRun {
    static let current = ProbeRun()

    /// Goes into the result under `run`.
    struct Facts: Encodable {
        let commit: String
        let macOS: String
        let date: Date
        let arguments: [String]
        let seconds: Double
        /// How long the probe's window was on screen.
        let windowSeconds: Double?
        /// Set when the result answers nothing, with why.
        let inconclusive: String?
        /// What is different on the desktop from before the run. Whatever the owner did meanwhile is in it too.
        let changedOnTheDesktop: [String]
    }

    /// True once there has been input since the probe began to show its window. What is still to be done then is of no use.
    private(set) var ownerIsBack = false
    private let began = Date()
    private let before = DesktopSnapshotProbe.snapshot()
    /// Why nobody's absence was waited out.
    private var gaveUp: String?
    private var fixture: pid_t?
    /// Whether the window goes with the end of this probe. A script that shows it for longer ends its fixture itself.
    private var endsFixture = false
    private var windowShown: TimeInterval?
    private var windowGone: TimeInterval?

    private static var now: TimeInterval { ProcessInfo.processInfo.systemUptime }
    /// Any key, button, movement or scroll. The constant for "any" is not imported into Swift.
    private static var secondsWithoutInput: Double {
        CGEventType(rawValue: ~0).map { CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: $0) } ?? 0
    }

    /// Waits until a window may be shown. False when none could be for `AwayPolicy.longestWait`.
    func waitUntilAway() async -> Bool {
        let start = Self.now
        while true {
            let facts = AwayPolicy.Facts(
                secondsWithoutInput: Self.secondsWithoutInput, isAppInFullScreen: Self.isAppInFullScreen,
                isScreenLocked: Self.isScreenLocked, secondsWaited: Self.now - start)
            switch AwayPolicy.verdict(facts) {
            case .show: return true
            case .giveUp:
                gaveUp = facts.obstacle
                return false
            case .wait: try? await Task.sleep(for: .seconds(1))
            }
        }
    }

    /// The probe's window is on screen from now on. `fixture` is the process that shows it, if it is not this one. With
    /// `untilOwnerIsBack` the window goes at the first input.
    func windowIsUp(of fixture: pid_t? = nil, untilOwnerIsBack: Bool) {
        (windowShown, self.fixture, endsFixture) = (Self.now, fixture, untilOwnerIsBack)
        guard untilOwnerIsBack else { return }
        Task {
            while windowGone == nil {
                try? await Task.sleep(for: .milliseconds(50))
                guard let windowShown, Self.secondsWithoutInput < Self.now - windowShown else { continue }
                ownerIsBack = true
                takeWindowAway()
            }
        }
    }

    /// Has the fixture put its window on screen. It waits for this so that the window is up no longer than it is needed.
    func showFixture(_ pid: pid_t, untilOwnerIsBack: Bool) {
        kill(pid, SIGUSR2)
        windowIsUp(of: pid, untilOwnerIsBack: untilOwnerIsBack)
    }

    /// Takes the window off screen. The probe itself runs on to its end: a process that dies with a capture under way
    /// makes macOS show a dialog.
    /// See docs/research/permissions.md "A capture still out when the process dies makes macOS show a permission dialog".
    func takeWindowAway() {
        guard windowShown != nil, windowGone == nil else { return }
        windowGone = Self.now
        if endsFixture { fixture.map { _ = kill($0, SIGTERM) } }
        NSApp.windows.forEach { $0.orderOut(nil) }
    }

    func facts() -> Facts {
        let ownProcesses = Set([ProcessInfo.processInfo.processIdentifier, fixture].compactMap { $0 })
        return Facts(
            commit: Bundle.main.infoDictionary?["GitCommitHash"] as? String ?? "not bundled",
            macOS: ProcessInfo.processInfo.operatingSystemVersionString, date: began, arguments: Array(CommandLine.arguments.dropFirst()),
            seconds: Date().timeIntervalSince(began), windowSeconds: windowShown.map { (windowGone ?? Self.now) - $0 },
            inconclusive: gaveUp.map { "gave up after ten minutes and showed nothing: \($0)" }
                ?? (ownerIsBack ? "somebody used the Mac while the window was up" : nil),
            changedOnTheDesktop: DesktopSnapshotProbe.snapshot().differences(from: before, ignoringProcesses: ownProcesses))
    }

    private static var isAppInFullScreen: Bool {
        Desktop.spaceRows().contains { row in row.spaces.contains { $0.id == row.current && !$0.isDesktop } }
    }

    private static var isScreenLocked: Bool {
        (CGSessionCopyCurrentDictionary() as? [String: Any])?["CGSSessionScreenIsLocked"] as? Bool ?? false
    }
}

/// A probe's result with the facts of its run beside its own fields.
struct ProbeResult<Result: Encodable>: Encodable {
    let result: Result
    let run: ProbeRun.Facts

    private enum CodingKeys: String, CodingKey {
        case run
    }

    func encode(to encoder: any Encoder) throws {
        try result.encode(to: encoder)
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(run, forKey: .run)
    }
}
#endif
