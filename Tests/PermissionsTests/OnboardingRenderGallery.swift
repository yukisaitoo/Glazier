import AppKit
import Foundation
import Permissions
import SwiftUI
import Testing
import TestSupport

/// Writes the offscreen renders of the onboarding window as PNGs for visual review. Run it through
/// `scripts/render.sh <dir>`. Without GLAZIER_RENDER_DIR it does nothing.
@MainActor
@Suite struct OnboardingRenderGallery {
    private static let onboardingStates: [String: [PermissionStatus]] = [
        "1-device-control": [.notGranted, .notGranted],
        "2-screen-recording": [.granted, .notGranted],
        "3-all-allowed": [.granted, .granted],
        "4-skipped": [.granted, .skipped]
    ]

    @Test(.enabled(if: ProcessInfo.processInfo.environment["GLAZIER_RENDER_DIR"] != nil))
    func writeOnboardingRenders() throws {
        let folder = URL(fileURLWithPath: try #require(ProcessInfo.processInfo.environment["GLAZIER_RENDER_DIR"]))
        for (name, statuses) in Self.onboardingStates {
            for (suffix, appearance) in [("light", NSAppearance.Name.aqua), ("dark", .darkAqua)] {
                let view = OnboardingView(accessibility: statuses[0], screenRecording: statuses[1])
                let size = NSHostingView(rootView: view).fittingSize
                let bitmap = try #require(OffscreenRenderer.render(view, size: size, appearance: appearance))
                try OffscreenRenderer.writePng(bitmap, to: folder.appendingPathComponent("onboarding-\(name)-\(suffix).png"))
            }
        }
    }
}
