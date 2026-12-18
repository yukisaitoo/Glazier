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
            .disabled(model.loginItem == .unavailable)
            Toggle(isOn: Binding { model.showsMenuBarItem } set: { model.setShowsMenuBarItem($0) }) {
                Text("Show in menu bar")
                if !model.showsMenuBarItem { Text("To get back to Settings, open Glazier again from Finder or Spotlight.") }
            }
        }
        .formStyle(.grouped)
    }

    private var loginItemNote: String? {
        switch model.loginItem {
        case .needsApproval: "Waiting for approval in System Settings > General > Login Items & Extensions."
        case .unavailable: "Not available in a development build."
        case .enabled, .off: nil
        }
    }
}
