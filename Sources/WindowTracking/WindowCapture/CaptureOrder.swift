/// The order a capture burst is enqueued in, which is the order thumbnails land: `ActiveWindowCaptures` admits
/// requests first-in first-out, and the OS serves them one at a time.
enum CaptureOrder {
    /// Prioritized items first (the tiles on screen), each group in the order given, so a caller puts the window
    /// it wants captured first at the front (the switcher puts its selected window there).
    static func prioritizedFirst<T>(_ items: [T], _ isPrioritized: (T) -> Bool) -> [T] {
        items.filter(isPrioritized) + items.filter { !isPrioritized($0) }
    }
}
