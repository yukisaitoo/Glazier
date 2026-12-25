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
    private let menuBarGlyph: NSImage?
    private let showsMenuBarItem: Bool
    private let list: AccessibilityList
    private let actions: Actions

    /// `menuBarGlyph` is the app's menu bar icon, drawn beside the line that says where the app lives.
    /// `showsMenuBarItem` is whether the user has it in the menu bar.
    public init(
        accessibility: PermissionStatus, screenRecording: PermissionStatus, menuBarGlyph: NSImage? = nil, showsMenuBarItem: Bool = true,
        list: AccessibilityList = .current, actions: Actions = Actions()
    ) {
        self.accessibility = accessibility
        self.screenRecording = screenRecording
        self.menuBarGlyph = menuBarGlyph
        self.showsMenuBarItem = showsMenuBarItem
        self.list = list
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
        switch step {
        case .accessibility: "Glazier needs your permission to move and switch windows. \(accessibilityInstruction)"
        case .screenRecording:
            """
            Glazier needs one more permission before it can start. If macOS asks first, let it open System Settings. Then turn on \
            Glazier in the list, or add it with the + button if it isn’t there. Setup is then done, and this window closes.
            """
        }
    }

    private var accessibilityInstruction: String {
        switch list {
        // macOS shows a message of its own, and not the list, the first time a permission is asked for.
        // See docs/research/permissions.md "The permission prompt only shows while the app has no entry".
        case .switches: "If macOS asks first, let it open System Settings. Then turn on Glazier in the list."
        // The buttons are named as macOS names them. It highlights Choose Apps, which is not enough.
        case .override:
            """
            In the list, click the + button, choose Glazier, then click Override System Protections.

            Choose Apps isn’t enough, because Glazier works with every window. If you clicked it, remove Glazier with the − \
            button and add it again.
            """
        }
    }

    /// The window closes itself when nothing is left, so this is the one place a new user is told where the app
    /// went.
    private var footer: some View {
        HStack(spacing: 10) {
            if let menuBarGlyph, showsMenuBarItem {
                Image(nsImage: menuBarGlyph)
                    .accessibilityHidden(true)
            }
            Text(showsMenuBarItem
                ? "Glazier lives in the menu bar, under this icon."
                : "Glazier is hidden from the menu bar. After setup, open the app again to see its settings.")
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .foregroundStyle(.secondary)
    }
}
