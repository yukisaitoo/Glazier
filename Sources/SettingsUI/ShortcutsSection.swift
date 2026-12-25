import Input
import Settings
import SwiftUI

/// The box with a feature's shortcuts, the last on its page or followed only by keys that cannot be changed.
struct ShortcutsSection: View {
    let page: SettingsPage
    let model: SettingsModel

    var body: some View {
        Section {
            ForEach(rows) { row in
                if row.fixedKeys.isEmpty { ShortcutRowView(row: row, model: model) } else {
                    FixedShortcutRow(title: row.title, keys: row.fixedKeys)
                }
            }
        } header: {
            Text("Shortcuts")
        } footer: {
            if !changeableIDs.isEmpty {
                HStack {
                    Spacer()
                    Button("Restore Default Shortcuts") { model.restoreDefaultShortcuts(changeableIDs) }
                }
            }
        }
    }

    private var rows: [SettingsModel.ShortcutRow] { model.shortcutRows.filter { $0.page == page } }
    private var changeableIDs: [String] { rows.filter(\.fixedKeys.isEmpty).map(\.id) }
}

/// What some keys do, and the keys, any one of which does it. There is nothing to click.
struct FixedShortcutRow: View {
    let title: String
    let keys: [Shortcut]

    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        LabeledContent(title) {
            // Text does not grey out by itself when it is disabled, as a control does.
            Text(keys.map(ShortcutLabel.text).joined(separator: " or "))
                .foregroundStyle(isEnabled ? .secondary : .tertiary)
        }
    }
}

/// One action, its shortcut button, and one sentence under them when the shortcut has a problem.
private struct ShortcutRowView: View {
    let row: SettingsModel.ShortcutRow
    let model: SettingsModel

    @Environment(\.isEnabled) private var isEnabled
    /// Why the shortcut just typed was turned down. Shown in place of the saved shortcut's own problem.
    @State private var rejection: String?

    var body: some View {
        LabeledContent {
            HStack {
                if row.shortcut != nil, isEnabled {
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
        } label: {
            Text(row.title)
            if let advice = rejection ?? row.advice { Text(advice) }
        }
    }
}
