import Foundation

/// Normalized sRGB color with components in `0...1`.
public struct RGBAColor: Codable, Sendable, Equatable, Hashable {
    public var r: Double
    public var g: Double
    public var b: Double
    public var a: Double

    public init(r: Double, g: Double, b: Double, a: Double = 1.0) {
        self.r = min(max(r, 0.0), 1.0)
        self.g = min(max(g, 0.0), 1.0)
        self.b = min(max(b, 0.0), 1.0)
        self.a = min(max(a, 0.0), 1.0)
    }

    public init(red8: UInt8, green8: UInt8, blue8: UInt8, alpha8: UInt8 = 255) {
        self.init(
            r: Double(red8) / 255.0,
            g: Double(green8) / 255.0,
            b: Double(blue8) / 255.0,
            a: Double(alpha8) / 255.0
        )
    }

    public init?(hex: String) {
        var cleaned = hex.trimmingCharacters(in: .whitespacesAndNewlines)
        if cleaned.hasPrefix("#") {
            cleaned.removeFirst()
        }
        if cleaned.lowercased().hasPrefix("0x") {
            cleaned.removeFirst(2)
        }

        let chars = Array(cleaned)
        let expanded: String
        switch chars.count {
        case 3:
            expanded = chars.map { "\($0)\($0)" }.joined() + "FF"
        case 4:
            expanded = chars.map { "\($0)\($0)" }.joined()
        case 6:
            expanded = cleaned + "FF"
        case 8:
            expanded = cleaned
        default:
            return nil
        }

        guard let value = UInt32(expanded, radix: 16) else {
            return nil
        }
        let red = UInt8((value >> 24) & 0xFF)
        let green = UInt8((value >> 16) & 0xFF)
        let blue = UInt8((value >> 8) & 0xFF)
        let alpha = UInt8(value & 0xFF)
        self.init(red8: red, green8: green, blue8: blue, alpha8: alpha)
    }

    public var red8: Int { Int((r * 255.0).rounded()) }
    public var green8: Int { Int((g * 255.0).rounded()) }
    public var blue8: Int { Int((b * 255.0).rounded()) }
    public var alpha8: Int { Int((a * 255.0).rounded()) }

    public static let black = RGBAColor(r: 0, g: 0, b: 0, a: 1)
    public static let white = RGBAColor(r: 1, g: 1, b: 1, a: 1)
    public static let opticalCyan = RGBAColor(red8: 0x38, green8: 0xBD, blue8: 0xF8)
    public static let prismIndigo = RGBAColor(red8: 0x81, green8: 0x8C, blue8: 0xF8)
    public static let amberPip = RGBAColor(red8: 0xF5, green8: 0x9E, blue8: 0x0B)
    public static let obsidian = RGBAColor(red8: 0x09, green8: 0x09, blue8: 0x0B)
}

public struct HSLColor: Codable, Sendable, Equatable {
    public let h: Double // 0..<360
    public let s: Double // 0...1
    public let l: Double // 0...1

    public init(h: Double, s: Double, l: Double) {
        self.h = h
        self.s = s
        self.l = l
    }
}

public struct OKLCHColor: Codable, Sendable, Equatable {
    public let l: Double // 0...1
    public let c: Double // >= 0
    public let h: Double // 0..<360

    public init(l: Double, c: Double, h: Double) {
        self.l = l
        self.c = c
        self.h = h
    }
}

public struct LabColor: Codable, Sendable, Equatable {
    public let l: Double // 0...100
    public let a: Double
    public let b: Double

    public init(l: Double, a: Double, b: Double) {
        self.l = l
        self.a = a
        self.b = b
    }
}

public enum WCAGLevel: String, Codable, Sendable, Equatable {
    case fail = "Fail"
    case aaLarge = "AA Large"
    case aa = "AA"
    case aaa = "AAA"
}

public struct WCAGReport: Codable, Sendable, Equatable {
    public let ratio: Double
    public let normalTextAA: Bool
    public let normalTextAAA: Bool
    public let largeTextAA: Bool
    public let largeTextAAA: Bool
    public let uiComponentAA: Bool
    public let level: WCAGLevel

    public var formattedRatio: String {
        String(format: "%.2f:1", ratio)
    }

    public init(ratio: Double) {
        self.ratio = ratio
        self.normalTextAA = ratio >= 4.5
        self.normalTextAAA = ratio >= 7.0
        self.largeTextAA = ratio >= 3.0
        self.largeTextAAA = ratio >= 4.5
        self.uiComponentAA = ratio >= 3.0

        if ratio >= 7.0 {
            self.level = .aaa
        } else if ratio >= 4.5 {
            self.level = .aa
        } else if ratio >= 3.0 {
            self.level = .aaLarge
        } else {
            self.level = .fail
        }
    }
}

public enum ColorFormat: String, CaseIterable, Identifiable, Codable, Sendable {
    case hex
    case hexAlpha
    case rgb
    case hsl
    case oklch
    case swiftUI
    case cssVar

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .hex: return "HEX"
        case .hexAlpha: return "HEXA"
        case .rgb: return "RGB"
        case .hsl: return "HSL"
        case .oklch: return "OKLCH"
        case .swiftUI: return "SwiftUI"
        case .cssVar: return "CSS Var"
        }
    }
}

public struct SpacingToken: Sendable, Equatable {
    public let token: String
    public let pixels: Double
    public let rem: Double
    public let deltaPixels: Double

    public init(token: String, pixels: Double, rem: Double, deltaPixels: Double) {
        self.token = token
        self.pixels = pixels
        self.rem = rem
        self.deltaPixels = deltaPixels
    }
}

public struct SpacingReport: Sendable, Equatable {
    public let pixels: Double
    public let ptAt1x: Double
    public let ptAt2x: Double
    public let ptAt3x: Double
    public let nearestTailwind: SpacingToken

    public init(pixels: Double, ptAt1x: Double, ptAt2x: Double, ptAt3x: Double, nearestTailwind: SpacingToken) {
        self.pixels = pixels
        self.ptAt1x = ptAt1x
        self.ptAt2x = ptAt2x
        self.ptAt3x = ptAt3x
        self.nearestTailwind = nearestTailwind
    }
}

/// Pure colorimetry, WCAG 2.1 contrast, CIE76 Delta-E, formatting, and spacing utilities.
public enum ColorMetrics {
    /// Converts an sRGB channel (`0...1`) to linear light.
    public static func sRGBToLinear(_ channel: Double) -> Double {
        let c = min(max(channel, 0.0), 1.0)
        return c <= 0.04045 ? (c / 12.92) : pow((c + 0.055) / 1.055, 2.4)
    }

    /// Converts a linear light channel (`0...1`) to sRGB.
    public static func linearToSRGB(_ channel: Double) -> Double {
        let c = min(max(channel, 0.0), 1.0)
        return c <= 0.0031308 ? (12.92 * c) : (1.055 * pow(c, 1.0 / 2.4) - 0.055)
    }

    /// Computes WCAG 2.1 relative luminance for an opaque color (`0...1`).
    public static func relativeLuminance(of color: RGBAColor) -> Double {
        let r = sRGBToLinear(color.r)
        let g = sRGBToLinear(color.g)
        let b = sRGBToLinear(color.b)
        return 0.2126 * r + 0.7152 * g + 0.0722 * b
    }

    /// Composites a foreground color over an opaque background using standard alpha blending.
    public static func composite(_ foreground: RGBAColor, over background: RGBAColor) -> RGBAColor {
        let a = foreground.a
        return RGBAColor(
            r: foreground.r * a + background.r * (1.0 - a),
            g: foreground.g * a + background.g * (1.0 - a),
            b: foreground.b * a + background.b * (1.0 - a),
            a: 1.0
        )
    }

    /// Computes the WCAG 2.1 contrast ratio (`1.0...21.0`).
    public static func contrastRatio(foreground: RGBAColor, background: RGBAColor) -> Double {
        let opaqueBG = RGBAColor(r: background.r, g: background.g, b: background.b, a: 1.0)
        let compositedFG = foreground.a < 1.0 ? composite(foreground, over: opaqueBG) : foreground
        let l1 = relativeLuminance(of: compositedFG)
        let l2 = relativeLuminance(of: opaqueBG)
        let lighter = max(l1, l2)
        let darker = min(l1, l2)
        return (lighter + 0.05) / (darker + 0.05)
    }

    public static func evaluateWCAG(foreground: RGBAColor, background: RGBAColor) -> WCAGReport {
        WCAGReport(ratio: contrastRatio(foreground: foreground, background: background))
    }

    /// Returns white or obsidian depending on which achieves higher contrast on `background`.
    public static func suggestAccessibleTextColor(on background: RGBAColor) -> RGBAColor {
        let whiteContrast = contrastRatio(foreground: .white, background: background)
        let darkContrast = contrastRatio(foreground: .obsidian, background: background)
        return whiteContrast >= darkContrast ? .white : .obsidian
    }

    public static func toHSL(_ color: RGBAColor) -> HSLColor {
        let maxC = max(color.r, max(color.g, color.b))
        let minC = min(color.r, min(color.g, color.b))
        let delta = maxC - minC
        let l = (maxC + minC) * 0.5

        if delta == 0.0 {
            return HSLColor(h: 0.0, s: 0.0, l: l)
        }

        let s: Double
        if l > 0.5 {
            s = delta / (2.0 - maxC - minC)
        } else {
            s = delta / (maxC + minC)
        }

        var h: Double
        if maxC == color.r {
            h = (color.g - color.b) / delta + (color.g < color.b ? 6.0 : 0.0)
        } else if maxC == color.g {
            h = (color.b - color.r) / delta + 2.0
        } else {
            h = (color.r - color.g) / delta + 4.0
        }
        h *= 60.0
        if h >= 360.0 { h -= 360.0 }
        if h < 0.0 { h += 360.0 }

        return HSLColor(h: h, s: min(max(s, 0.0), 1.0), l: min(max(l, 0.0), 1.0))
    }

    public static func toOKLCH(_ color: RGBAColor) -> OKLCHColor {
        let r = sRGBToLinear(color.r)
        let g = sRGBToLinear(color.g)
        let b = sRGBToLinear(color.b)

        let l = 0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b
        let m = 0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b
        let s = 0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b

        let lRoot = cubeRoot(l)
        let mRoot = cubeRoot(m)
        let sRoot = cubeRoot(s)

        let okL = 0.2104542553 * lRoot + 0.7936177850 * mRoot - 0.0040720468 * sRoot
        let okA = 1.9779984951 * lRoot - 2.4285922050 * mRoot + 0.4505937099 * sRoot
        let okB = 0.0259040371 * lRoot + 0.7827717662 * mRoot - 0.8086757660 * sRoot

        let chroma = sqrt(okA * okA + okB * okB)
        var hue = atan2(okB, okA) * 180.0 / Double.pi
        if hue < 0.0 {
            hue += 360.0
        }
        if chroma < 0.0001 {
            hue = 0.0
        }
        return OKLCHColor(l: min(max(okL, 0.0), 1.0), c: max(chroma, 0.0), h: hue)
    }

    public static func toCIELab(_ color: RGBAColor) -> LabColor {
        let r = sRGBToLinear(color.r)
        let g = sRGBToLinear(color.g)
        let b = sRGBToLinear(color.b)

        // sRGB to XYZ using D65 reference white.
        let x = (0.4124564 * r + 0.3575761 * g + 0.1804375 * b) / 0.95047
        let y = (0.2126729 * r + 0.7151522 * g + 0.0721750 * b) / 1.00000
        let z = (0.0193339 * r + 0.1191920 * g + 0.9503041 * b) / 1.08883

        let fx = labPivot(x)
        let fy = labPivot(y)
        let fz = labPivot(z)

        let l = max(0.0, 116.0 * fy - 16.0)
        let a = 500.0 * (fx - fy)
        let bLab = 200.0 * (fy - fz)
        return LabColor(l: l, a: a, b: bLab)
    }

    /// Computes CIE76 perceptual color distance (`Delta-E`).
    public static func deltaE76(_ lhs: RGBAColor, _ rhs: RGBAColor) -> Double {
        let l1 = toCIELab(lhs)
        let l2 = toCIELab(rhs)
        let dl = l1.l - l2.l
        let da = l1.a - l2.a
        let db = l1.b - l2.b
        return sqrt(dl * dl + da * da + db * db)
    }

    /// Human-readable perceptual interpretation of a CIE76 Delta-E score.
    public static func deltaEDescription(_ deltaE: Double) -> String {
        switch deltaE {
        case ..<1.0:
            return "Imperceptible"
        case ..<2.3:
            return "Just noticeable"
        case ..<5.0:
            return "Subtle shift"
        case ..<10.0:
            return "Clearly distinct"
        default:
            return "Different hue/tone"
        }
    }

    public static func format(_ color: RGBAColor, as format: ColorFormat, cssName: String = "accent") -> String {
        switch format {
        case .hex:
            return String(format: "#%02X%02X%02X", color.red8, color.green8, color.blue8)
        case .hexAlpha:
            return String(format: "#%02X%02X%02X%02X", color.red8, color.green8, color.blue8, color.alpha8)
        case .rgb:
            if color.a < 0.999 {
                return String(format: "rgba(%d, %d, %d, %.2f)", color.red8, color.green8, color.blue8, color.a)
            }
            return String(format: "rgb(%d, %d, %d)", color.red8, color.green8, color.blue8)
        case .hsl:
            let hsl = toHSL(color)
            if color.a < 0.999 {
                return String(
                    format: "hsla(%.0f, %.0f%%, %.0f%%, %.2f)",
                    hsl.h,
                    hsl.s * 100.0,
                    hsl.l * 100.0,
                    color.a
                )
            }
            return String(format: "hsl(%.0f, %.0f%%, %.0f%%)", hsl.h, hsl.s * 100.0, hsl.l * 100.0)
        case .oklch:
            let ok = toOKLCH(color)
            if color.a < 0.999 {
                return String(format: "oklch(%.2f%% %.3f %.1f / %.2f)", ok.l * 100.0, ok.c, ok.h, color.a)
            }
            return String(format: "oklch(%.2f%% %.3f %.1f)", ok.l * 100.0, ok.c, ok.h)
        case .swiftUI:
            if color.a < 0.999 {
                return String(
                    format: "Color(red: %.3f, green: %.3f, blue: %.3f, opacity: %.2f)",
                    color.r,
                    color.g,
                    color.b,
                    color.a
                )
            }
            return String(format: "Color(red: %.3f, green: %.3f, blue: %.3f)", color.r, color.g, color.b)
        case .cssVar:
            let safeName = cssName
                .lowercased()
                .filter { $0.isLetter || $0.isNumber || $0 == "-" || $0 == "_" }
            let token = safeName.isEmpty ? "accent" : safeName
            let hex = String(format: "#%02X%02X%02X", color.red8, color.green8, color.blue8)
            return "--calibre-\(token): \(hex);"
        }
    }

    private static let tailwindScale: [(token: String, px: Double)] = [
        ("0", 0), ("px", 1), ("0.5", 2), ("1", 4), ("1.5", 6), ("2", 8),
        ("2.5", 10), ("3", 12), ("3.5", 14), ("4", 16), ("5", 20), ("6", 24),
        ("7", 28), ("8", 32), ("9", 36), ("10", 40), ("11", 44), ("12", 48),
        ("14", 56), ("16", 64), ("20", 80), ("24", 96), ("28", 112), ("32", 128),
        ("36", 144), ("40", 160), ("44", 176), ("48", 192), ("52", 208),
        ("56", 224), ("60", 240), ("64", 256), ("72", 288), ("80", 320), ("96", 384)
    ]

    /// Maps a pixel measurement to `@1x/@2x/@3x` points and the nearest Tailwind spacing token.
    public static func spacingReport(pixels: Double, sourceScale: Double = 1.0) -> SpacingReport {
        let clampedPixels = max(0.0, pixels)
        let normalized1x = sourceScale > 0 ? clampedPixels / sourceScale : clampedPixels
        let nearest = nearestTailwindToken(for: normalized1x)
        return SpacingReport(
            pixels: clampedPixels,
            ptAt1x: clampedPixels,
            ptAt2x: clampedPixels / 2.0,
            ptAt3x: clampedPixels / 3.0,
            nearestTailwind: nearest
        )
    }

    public static func nearestTailwindToken(for pixels: Double) -> SpacingToken {
        let target = max(0.0, pixels)
        var best = tailwindScale[0]
        var bestDistance = abs(target - best.px)
        for entry in tailwindScale.dropFirst() {
            let d = abs(target - entry.px)
            if d < bestDistance {
                best = entry
                bestDistance = d
            }
        }
        return SpacingToken(
            token: best.token,
            pixels: best.px,
            rem: best.px / 16.0,
            deltaPixels: target - best.px
        )
    }

    private static func labPivot(_ t: Double) -> Double {
        let epsilon = 0.008856451679035631
        return t > epsilon ? cubeRoot(t) : (7.787037037037037 * t + 16.0 / 116.0)
    }

    private static func cubeRoot(_ x: Double) -> Double {
        x >= 0.0 ? pow(x, 1.0 / 3.0) : -pow(-x, 1.0 / 3.0)
    }
}
