public struct DesktopSpaces: Sendable, Equatable {
    /// The Space of the display that has the menu bar focus.
    public let current: UInt64
    /// The Space each display is showing.
    public let visible: [UInt64]
    /// Every Space, in the order Mission Control shows them, display after display.
    public let all: [UInt64]

    public init(current: UInt64, visible: [UInt64], all: [UInt64]) {
        self.current = current
        self.visible = visible
        self.all = all
    }
}
