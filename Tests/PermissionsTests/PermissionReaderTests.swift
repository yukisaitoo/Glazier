import Foundation
@testable import Permissions
import ScreenCaptureKit
import Testing

struct PermissionReaderTests {
    @Test func onlyARefusalByTheUserCountsAsADenial() {
        #expect(PermissionReader.isReadable(hasContent: true, error: nil) == true)
        #expect(PermissionReader.isReadable(hasContent: false, error: SCStreamError(.userDeclined)) == false)
        for code in [SCStreamError.Code.internalError, .noDisplayList, .noWindowList, .failedApplicationConnectionInterrupted] {
            #expect(PermissionReader.isReadable(hasContent: false, error: SCStreamError(code)) == nil)
        }
        #expect(PermissionReader.isReadable(hasContent: false, error: CocoaError(.featureUnsupported)) == nil)
        #expect(PermissionReader.isReadable(hasContent: false, error: nil) == nil)
    }
}
