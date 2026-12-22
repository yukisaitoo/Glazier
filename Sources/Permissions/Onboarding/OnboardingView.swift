import SwiftUI

/// The window a new user sees first. It walks the two macOS permissions one step at a time. Everything it
/// shows is decided by `PermissionFlow` from the two statuses it is given.
///
/// It has nothing to say once no step is left: the app closes the window at that moment, and nothing opens it
/// again until a permission is missing.
public struct OnboardingView: View {
    public struct Actions {
        public var grant: (PermissionFlow.Step) -> Void
        public var continueWithoutScreenRecording: () -> Void

        public init(grant: @escaping (PermissionFlow.Step) -> Void = { _ in }, continueWithoutScreenRecording: @escaping () -> Void = {}) {
            self.grant = grant
            self.continueWithoutScreenRecording = continueWithoutScreenRecording
        }
    }

    public static let width: CGFloat = 500

    private let accessibility: PermissionStatus
    private let screenRecording: PermissionStatus
    private let menuBarGlyph: NSImage?
    private let actions: Actions

    /// `screenRecording` is the status to show: see `PermissionFlow.shownScreenRecording`. `menuBarGlyph` is the
    /// app's menu bar icon, drawn beside the line that says where the app lives.
    public init(
        accessibility: PermissionStatus, screenRecording: PermissionStatus, menuBarGlyph: NSImage? = nil, actions: Actions = Actions()
    ) {
        self.accessibility = accessibility
        self.screenRecording = screenRecording
        self.menuBarGlyph = menuBarGlyph
        self.actions = actions
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
                .padding([.horizontal, .top], 20)
            // The rows and their wording are the Permissions page's, so the two cannot disagree.
            Form {
                row(.accessibility, status: accessibility)
                row(.screenRecording, status: screenRecording)
            }
            .formStyle(.grouped)
            .scrollDisabled(true)
            // A form is a scroll view, which has no height of its own, and the window takes its height from this view.
            .fixedSize(horizontal: false, vertical: true)
            footer
                .padding([.horizontal, .bottom], 20)
        }
        .frame(width: Self.width)
    }

    /// Only the live step's row holds a button, and it is the window's default button: the one coloured thing in
    /// the window is the thing to do next, inside the row it acts on.
    @ViewBuilder
    private func row(_ step: PermissionFlow.Step, status: PermissionStatus) -> some View {
        switch PermissionFlow.state(of: step, accessibility: accessibility, screenRecording: screenRecording) {
        case .live:
            PermissionRow(step, status: status) { actions.grant(step) }
                .keyboardShortcut(.defaultAction)
        // A style set on a row also replaces the grey the form gives its second line, so only this row gets one.
        case .upcoming:
            PermissionRow(step, status: status)
                .foregroundStyle(.secondary)
        case .done:
            PermissionRow(step, status: status)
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
                    Text(explanation(for: liveStep))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    private var liveStep: PermissionFlow.Step? {
        PermissionFlow.liveStep(accessibility: accessibility, screenRecording: screenRecording)
    }

    private func explanation(for step: PermissionFlow.Step) -> String {
        let instruction = "Turn on Glazier in the list that opens, then come back here."
        switch step {
        case .accessibility: return "Glazier needs your permission to move and switch windows. \(instruction)"
        case .screenRecording: return "Window previews need one more permission. \(instruction)"
        }
    }

    /// The window closes itself when nothing is left, so this is the one place a new user is told where the app
    /// went, and where a step left for later is taken up again.
    private var footer: some View {
        let canWaive = PermissionFlow.showsWaiveOption(accessibility: accessibility, screenRecording: screenRecording)
        return VStack(alignment: .trailing, spacing: 12) {
            HStack(spacing: 10) {
                if let menuBarGlyph {
                    Image(nsImage: menuBarGlyph)
                        .accessibilityHidden(true)
                }
                Text(canWaive ? "\(Self.whereItLives) To allow this later, open Settings there and choose Permissions." : Self.whereItLives)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .foregroundStyle(.secondary)
            if canWaive {
                Button("Set Up Later in Settings", action: actions.continueWithoutScreenRecording)
            }
        }
    }

    private static let whereItLives = "Glazier lives in the menu bar, under this icon."
}
