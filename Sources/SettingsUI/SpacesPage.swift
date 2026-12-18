import SpaceSwitching
import SwiftUI

struct SpacesPage: View {
    let model: SettingsModel

    var body: some View {
        Form {
            Section {
                Toggle("Switch Spaces instantly", isOn: binding(\.isEnabled))
                Text("Replaces the slide animation for Move left a Space and Move right a Space.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            Section {
                Picker("Transition", selection: binding(\.isSmooth)) {
                    Text("None").tag(false)
                    Text("Quick slide").tag(true)
                }
                Toggle("Also apply to trackpad swipes", isOn: binding(\.overridesSwipe))
                Text("Swipes switch right away and no longer track your fingers.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            .disabled(!model.spaces.isEnabled)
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
