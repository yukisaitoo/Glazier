import SwiftUI

/// The list of pages down the left of the settings window.
struct SettingsSidebar: View {
    let model: SettingsModel

    var body: some View {
        List(selection: selectedPage) {
            // In a sidebar list, a section with no header draws nothing of its own: the list leaves a gap before it.
            // See docs/research/ui-and-build.md "A sidebar list parts sections that have no header with a gap".
            ForEach(SettingsPage.groups, id: \.self) { group in
                Section {
                    ForEach(group) { page in
                        // The icon's style is the colour `Color.secondary`. Left to the list, or given the style
                        // `.secondary`, it is drawn with a compositing filter in the key window, and Mission Control
                        // leaves such a layer out of its picture of the window.
                        // See docs/research/ui-and-build.md "Mission Control drops a sidebar label's icon".
                        Label { Text(page.title) } icon: { Image(systemName: page.symbol).foregroundStyle(Color.secondary) }
                    }
                }
            }
        }
        .listStyle(.sidebar)
    }

    /// A click on the empty part of the list would otherwise clear the selection and leave no page chosen.
    private var selectedPage: Binding<SettingsPage?> {
        Binding { model.page } set: { newPage in
            if let newPage { model.page = newPage }
        }
    }
}
