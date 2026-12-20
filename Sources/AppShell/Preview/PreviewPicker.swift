#if DEBUG
import AppKit
import SwiftUI

/// The preview's own window: the list of scenarios. Choosing one puts the app's windows into that state.
/// Closing it quits the preview.
@MainActor
final class PreviewPicker {
    private let window: NSWindow
    private var closing: NSObjectProtocol?

    init(choose: @escaping (PreviewScenario) -> Void) {
        window = NSWindow(contentViewController: NSHostingController(rootView: PreviewPickerView(choose: choose)))
        window.styleMask = [.titled, .closable]
        window.title = "Glazier Preview"
        // Stays above the windows it controls, which come forward each time a scenario is chosen.
        window.level = .floating
        closing = NotificationCenter.default.addObserver(forName: NSWindow.willCloseNotification, object: window, queue: .main) { _ in
            MainActor.assumeIsolated { NSApp.terminate(nil) }
        }
    }

    func show() {
        if let screen = NSScreen.main?.visibleFrame { window.setFrameTopLeftPoint(NSPoint(x: screen.minX + 20, y: screen.maxY - 20)) }
        // An accessory app is never frontmost by itself, so the window would open behind other apps.
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
    }
}

struct PreviewPickerView: View {
    let choose: (PreviewScenario) -> Void

    @State private var chosen: String?

    private var groups: [(title: String, scenarios: [PreviewScenario])] {
        PreviewScenario.all.reduce(into: []) { groups, scenario in
            if groups.last?.title == scenario.group { groups[groups.count - 1].scenarios.append(scenario) } else {
                groups.append((scenario.group, [scenario]))
            }
        }
    }

    private var scenario: PreviewScenario? {
        PreviewScenario.all.first { $0.id == chosen }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            List(selection: $chosen) {
                ForEach(groups, id: \.title) { group in
                    Section(group.title) {
                        ForEach(group.scenarios) { Text($0.title).tag($0.id) }
                    }
                }
            }
            .listStyle(.sidebar)
            Divider()
            VStack(alignment: .leading, spacing: 8) {
                Text(scenario?.hint ?? "Choose a scenario. Nothing here is saved, and nothing you change reaches macOS.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Button("Show Again") { scenario.map(choose) }
                    .disabled(scenario == nil)
                    .help("Puts the chosen scenario back as it started.")
            }
            .padding(12)
            .frame(maxWidth: .infinity, minHeight: 104, alignment: .topLeading)
        }
        .frame(width: 300, height: 620)
        .onChange(of: chosen) { scenario.map(choose) }
    }
}
#endif
