#if DEBUG
import AppKit
import SwiftUI

/// A sketch of a list of apps with add and remove buttons under it. The buttons do nothing.
struct AppListSketch: View {
    struct App: Identifiable {
        let bundleID: String
        let name: String
        /// What the list does to this app, shown at the row's trailing edge.
        let note: String

        var id: String { bundleID }

        @MainActor var icon: NSImage {
            let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID)
            return url.map { NSWorkspace.shared.icon(forFile: $0.path) } ?? NSApplication.shared.applicationIconImage
        }
    }

    let title: String
    let detail: String?
    let apps: [App]

    var body: some View {
        Section {
            ForEach(apps) { app in
                LabeledContent {
                    Text(app.note)
                } label: {
                    Label {
                        Text(app.name)
                    } icon: {
                        Image(nsImage: app.icon)
                            .resizable()
                            .frame(width: 20, height: 20)
                    }
                }
            }
            HStack(spacing: 12) {
                Button("Add App", systemImage: "plus") {}
                Button("Remove App", systemImage: "minus") {}
                    .disabled(apps.isEmpty)
                Spacer()
            }
            .labelStyle(.iconOnly)
            .buttonStyle(.borderless)
        } header: {
            Text(title)
        } footer: {
            if let detail { Text(detail) }
        }
    }
}
#endif
