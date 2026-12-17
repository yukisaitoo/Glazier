#if DEBUG
import AppKit
import ScreenCaptureKit

/// Moves and resizes another process's first window through Accessibility, then captures it by window ID,
/// and records whether any of that changed which app is in front or where the window sits in the stack.
/// Run through `scripts/probe-window-move.sh`. Findings: docs/research/live-testing.md.
@MainActor
enum WindowMoveProbe {
    struct Frame: Encodable, Equatable {
        let x, y, width, height: Double

        init(_ rect: CGRect) {
            (x, y, width, height) = (rect.origin.x, rect.origin.y, rect.width, rect.height)
        }
    }

    struct Capture: Encodable {
        var pixelWidth = 0
        var pixelHeight = 0
        var centreRed = 0.0
        var centreGreen = 0.0
        var centreBlue = 0.0
        var path = ""
    }

    struct Result: Encodable {
        var accessibility = false
        var screenRecording = false
        var frontmostBefore = ""
        var frontmostAfter = ""
        /// 0 is the frontmost normal window on screen. Nil when the window is not in the on-screen list.
        var stackIndexBefore: Int?
        var stackIndexAfter: Int?
        var onScreenNormalWindowCount = 0
        var frameBefore: Frame?
        var frameRequested: Frame?
        var frameAfterAccessibility: Frame?
        var frameAfterWindowServer: Frame?
        var capture: Capture?
        var errors: [String] = []
    }

    static func run(pid: pid_t, capturePath: String) async -> Result {
        var result = Result()
        result.accessibility = AXIsProcessTrusted()
        result.screenRecording = CGPreflightScreenCaptureAccess()
        result.frontmostBefore = frontmostName()
        (result.stackIndexBefore, result.onScreenNormalWindowCount) = stackIndex(of: pid)
        moveWindow(of: pid, into: &result)
        // NSWorkspace learns about a change of front app on a later run-loop turn.
        try? await Task.sleep(for: .milliseconds(500))
        result.frontmostAfter = frontmostName()
        result.stackIndexAfter = stackIndex(of: pid).index
        result.frameAfterWindowServer = windowServerFrame(of: pid)
        await capture(pid: pid, to: capturePath, into: &result)
        return result
    }

    private static func frontmostName() -> String {
        guard let app = NSWorkspace.shared.frontmostApplication else { return "none" }
        return "\(app.localizedName ?? "?") (\(app.processIdentifier))"
    }

    private static func normalOnScreenWindows() -> [[String: Any]] {
        let options: CGWindowListOption = [.optionOnScreenOnly, .excludeDesktopElements]
        let all = CGWindowListCopyWindowInfo(options, kCGNullWindowID) as? [[String: Any]] ?? []
        return all.filter { ($0[kCGWindowLayer as String] as? Int) == 0 }
    }

    private static func stackIndex(of pid: pid_t) -> (index: Int?, count: Int) {
        let windows = normalOnScreenWindows()
        return (windows.firstIndex { ($0[kCGWindowOwnerPID as String] as? Int32) == pid }, windows.count)
    }

    private static func windowServerFrame(of pid: pid_t) -> Frame? {
        guard let window = normalOnScreenWindows().first(where: { ($0[kCGWindowOwnerPID as String] as? Int32) == pid }),
              let bounds = window[kCGWindowBounds as String] as? NSDictionary,
              let rect = CGRect(dictionaryRepresentation: bounds) else { return nil }
        return Frame(rect)
    }

    private static func moveWindow(of pid: pid_t, into result: inout Result) {
        let app = AXUIElementCreateApplication(pid)
        var value: CFTypeRef?
        let status = AXUIElementCopyAttributeValue(app, kAXWindowsAttribute as CFString, &value)
        guard status == .success, let window = (value as? [AXUIElement])?.first else {
            result.errors.append("could not read the window list: AXError \(status.rawValue)")
            return
        }
        guard let before = frame(of: window) else {
            result.errors.append("could not read the window frame")
            return
        }
        let target = CGRect(x: before.origin.x + 60, y: before.origin.y + 40, width: before.width + 80, height: before.height + 50)
        result.frameBefore = Frame(before)
        result.frameRequested = Frame(target)
        // Size, position, size: docs/research/accessibility.md "Setting a frame takes size, then position, then size again".
        for step in [set(window, size: target.size), set(window, position: target.origin), set(window, size: target.size)]
        where step != .success {
            result.errors.append("a frame write failed: AXError \(step.rawValue)")
        }
        result.frameAfterAccessibility = frame(of: window).map(Frame.init)
    }

    private static func frame(of window: AXUIElement) -> CGRect? {
        var position = CGPoint.zero
        var size = CGSize.zero
        var positionValue: CFTypeRef?
        var sizeValue: CFTypeRef?
        guard AXUIElementCopyAttributeValue(window, kAXPositionAttribute as CFString, &positionValue) == .success,
              AXUIElementCopyAttributeValue(window, kAXSizeAttribute as CFString, &sizeValue) == .success,
              let positionValue, let sizeValue,
              CFGetTypeID(positionValue) == AXValueGetTypeID(), CFGetTypeID(sizeValue) == AXValueGetTypeID(),
              // swiftlint:disable:next force_cast
              AXValueGetValue(positionValue as! AXValue, .cgPoint, &position),
              // swiftlint:disable:next force_cast
              AXValueGetValue(sizeValue as! AXValue, .cgSize, &size) else { return nil }
        return CGRect(origin: position, size: size)
    }

    private static func set(_ window: AXUIElement, position: CGPoint) -> AXError {
        var position = position
        guard let value = AXValueCreate(.cgPoint, &position) else { return .failure }
        return AXUIElementSetAttributeValue(window, kAXPositionAttribute as CFString, value)
    }

    private static func set(_ window: AXUIElement, size: CGSize) -> AXError {
        var size = size
        guard let value = AXValueCreate(.cgSize, &size) else { return .failure }
        return AXUIElementSetAttributeValue(window, kAXSizeAttribute as CFString, value)
    }

    private static func capture(pid: pid_t, to path: String, into result: inout Result) async {
        do {
            let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: false)
            guard let window = content.windows.first(where: { $0.owningApplication?.processID == pid && $0.windowLayer == 0 }) else {
                result.errors.append("ScreenCaptureKit does not list a window for process \(pid)")
                return
            }
            let filter = SCContentFilter(desktopIndependentWindow: window)
            let configuration = SCStreamConfiguration()
            // Pixels per point differ by display: 2 on the built-in screen, 1 on the fixture's virtual display.
            configuration.width = Int(window.frame.width * CGFloat(filter.pointPixelScale))
            configuration.height = Int(window.frame.height * CGFloat(filter.pointPixelScale))
            configuration.showsCursor = false
            let image = try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: configuration)
            let bitmap = NSBitmapImageRep(cgImage: image)
            var capture = Capture(pixelWidth: image.width, pixelHeight: image.height, path: path)
            if let centre = bitmap.colorAt(x: image.width / 2, y: image.height / 2)?.usingColorSpace(.sRGB) {
                (capture.centreRed, capture.centreGreen, capture.centreBlue) =
                    (centre.redComponent, centre.greenComponent, centre.blueComponent)
            }
            try bitmap.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: path))
            result.capture = capture
        } catch {
            result.errors.append("capture failed: \(error)")
        }
    }
}
#endif
