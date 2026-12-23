import SpaceSwitching
import Testing

@Suite struct SpaceNumberPolicyTests {
    private typealias Event = SpaceNumberPolicy.Event

    private let enabled = SpaceSettings(isEnabled: true, overridesSwipe: false, detectsOverlays: true, showsNumber: true)
    private let off = SpaceSettings(isEnabled: true, overridesSwipe: false, detectsOverlays: true, showsNumber: false)

    private func landed(_ index: Int, missionControl: Bool = false) -> Event {
        .didSwitch(index: index, isMissionControlOpen: missionControl)
    }

    /// Feeds the events in order and returns the effect of each.
    private func effects(of events: [Event], settings: SpaceSettings) -> [SpaceNumberPolicy.Effect?] {
        var policy = SpaceNumberPolicy()
        return events.map { policy.effect(of: $0, settings: settings) }
    }

    @Test func theNumberCountsSpacesFromOne() {
        #expect(effects(of: [landed(0)], settings: enabled) == [.show("1")])
        #expect(effects(of: [landed(11)], settings: enabled) == [.show("12")])
    }

    @Test func nothingShowsWhileTheSettingIsOff() {
        #expect(effects(of: [.willSwitch, landed(1), .timerFired], settings: off) == [nil, nil, nil])
    }

    @Test func nothingShowsWhileMissionControlIsOpen() {
        var policy = SpaceNumberPolicy()
        #expect(policy.effect(of: landed(1, missionControl: true), settings: enabled) == nil)
        #expect(!policy.isShowing)
    }

    @Test func theNumberFadesWhenItsTimeIsUp() {
        var policy = SpaceNumberPolicy()
        #expect(policy.effect(of: landed(1), settings: enabled) == .show("2"))
        #expect(policy.isShowing)
        #expect(policy.effect(of: .timerFired, settings: enabled) == .fadeOut)
        #expect(!policy.isShowing)
        #expect(policy.effect(of: .timerFired, settings: enabled) == nil)
    }

    @Test func aSwitchWhileTheBoxIsUpOnlyBlanksTheNumber() {
        #expect(effects(of: [landed(1), .willSwitch, landed(2)], settings: enabled) == [.show("2"), .blank, .show("3")])
    }

    @Test func aBlankBoxStillFadesWhenTheSwitchNeverLands() {
        #expect(effects(of: [landed(1), .willSwitch, .timerFired], settings: enabled) == [.show("2"), .blank, .fadeOut])
    }

    @Test func aSwitchWhileTheBoxIsHiddenOrFadingHidesItAtOnce() {
        #expect(effects(of: [.willSwitch], settings: enabled) == [.hideNow])
        #expect(effects(of: [landed(1), .timerFired, .willSwitch], settings: enabled) == [.show("2"), .fadeOut, .hideNow])
    }

    @Test func turningTheSettingOffHidesABoxThatIsUp() {
        var policy = SpaceNumberPolicy()
        #expect(policy.effect(of: landed(1), settings: enabled) == .show("2"))
        #expect(policy.effect(of: .settingsChanged, settings: off) == .hideNow)
        #expect(!policy.isShowing)
        #expect(policy.effect(of: .settingsChanged, settings: off) == nil)
    }

    @Test func aSettingsChangeThatKeepsTheNumberOnDoesNothing() {
        #expect(effects(of: [landed(1), .settingsChanged], settings: enabled) == [.show("2"), nil])
    }
}
