import Permissions
import SwiftUI

struct PermissionsPage: View {
    let model: SettingsModel

    var body: some View {
        Form {
            PermissionRow(.accessibility, status: model.accessibility) { model.grant(.accessibility) }
            PermissionRow(.screenRecording, status: model.screenRecording) { model.grant(.screenRecording) }
        }
        .formStyle(.grouped)
    }
}
