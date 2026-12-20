import AppKit
import SwiftUI

enum DesignTokens {
    static let opticalCyan = Color(red: 0x38 / 255.0, green: 0xBD / 255.0, blue: 0xF8 / 255.0)
    static let prismIndigo = Color(red: 0x81 / 255.0, green: 0x8C / 255.0, blue: 0xF8 / 255.0)
    static let amberPip = Color(red: 0xF5 / 255.0, green: 0x9E / 255.0, blue: 0x0B / 255.0)
    static let emerald = Color(red: 0x10 / 255.0, green: 0xB9 / 255.0, blue: 0x81 / 255.0)
    static let crimson = Color(red: 0xF4 / 255.0, green: 0x3F / 255.0, blue: 0x5E / 255.0)

    static let obsidian = Color(red: 0x09 / 255.0, green: 0x09 / 255.0, blue: 0x0B / 255.0)
    static let stageBackground = Color(red: 0x0B / 255.0, green: 0x0D / 255.0, blue: 0x11 / 255.0)
    static let cardSurface = Color(red: 0x12 / 255.0, green: 0x15 / 255.0, blue: 0x1C / 255.0)
    static let elevatedSurface = Color(red: 0x18 / 255.0, green: 0x1C / 255.0, blue: 0x26 / 255.0)
    static let hairline = Color.white.opacity(0.09)
    static let hairlineStrong = Color.white.opacity(0.16)

    static let textPrimary = Color(red: 0.94, green: 0.96, blue: 0.99)
    static let textSecondary = Color(red: 0.62, green: 0.68, blue: 0.78)
    static let textMuted = Color(red: 0.45, green: 0.51, blue: 0.61)

    static let cornerRadius: CGFloat = 12
    static let smallCornerRadius: CGFloat = 8

    static func monoFont(size: CGFloat = 12, weight: Font.Weight = .medium) -> Font {
        .system(size: size, weight: weight, design: .monospaced)
    }

    static var accentGradient: LinearGradient {
        LinearGradient(
            colors: [opticalCyan, prismIndigo],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }
}

extension RGBAColor {
    var swiftUIColor: Color {
        Color(red: r, green: g, blue: b, opacity: a)
    }

    var nsColor: NSColor {
        NSColor(srgbRed: CGFloat(r), green: CGFloat(g), blue: CGFloat(b), alpha: CGFloat(a))
    }
}

extension LensBlendMode {
    var swiftUIBlendMode: BlendMode {
        switch self {
        case .normal: return .normal
        case .difference: return .difference
        case .multiply: return .multiply
        case .screen: return .screen
        }
    }
}

struct OpticalCard<Content: View>: View {
    var padding: CGFloat = 14
    var background: Color = DesignTokens.cardSurface
    var borderColor: Color = DesignTokens.hairline
    @ViewBuilder var content: () -> Content

    var body: some View {
        content()
            .padding(padding)
            .background(
                RoundedRectangle(cornerRadius: DesignTokens.cornerRadius, style: .continuous)
                    .fill(background)
            )
            .overlay(
                RoundedRectangle(cornerRadius: DesignTokens.cornerRadius, style: .continuous)
                    .strokeBorder(borderColor, lineWidth: 0.5)
            )
    }
}

struct StatusPill: View {
    let text: String
    var color: Color = DesignTokens.opticalCyan
    var icon: String? = nil

    var body: some View {
        HStack(spacing: 5) {
            if let icon {
                Image(systemName: icon)
                    .font(.system(size: 10, weight: .semibold))
            }
            Text(text)
                .font(.system(size: 11, weight: .semibold, design: .monospaced))
                .monospacedDigit()
                .lineLimit(1)
        }
        .foregroundStyle(color)
        .padding(.horizontal, 8)
        .padding(.vertical, 3)
        .background(
            Capsule(style: .continuous)
                .fill(color.opacity(0.14))
        )
        .overlay(
            Capsule(style: .continuous)
                .strokeBorder(color.opacity(0.35), lineWidth: 0.5)
        )
    }
}

struct MetricTile: View {
    let label: String
    let value: String
    var accent: Color = DesignTokens.textPrimary
    var subtitle: String? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(label.uppercased())
                .font(.system(size: 9.5, weight: .semibold, design: .monospaced))
                .foregroundStyle(DesignTokens.textMuted)
                .tracking(0.8)
            Text(value)
                .font(.system(size: 17, weight: .semibold, design: .monospaced))
                .monospacedDigit()
                .foregroundStyle(accent)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
            if let subtitle {
                Text(subtitle)
                    .font(.system(size: 10, weight: .regular))
                    .foregroundStyle(DesignTokens.textSecondary)
                    .lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .background(
            RoundedRectangle(cornerRadius: DesignTokens.smallCornerRadius, style: .continuous)
                .fill(DesignTokens.elevatedSurface.opacity(0.75))
        )
        .overlay(
            RoundedRectangle(cornerRadius: DesignTokens.smallCornerRadius, style: .continuous)
                .strokeBorder(DesignTokens.hairline, lineWidth: 0.5)
        )
    }
}

/// Subtle dark checkerboard canvas so alpha transparency stays legible in previews.
struct CheckerboardBackdrop: View {
    var tileSize: CGFloat = 12

    var body: some View {
        Canvas { context, size in
            context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(Color(red: 0.06, green: 0.07, blue: 0.09)))
            let altColor = Color.white.opacity(0.03)
            let cols = Int(ceil(size.width / tileSize))
            let rows = Int(ceil(size.height / tileSize))
            for row in 0..<rows {
                for col in 0..<cols where (row + col).isMultiple(of: 2) {
                    let rect = CGRect(
                        x: CGFloat(col) * tileSize,
                        y: CGFloat(row) * tileSize,
                        width: tileSize,
                        height: tileSize
                    )
                    context.fill(Path(rect), with: .color(altColor))
                }
            }
        }
    }
}

/// Computes the aspect-fitted image rectangle inside a container frame.
func aspectFitRect(imageSize: CGSize, in containerSize: CGSize) -> CGRect {
    guard imageSize.width > 0, imageSize.height > 0,
          containerSize.width > 0, containerSize.height > 0 else {
        return .zero
    }
    let scale = min(containerSize.width / imageSize.width, containerSize.height / imageSize.height)
    let w = imageSize.width * scale
    let h = imageSize.height * scale
    let x = (containerSize.width - w) * 0.5
    let y = (containerSize.height - h) * 0.5
    return CGRect(x: x, y: y, width: w, height: h)
}
