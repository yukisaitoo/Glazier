/// What macOS reports for one permission, plus the one state macOS has no opinion on: `.skipped`, which records
/// that the user chose to run without Screen Recording. Accessibility is never `.skipped`.
public enum PermissionStatus: Sendable {
    case granted
    case notGranted
    case skipped
}

/// Pure decisions for the onboarding window: which of the two steps the user is on, how each step's card is
/// shown, and what the bottom bar offers.
///
/// The window walks one step at a time. Only the live step shows its explanation. A finished step collapses to
/// its title row and an upcoming step is a greyed title row, so exactly one thing on screen asks to be acted on.
///
/// The two steps are not equal. Accessibility is required: Glazier can neither move nor focus a window without
/// it. Screen Recording can be waived: the user continues with app icons in place of window pictures, which is
/// what `PermissionStatus.skipped` records.
///
/// Every answer is derived from the two statuses, never from a stored position, so revoking Accessibility walks
/// the window back to step 1.
public enum PermissionFlow {
    public enum Step: Sendable {
        case accessibility
        case screenRecording
    }

    public enum StepState: Sendable {
        /// Granted, or (Screen Recording only) waived. Collapsed to a title row.
        case done
        /// The step the user is on. Its explanation is shown.
        case live
        /// Not reached yet. Collapsed to a greyed title row.
        case upcoming
    }

    public enum PrimaryAction: Sendable {
        case grant
        case close
    }

    /// The step the user is on, or `nil` when nothing is left to resolve. Accessibility comes first. Screen
    /// Recording only blocks while it is `.notGranted`: `.skipped` resolves it just as `.granted` does.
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

    /// Whether the bottom bar offers to continue without thumbnails. Only on the Screen Recording step:
    /// Accessibility cannot be waived, and once every step is resolved there is nothing left to waive.
    public static func showsWaiveOption(accessibility: PermissionStatus, screenRecording: PermissionStatus) -> Bool {
        liveStep(accessibility: accessibility, screenRecording: screenRecording) == .screenRecording
    }

    public static func isComplete(accessibility: PermissionStatus, screenRecording: PermissionStatus) -> Bool {
        liveStep(accessibility: accessibility, screenRecording: screenRecording) == nil
    }

    /// Whether the Screen Recording card offers to grant after all, next to its "Skipped" label, for a user who
    /// reopens the window having changed their mind. Not while Accessibility is missing: that step comes first.
    public static func offersGrantAfterSkip(accessibility: PermissionStatus, screenRecording: PermissionStatus) -> Bool {
        screenRecording == .skipped && accessibility == .granted
    }

    /// What the window shows for Screen Recording. Undoing a skip clears the setting at once, but the status
    /// stays `.skipped` until the next check reports, which can take seconds. Meanwhile the step is shown live,
    /// so the main button grants and does not close.
    public static func shownScreenRecording(_ status: PermissionStatus, skipSetting: Bool) -> PermissionStatus {
        status == .skipped && !skipSetting ? .notGranted : status
    }

    /// The bottom bar's main button. At launch the window closes by itself once complete, so "Close" only shows
    /// on a window opened again later.
    public static func primaryAction(accessibility: PermissionStatus, screenRecording: PermissionStatus) -> PrimaryAction {
        isComplete(accessibility: accessibility, screenRecording: screenRecording) ? .close : .grant
    }
}
