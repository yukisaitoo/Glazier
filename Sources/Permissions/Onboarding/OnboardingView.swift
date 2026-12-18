import SwiftUI

/// The window a new user sees first. It walks the two macOS permissions one step at a time. Everything it
/// shows is decided by `PermissionFlow` from the two statuses it is given.
public struct OnboardingView: View {
    public struct Actions {
        public var grant: (PermissionFlow.Step) -> Void
        public var continueWithoutScreenRecording: () -> Void
        public var close: () -> Void

        public init(
            grant: @escaping (PermissionFlow.Step) -> Void = { _ in },
            continueWithoutScreenRecording: @escaping () -> Void = {},
            close: @escaping () -> Void = {}
        ) {
            self.grant = grant
            self.continueWithoutScreenRecording = continueWithoutScreenRecording
            self.close = close
        }
    }

    public static let width: CGFloat = 460

    private let accessibility: PermissionStatus
    private let screenRecording: PermissionStatus
    private let actions: Actions

    /// `screenRecording` is the status to show: see `PermissionFlow.shownScreenRecording`.
    public init(accessibility: PermissionStatus, screenRecording: PermissionStatus, actions: Actions = Actions()) {
        self.accessibility = accessibility
        self.screenRecording = screenRecording
        self.actions = actions
    }

    public var body: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 12) {
                header
                // macOS 27 lists Accessibility as "Device Control and Data Access". The card uses the first half:
                // enough to recognise the list by. See docs/research/permissions.md "macOS 27 renamed the Accessibility list".
                OnboardingStepCard(
                    number: 1, title: "Device Control",
                    detail: "Glazier needs this to move, resize and switch windows. Nothing works without it.",
                    state: state(of: .accessibility), status: accessibility, grantAfterSkip: nil
                )
                OnboardingStepCard(
                    number: 2, title: "Screen Recording",
                    detail: "Glazier needs this to show a picture of each window in the window switcher. Nothing is recorded or saved.",
                    state: state(of: .screenRecording), status: screenRecording,
                    grantAfterSkip: offersGrantAfterSkip ? { actions.grant(.screenRecording) } : nil
                )
            }
            .padding(20)
            Divider()
            bottomBar
                .padding(.horizontal, 20)
                .padding(.vertical, 12)
        }
        .frame(width: Self.width)
    }

    private var header: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: "macwindow.on.rectangle")
                .font(.system(size: 30))
                .foregroundStyle(.tint)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text("Set Up Glazier")
                    .font(.title2.weight(.semibold))
                Text("Glazier arranges and switches your windows. macOS asks you to allow that first.")
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.bottom, 4)
    }

    private var bottomBar: some View {
        HStack(alignment: .center) {
            if PermissionFlow.showsWaiveOption(accessibility: accessibility, screenRecording: screenRecording) {
                // A link, not a bordered button: it is the weaker of the two ways forward and should not look like the main one.
                VStack(alignment: .leading, spacing: 2) {
                    Button("Continue Without Window Pictures", action: actions.continueWithoutScreenRecording)
                        .buttonStyle(.link)
                    Text("Windows will show as app icons.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            Spacer()
            switch PermissionFlow.primaryAction(accessibility: accessibility, screenRecording: screenRecording) {
            case .close:
                Button("Close", action: actions.close)
                    .keyboardShortcut(.defaultAction)
            case .grant:
                Button("Grant Permission", action: grantLiveStep)
                    .keyboardShortcut(.defaultAction)
            }
        }
    }

    private var offersGrantAfterSkip: Bool {
        PermissionFlow.offersGrantAfterSkip(accessibility: accessibility, screenRecording: screenRecording)
    }

    private func state(of step: PermissionFlow.Step) -> PermissionFlow.StepState {
        PermissionFlow.state(of: step, accessibility: accessibility, screenRecording: screenRecording)
    }

    private func grantLiveStep() {
        guard let step = PermissionFlow.liveStep(accessibility: accessibility, screenRecording: screenRecording) else { return }
        actions.grant(step)
    }
}
