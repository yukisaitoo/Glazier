import Cocoa
import PrivateAPI

/// The engine's front door, and the only public thing in this module. Everything is on the main thread, where
/// the engine keeps its state, except the two members for the click tap.
@MainActor
public enum TrackingEngine {
    /// One tracked window, as values. An app with no window has no record. Neither has a window the engine holds
    /// to be gone though macOS still lists it, nor one whose app has ended its element and taken it off screen,
    /// which is closed to the user before the engine is sure of it.
    public struct WindowRecord: Sendable, Equatable {
        public let windowID: CGWindowID
        public let processID: pid_t
        public let bundleIdentifier: String?
        /// The app's name as the Dock shows it, in the user's language.
        public let appName: String?
        public let title: String
        /// Origin at the top left of the main display, as Accessibility and the window server report it.
        public let frame: CGRect?
        public let spaceIDs: [UInt64]
        public let isMinimized: Bool
        public let isFullscreen: Bool
        public let isOfHiddenApp: Bool
        /// A tab that is not the one its window shows. macOS keeps such a tab as a window of its own.
        public let isInactiveTab: Bool
        /// 0 for the window focused last, counting up.
        public let focusRank: Int
        /// Counts up with each window the engine comes to know, so the older of two windows has the lower number.
        public let creationOrder: Int
        /// Every window of the tab group this one belongs to, itself included. Empty for a window with no tabs.
        public let tabSiblingIDs: [CGWindowID]
        /// The commands the window's own title bar offers a button for, or would take without one.
        public let offeredCommands: Set<WindowCommand>
        /// The text of the red badge on the app's Dock icon, as `refreshDockBadges` last read it.
        public let dockBadge: String?
    }

    /// What the three buttons of a window's title bar do.
    public enum WindowCommand: Sendable, CaseIterable {
        case close
        /// Into the Dock, or back out of it.
        case toggleMinimized
        case toggleFullScreen
    }

    public struct SpacesRecord: Sendable, Equatable {
        /// The Space of the display that has the menu bar focus.
        public let current: UInt64
        /// The Space each display is showing.
        public let visible: [UInt64]
        /// Every Space, in the order Mission Control shows them, display after display.
        public let all: [UInt64]
    }

    public enum Change: Sendable, Equatable {
        /// Windows appeared, went, moved, changed Space or changed state.
        case windows
        /// The focused window or the frontmost app changed.
        case focus
        /// A new picture of this window is there to be read with `picture(of:)`.
        case picture(CGWindowID)
        /// The pointer went onto an icon of the Dock, or off one. Only announced while `watchesDockHover` is set.
        case dockHover
    }

    /// The icon of a running app in the Dock, with the pointer on it.
    public struct DockHover: Sendable, Equatable {
        public let processID: pid_t
        public let bundleIdentifier: String?
        /// Origin at the top left of the main display.
        public let iconFrame: CGRect
        /// The Dock's whole row of icons, in the same coordinates.
        public let listFrame: CGRect
    }

    /// A window as it last looked. Not `Sendable`: it is made and used on the main thread.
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
        /// The size, in points, of the screen area the picture shows. A sheet that hangs past its window makes
        /// that area larger than the window.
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
        TrackingHooks.dockHoverChanged = { MainActor.assumeIsolated { onChange(.dockHover) } }
        TrackingHooks.focusedWindowChanged = { _, _ in MainActor.assumeIsolated { onChange(.focus) } }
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

    /// Reads the current Space and the Space list again now, on the main thread. Does nothing before `start`.
    public static func rereadSpaces() {
        guard isStarted else { return }
        Spaces.refresh()
    }

    /// Whether the first inventory, or the look at a window it found, is still under way.
    public static var isDiscovering: Bool { WindowSurfaceInventory.isDiscoveryPending }

    /// Asks for a full inventory now. At most one runs per second.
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

    /// Asks a tracked window's app to close it, to put it in the Dock or take it out, or to make it full screen or
    /// not. The calls that wait on the app are made off the main thread, each once, at most two per app at a
    /// time. A window in full screen leaves it first and is closed or minimised a second later. The system
    /// beeps for a window that cannot take the command: one whose app has not answered for it yet, or a tab
    /// that is not showing, for the two toggles. Nothing is changed here: the list follows when macOS says
    /// the window has changed. False, with nothing done, when the window is not tracked.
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

    /// Whether some app is in front. Just after login, and when the front app has quit, none is.
    public static var hasFrontmostApp: Bool { Applications.frontmostPid != nil }

    public struct FrontApp: Sendable, Equatable {
        public let processID: pid_t
        public let bundleIdentifier: String?
        /// Whether the app is in full screen where the user is: the window they are in is, or failing a known
        /// window, the app's focused window or one of its windows on the current Space is.
        public let isFullScreen: Bool
    }

    /// The app in front, read when a `.focus` change has been announced. Nil when none is, or before `start`.
    public static func frontApp() -> FrontApp? {
        guard let pid = Applications.frontmostPid, let app = Applications.list.first(where: { $0.pid == pid }) else { return nil }
        let visibleSpaces = Set(Spaces.visibleSpaces)
        let isFullScreen = ShortcutExceptionContextResolver.isFullscreen(
            AttentionEngine.currentUserContext, appPid: pid, activeWindowIsFullscreen: app.focusedWindow?.isFullscreen == true,
            windows: Windows.list.compactMap {
                guard let wid = $0.cgWindowId else { return nil }
                let observed = $0.spaceMembershipObservation.spaceIds ?? []
                let display = observed.lazy.compactMap { space in
                    Spaces.screenSpacesMap.first { $0.value.contains(space) }.map { $0.key as String }
                }.first
                return FullscreenWindowEvidence(
                    pid: $0.application.pid, wid: wid, isFullscreen: $0.isFullscreen,
                    isOnCurrentSpace: $0.spaceIds.contains(Spaces.currentSpaceId), display: display,
                    isOnVisibleSpace: observed.contains { visibleSpaces.contains($0) })
            })
        return FrontApp(processID: pid, bundleIdentifier: app.bundleIdentifier, isFullScreen: isFullScreen)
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
        /// Origin at the top left of the main display.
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

        /// Origin at the top left of the main display.
        public func frame() -> Answer<CGRect> {
            Self.answer {
                let read = try element.attributes([kAXPositionAttribute, kAXSizeAttribute], pid: processID)
                guard let position = read.position, let size = read.size else { throw AxError.noAnswer }
                return CGRect(origin: position, size: size)
            }
        }

        /// The frame with the role and the subrole, in one round trip.
        public func frameAndRoles() -> Answer<FrameAndRoles> {
            Self.answer {
                let keys = [kAXPositionAttribute, kAXSizeAttribute, kAXRoleAttribute, kAXSubroleAttribute]
                let read = try element.attributes(keys, pid: processID)
                guard let position = read.position, let size = read.size else { throw AxError.noAnswer }
                return FrameAndRoles(frame: CGRect(origin: position, size: size), role: read.role, subrole: read.subrole)
            }
        }

        /// Whether the app says the size can be set. True when it does not say.
        public func isResizable() -> Bool {
            element.isSettable(kAXSizeAttribute, pid: processID)
        }

        /// The smallest size the window takes, from `AXMinSize` or else `AXMinimumSize`. Neither is in Apple's
        /// list of attributes, and most apps answer neither.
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

        /// The app's `AXEnhancedUserInterface` flag, which assistive apps switch on.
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

    /// Runs `body` off the main thread with the element of a tracked window. One block runs at a time per window,
    /// a newer block replaces one that is still waiting, and at most three run per app. The block runs once:
    /// `AxCallScheduler` only runs a block again when it throws, and `body` cannot.
    /// False, with `body` never run, when the window is not tracked or its app has not yet answered for it.
    @discardableResult
    public static func act(on windowID: CGWindowID, _ body: @escaping @Sendable (WindowElement) -> Void) -> Bool {
        guard let window = Windows.byWindowId[windowID], let element = window.axUiElement else { return false }
        let target = WindowElement(element: element, processID: window.application.pid)
        // The `wid-<id>-` prefix is the one `Windows` clears when the window goes.
        AxCallScheduler.shared.schedule(key: "wid-\(windowID)-act", pid: target.processID) { body(target) }
        return true
    }

    /// Brings a tracked window forward and gives it the keyboard: its app comes to the front, the window is raised,
    /// and macOS goes to the window's Space if it is on another. Nothing here waits on the window's app: the
    /// calls that do are made off the main thread. `onFronted` runs on the main thread once the app has been asked
    /// to come forward. It is not called for a window that could not be focused.
    /// False, with nothing done, when the window is not tracked.
    @discardableResult
    public static func focus(_ windowID: CGWindowID, onFronted: @escaping @MainActor () -> Void = {}) -> Bool {
        guard let window = Windows.byWindowId[windowID] else { return false }
        window.focus { MainActor.assumeIsolated { onFronted() } }
        return true
    }

    /// Whether windows may be captured: the app holds Screen Recording. While false nothing is asked of
    /// ScreenCaptureKit, which would answer a process without the grant by showing the system's prompt.
    public static var capturesPictures: Bool {
        get { WindowThumbnails.isPermitted }
        set { WindowThumbnails.isPermitted = newValue }
    }

    /// The largest size, in pixels, at which any picture is shown. No capture is taken larger, and none is
    /// taken at all while this is zero.
    public static var pictureMaxPixelSize: CGSize {
        get { WindowThumbnails.maxPixelSize.withLock { $0 } }
        set { WindowThumbnails.maxPixelSize.withLock { $0 = newValue } }
    }

    /// Whether a UI that shows pictures is on screen. While it is, every change to a window captures it again.
    /// While it is not, only a focus change, a new window and a settled Space switch do, and captures asked for
    /// with `capturePictures` that have not yet been sent are dropped.
    public static var isPictureUiOpen: Bool {
        get { WindowThumbnails.isUiOpen }
        set {
            WindowThumbnails.isUiOpen = newValue
            // Badges are only read while something shows them, so the quiet second has no next read to hold back.
            // Left running it would delay the first read of the next showing, which would draw a stale badge.
            if !newValue { Applications.dockBadgeThrottler.reset() }
        }
    }

    /// Whether the Dock is asked to tell of the pointer coming onto and leaving its icons. While set, the
    /// subscription is checked again whenever the Dock may have rebuilt its row of icons, which makes the old one
    /// go silent: at wake, on a change of the screens, and each time another app comes to the front.
    public static var watchesDockHover: Bool {
        get { DockEvents.watchesHover }
        set { DockEvents.watchesHover = newValue }
    }

    /// Asks the Dock, off the main thread, which icon the pointer is on. `completion` runs on the main thread:
    /// with nil when the pointer is on no icon of a running app the engine knows, or the Dock did not answer.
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

    /// Reads the red badges off the Dock's icons again, off the main thread and at most once a second. A
    /// `.windows` change follows when one has changed. Call it while something shows badges.
    public static func refreshDockBadges() {
        guard isStarted else { return }
        Applications.refreshBadgesAsync()
    }

    public static func picture(of windowID: CGWindowID) -> Picture? {
        guard let window = Windows.byWindowId[windowID], let contents = window.thumbnail, let area = window.thumbnailArea,
            area.width > 0, area.height > 0 else { return nil }
        return Picture(contents: contents, size: area.size)
    }

    /// Asks for a fresh picture of each of these windows, for a UI that is opening: in the order given, those in
    /// `prioritized` first. Each lands as a `.picture` change. Returns the windows a capture was sent for, which
    /// leaves out one that is being drawn back out of the Dock, and is empty without Screen Recording or with
    /// the screen locked.
    @discardableResult
    public static func capturePictures(_ windowIDs: [CGWindowID], prioritized: Set<CGWindowID>) -> Set<CGWindowID> {
        WindowThumbnails.refreshAsync(
            windowIDs.compactMap { Windows.byWindowId[$0] }, .refreshOnlyThumbnailsAfterShowUi, prioritizedIds: prioritized)
    }

    /// Call on the way out of the process, from any thread. No capture is sent from now on, and the call waits,
    /// at most five seconds, for the ones macOS has not answered: macOS shows a Screen Recording dialog for a
    /// capture that is still out when its process dies.
    public nonisolated static func finishCaptures() {
        ActiveWindowCaptures.beginTermination()
        let deadline = Date().addingTimeInterval(5)
        while ActiveWindowCaptures.outstandingCount() > 0, Date() < deadline { Thread.sleep(forTimeInterval: 0.1) }
    }

    public static func spaces() -> SpacesRecord {
        SpacesRecord(current: Spaces.currentSpaceId, visible: Spaces.visibleSpaces, all: Spaces.idsAndIndexes.map { $0.0 })
    }

    /// The events `handleClickEvent` wants, from a listen-only tap at `.cgAnnotatedSessionEventTap`.
    public nonisolated static var clickEvents: CGEventMask { WindowAttentionEvents.eventsOfInterest }

    /// Takes one event of the click tap, on the tap's thread. It names the window a click is about to activate.
    public nonisolated static func handleClickEvent(_ event: CGEvent) { WindowAttentionEvents.handle(event) }
}
