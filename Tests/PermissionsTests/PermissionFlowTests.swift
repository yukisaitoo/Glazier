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
}
