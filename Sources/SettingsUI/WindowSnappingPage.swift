import Snapping
import SwiftUI

struct WindowSnappingPage: View {
    let model: SettingsModel

    var body: some View {
        Form {
            Section {
                Toggle(isOn: binding(\.isEnabled)) {
                    Text("Snap windows")
                    Text("Moves and resizes the focused window with the shortcuts on the Shortcuts page.")
                }
            }
            Group {
                Section {
                    Toggle("Snap windows dragged to a screen edge", isOn: binding(\.snapsOnDrag))
                    Toggle("Restore size when a snapped window is dragged away", isOn: binding(\.restoresSizeOnDrag))
                        .disabled(!model.snapping.snapsOnDrag)
                }
                Section {
                    Toggle(isOn: binding(\.cyclesSizes)) {
                        Text("Press a shortcut again to cycle sizes")
                        Text("Left half, then two thirds, then one third.")
                    }
                }
            }
            .disabled(!model.snapping.isEnabled)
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
