import SwiftUI

/// The window a new user sees first. It shows the two macOS permissions, each with the way to allow it. Everything it
/// shows is decided by `PermissionFlow` from the two statuses it is given.
///
/// It has nothing to say once no step is left: the app closes the window at that moment, and nothing opens it
/// again until a permission is missing.
public struct OnboardingView: View {
    public struct Actions {
        public var grant: (PermissionFlow.Step) -> Void

        public init(grant: @escaping (PermissionFlow.Step) -> Void = { _ in }) {
            self.grant = grant
        }
    }

    public static let width: CGFloat = 500

    private let accessibility: PermissionStatus
    private let screenRecording: PermissionStatus
    private let list: AccessibilityList
    private let actions: Actions

    public init(
        accessibility: PermissionStatus, screenRecording: PermissionStatus, list: AccessibilityList = .current, actions: Actions = Actions()
    ) {
        self.accessibility = accessibility
        self.screenRecording = screenRecording
        self.list = list
        self.actions = actions
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
                .padding([.horizontal, .top], 20)
            Form {
                section(.accessibility, status: accessibility)
                section(.screenRecording, status: screenRecording)
            }
            .formStyle(.grouped)
            .scrollDisabled(true)
            // A form is a scroll view, which has no height of its own, and the window takes its height from this view.
            .fixedSize(horizontal: false, vertical: true)
        }
        .frame(width: Self.width)
    }

    /// A permission's row, and under it what to do once its button has led to System Settings. The row and its wording
    /// are the Permissions page's, so the two cannot disagree. The first button is the window's default one, and so the
    /// only one with colour.
    private func section(_ step: PermissionFlow.Step, status: PermissionStatus) -> some View {
        Section {
            PermissionRow(step, status: status, list: list) { actions.grant(step) }
                .keyboardShortcut(step == liveStep ? .defaultAction : nil)
            if status != .granted {
                ForEach(Array(instructions(for: step).enumerated()), id: \.offset) { index, text in
                    Label {
                        Text(text)
                    } icon: {
                        Image(systemName: "\(index + 1).circle.fill")
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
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
                Text(accessibility != .granted && screenRecording != .granted
                    ? "Glazier needs two permissions before it can start."
                    : "One more permission. This window then closes by itself.")
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var liveStep: PermissionFlow.Step? {
        PermissionFlow.liveStep(accessibility: accessibility, screenRecording: screenRecording)
    }

    /// Buttons are named as macOS names them.
    private func instructions(for step: PermissionFlow.Step) -> [LocalizedStringKey] {
        // macOS shows a message of its own, and not the list, the first time a permission is asked for.
        // See docs/research/permissions.md "The permission prompt only shows while the app has no entry".
        let message: LocalizedStringKey = "If macOS shows a message first, let it open System Settings."
        return switch (step, list) {
        case (.accessibility, .switches): [message, "Turn on Glazier in the list."]
        case (.accessibility, .override):
            [
                "Click the **+** button and choose Glazier.", "Click **Override System Protections**.",
                "Confirm each warning, then use Touch ID or your password."
            ]
        case (.screenRecording, _): [message, "Turn on Glazier in the list. If it isn’t there, add it with the **+** button."]
        }
    }
}
