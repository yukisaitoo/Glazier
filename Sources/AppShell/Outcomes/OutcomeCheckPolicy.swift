/// When the result of an action is read again to see whether it lasted, and whether it can still be told. Once the user
/// has done something else, what is found says nothing about the action before.
struct OutcomeCheckPolicy {
    /// Seconds from the end of an action to the second look: long enough for macOS to announce a focus that had to
    /// cross to another Space, and for the tracking to have heard of it.
    static let delay = 0.5

    private var latest = 0

    /// An action has been made. Returns its number.
    mutating func began() -> Int {
        latest += 1
        return latest
    }

    func canStillBeTold(_ action: Int) -> Bool { action == latest }
}
