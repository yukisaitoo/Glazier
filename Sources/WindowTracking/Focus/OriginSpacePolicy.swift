/// Whether fronting a window leaves the Space the user is on, whose front app must then be put back
/// (`Window.restoreOriginSpaceFront`). The repair must not run when no Space is left: it would name the previous app
/// as the front of a Space still on screen, which brings that app back.
enum OriginSpacePolicy {
    /// `origin` is the current Space of one display only, so a window on another display leaves it alone, whether its
    /// own Space is showing or not. No target Space means unknown, not elsewhere.
    static func leaves(_ origin: UInt64, for target: [UInt64], visible: [UInt64], displays: [[UInt64]]) -> Bool {
        guard !target.isEmpty, !target.contains(where: { visible.contains($0) }) else { return false }
        return displays.contains { $0.contains(origin) && $0.contains(where: target.contains) }
    }
}
