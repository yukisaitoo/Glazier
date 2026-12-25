import Cocoa

class Screens {
    static var all = [ScreenUuid: NSScreen]()

    static func refresh() {
        all.removeAll()
        NSScreen.clearUuidCache()
        for screen in NSScreen.screens {
            guard let uuid = screen.cachedUuid() else { continue }
            all[uuid] = screen
        }
    }
}

extension NSScreen {
    private static var uuidCache = [ObjectIdentifier: ScreenUuid]()

    func number() -> CGDirectDisplayID? {
        return deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID
    }

    func uuid() -> ScreenUuid? {
        guard let screenNumber = number(),
        // these APIs implicitly unwrap their return values, but it can actually be nil thus we check
        let screenUuid = CGDisplayCreateUUIDFromDisplayID(screenNumber),
        let uuid = CFUUIDCreateString(nil, screenUuid.takeRetainedValue()) else { return nil }
        return uuid
    }

    static func clearUuidCache() {
        uuidCache.removeAll(keepingCapacity: true)
    }

    func cachedUuid() -> ScreenUuid? {
        let key = ObjectIdentifier(self)
        if let uuid = NSScreen.uuidCache[key] { return uuid }
        guard let uuid = uuid() else { return nil }
        NSScreen.uuidCache[key] = uuid
        return uuid
    }
}

typealias ScreenUuid = CFString
