import CoreGraphics

/// Works out which of the window manager's gestures is on screen (Mission Control, App Exposé, Show Desktop)
/// from the overlay windows it draws for as long as the gesture is up. The overlays are told by owner, level and
/// size, never by name: a window's name can only be read with Screen Recording, and this must work without it.
/// See docs/research/spaces.md "Mission Control and App Exposé are read from the window manager's overlay windows".
public enum MissionControlOverlay {
    /// One on-screen window, as far as this needs to know it.
    public struct Surface: Equatable, Sendable {
        /// Nil when the window server gave none.
        public let windowID: CGWindowID?
        public let ownerName: String?
        public let layer: Int?
        /// Origin at the top left of the main display.
        public let bounds: CGRect?

        public init(windowID: CGWindowID? = nil, ownerName: String?, layer: Int?, bounds: CGRect?) {
            self.windowID = windowID
            self.ownerName = ownerName
            self.layer = layer
            self.bounds = bounds
        }
    }

    public enum Gesture: Equatable, Sendable {
        case none
        case missionControl
        case appExpose
        case showDesktop
    }

    /// The process name the window server records as the overlays' owner. It is not localized.
    public static let windowManagerProcessName = "WindowManager"
    /// The level of the shield that covers each screen during Mission Control and App Exposé.
    public static let exposeShieldLevel = 19
    public static let showDesktopOverlayLevel = 18
    /// The level of the bar of Spaces that only Mission Control puts over the shield.
    public static let spacesBarLevel = 14

    /// `screenSizes` are the sizes of the displays, in the same points as the surfaces' bounds.
    public static func gesture(_ surfaces: [Surface], screenSizes: [CGSize]) -> Gesture {
        var hasShield = false, hasSpacesBar = false, hasShowDesktop = false
        for surface in surfaces where surface.ownerName == windowManagerProcessName {
            switch surface.layer {
            // Only a shield that covers a whole screen counts: with Stage Manager, some Macs list a small surface at
            // this level while no gesture is up. `testSmallSurfaceAtShieldLevelIsNotAGesture` holds the case.
            case exposeShieldLevel: hasShield = hasShield || coversAScreen(surface.bounds, screenSizes)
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
