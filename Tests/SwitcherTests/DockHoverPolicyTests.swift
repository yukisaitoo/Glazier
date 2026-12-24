import CoreGraphics
@testable import Switcher
import Testing

@Suite struct DockHoverPolicyTests {
    private typealias Policy = DockHoverPolicy

    /// Carries the policy's effects out as `DockPreviews` does, with a panel that says it has gone from inside the call
    /// that takes it away. Two apps have an icon each on a Dock at the bottom, and `windowless` has no window.
    private final class Previews {
        static let mail: pid_t = 1, notes: pid_t = 2, windowless: pid_t = 3
        static let away = CGPoint(x: 700, y: 700)
        /// Up while an app's preview is.
        private(set) var shownApp: pid_t?
        private(set) var isPointerWatched = false
        /// How many checks have been asked for that the test has not let come due.
        private(set) var leaveChecks = 0
        /// The number of the read asked for last.
        private(set) var lastRead: Int?
        private(set) var keptAway: [pid_t] = []
        var now = 100.0
        private var policy = Policy()

        static func icon(_ app: pid_t) -> CGRect { CGRect(x: 100 * CGFloat(app), y: 4, width: 40, height: 40) }
        static func onIcon(_ app: pid_t) -> CGPoint { CGPoint(x: icon(app).midX, y: icon(app).midY) }
        private let panel = CGRect(x: 60, y: 48, width: 200, height: 220)

        func handle(_ event: Policy.Event) { policy.effects(of: event, at: now).forEach(run) }

        private func run(_ effect: Policy.Effect) {
            switch effect {
            case .scheduleRead(let number): lastRead = number
            case .cancelRead: lastRead = nil
            case .show(let preview): show(preview)
            case .hide: hidePanel()
            case .scheduleLeaveCheck: leaveChecks += 1
            case .cancelLeaveCheck: leaveChecks -= 1
            case .watchPointer: isPointerWatched = true
            case .stopWatchingPointer: isPointerWatched = false
            case .keepAway(let hover): keptAway.append(hover.pid)
            }
        }

        private func show(_ preview: Policy.Preview) {
            shownApp = preview.hover.pid
            guard shownApp != Self.windowless else { return hidePanel() }
            handle(.shown(preview))
        }

        /// The panel goes: a window was picked, the switcher opened, or a button went down elsewhere.
        func hidePanel() {
            guard shownApp != nil else { return }
            shownApp = nil
            handle(.hid)
        }

        func move(to point: CGPoint) { handle(.pointerMoved(point, panel: panel)) }

        func letLeaveCheckComeDue(at point: CGPoint) {
            leaveChecks -= 1
            handle(.leaveCheckDue(point, panel: panel))
        }

        func comeBack(_ number: Int, on app: pid_t?, mouseDownAge: Double = 10) {
            handle(.read(number: number, app.map { app in
                let hover = DockPreviewsPolicy.Hover(pid: app, icon: Self.icon(app))
                let preview = Policy.Preview(hover: hover, edge: .bottom, screen: CGRect(x: 0, y: 4, width: 1440, height: 870))
                return Policy.Reading(preview: preview, pointer: Self.onIcon(app), mouseDownAge: mouseDownAge, buttonHeld: false)
            }))
        }

        /// The pointer rests on an app's icon until the Dock has been read.
        func rest(on app: pid_t, mouseDownAge: Double = 10) throws {
            handle(.hovered)
            now += DockPreviewsPolicy.hoverDelay
            comeBack(try #require(lastRead), on: app, mouseDownAge: mouseDownAge)
        }
    }

    private let previews = Previews()

    @Test func restingOnAnIconShowsItsAppAndFollowsThePointer() throws {
        try previews.rest(on: Previews.mail)
        #expect(previews.shownApp == Previews.mail && previews.isPointerWatched)
        // The Dock can say the same twice. The preview is up, so nothing is kept away.
        try previews.rest(on: Previews.mail)
        #expect(previews.shownApp == Previews.mail && previews.keptAway.isEmpty)
    }

    @Test func stoppingWithAPreviewUpLeavesNothingDismissed() throws {
        try previews.rest(on: Previews.mail)
        previews.move(to: Previews.away)
        previews.handle(.stopped)
        #expect(previews.shownApp == nil && !previews.isPointerWatched && previews.leaveChecks == 0 && previews.lastRead == nil)
        // The pointer has not moved since, and the app shows again once previews are back on.
        try previews.rest(on: Previews.mail)
        #expect(previews.shownApp == Previews.mail)
    }

    @Test func anAppWhosePreviewWentComesBackOnlyAfterThePointerHasLeftItsIcon() throws {
        try previews.rest(on: Previews.mail)
        previews.hidePanel()
        #expect(previews.isPointerWatched)
        try previews.rest(on: Previews.mail)
        previews.move(to: Previews.onIcon(Previews.mail))
        try previews.rest(on: Previews.mail)
        #expect(previews.shownApp == nil && previews.keptAway == [Previews.mail, Previews.mail])
        previews.move(to: Previews.away)
        #expect(!previews.isPointerWatched)
        try previews.rest(on: Previews.mail)
        #expect(previews.shownApp == Previews.mail)
    }

    @Test func aClickedAppIsDismissedTheSameWay() throws {
        try previews.rest(on: Previews.mail, mouseDownAge: 0.1)
        #expect(previews.shownApp == nil && previews.isPointerWatched)
        try previews.rest(on: Previews.mail)
        #expect(previews.shownApp == nil)
        previews.move(to: Previews.away)
        try previews.rest(on: Previews.mail)
        #expect(previews.shownApp == Previews.mail)
    }

    @Test func anAppWithNoWindowTakesThePreviewAwayAndDismissesNothing() throws {
        try previews.rest(on: Previews.mail)
        try previews.rest(on: Previews.windowless)
        #expect(previews.shownApp == nil && !previews.isPointerWatched)
        try previews.rest(on: Previews.mail)
        #expect(previews.shownApp == Previews.mail)
    }

    @Test func movingToAnotherAppDismissesNeither() throws {
        try previews.rest(on: Previews.mail)
        try previews.rest(on: Previews.notes)
        #expect(previews.shownApp == Previews.notes)
        try previews.rest(on: Previews.mail)
        #expect(previews.shownApp == Previews.mail)
    }

    @Test func thePreviewGoesAMomentAfterThePointerHasLeft() throws {
        try previews.rest(on: Previews.mail)
        previews.move(to: Previews.onIcon(Previews.mail))
        #expect(previews.leaveChecks == 0)
        previews.move(to: Previews.away)
        previews.move(to: Previews.away)
        #expect(previews.leaveChecks == 1)
        previews.letLeaveCheckComeDue(at: Previews.away)
        #expect(previews.shownApp == nil && previews.leaveChecks == 0)
    }

    @Test func aPointerThatComesBackInTimeKeepsThePreview() throws {
        try previews.rest(on: Previews.mail)
        previews.move(to: Previews.away)
        previews.move(to: Previews.onIcon(Previews.mail))
        #expect(previews.leaveChecks == 0)
        previews.move(to: Previews.away)
        previews.letLeaveCheckComeDue(at: Previews.onIcon(Previews.mail))
        #expect(previews.shownApp == Previews.mail && previews.leaveChecks == 0)
    }

    @Test func anOlderReadLeavesANewerHoverPending() throws {
        try previews.rest(on: Previews.mail)
        previews.handle(.hovered)
        let older = try #require(previews.lastRead)
        previews.handle(.hovered)
        previews.comeBack(older, on: nil)
        // The newer hover is still being read, so a pointer off the icon and the panel does not take the preview away.
        previews.move(to: Previews.away)
        previews.letLeaveCheckComeDue(at: Previews.away)
        #expect(previews.shownApp == Previews.mail && previews.leaveChecks == 1)
        previews.comeBack(older + 1, on: nil)
        previews.letLeaveCheckComeDue(at: Previews.away)
        #expect(previews.shownApp == nil && previews.leaveChecks == 0)
    }

    @Test func aPointerThatStopsOffTheIconBeforeTheDockIsReadLosesThePreview() throws {
        try previews.rest(on: Previews.mail)
        previews.handle(.hovered)
        previews.move(to: Previews.away)
        previews.comeBack(try #require(previews.lastRead), on: nil)
        previews.letLeaveCheckComeDue(at: Previews.away)
        #expect(previews.shownApp == nil)
    }

    @Test func theLeaveCheckIsMadeAgainWhileAHoverIsPending() throws {
        try previews.rest(on: Previews.mail)
        previews.move(to: Previews.away)
        previews.handle(.hovered)
        for _ in 0..<2 {
            previews.now += DockPreviewsPolicy.leaveGrace
            previews.letLeaveCheckComeDue(at: Previews.away)
            #expect(previews.shownApp == Previews.mail && previews.leaveChecks == 1)
        }
        // A read that never comes back holds the preview for `hoverPendingTimeout` and no longer.
        previews.now += DockPreviewsPolicy.hoverPendingTimeout
        previews.letLeaveCheckComeDue(at: Previews.away)
        #expect(previews.shownApp == nil && previews.leaveChecks == 0)
    }
}
