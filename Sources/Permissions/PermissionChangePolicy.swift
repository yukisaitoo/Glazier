/// What the app does when a reading of the two permissions arrives.
public enum PermissionChangePolicy {
    public enum Effect: Equatable, Sendable {
        /// Both are granted: close onboarding and start the features.
        case start
        /// The user has come to a step the window has not brought to them yet.
        case showOnboarding
        /// Accessibility was taken away from a running app. Nothing works without it, and a fresh launch is the
        /// one start-up path, so the app starts again and stops at onboarding.
        case relaunch
        case nothing
    }

    /// `hasStarted` is whether `.start` has been carried out in this run. Losing Screen Recording after that
    /// changes nothing here: pictures of windows stop, the rest goes on until the app is next started.
    ///
    /// `offeredStep` is the step the window last came up for, or nil when it has not come up in this run. A reading
    /// arrives for a change to any app's permissions, so one that leaves the user on the same step does nothing: a
    /// window they closed stays closed, and one they left behind another stays there.
    ///
    /// `isRelaunching` is whether `.relaunch` has been carried out. This process lives on until the new copy is up,
    /// and one more relaunch meanwhile would leave the user with two copies.
    public static func effect(
        accessibility: PermissionStatus, screenRecording: PermissionStatus, hasStarted: Bool, offeredStep: PermissionFlow.Step?,
        isRelaunching: Bool
    ) -> Effect {
        guard !isRelaunching else { return .nothing }
        if hasStarted { return accessibility == .granted ? .nothing : .relaunch }
        guard let step = PermissionFlow.liveStep(accessibility: accessibility, screenRecording: screenRecording) else { return .start }
        return step == offeredStep ? .nothing : .showOnboarding
    }
}
