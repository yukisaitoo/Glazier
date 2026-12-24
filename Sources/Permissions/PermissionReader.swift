import ApplicationServices
import CoreGraphics
import Foundation
import OSLog
import PrivateAPI
import ScreenCaptureKit
import Synchronization

/// Reads the two permissions from macOS. Every read can wait on another process, so none runs on the main thread.
enum PermissionReader {
    struct Reading: Sendable {
        var accessibility: PermissionStatus
        /// Nil when macOS gave no answer in time or failed to give one. That is unknown, not a denial.
        var screenRecording: PermissionStatus?
    }

    static let accessibilityService = "kTCCServiceAccessibility"
    static let screenRecordingService = "kTCCServiceScreenCapture"
    private static let log = Logger(subsystem: Bundle.main.bundleIdentifier ?? "Glazier", category: "permissions")

    @concurrent
    static func read() async -> Reading {
        Reading(accessibility: accessibility(), screenRecording: await screenRecording())
    }

    /// Whether the app has no entry at all in a permission's list in System Settings, or nil if macOS cannot say.
    /// See docs/research/permissions.md "The permission prompt only shows while the app has no entry".
    @concurrent
    static func hasNoEntry(_ service: String) async -> Bool? {
        let answer = TccPreflight(service as CFString)
        return answer == TccUnavailable ? nil : answer == 2
    }

    private static func accessibility() -> PermissionStatus {
        // The public AXIsProcessTrusted can go on giving the old answer after a change. The private call asks the
        // permission daemon each time. See docs/research/permissions.md "AXIsProcessTrusted can hold a stale answer".
        let answer = TccCheckOwnAccess(accessibilityService as CFString)
        if answer != TccUnavailable { return answer == 1 ? .granted : .notGranted }
        return AXIsProcessTrusted() ? .granted : .notGranted
    }

    private static func screenRecording() async -> PermissionStatus? {
        if otherAppsWindowTitlesAreVisible() { return .granted }
        // No entry means not granted. Asking anyway would show the prompt and put the app back in the list the
        // moment the user removed it. Prompting is for the Grant button.
        if await hasNoEntry(screenRecordingService) == true { return .notGranted }
        return await shareableContentIsReadable().map { $0 ? .granted : .notGranted }
    }

    /// Without Screen Recording the window server blanks the title of every ordinary window of another process.
    /// Some system windows on other layers keep theirs, which is why only layer 0 counts.
    /// See docs/research/permissions.md "Screen Recording changes show in window titles at once".
    private static func otherAppsWindowTitlesAreVisible() -> Bool {
        let ownProcess = ProcessInfo.processInfo.processIdentifier
        guard let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] else { return false }
        return windows.contains { window in
            window[kCGWindowOwnerPID as String] as? pid_t != ownProcess
                && window[kCGWindowLayer as String] as? Int == 0
                && !(window[kCGWindowName as String] as? String ?? "").isEmpty
        }
    }

    /// Whether ScreenCaptureKit lists content, which it only does with the permission. Nil when it failed for another
    /// reason, or has not answered within 6 seconds: the call can hang, and it cannot be cancelled.
    private static func shareableContentIsReadable() async -> Bool? {
        await askForShareableContent().value()
    }

    /// Only one error is about the permission (docs/research/live-testing.md "Capturing a window by ID needs Screen
    /// Recording"). The others say that the capture service was interrupted or found no display.
    static func isReadable(hasContent: Bool, error: Error?) -> Bool? {
        guard let error else { return hasContent ? true : nil }
        return (error as? SCStreamError)?.code == .userDeclined ? false : nil
    }

    // Not async: the awaitable form of the ScreenCaptureKit call would have to finish before a timeout could be reported.
    private static func askForShareableContent() -> FirstAnswer {
        let answer = FirstAnswer()
        SCShareableContent.getExcludingDesktopWindows(true, onScreenWindowsOnly: false) { content, error in
            if let error { log.notice("ScreenCaptureKit listed nothing: \(error)") }
            answer.give(isReadable(hasContent: content != nil, error: error))
        }
        DispatchQueue.global().asyncAfter(deadline: .now() + 6) { answer.give(nil) }
        return answer
    }
}

/// Hands the first value it is given to whoever waits for it. Later values are dropped.
private final class FirstAnswer: Sendable {
    private enum State {
        case waiting(CheckedContinuation<Bool?, Never>?)
        case given(Bool?)
    }

    private let state = Mutex(State.waiting(nil))

    func give(_ value: Bool?) {
        let waiter: CheckedContinuation<Bool?, Never>? = state.withLock { state in
            guard case .waiting(let waiter) = state else { return nil }
            state = .given(value)
            return waiter
        }
        waiter?.resume(returning: value)
    }

    func value() async -> Bool? {
        await withCheckedContinuation { continuation in
            let ready: Bool?? = state.withLock { state in
                if case .given(let value) = state { return .some(value) }
                state = .waiting(continuation)
                return nil
            }
            if let ready { continuation.resume(returning: ready) }
        }
    }
}
