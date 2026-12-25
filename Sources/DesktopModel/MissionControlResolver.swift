import CoreGraphics

/// Works out which of the window manager's gestures is on screen (Mission Control, App Exposé, Show Desktop)
/// from the overlay windows it draws for as long as the gesture is up. The overlays are told by owner, level and
/// size, never by name: a window's name can only be read with Screen Recording, and this must work without it.
/// See docs/research/spaces.md "Mission Control and App Exposé are read from the window manager's overlay windows".
enum MissionControlResolver {
    /// The level of the shield that covers each screen during Mission Control and App Exposé.
    static let exposeShieldLevel = 19
    static let showDesktopOverlayLevel = 18
    /// The level of the bar of Spaces that only Mission Control puts over the shield.
    static let spacesBarLevel = 14

    /// `screenSizes` are the sizes of the displays, in the same points as the windows' bounds.
    static func gesture(_ windows: [OnScreenWindow], screenSizes: [CGSize]) -> MissionControl.Gesture {
        var hasShield = false, hasSpacesBar = false, hasShowDesktop = false
        for window in windows where window.ownerName == MissionControl.windowManagerProcessName {
            switch window.layer {
            // Only a shield that covers a whole screen counts: with Stage Manager, some Macs list a small surface at
            // this level while no gesture is up. `testSmallSurfaceAtShieldLevelIsNotAGesture` holds the case.
            case exposeShieldLevel: hasShield = hasShield || coversAScreen(window.bounds, screenSizes)
            case showDesktopOverlayLevel: hasShowDesktop = true
            case spacesBarLevel: hasSpacesBar = true
            default: continue
            }
        }
        if hasShield { return hasSpacesBar ? .missionControl : .appExpose }
        return hasShowDesktop ? .showDesktop : .none
    }

    /// Sizes only: a shield that covers a screen is at least that screen's size wherever it sits, so the displays'
    /// origins are not needed.
    private static func coversAScreen(_ bounds: CGRect?, _ screenSizes: [CGSize]) -> Bool {
        guard let bounds else { return false }
        return screenSizes.contains { bounds.width >= $0.width && bounds.height >= $0.height }
    }
}
