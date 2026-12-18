import SwiftUI

struct ShortcutsPage: View {
    let model: SettingsModel

    var body: some View {
        Form {
            Section {
                ForEach(model.shortcutRows) { row in
                    VStack(alignment: .leading, spacing: 4) {
                        // Not LabeledContent: it lines its label up with the content's text baseline, and an AppKit view has none.
                        HStack {
                            Text(row.title)
                            Spacer()
                            ShortcutRecorder(
                                title: row.title, shortcut: row.shortcut,
                                onChange: { model.setShortcut(row.id, $0) }, onRecording: model.setRecording
                            )
                            // An AppKit view in a form takes all the width it is offered unless told its size.
                            .fixedSize()
                        }
                        if let advice = row.advice {
                            Label(advice, systemImage: "exclamationmark.triangle.fill")
                                .font(.callout)
                                .foregroundStyle(.secondary)
                                .symbolRenderingMode(.multicolor)
                                .imageScale(.small)
                        }
                    }
                }
            } footer: {
                HStack {
                    Text("Click a shortcut to change it. Press Delete while recording to remove it.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button("Restore Defaults", action: model.restoreDefaultShortcuts)
                }
            }
        }
        .formStyle(.grouped)
    }
}
