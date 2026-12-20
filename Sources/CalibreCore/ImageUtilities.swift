import CoreGraphics
import CryptoKit
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// Pure CoreGraphics & ImageIO utilities for encoding, sampling, resizing, PDF rendering,
/// and crash-free local redaction masking (obsidian bar, mosaic pixelate, multi-pass box blur).
public enum ImageUtilities {
    public static let sRGBColorSpace: CGColorSpace = {
        CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
    }()

    public static let rgbaBitmapInfo: UInt32 =
        CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue

    /// Extracts canonical RGBA8 bytes (row 0 = top edge) from a `CGImage`.
    public static func rgbaBytes(from image: CGImage) -> (bytes: [UInt8], width: Int, height: Int)? {
        let width = image.width
        let height = image.height
        guard width > 0, height > 0 else { return nil }
        var buffer = [UInt8](repeating: 0, count: width * height * 4)
        let success = buffer.withUnsafeMutableBytes { rawBuffer -> Bool in
            guard let baseAddress = rawBuffer.baseAddress,
                  let context = CGContext(
                      data: baseAddress,
                      width: width,
                      height: height,
                      bitsPerComponent: 8,
                      bytesPerRow: width * 4,
                      space: sRGBColorSpace,
                      bitmapInfo: rgbaBitmapInfo
                  ) else {
                return false
            }
            context.interpolationQuality = .high
            context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
            return true
        }
        return success ? (buffer, width, height) : nil
    }

    /// Builds a `CGImage` from canonical RGBA8 bytes (row 0 = top edge).
    public static func makeImage(fromRGBA bytes: [UInt8], width: Int, height: Int) -> CGImage? {
        guard width > 0, height > 0, bytes.count == width * height * 4 else { return nil }
        let data = Data(bytes)
        guard let provider = CGDataProvider(data: data as CFData) else { return nil }
        return CGImage(
            width: width,
            height: height,
            bitsPerComponent: 8,
            bitsPerPixel: 32,
            bytesPerRow: width * 4,
            space: sRGBColorSpace,
            bitmapInfo: CGBitmapInfo(rawValue: rgbaBitmapInfo),
            provider: provider,
            decode: nil,
            shouldInterpolate: true,
            intent: .defaultIntent
        )
    }

    public static func pngData(from image: CGImage) -> Data? {
        guard let mutableData = CFDataCreateMutable(nil, 0),
              let destination = CGImageDestinationCreateWithData(
                  mutableData,
                  UTType.png.identifier as CFString,
                  1,
                  nil
              ) else {
            return nil
        }
        CGImageDestinationAddImage(destination, image, nil)
        guard CGImageDestinationFinalize(destination) else {
            return nil
        }
        return mutableData as Data
    }

    public static func decodeImage(from data: Data) -> CGImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else {
            return nil
        }
        return CGImageSourceCreateImageAtIndex(source, 0, nil)
    }

    public static func loadImage(from url: URL) -> CGImage? {
        if url.pathExtension.lowercased() == "pdf" {
            return loadPDFPage(from: url, pageNumber: 1, maxDimension: 2048)
        }
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else {
            return nil
        }
        return CGImageSourceCreateImageAtIndex(source, 0, nil)
    }

    /// Renders a PDF page into a crisp white-backed `CGImage`.
    public static func loadPDFPage(from url: URL, pageNumber: Int = 1, maxDimension: Int = 2048) -> CGImage? {
        guard let document = CGPDFDocument(url as CFURL),
              let page = document.page(at: max(1, pageNumber)) else {
            return nil
        }
        let mediaBox = page.getBoxRect(.mediaBox)
        guard mediaBox.width > 0, mediaBox.height > 0 else { return nil }
        let longest = max(mediaBox.width, mediaBox.height)
        let scale = min(2.0, CGFloat(maxDimension) / longest)
        let width = max(1, Int((mediaBox.width * scale).rounded()))
        let height = max(1, Int((mediaBox.height * scale).rounded()))

        var bytes = [UInt8](repeating: 255, count: width * height * 4)
        let image = bytes.withUnsafeMutableBytes { rawBuffer -> CGImage? in
            guard let baseAddress = rawBuffer.baseAddress,
                  let ctx = CGContext(
                      data: baseAddress,
                      width: width,
                      height: height,
                      bitsPerComponent: 8,
                      bytesPerRow: width * 4,
                      space: sRGBColorSpace,
                      bitmapInfo: rgbaBitmapInfo
                  ) else {
                return nil
            }
            ctx.setFillColor(red: 1, green: 1, blue: 1, alpha: 1)
            ctx.fill(CGRect(x: 0, y: 0, width: width, height: height))
            ctx.scaleBy(x: scale, y: scale)
            ctx.translateBy(x: -mediaBox.minX, y: -mediaBox.minY)
            ctx.drawPDFPage(page)
            return ctx.makeImage()
        }
        return image
    }

    public static func savePNG(_ image: CGImage, to url: URL) throws {
        guard let data = pngData(from: image) else {
            throw ReferenceStoreError.pngEncodingFailed
        }
        try data.write(to: url, options: [.atomic])
    }

    /// Crops a top-left-origin pixel rectangle from `image`.
    public static func crop(_ image: CGImage, to rect: PixelRect) -> CGImage? {
        let clampedX = max(0.0, min(Double(image.width), rect.x))
        let clampedY = max(0.0, min(Double(image.height), rect.y))
        let clampedW = max(1.0, min(Double(image.width) - clampedX, rect.width))
        let clampedH = max(1.0, min(Double(image.height) - clampedY, rect.height))
        let cgRect = CGRect(x: clampedX, y: clampedY, width: clampedW, height: clampedH).integral
        return image.cropping(to: cgRect)
    }

    public static func resize(_ image: CGImage, maxDimension: Int) -> CGImage? {
        guard maxDimension > 0 else { return nil }
        let longest = max(image.width, image.height)
        if longest <= maxDimension {
            return image
        }
        let scale = Double(maxDimension) / Double(longest)
        let targetWidth = max(1, Int((Double(image.width) * scale).rounded()))
        let targetHeight = max(1, Int((Double(image.height) * scale).rounded()))
        return resize(image, width: targetWidth, height: targetHeight)
    }

    public static func resize(_ image: CGImage, width: Int, height: Int) -> CGImage? {
        guard width > 0, height > 0 else { return nil }
        var buffer = [UInt8](repeating: 0, count: width * height * 4)
        return buffer.withUnsafeMutableBytes { rawBuffer -> CGImage? in
            guard let baseAddress = rawBuffer.baseAddress,
                  let ctx = CGContext(
                      data: baseAddress,
                      width: width,
                      height: height,
                      bitsPerComponent: 8,
                      bytesPerRow: width * 4,
                      space: sRGBColorSpace,
                      bitmapInfo: rgbaBitmapInfo
                  ) else {
                return nil
            }
            ctx.interpolationQuality = .high
            ctx.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
            return ctx.makeImage()
        }
    }

    /// Samples a single pixel or averaged swatch centered at top-left pixel `(x, y)`.
    public static func sampleColor(in image: CGImage, x: Int, y: Int, radius: Int = 0) -> RGBAColor? {
        guard let extracted = rgbaBytes(from: image) else { return nil }
        return sampleColor(
            inRGBA: extracted.bytes,
            width: extracted.width,
            height: extracted.height,
            x: x,
            y: y,
            radius: radius
        )
    }

    public static func sampleColor(
        inRGBA bytes: [UInt8],
        width: Int,
        height: Int,
        x: Int,
        y: Int,
        radius: Int = 0
    ) -> RGBAColor? {
        guard width > 0, height > 0, bytes.count == width * height * 4 else { return nil }
        let safeRadius = max(0, min(radius, 12))
        let cx = min(max(x, 0), width - 1)
        let cy = min(max(y, 0), height - 1)

        let minX = max(0, cx - safeRadius)
        let maxX = min(width - 1, cx + safeRadius)
        let minY = max(0, cy - safeRadius)
        let maxY = min(height - 1, cy + safeRadius)

        var rSum = 0.0
        var gSum = 0.0
        var bSum = 0.0
        var aSum = 0.0
        var count = 0.0

        for py in minY...maxY {
            for px in minX...maxX {
                let idx = (py * width + px) * 4
                let a = Double(bytes[idx + 3]) / 255.0
                if a > 0.0 {
                    // Un-premultiply RGB so semi-transparent pixels report true sRGB values.
                    rSum += min(1.0, (Double(bytes[idx]) / 255.0) / a)
                    gSum += min(1.0, (Double(bytes[idx + 1]) / 255.0) / a)
                    bSum += min(1.0, (Double(bytes[idx + 2]) / 255.0) / a)
                }
                aSum += a
                count += 1.0
            }
        }

        guard count > 0.0 else { return nil }
        return RGBAColor(r: rSum / count, g: gSum / count, b: bSum / count, a: aSum / count)
    }

    /// Creates a solid-color RGBA8 `CGImage` (useful for tests and backgrounds).
    public static func createSolidImage(width: Int, height: Int, color: RGBAColor) -> CGImage? {
        guard width > 0, height > 0 else { return nil }
        let a = min(max(color.a, 0.0), 1.0)
        let r8 = UInt8((color.r * a * 255.0).rounded())
        let g8 = UInt8((color.g * a * 255.0).rounded())
        let b8 = UInt8((color.b * a * 255.0).rounded())
        let a8 = UInt8((a * 255.0).rounded())

        var bytes = [UInt8](repeating: 0, count: width * height * 4)
        for i in stride(from: 0, to: bytes.count, by: 4) {
            bytes[i] = r8
            bytes[i + 1] = g8
            bytes[i + 2] = b8
            bytes[i + 3] = a8
        }
        return makeImage(fromRGBA: bytes, width: width, height: height)
    }

    /// Draws a filled rectangle directly into a top-left-origin RGBA8 byte buffer.
    public static func fillRect(
        inRGBA bytes: inout [UInt8],
        width: Int,
        height: Int,
        rect: PixelRect,
        color: RGBAColor
    ) {
        let minX = max(0, Int(rect.minX.rounded(.down)))
        let maxX = min(width, Int(rect.maxX.rounded(.up)))
        let minY = max(0, Int(rect.minY.rounded(.down)))
        let maxY = min(height, Int(rect.maxY.rounded(.up)))
        guard minX < maxX, minY < maxY else { return }

        let srcA = min(max(color.a, 0.0), 1.0)
        let srcR = color.r * srcA
        let srcG = color.g * srcA
        let srcB = color.b * srcA
        let invA = 1.0 - srcA

        for py in minY..<maxY {
            for px in minX..<maxX {
                let idx = (py * width + px) * 4
                let dstR = Double(bytes[idx]) / 255.0
                let dstG = Double(bytes[idx + 1]) / 255.0
                let dstB = Double(bytes[idx + 2]) / 255.0
                let dstA = Double(bytes[idx + 3]) / 255.0

                bytes[idx] = UInt8(min(255.0, ((srcR + dstR * invA) * 255.0).rounded()))
                bytes[idx + 1] = UInt8(min(255.0, ((srcG + dstG * invA) * 255.0).rounded()))
                bytes[idx + 2] = UInt8(min(255.0, ((srcB + dstB * invA) * 255.0).rounded()))
                bytes[idx + 3] = UInt8(min(255.0, ((srcA + dstA * invA) * 255.0).rounded()))
            }
        }
    }

    /// Applies enabled redaction findings cleanly using pure CoreGraphics / byte-buffer algorithms.
    public static func applyRedactions(
        to image: CGImage,
        findings: [RedactionFinding],
        style: RedactionStyle
    ) -> CGImage? {
        let active = findings.filter(\.isEnabled)
        guard !active.isEmpty else { return image }
        guard var extracted = rgbaBytes(from: image) else { return nil }
        let width = extracted.width
        let height = extracted.height

        switch style {
        case .pixelate:
            for finding in active {
                applyMosaic(in: &extracted.bytes, width: width, height: height, rect: finding.rect)
            }
            return makeImage(fromRGBA: extracted.bytes, width: width, height: height)

        case .blur:
            for finding in active {
                applyBoxBlur(in: &extracted.bytes, width: width, height: height, rect: finding.rect)
            }
            return makeImage(fromRGBA: extracted.bytes, width: width, height: height)

        case .solidBar:
            return extracted.bytes.withUnsafeMutableBytes { rawBuffer -> CGImage? in
                guard let baseAddress = rawBuffer.baseAddress,
                      let ctx = CGContext(
                          data: baseAddress,
                          width: width,
                          height: height,
                          bitsPerComponent: 8,
                          bytesPerRow: width * 4,
                          space: sRGBColorSpace,
                          bitmapInfo: rgbaBitmapInfo
                      ) else {
                    return nil
                }

                for finding in active {
                    let clampedX = max(0.0, min(Double(width), finding.rect.x))
                    let clampedY = max(0.0, min(Double(height), finding.rect.y))
                    let clampedW = max(2.0, min(Double(width) - clampedX, finding.rect.width))
                    let clampedH = max(2.0, min(Double(height) - clampedY, finding.rect.height))
                    // Convert top-left pixel rect to CoreGraphics bottom-left coordinates.
                    let cgRect = CGRect(
                        x: clampedX,
                        y: Double(height) - (clampedY + clampedH),
                        width: clampedW,
                        height: clampedH
                    )
                    let radius = min(6.0, min(cgRect.width, cgRect.height) * 0.25)
                    let rounded = CGPath(roundedRect: cgRect, cornerWidth: radius, cornerHeight: radius, transform: nil)

                    ctx.saveGState()
                    ctx.addPath(rounded)
                    ctx.setFillColor(red: 0.035, green: 0.035, blue: 0.043, alpha: 1.0)
                    ctx.fillPath()

                    // Subtle diagonal optical hatching inside the obsidian bar.
                    ctx.addPath(rounded)
                    ctx.clip()
                    ctx.setStrokeColor(red: 0.22, green: 0.74, blue: 0.97, alpha: 0.14)
                    ctx.setLineWidth(1.0)
                    let strideStep = 8.0
                    var startX = Double(cgRect.minX) - Double(cgRect.height)
                    while startX < Double(cgRect.maxX) + Double(cgRect.height) {
                        ctx.move(to: CGPoint(x: startX, y: Double(cgRect.minY)))
                        ctx.addLine(to: CGPoint(x: startX + Double(cgRect.height), y: Double(cgRect.maxY)))
                        startX += strideStep
                    }
                    ctx.strokePath()
                    ctx.restoreGState()

                    // Crisp hairline border around redacted region.
                    ctx.saveGState()
                    ctx.addPath(rounded)
                    ctx.setStrokeColor(red: 0.22, green: 0.74, blue: 0.97, alpha: 0.40)
                    ctx.setLineWidth(1.0)
                    ctx.strokePath()
                    ctx.restoreGState()
                }

                return ctx.makeImage()
            }
        }
    }

    private static func applyMosaic(in bytes: inout [UInt8], width: Int, height: Int, rect: PixelRect) {
        let minX = max(0, Int(rect.minX.rounded(.down)))
        let maxX = min(width, Int(rect.maxX.rounded(.up)))
        let minY = max(0, Int(rect.minY.rounded(.down)))
        let maxY = min(height, Int(rect.maxY.rounded(.up)))
        guard minX < maxX, minY < maxY else { return }

        let tileSize = min(18, max(6, min(maxX - minX, maxY - minY) / 3))
        var y = minY
        while y < maxY {
            let yEnd = min(maxY, y + tileSize)
            var x = minX
            while x < maxX {
                let xEnd = min(maxX, x + tileSize)
                var rSum = 0
                var gSum = 0
                var bSum = 0
                var aSum = 0
                var count = 0
                for py in y..<yEnd {
                    for px in x..<xEnd {
                        let idx = (py * width + px) * 4
                        rSum += Int(bytes[idx])
                        gSum += Int(bytes[idx + 1])
                        bSum += Int(bytes[idx + 2])
                        aSum += Int(bytes[idx + 3])
                        count += 1
                    }
                }
                guard count > 0 else {
                    x = xEnd
                    continue
                }
                let rAvg = UInt8(rSum / count)
                let gAvg = UInt8(gSum / count)
                let bAvg = UInt8(bSum / count)
                let aAvg = UInt8(aSum / count)
                for py in y..<yEnd {
                    for px in x..<xEnd {
                        let idx = (py * width + px) * 4
                        bytes[idx] = rAvg
                        bytes[idx + 1] = gAvg
                        bytes[idx + 2] = bAvg
                        bytes[idx + 3] = aAvg
                    }
                }
                x = xEnd
            }
            y = yEnd
        }
    }

    /// Three-pass separable box blur approximating a smooth Gaussian blur strictly inside `rect`.
    private static func applyBoxBlur(in bytes: inout [UInt8], width: Int, height: Int, rect: PixelRect) {
        let minX = max(0, Int(rect.minX.rounded(.down)))
        let maxX = min(width, Int(rect.maxX.rounded(.up)))
        let minY = max(0, Int(rect.minY.rounded(.down)))
        let maxY = min(height, Int(rect.maxY.rounded(.up)))
        let regionW = maxX - minX
        let regionH = maxY - minY
        guard regionW >= 2, regionH >= 2 else { return }

        let radius = min(10, max(4, min(regionW, regionH) / 3))
        var local = [UInt8](repeating: 0, count: regionW * regionH * 4)
        for ry in 0..<regionH {
            let srcStart = ((minY + ry) * width + minX) * 4
            let dstStart = ry * regionW * 4
            local.replaceSubrange(dstStart..<(dstStart + regionW * 4), with: bytes[srcStart..<(srcStart + regionW * 4)])
        }

        var temp = [UInt8](repeating: 0, count: local.count)
        for _ in 0..<3 {
            // Horizontal pass.
            for ry in 0..<regionH {
                let rowBase = ry * regionW * 4
                for rx in 0..<regionW {
                    let x0 = max(0, rx - radius)
                    let x1 = min(regionW - 1, rx + radius)
                    var r = 0, g = 0, b = 0, a = 0
                    let count = x1 - x0 + 1
                    for sx in x0...x1 {
                        let idx = rowBase + sx * 4
                        r += Int(local[idx])
                        g += Int(local[idx + 1])
                        b += Int(local[idx + 2])
                        a += Int(local[idx + 3])
                    }
                    let dst = rowBase + rx * 4
                    temp[dst] = UInt8(r / count)
                    temp[dst + 1] = UInt8(g / count)
                    temp[dst + 2] = UInt8(b / count)
                    temp[dst + 3] = UInt8(a / count)
                }
            }
            // Vertical pass.
            for rx in 0..<regionW {
                for ry in 0..<regionH {
                    let y0 = max(0, ry - radius)
                    let y1 = min(regionH - 1, ry + radius)
                    var r = 0, g = 0, b = 0, a = 0
                    let count = y1 - y0 + 1
                    for sy in y0...y1 {
                        let idx = (sy * regionW + rx) * 4
                        r += Int(temp[idx])
                        g += Int(temp[idx + 1])
                        b += Int(temp[idx + 2])
                        a += Int(temp[idx + 3])
                    }
                    let dst = (ry * regionW + rx) * 4
                    local[dst] = UInt8(r / count)
                    local[dst + 1] = UInt8(g / count)
                    local[dst + 2] = UInt8(b / count)
                    local[dst + 3] = UInt8(a / count)
                }
            }
        }

        for ry in 0..<regionH {
            let dstStart = ((minY + ry) * width + minX) * 4
            let srcStart = ry * regionW * 4
            bytes.replaceSubrange(dstStart..<(dstStart + regionW * 4), with: local[srcStart..<(srcStart + regionW * 4)])
        }
    }

    public static func sha256Hex(of data: Data) -> String {
        let digest = SHA256.hash(data: data)
        return digest.map { String(format: "%02x", $0) }.joined()
    }
}
