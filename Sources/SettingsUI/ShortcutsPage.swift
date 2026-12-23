import Input
import SwiftUI

struct ShortcutsPage: View {
    let model: SettingsModel

    var body: some View {
        Form {
            ForEach(boxes.indices, id: \.self) { index in
                Section {
                    ForEach(boxes[index].rows) { row in
                        Group {
                            if row.fixedKeys.isEmpty { ShortcutRowView(row: row, model: model) } else { fixedRow(row) }
                        }
                        .disabled(!row.isEnabled)
                    }
                } header: {
                    if let title = boxes[index].title { Text(title) }
                } footer: {
                    if index == boxes.count - 1 {
                        HStack {
                            Spacer()
                            Button("Restore Defaults", action: model.restoreDefaultShortcuts)
                        }
                    }
                }
            }
        }
        .formStyle(.grouped)
    }

    private func fixedRow(_ row: SettingsModel.ShortcutRow) -> some View {
        LabeledContent(row.title) {
            // Text does not grey out by itself when it is disabled, as a control does.
            Text(row.fixedKeys.map(ShortcutLabel.text).joined(separator: " or "))
                .foregroundStyle(row.isEnabled ? .secondary : .tertiary)
        }
    }

    /// The rows split into boxes: neighbouring rows with the same group share one.
    private var boxes: [(title: String?, rows: [SettingsModel.ShortcutRow])] {
        model.shortcutRows.reduce(into: []) { boxes, row in
            if let last = boxes.indices.last, boxes[last].title == row.group { boxes[last].rows.append(row) } else {
                boxes.append((row.group, [row]))
            }
        }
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
                if row.shortcut != nil, row.isEnabled {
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
