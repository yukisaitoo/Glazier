import SpaceSwitching
import SwiftUI

struct SpacesPage: View {
    let model: SettingsModel

    var body: some View {
        Form {
            Section {
                Toggle("Switch Spaces Instantly", isOn: binding(\.isEnabled))
                Text("Move Left a Space and Move Right a Space jump straight there, with no slide. Change their shortcuts in Shortcuts.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            Section {
                Picker("When Switching", selection: binding(\.isSmooth)) {
                    Text("Jump").tag(false)
                    Text("Slide Quickly").tag(true)
                }
                Toggle("Trackpad Swipes Jump Too", isOn: binding(\.overridesSwipe))
                Text("A swipe between Spaces switches at once and no longer follows your fingers.")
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
