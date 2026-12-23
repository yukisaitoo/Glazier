#if DEBUG
import AppKit
import DesktopModel
import ScreenCaptureKit
import SettingsUI
import Synchronization

/// Shows the real settings window in front, as the key window of the active app, and for a while writes down
/// everything that could change how its sidebar looks: whether the app is active and the window key, which of the
/// window manager's gestures is up, every change to the window's layers, and what the screen showed where the
/// sidebar is. Whoever runs it opens and closes Mission Control in that time. It is the only check that sees the
/// window's active look: a window shown at the back is drawn as a background window.
/// It takes focus, so the owner starts it. Run through `scripts/probe-settings-focus.sh`.
@MainActor
enum SettingsFocusProbe {
    struct Result: Encodable {
        var seconds = 0
        var isActiveAtStart = false
        var isKeyAtStart = false
        /// What made this process the active app: see `takeFocus`.
        var becameActiveBy = ""
        /// What changed and when, in order, as "<milliseconds since the first beep> ms: <what>".
        var timeline: [String] = []
        /// How many pictures of the screen were kept, as `screen-<milliseconds>.png`. One per frame the screen
        /// changed where the sidebar is.
        var screenFrames = 0
        var errors: [String] = []
    }

    private struct State: Equatable {
        var isActive = false
        var isKey = false
        var isMain = false
        var frontmost = ""
        var layers = ""
        var description: String { "active=\(isActive) key=\(isKey) main=\(isMain) frontmost=\(frontmost)" }
    }

    static func run(seconds: Int, folder: URL) async -> Result {
        var result = Result(seconds: seconds)
        // The window has focus for as long as this runs, so a watch that gets stuck must not keep it.
        Task.detached {
            try? await Task.sleep(for: .seconds(seconds + 15))
            exit(3)
        }
        let settings = SettingsWindow()
        PreviewState().show(in: settings.model)
        settings.show()
        guard let window = settings.window else { return result }
        // SwiftUI needs a moment to draw the page, and the window server to make the window key.
        try? await Task.sleep(for: .seconds(1))
        result.becameActiveBy = await takeFocus(for: window)
        (result.isActiveAtStart, result.isKeyAtStart) = (NSApp.isActive, window.isKeyWindow)
        let clock = CMClockGetHostTimeClock()
        let start = CMClockGetTime(clock)
        let frames = ScreenFrames(folder: folder, start: start)
        let stream = await startStream(over: sidebarRect(of: window), to: frames, errors: &result.errors)
        let deadline = ContinuousClock.now + .seconds(seconds)
        let gestures = Task.detached { await gestureChanges(since: start, until: deadline) }
        NSSound.beep()
        var state = State()
        var outlines = 0
        while ContinuousClock.now < deadline {
            let now = sample(window)
            let milliseconds = Int(CMTimeSubtract(CMClockGetTime(clock), start).seconds * 1000)
            if (now.isActive, now.isKey, now.isMain, now.frontmost) != (state.isActive, state.isKey, state.isMain, state.frontmost) {
                result.timeline.append(String(format: "%05d ms: %@", milliseconds, now.description))
            }
            // An animation that never settles would fill the disk, so the outlines kept are capped.
            if now.layers != state.layers, outlines < 200 {
                outlines += 1
                let name = String(format: "layers-%05d.txt", milliseconds)
                do { try now.layers.write(to: folder.appendingPathComponent(name), atomically: true, encoding: .utf8) } catch {
                    result.errors.append("\(error)")
                }
                result.timeline.append(String(format: "%05d ms: layers changed, %@", milliseconds, name))
            }
            state = now
            try? await Task.sleep(for: .milliseconds(4))
        }
        try? await stream?.stopCapture()
        result.timeline = (result.timeline + (await gestures.value)).sorted()
        (result.screenFrames, result.errors) = (frames.count, result.errors + frames.errors)
        NSSound.beep()
        return result
    }

    /// Makes this process the active app with `window` as its key window, and says what it took.
    /// A process nobody clicked on is not made active for the asking: `NSApp.activate()` leaves the front app in front.
    /// Opening the bundle again through Launch Services does it.
    /// See docs/research/live-testing.md "A probe becomes the active app by opening its own bundle again".
    private static func takeFocus(for window: NSWindow) async -> String {
        if NSApp.isActive { return "showing the window" }
        for (policy, way) in [(NSApplication.ActivationPolicy.accessory, "opening the bundle again"), (.regular, "that and a Dock icon")] {
            NSApp.setActivationPolicy(policy)
            let reopen = Process()
            reopen.executableURL = URL(fileURLWithPath: "/usr/bin/open")
            reopen.arguments = [Bundle.main.bundlePath]
            try? reopen.run()
            try? await Task.sleep(for: .milliseconds(800))
            window.makeKeyAndOrderFront(nil)
            try? await Task.sleep(for: .milliseconds(300))
            if NSApp.isActive { return way }
        }
        return "nothing"
    }

    private static func sample(_ window: NSWindow) -> State {
        let frontmost = NSWorkspace.shared.frontmostApplication?.bundleIdentifier ?? "none"
        return State(
            isActive: NSApp.isActive, isKey: window.isKeyWindow, isMain: window.isMainWindow, frontmost: frontmost,
            layers: LayerOutline.text(of: window, detailed: true))
    }

    /// The sidebar's place on screen with a little of the page beside it, in AppKit's screen coordinates.
    private static func sidebarRect(of window: NSWindow) -> CGRect {
        CGRect(x: window.frame.minX, y: window.frame.minY, width: 260, height: window.frame.height)
    }

    /// Each change of the window manager's gesture until the deadline. Off the main thread: every look is a round
    /// trip to the window server, and the main thread is what draws the window being watched.
    private static func gestureChanges(since start: CMTime, until deadline: ContinuousClock.Instant) async -> [String] {
        var changes: [String] = []
        var last = MissionControlOverlay.Gesture.none
        while ContinuousClock.now < deadline {
            let gesture = MissionControl.gesture()
            if gesture != last {
                last = gesture
                let milliseconds = Int(CMTimeSubtract(CMClockGetTime(CMClockGetHostTimeClock()), start).seconds * 1000)
                changes.append(String(format: "%05d ms: window manager gesture %@", milliseconds, "\(gesture)"))
            }
            try? await Task.sleep(for: .milliseconds(4))
        }
        return changes
    }

    private static func startStream(over rect: CGRect, to frames: ScreenFrames, errors: inout [String]) async -> SCStream? {
        do {
            // ScreenCaptureKit measures from the top left of the first screen, AppKit from its bottom left.
            guard let firstScreen = NSScreen.screens.first else { return nil }
            let flipped = CGRect(x: rect.minX, y: firstScreen.frame.maxY - rect.maxY, width: rect.width, height: rect.height)
            let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
            guard let display = content.displays.first(where: { $0.frame.contains(CGPoint(x: flipped.midX, y: flipped.midY)) }) else {
                errors.append("the settings window is on no display")
                return nil
            }
            let filter = SCContentFilter(display: display, excludingWindows: [])
            let configuration = SCStreamConfiguration()
            configuration.sourceRect = flipped.offsetBy(dx: -display.frame.minX, dy: -display.frame.minY)
            configuration.width = Int(rect.width * CGFloat(filter.pointPixelScale))
            configuration.height = Int(rect.height * CGFloat(filter.pointPixelScale))
            configuration.minimumFrameInterval = CMTime(value: 1, timescale: 120)
            configuration.pixelFormat = kCVPixelFormatType_32BGRA
            configuration.showsCursor = false
            let stream = SCStream(filter: filter, configuration: configuration, delegate: nil)
            try stream.addStreamOutput(frames, type: .screen, sampleHandlerQueue: DispatchQueue(label: "settings-focus-frames"))
            try await stream.startCapture()
            return stream
        } catch {
            errors.append("\(error)")
            return nil
        }
    }
}

/// Writes each frame of a screen stream that shows something new to a PNG named for when the screen showed it.
private final class ScreenFrames: NSObject, SCStreamOutput {
    private let folder: URL
    private let start: CMTime
    private struct Kept {
        var count = 0
        var errors: [String] = []
        /// The pixels of the frame before, to tell a frame that shows nothing new.
        var last = Data()
    }

    private let kept = Mutex(Kept())

    var count: Int { kept.withLock { $0.count } }
    var errors: [String] { kept.withLock { $0.errors } }

    init(folder: URL, start: CMTime) {
        (self.folder, self.start) = (folder, start)
    }

    func stream(_ stream: SCStream, didOutputSampleBuffer sampleBuffer: CMSampleBuffer, of type: SCStreamOutputType) {
        // A frame whose status is not complete has no new picture: the screen did not change, or the stream is starting.
        let attachments = CMSampleBufferGetSampleAttachmentsArray(sampleBuffer, createIfNecessary: false) as? [[SCStreamFrameInfo: Any]]
        guard let status = attachments?.first?[.status] as? Int, status == SCFrameStatus.complete.rawValue,
            let pixels = sampleBuffer.imageBuffer
        else { return }
        let milliseconds = Int(CMTimeSubtract(sampleBuffer.presentationTimeStamp, start).seconds * 1000)
        CVPixelBufferLockBaseAddress(pixels, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(pixels, .readOnly) }
        // The stream also hands over a frame when the screen changed outside the piece being watched.
        guard let base = CVPixelBufferGetBaseAddress(pixels) else { return }
        let bytes = Data(bytes: base, count: CVPixelBufferGetBytesPerRow(pixels) * CVPixelBufferGetHeight(pixels))
        let isNew = kept.withLock { kept in
            defer { kept.last = bytes }
            return kept.last != bytes
        }
        guard isNew else { return }
        let context = CGContext(
            data: base, width: CVPixelBufferGetWidth(pixels), height: CVPixelBufferGetHeight(pixels),
            bitsPerComponent: 8, bytesPerRow: CVPixelBufferGetBytesPerRow(pixels), space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)
        guard let image = context?.makeImage() else { return }
        guard let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]) else { return }
        do {
            try png.write(to: folder.appendingPathComponent(String(format: "screen-%05d.png", milliseconds)))
            kept.withLock { $0.count += 1 }
        } catch {
            kept.withLock { $0.errors.append("\(error)") }
        }
    }
}
#endif
