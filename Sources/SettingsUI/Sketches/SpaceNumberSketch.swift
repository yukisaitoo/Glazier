#if DEBUG
import SwiftUI

/// A sketch of the one box the Spaces page still lacks. The Space number box's phase replaces it with the real setting.
struct SpaceNumberSketch: View {
    @State private var showsNumber = false

    var body: some View {
        Section {
            Toggle("Show the Space number after switching", isOn: $showsNumber)
        }
    }
}
#endif
