import Foundation

/// The window facts `PhantomWindowDetector` decides from, constructed directly in tests. DERIVED, not stored:
/// `TrackedWindow.storedWindowState` projects the record, and `TrackedWindowState.windowState(_:)` patches the
/// derived `isTabbed` and `isPhantom` in.
///
/// **No nested `ApplicationState`**: kernels that also need application facts take it as a separate
/// parameter alongside the window state. This avoids two mutable copies of the same app data going
/// out of sync (one on `Application`, one nested inside each `WindowState`).
struct WindowState {
    var isPhantom: Bool
    var isWindowlessApp: Bool
    var isFullscreen: Bool
    var isMinimized: Bool
    var isTabbed: Bool
    var spaceIds: [UInt64]          // CGSSpaceID === UInt64
    var lastFocusOrder: Int
    var creationOrder: Int
    var title: String
}

/// Which source currently backs a tracked switch destination. Unresolved/rejected physical surfaces live in
/// `WindowSurfaceInventory`, not in the user-facing `Windows` collection.
enum AxSemanticStatus: Equatable {
    case axVerified
    case attentionCandidate
}
