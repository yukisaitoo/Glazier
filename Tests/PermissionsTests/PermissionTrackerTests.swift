import Foundation
@testable import Permissions
import Testing

@MainActor
@Suite struct PermissionTrackerTests {
    /// Stands in for macOS: answers reads from a script and records what was asked of it.
    private actor FakeSystem {
        private var answers: [PermissionReader.Reading]
        private(set) var reads = 0
        private(set) var sleeps: [TimeInterval] = []
        private var held: CheckedContinuation<Void, Never>?
        private var holdsNextRead = false

        /// The last answer repeats once the script runs out.
        init(_ answers: [PermissionReader.Reading]) {
            self.answers = answers
        }

        func read() async -> PermissionReader.Reading {
            reads += 1
            if holdsNextRead {
                holdsNextRead = false
                await withCheckedContinuation { held = $0 }
            }
            return answers.count > 1 ? answers.removeFirst() : answers[0]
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
            PermissionTracker.System(read: { await self.read() }, sleep: { await self.slept($0) })
        }
    }

    private typealias Reading = PermissionReader.Reading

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
}
