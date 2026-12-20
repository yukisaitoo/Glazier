import SpaceSwitching
import Testing

@Suite struct SpaceNumberPolicyTests {
    private typealias Event = SpaceNumberPolicy.Event

    private let jump = SpaceSettings(isEnabled: true, isSmooth: false, overridesSwipe: false, detectsOverlays: true, showsNumber: true)
    private let slide = SpaceSettings(isEnabled: true, isSmooth: true, overridesSwipe: false, detectsOverlays: true, showsNumber: true)
    private let off = SpaceSettings(isEnabled: true, isSmooth: false, overridesSwipe: false, detectsOverlays: true, showsNumber: false)

    private func landed(_ index: Int, missionControl: Bool = false) -> Event {
        .didSwitch(index: index, isMissionControlOpen: missionControl)
    }

    /// A number shown with its timer started at once, as it is without the slide.
    private func shown(_ number: String) -> SpaceNumberPolicy.Effect {
        .show(number, startsTimer: true)
    }

    /// Feeds the events in order and returns the effect of each.
    private func effects(of events: [Event], settings: SpaceSettings) -> [SpaceNumberPolicy.Effect?] {
        var policy = SpaceNumberPolicy()
        return events.map { policy.effect(of: $0, settings: settings) }
    }

    @Test func theNumberCountsSpacesFromOne() {
        #expect(effects(of: [landed(0)], settings: jump) == [.show("1", startsTimer: true)])
        #expect(effects(of: [landed(11)], settings: jump) == [.show("12", startsTimer: true)])
    }

    @Test func nothingShowsWhileTheSettingIsOff() {
        #expect(effects(of: [.willSwitch, landed(1), .timerFired], settings: off) == [nil, nil, nil])
    }

    @Test func nothingShowsWhileMissionControlIsOpen() {
        var policy = SpaceNumberPolicy()
        #expect(policy.effect(of: landed(1, missionControl: true), settings: jump) == nil)
        #expect(!policy.isShowing)
    }

    @Test func theNumberFadesWhenItsTimeIsUp() {
        var policy = SpaceNumberPolicy()
        #expect(policy.effect(of: landed(1), settings: jump) == .show("2", startsTimer: true))
        #expect(policy.isShowing)
        #expect(policy.effect(of: .timerFired, settings: jump) == .fadeOut)
        #expect(!policy.isShowing)
        #expect(policy.effect(of: .timerFired, settings: jump) == nil)
    }

    @Test func aJumpWhileTheBoxIsUpOnlyBlanksTheNumber() {
        #expect(effects(of: [landed(1), .willSwitch, landed(2)], settings: jump) == [shown("2"), .blank, shown("3")])
    }

    @Test func aBlankBoxStillFadesWhenTheSwitchNeverLands() {
        #expect(effects(of: [landed(1), .willSwitch, .timerFired], settings: jump) == [shown("2"), .blank, .fadeOut])
    }

    @Test func aJumpWhileTheBoxIsHiddenOrFadingHidesItAtOnce() {
        #expect(effects(of: [.willSwitch], settings: jump) == [.hideNow])
        #expect(effects(of: [landed(1), .timerFired, .willSwitch], settings: jump) == [shown("2"), .fadeOut, .hideNow])
    }

    @Test func aSlideLeavesTheOldNumberOnItsSpace() {
        let waiting = SpaceNumberPolicy.Effect.show("2", startsTimer: false)
        #expect(effects(of: [landed(1), .willSwitch, landed(2)], settings: slide) == [waiting, nil, .show("3", startsTimer: false)])
    }

    @Test func withTheSlideTheNumbersTimeStartsWhenTheSlideEnds() {
        let events: [Event] = [landed(1), .slideEnded, .slideEnded, .timerFired]
        #expect(effects(of: events, settings: slide) == [.show("2", startsTimer: false), .startTimer, nil, .fadeOut])
    }

    @Test func withoutTheSlideTheEndOfASlideMeansNothing() {
        #expect(effects(of: [landed(1), .slideEnded], settings: jump) == [shown("2"), nil])
        #expect(effects(of: [.slideEnded], settings: slide) == [nil])
    }

    @Test func turningTheSettingOffHidesABoxThatIsUp() {
        var policy = SpaceNumberPolicy()
        #expect(policy.effect(of: landed(1), settings: jump) == shown("2"))
        #expect(policy.effect(of: .settingsChanged, settings: off) == .hideNow)
        #expect(!policy.isShowing)
        #expect(policy.effect(of: .settingsChanged, settings: off) == nil)
    }

    @Test func aSettingsChangeThatKeepsTheNumberOnDoesNothing() {
        #expect(effects(of: [landed(1), .settingsChanged], settings: jump) == [shown("2"), nil])
    }

    @Test func theBoxIsOnEverySpaceOnlyWithoutTheSlide() {
        #expect(SpaceNumberPolicy.staysOnAllSpaces(jump))
        #expect(!SpaceNumberPolicy.staysOnAllSpaces(slide))
    }
}
