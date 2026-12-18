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
        VStack(alignment: .leading, spacing: 0) {
            header
                .padding([.horizontal, .top], 20)
            // The rows and their wording are the Permissions page's, so the two cannot disagree.
            Form {
                PermissionRow(.accessibility, status: accessibility)
                PermissionRow(.screenRecording, status: screenRecording, grant: grantAfterSkip)
                    .foregroundStyle(state(of: .screenRecording) == .upcoming ? .secondary : .primary)
            }
            .formStyle(.grouped)
            .scrollDisabled(true)
            // A form is a scroll view, which has no height of its own, and the window takes its height from this view.
            .fixedSize(horizontal: false, vertical: true)
            bottomBar
                .padding([.horizontal, .bottom], 20)
        }
        .frame(width: Self.width)
    }

    private var header: some View {
        HStack(spacing: 12) {
            Image(nsImage: NSApplication.shared.applicationIconImage)
                .resizable()
                .frame(width: 52, height: 52)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text("Set Up Glazier")
                    .font(.title2.weight(.semibold))
                Text(explanation)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var explanation: String {
        let instruction = "Turn on Glazier in the list that opens, then come back here."
        switch PermissionFlow.liveStep(accessibility: accessibility, screenRecording: screenRecording) {
        case .accessibility: return "Glazier needs your permission to move and switch windows. \(instruction)"
        case .screenRecording: return "Window previews need one more permission. \(instruction)"
        case nil: return "Glazier is ready."
        }
    }

    private var bottomBar: some View {
        HStack {
            Spacer()
            if PermissionFlow.showsWaiveOption(accessibility: accessibility, screenRecording: screenRecording) {
                Button("Not Now", action: actions.continueWithoutScreenRecording)
            }
            switch PermissionFlow.primaryAction(accessibility: accessibility, screenRecording: screenRecording) {
            case .close:
                Button("Done", action: actions.close)
                    .keyboardShortcut(.defaultAction)
            case .grant:
                Button(PermissionRow.grantTitle, action: grantLiveStep)
                    .keyboardShortcut(.defaultAction)
            }
        }
    }

    /// Set when the Screen Recording row offers to grant a skipped permission after all.
    private var grantAfterSkip: (() -> Void)? {
        guard PermissionFlow.offersGrantAfterSkip(accessibility: accessibility, screenRecording: screenRecording) else { return nil }
        return { actions.grant(.screenRecording) }
    }

    private func state(of step: PermissionFlow.Step) -> PermissionFlow.StepState {
        PermissionFlow.state(of: step, accessibility: accessibility, screenRecording: screenRecording)
    }

    private func grantLiveStep() {
        guard let step = PermissionFlow.liveStep(accessibility: accessibility, screenRecording: screenRecording) else { return }
        actions.grant(step)
    }
}
