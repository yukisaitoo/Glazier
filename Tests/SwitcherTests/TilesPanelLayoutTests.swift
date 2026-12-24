@testable import Switcher
import XCTest

final class TilesPanelLayoutTests: XCTestCase {
    private struct Screen {
        let model: String
        let pixels: CGSize
        let millimetres: CGSize
        /// The share of the screen's width the switcher takes, used flat and stood on its side.
        let widths: (flat: Double, onItsSide: Double)
        /// The narrowest and the widest tile at 2, 3 and 4 rows, used flat.
        let tiles: [ClosedRange<CGFloat>]
    }

    /// One screen for each shape a panel can have, from a laptop to the largest TV.
    private let screens = [
        Screen(
            model: "14\" laptop", pixels: CGSize(width: 3024, height: 1964), millimetres: CGSize(width: 311, height: 221.1),
            widths: (0.90, 0.90), tiles: [0.20...0.30, 0.13...0.29, 0.10...0.22]),
        Screen(
            model: "21\" ultrawide", pixels: CGSize(width: 2560, height: 1080), millimetres: CGSize(width: 470, height: 290),
            widths: (0.90, 0.90), tiles: [0.13...0.28, 0.09...0.19, 0.09...0.14]),
        Screen(
            model: "34\" ultrawide", pixels: CGSize(width: 3440, height: 1440), millimetres: CGSize(width: 799.8, height: 334.8),
            widths: (0.75, 0.90), tiles: [0.16...0.30, 0.10...0.22, 0.09...0.17]),
        Screen(
            model: "43\" TV", pixels: CGSize(width: 3840, height: 2160), millimetres: CGSize(width: 956, height: 551),
            widths: (0.62, 0.90), tiles: [0.25...0.30, 0.17...0.30, 0.13...0.27]),
        Screen(
            model: "60\" TV", pixels: CGSize(width: 3840, height: 2160), millimetres: CGSize(width: 1320, height: 750),
            widths: (0.45, 0.80), tiles: [0.30...0.30, 0.23...0.30, 0.17...0.30])
    ]

    func testGoodValuesForThumbnailsWidthMinMax() {
        for screen in screens {
            let panelRatio = TilesPanelLayout.panelAspectRatio(
                screenWidth: screen.pixels.width, screenHeight: screen.pixels.height, widthOnScreen: screen.widths.flat)
            for (rows, expected) in zip([2, 3, 4] as [CGFloat], screen.tiles) {
                let (narrowest, widest) = TilesPanelLayout.goodValuesForThumbnailsWidthMinMax(panelRatio, rows)
                XCTAssertEqual(narrowest, expected.lowerBound, accuracy: 0.01, "\(screen.model) rows=\(rows)")
                XCTAssertEqual(widest, expected.upperBound, accuracy: 0.01, "\(screen.model) rows=\(rows)")
            }
        }
    }

    func testComfortableWidth() {
        for screen in screens {
            XCTAssertEqual(TilesPanelLayout.comfortableWidth(screen.millimetres.width), screen.widths.flat, accuracy: 0.01, screen.model)
            XCTAssertEqual(
                TilesPanelLayout.comfortableWidth(screen.millimetres.height), screen.widths.onItsSide, accuracy: 0.01, screen.model)
        }
    }

    /// Screens that don't report their physical dimensions (`physicalWidth == nil`) get the 0.9
    /// default, the same clamp Windows 11 uses. Without this, ultrawides would fall to 0.45 just
    /// because we lack the data, which is worse than picking a sane default.
    func testComfortableWidthFallsBackToDefaultWhenPhysicalWidthIsNil() {
        XCTAssertEqual(TilesPanelLayout.comfortableWidth(nil), 0.9)
    }

    /// Portrait-oriented usage (aspectRatio < 1) takes the second formula branch with different constants. The
    /// screens above only have landscape ratios (>= 1); this pins the portrait branch at the row counts a
    /// vertical screen gets.
    func testGoodValuesForThumbnailsWidthMinMaxPortrait() {
        for (rows, expected) in [(5, 0.26), (6, 0.217), (7, 0.186)] as [(CGFloat, CGFloat)] {
            let (narrowest, widest) = TilesPanelLayout.goodValuesForThumbnailsWidthMinMax(0.5, rows)
            XCTAssertEqual(narrowest, expected, accuracy: 0.001, "rows=\(rows)")
            XCTAssertEqual(widest, 0.30, accuracy: 0.001, "rows=\(rows)")
        }
        // 16 rows, more than the Size preference picks, exercises the lower clamp
        let (narrowest, widest) = TilesPanelLayout.goodValuesForThumbnailsWidthMinMax(0.5, 16)
        XCTAssertEqual(narrowest, 0.09, accuracy: 0.001)
        XCTAssertEqual(widest, 0.131, accuracy: 0.001)
    }

    /// A 16:9 TV over ~1.2m wide driven at a 16:10 resolution gets comfortableWidth 0.45 and a panel ratio below 1,
    /// so the portrait formula runs with landscape row counts and its min lands far above 0.30.
    func testGoodValuesForThumbnailsWidthMinMaxLargeTvAt16By10() {
        let panelRatio = TilesPanelLayout.panelAspectRatio(screenWidth: 2560, screenHeight: 1600, widthOnScreen: 0.45)
        for rows: CGFloat in [2, 3] {
            let (narrowest, widest) = TilesPanelLayout.goodValuesForThumbnailsWidthMinMax(panelRatio, rows)
            XCTAssertEqual(narrowest, 0.30, accuracy: 0.001)
            XCTAssertEqual(widest, 0.30, accuracy: 0.001)
        }
    }

    /// Every fixture screen, used either way round, at every row count the Size preference can pick.
    func testGoodValuesForThumbnailsWidthMinMaxNeverInverts() {
        for screen in screens {
            let (width, height) = (screen.pixels.width, screen.pixels.height)
            let flat = TilesPanelLayout.panelAspectRatio(screenWidth: width, screenHeight: height, widthOnScreen: screen.widths.flat)
            let onItsSide = TilesPanelLayout.panelAspectRatio(
                screenWidth: height, screenHeight: width, widthOnScreen: screen.widths.onItsSide)
            for (panelRatio, rowCounts) in [(flat, 2...4), (onItsSide, 5...7)] {
                for rows in rowCounts {
                    let (narrowest, widest) = TilesPanelLayout.goodValuesForThumbnailsWidthMinMax(panelRatio, CGFloat(rows))
                    XCTAssertGreaterThanOrEqual(narrowest, 0.09, screen.model)
                    XCTAssertLessThanOrEqual(narrowest, widest, "\(screen.model) rows=\(rows)")
                    XCTAssertLessThanOrEqual(widest, 0.30, screen.model)
                }
            }
        }
    }
}
