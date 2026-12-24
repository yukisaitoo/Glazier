import Foundation

/// What resting the pointer on an app's Dock icon came to, for the record of how previews do. There is none for a
/// pointer that only passed by.
public struct DockPreviewReport: Equatable, Sendable {
    public enum Ending: String, Sendable {
        case shown
        /// The app has no window to list.
        case noWindow
        /// The app was clicked or its preview went, and the pointer has not left its icon since.
        case keptAway
    }

    public let bundleIdentifier: String?
    public let ending: Ending
    /// From the Dock saying where the pointer is to the preview being made visible.
    public var seconds: Double?
    /// How many of its pictures had not landed when the preview was shown.
    public var missingPictures = 0
}
