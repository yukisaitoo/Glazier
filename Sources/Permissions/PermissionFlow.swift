public enum PermissionStatus: Sendable {
    case granted
    case notGranted
}

/// Pure decisions for the onboarding window: which of the two steps the user is on and how each step's row is
/// shown.
///
/// The window walks one step at a time. Only the live step's row holds a button, and an upcoming step's row is
/// greyed, so exactly one thing on screen asks to be acted on.
///
/// Every answer is derived from the two statuses, never from a stored position, so revoking Accessibility walks
/// the window back to step 1.
public enum PermissionFlow {
    public enum Step: Sendable {
        case accessibility
        case screenRecording
    }

    public enum StepState: Sendable {
        case done
        /// The step the user is on.
        case live
        /// Not reached yet. Its row is greyed.
        case upcoming
    }

    /// The step the user is on, or `nil` when both are granted. Accessibility comes first.
    public static func liveStep(accessibility: PermissionStatus, screenRecording: PermissionStatus) -> Step? {
        if accessibility != .granted { return .accessibility }
        if screenRecording == .notGranted { return .screenRecording }
        return nil
    }

    public static func state(of step: Step, accessibility: PermissionStatus, screenRecording: PermissionStatus) -> StepState {
        if step == liveStep(accessibility: accessibility, screenRecording: screenRecording) { return .live }
        switch step {
        // Never upcoming: while it is not granted, it is the live step.
        case .accessibility: return .done
        case .screenRecording: return screenRecording == .notGranted ? .upcoming : .done
        }
    }

    public static func isComplete(accessibility: PermissionStatus, screenRecording: PermissionStatus) -> Bool {
        liveStep(accessibility: accessibility, screenRecording: screenRecording) == nil
    }
}
