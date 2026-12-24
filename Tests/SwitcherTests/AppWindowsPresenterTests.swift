import AppKit
import DesktopModel
@testable import Switcher
import Synchronization
import Testing

/// The real presenter and panel on made-up windows, placed far outside every display so that nothing is seen.
@MainActor
@Suite struct AppWindowsPresenterTests {
    /// A made-up desktop with one app of one window and one of three, and icons that are drawn when the test says.
    @MainActor
    private final class Made {
        let one: pid_t = 999_991, three: pid_t = 999_993
        var asked: [[CGWindowID]] = []
        var capturesPictures = true
        /// Closed until the test lets the icons through.
        let gate = DispatchSemaphore(value: 0)
        let drawn = Mutex<[pid_t]>([])
        /// Far beyond what a test waits, so that a preview that shows was let through by what landed.
        private let longestWait: DispatchTimeInterval
        lazy var windows = SwitcherSample.windows(1, processIDs: [one])
            + SwitcherSample.windows(4, processIDs: [three]).filter { $0.id != 9_000 }
        private(set) lazy var presenter: AppWindowsPresenter = {
            var desktop = SwitcherDesktop(windows: { self.windows })
            desktop.capturePictures = { ids, _ in
                self.asked.append(ids)
                return self.capturesPictures ? Set(ids) : []
            }
            let icons = AppIconCache { [gate, unowned self] processID, side in
                gate.wait()
                gate.signal()
                drawn.withLock { $0.append(processID) }
                return Self.icon(side)
            }
            return AppWindowsPresenter(
                settings: SwitcherSettings(isEnabled: true), desktop: desktop, icons: icons, longestWait: longestWait)
        }()

        init(longestWait: DispatchTimeInterval = .seconds(60)) {
            self.longestWait = longestWait
        }

        nonisolated private static func icon(_ side: Int) -> CGImage? {
            CGContext(
                data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue)?.makeImage()
        }

        func landPictures(_ ids: some Sequence<CGWindowID>) { ids.forEach(presenter.pictureArrived) }

        /// The icons come back on a later turn of the main actor, which other tests share.
        func waitUntil(_ isTrue: () -> Bool) async throws {
            for _ in 0..<200 where !isTrue() { try await Task.sleep(for: .milliseconds(50)) }
        }
    }

    private let anchor = AppWindowsPanelAnchor.centered(screen: CGRect(x: -60_000, y: -60_000, width: 1600, height: 1000))

    @Test func aPreviewStaysInvisibleUntilEveryPictureAndTheIconAreThere() async throws {
        let made = Made(), presenter = made.presenter
        presenter.show(made.three, anchor: anchor)
        made.landPictures(made.asked[0])
        #expect(!presenter.isRevealed)
        made.gate.signal()
        try await made.waitUntil { presenter.isRevealed }
        #expect(presenter.isRevealed)
        presenter.hide()
        #expect(!presenter.isRevealed)
    }

    @Test func aPictureThatWillNotComeIsNotWaitedFor() async throws {
        let made = Made(), presenter = made.presenter
        var missing: Int?
        presenter.onReveal = { missing = $0 }
        made.gate.signal()
        presenter.show(made.three, anchor: anchor)
        made.landPictures(made.asked[0].dropLast())
        presenter.pictureFailed(of: made.asked[0][2])
        try await made.waitUntil { presenter.isRevealed }
        #expect(missing == 0)
        presenter.hide()
    }

    @Test func movingToAnotherAppKeepsThePreviewUntilEverythingIsThere() async throws {
        let made = Made(), presenter = made.presenter
        made.gate.signal()
        presenter.show(made.one, anchor: anchor)
        made.landPictures(made.asked[0])
        try await made.waitUntil { presenter.isRevealed }
        let first = presenter.frame
        presenter.show(made.three, anchor: anchor)
        #expect(made.asked[1].count == 3)
        made.landPictures(made.asked[1].dropLast())
        #expect(presenter.frame == first)
        made.landPictures(made.asked[1].suffix(1))
        try await made.waitUntil { presenter.frame != first }
        #expect(presenter.frame.width > first.width)
        // Back to the first app. Its icon is held by now, so only its picture is waited for.
        let second = presenter.frame
        presenter.show(made.one, anchor: anchor)
        #expect(presenter.frame == second)
        made.landPictures(made.asked[2])
        #expect(presenter.frame == first)
        presenter.hide()
    }

    @Test func anIconIsDrawnOnceHoweverOftenThePointerComesBack() async throws {
        let made = Made(), presenter = made.presenter
        made.gate.signal()
        for processID in [made.one, made.three] {
            presenter.show(processID, anchor: anchor)
            made.landPictures(made.asked.last ?? [])
            try await made.waitUntil { made.drawn.withLock { $0.contains(processID) } && presenter.isRevealed }
        }
        presenter.hide()
        presenter.show(made.one, anchor: anchor)
        #expect(!presenter.isRevealed)
        made.landPictures(made.asked.last ?? [])
        // With the icon held there is nothing else to wait for.
        #expect(presenter.isRevealed)
        #expect(made.drawn.withLock { $0 } == [made.one, made.three])
        presenter.hide()
    }

    /// Room for one window and "+2 more". When that one closes, the two that are left fit.
    @Test func aWindowThatTakesAPlaceDuringTheWaitIsCapturedToo() async throws {
        let made = Made(), presenter = made.presenter
        made.gate.signal()
        presenter.show(made.three, anchor: .centered(screen: CGRect(x: -60_000, y: -60_000, width: 800, height: 300)))
        let first = made.asked[0]
        #expect(first.count == 1)
        made.windows.removeAll { first.contains($0.id) }
        made.landPictures(first)
        try await made.waitUntil { presenter.isRevealed }
        let left = made.windows.filter { $0.processID == made.three }.map(\.id)
        #expect(made.asked.count == 2 && Set(made.asked[1]) == Set(left) && left.count == 2)
        presenter.hide()
    }

    @Test func somethingThatNeverComesHoldsThePreviewForAMomentOnly() async throws {
        let made = Made(longestWait: AppWindowsPresenter.longestWait), presenter = made.presenter
        made.gate.signal()
        presenter.show(made.three, anchor: anchor)
        try await made.waitUntil { presenter.isRevealed }
        #expect(presenter.isRevealed)
        presenter.hide()
    }

    @Test func withNoPicturesToComeOnlyTheIconIsWaitedFor() async throws {
        let made = Made(), presenter = made.presenter
        made.capturesPictures = false
        presenter.show(made.three, anchor: anchor)
        #expect(!presenter.isRevealed)
        made.gate.signal()
        try await made.waitUntil { presenter.isRevealed }
        #expect(presenter.isRevealed)
        presenter.hide()
    }
}
