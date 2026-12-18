import SwiftUI

struct AboutPage: View {
    let version: String

    private static let sources = [
        ("AltTab", "https://github.com/lwouis/alt-tab-macos"),
        ("Rectangle", "https://github.com/rxhanson/Rectangle"),
        ("InstantSpaceSwitcher", "https://github.com/jurplel/InstantSpaceSwitcher")
    ]

    var body: some View {
        Form {
            Section {
                HStack(spacing: 12) {
                    Image(systemName: "macwindow.on.rectangle")
                        .font(.system(size: 34))
                        .foregroundStyle(.tint)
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
            Section("Built On") {
                ForEach(Self.sources, id: \.0) { name, address in
                    if let url = URL(string: address) {
                        LabeledContent(name) { Link(address.replacingOccurrences(of: "https://", with: ""), destination: url) }
                    }
                }
            }
            Section {
                LabeledContent("License", value: "GNU General Public License, version 3")
            }
        }
        .formStyle(.grouped)
    }
}
