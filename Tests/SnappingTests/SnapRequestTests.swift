import CoreGraphics
import DesktopModel
@testable import Snapping
import Testing

struct SnapRequestTests {
    private let history = SnapHistory()

    private func display(_ frame: CGRect, visible: CGRect? = nil) -> DesktopDisplay {
        DesktopDisplay(id: 1, frame: frame, visibleFrame: visible ?? frame)
    }

    private func press(
        _ layout: SnapLayout, _ window: MadeUpWindow, on display: DesktopDisplay? = nil, app: String? = "com.example.App",
        assistive: Bool = false, cyclesSizes: Bool = true
    ) -> SnapOutcome {
        let request = SnapRequest(
            windowID: 7, layout: layout, displays: [display ?? self.display(rect(0, 0, 1680, 1050))], cyclesSizes: cyclesSizes,
            bundleIdentifier: app, assistiveTechnologyIsOn: assistive)
        return request.run(on: window, history: history).outcome
    }

    @Test func anOrdinarySnapIsSixRoundTripsAndTwoWrites() {
        let window = MadeUpWindow(rect(200, 150, 700, 500))
        #expect(press(.leftHalf, window) == .placed(rect(0, 0, 840, 1050)))
        #expect(window.calls == [
            .reading, .isResizable, .enhancedUserInterface, .position(.zero), .size(CGSize(width: 840, height: 1050)), .frame
        ])
        #expect(history.last(of: 7, nowAt: rect(0, 0, 840, 1050))?.count == 1)
    }

    @Test func theLayoutIsWorkedOutInTheVisibleFrameOfTheWindowsDisplay() {
        let window = MadeUpWindow(rect(200, 150, 700, 500))
        let withDock = display(rect(0, 0, 1440, 900), visible: rect(0, 25, 1440, 805))
        #expect(press(.bottomHalf, window, on: withDock) == .placed(rect(0, 428, 1440, 402)))
        #expect(press(.fill, window, on: withDock) == .placed(rect(0, 25, 1440, 805)))
    }

    @Test func aShortcutSnapsOnTheDisplayTheWindowIsOn() {
        let main = display(rect(0, 0, 1680, 1050))
        let second = DesktopDisplay(id: 2, frame: rect(1680, 0, 1920, 1080), visibleFrame: rect(1680, 25, 1920, 1055))
        let window = MadeUpWindow(rect(2000, 100, 500, 400))
        let request = SnapRequest(
            windowID: 7, layout: .leftHalf, displays: [main, second], cyclesSizes: true, bundleIdentifier: nil,
            assistiveTechnologyIsOn: false)
        #expect(request.run(on: window, history: history).outcome == .placed(rect(1680, 25, 960, 1055)))
    }

    @Test func aWindowDraggedToAnotherDisplaysEdgeIsSnappedOnThatDisplay() {
        let window = MadeUpWindow(rect(200, 150, 700, 500))
        let main = display(rect(0, 0, 1680, 1050))
        let second = DesktopDisplay(id: 2, frame: rect(1680, 0, 1920, 1080), visibleFrame: rect(1680, 0, 1920, 1080))
        let request = SnapRequest(
            windowID: 7, layout: .leftHalf, display: second, displays: [main, second], cyclesSizes: false, bundleIdentifier: nil,
            assistiveTechnologyIsOn: false)
        #expect(request.run(on: window, history: history).outcome == .placed(rect(1680, 0, 960, 1080)))
    }

    @Test func aSnapRemembersTheSizeTheWindowHadBefore() {
        let window = MadeUpWindow(rect(200, 150, 700, 500))
        #expect(press(.leftHalf, window) == .placed(rect(0, 0, 840, 1050)))
        #expect(press(.leftHalf, window) == .placed(rect(0, 0, 1120, 1050)))
        #expect(history.takeSizeBeforeSnap(of: 7, draggedFrom: rect(0, 0, 1120, 1050)) == CGSize(width: 700, height: 500))
    }

    @Test func aWindowAlreadyInItsLayoutIsNotWrittenToAndStillCounts() {
        let window = MadeUpWindow(rect(0, 0, 840, 1050))
        #expect(press(.leftHalf, window) == .alreadyThere)
        #expect(window.calls == [.reading])
        #expect(press(.leftHalf, window) == .placed(rect(0, 0, 1120, 1050)))
    }

    /// The window keeps a 16 to 9 shape.
    @Test func aWindowThatKeepsItsShapeCyclesOnBothSidesInTheMiddleOfTheHeight() {
        let screen = rect(-2400, -600, 2400, 1400)
        let window = MadeUpWindow(rect(-2000, -200, 800, 450))
        window.sizeRule = { size, _ in CGSize(width: size.width, height: size.width * 9 / 16) }
        let tops: [CGFloat] = [363, 250, 475, 363]
        for layout in [SnapLayout.leftHalf, .rightHalf] {
            for (width, top) in zip([CGFloat(1200), 1600, 800, 1200], tops) {
                let x = layout == .leftHalf ? screen.minX : screen.maxX - width
                #expect(press(layout, window, on: display(screen)) == .placed(rect(x, screen.minY + top, width, width * 9 / 16)))
            }
        }
    }

    /// Where a window ends after each of four presses.
    private func fourPresses(_ layout: SnapLayout) -> [CGRect] {
        let window = MadeUpWindow(rect(200, 150, 700, 500))
        return (0..<4).map { _ in
            _ = press(layout, window)
            return window.current
        }
    }

    @Test func aRepeatedPressGoesHalfTwoThirdsOneThirdHalfAgainstItsOwnEdge() {
        let (left, right, top, bottom) = (fourPresses(.leftHalf), fourPresses(.rightHalf), fourPresses(.topHalf), fourPresses(.bottomHalf))
        #expect(left == [840, 1120, 560, 840].map { rect(0, 0, $0, 1050) })
        #expect(right == [840, 1120, 560, 840].map { rect(1680 - $0, 0, $0, 1050) })
        #expect(top == [525, 700, 350, 525].map { rect(0, 0, 1680, $0) })
        #expect(bottom == [525, 700, 350, 525].map { rect(0, 1050 - $0, 1680, $0) })
    }

    @Test func aRepeatedPressChangesNothingForAFilledScreenOrWithCyclingOff() {
        let filled = MadeUpWindow(rect(200, 150, 700, 500)), half = MadeUpWindow(rect(200, 150, 700, 500))
        #expect(press(.fill, filled) == .placed(rect(0, 0, 1680, 1050)))
        #expect(press(.fill, filled) == .alreadyThere)
        #expect(press(.leftHalf, half, cyclesSizes: false) == .placed(rect(0, 0, 840, 1050)))
        #expect(press(.leftHalf, half, cyclesSizes: false) == .alreadyThere)
    }

    @Test func aWindowWithASmallestWidthCyclesWithoutGettingStuck() {
        let window = MadeUpWindow(rect(200, 150, 700, 500))
        window.sizeRule = { size, _ in CGSize(width: max(size.width, 900), height: size.height) }
        let frames = (0..<5).map { _ in press(.rightHalf, window) }
        #expect(frames == [
            .placed(rect(780, 0, 900, 1050)), .placed(rect(560, 0, 1120, 1050)), .placed(rect(780, 0, 900, 1050)),
            .placed(rect(780, 0, 900, 1050)), .placed(rect(560, 0, 1120, 1050))
        ])
    }

    @Test func aWindowThatResizesInStepsAsATerminalDoesEndsAgainstItsEdge() {
        let window = MadeUpWindow(rect(200, 150, 702, 510))
        window.sizeRule = { size, _ in CGSize(width: (size.width / 9).rounded(.down) * 9, height: (size.height / 17).rounded(.down) * 17) }
        #expect(press(.leftHalf, window) == .placed(rect(0, 7, 837, 1037)))
        #expect(press(.leftHalf, window) == .placed(rect(0, 7, 1116, 1037)))
        #expect(press(.rightHalf, window) == .placed(rect(843, 7, 837, 1037)))
    }

    @Test func aWindowThatCannotBeResizedIsMovedToItsLayoutsEdge() {
        let window = MadeUpWindow(rect(100, 100, 800, 700))
        window.canResize = false
        #expect(press(.rightHalf, window, on: display(rect(0, 0, 1200, 900))) == .placed(rect(400, 100, 800, 700)))
        #expect(window.writes == [.position(CGPoint(x: 400, y: 100))])
    }

    @Test func aSystemDialogIsMovedAndNotResized() {
        let window = MadeUpWindow(rect(100, 100, 500, 400))
        window.subrole = "AXSystemDialog"
        #expect(press(.leftHalf, window) == .placed(rect(0, 325, 500, 400)))
        #expect(window.writes == [.position(CGPoint(x: 0, y: 325))])
    }

    @Test func aSheetIsNotSnapped() {
        let window = MadeUpWindow(rect(100, 100, 500, 400))
        window.role = "AXSheet"
        #expect(press(.leftHalf, window) == .notSnappable)
        #expect(window.calls == [.reading])
    }

    @Test func withNoDisplayNothingIsSnapped() {
        let window = MadeUpWindow(rect(100, 100, 500, 400))
        let request = SnapRequest(
            windowID: 7, layout: .fill, displays: [], cyclesSizes: true, bundleIdentifier: nil, assistiveTechnologyIsOn: false)
        #expect(request.run(on: window, history: history).outcome == .notSnappable)
    }

    @Test func anAppThatDoesNotAnswerIsNotSnappedAndNothingIsRemembered() {
        let silent = MadeUpWindow(rect(200, 150, 700, 500))
        silent.answersLeft = 0
        #expect(press(.leftHalf, silent) == .noAnswer)
        let stalling = MadeUpWindow(rect(200, 150, 700, 500))
        stalling.answersLeft = 4
        #expect(press(.leftHalf, stalling) == .noAnswer)
        #expect(history.last(of: 7, nowAt: stalling.current) == nil)
    }

    /// Remembered, the next press would ask for two thirds, just as much in vain.
    @Test func aWindowThatRefusesToMoveIsNotSnappedAndNothingIsRemembered() {
        let window = MadeUpWindow(rect(200, 150, 700, 500))
        (window.canMove, window.canResize) = (false, false)
        #expect(press(.leftHalf, window) == .refused)
        #expect(history.last(of: 7, nowAt: window.current) == nil)
    }

    /// It takes the size it is given, and that is the one it has.
    @Test func aWindowThatTakesTheWriteAndStaysAsItIsHasNotRefused() {
        let window = MadeUpWindow(rect(0, 0, 900, 1050))
        window.sizeRule = { size, _ in CGSize(width: max(size.width, 900), height: size.height) }
        #expect(press(.leftHalf, window) == .placed(rect(0, 0, 900, 1050)))
    }

    /// It cannot be resized and is at its edge already, so nothing is asked of it.
    @Test func aWindowOfFixedSizeAtItsEdgeHasNotRefused() {
        let window = MadeUpWindow(rect(400, 100, 800, 700))
        window.canResize = false
        #expect(press(.rightHalf, window, on: display(rect(0, 0, 1200, 900))) == .placed(rect(400, 100, 800, 700)))
        #expect(window.writes.isEmpty)
    }

    @Test func theEnhancedUserInterfaceFlagIsOffForTheWritesAndBackOnAfter() {
        let window = MadeUpWindow(rect(200, 150, 700, 500))
        window.flag = true
        #expect(press(.leftHalf, window, app: "com.apple.Safari") == .placed(rect(0, 0, 840, 1050)))
        #expect(window.writes == [
            .setEnhancedUserInterface(false), .position(.zero), .size(CGSize(width: 840, height: 1050)), .setEnhancedUserInterface(true)
        ])
    }

    @Test func inAChromiumBrowserTheFlagStaysOff() {
        let window = MadeUpWindow(rect(200, 150, 700, 500))
        window.flag = true
        #expect(press(.leftHalf, window, app: "com.google.Chrome") == .placed(rect(0, 0, 840, 1050)))
        #expect(window.flag == false)
        let withVoiceOver = MadeUpWindow(rect(200, 150, 700, 500))
        withVoiceOver.flag = true
        #expect(press(.leftHalf, withVoiceOver, app: "com.google.Chrome", assistive: true) == .placed(rect(0, 0, 840, 1050)))
        #expect(withVoiceOver.flag == true)
    }

    @Test func aFlagThatIsOffOrMissingIsNotWritten() {
        for flag in [false, nil] as [Bool?] {
            let window = MadeUpWindow(rect(200, 150, 700, 500))
            window.flag = flag
            #expect(press(.leftHalf, window) == .placed(rect(0, 0, 840, 1050)))
            #expect(!window.writes.contains { $0 == .setEnhancedUserInterface(false) || $0 == .setEnhancedUserInterface(true) })
        }
    }

    @Test func onlyASnapThatCouldNotBeDoneIsAFailure() {
        let all: [SnapOutcome] = [
            .placed(.zero), .alreadyThere, .notSnappable, .noAnswer, .refused, .missionControlIsUp, .noWindow, .fullScreen, .notTracked
        ]
        #expect(all.filter(\.isFailure) == [.notSnappable, .noAnswer, .refused, .noWindow, .notTracked])
    }

    private func report(_ window: MadeUpWindow, isDrag: Bool = false) -> SnapReport {
        let request = SnapRequest(
            windowID: 7, layout: .leftHalf, displays: [display(rect(0, 0, 1200, 900))], cyclesSizes: true,
            bundleIdentifier: "com.example.App", assistiveTechnologyIsOn: false, isDrag: isDrag)
        return request.run(on: window, history: history)
    }

    @Test func theReportHasWhereTheWindowWasAndWhereItWasToGo() {
        let window = MadeUpWindow(rect(100, 100, 800, 700))
        window.canResize = false
        let ended = report(window, isDrag: true)
        #expect(ended.isDrag && ended.isFixedSize && ended.windowID == 7 && ended.bundleIdentifier == "com.example.App")
        #expect(ended.before == rect(100, 100, 800, 700) && ended.target == rect(0, 0, 600, 900))
        #expect(ended.outcome == .placed(rect(0, 100, 800, 700)))
    }

    @Test func aReportOfAnAppThatStopsAnsweringKeepsWhatWasReadBefore() {
        let window = MadeUpWindow(rect(100, 100, 800, 700))
        window.answersLeft = 1
        let ended = report(window)
        #expect(ended.outcome == .noAnswer && ended.before == rect(100, 100, 800, 700) && ended.target == rect(0, 0, 600, 900))
        let silent = MadeUpWindow(rect(100, 100, 800, 700))
        silent.answersLeft = 0
        #expect(report(silent).outcome == .noAnswer && report(silent).before == nil)
    }
}
