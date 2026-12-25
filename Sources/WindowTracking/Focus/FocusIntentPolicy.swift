import Foundation
import CoreGraphics

/// Names one focus request; only identity matters.
struct FocusGeneration: RawRepresentable, Hashable {
    let rawValue: UInt64
}

/// **Whether a switch that reported success left another app's window over its target**. See
/// docs/window-tracking/focus.md "Checking that it worked".
struct FocusOutcomePolicy {
    struct Surface {
        let wid: CGWindowID
        let pid: pid_t
        let layer: Int
        let bounds: CGRect
        let alpha: Double
    }

    /// Re-read at the execution boundary: a native click or Cmd-Tab does not create a Glazier generation.
    /// Unknown focus and work delayed past `FocusIntentPolicy.horizon` are not grounds for moving another
    /// window.
    static func mayRaise(_ targetWid: CGWindowID, _ targetPid: pid_t, frontPid: pid_t?, focusedWid: CGWindowID?,
                         current: Bool, now: TimeInterval, deadline: TimeInterval) -> Bool {
        current && now <= deadline && frontPid == targetPid && focusedWid == targetWid
    }

    static func needsRaise(_ targetWid: CGWindowID, _ targetPid: pid_t, frontPid: pid_t?, current: Bool,
                           surfaces: [Surface]) -> Bool {
        guard current, frontPid == targetPid,
              let targetIndex = surfaces.firstIndex(where: { $0.wid == targetWid }) else { return false }
        let target = surfaces[targetIndex]
        return surfaces[..<targetIndex].contains {
            $0.layer == 0 && $0.alpha > 0 && $0.pid != targetPid && $0.bounds.intersects(target.bounds)
        }
    }
}

/// **Which of several in-flight focus operations may still touch the screen.** `Window.focus()` puts the whole
/// activate-key-raise sequence on a shared queue and returns without waiting, so two quick switches are two concurrent
/// operations that finish in any order. Checking here before each step stops an older one. See
/// docs/window-tracking/focus.md "Two switches at once".
///
/// This is that rule as a pure function; `FocusIntents` holds it behind a lock and `Window.focus()` does the actual
/// calls.
struct FocusIntentPolicy {
    /// The process-wide AX messaging timeout (`AXUIElement.globalMessagingTimeoutInSeconds`), which is the
    /// longest a step can plausibly have been blocked. Past it, the front the user is looking at is more likely one they
    /// chose than one Glazier owes them.
    static let horizon: TimeInterval = 1

    struct Intent {
        let generation: FocusGeneration
        let wid: CGWindowID
        let pid: pid_t
        let at: TimeInterval
    }

    private var nextGeneration = UInt64(1)
    private(set) var current: Intent?
    /// **The switch Glazier has asked for and not yet heard about.** Until the read after it answers
    /// (`FocusedWindowReads.afterFocusing`), what the app would say about its focused window is about the window the
    /// user is LEAVING. Readers go through `awaitedAnswer`, and none writes the order from the request either.
    private var awaited: Intent?
    /// A focus was asked for. It supersedes whatever was pending.
    mutating func request(wid: CGWindowID, pid: pid_t, now: TimeInterval) -> FocusGeneration {
        let generation = FocusGeneration(rawValue: nextGeneration)
        nextGeneration += 1
        current = Intent(generation: generation, wid: wid, pid: pid, at: now)
        awaited = current
        return generation
    }

    /// The app answered where focus landed. Only the app the pending switch aimed at can answer for it, so a
    /// read about anyone else leaves it waiting.
    mutating func heardBack(pid: pid_t) {
        guard awaited?.pid == pid else { return }
        awaited = nil
    }

    /// Bounded by `horizon`: an operation that bailed before its read never answers at all, and past that horizon what
    /// the app says is more likely the user's own doing. It runs from the operation's last step (`noteStep`), not the
    /// request; why is in docs/window-tracking/focus.md.
    func awaitedAnswer(now: TimeInterval) -> Intent? {
        guard let awaited, now - awaited.at <= Self.horizon else { return nil }
        return awaited
    }

    /// **Is the read after a switch too early to believe?** The focus calls return before the app has moved its key
    /// window, so a read that lands first names the window being LEFT. An answer naming another window of the awaited
    /// app is asked again; one that still names it after `earlyAnswerRereads` is the truth, a switch that did not
    /// take. Measured: docs/window-tracking/focus.md "Hearing where the focus landed".
    func answeredTooEarly(pid: pid_t, wid: CGWindowID?, attempt: Int, now: TimeInterval) -> Bool {
        guard let wid, attempt < Self.earlyAnswerRereads, let awaited = awaitedAnswer(now: now) else { return false }
        return awaited.pid == pid && awaited.wid != wid
    }

    static let earlyAnswerRereads = 3
    static let earlyAnswerRereadDelay: TimeInterval = 0.1

    /// **An app too busy to answer has not answered.** The read's 250ms cap expiring is `.appUnresponsive`, and it
    /// propagates, so `AxCallScheduler` asks again within its 60-second retry budget
    /// (`testFocusedWindowReadPropagatesOnlyBusyErrors`). Read as "no window" the answer would be lost for good, since
    /// a busy app that recovers posts no focus change. Any other failure is the app's answer: no window.
    static func focusedWindowAnswer<T>(_ read: () throws -> T?) throws -> T? {
        do { return try read() } catch AxError.appUnresponsive { throw AxError.appUnresponsive } catch { return nil }
    }

    /// `Window.focus()` also lands on our own window, which AppKit fronts. Pending operations still have to stop.
    mutating func supersede() {
        current = nil
        awaited = nil
    }

    /// May the operation stamped `generation` run its next step?
    func mayProceed(_ generation: FocusGeneration) -> Bool {
        current?.generation == generation
    }

    /// The operation stamped `generation` moved its target in the z-order, or is asking where focus landed. A step can
    /// land seconds after the request, when the app was too busy for it.
    mutating func noteStep(_ generation: FocusGeneration, now: TimeInterval) {
        guard let awaited, awaited.generation == generation else { return }
        self.awaited = Intent(generation: generation, wid: awaited.wid, pid: awaited.pid, at: now)
    }
}

/// The lock-holding shell around `FocusIntentPolicy`, since focus operations run on several queue workers at
/// once. It branches on nothing: every decision is the policy's.
class FocusIntents {
    static let shared = FocusIntents()
    private let lock = NSLock()
    private var policy = FocusIntentPolicy()

    private func withPolicy<T>(_ body: (inout FocusIntentPolicy) -> T) -> T {
        lock.lock()
        defer { lock.unlock() }
        return body(&policy)
    }

    func request(wid: CGWindowID, pid: pid_t) -> FocusGeneration {
        withPolicy { $0.request(wid: wid, pid: pid, now: ProcessInfo.processInfo.systemUptime) }
    }

    func supersede() {
        withPolicy { $0.supersede() }
    }

    func mayProceed(_ generation: FocusGeneration) -> Bool {
        withPolicy { $0.mayProceed(generation) }
    }

    func noteStep(_ generation: FocusGeneration) {
        withPolicy { $0.noteStep(generation, now: ProcessInfo.processInfo.systemUptime) }
    }

    func heardBack(pid: pid_t) {
        withPolicy { $0.heardBack(pid: pid) }
    }

    func answeredTooEarly(pid: pid_t, wid: CGWindowID?, attempt: Int) -> Bool {
        withPolicy { $0.answeredTooEarly(pid: pid, wid: wid, attempt: attempt, now: ProcessInfo.processInfo.systemUptime) }
    }

    /// Is Glazier still waiting to hear where its own switch into this app landed? See
    /// `FocusIntentPolicy.awaited`.
    func isAwaitingAnswer(from pid: pid_t) -> Bool {
        withPolicy { $0.awaitedAnswer(now: ProcessInfo.processInfo.systemUptime)?.pid == pid }
    }
}
