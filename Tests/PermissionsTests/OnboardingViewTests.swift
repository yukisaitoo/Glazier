import AppKit
@testable import Permissions
import SwiftUI
import Testing
import TestSupport

@MainActor
@Suite struct OnboardingViewTests {
    /// Fails on a Mac whose accent colour is Graphite, which is grey.
    @Test func theButtonSitsInTheRowOfTheLiveStep() throws {
        let first = try #require(try accentHeight(accessibility: .notGranted, screenRecording: .notGranted))
        let second = try #require(try accentHeight(accessibility: .granted, screenRecording: .notGranted))
        #expect(first < second)
    }

    /// How far down the window, in pixels, the accent colour sits. The default button is the only strongly coloured
    /// thing in the right half of the window: the app icon is on the left.
    private func accentHeight(accessibility: PermissionStatus, screenRecording: PermissionStatus) throws -> Int? {
        let view = OnboardingView(accessibility: accessibility, screenRecording: screenRecording)
        let bitmap = try #require(OffscreenRenderer.render(view, size: NSHostingView(rootView: view).fittingSize))
        let column = bitmap.pixelsWide * 3 / 4
        let rows = (0..<bitmap.pixelsHigh).filter { row in
            (bitmap.colorAt(x: column, y: row)?.usingColorSpace(.sRGB)?.saturationComponent ?? 0) > 0.5
        }
        return rows.isEmpty ? nil : rows.reduce(0, +) / rows.count
    }
}
