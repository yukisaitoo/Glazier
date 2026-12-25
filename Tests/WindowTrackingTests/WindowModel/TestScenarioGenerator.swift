import CoreGraphics
@testable import WindowTracking
import Foundation

/// Where the user is, and so what they can do. One rule for what the generator emits and what a shrunk scenario may keep.
struct TestUser {
    struct Window {
        var desktop: Int
        var tabs = 1
        var activeTab = 0
        var isFullscreen = false
        var isMinimized = false
    }
    enum Place: Equatable {
        case desktop(Int)
        case fullscreen(window: Int)
    }

    /// In created order, as the actions name them.
    private(set) var windows: [Window]
    private var place = Place.desktop(0)
    /// The desktop in front, or last in front.
    private var desktop = 0

    init(_ preexisting: [TestOsBehaviour.PreexistingWindow]) {
        windows = preexisting.map {
            Window(desktop: $0.desktop, tabs: $0.tabs, activeTab: $0.tabs - 1, isFullscreen: $0.isFullscreen)
        }
    }

    /// False when the user cannot do it from here, and then this value is of no more use. An action naming a window that
    /// was never created is a model no-op and constrains nothing.
    mutating func perform(_ action: TestUserAction) -> Bool {
        switch action {
        case .newWindow:
            windows.append(Window(desktop: desktop))
            place = .desktop(desktop)
        case .switchDesktop:
            desktop = 1 - desktop
            place = .desktop(desktop)
        case .show:
            break
        case .openTab(let w), .switchTab(let w, _), .enterFullscreen(let w), .switchToSpace(let w), .minimize(let w),
             .restoreFromDock(let w):
            guard windows.indices.contains(w) else { return true }
            return perform(action, on: w)
        }
        return true
    }

    /// `home` is the Space the window is on. Its tabs and buttons are only in reach there, and not while it is in the Dock.
    /// A fullscreen window has no minimize button. The model's Dock restore changes no Space, so it is only allowed on the
    /// window's own desktop.
    private mutating func perform(_ action: TestUserAction, on index: Int) -> Bool {
        var window = windows[index]
        let home = window.isFullscreen ? Place.fullscreen(window: index) : .desktop(window.desktop)
        let isInReach = !window.isMinimized && place == home
        switch action {
        case .openTab:
            guard isInReach else { return false }
            window.activeTab = window.tabs
            window.tabs += 1
        case .switchTab(_, let tab):
            guard isInReach else { return false }
            window.activeTab = tab
        case .enterFullscreen:
            guard isInReach, !window.isFullscreen else { return false }
            window.isFullscreen = true
            place = .fullscreen(window: index)
        case .switchToSpace:
            guard !window.isMinimized else { return false }
            place = home
            if case .desktop(let number) = home { desktop = number }
        case .minimize:
            guard isInReach, !window.isFullscreen else { return false }
            window.isMinimized = true
        case .restoreFromDock:
            guard window.isMinimized, place == home else { return false }
            window.isMinimized = false
        case .newWindow, .switchDesktop, .show:
            break
        }
        windows[index] = window
        return true
    }
}

/// Generates random-but-VALID `TestScenario`s and shrinks any failing one to a minimal repro.
///
/// The hand-written scenarios cover the races we already thought of; this covers the ones we didn't.
///
/// Determinism is the whole design. A seeded LCG means seed N always yields the same scenario, so the suite
/// runs a FIXED set of seeds as an ordinary regression test — no flake, no "it failed on CI once". The
/// shrinker exists because a 30-action failure teaches nothing: delta-debug drops actions while the failure
/// survives, and what's left is usually 4–6 actions you can read.
struct TestScenarioGenerator {
    /// Deterministic LCG (Knuth MMIX constants). The system generator can't be seeded and libc `random()` seeds
    /// global state, and a generative test that can't be replayed exactly is worse than none.
    private struct Rng {
        private var state: UInt64
        init(seed: UInt64) { state = seed &* 6364136223846793005 &+ 1442695040888963407 }
        mutating func next(_ bound: Int) -> Int {
            state = state &* 6364136223846793005 &+ 1442695040888963407
            return Int((state >> 33) % UInt64(max(1, bound)))
        }
        mutating func bool() -> Bool { next(2) == 0 }
    }

    /// Build one scenario. Only actions the user can perform are emitted: one naming a tab that isn't there is a no-op in
    /// the model, and a scenario full of no-ops tests nothing and shrinks badly. How the OS behaves is part of the input,
    /// because it decides which races are reachable. `length` is a target: the last action's Space hop and the closing
    /// show can add two more.
    static func scenario(seed: UInt64, length: Int = 14) -> (TestScenario, TestOsBehaviour) {
        var rng = Rng(seed: seed)
        var os = TestOsBehaviour(duplicateTitles: rng.bool(), reusesTabWindows: rng.bool(), tabBarResizesWindow: rng.bool(),
                                 composedWindowTitles: rng.bool())
        for _ in 0..<rng.next(4) {
            os.preexisting.append(.init(pid: pid_t(1 + rng.next(2)), tabs: 1 + rng.next(3), isFullscreen: rng.next(4) == 0,
                                        tabsFrozenAtWindowedFrame: rng.bool(), desktop: rng.next(2)))
        }
        var user = TestUser(os.preexisting)
        // The app looks for windows as it starts and for their inactive tabs right after (see `show` for why that takes
        // two), before the user does anything.
        var actions: TestScenario = os.preexisting.isEmpty ? [] : [.show, .show]
        func perform(_ steps: TestScenario) -> Bool {
            var next = user
            guard steps.allSatisfy({ next.perform($0) }) else { return false }
            user = next
            actions += steps
            return true
        }
        while actions.count < length {
            guard !user.windows.isEmpty else { _ = perform([.newWindow(pid: 1)]); continue }
            let w = rng.next(user.windows.count)
            let action: TestUserAction
            switch rng.next(9) {
            case 0: action = .newWindow(pid: pid_t(1 + rng.next(2)))    // two apps, for clusters across apps
            case 1: action = .openTab(window: w)
            case 2 where user.windows[w].tabs > 1:                      // to another tab: its own is a model no-op
                action = .switchTab(window: w, tab: (user.windows[w].activeTab + 1 + rng.next(user.windows[w].tabs - 1))
                    % user.windows[w].tabs)
            case 3: action = .enterFullscreen(window: w)
            case 4: action = .switchToSpace(window: w)
            case 5: action = .minimize(window: w)
            case 6: action = .restoreFromDock(window: w)
            case 7: action = .switchDesktop
            default: action = .show
            }
            // Clicking a window on another Space goes there first.
            if !perform([action]), !perform([.switchToSpace(window: w), action]) { actions.append(.show) }
        }
        // end on a show: the ground-truth property is about what the switcher displays
        if actions.last != .show { actions.append(.show) }
        return (actions, os)
    }

    /// Run one scenario under every ordering; nil if it stays correct.
    static func failure(_ scenario: TestScenario, _ os: TestOsBehaviour)
            -> (ordering: TestScenarioSimulator.Ordering, handover: TestScenarioSimulator.HandoverOrder,
                late: TestScenarioSimulator.LateRead, failures: [String])? {
        TestScenarioSimulator.fuzzFailure(scenario, os, requireCompleteGroups: true)
    }

    /// Can a user perform this sequence? `shrink` drops actions blindly, and a candidate nobody could perform "fails" for
    /// something the app is not responsible for: dropping a `switchToSpace` leaves a click on a window sitting on another
    /// Space, and dropping a `newWindow` renumbers every later window.
    static func isReachable(_ scenario: TestScenario, _ preexisting: [TestOsBehaviour.PreexistingWindow] = []) -> Bool {
        var user = TestUser(preexisting)
        return scenario.allSatisfy { user.perform($0) }
    }

    /// Delta-debug: repeatedly try dropping each action, keeping any drop that PRESERVES a failure. Compares
    /// only that it still fails, not how — a smaller scenario often trips the same bug through a shorter
    /// path, which is exactly what we want to read.
    static func shrink(_ scenario: TestScenario, _ os: TestOsBehaviour) -> TestScenario {
        var best = scenario
        var improved = true
        while improved, best.count > 1 {
            improved = false
            // Never drop a TRAILING `show`. The end-of-run property is about a SETTLED state, and a `show` is
            // what settles one — it carries the discovery of any tab minted by a switch. Dropping it yields
            // "failures" that are just scenarios judged mid-flight.
            // Nor the LEADING ones of a desktop that was there before the app: it looks for windows as it starts.
            let droppable = best.indices.dropFirst(os.preexisting.isEmpty ? 0 : 2).dropLast(best.last == .show ? 1 : 0)
            for i in droppable {
                var candidate = best
                candidate.remove(at: i)
                if isReachable(candidate, os.preexisting), failure(candidate, os) != nil {
                    best = candidate
                    improved = true
                    break
                }
            }
        }
        return best
    }

    /// Seeds whose scenarios currently FAIL, so the sweep can stay green while they are triaged one at a
    /// time. Never add to it to make a red build pass without first reading the repro and writing down what it
    /// is: `TestScenarioGenerator.scenario(seed:)` then `shrink`. When to recompute it:
    /// docs/window-tracking/simulator.md "Random scenarios".
    ///
    /// The committed sweep is kept small (`testGeneratedScenariosStayCorrect`) because each scenario runs
    /// under every interleaving, and the time is better spent on orderings than on seeds.
    ///
    /// When a seed does land here and the cause is in `matchSiblings`, resist bolting on another guard: it is
    /// pinned by several tests and deserves a considered change.
    static let knownFailingSeeds: Set<UInt64> = []

    private struct SweptFailure {
        let seed: UInt64
        let scenario: TestScenario
        let os: TestOsBehaviour
    }

    /// Sweep `seeds`; returns the LOWEST-seed failure, already shrunk, rendered as a ready-to-paste scenario.
    ///
    /// Seeds are independent and the kernel is pure, so the sweep fans out across the cores. Reporting stays
    /// deterministic because the LOWEST seed wins rather than whichever core lands first, and only that one is
    /// shrunk.
    static func sweepFailure(seeds: Range<UInt64>) -> String? {
        let swept = seeds.filter { !knownFailingSeeds.contains($0) }
        let lock = NSLock()
        var lowest: SweptFailure? = nil
        DispatchQueue.concurrentPerform(iterations: swept.count) { i in
            let seed = swept[i]
            lock.lock()
            let outranked = lowest.map { $0.seed < seed } ?? false
            lock.unlock()
            guard !outranked else { return }
            let (scenario, os) = self.scenario(seed: seed)
            guard failure(scenario, os) != nil else { return }
            lock.lock()
            if lowest.map({ seed < $0.seed }) ?? true {
                lowest = SweptFailure(seed: seed, scenario: scenario, os: os)
            }
            lock.unlock()
        }
        guard let found = lowest else { return nil }
        let minimal = shrink(found.scenario, found.os)
        // `shrink` keeps only failing candidates, so the shrunk scenario still fails; it is labelled with the
        // ordering it fails under, which need not be the original's
        guard let (ordering, handover, late, failures) = failure(minimal, found.os) else {
            return "seed \(found.seed) (\(found.os)) failed, but its shrunk scenario passes"
        }
        return """
            seed \(found.seed) (\(found.os)) shrunk to \(minimal.count) action(s) from \(found.scenario.count), \
            which breaks under ordering .\(ordering) handover .\(handover) lateRead .\(late):
              [\(minimal.map { "\($0)" }.joined(separator: ", "))]
              \(failures.joined(separator: "\n  "))
            """
    }
}
