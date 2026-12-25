import Testing
@testable import WindowTracking

@Suite(.serialized) struct LoggerTests {
    @Test func aWindowIsNamedWithoutItsTitleUntilTitlesAreAskedFor() {
        defer { Logger.showsTitles = false }
        #expect(Logger.name(ofWindow: 7, titled: "Private.txt", of: "(pid:1 a.b)") == "(pid:1 a.b) (wid:7)")
        Logger.showsTitles = true
        #expect(Logger.name(ofWindow: 7, titled: "Private.txt", of: "(pid:1 a.b)") == "(pid:1 a.b) (wid:7 title:Private.txt)")
    }
}
