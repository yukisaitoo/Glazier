@testable import Permissions
import XCTest

final class PermissionFlowTests: XCTestCase {
    /// Accessibility first; revoking it walks back to step 1, because the step is derived from status, never from
    /// a stored cursor.
    func testLiveStepIsAccessibilityThenScreenRecordingThenNone() {
        XCTAssertEqual(PermissionFlow.liveStep(accessibility: .notGranted, screenRecording: .notGranted), .accessibility)
        XCTAssertEqual(PermissionFlow.liveStep(accessibility: .granted, screenRecording: .notGranted), .screenRecording)
        XCTAssertNil(PermissionFlow.liveStep(accessibility: .granted, screenRecording: .granted))
        XCTAssertEqual(PermissionFlow.liveStep(accessibility: .notGranted, screenRecording: .granted), .accessibility)
    }

    /// A step not yet reached is `.upcoming` even with the same status it has while live; a resolved step stays
    /// `.done` while an earlier one is live again.
    func testCardStateIsPositional() {
        XCTAssertEqual(PermissionFlow.state(of: .accessibility, accessibility: .notGranted, screenRecording: .notGranted), .live)
        XCTAssertEqual(PermissionFlow.state(of: .screenRecording, accessibility: .notGranted, screenRecording: .notGranted), .upcoming)
        XCTAssertEqual(PermissionFlow.state(of: .accessibility, accessibility: .granted, screenRecording: .notGranted), .done)
        XCTAssertEqual(PermissionFlow.state(of: .screenRecording, accessibility: .granted, screenRecording: .granted), .done)
        XCTAssertEqual(PermissionFlow.state(of: .screenRecording, accessibility: .notGranted, screenRecording: .granted), .done)
    }
}
