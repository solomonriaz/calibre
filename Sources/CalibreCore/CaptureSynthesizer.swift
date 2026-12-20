import CoreGraphics
import CoreText
import Foundation

/// Generates synthetic high-contrast dark-mode UI card mockups so users can explore
/// Blink-Diff, Secret Redaction, OCR layout parsing, and Pixel Loupe/WCAG without permissions.
public enum CaptureSynthesizer {
    public struct SamplePair: Sendable {
        public let imageA: CGImage
        public let imageB: CGImage
        public let sampleOCRLines: [OCRLine]
        public let summary: String
    }

    public static let sampleWidth = 960
    public static let sampleHeight = 600

    public static func makeSamplePair() -> SamplePair? {
        guard let imageA = renderMockCard(variant: .baseline),
              let imageB = renderMockCard(variant: .candidate) else {
            return nil
        }
        return SamplePair(
            imageA: imageA,
            imageB: imageB,
            sampleOCRLines: makeSampleOCRLines(),
            summary: "2px status pill shift, cyan → indigo CTA regression, spacing drift, and synthetic API credentials."
        )
    }

    /// Precomputed Vision-style bottom-left normalized OCR lines matching the rendered credentials and table rows.
    public static func makeSampleOCRLines() -> [OCRLine] {
        let w = Double(sampleWidth)
        let h = Double(sampleHeight)
        func norm(x: Double, topY: Double, width: Double, height: Double) -> CGRect {
            CGRect(
                x: x / w,
                y: 1.0 - (topY + height) / h,
                width: width / w,
                height: height / h
            )
        }

        return [
            OCRLine(text: "Calibre Release Gate", boundingBox: norm(x: 92, topY: 72, width: 320, height: 30), confidence: 0.99),
            OCRLine(text: "PREVIEW BUILD", boundingBox: norm(x: 688, topY: 76, width: 150, height: 22), confidence: 0.98),
            OCRLine(text: "AWS_ACCESS_KEY_ID=\("AKIA" + "IOSFODNN7EXAMPLE")", boundingBox: norm(x: 112, topY: 186, width: 510, height: 22), confidence: 0.98),
            OCRLine(text: "OPENAI_KEY=\("sk" + "-proj-9kL2mQ8vR4xT7wZ1aB3cD5eF")", boundingBox: norm(x: 112, topY: 224, width: 560, height: 22), confidence: 0.97),
            OCRLine(text: "OWNER=solomon@example.com", boundingBox: norm(x: 112, topY: 262, width: 350, height: 22), confidence: 0.98),
            OCRLine(text: "Check", boundingBox: norm(x: 112, topY: 344, width: 120, height: 20), confidence: 0.99),
            OCRLine(text: "Target", boundingBox: norm(x: 372, topY: 344, width: 120, height: 20), confidence: 0.99),
            OCRLine(text: "Status", boundingBox: norm(x: 632, topY: 344, width: 120, height: 20), confidence: 0.99),
            OCRLine(text: "WCAG Contrast", boundingBox: norm(x: 112, topY: 382, width: 190, height: 20), confidence: 0.99),
            OCRLine(text: "4.5:1 AA", boundingBox: norm(x: 372, topY: 382, width: 140, height: 20), confidence: 0.98),
            OCRLine(text: "9.42:1 PASS", boundingBox: norm(x: 632, topY: 382, width: 160, height: 20), confidence: 0.98),
            OCRLine(text: "Layout Drift", boundingBox: norm(x: 112, topY: 416, width: 180, height: 20), confidence: 0.99),
            OCRLine(text: "0 px", boundingBox: norm(x: 372, topY: 416, width: 100, height: 20), confidence: 0.98),
            OCRLine(text: "+2 px X", boundingBox: norm(x: 632, topY: 416, width: 130, height: 20), confidence: 0.98),
            OCRLine(text: "Approve Build", boundingBox: norm(x: 642, topY: 492, width: 204, height: 26), confidence: 0.99)
        ]
    }

    private enum Variant {
        case baseline
        case candidate
    }

    private static func renderMockCard(variant: Variant) -> CGImage? {
        let w = sampleWidth
        let h = sampleHeight
        var bytes = [UInt8](repeating: 0, count: w * h * 4)

        return bytes.withUnsafeMutableBytes { rawBuffer -> CGImage? in
            guard let baseAddress = rawBuffer.baseAddress,
                  let ctx = CGContext(
                      data: baseAddress,
                      width: w,
                      height: h,
                      bitsPerComponent: 8,
                      bytesPerRow: w * 4,
                      space: ImageUtilities.sRGBColorSpace,
                      bitmapInfo: ImageUtilities.rgbaBitmapInfo
                  ) else {
                return nil
            }

            // Outer obsidian stage background.
            ctx.setFillColor(red: 0.039, green: 0.043, blue: 0.055, alpha: 1.0)
            ctx.fill(CGRect(x: 0, y: 0, width: w, height: h))

            // Subtle architectural 32px dot grid.
            ctx.setFillColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 0.045)
            var gy = 16
            while gy < h {
                var gx = 16
                while gx < w {
                    ctx.fill(CGRect(x: gx, y: gy, width: 2, height: 2))
                    gx += 32
                }
                gy += 32
            }

            // Main card container (top-left helper converts Y cleanly).
            drawRoundedRect(ctx, canvasHeight: h, x: 56, y: 40, width: 848, height: 520, radius: 22,
                            fill: (0.075, 0.082, 0.106, 1.0),
                            stroke: (1.0, 1.0, 1.0, 0.11), lineWidth: 1.0)

            // Header bar divider.
            drawRoundedRect(ctx, canvasHeight: h, x: 92, y: 128, width: 776, height: 1, radius: 0,
                            fill: (1.0, 1.0, 1.0, 0.08), stroke: nil, lineWidth: 0)

            // Card Title & subtitle.
            drawText(ctx, canvasHeight: h, text: "Calibre Release Gate", x: 92, topY: 70, size: 24,
                     bold: true, color: (0.95, 0.97, 0.99, 1.0))

            // Status pill shifts 2px X & 1px Y in candidate build (ideal Blink-Diff target!).
            let pillOffsetX: Double = variant == .baseline ? 0.0 : 2.0
            let pillOffsetY: Double = variant == .baseline ? 0.0 : 1.0
            drawRoundedRect(ctx, canvasHeight: h,
                            x: 682 + pillOffsetX, y: 70 + pillOffsetY, width: 176, height: 34, radius: 17,
                            fill: (0.96, 0.62, 0.04, 0.14),
                            stroke: (0.96, 0.62, 0.04, 0.55), lineWidth: 1.0)
            drawText(ctx, canvasHeight: h, text: "PREVIEW BUILD", x: 704 + pillOffsetX, topY: 80 + pillOffsetY,
                     size: 12, bold: true, color: (0.98, 0.75, 0.24, 1.0))

            // Environment snippet box containing realistic fake secrets.
            let boxTopY: Double = variant == .baseline ? 156.0 : 160.0 // 4px vertical spacing drift
            drawRoundedRect(ctx, canvasHeight: h, x: 92, y: boxTopY, width: 776, height: 152, radius: 14,
                            fill: (0.043, 0.047, 0.063, 1.0),
                            stroke: (0.22, 0.74, 0.97, 0.24), lineWidth: 1.0)
            drawText(ctx, canvasHeight: h, text: "AWS_ACCESS_KEY_ID=\("AKIA" + "IOSFODNN7EXAMPLE")",
                     x: 116, topY: boxTopY + 30, size: 15, bold: false, color: (0.82, 0.88, 0.95, 1.0))
            drawText(ctx, canvasHeight: h, text: "OPENAI_KEY=\("sk" + "-proj-9kL2mQ8vR4xT7wZ1aB3cD5eF")",
                     x: 116, topY: boxTopY + 68, size: 15, bold: false, color: (0.82, 0.88, 0.95, 1.0))
            drawText(ctx, canvasHeight: h, text: "OWNER=solomon@example.com",
                     x: 116, topY: boxTopY + 106, size: 15, bold: false, color: (0.58, 0.68, 0.80, 1.0))

            // Tabular audit summary card.
            drawRoundedRect(ctx, canvasHeight: h, x: 92, y: 328, width: 776, height: 124, radius: 14,
                            fill: (0.055, 0.063, 0.082, 1.0),
                            stroke: (1.0, 1.0, 1.0, 0.07), lineWidth: 1.0)

            let cols = [116.0, 372.0, 632.0]
            drawText(ctx, canvasHeight: h, text: "Check", x: cols[0], topY: 344, size: 12, bold: true, color: (0.56, 0.64, 0.74, 1.0))
            drawText(ctx, canvasHeight: h, text: "Target", x: cols[1], topY: 344, size: 12, bold: true, color: (0.56, 0.64, 0.74, 1.0))
            drawText(ctx, canvasHeight: h, text: "Status", x: cols[2], topY: 344, size: 12, bold: true, color: (0.56, 0.64, 0.74, 1.0))

            drawText(ctx, canvasHeight: h, text: "WCAG Contrast", x: cols[0], topY: 382, size: 14, bold: false, color: (0.91, 0.94, 0.98, 1.0))
            drawText(ctx, canvasHeight: h, text: "4.5:1 AA", x: cols[1], topY: 382, size: 14, bold: false, color: (0.72, 0.79, 0.88, 1.0))
            drawText(ctx, canvasHeight: h, text: "9.42:1 PASS", x: cols[2], topY: 382, size: 14, bold: true, color: (0.22, 0.74, 0.97, 1.0))

            drawText(ctx, canvasHeight: h, text: "Layout Drift", x: cols[0], topY: 416, size: 14, bold: false, color: (0.91, 0.94, 0.98, 1.0))
            drawText(ctx, canvasHeight: h, text: "0 px", x: cols[1], topY: 416, size: 14, bold: false, color: (0.72, 0.79, 0.88, 1.0))
            drawText(ctx, canvasHeight: h, text: variant == .baseline ? "0 px OK" : "+2 px X", x: cols[2], topY: 416, size: 14, bold: true,
                     color: variant == .baseline ? (0.30, 0.85, 0.60, 1.0) : (0.98, 0.75, 0.24, 1.0))

            // Footer Swatches (Cyan / Indigo / Obsidian) great for Loupe & WCAG sampling.
            drawText(ctx, canvasHeight: h, text: "TOKENS", x: 92, topY: 492, size: 11, bold: true, color: (0.52, 0.59, 0.69, 1.0))
            drawRoundedRect(ctx, canvasHeight: h, x: 158, y: 486, width: 32, height: 32, radius: 8,
                            fill: (0.22, 0.74, 0.97, 1.0), stroke: (1, 1, 1, 0.15), lineWidth: 1)
            drawRoundedRect(ctx, canvasHeight: h, x: 202, y: 486, width: 32, height: 32, radius: 8,
                            fill: (0.506, 0.549, 0.973, 1.0), stroke: (1, 1, 1, 0.15), lineWidth: 1)
            drawRoundedRect(ctx, canvasHeight: h, x: 246, y: 486, width: 32, height: 32, radius: 8,
                            fill: (0.96, 0.62, 0.04, 1.0), stroke: (1, 1, 1, 0.15), lineWidth: 1)

            // Primary CTA shifts from Optical Cyan (#38BDF8) to Prism Indigo (#818CF8).
            let ctaFill: (Double, Double, Double, Double) = variant == .baseline
                ? (0.220, 0.741, 0.973, 1.0)
                : (0.506, 0.549, 0.973, 1.0)
            drawRoundedRect(ctx, canvasHeight: h, x: 632, y: 478, width: 236, height: 48, radius: 12,
                            fill: ctaFill, stroke: nil, lineWidth: 0)
            drawText(ctx, canvasHeight: h, text: "Approve Build", x: 676, topY: 494, size: 15,
                     bold: true, color: (0.039, 0.043, 0.055, 1.0))

            return ctx.makeImage()
        }
    }

    private static func drawRoundedRect(
        _ ctx: CGContext,
        canvasHeight: Int,
        x: Double,
        y: Double,
        width: Double,
        height: Double,
        radius: Double,
        fill: (Double, Double, Double, Double),
        stroke: (Double, Double, Double, Double)?,
        lineWidth: Double
    ) {
        let cgY = Double(canvasHeight) - (y + height)
        let rect = CGRect(x: x, y: cgY, width: width, height: height)
        let path: CGPath
        if radius > 0 {
            let clamped = min(radius, min(width, height) * 0.5)
            path = CGPath(roundedRect: rect, cornerWidth: clamped, cornerHeight: clamped, transform: nil)
        } else {
            path = CGPath(rect: rect, transform: nil)
        }

        ctx.saveGState()
        ctx.addPath(path)
        ctx.setFillColor(red: fill.0, green: fill.1, blue: fill.2, alpha: fill.3)
        ctx.fillPath()

        if let s = stroke, lineWidth > 0 {
            ctx.addPath(path)
            ctx.setStrokeColor(red: s.0, green: s.1, blue: s.2, alpha: s.3)
            ctx.setLineWidth(lineWidth)
            ctx.strokePath()
        }
        ctx.restoreGState()
    }

    private static func drawText(
        _ ctx: CGContext,
        canvasHeight: Int,
        text: String,
        x: Double,
        topY: Double,
        size: Double,
        bold: Bool,
        color: (Double, Double, Double, Double)
    ) {
        let fontName = bold ? "Menlo-Bold" : "Menlo-Regular"
        let font = CTFontCreateWithName(fontName as CFString, CGFloat(size), nil)
        let cgColor = CGColor(
            colorSpace: ImageUtilities.sRGBColorSpace,
            components: [CGFloat(color.0), CGFloat(color.1), CGFloat(color.2), CGFloat(color.3)]
        ) ?? CGColor(red: 1, green: 1, blue: 1, alpha: 1)

        let attributes: [CFString: Any] = [
            kCTFontAttributeName: font,
            kCTForegroundColorAttributeName: cgColor
        ]
        guard let attrString = CFAttributedStringCreate(nil, text as CFString, attributes as CFDictionary) else {
            return
        }
        let line = CTLineCreateWithAttributedString(attrString)
        let baselineY = Double(canvasHeight) - topY - size * 0.92
        ctx.saveGState()
        ctx.textMatrix = .identity
        ctx.textPosition = CGPoint(x: x, y: baselineY)
        CTLineDraw(line, ctx)
        ctx.restoreGState()
    }
}
