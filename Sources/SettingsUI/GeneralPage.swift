import SwiftUI

struct GeneralPage: View {
    let model: SettingsModel

    var body: some View {
        Form {
            // A second Text in a control's label is drawn by the form as the small grey line under the first.
            Toggle(isOn: Binding { [.enabled, .needsApproval].contains(model.loginItem) } set: { model.setLoginItem($0) }) {
                Text("Open at Login")
                if let loginItemNote { Text(loginItemNote) }
            }
            Toggle("Show in menu bar", isOn: Binding { model.showsMenuBarItem } set: { model.setShowsMenuBarItem($0) })
        }
        .formStyle(.grouped)
    }

    private var loginItemNote: String? {
        guard model.loginItem == .needsApproval else { return nil }
        return "Waiting for approval in System Settings > General > Login Items & Extensions."
    }
}
