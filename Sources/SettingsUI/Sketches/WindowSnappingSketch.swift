#if DEBUG
import SwiftUI

/// A sketch of the Window Snapping page, for judging the settings window before the feature exists. The controls
/// move and nothing is behind them. The feature's phase replaces this with the real page.
struct WindowSnappingSketch: View {
    @State private var isOn = true
    @State private var snapsOnDrag = true
    @State private var restoresSize = true
    @State private var cyclesSizes = true
    @State private var hasMargins = false

    var body: some View {
        Form {
            Section {
                Toggle(isOn: $isOn) {
                    Text("Snap windows")
                    Text("Moves and resizes the focused window with the shortcuts on the Shortcuts page.")
                }
            }
            Group {
                Section {
                    Toggle("Snap windows dragged to a screen edge", isOn: $snapsOnDrag)
                    Toggle("Restore size when a snapped window is dragged away", isOn: $restoresSize)
                }
                Section {
                    Toggle(isOn: $cyclesSizes) {
                        Text("Press a shortcut again to cycle sizes")
                        Text("Left half, then two thirds, then one third.")
                    }
                }
                Section {
                    Toggle("Snapped windows have margins", isOn: $hasMargins)
                }
                AppListSketch(
                    title: "Ignored apps", detail: "Snapping shortcuts and dragging do nothing while one of these apps is in front.",
                    apps: []
                )
            }
            .disabled(!isOn)
        }
        .formStyle(.grouped)
    }
}
#endif
