import AppKit
@testable import SpaceSwitching
import Testing
import TestSupport

@MainActor
@Suite struct SpaceNumberViewTests {
    private func render(_ number: String) throws -> NSBitmapImageRep {
        let view = SpaceNumberView()
        view.number = number
        return try #require(OffscreenRenderer.render(view, size: view.frame.size))
    }

    @Test func drawsTheNumber() throws {
        let blank = try #require(try render("").representation(using: .png, properties: [:]))
        let two = try #require(try render("2").representation(using: .png, properties: [:]))
        #expect(blank != two)
    }
}
