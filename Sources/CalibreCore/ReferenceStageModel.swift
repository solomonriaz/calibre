import CoreGraphics
import Foundation

public enum LensBlendMode: String, CaseIterable, Identifiable, Codable, Sendable {
    case normal
    case difference
    case multiply
    case screen

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .normal: return "Normal"
        case .difference: return "Difference"
        case .multiply: return "Multiply"
        case .screen: return "Screen"
        }
    }
}

/// Persistent model describing a pinned floating reference lens.
public struct ReferenceItem: Identifiable, Codable, Sendable, Equatable {
    public let id: UUID
    public var title: String
    public var imageFileName: String
    public var opacity: Double
    public var isClickThrough: Bool
    public var zoom: Double
    public var blendMode: LensBlendMode
    public var isGrayscale: Bool
    public var showGrid: Bool
    public var gridStep: Int
    public var showCrosshair: Bool
    public var tag: String
    public var pixelWidth: Int
    public var pixelHeight: Int
    public var createdAt: Date

    public init(
        id: UUID = UUID(),
        title: String,
        imageFileName: String,
        opacity: Double = 0.85,
        isClickThrough: Bool = false,
        zoom: Double = 1.0,
        blendMode: LensBlendMode = .normal,
        isGrayscale: Bool = false,
        showGrid: Bool = false,
        gridStep: Int = 8,
        showCrosshair: Bool = false,
        tag: String = "Spec",
        pixelWidth: Int = 0,
        pixelHeight: Int = 0,
        createdAt: Date = Date()
    ) {
        self.id = id
        self.title = title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "Reference" : title
        self.imageFileName = imageFileName
        self.opacity = Self.clampOpacity(opacity)
        self.isClickThrough = isClickThrough
        self.zoom = Self.clampZoom(zoom)
        self.blendMode = blendMode
        self.isGrayscale = isGrayscale
        self.showGrid = showGrid
        self.gridStep = Self.clampGridStep(gridStep)
        self.showCrosshair = showCrosshair
        self.tag = tag
        self.pixelWidth = max(0, pixelWidth)
        self.pixelHeight = max(0, pixelHeight)
        self.createdAt = createdAt
    }

    public mutating func sanitize() {
        if title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            title = "Reference"
        }
        opacity = Self.clampOpacity(opacity)
        zoom = Self.clampZoom(zoom)
        gridStep = Self.clampGridStep(gridStep)
        pixelWidth = max(0, pixelWidth)
        pixelHeight = max(0, pixelHeight)
    }

    public static func clampOpacity(_ value: Double) -> Double {
        min(max(value, 0.10), 1.0)
    }

    public static func clampZoom(_ value: Double) -> Double {
        min(max(value, 0.25), 4.0)
    }

    public static func clampGridStep(_ value: Int) -> Int {
        min(max(value, 4), 128)
    }
}

/// Atomic local JSON + PNG persistence store for pinned reference items.
public final class ReferenceStore: @unchecked Sendable {
    public let baseDirectory: URL
    public let imagesDirectory: URL
    public let indexURL: URL
    private let lock = NSLock()
    private let fileManager = FileManager.default

    public init(baseDirectory: URL? = nil) {
        if let custom = baseDirectory {
            self.baseDirectory = custom
        } else {
            let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
                ?? URL(fileURLWithPath: NSTemporaryDirectory(), isDirectory: true)
            self.baseDirectory = appSupport.appendingPathComponent("Calibre", isDirectory: true)
        }
        self.imagesDirectory = self.baseDirectory.appendingPathComponent("References", isDirectory: true)
        self.indexURL = self.baseDirectory.appendingPathComponent("references.json", isDirectory: false)
    }

    public func ensureDirectories() throws {
        try fileManager.createDirectory(at: baseDirectory, withIntermediateDirectories: true)
        try fileManager.createDirectory(at: imagesDirectory, withIntermediateDirectories: true)
    }

    public func load() -> [ReferenceItem] {
        lock.lock()
        defer { lock.unlock() }

        guard fileManager.fileExists(atPath: indexURL.path),
              let data = try? Data(contentsOf: indexURL) else {
            return []
        }

        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        guard let decoded = try? decoder.decode([ReferenceItem].self, from: data) else {
            return []
        }
        return decoded.map { item in
            var copy = item
            copy.sanitize()
            return copy
        }
    }

    public func save(_ items: [ReferenceItem]) throws {
        lock.lock()
        defer { lock.unlock() }

        try ensureDirectories()
        let sanitized = items.map { item -> ReferenceItem in
            var copy = item
            copy.sanitize()
            return copy
        }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        let data = try encoder.encode(sanitized)
        try data.write(to: indexURL, options: [.atomic])
    }

    public func imageURL(for fileName: String) -> URL {
        // Strip any path components so callers cannot escape `imagesDirectory`.
        let safeName = URL(fileURLWithPath: fileName).lastPathComponent
        return imagesDirectory.appendingPathComponent(safeName, isDirectory: false)
    }

    public func saveImage(_ image: CGImage, fileName: String) throws -> URL {
        lock.lock()
        defer { lock.unlock() }

        try ensureDirectories()
        guard let data = ImageUtilities.pngData(from: image) else {
            throw ReferenceStoreError.pngEncodingFailed
        }
        let destination = imageURL(for: fileName)
        try data.write(to: destination, options: [.atomic])
        return destination
    }

    public func loadImage(fileName: String) -> CGImage? {
        lock.lock()
        defer { lock.unlock() }

        let url = imageURL(for: fileName)
        return ImageUtilities.loadImage(from: url)
    }

    public func deleteImage(fileName: String) {
        lock.lock()
        defer { lock.unlock() }

        let url = imageURL(for: fileName)
        if fileManager.fileExists(atPath: url.path) {
            try? fileManager.removeItem(at: url)
        }
    }
}

public enum ReferenceStoreError: Error, LocalizedError {
    case pngEncodingFailed

    public var errorDescription: String? {
        switch self {
        case .pngEncodingFailed:
            return "Could not encode reference image as PNG."
        }
    }
}
