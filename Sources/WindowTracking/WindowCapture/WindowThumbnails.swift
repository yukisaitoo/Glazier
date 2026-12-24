import Cocoa

/// Off-main-thread screenshot capture for window thumbnails.
enum WindowThumbnails {
    /// Whether the app holds Screen Recording. Nothing asks ScreenCaptureKit for anything while this is false:
    /// asking without the grant shows the system's prompt. Main-thread only.
    static var isPermitted = false
    /// Whether a UI that shows pictures is up. Written on main. Also read off main by the capture guards on
    /// the concurrent screenshotsQueue, a benign Bool read.
    static var isUiOpen = false
    /// The largest picture any tile shows, in pixels. A capture is never taken larger. Zero until the UI that
    /// shows pictures has said, and until then nothing is captured. Locked: it is set on main and read where
    /// a capture is configured, on the screenshotsQueue.
    static let maxPixelSize = Locked<CGSize>(.zero)

    /// ≤1 thumbnail capture per window per 200ms.
    static let screenshotThrottler = ThrottlerWithKey(delayInMs: 200)
    static func screenshotThrottleKey(_ wid: CGWindowID) -> String { "capture-wid-\(wid)" }

    /// Locked: noted and taken by blocks on the concurrent screenshotsQueue.
    static let owedCaptures = Locked(OwedCaptures())

    /// The window left the model: drop its throttle slot, which also cancels a pending capture of it, and what else is
    /// kept of it here.
    static func forgetWindow(_ wid: CGWindowID) {
        owedCaptures.withLock { $0.forget(wid) }
        restoreHolds.forget(wid)
        screenshotThrottler.removeEntry(withKey: screenshotThrottleKey(wid))
        partialFrameRetries[wid] = nil
    }

    /// How many pixels a capture of a window that size should come back with. Shared by the capture request
    /// (which configures ScreenCaptureKit with it) and by `acceptCapture` below, so what we ask for and what
    /// we expect back can't drift apart.
    static func capturePixelSize(_ size: CGSize, _ scaleFactor: CGFloat) -> CGSize? {
        capturePixelSize(size, scaleFactor, within: maxPixelSize.withLock { $0 })
    }

    static func capturePixelSize(_ size: CGSize, _ scaleFactor: CGFloat, within maxSize: CGSize) -> CGSize? {
        // window.size is the logical size and doesn't change with scaleFactor. We need to correct for this as we need to capture more or less pixels depending on DPI.
        let pixels = CGSize(width: size.width * scaleFactor, height: size.height * scaleFactor)
        guard pixels.width > 0, pixels.height > 0 else { return nil }
        // capture screenshots as small as needed for the thumbnails
        guard maxSize.width > 0, maxSize.height > 0 else { return nil }
        let scale = min(1.0, maxSize.width / pixels.width, maxSize.height / pixels.height)
        return CGSize(width: (pixels.width * scale).rounded(), height: (pixels.height * scale).rounded())
    }

    /// The backing scale of the screen the window is on; captures are configured in pixels. Main-thread only
    /// (`Screens.all` and `window.screenId` are plain mutable state owned by main).
    static func captureScaleFactor(_ window: Window) -> CGFloat {
        if let screenId = window.screenId, let screen = Screens.all[screenId] {
            return screen.backingScaleFactor
        }
        return (NSScreen.main ?? NSScreen.screens.first)?.backingScaleFactor ?? 2
    }

    private static var restoreHolds = RestoreHolds()
    /// How long the OS takes to draw a window back out of the Dock. Measured on macOS 26
    /// (`WindowEventReducerMinimizeSpecs.md`): the WindowServer's minimized tag clears ~644ms after the order-in
    /// that starts the animation. Rounded up, since capturing a beat late costs nothing and capturing a beat
    /// early costs the frame.
    private static let restoreAnimationDuration = 0.7
    /// Seconds to the second look, at a window the first one found minimized.
    private static let secondLookDelay = 0.25

    /// Hold this window's captures until its restore animation is over, then take one.
    /// A window being un-minimized is drawn scaled down for the whole animation, so a capture taken inside it
    /// is a mini window in a transparent frame — and the un-minimize is exactly what triggers a re-capture
    /// (the WindowServer geometry query that follows the order-in), so without this the switcher reliably
    /// replaces a correct thumbnail with that one. `refreshAsync` skips a window while it is in here, which
    /// covers the captures the un-minimize itself sets off AND anything else asking meanwhile (a show, a
    /// neighbouring event); the one capture below stands in for all of them.
    static func deferCaptureUntilRestoreEnds(_ window: Window) {
        guard let wid = window.cgWindowId else { return }
        captureIfRestored(window, wid, restoreHolds.begin(wid), after: restoreAnimationDuration, isLastLook: false)
    }

    /// The window server is asked, and not the model: a window put back into the Dock is minimized there within 35ms,
    /// and the model hears of it when the animation is over.
    private static func captureIfRestored(_ window: Window, _ wid: CGWindowID, _ hold: Int, after delay: TimeInterval,
                                          isLastLook: Bool) {
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak window] in
            guard restoreHolds.isCurrent(hold, wid) else { return }
            CgsCallScheduler.run {
                let isMinimized = WindowServerQuery.query([wid]).first.map(WsWindowState.isMinimized) ?? false
                DispatchQueue.main.async {
                    let outcome = restoreHolds.looked(hold, wid, isMinimized: isMinimized, isLastLook: isLastLook)
                    guard let window else { return }
                    switch outcome {
                    case .capture: refreshAsync([window], .refreshUiAfterExternalEvent)
                    case .lookAgain: captureIfRestored(window, wid, hold, after: secondLookDelay, isLastLook: true)
                    case .letGo, nil: break
                    }
                }
            }
        }
    }

    /// wid → how many partial frames in a row we refused. Cleared as soon as one is accepted, when a retry
    /// isn't sent, and when the window goes away.
    private static var partialFrameRetries = [CGWindowID: Int]()
    private static let maxPartialFrameRetries = 3
    /// long enough to outlast the rest of a restore animation (~0.6s over 3 retries), short enough that a
    /// thumbnail the user is looking at is only briefly stale
    private static let partialFrameRetryDelay = 0.25
    /// captures land a pixel or two off the size we asked for; only a materially smaller frame is partial
    private static let partialFrameRatio = 0.9

    /// The OS can hand us a frame drawn much smaller than the window it is of, because it was still animating
    /// when it drew: un-minimizing is the reported case, where the restore animation is still running when the
    /// capture it triggered is taken, and the tile turns into a mini window floating in transparent pixels.
    /// Compare what came back against what a capture of this window should measure now (`isPartial`).
    /// Main-thread only (it reads live `Window` state).
    private static func isPartialFrame(_ window: Window, _ contents: CALayerContents, _ area: CGRect?) -> Bool {
        guard let size = window.size, let actual = contents.size() else { return false }
        let partial = isPartial(actual, windowSize: size, area: area?.size, captureScaleFactor(window),
            within: maxPixelSize.withLock { $0 })
        if partial { Logger.debug { "\(window.debugId) partial frame \(actual) window \(size) area \(String(describing: area))" } }
        return partial
    }

    /// Whether a frame of `actual` pixels is smaller than a whole picture of the window. `windowSize` is the window's
    /// CURRENT size, not the one snapshotted when the request was queued, so a request made off a mid-animation frame
    /// is caught too. `area` is what the capture covered, which is larger than the window when a sheet hangs past it
    /// (`CaptureArea`), and then has another shape. It is worked out from the queued size, so it counts only where it
    /// is the larger.
    static func isPartial(_ actual: CGSize, windowSize: CGSize, area: CGSize?, _ scaleFactor: CGFloat, within maxSize: CGSize) -> Bool {
        let whole = CGSize(width: max(windowSize.width, area?.width ?? 0), height: max(windowSize.height, area?.height ?? 0))
        guard let expected = capturePixelSize(whole, scaleFactor, within: maxSize) else { return false }
        return actual.width < expected.width * partialFrameRatio || actual.height < expected.height * partialFrameRatio
    }

    /// Whether a freshly captured thumbnail is worth showing. A stale-but-correct thumbnail beats a partial
    /// frame, so that one is dropped and another capture asked for a beat later. Bounded by
    /// `maxPartialFrameRetries`, then the frame is taken as-is: "smaller than expected" is a heuristic, and a
    /// tile stuck forever on a stale thumbnail would be worse than one that is briefly off.
    static func acceptCapture(_ window: Window, _ contents: CALayerContents, _ area: CGRect?) -> Bool {
        guard let wid = window.cgWindowId else { return true }
        guard isPartialFrame(window, contents, area) else {
            partialFrameRetries[wid] = nil
            return true
        }
        let retries = partialFrameRetries[wid] ?? 0
        guard retries < maxPartialFrameRetries else {
            Logger.debug { "\(window.debugId) giving up on partial frames after \(retries) retries" }
            partialFrameRetries[wid] = nil
            return true
        }
        partialFrameRetries[wid] = retries + 1
        DispatchQueue.main.asyncAfter(deadline: .now() + partialFrameRetryDelay) { [weak window] in
            guard let window, !refreshAsync([window], .refreshUiAfterExternalEvent).isEmpty else {
                partialFrameRetries[wid] = nil
                return
            }
        }
        return false
    }

    /// Dispatch screenshot requests off the main-thread. Captures are thumbnail-scale, so idle
    /// RAM stays small and a show doesn't burst full-size captures at the system capture path.
    /// Returns the wids sent for capture. Each is answered later by `TrackingHooks.pictureArrived` or, when it is known
    /// that nothing will come, by `pictureFailed`.
    @discardableResult
    static func refreshAsync(_ windows: [Window], _ source: RefreshCausedBy, prioritizedIds: Set<CGWindowID>? = nil) -> Set<CGWindowID> {
        guard !windows.isEmpty && isPermitted && !ScreenLockEvents.isScreenLocked else { return [] }
        // Without a size limit a capture would come back at the window's full size.
        guard maxPixelSize.withLock({ $0.width > 0 && $0.height > 0 }) else { return [] }
        var eligibleWindows = [Window]()
        for window in windows {
            if !window.isWindowlessApp, let cgWindowId = window.cgWindowId, cgWindowId != CGWindowID(bitPattern: -1),
               // mid-restore-animation the OS draws the window scaled down; `deferCaptureUntilRestoreEnds`
               // takes the one capture that matters once it is over
               !restoreHolds.holds(cgWindowId) {
                eligibleWindows.append(window)
            }
        }
        guard !eligibleWindows.isEmpty else { return [] }
        WindowCaptureScreenshots.oneTimeScreenshots(eligibleWindows, source, prioritizedIds: prioritizedIds)
        return Set(eligibleWindows.compactMap { $0.cgWindowId })
    }
}
