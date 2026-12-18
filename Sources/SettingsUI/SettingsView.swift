import SwiftUI

/// The settings window's content: a sidebar of pages, as System Settings has.
public struct SettingsView: View {
    @Bindable private var model: SettingsModel

    public init(model: SettingsModel) {
        self.model = model
    }

    public var body: some View {
        NavigationSplitView {
            List(SettingsPage.allCases, selection: $model.page) { page in
                Label(page.title, systemImage: page.symbol)
            }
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
