import CoreGraphics
@testable import WindowTracking
import Foundation

/// Drives the pure `WindowEventReducer` from an initial `TrackedWindowState` through a sequence of steps, so an
/// adapter-layer regression becomes a failing unit test instead of a live session.
///
/// The runner stands in for the IO shell: `removeWindow` is applied via a pure twin; async requests (AX
/// reads, WS queries) are recorded, and the caller supplies their results as later inputs, so it picks every ordering
/// (races are data here). A surface replacement is NOT modelled: after `.windowDestroyed`, a new wid with the same AX
/// element enters through `.track` at the back, where the shell gives it the old one's focus time and creation order
/// (`TrackedWindowState.inheritRetiredSurface`).
/// Attention is shell-side too: `AttentionEngine` decides which window an activation, an AX focus answer or a
/// click names and commits it as `.attentionCommitted`, so a replay that wants the MRU to move feeds that input
/// itself.
final class TestReducerRunner {
    /// One step of a replay: a reducer input, or a shell action the reducer doesn't own (each case says which).
    enum Step {
        case input(ReducerInput)
        /// the shell appended a discovered window (`findOrCreate`/`appendWindow`, which precedes its
        /// `discoveryLanded` input; assigns `lastFocusOrder` like `Windows.appendWindow`)
        case track(TrackedWindow)
        /// ambient Space topology the reducer reads but doesn't own (a fullscreen transition / Space switch)
        case setSpaces(visible: [UInt64])
    }

    private(set) var state: TrackedWindowState
    /// every async OS request the reducer made (AX reads / WS queries / discoveries), in order
    private(set) var requests = [ReducerEffect]()
    /// every `.refreshUi` the reduction asked for, in order. Recorded because it is the reducer's ONLY way
    /// to repaint a switcher that is ALREADY OPEN, so a state flip that emits none is a defect the user
    /// sees: the tile keeps the stale value until the panel is closed and reopened (the un-minimize case).
    private(set) var refreshes = [(wids: [CGWindowID], onlyWhileSwitcherOpen: Bool)]()
    /// every window whose captures the reduction asked to hold until its restore animation ends, in order
    private(set) var deferredCaptures = [CGWindowID]()
    /// stands in for the shell's `systemUptime` stamp (see `.input`)
    private var clock: TimeInterval = 1
    private let tick: TimeInterval = 0.001

    init(initial: TrackedWindowState) { state = initial }

    /// The windows a list would show, in the order of their numbers.
    var listed: [CGWindowID] { state.windows.filter { !$0.isPhantom }.map(\.wid).sorted() }

    /// Run all steps; returns self for chaining into assertions.
    @discardableResult
    func run(_ steps: [Step]) -> TestReducerRunner {
        for step in steps { perform(step) }
        return self
    }

    func perform(_ step: Step) {
        switch step {
        case .track(var window):
            window.lastFocusOrder = state.windows.count
            state.windows.append(window)
        case .setSpaces(let visible):
            state.visibleSpaces = visible
        case .input(let input):
            // What the shell stamps on every dispatch (`TrackedWindowState.now`): replayed, not read from a
            // clock. An input that carries its own `now` sets it; anything else advances by a tick. Always
            // above zero, since zero is "never focused" and could not move the MRU.
            clock = max(clock + tick, inputTime(input) ?? 0)
            state.now = clock
            WindowEventReducer.reduce(&state, input).forEach(apply)
        }
    }

    /// The model-affecting effects get pure twins of what the shell does; requests are recorded.
    private func apply(_ effect: ReducerEffect) {
        switch effect {
        case .removeWindow(let wid):
            removeWindowTwin(wid)
        case .discoverWindow, .probeWindowLiveness, .readTitle, .queryWindowServerState, .queryWindowServerStateLater,
             .reconcileAxElementEnd, .invalidateAttention, .refreshSpacesTopology, .refreshSpacesTopologyAndSync:
            requests.append(effect)
        case .refreshUi(let wids, let onlyWhileSwitcherOpen):
            refreshes.append((wids, onlyWhileSwitcherOpen))
        case .deferCaptureUntilRestoreEnds(let wid):
            deferredCaptures.append(wid)
        case .applyFocus, .updateScreenId, .retireSurface, .readFocusedWindowOnActivation, .log:
            break
        }
    }

    /// The model half of `Windows.removeWindows`, for one wid.
    private func removeWindowTwin(_ wid: CGWindowID) {
        guard let i = state.windowIndex(wid) else { return }
        let order = state.windows[i].lastFocusOrder
        state.windows.remove(at: i)
        for j in state.windows.indices where state.windows[j].lastFocusOrder > order {
            state.windows[j].lastFocusOrder -= 1
        }
        state.carried.dropRemovedWindow(wid)
    }

    /// The `now` an input carries, where it carries one — the truest stamp for that step's clock.
    private func inputTime(_ input: ReducerInput) -> TimeInterval? {
        switch input {
        case .windowCreated(_, let now, _), .windowOrderedIn(_, let now, _),
             .windowFocused(_, let now), .appActivated(_, let now),
             .spaceMembershipChanged(_, _, _, let now, _), .attentionCommitted(_, let now):
            return now
        default:
            return nil
        }
    }
}

extension TrackedWindowState {
    /// The window at the front of the MRU, i.e. the one the model currently calls "where the user is".
    var mruFrontWid: CGWindowID? { windows.first { $0.lastFocusOrder == 0 }?.wid }
    /// Every window, most recently focused first.
    var mruWids: [CGWindowID] { windows.sorted { $0.lastFocusOrder < $1.lastFocusOrder }.map(\.wid) }
}

/// The shared `TrackedWindow` fixture for the reducer tests: an ordinary visible window.
func trackedWindow(_ wid: CGWindowID, _ pid: pid_t, _ title: String? = nil, order: Int, isMinimized: Bool = false,
                   spaceIds: [UInt64] = [1],
                   size: CGSize? = CGSize(width: 800, height: 600), position: CGPoint? = CGPoint(x: 10, y: 10),
                   cgsPhantomLatch: Bool = false, isOrderedIn: Bool = false, creationOrder: Int? = nil) -> TrackedWindow {
    TrackedWindow(wid: wid, pid: pid, title: title ?? "w\(wid)", size: size, position: position,
        spaceIds: spaceIds, isMinimized: isMinimized, cgsPhantomLatch: cgsPhantomLatch,
        isOrderedIn: isOrderedIn, lastFocusOrder: order, creationOrder: creationOrder ?? Int(wid))
}
