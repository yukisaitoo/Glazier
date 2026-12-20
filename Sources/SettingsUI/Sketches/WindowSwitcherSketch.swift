#if DEBUG
import SwiftUI

/// A sketch of the Window Switcher page, for judging the settings window before the feature exists. The controls
/// move and nothing is behind them. The feature's phase replaces this with the real page.
struct WindowSwitcherSketch: View {
    @State private var isOn = true
    @State private var size = "Medium"
    @State private var titles = "Window title"
    @State private var order = "Name"
    @State private var showsWindowlessApps = false
    @State private var showsDockPreviews = true
    @State private var previewSpaces = "All Spaces"

    var body: some View {
        Form {
            Section {
                Toggle(isOn: $isOn) {
                    Text("Show the window switcher")
                    Text("Opens when you press the switcher shortcut.")
                }
            }
            Group {
                Section {
                    picker("Switcher size", $size, ["Small", "Medium", "Large"])
                        .pickerStyle(.segmented)
                    picker("Titles", $titles, ["Window title", "App name", "App name and window title", "None"])
                }
                Section {
                    picker("Order windows by", $order, ["Space", "Name"])
                    Toggle("Show apps with no open windows", isOn: $showsWindowlessApps)
                }
                Section {
                    Toggle("Show window previews when hovering over Dock icons", isOn: $showsDockPreviews)
                    picker("Windows from", $previewSpaces, ["All Spaces", "Current Space"])
                        .disabled(!showsDockPreviews)
                }
                AppListSketch(title: "App exceptions", detail: nil, apps: [
                    .init(bundleID: "com.apple.finder", name: "Finder", note: "Hidden with no windows"),
                    .init(bundleID: "com.apple.FaceTime", name: "FaceTime", note: "Hidden with no windows"),
                    .init(bundleID: "com.apple.ScreenSharing", name: "Screen Sharing", note: "Shortcut off in full screen")
                ])
            }
            .disabled(!isOn)
        }
        .formStyle(.grouped)
    }

    private func picker(_ title: String, _ selection: Binding<String>, _ options: [String]) -> some View {
        Picker(title, selection: selection) {
            ForEach(options, id: \.self) { Text($0).tag($0) }
        }
    }
}
#endif
