import XCTest
@testable import CalibreCore

final class ReferenceStageModelTests: XCTestCase {
    func testSanitizesOutOfBoundsDefaults() {
        let item = ReferenceItem(
            title: "   ",
            imageFileName: "test.png",
            opacity: 5.0,
            zoom: 0.01,
            gridStep: 512
        )
        XCTAssertEqual(item.title, "Reference")
        XCTAssertEqual(item.opacity, 1.0, accuracy: 0.001)
        XCTAssertEqual(item.zoom, 0.25, accuracy: 0.001)
        XCTAssertEqual(item.gridStep, 128)
    }

    func testAtomicPersistenceRoundTrip() throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("calibre-store-test-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let store = ReferenceStore(baseDirectory: tempDir)
        XCTAssertTrue(store.load().isEmpty)

        let id = UUID()
        let img = ImageUtilities.createSolidImage(width: 24, height: 16, color: .opticalCyan)!
        _ = try store.saveImage(img, fileName: "\(id.uuidString).png")

        let item = ReferenceItem(
            id: id,
            title: "Header Spec",
            imageFileName: "\(id.uuidString).png",
            opacity: 0.72,
            isClickThrough: true,
            zoom: 1.5,
            blendMode: .difference,
            isGrayscale: true,
            showGrid: true,
            gridStep: 16,
            showCrosshair: true,
            tag: "Figma",
            pixelWidth: 24,
            pixelHeight: 16
        )
        try store.save([item])

        let loaded = store.load()
        XCTAssertEqual(loaded.count, 1)
        XCTAssertEqual(loaded[0].id, id)
        XCTAssertEqual(loaded[0].title, "Header Spec")
        XCTAssertEqual(loaded[0].opacity, 0.72, accuracy: 0.001)
        XCTAssertTrue(loaded[0].isClickThrough)
        XCTAssertEqual(loaded[0].blendMode, .difference)
        XCTAssertEqual(loaded[0].gridStep, 16)

        let reloadedImage = store.loadImage(fileName: item.imageFileName)
        XCTAssertNotNil(reloadedImage)
        XCTAssertEqual(reloadedImage?.width, 24)
        XCTAssertEqual(reloadedImage?.height, 16)

        // Ensure path traversal segments are stripped cleanly.
        let safeURL = store.imageURL(for: "../../etc/passwd")
        XCTAssertEqual(safeURL.deletingLastPathComponent().path, store.imagesDirectory.path)
        XCTAssertEqual(safeURL.lastPathComponent, "passwd")
    }
}
