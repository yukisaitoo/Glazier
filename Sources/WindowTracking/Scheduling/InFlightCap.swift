/// **At most `limit` items per owner run at once**; the rest wait in arrival order. The caller parks a
/// closure here instead of blocking a worker on a slot: a blocked operation would occupy the worker it waits
/// for. Used per pid by `AxCallScheduler` and by the window-command lane (`BackgroundWork.addCommand`).
struct InFlightCap<Owner: Hashable, Item> {
    let limit: Int
    private var running = [Owner: Int]()
    private var waiting = [Owner: [Item]]()

    init(limit: Int) {
        self.limit = limit
    }

    /// True: run `item` now, it holds one of the owner's slots. False: it waits until `finished` hands it out.
    mutating func admit(_ item: Item, for owner: Owner) -> Bool {
        let count = running[owner] ?? 0
        guard count < limit else {
            waiting[owner, default: []].append(item)
            return false
        }
        running[owner] = count + 1
        return true
    }

    /// One of the owner's items finished. Returns the next waiting item, which takes over the freed slot.
    mutating func finished(_ owner: Owner) -> Item? {
        if var queue = waiting[owner], !queue.isEmpty {
            let next = queue.removeFirst()
            waiting[owner] = queue.isEmpty ? nil : queue
            return next
        }
        let remaining = (running[owner] ?? 1) - 1
        running[owner] = remaining > 0 ? remaining : nil
        return nil
    }

    /// The owner is gone: forget its slots and drop what waits for them.
    mutating func removeOwner(_ owner: Owner) {
        running[owner] = nil
        waiting[owner] = nil
    }
}
