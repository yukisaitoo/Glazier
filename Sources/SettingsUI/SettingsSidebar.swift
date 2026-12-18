import SwiftUI

/// The list of pages down the left of the settings window.
struct SettingsSidebar: View {
    let model: SettingsModel

    var body: some View {
        List(SettingsPage.allCases, selection: selectedPage) { page in
            Label(page.title, systemImage: page.symbol)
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
