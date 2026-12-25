import SwiftUI

/// One permission as a form row: its name, what it is for, and either its state or the button that asks for it.
/// The settings page and the onboarding window both show this row, so a permission reads the same in both.
public struct PermissionRow: View {
    private let step: PermissionFlow.Step
    private let status: PermissionStatus
    private let list: AccessibilityList
    private let grant: (() -> Void)?

    /// With no `grant`, the row only reports.
    public init(
        _ step: PermissionFlow.Step, status: PermissionStatus, list: AccessibilityList = .current, grant: (() -> Void)? = nil
    ) {
        self.step = step
        self.status = status
        self.list = list
        self.grant = grant
    }

    public var body: some View {
        LabeledContent {
            if status == .granted {
                Text("Allowed")
            } else if let grant {
                Button(Self.grantTitle, action: grant)
            }
        } label: {
            Text(step.title(in: list))
            Text(step.detail)
        }
    }

    /// macOS grants nothing from inside an app: the button leads to the list where the user allows Glazier.
    private static let grantTitle = "Open System Settings"
}

extension PermissionFlow.Step {
    /// The name of the permission's list in System Settings > Privacy & Security, so the user can find Glazier in it.
    func title(in list: AccessibilityList) -> String {
        switch self {
        case .accessibility: list.name
        case .screenRecording: "Screen & System Audio Recording"
        }
    }

    var detail: String {
        switch self {
        case .accessibility: "Lets Glazier move, resize and switch windows, and switch Spaces."
        case .screenRecording: "Lets Glazier show pictures of your windows in the switcher and in Dock previews."
        }
    }
}
