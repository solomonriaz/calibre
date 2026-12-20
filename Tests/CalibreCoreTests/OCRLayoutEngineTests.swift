import CoreGraphics
import XCTest
@testable import CalibreCore

final class OCRLayoutEngineTests: XCTestCase {
    func testSortsLinesInTopDownLeftRightReadingOrder() {
        let lines = [
            OCRLine(text: "Second Right", boundingBox: CGRect(x: 0.60, y: 0.40, width: 0.25, height: 0.05)),
            OCRLine(text: "First Left", boundingBox: CGRect(x: 0.10, y: 0.80, width: 0.25, height: 0.05)),
            OCRLine(text: "First Right", boundingBox: CGRect(x: 0.60, y: 0.80, width: 0.25, height: 0.05)),
            OCRLine(text: "Second Left", boundingBox: CGRect(x: 0.10, y: 0.40, width: 0.25, height: 0.05))
        ]

        let sorted = OCRLayoutEngine.sortReadingOrder(lines)
        XCTAssertEqual(sorted.map(\.text), ["First Left", "First Right", "Second Left", "Second Right"])
    }

    func testDetectsMarkdownTableAndTSV() {
        let lines = [
            OCRLine(text: "Metric", boundingBox: CGRect(x: 0.05, y: 0.80, width: 0.18, height: 0.04)),
            OCRLine(text: "Value", boundingBox: CGRect(x: 0.40, y: 0.80, width: 0.18, height: 0.04)),
            OCRLine(text: "Pass", boundingBox: CGRect(x: 0.72, y: 0.80, width: 0.14, height: 0.04)),
            OCRLine(text: "WCAG", boundingBox: CGRect(x: 0.05, y: 0.70, width: 0.18, height: 0.04)),
            OCRLine(text: "9.4:1", boundingBox: CGRect(x: 0.40, y: 0.70, width: 0.18, height: 0.04)),
            OCRLine(text: "AAA", boundingBox: CGRect(x: 0.72, y: 0.70, width: 0.14, height: 0.04))
        ]

        let mdDoc = OCRLayoutEngine.analyze(lines: lines, imageWidth: 800, imageHeight: 400, mode: .markdownTable)
        XCTAssertTrue(mdDoc.isTabular)
        XCTAssertEqual(mdDoc.detectedColumns, 3)
        XCTAssertTrue(mdDoc.formattedText.contains("| Metric | Value | Pass |"))
        XCTAssertTrue(mdDoc.formattedText.contains("| --- | --- | --- |"))
        XCTAssertTrue(mdDoc.formattedText.contains("| WCAG | 9.4:1 | AAA |"))

        let tsvDoc = OCRLayoutEngine.analyze(lines: lines, imageWidth: 800, imageHeight: 400, mode: .tsv)
        XCTAssertTrue(tsvDoc.formattedText.contains("Metric\tValue\tPass"))
    }

    func testPreservesMonospaceIndentation() {
        let lines = [
            OCRLine(text: "func demo() {", boundingBox: CGRect(x: 0.10, y: 0.80, width: 0.20, height: 0.04)),
            OCRLine(text: "let x = 1", boundingBox: CGRect(x: 0.16, y: 0.70, width: 0.16, height: 0.04)),
            OCRLine(text: "}", boundingBox: CGRect(x: 0.10, y: 0.60, width: 0.02, height: 0.04))
        ]

        let doc = OCRLayoutEngine.analyze(lines: lines, imageWidth: 800, imageHeight: 400, mode: .preserveIndent)
        let outputLines = doc.formattedText.split(separator: "\n").map(String.init)
        XCTAssertEqual(outputLines.count, 3)
        XCTAssertFalse(outputLines[0].hasPrefix(" "))
        XCTAssertTrue(outputLines[1].hasPrefix("  "))
    }

    func testIntegratesSecretRedactionInOutputTextAndFindings() {
        let prefix = "gh" + "p_"
        let token = prefix + "1a2B3c4D5e6F7g8H9i0J1k2L3m4N5o6P7q8R"
        let lines = [
            OCRLine(text: "TOKEN=\(token)", boundingBox: CGRect(x: 0.1, y: 0.5, width: 0.7, height: 0.05))
        ]
        let doc = OCRLayoutEngine.analyze(
            lines: lines,
            imageWidth: 1000,
            imageHeight: 500,
            mode: .readingOrder,
            redactOutputText: true
        )
        XCTAssertEqual(doc.findings.count, 1)
        XCTAssertEqual(doc.findings[0].category, .githubToken)
        XCTAssertTrue(doc.formattedText.contains("[REDACTED_GITHUB_TOKEN]"))
        XCTAssertFalse(doc.formattedText.contains(prefix + "1a2B"))
    }
}
