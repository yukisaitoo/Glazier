import SwiftUI

/// The window a new user sees first. It walks the two macOS permissions one step at a time. Everything it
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
                // The rows and their wording are the Permissions page's, so the two cannot disagree.
                Section {
                    row(.accessibility, status: accessibility)
                    row(.screenRecording, status: screenRecording)
                }
                if let liveStep { instructions(for: liveStep) }
            }
            .formStyle(.grouped)
            .scrollDisabled(true)
            // A form is a scroll view, which has no height of its own, and the window takes its height from this view.
            .fixedSize(horizontal: false, vertical: true)
        }
        .frame(width: Self.width)
    }

    /// Only the live step's row holds a button, and it is the window's default button: the one coloured thing in
    /// the window is the thing to do next, inside the row it acts on.
    @ViewBuilder
    private func row(_ step: PermissionFlow.Step, status: PermissionStatus) -> some View {
        switch PermissionFlow.state(of: step, accessibility: accessibility, screenRecording: screenRecording) {
        case .live:
            PermissionRow(step, status: status, list: list) { actions.grant(step) }
                .keyboardShortcut(.defaultAction)
        // A style set on a row also replaces the grey the form gives its second line, so only this row gets one.
        case .upcoming:
            PermissionRow(step, status: status, list: list)
                .foregroundStyle(.secondary)
        case .done:
            PermissionRow(step, status: status, list: list)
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
                if let liveStep {
                    Text(liveStep == .accessibility
                        ? "Glazier needs two permissions before it can start."
                        : "One more permission. This window then closes by itself.")
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    private var liveStep: PermissionFlow.Step? {
        PermissionFlow.liveStep(accessibility: accessibility, screenRecording: screenRecording)
    }

    /// What to do once the button has led to System Settings.
    private func instructions(for step: PermissionFlow.Step) -> some View {
        Section {
            ForEach(Array(steps(for: step).enumerated()), id: \.offset) { index, text in
                Label {
                    Text(text)
                } icon: {
                    Image(systemName: "\(index + 1).circle.fill")
                        .foregroundStyle(.secondary)
                }
            }
        } header: {
            Text("In System Settings")
        } footer: {
            // macOS highlights the button that is not enough.
            if step == .accessibility, list == .override {
                Text("""
                    **Choose Apps** isn’t enough, because Glazier works with every window. If you clicked it, remove Glazier with \
                    the **−** button and add it again.
                    """)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    /// Buttons are named as macOS names them.
    private func steps(for step: PermissionFlow.Step) -> [LocalizedStringKey] {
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
