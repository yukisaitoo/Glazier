import SwiftUI

struct ShortcutsPage: View {
    let model: SettingsModel

    var body: some View {
        Form {
            Section {
                ForEach(model.shortcutRows) { ShortcutRowView(row: $0, model: model) }
            } footer: {
                HStack {
                    Spacer()
                    Button("Restore Defaults", action: model.restoreDefaultShortcuts)
                }
            }
        }
        .formStyle(.grouped)
    }
}

/// One action, its shortcut button, and one sentence under them when the shortcut has a problem.
private struct ShortcutRowView: View {
    let row: SettingsModel.ShortcutRow
    let model: SettingsModel

    /// Why the shortcut just typed was turned down. Shown in place of the saved shortcut's own problem.
    @State private var rejection: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            // Not LabeledContent: it lines its label up with the content's text baseline, and an AppKit view has none.
            HStack {
                Text(row.title)
                Spacer()
                if row.shortcut != nil {
                    Button("Remove Shortcut", systemImage: "xmark.circle.fill") { model.setShortcut(row.id, nil) }
                        .labelStyle(.iconOnly)
                        .buttonStyle(.borderless)
                        .foregroundStyle(.tertiary)
                }
                ShortcutRecorder(
                    actionName: row.title, shortcut: row.shortcut,
                    onChange: { model.setShortcut(row.id, $0) }, onRecording: model.setRecording, onRejection: { rejection = $0 }
                )
                // An AppKit view in a form takes all the width it is offered unless told its size.
                .fixedSize()
            }
            if let advice = rejection ?? row.advice {
                Label(advice, systemImage: "exclamationmark.triangle.fill")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .symbolRenderingMode(.multicolor)
                    .imageScale(.small)
            }
        }
    }
}
