import SwiftUI

/// The settings window's content: a sidebar of pages, as System Settings has.
public struct SettingsView: View {
    @Bindable private var model: SettingsModel

    public init(model: SettingsModel) {
        self.model = model
    }

    public var body: some View {
        // The sidebar is the only way between pages, so it cannot be hidden: the column is pinned open, and its
        // toolbar button is removed.
        NavigationSplitView(columnVisibility: .constant(.all)) {
            List(SettingsPage.allCases, selection: $model.page) { page in
                Label(page.title, systemImage: page.symbol)
            }
            .toolbar(removing: .sidebarToggle)
            // Last, so it applies to the column: put before the toolbar modifier, the width is not honoured.
            .navigationSplitViewColumnWidth(170)
        } detail: {
            Group {
                switch model.page ?? .general {
                case .general: GeneralPage(model: model)
                case .spaces: SpacesPage(model: model)
                case .shortcuts: ShortcutsPage(model: model)
                case .permissions: PermissionsPage(model: model)
                case .about: AboutPage(version: model.version)
                }
            }
            .navigationTitle((model.page ?? .general).title)
        }
        .frame(width: 640, height: 400)
    }
}
