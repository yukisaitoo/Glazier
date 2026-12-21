import SwiftUI

/// The page chosen in the sidebar.
public struct SettingsPageView: View {
    private let model: SettingsModel

    public init(model: SettingsModel) {
        self.model = model
    }

    public var body: some View {
        switch model.page ?? .general {
        case .general: GeneralPage(model: model)
        case .windowSnapping: WindowSnappingPage(model: model)
        case .spaces: SpacesPage(model: model)
        case .shortcuts: ShortcutsPage(model: model)
        case .permissions: PermissionsPage(model: model)
        case .about: AboutPage(version: model.version)
        #if DEBUG
        case .windowSwitcher: WindowSwitcherSketch()
        #endif
        }
    }
}
