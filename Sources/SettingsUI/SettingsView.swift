import SwiftUI

/// The settings window's content: a sidebar of pages, as System Settings has.
public struct SettingsView: View {
    private static let sidebarWidth: CGFloat = 170

    private let model: SettingsModel

    public init(model: SettingsModel) {
        self.model = model
    }

    public var body: some View {
        // A plain row, not a NavigationSplitView: a split view's divider can be dragged until the sidebar is gone
        // and shows a resize cursor, and neither can be switched off.
        // See docs/research/swiftui.md "A NavigationSplitView sidebar can always be dragged shut".
        HStack(spacing: 0) {
            List(SettingsPage.allCases, selection: selectedPage) { page in
                Label(page.title, systemImage: page.symbol)
            }
            .listStyle(.sidebar)
            .frame(width: Self.sidebarWidth)
            Divider()
            page
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(width: 640, height: 400)
    }

    /// A click on the empty part of the list would otherwise clear the selection and leave no page chosen.
    private var selectedPage: Binding<SettingsPage?> {
        Binding { model.page } set: { newPage in
            if let newPage { model.page = newPage }
        }
    }

    @ViewBuilder private var page: some View {
        switch model.page ?? .general {
        case .general: GeneralPage(model: model)
        case .spaces: SpacesPage(model: model)
        case .shortcuts: ShortcutsPage(model: model)
        case .permissions: PermissionsPage(model: model)
        case .about: AboutPage(version: model.version)
        }
    }
}
