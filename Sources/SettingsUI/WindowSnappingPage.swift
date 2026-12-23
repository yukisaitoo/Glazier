import Snapping
import SwiftUI

struct WindowSnappingPage: View {
    let model: SettingsModel

    var body: some View {
        Form {
            Section {
                Toggle(isOn: binding(\.isEnabled)) {
                    Text("Snap windows")
                    Text(model.startFailures[.snapping]?.text ?? "Drag a window to a screen edge or press a shortcut.")
                }
            }
            Section {
                Toggle(isOn: binding(\.snapsOnDrag)) {
                    Text("Snap windows dragged to a screen edge")
                    if let dragNote { Text(dragNote) }
                }
            }
            .disabled(!model.snapping.isEnabled)
            Section {
                Toggle(isOn: binding(\.cyclesSizes)) {
                    Text("Press a shortcut again to cycle sizes")
                    Text("Half of the screen, then two thirds, then one third.")
                }
                .disabled(!model.snapping.isEnabled)
            } footer: {
                ShortcutsButton(model: model)
            }
        }
        .formStyle(.grouped)
    }

    private var dragNote: String? {
        if let failure = model.startFailures[.dragToSnap] { return failure.text }
        guard model.snapping.isEnabled, model.snapping.snapsOnDrag, model.macOSTilesOnDrag else { return nil }
        return "macOS tiles windows dragged to an edge too. You can turn that off in System Settings > Desktop & Dock."
    }

    private func binding(_ field: WritableKeyPath<SnapSettings, Bool>) -> Binding<Bool> {
        Binding { model.snapping[keyPath: field] } set: { newValue in
            var changed = model.snapping
            changed[keyPath: field] = newValue
            model.setSnapping(changed)
        }
    }
}
