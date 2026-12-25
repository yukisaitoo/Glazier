import Snapping
import SwiftUI

struct WindowSnappingPage: View {
    let model: SettingsModel

    var body: some View {
        Form {
            Group {
                Section {
                    Toggle(isOn: binding(\.isEnabled)) {
                        Text("Snap windows")
                        Text(note)
                    }
                }
                Section {
                    Toggle(isOn: binding(\.cyclesSizes)) {
                        Text("Press a shortcut again to cycle sizes")
                        Text("Half of the screen, then two thirds, then one third.")
                    }
                }
                .disabled(!model.snapping.isEnabled)
                ShortcutsSection(page: .windowSnapping, model: model)
                    .disabled(!model.snapping.isEnabled)
            }
            .disabled(!model.isSetUp)
        }
        .formStyle(.grouped)
    }

    private var note: String {
        if let failure = model.failure(of: .snapping) { return failure.text }
        let use = "Drag a window to a screen edge or press a shortcut."
        guard model.snapping.isEnabled, model.macOSTilesOnDrag else { return use }
        return use + " macOS tiles dragged windows too: you can turn that off in System Settings > Desktop & Dock."
    }

    private func binding(_ field: WritableKeyPath<SnapSettings, Bool>) -> Binding<Bool> {
        Binding { model.snapping[keyPath: field] } set: { newValue in
            var changed = model.snapping
            changed[keyPath: field] = newValue
            model.setSnapping(changed)
        }
    }
}
