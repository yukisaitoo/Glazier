public enum PermissionStatus: Sendable {
    case granted
    case notGranted
}

/// Which of the two permissions the onboarding window leads to next. The user may give them in either order.
///
/// The answer is derived from the two statuses, never from a stored position, so revoking Accessibility brings the window
/// back to it.
public enum PermissionFlow {
    public enum Step: Sendable {
        case accessibility
        case screenRecording
    }

    /// The first permission that is missing, or `nil` when both are granted. Accessibility comes first.
    public static func liveStep(accessibility: PermissionStatus, screenRecording: PermissionStatus) -> Step? {
        if accessibility != .granted { return .accessibility }
        if screenRecording == .notGranted { return .screenRecording }
        return nil
    }
}
