import SwiftUI

/// One permission in the onboarding window. Only the live step shows its explanation.
struct OnboardingStepCard: View {
    let number: Int
    let title: String
    let detail: String
    let state: PermissionFlow.StepState
    let status: PermissionStatus
    /// Set when the card offers to grant a skipped permission after all.
    let grantAfterSkip: (() -> Void)?

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            badge
                .font(.title3)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .firstTextBaseline) {
                    Text(title)
                        .font(.headline)
                        .foregroundStyle(state == .upcoming ? .secondary : .primary)
                    Spacer()
                    if let statusLabel {
                        Text(statusLabel)
                            .foregroundStyle(.secondary)
                    }
                    if let grantAfterSkip {
                        Button("Grant Permission", action: grantAfterSkip)
                            .buttonStyle(.link)
                    }
                }
                if state == .live {
                    Text(detail)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 8))
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Step \(number), \(title)")
    }

    @ViewBuilder private var badge: some View {
        switch (state, status) {
        case (.done, .skipped): Image(systemName: "minus.circle.fill").foregroundStyle(.orange)
        case (.done, _): Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
        case (.live, _): Image(systemName: "\(number).circle.fill").foregroundStyle(.tint)
        case (.upcoming, _): Image(systemName: "\(number).circle").foregroundStyle(.secondary)
        }
    }

    private var statusLabel: String? {
        switch (state, status) {
        case (.done, .skipped): "Skipped"
        case (.done, _): "Allowed"
        case (.upcoming, _): "Next"
        case (.live, _): nil
        }
    }
}
