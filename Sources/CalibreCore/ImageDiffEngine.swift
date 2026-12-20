import CoreGraphics
import Foundation

public struct DiffRegion: Identifiable, Codable, Sendable, Equatable {
    public let id: UUID
    public let rect: PixelRect
    public let changedPixels: Int
    public let meanDelta: Double

    public init(id: UUID = UUID(), rect: PixelRect, changedPixels: Int, meanDelta: Double) {
        self.id = id
        self.rect = rect
        self.changedPixels = changedPixels
        self.meanDelta = meanDelta
    }
}

public struct AlignmentOffset: Codable, Sendable, Equatable {
    public let dx: Int
    public let dy: Int
    public let meanAbsoluteError: Double

    public static let zero = AlignmentOffset(dx: 0, dy: 0, meanAbsoluteError: 0.0)

    public init(dx: Int, dy: Int, meanAbsoluteError: Double) {
        self.dx = dx
        self.dy = dy
        self.meanAbsoluteError = meanAbsoluteError
    }
}

public struct ImageDiffOptions: Sendable {
    public var pixelThreshold: Int
    public var minRegionPixels: Int
    public var maxRegions: Int
    public var regionMergeGap: Double
    public var maxAlignmentRadius: Int
    public var applyOffset: AlignmentOffset
    public var generateHeatmap: Bool

    public init(
        pixelThreshold: Int = 10,
        minRegionPixels: Int = 12,
        maxRegions: Int = 24,
        regionMergeGap: Double = 6.0,
        maxAlignmentRadius: Int = 6,
        applyOffset: AlignmentOffset = .zero,
        generateHeatmap: Bool = true
    ) {
        self.pixelThreshold = max(0, min(pixelThreshold, 255))
        self.minRegionPixels = max(1, minRegionPixels)
        self.maxRegions = max(1, maxRegions)
        self.regionMergeGap = max(0.0, regionMergeGap)
        self.maxAlignmentRadius = max(0, min(maxAlignmentRadius, 16))
        self.applyOffset = applyOffset
        self.generateHeatmap = generateHeatmap
    }
}

public struct ImageDiffResult: Sendable {
    public let width: Int
    public let height: Int
    public let totalPixels: Int
    public let changedPixelCount: Int
    public let changedPercentage: Double
    public let meanPixelDelta: Double
    /// Structural similarity index in `0.0...1.0` (`1.0` = identical).
    public let structuralSimilarity: Double
    public let bestOffset: AlignmentOffset
    public let regions: [DiffRegion]
    public let heatmap: CGImage?
    public let dimensionsMatched: Bool

    public init(
        width: Int,
        height: Int,
        totalPixels: Int,
        changedPixelCount: Int,
        changedPercentage: Double,
        meanPixelDelta: Double,
        structuralSimilarity: Double,
        bestOffset: AlignmentOffset,
        regions: [DiffRegion],
        heatmap: CGImage?,
        dimensionsMatched: Bool
    ) {
        self.width = width
        self.height = height
        self.totalPixels = totalPixels
        self.changedPixelCount = changedPixelCount
        self.changedPercentage = changedPercentage
        self.meanPixelDelta = meanPixelDelta
        self.structuralSimilarity = min(max(structuralSimilarity, 0.0), 1.0)
        self.bestOffset = bestOffset
        self.regions = regions
        self.heatmap = heatmap
        self.dimensionsMatched = dimensionsMatched
    }
}

/// Real RGBA byte-buffer visual diff engine computing exact per-pixel deltas,
/// block SSIM similarity, connected-component regions, coarse-to-fine dx/dy alignment,
/// and optical cyan/magenta diff heatmaps.
public enum ImageDiffEngine {
    public static func compare(
        imageA: CGImage,
        imageB: CGImage,
        options: ImageDiffOptions = ImageDiffOptions()
    ) -> ImageDiffResult? {
        guard let extractedA = ImageUtilities.rgbaBytes(from: imageA),
              let extractedB = ImageUtilities.rgbaBytes(from: imageB) else {
            return nil
        }

        let dimensionsMatched = extractedA.width == extractedB.width && extractedA.height == extractedB.height
        let width = max(extractedA.width, extractedB.width)
        let height = max(extractedA.height, extractedB.height)
        guard width > 0, height > 0 else { return nil }

        let canvasA = dimensionsMatched
            ? extractedA.bytes
            : padToCanvas(bytes: extractedA.bytes, srcWidth: extractedA.width, srcHeight: extractedA.height, dstWidth: width, dstHeight: height)
        let canvasB = dimensionsMatched
            ? extractedB.bytes
            : padToCanvas(bytes: extractedB.bytes, srcWidth: extractedB.width, srcHeight: extractedB.height, dstWidth: width, dstHeight: height)

        let totalPixels = width * height
        var lumaA = [Double](repeating: 0.0, count: totalPixels)
        var lumaB = [Double](repeating: 0.0, count: totalPixels)
        var changedMask = [UInt8](repeating: 0, count: totalPixels)
        var heatmapBytes = options.generateHeatmap ? [UInt8](repeating: 0, count: totalPixels * 4) : []

        let dx = options.applyOffset.dx
        let dy = options.applyOffset.dy
        var changedCount = 0
        var deltaSum = 0.0
        var perPixelDelta = [UInt8](repeating: 0, count: totalPixels)

        let hasAlignmentShift = dimensionsMatched && (dx != 0 || dy != 0)
        let overlapMinX = hasAlignmentShift ? max(0, dx) : 0
        let overlapMaxX = hasAlignmentShift ? min(width, width + dx) : width
        let overlapMinY = hasAlignmentShift ? max(0, dy) : 0
        let overlapMaxY = hasAlignmentShift ? min(height, height + dy) : height
        var evaluatedPixels = 0

        for y in 0..<height {
            let srcBY = y - dy
            for x in 0..<width {
                let pIndex = y * width + x
                let idxA = pIndex * 4
                let rA = Int(canvasA[idxA])
                let gA = Int(canvasA[idxA + 1])
                let bA = Int(canvasA[idxA + 2])
                let aA = Int(canvasA[idxA + 3])

                let srcBX = x - dx
                let inBoundsB = srcBX >= 0 && srcBX < width && srcBY >= 0 && srcBY < height
                let rB: Int
                let gB: Int
                let bB: Int
                let aB: Int
                if inBoundsB {
                    let idxB = (srcBY * width + srcBX) * 4
                    rB = Int(canvasB[idxB])
                    gB = Int(canvasB[idxB + 1])
                    bB = Int(canvasB[idxB + 2])
                    aB = Int(canvasB[idxB + 3])
                } else {
                    rB = 0
                    gB = 0
                    bB = 0
                    aB = 0
                }

                lumaA[pIndex] = 0.299 * Double(rA) + 0.587 * Double(gA) + 0.114 * Double(bA)
                lumaB[pIndex] = inBoundsB
                    ? (0.299 * Double(rB) + 0.587 * Double(gB) + 0.114 * Double(bB))
                    : lumaA[pIndex]

                let inOverlap = !hasAlignmentShift || inBoundsB
                let maxChannelDelta: Int
                let isChanged: Bool
                if inOverlap {
                    evaluatedPixels += 1
                    let dR = abs(rA - rB)
                    let dG = abs(gA - gB)
                    let dB = abs(bA - bB)
                    let dA = abs(aA - aB)
                    maxChannelDelta = max(max(dR, dG), max(dB, dA))
                    let meanChannelDelta = Double(dR + dG + dB + dA) * 0.25
                    deltaSum += meanChannelDelta
                    perPixelDelta[pIndex] = UInt8(min(255, maxChannelDelta))
                    isChanged = maxChannelDelta > options.pixelThreshold
                    if isChanged {
                        changedMask[pIndex] = 1
                        changedCount += 1
                    }
                } else {
                    maxChannelDelta = 0
                    isChanged = false
                }

                if options.generateHeatmap {
                    if isChanged {
                        let severity = min(1.0, Double(maxChannelDelta) / 140.0)
                        // Blend from optical cyan (subtle) to vivid magenta (major delta).
                        let outR = Int((56.0 + (244.0 - 56.0) * severity).rounded())
                        let outG = Int((189.0 + (63.0 - 189.0) * severity).rounded())
                        let outB = Int((248.0 + (165.0 - 248.0) * severity).rounded())
                        heatmapBytes[idxA] = UInt8(min(255, outR))
                        heatmapBytes[idxA + 1] = UInt8(min(255, outG))
                        heatmapBytes[idxA + 2] = UInt8(min(255, outB))
                        heatmapBytes[idxA + 3] = 255
                    } else {
                        // Darkened grayscale base so changed regions pop unmistakably.
                        let dim = UInt8(min(255.0, (lumaA[pIndex] * 0.28).rounded()))
                        heatmapBytes[idxA] = dim
                        heatmapBytes[idxA + 1] = dim
                        heatmapBytes[idxA + 2] = UInt8(min(255, Int(dim) + 4))
                        heatmapBytes[idxA + 3] = 255
                    }
                }
            }
        }

        let ssim = computeBlockSSIM(
            lumaA: lumaA,
            lumaB: lumaB,
            width: width,
            height: height,
            minX: overlapMinX,
            maxX: overlapMaxX,
            minY: overlapMinY,
            maxY: overlapMaxY
        )
        let bestOffset = options.maxAlignmentRadius > 0
            ? estimateAlignmentOffset(
                lumaA: lumaA,
                lumaB: lumaB,
                width: width,
                height: height,
                maxRadius: options.maxAlignmentRadius
            )
            : .zero

        let rawRegions = findConnectedRegions(
            mask: changedMask,
            deltas: perPixelDelta,
            width: width,
            height: height,
            minPixels: options.minRegionPixels
        )
        let mergedRegions = mergeNearbyRegions(
            rawRegions,
            gap: options.regionMergeGap,
            maxRegions: options.maxRegions
        )

        let heatmapImage = options.generateHeatmap
            ? ImageUtilities.makeImage(fromRGBA: heatmapBytes, width: width, height: height)
            : nil

        let denomPixels = max(0, evaluatedPixels)
        let percentage = denomPixels > 0 ? (Double(changedCount) / Double(denomPixels)) * 100.0 : 0.0
        let meanDelta = denomPixels > 0 ? deltaSum / Double(denomPixels) : 0.0

        return ImageDiffResult(
            width: width,
            height: height,
            totalPixels: totalPixels,
            changedPixelCount: changedCount,
            changedPercentage: percentage,
            meanPixelDelta: meanDelta,
            structuralSimilarity: ssim,
            bestOffset: bestOffset,
            regions: mergedRegions,
            heatmap: heatmapImage,
            dimensionsMatched: dimensionsMatched
        )
    }

    /// Estimates the integer `(dx, dy)` shift required to align `imageB` onto `imageA`.
    /// A result of `(dx: 2, dy: 0)` means shifting `imageB` by `(+2, 0)` minimizes error against `imageA`.
    public static func estimateAlignmentOffset(
        imageA: CGImage,
        imageB: CGImage,
        maxRadius: Int = 6
    ) -> AlignmentOffset {
        guard let extractedA = ImageUtilities.rgbaBytes(from: imageA),
              let extractedB = ImageUtilities.rgbaBytes(from: imageB) else {
            return .zero
        }
        let width = max(extractedA.width, extractedB.width)
        let height = max(extractedA.height, extractedB.height)
        let canvasA = extractedA.width == width && extractedA.height == height
            ? extractedA.bytes
            : padToCanvas(bytes: extractedA.bytes, srcWidth: extractedA.width, srcHeight: extractedA.height, dstWidth: width, dstHeight: height)
        let canvasB = extractedB.width == width && extractedB.height == height
            ? extractedB.bytes
            : padToCanvas(bytes: extractedB.bytes, srcWidth: extractedB.width, srcHeight: extractedB.height, dstWidth: width, dstHeight: height)

        let lumaA = extractLuma(fromRGBA: canvasA, count: width * height)
        let lumaB = extractLuma(fromRGBA: canvasB, count: width * height)
        return estimateAlignmentOffset(lumaA: lumaA, lumaB: lumaB, width: width, height: height, maxRadius: maxRadius)
    }

    /// Generates a side-by-side split wipe composite `CGImage` (`splitFraction` in `0...1`).
    public static func makeSplitWipe(
        imageA: CGImage,
        imageB: CGImage,
        splitFraction: Double,
        offset: AlignmentOffset = .zero
    ) -> CGImage? {
        guard let extractedA = ImageUtilities.rgbaBytes(from: imageA),
              let extractedB = ImageUtilities.rgbaBytes(from: imageB) else {
            return nil
        }
        let width = max(extractedA.width, extractedB.width)
        let height = max(extractedA.height, extractedB.height)
        let canvasA = extractedA.width == width && extractedA.height == height
            ? extractedA.bytes
            : padToCanvas(bytes: extractedA.bytes, srcWidth: extractedA.width, srcHeight: extractedA.height, dstWidth: width, dstHeight: height)
        let canvasB = extractedB.width == width && extractedB.height == height
            ? extractedB.bytes
            : padToCanvas(bytes: extractedB.bytes, srcWidth: extractedB.width, srcHeight: extractedB.height, dstWidth: width, dstHeight: height)

        let splitX = max(0, min(width, Int((Double(width) * min(max(splitFraction, 0.0), 1.0)).rounded())))
        var out = canvasA

        for y in 0..<height {
            let srcY = y - offset.dy
            for x in splitX..<width {
                let dstIdx = (y * width + x) * 4
                let srcX = x - offset.dx
                if srcX >= 0 && srcX < width && srcY >= 0 && srcY < height {
                    let srcIdx = (srcY * width + srcX) * 4
                    out[dstIdx] = canvasB[srcIdx]
                    out[dstIdx + 1] = canvasB[srcIdx + 1]
                    out[dstIdx + 2] = canvasB[srcIdx + 2]
                    out[dstIdx + 3] = canvasB[srcIdx + 3]
                } else {
                    out[dstIdx] = 0
                    out[dstIdx + 1] = 0
                    out[dstIdx + 2] = 0
                    out[dstIdx + 3] = 255
                }
            }
        }
        return ImageUtilities.makeImage(fromRGBA: out, width: width, height: height)
    }

    /// Generates an alpha-blended overlay composite of `imageB` over `imageA`.
    public static func makeOverlay(
        imageA: CGImage,
        imageB: CGImage,
        opacityB: Double,
        offset: AlignmentOffset = .zero
    ) -> CGImage? {
        guard let extractedA = ImageUtilities.rgbaBytes(from: imageA),
              let extractedB = ImageUtilities.rgbaBytes(from: imageB) else {
            return nil
        }
        let width = max(extractedA.width, extractedB.width)
        let height = max(extractedA.height, extractedB.height)
        let canvasA = extractedA.width == width && extractedA.height == height
            ? extractedA.bytes
            : padToCanvas(bytes: extractedA.bytes, srcWidth: extractedA.width, srcHeight: extractedA.height, dstWidth: width, dstHeight: height)
        let canvasB = extractedB.width == width && extractedB.height == height
            ? extractedB.bytes
            : padToCanvas(bytes: extractedB.bytes, srcWidth: extractedB.width, srcHeight: extractedB.height, dstWidth: width, dstHeight: height)

        let alpha = min(max(opacityB, 0.0), 1.0)
        let invAlpha = 1.0 - alpha
        var out = canvasA

        for y in 0..<height {
            let srcY = y - offset.dy
            for x in 0..<width {
                let dstIdx = (y * width + x) * 4
                let srcX = x - offset.dx
                if srcX >= 0 && srcX < width && srcY >= 0 && srcY < height {
                    let srcIdx = (srcY * width + srcX) * 4
                    out[dstIdx] = UInt8(min(255.0, (Double(canvasA[dstIdx]) * invAlpha + Double(canvasB[srcIdx]) * alpha).rounded()))
                    out[dstIdx + 1] = UInt8(min(255.0, (Double(canvasA[dstIdx + 1]) * invAlpha + Double(canvasB[srcIdx + 1]) * alpha).rounded()))
                    out[dstIdx + 2] = UInt8(min(255.0, (Double(canvasA[dstIdx + 2]) * invAlpha + Double(canvasB[srcIdx + 2]) * alpha).rounded()))
                    out[dstIdx + 3] = 255
                }
            }
        }
        return ImageUtilities.makeImage(fromRGBA: out, width: width, height: height)
    }

    // MARK: - Private helpers

    private static func padToCanvas(
        bytes: [UInt8],
        srcWidth: Int,
        srcHeight: Int,
        dstWidth: Int,
        dstHeight: Int
    ) -> [UInt8] {
        var canvas = [UInt8](repeating: 0, count: dstWidth * dstHeight * 4)
        for y in 0..<min(srcHeight, dstHeight) {
            let srcStart = y * srcWidth * 4
            let dstStart = y * dstWidth * 4
            let copyLen = min(srcWidth, dstWidth) * 4
            canvas.replaceSubrange(dstStart..<(dstStart + copyLen), with: bytes[srcStart..<(srcStart + copyLen)])
        }
        return canvas
    }

    private static func extractLuma(fromRGBA bytes: [UInt8], count: Int) -> [Double] {
        var luma = [Double](repeating: 0.0, count: count)
        for i in 0..<count {
            let base = i * 4
            luma[i] = 0.299 * Double(bytes[base]) + 0.587 * Double(bytes[base + 1]) + 0.114 * Double(bytes[base + 2])
        }
        return luma
    }

    private static func computeBlockSSIM(
        lumaA: [Double],
        lumaB: [Double],
        width: Int,
        height: Int,
        minX: Int = 0,
        maxX: Int? = nil,
        minY: Int = 0,
        maxY: Int? = nil
    ) -> Double {
        let blockSize = 8
        let c1 = (0.01 * 255.0) * (0.01 * 255.0)
        let c2 = (0.03 * 255.0) * (0.03 * 255.0)
        let upperX = min(width, maxX ?? width)
        let upperY = min(height, maxY ?? height)
        let lowerX = max(0, minX)
        let lowerY = max(0, minY)

        var ssimSum = 0.0
        var blockCount = 0

        var by = lowerY
        while by < upperY {
            let yEnd = min(upperY, by + blockSize)
            var bx = lowerX
            while bx < upperX {
                let xEnd = min(upperX, bx + blockSize)
                var sumA = 0.0
                var sumB = 0.0
                var n = 0.0

                for y in by..<yEnd {
                    let row = y * width
                    for x in bx..<xEnd {
                        let idx = row + x
                        sumA += lumaA[idx]
                        sumB += lumaB[idx]
                        n += 1.0
                    }
                }

                let muA = sumA / n
                let muB = sumB / n

                var varA = 0.0
                var varB = 0.0
                var cov = 0.0
                for y in by..<yEnd {
                    let row = y * width
                    for x in bx..<xEnd {
                        let idx = row + x
                        let dA = lumaA[idx] - muA
                        let dB = lumaB[idx] - muB
                        varA += dA * dA
                        varB += dB * dB
                        cov += dA * dB
                    }
                }

                let denom = max(1.0, n - 1.0)
                varA /= denom
                varB /= denom
                cov /= denom

                let numerator = (2.0 * muA * muB + c1) * (2.0 * cov + c2)
                let denominator = (muA * muA + muB * muB + c1) * (varA + varB + c2)
                if denominator > 0.0 {
                    ssimSum += numerator / denominator
                    blockCount += 1
                }

                bx += blockSize
            }
            by += blockSize
        }

        return blockCount > 0 ? min(max(ssimSum / Double(blockCount), 0.0), 1.0) : 1.0
    }

    private static func estimateAlignmentOffset(
        lumaA: [Double],
        lumaB: [Double],
        width: Int,
        height: Int,
        maxRadius: Int
    ) -> AlignmentOffset {
        guard width > maxRadius * 2 + 4, height > maxRadius * 2 + 4 else {
            return .zero
        }

        // Sample on a uniform stride so large Retina captures stay instantaneous while preserving 1px accuracy.
        let strideStep: Int
        if width * height <= 256 * 256 {
            strideStep = 1
        } else {
            let maxDim = max(width, height)
            strideStep = max(2, maxDim / 180)
        }

        let startX = maxRadius
        let endX = width - maxRadius
        let startY = maxRadius
        let endY = height - maxRadius

        var bestDX = 0
        var bestDY = 0
        var bestScore = Double.greatestFiniteMagnitude

        // Prefer (0, 0) when tied.
        for dy in -maxRadius...maxRadius {
            for dx in -maxRadius...maxRadius {
                var error = 0.0
                var samples = 0
                var y = startY
                while y < endY {
                    let rowA = y * width
                    let rowB = (y - dy) * width
                    var x = startX
                    while x < endX {
                        error += abs(lumaA[rowA + x] - lumaB[rowB + (x - dx)])
                        samples += 1
                        x += strideStep
                    }
                    y += strideStep
                }
                let mae = samples > 0 ? error / Double(samples) : Double.greatestFiniteMagnitude
                let tieBreaker = (abs(dx) + abs(dy)) == 0 ? -0.0001 : 0.0
                if (mae + tieBreaker) < bestScore {
                    bestScore = mae + tieBreaker
                    bestDX = dx
                    bestDY = dy
                }
            }
        }

        return AlignmentOffset(dx: bestDX, dy: bestDY, meanAbsoluteError: max(0.0, bestScore))
    }

    /// Detects connected components of changed pixels via bucketed grid BFS for high speed and clean boxes.
    private static func findConnectedRegions(
        mask: [UInt8],
        deltas: [UInt8],
        width: Int,
        height: Int,
        minPixels: Int
    ) -> [DiffRegion] {
        let cellSize = (width * height > 1_000_000) ? 4 : 1
        let gridW = (width + cellSize - 1) / cellSize
        let gridH = (height + cellSize - 1) / cellSize

        var cellActive = [UInt8](repeating: 0, count: gridW * gridH)
        for y in 0..<height {
            let gy = y / cellSize
            let row = y * width
            for x in 0..<width {
                if mask[row + x] != 0 {
                    cellActive[gy * gridW + (x / cellSize)] = 1
                }
            }
        }

        var visited = [UInt8](repeating: 0, count: gridW * gridH)
        var regions: [DiffRegion] = []
        var queueX: [Int] = []
        var queueY: [Int] = []

        let neighbors = [(-1, 0), (1, 0), (0, -1), (0, 1)]

        for gy in 0..<gridH {
            for gx in 0..<gridW {
                let startIdx = gy * gridW + gx
                guard cellActive[startIdx] != 0, visited[startIdx] == 0 else { continue }

                visited[startIdx] = 1
                queueX.removeAll(keepingCapacity: true)
                queueY.removeAll(keepingCapacity: true)
                queueX.append(gx)
                queueY.append(gy)
                var head = 0

                var minPX = width
                var maxPX = 0
                var minPY = height
                var maxPY = 0
                var count = 0
                var deltaAccum = 0.0

                while head < queueX.count {
                    let cx = queueX[head]
                    let cy = queueY[head]
                    head += 1

                    let pxStart = cx * cellSize
                    let pxEnd = min(width, pxStart + cellSize)
                    let pyStart = cy * cellSize
                    let pyEnd = min(height, pyStart + cellSize)

                    for py in pyStart..<pyEnd {
                        let row = py * width
                        for px in pxStart..<pxEnd {
                            let idx = row + px
                            if mask[idx] != 0 {
                                minPX = min(minPX, px)
                                maxPX = max(maxPX, px)
                                minPY = min(minPY, py)
                                maxPY = max(maxPY, py)
                                count += 1
                                deltaAccum += Double(deltas[idx])
                            }
                        }
                    }

                    for (ox, oy) in neighbors {
                        let nx = cx + ox
                        let ny = cy + oy
                        guard nx >= 0 && nx < gridW && ny >= 0 && ny < gridH else { continue }
                        let nIdx = ny * gridW + nx
                        if cellActive[nIdx] != 0 && visited[nIdx] == 0 {
                            visited[nIdx] = 1
                            queueX.append(nx)
                            queueY.append(ny)
                        }
                    }
                }

                if count >= minPixels && maxPX >= minPX && maxPY >= minPY {
                    let rect = PixelRect(
                        x: Double(minPX),
                        y: Double(minPY),
                        width: Double(maxPX - minPX + 1),
                        height: Double(maxPY - minPY + 1)
                    )
                    regions.append(
                        DiffRegion(
                            rect: rect,
                            changedPixels: count,
                            meanDelta: deltaAccum / Double(count)
                        )
                    )
                }
            }
        }

        return regions
    }

    private static func mergeNearbyRegions(_ regions: [DiffRegion], gap: Double, maxRegions: Int) -> [DiffRegion] {
        var current = regions
        var mergedAny = true

        while mergedAny {
            mergedAny = false
            var next: [DiffRegion] = []
            for region in current {
                if let idx = next.firstIndex(where: { $0.rect.intersects(region.rect, gap: gap) }) {
                    let existing = next[idx]
                    let totalPixels = existing.changedPixels + region.changedPixels
                    let weightedDelta = (existing.meanDelta * Double(existing.changedPixels)
                        + region.meanDelta * Double(region.changedPixels)) / Double(max(1, totalPixels))
                    next[idx] = DiffRegion(
                        id: existing.id,
                        rect: existing.rect.union(region.rect),
                        changedPixels: totalPixels,
                        meanDelta: weightedDelta
                    )
                    mergedAny = true
                } else {
                    next.append(region)
                }
            }
            current = next
        }

        return Array(
            current
                .sorted { $0.changedPixels > $1.changedPixels }
                .prefix(maxRegions)
        )
    }
}
