import Foundation
@testable import Permissions
import Settings
import Testing
import TestSupport

@MainActor
@Suite struct PermissionTrackerTests {
    /// Stands in for macOS: answers reads from a script and records what was asked of it.
    private actor FakeSystem {
        private var answers: [PermissionReader.Reading]
        private(set) var skipArguments: [Bool] = []
        private(set) var sleeps: [TimeInterval] = []
        private var held: CheckedContinuation<Void, Never>?
        private var holdsNextRead = false

        /// The last answer repeats once the script runs out.
        init(_ answers: [PermissionReader.Reading]) {
            self.answers = answers
        }

        var reads: Int { skipArguments.count }

        func read(skipped: Bool) async -> PermissionReader.Reading {
            skipArguments.append(skipped)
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
            PermissionTracker.System(read: { await self.read(skipped: $0) }, sleep: { await self.slept($0) })
        }
    }

    private typealias Reading = PermissionReader.Reading

    private func tracker(_ fake: FakeSystem, _ name: String = #function) throws -> PermissionTracker {
        PermissionTracker(settings: SettingsStore(defaults: try TemporaryDefaults.empty("PermissionTracker.\(name)")), system: fake.system)
    }

    @Test func aReadingSetsBothStatusesAndIsAnnouncedOnce() async throws {
        let fake = FakeSystem([Reading(accessibility: .granted, screenRecording: .skipped)])
        let tracker = try tracker(fake)
        var announced: [[PermissionStatus]] = []
        tracker.onReading = { announced.append([tracker.accessibility, tracker.screenRecording]) }
        #expect(tracker.accessibility == .notGranted)
        tracker.checkSoon()
        await tracker.settled()
        #expect(announced == [[.granted, .skipped]])
        #expect(await fake.sleeps.isEmpty)
    }

    @Test func anUnknownScreenRecordingKeepsTheLastStatusAndRetriesThreeTimes() async throws {
        let unknown = Reading(accessibility: .granted, screenRecording: nil)
        let fake = FakeSystem([Reading(accessibility: .granted, screenRecording: .granted), unknown])
        let tracker = try tracker(fake)
        tracker.checkSoon()
        await tracker.settled()
        tracker.checkSoon()
        await tracker.settled()
        #expect(tracker.screenRecording == .granted)
        #expect(await fake.sleeps == [1, 2, 4])
        #expect(await fake.reads == 5)
    }

    @Test func aKnownAnswerStopsTheRetries() async throws {
        let unknown = Reading(accessibility: .granted, screenRecording: nil)
        let fake = FakeSystem([unknown, Reading(accessibility: .granted, screenRecording: .notGranted)])
        let tracker = try tracker(fake)
        tracker.checkSoon()
        await tracker.settled()
        #expect(tracker.screenRecording == .notGranted)
        #expect(await fake.sleeps == [1])
        #expect(await fake.reads == 2)
    }

    @Test func requestsMadeDuringAReadShareOneMoreRead() async throws {
        let fake = FakeSystem([Reading(accessibility: .notGranted, screenRecording: .notGranted)])
        let tracker = try tracker(fake)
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

    @Test func theSkipSettingIsPassedToTheReadAndSurvivesANewTracker() async throws {
        let fake = FakeSystem([Reading(accessibility: .granted, screenRecording: .skipped)])
        let defaults = try TemporaryDefaults.empty("PermissionTracker.\(#function)")
        let tracker = PermissionTracker(settings: SettingsStore(defaults: defaults), system: fake.system)
        tracker.checkSoon()
        await tracker.settled()
        tracker.setScreenRecordingSkipped(true)
        await tracker.settled()
        #expect(await fake.skipArguments == [false, true])
        #expect(PermissionTracker(settings: SettingsStore(defaults: defaults), system: fake.system).screenRecordingSkipSetting)
        tracker.setScreenRecordingSkipped(false)
        await tracker.settled()
        #expect(await fake.skipArguments == [false, true, false])
        #expect(defaults.object(forKey: PermissionTracker.screenRecordingSkipped.name) == nil)
    }
}
