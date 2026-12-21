import ExceptionCatcher
import Foundation
import Testing

struct ObjCExceptionCatcherTests {
    @Test func aBlockThatRaisesIsReportedAndDoesNotCrash() {
        #expect(!ObjCExceptionCatcher.attempt { NSException(name: .genericException, reason: "raised by the test").raise() })
    }

    @Test func aBlockThatReturnsIsReportedAsRun() {
        #expect(ObjCExceptionCatcher.attempt {})
    }
}
