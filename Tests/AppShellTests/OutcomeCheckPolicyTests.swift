@testable import AppShell
import Testing

@Suite struct OutcomeCheckPolicyTests {
    @Test func aResultCanOnlyBeToldUntilTheNextAction() {
        var checks = OutcomeCheckPolicy()
        let first = checks.began()
        #expect(checks.canStillBeTold(first))
        let second = checks.began()
        #expect(!checks.canStillBeTold(first) && checks.canStillBeTold(second))
    }
}
