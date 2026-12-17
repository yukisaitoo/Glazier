import SwiftUI

/// A stand-in with the control types a real settings pane uses, so the renderer is tested against
/// a grouped form, toggles, a picker, a slider and a button before any real pane exists.
struct SampleSettingsPane: View {
    @State private var isOn = true
    @State private var isOff = false
    @State private var choice = "Instant"
    @State private var amount = 0.4

    var body: some View {
        Form {
            Section("Switching") {
                Toggle("Switch with a trackpad swipe", isOn: $isOn)
                Toggle("Show the Space number", isOn: $isOff)
                Picker("Speed", selection: $choice) {
                    Text("Instant").tag("Instant")
                    Text("Smooth").tag("Smooth")
                }
            }
            Section("Gaps") {
                Slider(value: $amount) { Text("Between windows") }
                LabeledContent("Ignored apps") { Button("Choose…") {} }
            }
        }
        .formStyle(.grouped)
    }
}
