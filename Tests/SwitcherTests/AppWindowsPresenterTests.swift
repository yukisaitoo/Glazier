import AppKit
import DesktopModel
@testable import Switcher
import Testing

/// The real presenter and panel on made-up windows, placed far outside every display so that nothing is seen.
@MainActor
@Suite struct AppWindowsPresenterTests {
    /// A made-up desktop with one app of one window and one of three.
    @MainActor
    private final class Made {
        let one: pid_t = 999_991, three: pid_t = 999_993
        var asked: [[CGWindowID]] = []
        var capturesPictures = true
        private(set) lazy var windows = SwitcherSample.windows(1, processIDs: [one])
            + SwitcherSample.windows(4, processIDs: [three]).filter { $0.id != 9_000 }

        var presenter: AppWindowsPresenter {
            var desktop = SwitcherDesktop(windows: { self.windows })
            desktop.capturePictures = { ids, _ in
                self.asked.append(ids)
                return self.capturesPictures ? Set(ids) : []
            }
            return AppWindowsPresenter(settings: SwitcherSettings(isEnabled: true), desktop: desktop)
        }
    }

    private let anchor = AppWindowsPanelAnchor.centered(screen: CGRect(x: -60_000, y: -60_000, width: 1600, height: 1000))

    @Test func movingToAnotherAppKeepsThePreviewUntilEveryPictureIsFresh() {
        let made = Made(), presenter = made.presenter
        presenter.show(made.one, anchor: anchor)
        presenter.pictureArrived(of: made.asked[0][0])
        let first = presenter.frame
        presenter.show(made.three, anchor: anchor)
        #expect(made.asked[1].count == 3)
        #expect(presenter.frame == first)
        made.asked[1].dropLast().forEach(presenter.pictureArrived)
        #expect(presenter.frame == first)
        presenter.pictureArrived(of: made.asked[1][2])
        #expect(presenter.frame.width > first.width)
        presenter.hide()
    }

    @Test func aPreviewStaysInvisibleUntilEveryPictureIsFresh() {
        let made = Made(), presenter = made.presenter
        presenter.show(made.three, anchor: anchor)
        made.asked[0].dropLast().forEach(presenter.pictureArrived)
        #expect(!presenter.isRevealed)
        presenter.pictureArrived(of: made.asked[0][2])
        #expect(presenter.isRevealed)
        presenter.hide()
        #expect(!presenter.isRevealed)
    }

    @Test func withNoPicturesToComeNothingIsWaitedFor() {
        let made = Made(), presenter = made.presenter
        made.capturesPictures = false
        presenter.show(made.three, anchor: anchor)
        #expect(presenter.isRevealed)
        presenter.hide()
    }

    @Test func aPictureThatNeverComesHoldsThePreviewForAMomentOnly() async throws {
        let made = Made(), presenter = made.presenter
        presenter.show(made.three, anchor: anchor)
        for _ in 0..<200 where !presenter.isRevealed { try await Task.sleep(for: .milliseconds(50)) }
        #expect(presenter.isRevealed)
        presenter.hide()
    }
}
