import Permissions
import SwiftUI

struct PermissionsPage: View {
    let model: SettingsModel

    var body: some View {
        Form {
            Section {
                // The step names match the onboarding window's.
                row(
                    "Device Control", "Lets Glazier move, resize and switch windows. Nothing works without it.",
                    model.accessibility, .accessibility
                )
                row(
                    "Screen Recording", "Lets the window switcher show a picture of each window. Without it, windows show as app icons.",
                    model.screenRecording, .screenRecording
                )
            }
        }
        .formStyle(.grouped)
    }

    private func row(_ title: String, _ detail: String, _ status: PermissionStatus, _ step: PermissionFlow.Step) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Image(systemName: status == .granted ? "checkmark.circle.fill" : "minus.circle.fill")
                .foregroundStyle(status == .granted ? .green : .orange)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                Text(detail)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer()
            if status == .granted {
                Text("Allowed")
                    .foregroundStyle(.secondary)
            } else {
                Button("Grant Permission") { model.grant(step) }
            }
        }
    }
}
