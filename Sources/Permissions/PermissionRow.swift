import SwiftUI

/// One permission as a form row: its name, what it is for, and either its state or the button that asks for it.
/// The settings page and the onboarding window both show this row, so a permission reads the same in both.
public struct PermissionRow: View {
    private let step: PermissionFlow.Step
    private let status: PermissionStatus
    private let grant: (() -> Void)?

    /// With no `grant`, the row only reports: the window showing it has its own button.
    public init(_ step: PermissionFlow.Step, status: PermissionStatus, grant: (() -> Void)? = nil) {
        self.step = step
        self.status = status
        self.grant = grant
    }

    public var body: some View {
        LabeledContent {
            if status == .granted {
                Text("Allowed")
            } else if let grant {
                Button(Self.grantTitle, action: grant)
            } else if status == .skipped {
                Text("Skipped")
            }
        } label: {
            Text(step.title)
            Text(step.detail)
        }
    }

    /// macOS grants nothing from inside an app: the button leads to the list where the user switches Glazier on.
    public static let grantTitle = "Open System Settings"
}

extension PermissionFlow.Step {
    /// The name of the permission's list in System Settings > Privacy & Security, so the user can find Glazier in it.
    /// See docs/research/permissions.md "macOS 27 renamed the Accessibility list".
    var title: String {
        switch self {
        case .accessibility: "Device Control and Data Access"
        case .screenRecording: "Screen & System Audio Recording"
        }
    }

    var detail: String {
        switch self {
        case .accessibility: "Required. Lets Glazier move, resize and switch windows."
        case .screenRecording: "Optional. Shows window previews in the switcher. Without it, the switcher shows app icons."
        }
    }
}
