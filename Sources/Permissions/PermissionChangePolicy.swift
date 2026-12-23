/// What the app does when a reading of the two permissions arrives.
public enum PermissionChangePolicy {
    public enum Effect: Equatable, Sendable {
        /// Both are granted: close onboarding and start the features.
        case start
        case showOnboarding
        /// Accessibility was taken away from a running app. Nothing works without it, and a fresh launch is the
        /// one start-up path, so the app starts again and stops at onboarding.
        case relaunch
        case nothing
    }

    /// `hasStarted` is whether `.start` has been carried out in this run. Losing Screen Recording after that
    /// changes nothing here: pictures of windows stop, the rest goes on until the app is next started.
    public static func effect(accessibility: PermissionStatus, screenRecording: PermissionStatus, hasStarted: Bool) -> Effect {
        if hasStarted { return accessibility == .granted ? .nothing : .relaunch }
        return PermissionFlow.isComplete(accessibility: accessibility, screenRecording: screenRecording) ? .start : .showOnboarding
    }
}
