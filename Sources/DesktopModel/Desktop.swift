import CoreGraphics
import Foundation
import WindowTracking

/// One window, as plain values. An app with no window has none, and neither has a window the tracking holds
/// to be gone or closing though macOS still lists it.
public struct DesktopWindow: Sendable, Equatable {
    public let id: CGWindowID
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
    /// Counts up with each window the tracking comes to know, so the older of two windows has the lower number.
    public let creationOrder: Int
    /// Every window of the tab group this one belongs to, itself included. Empty for a window with no tabs.
    public let tabSiblingIDs: [CGWindowID]
    /// The commands the window's own title bar offers a button for, or would take without one.
    public var offeredCommands = Set(Command.allCases)
    /// The text of the red badge on the app's Dock icon, as `Desktop.refreshDockBadges` last read it.
    public var dockBadge: String?

    /// What the three buttons of a window's title bar do, in the order the title bar has them.
    public enum Command: Sendable, CaseIterable {
        case close
        /// Into the Dock, or back out of it.
        case toggleMinimized
        case toggleFullScreen
    }

    public init(
        id: CGWindowID, processID: pid_t, bundleIdentifier: String?, appName: String? = nil, title: String, frame: CGRect?,
        spaceIDs: [UInt64], isMinimized: Bool, isFullscreen: Bool, isOfHiddenApp: Bool, isInactiveTab: Bool, focusRank: Int,
        creationOrder: Int = 0, tabSiblingIDs: [CGWindowID] = []
    ) {
        self.id = id
        self.processID = processID
        self.bundleIdentifier = bundleIdentifier
        self.appName = appName
        self.title = title
        self.frame = frame
        self.spaceIDs = spaceIDs
        self.isMinimized = isMinimized
        self.isFullscreen = isFullscreen
        self.isOfHiddenApp = isOfHiddenApp
        self.isInactiveTab = isInactiveTab
        self.focusRank = focusRank
        self.creationOrder = creationOrder
        self.tabSiblingIDs = tabSiblingIDs
    }

    init(_ record: TrackingEngine.WindowRecord) {
        self.init(
            id: record.windowID, processID: record.processID, bundleIdentifier: record.bundleIdentifier, appName: record.appName,
            title: record.title, frame: record.frame, spaceIDs: record.spaceIDs, isMinimized: record.isMinimized,
            isFullscreen: record.isFullscreen, isOfHiddenApp: record.isOfHiddenApp, isInactiveTab: record.isInactiveTab,
            focusRank: record.focusRank, creationOrder: record.creationOrder, tabSiblingIDs: record.tabSiblingIDs)
        offeredCommands = Set(Command.allCases.filter { record.offeredCommands.contains($0.engineCommand) })
        dockBadge = record.dockBadge
    }
}

extension DesktopWindow.Command {
    var engineCommand: TrackingEngine.WindowCommand {
        switch self {
        case .close: .close
        case .toggleMinimized: .toggleMinimized
        case .toggleFullScreen: .toggleFullScreen
        }
    }
}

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

public enum DesktopChange: Sendable, Equatable {
    /// Windows appeared, went, moved, changed Space or changed state.
    case windows
    /// The focused window or the frontmost app changed.
    case focus
    /// A new picture of this window is there to be read with `Desktop.picture(of:)`.
    case picture(CGWindowID)
    /// The picture last asked for with `Desktop.capturePictures` will not come. macOS does not list the window as one
    /// that can be captured, or the capture failed.
    case noPicture(CGWindowID)
    /// The pointer went onto an icon of the Dock, or off one. Only announced while `Desktop.watchesDockHover` is set.
    case dockHover
}

/// The icon of a running app in the Dock, with the pointer on it.
public struct DesktopDockHover: Sendable, Equatable {
    public let processID: pid_t
    public let bundleIdentifier: String?
    /// Origin at the top left of the main display, as a window's frame.
    public let iconFrame: CGRect
    /// The Dock's whole row of icons, in the same coordinates.
    public let listFrame: CGRect

    public init(processID: pid_t, bundleIdentifier: String?, iconFrame: CGRect, listFrame: CGRect) {
        self.processID = processID
        self.bundleIdentifier = bundleIdentifier
        self.iconFrame = iconFrame
        self.listFrame = listFrame
    }
}

/// What the app knows about the windows and Spaces on screen. The one place a feature asks.
@MainActor
public enum Desktop {
    /// Names one `observe` call, to end it with `stopObserving`.
    public struct Observation: Sendable, Hashable {
        fileprivate let number: Int
    }

    private static var observers = [Observation: @MainActor (DesktopChange) -> Void]()
    private static var observationCount = 0

    /// Starts tracking windows and Spaces. Call once Accessibility is granted.
    /// False when macOS lacks a private call the tracking needs: then nothing is tracked.
    @discardableResult
    public static func start() -> Bool {
        TrackingEngine.onChange = { change in
            let change: DesktopChange = switch change {
            case .windows: .windows
            case .focus: .focus
            case .picture(let id): .picture(id)
            case .noPicture(let id): .noPicture(id)
            case .dockHover: .dockHover
            }
            for observer in observers.values { observer(change) }
        }
        return TrackingEngine.start()
    }

    /// Calls `handler` on the main thread after every change, many times a second while windows move. It says
    /// what kind of thing changed, not what: read `windows` or `spaces` for that.
    public static func observe(_ handler: @escaping @MainActor (DesktopChange) -> Void) -> Observation {
        observationCount += 1
        let observation = Observation(number: observationCount)
        observers[observation] = handler
        return observation
    }

    public static func stopObserving(_ observation: Observation) {
        observers[observation] = nil
    }

    /// The window the user was in last that a feature can act on now. Never one of this app's own.
    public static func lastFocusedWindow() -> DesktopWindow? {
        LastFocusedWindowResolver.window(
            among: windows, visibleSpaces: spaces.visible, ownProcess: ProcessInfo.processInfo.processIdentifier)
    }

    /// Tells the tracking that this app has just posted a Space switch. Does nothing before `start`.
    public static func spaceSwitchPosted() { TrackingEngine.spaceSwitchPosted() }

    /// Call when a list of windows is about to be shown to the user, then read `windows`.
    /// False while Mission Control or App Exposé is up: they show the windows themselves, and a list over them
    /// would be picked from blind. One round trip to the window server, and a second during a Space change.
    public static func prepareToShow() -> Bool {
        let gesture = MissionControl.gesture()
        guard gesture != .missionControl, gesture != .appExpose else { return false }
        TrackingEngine.prepareToShow()
        return true
    }

    /// False only until the first app has been in front, just after login. It stays true when the front app quits
    /// and nothing takes its place, so that a list then starts on the window used last.
    public static var hasFrontmostApp: Bool { TrackingEngine.hasFrontmostApp }

    /// The bundle ID of the app in front. Nil when no app is in front or it has none. Read it after a `.focus`
    /// change.
    public static var frontAppBundleID: String? { TrackingEngine.frontAppBundleID() }

    /// Whether an inventory of windows is still owed: the first has not landed, or an app has not yet answered for a
    /// window the latest one found. Can turn true again after a later inventory, such as one `rescan` asks for.
    public static var isDiscovering: Bool { TrackingEngine.isDiscovering }

    /// Asks for a full inventory now. At most one runs per second.
    public static func rescan() { TrackingEngine.rescan() }

    /// Asks for a full inventory once the main thread has nothing left to do, so that a panel coming up is drawn
    /// first. Core Animation sends the frame at the same point of the run loop, at order 2000000, so this goes in
    /// after it. See docs/research/main-thread.md "A frame is sent just before the run loop sleeps".
    public static func rescanOnceIdle() {
        let observer = CFRunLoopObserverCreateWithHandler(nil, CFRunLoopActivity.beforeWaiting.rawValue, false, CFIndex.max) { _, _ in
            MainActor.assumeIsolated { rescan() }
        }
        CFRunLoopAddObserver(CFRunLoopGetMain(), observer, .commonModes)
    }

    public static var windows: [DesktopWindow] {
        TrackingEngine.windows().map(DesktopWindow.init)
    }

    /// One tracked window, without building the whole list.
    public static func window(_ id: CGWindowID) -> DesktopWindow? {
        TrackingEngine.window(id).map(DesktopWindow.init)
    }

    /// The displays, the main one first.
    public static var displays: [DesktopDisplay] { DesktopDisplay.all }

    /// The display whose menu bar is the lit one. One round trip to the window server when there is more than one
    /// display. Nil with a single display, when macOS lacks the call, or when it names no display that is listed.
    public static var displayWithActiveMenuBar: CGDirectDisplayID? { DesktopDisplay.withActiveMenuBar }

    /// Runs `body` off the main thread, with the reads and writes it may make on one tracked window. One block
    /// runs at a time per window, and a newer block replaces one that is still waiting, so of several requests
    /// made at once the first and the last run. A block runs once, whatever its calls come back with.
    /// False, with `body` never run, when the window is not tracked or its app has not yet answered for it.
    @discardableResult
    public static func act(on id: CGWindowID, _ body: @escaping @Sendable (WindowAccess) -> Void) -> Bool {
        TrackingEngine.act(on: id) { window in
            let access = WindowAccess(window)
            body(access)
            return access.contact
        }
    }

    /// Brings a tracked window forward and gives it the keyboard, going to its Space if it is on another.
    /// `onFronted` runs on the main thread once the window's app has been asked to come forward, and not at all
    /// for a window that could not be focused. False, with nothing done, when the window is not tracked.
    @discardableResult
    public static func focus(_ id: CGWindowID, onFronted: @escaping @MainActor () -> Void = {}) -> Bool {
        TrackingEngine.focus(id, onFronted: onFronted)
    }

    /// Whether windows may be captured: set it to whether the app holds Screen Recording. While false nothing is
    /// asked of ScreenCaptureKit. See docs/research/permissions.md
    /// "Asking ScreenCaptureKit without the permission shows the prompt, and the call can hang".
    public static var capturesPictures: Bool {
        get { TrackingEngine.capturesPictures }
        set { TrackingEngine.capturesPictures = newValue }
    }

    /// What the features that show pictures need. No capture is taken larger than its size, and none at all while
    /// that is zero. While a feature's panel is on screen, every change to a window captures it again. While none
    /// is, only a focus change, a new window and a settled Space switch do.
    public static var pictureDemand = PictureDemand() {
        didSet {
            guard pictureDemand != oldValue else { return }
            TrackingEngine.pictureMaxPixelSize = pictureDemand.maxPixelSize
            if pictureDemand.isUiOpen != oldValue.isUiOpen { TrackingEngine.isPictureUiOpen = pictureDemand.isUiOpen }
        }
    }

    /// The window as it looked when it was last captured. Nil until a capture has landed.
    public static func picture(of id: CGWindowID) -> DesktopPicture? {
        TrackingEngine.picture(of: id).flatMap(DesktopPicture.init)
    }

    /// Asks for a fresh picture of each of these windows, for something that is opening: in the order given,
    /// those in `prioritized` first. Each lands as a `.picture` change. Returns the windows a capture was sent
    /// for. That leaves out one being drawn back out of the Dock, and is none without Screen Recording or with the
    /// screen locked.
    @discardableResult
    public static func capturePictures(_ ids: [CGWindowID], prioritized: Set<CGWindowID>) -> Set<CGWindowID> {
        TrackingEngine.capturePictures(ids, prioritized: prioritized)
    }

    /// Call on the way out of the process, from any thread. It sends no further capture and waits, at most five
    /// seconds, for the ones macOS has not answered.
    /// See docs/research/permissions.md "A capture still out when the process dies makes macOS show a permission dialog".
    public nonisolated static func finishCaptures() { TrackingEngine.finishCaptures() }

    /// Reads the red badges off the Dock's icons again, off the main thread and at most once a second. A
    /// `.windows` change follows when one has changed. Call it while something shows badges.
    public static func refreshDockBadges() { TrackingEngine.refreshDockBadges() }

    /// Whether the Dock is asked to tell of the pointer coming onto and leaving its icons, as `.dockHover` changes.
    /// See docs/research/dock.md "The Dock tells an observer when the icon under the pointer changes".
    public static var watchesDockHover: Bool {
        get { TrackingEngine.watchesDockHover }
        set { TrackingEngine.watchesDockHover = newValue }
    }

    /// Asks the Dock, off the main thread, which icon the pointer is on. `completion` runs on the main thread,
    /// with nil when the pointer is on no icon of a running app, when the Dock did not answer, and while
    /// Mission Control, App Exposé or Show Desktop is up. Unlike in `prepareToShow`, Show Desktop counts here.
    public static func readDockHover(_ completion: @escaping @MainActor (DesktopDockHover?) -> Void) {
        TrackingEngine.readDockHover { hover in
            guard let hover, MissionControl.gesture() == .none else { return completion(nil) }
            completion(DesktopDockHover(
                processID: hover.processID, bundleIdentifier: hover.bundleIdentifier, iconFrame: hover.iconFrame,
                listFrame: hover.listFrame))
        }
    }

    /// Asks a tracked window's app to close it, to put it in the Dock or take it out, or to make it full screen or
    /// not. Nothing on this thread waits for the app. A window in full screen leaves it first and is closed or
    /// minimised a second later. The system beeps for a window that cannot take the command: one whose app has not
    /// answered for it yet, or a tab that is not showing, for the two toggles. `windows` changes when macOS says the
    /// window has. False, with nothing done, when the window is not tracked.
    @discardableResult
    public static func perform(_ command: DesktopWindow.Command, on id: CGWindowID) -> Bool {
        TrackingEngine.perform(command.engineCommand, on: id)
    }

    public static var spaces: DesktopSpaces {
        let spaces = TrackingEngine.spaces()
        return DesktopSpaces(current: spaces.current, visible: spaces.visible, all: spaces.all)
    }

    /// Each display's Spaces in order, with the one it shows, read from the window server now and not from what
    /// the tracking last heard. One round trip.
    public static func spaceRows() -> [DesktopSpaceRow] { DesktopSpaceRow.all() }

    /// Reads the current Space and the Space list again now, on this thread: one round trip. For a caller that
    /// has just changed Space itself and acts before the window server's announcement has come round.
    public static func rereadSpaces() { TrackingEngine.rereadSpaces() }

    /// The events `handleClickEvent` wants, from a listen-only tap at `.cgAnnotatedSessionEventTap`.
    public nonisolated static var clickEvents: CGEventMask { TrackingEngine.clickEvents }

    /// Takes one event of that tap, on the tap's thread. It names the window a click is about to activate.
    public nonisolated static func handleClickEvent(_ event: CGEvent) { TrackingEngine.handleClickEvent(event) }
}
