import Foundation
@testable import Permissions
import Testing

@MainActor
@Suite struct PermissionTrackerTests {
    private struct Reading {
        var accessibility: PermissionStatus
        var screenRecording: PermissionStatus?
    }

    /// Stands in for macOS: answers reads from a script and records what was asked of it.
    private actor FakeSystem {
        private var answers: [Reading]
        private(set) var reads = 0
        private(set) var sleeps: [TimeInterval] = []
        private var held: CheckedContinuation<Void, Never>?
        private var holdsNextRead = false

        /// The last answer repeats once the script runs out.
        init(_ answers: [Reading]) {
            self.answers = answers
        }

        func accessibility() -> PermissionStatus { answers[0].accessibility }

        /// The second half of a read, and the slow one.
        func screenRecording() async -> PermissionStatus? {
            reads += 1
            if holdsNextRead {
                holdsNextRead = false
                await withCheckedContinuation { held = $0 }
            }
            return (answers.count > 1 ? answers.removeFirst() : answers[0]).screenRecording
        }

        func slept(_ seconds: TimeInterval) {
            sleeps.append(seconds)
        }

        func holdNextRead() {
            holdsNextRead = true
        }

        func release() {
            held?.resume()
            held = nil
        }

        nonisolated var system: PermissionTracker.System {
            PermissionTracker.System(
                accessibility: { await self.accessibility() }, screenRecording: { await self.screenRecording() },
                sleep: { await self.slept($0) }, hasNoEntry: { _ in true }, ask: { _ in }, openList: { _ in })
        }
    }

    @Test func aReadingSetsBothStatusesAndIsAnnouncedOnce() async {
        let fake = FakeSystem([Reading(accessibility: .granted, screenRecording: .notGranted)])
        let tracker = PermissionTracker(system: fake.system)
        var announced: [[PermissionStatus]] = []
        tracker.onReading = { announced.append([tracker.accessibility, tracker.screenRecording]) }
        #expect(tracker.accessibility == .notGranted)
        tracker.checkSoon()
        await tracker.settled()
        #expect(announced == [[.granted, .notGranted]])
        #expect(await fake.sleeps.isEmpty)
    }

    @Test func anUnknownScreenRecordingKeepsTheLastStatusAndRetriesThreeTimes() async {
        let unknown = Reading(accessibility: .granted, screenRecording: nil)
        let fake = FakeSystem([Reading(accessibility: .granted, screenRecording: .granted), unknown])
        let tracker = PermissionTracker(system: fake.system)
        tracker.checkSoon()
        await tracker.settled()
        tracker.checkSoon()
        await tracker.settled()
        #expect(tracker.screenRecording == .granted)
        #expect(await fake.sleeps == [1, 2, 4])
        #expect(await fake.reads == 5)
    }

    @Test func aKnownAnswerStopsTheRetries() async {
        let unknown = Reading(accessibility: .granted, screenRecording: nil)
        let fake = FakeSystem([unknown, Reading(accessibility: .granted, screenRecording: .notGranted)])
        let tracker = PermissionTracker(system: fake.system)
        tracker.checkSoon()
        await tracker.settled()
        #expect(tracker.screenRecording == .notGranted)
        #expect(await fake.sleeps == [1])
        #expect(await fake.reads == 2)
    }

    private func announcements(of readings: [Reading]) async -> [[PermissionStatus]] {
        let tracker = PermissionTracker(system: FakeSystem(readings).system)
        var announced: [[PermissionStatus]] = []
        tracker.onReading = { announced.append([tracker.accessibility, tracker.screenRecording]) }
        tracker.checkSoon()
        await tracker.settled()
        return announced
    }

    @Test func aFirstReadingWithoutAnAnswerWaitsForTheRetries() async {
        let unknown = Reading(accessibility: .granted, screenRecording: nil)
        #expect(await announcements(of: [unknown, Reading(accessibility: .granted, screenRecording: .granted)]) == [[.granted, .granted]])
        #expect(await announcements(of: [unknown]) == [[.granted, .notGranted]])
    }

    @Test func missingAccessibilityIsAnnouncedAtOnce() async {
        let readings = [nil, PermissionStatus.granted].map { Reading(accessibility: .notGranted, screenRecording: $0) }
        #expect(await announcements(of: readings) == [[.notGranted, .notGranted], [.notGranted, .granted]])
    }

    /// The app's event taps have to go at once, and the Screen Recording check can take six seconds.
    @Test func losingAccessibilityIsAnnouncedBeforeTheScreenRecordingCheckEnds() async {
        let fake = FakeSystem([
            Reading(accessibility: .granted, screenRecording: .granted), Reading(accessibility: .notGranted, screenRecording: .granted)
        ])
        let tracker = PermissionTracker(system: fake.system)
        tracker.checkSoon()
        await tracker.settled()
        var announced: [PermissionStatus] = []
        tracker.onReading = { announced.append(tracker.accessibility) }
        await fake.holdNextRead()
        tracker.checkSoon()
        while await fake.reads == 1 { await Task.yield() }
        #expect(announced == [.notGranted])
        await fake.release()
        await tracker.settled()
        #expect(announced == [.notGranted, .notGranted] && tracker.screenRecording == .granted)
    }

    @Test func requestsMadeDuringAReadShareOneMoreRead() async {
        let fake = FakeSystem([Reading(accessibility: .notGranted, screenRecording: .notGranted)])
        let tracker = PermissionTracker(system: fake.system)
        await fake.holdNextRead()
        tracker.checkSoon()
        while await fake.reads == 0 { await Task.yield() }
        tracker.checkSoon()
        tracker.checkSoon()
        tracker.checkSoon()
        await fake.release()
        await tracker.settled()
        #expect(await fake.reads == 2)
    }

    private func whatARequestDoes(hasNoEntry: Bool?, list: AccessibilityList) async -> [String] {
        var system = FakeSystem([Reading(accessibility: .notGranted, screenRecording: .notGranted)]).system
        var done: [String] = []
        system.hasNoEntry = { _ in hasNoEntry }
        system.ask = { _ in done.append("ask") }
        system.openList = { _ in done.append("open") }
        await PermissionTracker(system: system, list: list).request(.accessibility).value
        return done
    }

    @Test func aRequestAsksOnceAndThenOpensTheList() async {
        #expect(await whatARequestDoes(hasNoEntry: true, list: .switches) == ["ask"])
        #expect(await whatARequestDoes(hasNoEntry: nil, list: .switches) == ["ask"])
        #expect(await whatARequestDoes(hasNoEntry: false, list: .switches) == ["open"])
    }

    /// macOS 27.3 may answer a new app's request with nothing on screen, and the button must not seem dead.
    @Test func aRequestAlwaysOpensTheListOfMacOS273() async {
        for hasNoEntry in [true, false, nil] {
            #expect(await whatARequestDoes(hasNoEntry: hasNoEntry, list: .override) == ["ask", "open"])
        }
    }
}
