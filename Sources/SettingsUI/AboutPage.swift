import SwiftUI

struct AboutPage: View {
    let version: String

    var body: some View {
        Form {
            Section {
                HStack(spacing: 12) {
                    Image(nsImage: NSApplication.shared.applicationIconImage)
                        .resizable()
                        .frame(width: 56, height: 56)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Glazier")
                            .font(.title2.weight(.semibold))
                        Text(version)
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(.vertical, 4)
            }
            Section {
                // A Text made from a literal reads Markdown, so each name is a link.
                Text(
                    """
                    Built on [AltTab](https://github.com/lwouis/alt-tab-macos), \
                    [Rectangle](https://github.com/rxhanson/Rectangle) and \
                    [InstantSpaceSwitcher](https://github.com/jurplel/InstantSpaceSwitcher).
                    """
                )
                LabeledContent("License", value: "GNU General Public License, version 3")
            }
        }
        .formStyle(.grouped)
    }
}
