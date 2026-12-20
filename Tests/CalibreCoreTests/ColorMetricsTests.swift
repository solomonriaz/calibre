import XCTest
@testable import CalibreCore

final class ColorMetricsTests: XCTestCase {
    func testBlackWhiteContrastRatioIs21() {
        let ratio = ColorMetrics.contrastRatio(foreground: .black, background: .white)
        XCTAssertEqual(ratio, 21.0, accuracy: 0.001)

        let report = ColorMetrics.evaluateWCAG(foreground: .black, background: .white)
        XCTAssertTrue(report.normalTextAA)
        XCTAssertTrue(report.normalTextAAA)
        XCTAssertTrue(report.largeTextAA)
        XCTAssertTrue(report.largeTextAAA)
        XCTAssertTrue(report.uiComponentAA)
        XCTAssertEqual(report.level, .aaa)
    }

    func testIdenticalColorsHaveUnitContrastAndZeroDeltaE() {
        let cyan = RGBAColor.opticalCyan
        XCTAssertEqual(ColorMetrics.contrastRatio(foreground: cyan, background: cyan), 1.0, accuracy: 0.0001)
        XCTAssertEqual(ColorMetrics.deltaE76(cyan, cyan), 0.0, accuracy: 0.0001)

        let report = ColorMetrics.evaluateWCAG(foreground: cyan, background: cyan)
        XCTAssertFalse(report.normalTextAA)
        XCTAssertFalse(report.largeTextAA)
        XCTAssertEqual(report.level, .fail)
    }

    func testWCAGThresholdBoundaries() {
        let aaLarge = WCAGReport(ratio: 3.2)
        XCTAssertFalse(aaLarge.normalTextAA)
        XCTAssertTrue(aaLarge.largeTextAA)
        XCTAssertTrue(aaLarge.uiComponentAA)
        XCTAssertEqual(aaLarge.level, .aaLarge)

        let aa = WCAGReport(ratio: 5.0)
        XCTAssertTrue(aa.normalTextAA)
        XCTAssertFalse(aa.normalTextAAA)
        XCTAssertTrue(aa.largeTextAAA)
        XCTAssertEqual(aa.level, .aa)

        let aaa = WCAGReport(ratio: 7.5)
        XCTAssertTrue(aaa.normalTextAAA)
        XCTAssertEqual(aaa.level, .aaa)
    }

    func testHexParsingAndFormatting() {
        XCTAssertEqual(RGBAColor(hex: "#38BDF8"), .opticalCyan)
        XCTAssertEqual(RGBAColor(hex: "38bdf8"), .opticalCyan)
        XCTAssertEqual(RGBAColor(hex: "#FFF"), .white)
        XCTAssertNil(RGBAColor(hex: "not-a-color"))

        XCTAssertEqual(ColorMetrics.format(.opticalCyan, as: .hex), "#38BDF8")
        XCTAssertEqual(ColorMetrics.format(.opticalCyan, as: .hexAlpha), "#38BDF8FF")
        XCTAssertEqual(ColorMetrics.format(.opticalCyan, as: .rgb), "rgb(56, 189, 248)")
        XCTAssertTrue(ColorMetrics.format(.opticalCyan, as: .hsl).hasPrefix("hsl("))
        XCTAssertTrue(ColorMetrics.format(.opticalCyan, as: .oklch).hasPrefix("oklch("))
        XCTAssertTrue(ColorMetrics.format(.opticalCyan, as: .swiftUI).hasPrefix("Color(red:"))
        XCTAssertEqual(ColorMetrics.format(.opticalCyan, as: .cssVar, cssName: "Brand Primary"), "--calibre-brandprimary: #38BDF8;")
    }

    func testTailwindSpacingAndScaleConversions() {
        let report = ColorMetrics.spacingReport(pixels: 32, sourceScale: 2.0)
        XCTAssertEqual(report.pixels, 32.0, accuracy: 0.001)
        XCTAssertEqual(report.ptAt1x, 32.0, accuracy: 0.001)
        XCTAssertEqual(report.ptAt2x, 16.0, accuracy: 0.001)
        XCTAssertEqual(report.ptAt3x, 32.0 / 3.0, accuracy: 0.001)
        XCTAssertEqual(report.nearestTailwind.token, "4")
        XCTAssertEqual(report.nearestTailwind.rem, 1.0, accuracy: 0.001)
        XCTAssertEqual(report.nearestTailwind.deltaPixels, 0.0, accuracy: 0.001)
    }

    func testDeltaEBetweenDistinctColorsIsLarge() {
        let delta = ColorMetrics.deltaE76(.opticalCyan, .prismIndigo)
        XCTAssertGreaterThan(delta, 10.0)
        XCTAssertEqual(ColorMetrics.deltaEDescription(delta), "Different hue/tone")
    }
}
