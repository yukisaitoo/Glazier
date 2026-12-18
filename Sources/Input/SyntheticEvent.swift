/// Events the app posts itself.
public enum SyntheticEvent {
    /// Written into the source user data field of every event the app posts, so each tap can let the app's own
    /// events through. One value for the whole app. See docs/research/input.md "Faked events carry a tag so taps can tell them apart".
    public static let tag: Int64 = 0x474C_5A52 // "GLZR"
}
