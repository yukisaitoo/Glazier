import Cocoa
import PrivateAPI

/// The engine's front door, and the only public thing in this module. Everything is on the main thread, where
/// the engine keeps its state, except the members marked `nonisolated` and the calls on a `WindowElement`, which
/// must be made off it.
///
/// What a caller may rely on is said once, on the matching member of `DesktopModel`: `Desktop`, `DesktopWindow` and
/// the types beside them. A comment here adds what only the engine knows.
@MainActor
public enum TrackingEngine {
    /// One tracked window, as values. An app with no window has no record. Neither has a window the engine holds
    /// to be gone though macOS still lists it, nor one whose app has ended its element and taken it off screen,
    /// which is closed to the user before the engine is sure of it.
    public struct WindowRecord: Sendable, Equatable {
        public let windowID: CGWindowID
        public let processID: pid_t
        public let bundleIdentifier: String?
        public let appName: String?
        public let title: String
        public let frame: CGRect?
        public let spaceIDs: [UInt64]
        public let isMinimized: Bool
        public let isFullscreen: Bool
        public let isOfHiddenApp: Bool
        public let isInactiveTab: Bool
        public let focusRank: Int
        public let creationOrder: Int
        public let tabSiblingIDs: [CGWindowID]
        public let offeredCommands: Set<WindowCommand>
        public let dockBadge: String?
    }

    public enum WindowCommand: Sendable, CaseIterable {
        case close
        case toggleMinimized
        case toggleFullScreen
    }

    public struct SpacesRecord: Sendable, Equatable {
        public let current: UInt64
        public let visible: [UInt64]
        public let all: [UInt64]
    }

    public enum Change: Sendable, Equatable {
        case windows
        case focus
        case picture(CGWindowID)
        case noPicture(CGWindowID)
        case dockHover
    }

    public struct DockHover: Sendable, Equatable {
        public let processID: pid_t
        public let bundleIdentifier: String?
        public let iconFrame: CGRect
        public let listFrame: CGRect
    }

    public struct Picture {
        let contents: CALayerContents
        /// What a layer takes as its contents: an image, or a surface. The surface belongs to a pixel buffer that
        /// this value keeps alive, so hold on to the value for as long as a layer shows it.
        public var layerContents: Any? {
            switch contents {
            case .cgImage(let image): return image
            case .pixelBuffer(let buffer): return buffer.flatMap { CVPixelBufferGetIOSurface($0)?.takeUnretainedValue() }
            }
        }
        public let size: CGSize
    }

    /// Called on every change, on the main thread. One listener: `DesktopModel` hands changes on to the rest.
    public static var onChange: @MainActor (Change) -> Void = { _ in }

    private static var isStarted = false

    /// Starts tracking. Needs the Accessibility permission, a running `NSApplication` and at least one screen.
    /// False, with nothing started, when macOS lacks one of the private calls the engine makes.
    /// Nothing is undone at quit: the window server and Accessibility drop a process's registrations with it.
    @discardableResult
    public static func start() -> Bool {
        guard !isStarted else { return true }
        guard WindowTrackingCallsAreAvailable(), SpaceCallsAreAvailable() else {
            Logger.error { "window tracking not started: a private call is missing" }
            return false
        }
        isStarted = true
        TrackingHooks.windowsChanged = { stale, _ in
            WindowThumbnails.refreshAsync(stale, .refreshUiAfterExternalEvent)
            MainActor.assumeIsolated { onChange(.windows) }
        }
        TrackingHooks.pictureArrived = { windowID in MainActor.assumeIsolated { onChange(.picture(windowID)) } }
        TrackingHooks.pictureFailed = { windowID in MainActor.assumeIsolated { onChange(.noPicture(windowID)) } }
        TrackingHooks.dockHoverChanged = { MainActor.assumeIsolated { onChange(.dockHover) } }
        TrackingHooks.focusedWindowChanged = { MainActor.assumeIsolated { onChange(.focus) } }
        BackgroundWork.start()
        AXUIElement.setGlobalTimeout()
        WindowServerEvents.observe()
        Spaces.refresh()
        Screens.refresh()
        ScreensEvents.observe()
        ScreenLockEvents.observe()
        SleepWakeEvents.observe()
        Applications.initialDiscovery()
        // The one full inventory at launch. It needs the Space list read above, and is put off a beat so that
        // it does not compete with the rest of launch.
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) { Applications.manuallyRefreshAllWindows() }
        Logger.info { "window tracking started" }
        return true
    }

    /// The app posted a Space switch. Window events count as part of a Space change from now, not only from the
    /// window server's announcement, which can come 0.4 seconds later. Does nothing before `start`.
    public static func spaceSwitchPosted() {
        guard isStarted else { return }
        WindowServerEvents.spaceSwitchPosted()
    }

    public static func rereadSpaces() {
        guard isStarted else { return }
        Spaces.refresh()
    }

    public static var isDiscovering: Bool { WindowSurfaceInventory.isDiscoveryPending }

    public static func rescan() { Applications.manuallyRefreshAllWindows() }

    public static func windows() -> [WindowRecord] {
        Windows.list.compactMap(record)
    }

    public static func window(_ windowID: CGWindowID) -> WindowRecord? {
        Windows.byWindowId[windowID].flatMap(record)
    }

    private static func record(_ window: Window) -> WindowRecord? {
        guard !window.isWindowlessApp, !window.isPhantom, let windowID = window.cgWindowId,
            !window.tracked.isClosingOffScreen(appHidden: window.application.isHidden) else { return nil }
        return WindowRecord(
            windowID: windowID, processID: window.application.pid, bundleIdentifier: window.application.bundleIdentifier,
            appName: window.application.localizedName, title: window.title, frame: window.frame, spaceIDs: window.spaceIds,
            isMinimized: window.isMinimized, isFullscreen: window.isFullscreen, isOfHiddenApp: window.isHidden,
            isInactiveTab: window.isTabbed, focusRank: window.lastFocusOrder, creationOrder: window.creationOrder,
            tabSiblingIDs: window.tabbedSiblingWids ?? [], offeredCommands: commands(window.offeredButtons),
            dockBadge: window.application.dockLabel)
    }

    private static func commands(_ buttons: TitleBarButtons) -> Set<WindowCommand> {
        var commands = Set<WindowCommand>()
        if buttons.contains(.close) { commands.insert(.close) }
        if buttons.contains(.minimize) { commands.insert(.toggleMinimized) }
        if buttons.contains(.fullscreen) { commands.insert(.toggleFullScreen) }
        return commands
    }

    /// The calls that wait on the app are made off the main thread, each once, at most two per app at a time.
    /// Nothing is changed here: the list follows when macOS says the window has changed.
    @discardableResult
    public static func perform(_ command: WindowCommand, on windowID: CGWindowID) -> Bool {
        guard let window = Windows.byWindowId[windowID] else { return false }
        switch command {
        case .close: window.close()
        case .toggleMinimized: window.minDemin()
        case .toggleFullScreen: window.toggleFullscreen()
        }
        return true
    }

    /// Call when a list of windows is about to be shown to the user. From the first call on, the order in which
    /// windows were focused is the user's own history, and the guess made at launch from how windows are stacked
    /// is no longer redone. During a Space change the Spaces are read again first: one round trip to the window
    /// server on this thread, so that the list is not built against the Space being left.
    public static func prepareToShow() {
        guard isStarted else { return }
        Windows.endStartupOrderSeeding()
        if WindowServerEvents.inSpaceTransition { Spaces.refresh() }
    }

    public static var hasFrontmostApp: Bool { Applications.frontmostPid != nil }

    public static func frontAppBundleID() -> String? {
        guard let pid = Applications.frontmostPid else { return nil }
        return Applications.list.first { $0.pid == pid }?.bundleIdentifier
    }

    /// What an Accessibility call on a window came back with.
    public enum Answer<Value> {
        case value(Value)
        /// The app did not answer within the messaging timeout.
        case busy
        /// The app answered that it cannot: the element is gone, or the attribute is missing or cannot be set.
        case refused
    }

    public struct FrameAndRoles: Sendable {
        public let frame: CGRect
        public let role: String?
        public let subrole: String?

        public init(frame: CGRect, role: String?, subrole: String?) {
            self.frame = frame
            self.role = role
            self.subrole = subrole
        }
    }

    /// One tracked window's Accessibility element, for the block `act` runs. Each call is a round trip to the
    /// window's app and waits for it, so none may be made on the main thread.
    public struct WindowElement: @unchecked Sendable {
        let element: AXUIElement
        public let processID: pid_t

        public func frame() -> Answer<CGRect> {
            Self.answer {
                let read = try element.attributes([kAXPositionAttribute, kAXSizeAttribute], pid: processID)
                guard let position = read.position, let size = read.size else { throw AxError.noAnswer }
                return CGRect(origin: position, size: size)
            }
        }

        public func frameAndRoles() -> Answer<FrameAndRoles> {
            Self.answer {
                let keys = [kAXPositionAttribute, kAXSizeAttribute, kAXRoleAttribute, kAXSubroleAttribute]
                let read = try element.attributes(keys, pid: processID)
                guard let position = read.position, let size = read.size else { throw AxError.noAnswer }
                return FrameAndRoles(frame: CGRect(origin: position, size: size), role: read.role, subrole: read.subrole)
            }
        }

        public func isResizable() -> Answer<Bool> {
            AXUIElement.onCorrectThread(pid: processID) {
                var settable = DarwinBoolean(false)
                switch AXUIElementIsAttributeSettable(element, kAXSizeAttribute as CFString, &settable) {
                case .success: return .value(settable.boolValue)
                case .cannotComplete: return .busy
                default: return .refused
                }
            }
        }

        /// From `AXMinSize` or else `AXMinimumSize`. Neither is in Apple's list of attributes. See
        /// docs/research/accessibility.md "A window's minimum size is read from two attributes that are not standard".
        public func minimumSize() -> Answer<CGSize> {
            for key in ["AXMinSize", "AXMinimumSize"] {
                switch copy(key, from: element) {
                case .value(let value):
                    var size = CGSize.zero
                    // `as?` to a CoreFoundation type succeeds on any object, so the type is checked by hand.
                    if CFGetTypeID(value) == AXValueGetTypeID(), AXValueGetValue(value as! AXValue, .cgSize, &size) {
                        return .value(size)
                    }
                case .busy: return .busy
                case .refused: continue
                }
            }
            return .refused
        }

        public func enhancedUserInterface() -> Answer<Bool> {
            switch copy(Self.enhancedUserInterfaceKey, from: AXUIElementCreateApplication(processID)) {
            case .value(let value): return (value as? Bool).map { .value($0) } ?? .refused
            case .busy: return .busy
            case .refused: return .refused
            }
        }

        public func setEnhancedUserInterface(_ isOn: Bool) -> Answer<Void> {
            let app = AXUIElementCreateApplication(processID)
            return Self.answer {
                try AXUIElement.onCorrectThread(pid: processID) { try app.setAttribute(Self.enhancedUserInterfaceKey, isOn) }
            }
        }

        private static let enhancedUserInterfaceKey = "AXEnhancedUserInterface"

        private func copy(_ key: String, from element: AXUIElement) -> Answer<CFTypeRef> {
            AXUIElement.onCorrectThread(pid: processID) {
                var value: CFTypeRef?
                switch AXUIElementCopyAttributeValue(element, key as CFString, &value) {
                case .success: return value.map { .value($0) } ?? .refused
                case .cannotComplete: return .busy
                default: return .refused
                }
            }
        }

        public func setPosition(_ position: CGPoint) -> Answer<Void> {
            var position = position
            return set(kAXPositionAttribute, AXValueCreate(.cgPoint, &position))
        }

        public func setSize(_ size: CGSize) -> Answer<Void> {
            var size = size
            return set(kAXSizeAttribute, AXValueCreate(.cgSize, &size))
        }

        private func set(_ key: String, _ value: AXValue?) -> Answer<Void> {
            Self.answer {
                guard let value else { throw AxError.noAnswer }
                try AXUIElement.onCorrectThread(pid: processID) { try element.setAttribute(key, value) }
            }
        }

        private static func answer<Value>(_ call: () throws -> Value) -> Answer<Value> {
            do { return .value(try call()) } catch AxError.appUnresponsive { return .busy } catch { return .refused }
        }
    }

    /// What a block given to `act` learned of the app. The scheduler keeps a hung app's calls off the lanes every app
    /// shares, and lets them back on the first call that succeeds.
    public enum Contact: Sendable {
        case answered
        /// The app did not answer a call within the messaging timeout.
        case timedOut
        /// The block made no call.
        case notAsked
    }

    /// At most three blocks run per app. A block runs once: neither error thrown here is retried.
    @discardableResult
    public static func act(on windowID: CGWindowID, _ body: @escaping @Sendable (WindowElement) -> Contact) -> Bool {
        guard let window = Windows.byWindowId[windowID], let element = window.axUiElement else { return false }
        let target = WindowElement(element: element, processID: window.application.pid)
        // The `wid-<id>-` prefix is the one `Windows` clears when the window goes.
        AxCallScheduler.shared.schedule(key: "wid-\(windowID)-act", pid: target.processID) {
            switch body(target) {
            case .answered: break
            case .timedOut: throw AxError.appUnresponsiveDoNotRetry
            case .notAsked: throw AxError.noAnswer
            }
        }
        return true
    }

    /// Nothing here waits on the window's app: the calls that do are made off the main thread.
    @discardableResult
    public static func focus(_ windowID: CGWindowID, onFronted: @escaping @MainActor () -> Void = {}) -> Bool {
        guard let window = Windows.byWindowId[windowID] else { return false }
        window.focus { MainActor.assumeIsolated { onFronted() } }
        return true
    }

    public static var capturesPictures: Bool {
        get { WindowThumbnails.isPermitted }
        set { WindowThumbnails.isPermitted = newValue }
    }

    public static var pictureMaxPixelSize: CGSize {
        get { WindowThumbnails.maxPixelSize.withLock { $0 } }
        set { WindowThumbnails.maxPixelSize.withLock { $0 = newValue } }
    }

    /// Whether a UI that shows pictures is on screen. While it is not, captures asked for with `capturePictures`
    /// that have not yet been sent are dropped.
    public static var isPictureUiOpen: Bool {
        get { WindowThumbnails.isUiOpen }
        set {
            WindowThumbnails.isUiOpen = newValue
            // Badges are only read while something shows them, so the quiet second has no next read to hold back.
            // Left running it would delay the first read of the next showing, which would draw a stale badge.
            if !newValue { Applications.dockBadgeThrottler.reset() }
        }
    }

    /// While set, the subscription is checked again whenever the Dock may have rebuilt its row of icons
    /// (`DockEvents.dockMayHaveRebuiltList`).
    public static var watchesDockHover: Bool {
        get { DockEvents.watchesHover }
        set { DockEvents.watchesHover = newValue }
    }

    /// Nil also for a running app the engine does not know.
    public static func readDockHover(_ completion: @escaping @MainActor (DockHover?) -> Void) {
        DockEvents.readHoveredItem { item in
            MainActor.assumeIsolated {
                guard let item, let application = DockEvents.application(for: item) else { return completion(nil) }
                completion(DockHover(
                    processID: application.pid, bundleIdentifier: application.bundleIdentifier ?? item.bundleId,
                    iconFrame: item.axFrame, listFrame: item.listAxFrame))
            }
        }
    }

    public static func refreshDockBadges() {
        guard isStarted else { return }
        Applications.refreshBadgesAsync()
    }

    public static func picture(of windowID: CGWindowID) -> Picture? {
        guard let window = Windows.byWindowId[windowID], let contents = window.thumbnail, let area = window.thumbnailArea,
            area.width > 0, area.height > 0 else { return nil }
        return Picture(contents: contents, size: area.size)
    }

    @discardableResult
    public static func capturePictures(_ windowIDs: [CGWindowID], prioritized: Set<CGWindowID>) -> Set<CGWindowID> {
        WindowThumbnails.refreshAsync(
            windowIDs.compactMap { Windows.byWindowId[$0] }, .refreshOnlyThumbnailsAfterShowUi, prioritizedIds: prioritized)
    }

    public nonisolated static func finishCaptures() {
        ActiveWindowCaptures.beginTermination()
        let deadline = Date().addingTimeInterval(5)
        while ActiveWindowCaptures.outstandingCount() > 0, Date() < deadline { Thread.sleep(forTimeInterval: 0.1) }
    }

    public static func spaces() -> SpacesRecord {
        SpacesRecord(current: Spaces.currentSpaceId, visible: Spaces.visibleSpaces, all: Spaces.idsAndIndexes.map { $0.0 })
    }

    public nonisolated static var clickEvents: CGEventMask { WindowAttentionEvents.eventsOfInterest }

    public nonisolated static func handleClickEvent(_ event: CGEvent) { WindowAttentionEvents.handle(event) }
}
