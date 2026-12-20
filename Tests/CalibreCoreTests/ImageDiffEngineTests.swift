import CoreGraphics
import XCTest
@testable import CalibreCore

final class ImageDiffEngineTests: XCTestCase {
    private func makeScene(rectX: Int, rectY: Int, rectColor: RGBAColor, width: Int = 120, height: Int = 80) -> CGImage {
        var bytes = [UInt8](repeating: 0, count: width * height * 4)
        // Dark background.
        ImageUtilities.fillRect(
            inRGBA: &bytes,
            width: width,
            height: height,
            rect: PixelRect(x: 0, y: 0, width: Double(width), height: Double(height)),
            color: RGBAColor(red8: 16, green8: 18, blue8: 24)
        )
        // Crisp foreground block.
        ImageUtilities.fillRect(
            inRGBA: &bytes,
            width: width,
            height: height,
            rect: PixelRect(x: Double(rectX), y: Double(rectY), width: 32, height: 24),
            color: rectColor
        )
        return ImageUtilities.makeImage(fromRGBA: bytes, width: width, height: height)!
    }

    func testIdenticalImagesHavePerfectSimilarityAndNoRegions() {
        let img = makeScene(rectX: 30, rectY: 20, rectColor: .opticalCyan)
        let result = ImageDiffEngine.compare(imageA: img, imageB: img)
        XCTAssertNotNil(result)
        XCTAssertEqual(result!.structuralSimilarity, 1.0, accuracy: 0.0001)
        XCTAssertEqual(result!.changedPixelCount, 0)
        XCTAssertEqual(result!.changedPercentage, 0.0, accuracy: 0.0001)
        XCTAssertTrue(result!.regions.isEmpty)
        XCTAssertTrue(result!.dimensionsMatched)
        XCTAssertEqual(result!.bestOffset.dx, 0)
        XCTAssertEqual(result!.bestOffset.dy, 0)
    }

    func testDetectsExactTranslationShiftOffset() {
        let base = makeScene(rectX: 32, rectY: 24, rectColor: .opticalCyan)
        // Shift candidate 3px left and 2px up, so shifting B by (+3, +2) restores alignment.
        let shifted = makeScene(rectX: 29, rectY: 22, rectColor: .opticalCyan)

        let offset = ImageDiffEngine.estimateAlignmentOffset(imageA: base, imageB: shifted, maxRadius: 6)
        XCTAssertEqual(offset.dx, 3)
        XCTAssertEqual(offset.dy, 2)

        let alignedResult = ImageDiffEngine.compare(
            imageA: base,
            imageB: shifted,
            options: ImageDiffOptions(applyOffset: offset)
        )
        XCTAssertNotNil(alignedResult)
        XCTAssertGreaterThan(alignedResult!.structuralSimilarity, 0.99)
    }

    func testDetectsColorChangeRegionAndHeatmap() {
        let imgA = makeScene(rectX: 40, rectY: 24, rectColor: .opticalCyan)
        let imgB = makeScene(rectX: 40, rectY: 24, rectColor: .prismIndigo)

        let result = ImageDiffEngine.compare(imageA: imgA, imageB: imgB)
        XCTAssertNotNil(result)
        XCTAssertGreaterThan(result!.changedPixelCount, 0)
        XCTAssertLessThan(result!.structuralSimilarity, 1.0)
        XCTAssertEqual(result!.regions.count, 1)
        XCTAssertNotNil(result!.heatmap)
    }

    func testHandlesMismatchedDimensionsSafely() {
        let imgA = makeScene(rectX: 10, rectY: 10, rectColor: .opticalCyan, width: 100, height: 60)
        let imgB = makeScene(rectX: 10, rectY: 10, rectColor: .opticalCyan, width: 120, height: 80)

        let result = ImageDiffEngine.compare(imageA: imgA, imageB: imgB)
        XCTAssertNotNil(result)
        XCTAssertFalse(result!.dimensionsMatched)
        XCTAssertEqual(result!.width, 120)
        XCTAssertEqual(result!.height, 80)
    }

    func testSampleSynthesizerProducesDiffablePairAndRedactions() {
        guard let sample = CaptureSynthesizer.makeSamplePair() else {
            XCTFail("Expected synthetic sample pair")
            return
        }
        let diff = ImageDiffEngine.compare(imageA: sample.imageA, imageB: sample.imageB)
        XCTAssertNotNil(diff)
        XCTAssertGreaterThan(diff!.changedPixelCount, 0)
        XCTAssertFalse(diff!.regions.isEmpty)

        let findings = SecretRedactor.scan(
            lines: sample.sampleOCRLines,
            imageWidth: Double(sample.imageA.width),
            imageHeight: Double(sample.imageA.height)
        )
        XCTAssertGreaterThanOrEqual(findings.count, 2)

        for style in RedactionStyle.allCases {
            let masked = ImageUtilities.applyRedactions(to: sample.imageA, findings: findings, style: style)
            XCTAssertNotNil(masked)
        }
    }
}
