import SwiftUI

/// The way from a feature's page to its shortcuts, which are on the Shortcuts page and nowhere else. It goes
/// under the page's last box, at the right.
struct ShortcutsButton: View {
    let model: SettingsModel

    var body: some View {
        HStack {
            Spacer()
            Button("Shortcuts…") { model.page = .shortcuts }
        }
    }
}
