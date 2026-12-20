import SpaceSwitching
import SwiftUI

struct SpacesPage: View {
    let model: SettingsModel

    var body: some View {
        Form {
            Section {
                Toggle(isOn: binding(\.isEnabled)) {
                    Text("Switch Spaces instantly")
                    Text("Replaces the slide animation for Move left a Space and Move right a Space.")
                }
            }
            Section {
                Picker("Transition", selection: binding(\.isSmooth)) {
                    Text("None").tag(false)
                    Text("Quick slide").tag(true)
                }
                Toggle(isOn: binding(\.overridesSwipe)) {
                    Text("Also apply to trackpad swipes")
                    Text("Swipes switch right away and no longer track your fingers.")
                }
            }
            .disabled(!model.spaces.isEnabled)
            #if DEBUG
            if model.showsSketchRows {
                SpaceNumberSketch()
                    .disabled(!model.spaces.isEnabled)
            }
            #endif
        }
        .formStyle(.grouped)
    }

    private func binding(_ field: WritableKeyPath<SpaceSettings, Bool>) -> Binding<Bool> {
        Binding { model.spaces[keyPath: field] } set: { newValue in
            var changed = model.spaces
            changed[keyPath: field] = newValue
            model.setSpaces(changed)
        }
    }
}
