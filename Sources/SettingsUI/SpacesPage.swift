import SpaceSwitching
import SwiftUI

struct SpacesPage: View {
    let model: SettingsModel

    var body: some View {
        Form {
            Group {
                Section {
                    Toggle(isOn: binding(\.isEnabled)) {
                        Text("Switch Spaces instantly")
                        if let failure = model.failure(of: .spaces) { Text(failure.text) }
                    }
                }
                Section {
                    Toggle("Also apply to trackpad swipes", isOn: binding(\.overridesSwipe))
                }
                .disabled(!model.spaces.isEnabled)
                Section {
                    Toggle("Show the Space number after switching", isOn: binding(\.showsNumber))
                        .disabled(!model.spaces.isEnabled)
                }
                ShortcutsSection(page: .spaces, model: model)
                    .disabled(!model.spaces.isEnabled)
            }
            .disabled(!model.isSetUp)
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
