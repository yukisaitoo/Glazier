import SwiftUI

struct GeneralPage: View {
    let model: SettingsModel

    var body: some View {
        Form {
            Section {
                let isOn = Binding { [.enabled, .needsApproval].contains(model.loginItem) } set: { model.setLoginItem($0) }
                Toggle("Open at Login", isOn: isOn)
                    .disabled(model.loginItem == .unavailable)
                if let note = loginItemNote {
                    Text(note)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
            }
            Section {
                Toggle("Show in Menu Bar", isOn: Binding { model.showsMenuBarItem } set: { model.setShowsMenuBarItem($0) })
                if !model.showsMenuBarItem {
                    Text("To get back to Settings, open Glazier again from Finder or Spotlight.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .formStyle(.grouped)
    }

    private var loginItemNote: String? {
        switch model.loginItem {
        case .needsApproval: "Allow Glazier in System Settings, under General, Login Items, to finish turning this on."
        case .unavailable: "Not available in a development build."
        case .enabled, .off: nil
        }
    }
}
