import Snapping
import SwiftUI

struct WindowSnappingPage: View {
    let model: SettingsModel

    var body: some View {
        Form {
            Section {
                Toggle(isOn: binding(\.isEnabled)) {
                    Text("Snap windows")
                    Text("Drag a window to a screen edge or press a shortcut.")
                }
            }
            Section {
                Toggle("Snap windows dragged to a screen edge", isOn: binding(\.snapsOnDrag))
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

    private func binding(_ field: WritableKeyPath<SnapSettings, Bool>) -> Binding<Bool> {
        Binding { model.snapping[keyPath: field] } set: { newValue in
            var changed = model.snapping
            changed[keyPath: field] = newValue
            model.setSnapping(changed)
        }
    }
}
