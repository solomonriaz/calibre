import SwiftUI

struct LoupeContrastView: View {
    @Bindable var state: CalibreState

    var body: some View {
        let wcag = state.wcagReport
        let deltaE = state.deltaEValue

        VStack(spacing: 14) {
            // Toolbar.
            HStack(spacing: 10) {
                Picker("Target", selection: $state.activeSwatchTarget) {
                    ForEach(SwatchTarget.allCases) { target in
                        Text("Pick \(target.displayName)").tag(target)
                    }
                }
                .pickerStyle(.segmented)
                .frame(maxWidth: 260)

                Picker("Radius", selection: $state.sampleRadius) {
                    Text("1×1 px").tag(0)
                    Text("3×3 px").tag(1)
                    Text("7×7 px").tag(3)
                }
                .pickerStyle(.segmented)
                .frame(maxWidth: 210)

                Toggle("Ruler", isOn: $state.isRulerMode)
                    .toggleStyle(.button)
                    .controlSize(.small)
                    .tint(DesignTokens.opticalCyan)

                Spacer()

                Picker("Scale", selection: $state.loupeSourceScale) {
                    Text("@1x").tag(1.0)
                    Text("@2x").tag(2.0)
                    Text("@3x").tag(3.0)
                }
                .pickerStyle(.menu)
                .frame(width: 72)
                .controlSize(.small)

                Button("Swap FG/BG") { state.swapSwatches() }
                    .buttonStyle(.bordered)
                    .controlSize(.small)

                Button("Capture") { state.openCapturePicker(for: .loupe) }
                    .buttonStyle(.borderedProminent)
                    .tint(DesignTokens.opticalCyan)
                    .foregroundStyle(DesignTokens.obsidian)
                    .controlSize(.small)
            }

            HStack(spacing: 14) {
                OpticalCard(padding: 0, background: DesignTokens.obsidian) {
                    loupeCanvas
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)

                OpticalCard(padding: 14) {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 14) {
                            magnifierReticle
                            Divider().overlay(DesignTokens.hairline)
                            swatchPairSection
                            Divider().overlay(DesignTokens.hairline)
                            wcagSection(wcag: wcag, deltaE: deltaE)
                            Divider().overlay(DesignTokens.hairline)
                            formatCopySection
                            if let spacing = state.rulerSpacingReport {
                                Divider().overlay(DesignTokens.hairline)
                                spacingSection(spacing)
                            }
                        }
                    }
                }
                .frame(width: 310)
            }
        }
        .padding(18)
    }

    @ViewBuilder
    private var loupeCanvas: some View {
        if let image = state.loupeImage {
            GeometryReader { geo in
                let imgSize = CGSize(width: image.width, height: image.height)
                let padded = CGSize(width: max(0, geo.size.width - 24), height: max(0, geo.size.height - 24))
                let fit = aspectFitRect(imageSize: imgSize, in: padded).offsetBy(dx: 12, dy: 12)
                let sx = fit.width / max(1, imgSize.width)
                let sy = fit.height / max(1, imgSize.height)

                ZStack(alignment: .topLeading) {
                    CheckerboardBackdrop(tileSize: 12)
                    Image(decorative: image, scale: 1.0, orientation: .up)
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                        .frame(width: fit.width, height: fit.height)
                        .position(x: fit.midX, y: fit.midY)

                    // Spacing ruler overlay.
                    if let start = state.rulerStart, let end = state.rulerEnd {
                        let p1 = CGPoint(x: fit.minX + start.x * sx, y: fit.minY + start.y * sy)
                        let p2 = CGPoint(x: fit.minX + end.x * sx, y: fit.minY + end.y * sy)
                        Canvas { context, _ in
                            var path = Path()
                            path.move(to: p1)
                            path.addLine(to: p2)
                            context.stroke(path, with: .color(DesignTokens.opticalCyan), lineWidth: 1.75)

                            for pt in [p1, p2] {
                                let dot = CGRect(x: pt.x - 4, y: pt.y - 4, width: 8, height: 8)
                                context.fill(Path(ellipseIn: dot), with: .color(DesignTokens.amberPip))
                            }
                        }
                        .allowsHitTesting(false)

                        if let report = state.rulerSpacingReport {
                            StatusPill(
                                text: String(format: "%.0f px · tw-%@", report.pixels, report.nearestTailwind.token),
                                color: DesignTokens.opticalCyan
                            )
                            .position(x: (p1.x + p2.x) * 0.5, y: max(24, min(p1.y, p2.y) - 18))
                            .allowsHitTesting(false)
                        }
                    }

                    // Live floating crosshair badge.
                    if let px = state.cursorPixel, !state.isRulerMode {
                        let cx = fit.minX + (CGFloat(px.x) + 0.5) * sx
                        let cy = fit.minY + (CGFloat(px.y) + 0.5) * sy
                        Circle()
                            .strokeBorder(DesignTokens.amberPip, lineWidth: 1.25)
                            .frame(width: 14, height: 14)
                            .position(x: cx, y: cy)
                            .allowsHitTesting(false)
                    }

                    // Corner HUD status.
                    HStack {
                        StatusPill(
                            text: state.isRulerMode ? "DRAG TO MEASURE" : "CLICK TO SAMPLE \(state.activeSwatchTarget.displayName.uppercased())",
                            color: state.isRulerMode ? DesignTokens.amberPip : DesignTokens.opticalCyan
                        )
                        Spacer()
                        if let px = state.cursorPixel {
                            Text("X:\(px.x) Y:\(px.y)")
                                .font(DesignTokens.monoFont(size: 10))
                                .monospacedDigit()
                                .foregroundStyle(DesignTokens.textPrimary)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3)
                                .background(Capsule().fill(Color.black.opacity(0.68)))
                        }
                    }
                    .padding(12)
                }
                .contentShape(Rectangle())
                .onContinuousHover { phase in
                    switch phase {
                    case .active(let location):
                        guard !state.isRulerMode else { return }
                        if let pixel = pixelCoordinate(from: location, in: fit, imageSize: imgSize) {
                            state.sampleLoupe(atPixelX: pixel.x, y: pixel.y, commitToSwatch: false)
                        }
                    case .ended:
                        break
                    }
                }
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { value in
                            guard state.isRulerMode else { return }
                            if let startPx = pixelCoordinate(from: value.startLocation, in: fit, imageSize: imgSize),
                               let endPx = pixelCoordinate(from: value.location, in: fit, imageSize: imgSize) {
                                state.rulerStart = CGPoint(x: startPx.x, y: startPx.y)
                                state.rulerEnd = CGPoint(x: endPx.x, y: endPx.y)
                            }
                        }
                        .onEnded { value in
                            guard !state.isRulerMode else { return }
                            if let pixel = pixelCoordinate(from: value.location, in: fit, imageSize: imgSize) {
                                state.sampleLoupe(atPixelX: pixel.x, y: pixel.y, commitToSwatch: true)
                            }
                        }
                )
            }
        } else {
            ContentUnavailableView("Load an Image to Inspect Pixels", systemImage: "eyedropper.halffull")
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private var magnifierReticle: some View {
        HStack(spacing: 12) {
            ZStack {
                if let image = state.loupeImage, let px = state.cursorPixel {
                    let patchSize = 15.0
                    let cropRect = PixelRect(
                        x: max(0.0, Double(px.x) - 7.0),
                        y: max(0.0, Double(px.y) - 7.0),
                        width: min(Double(image.width), patchSize),
                        height: min(Double(image.height), patchSize)
                    )
                    if let patch = ImageUtilities.crop(image, to: cropRect) {
                        Image(decorative: patch, scale: 1.0, orientation: .up)
                            .resizable()
                            .interpolation(.none)
                            .frame(width: 72, height: 72)
                    } else {
                        state.sampledColor.swiftUIColor
                    }
                } else {
                    state.sampledColor.swiftUIColor
                }

                Rectangle()
                    .strokeBorder(DesignTokens.amberPip, lineWidth: 1.0)
                    .frame(width: 7, height: 7)
            }
            .frame(width: 72, height: 72)
            .clipShape(Circle())
            .overlay(Circle().strokeBorder(DesignTokens.opticalCyan.opacity(0.65), lineWidth: 1.2))

            VStack(alignment: .leading, spacing: 4) {
                Text("LIVE RETICLE")
                    .font(DesignTokens.monoFont(size: 9.5, weight: .semibold))
                    .foregroundStyle(DesignTokens.textMuted)
                Text(ColorMetrics.format(state.sampledColor, as: .hex))
                    .font(DesignTokens.monoFont(size: 16, weight: .bold))
                    .foregroundStyle(DesignTokens.textPrimary)
                Text(ColorMetrics.format(state.sampledColor, as: .rgb))
                    .font(DesignTokens.monoFont(size: 10.5))
                    .foregroundStyle(DesignTokens.textSecondary)
                if let px = state.cursorPixel {
                    Text("Pixel (\(px.x), \(px.y))")
                        .font(DesignTokens.monoFont(size: 10))
                        .monospacedDigit()
                        .foregroundStyle(DesignTokens.opticalCyan)
                }
            }
            Spacer()
        }
    }

    private var swatchPairSection: some View {
        HStack(spacing: 10) {
            swatchCard(title: "FOREGROUND", color: state.foregroundColor, target: .foreground)
            swatchCard(title: "BACKGROUND", color: state.backgroundColor, target: .background)
        }
    }

    private func swatchCard(title: String, color: RGBAColor, target: SwatchTarget) -> some View {
        let isActive = state.activeSwatchTarget == target
        return Button {
            state.activeSwatchTarget = target
        } label: {
            VStack(alignment: .leading, spacing: 6) {
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(color.swiftUIColor)
                    .frame(height: 36)
                    .overlay(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .strokeBorder(DesignTokens.hairlineStrong, lineWidth: 0.5)
                    )
                Text(title)
                    .font(DesignTokens.monoFont(size: 9, weight: .semibold))
                    .foregroundStyle(isActive ? DesignTokens.opticalCyan : DesignTokens.textMuted)
                Text(ColorMetrics.format(color, as: .hex))
                    .font(DesignTokens.monoFont(size: 11.5, weight: .semibold))
                    .foregroundStyle(DesignTokens.textPrimary)
            }
            .padding(8)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(DesignTokens.elevatedSurface)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .strokeBorder(isActive ? DesignTokens.opticalCyan.opacity(0.65) : DesignTokens.hairline, lineWidth: isActive ? 1.0 : 0.5)
            )
        }
        .buttonStyle(.plain)
    }

    private func wcagSection(wcag: WCAGReport, deltaE: Double) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("WCAG 2.1 CONTRAST")
                    .font(DesignTokens.monoFont(size: 9.5, weight: .semibold))
                    .foregroundStyle(DesignTokens.textMuted)
                Spacer()
                StatusPill(
                    text: wcag.level.rawValue.uppercased(),
                    color: wcag.normalTextAA ? DesignTokens.emerald : (wcag.largeTextAA ? DesignTokens.amberPip : DesignTokens.crimson)
                )
            }

            // Live typography preview chip.
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Aa Bb 0123")
                        .font(.system(size: 20, weight: .bold))
                        .foregroundStyle(state.foregroundColor.swiftUIColor)
                    Text("Sample UI body text preview")
                        .font(.system(size: 11))
                        .foregroundStyle(state.foregroundColor.swiftUIColor)
                }
                Spacer()
                Text(wcag.formattedRatio)
                    .font(DesignTokens.monoFont(size: 20, weight: .bold))
                    .monospacedDigit()
                    .foregroundStyle(state.foregroundColor.swiftUIColor)
            }
            .padding(12)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(state.backgroundColor.swiftUIColor)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .strokeBorder(DesignTokens.hairlineStrong, lineWidth: 0.5)
            )

            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 6) {
                badgeRow("Normal AA", pass: wcag.normalTextAA, threshold: "4.5:1")
                badgeRow("Normal AAA", pass: wcag.normalTextAAA, threshold: "7.0:1")
                badgeRow("Large AA", pass: wcag.largeTextAA, threshold: "3.0:1")
                badgeRow("UI Comp AA", pass: wcag.uiComponentAA, threshold: "3.0:1")
            }

            HStack {
                Text("CIE76 ΔE")
                    .font(DesignTokens.monoFont(size: 10))
                    .foregroundStyle(DesignTokens.textMuted)
                Spacer()
                Text(String(format: "%.2f · %@", deltaE, ColorMetrics.deltaEDescription(deltaE)))
                    .font(DesignTokens.monoFont(size: 10.5, weight: .semibold))
                    .monospacedDigit()
                    .foregroundStyle(DesignTokens.prismIndigo)
            }
        }
    }

    private func badgeRow(_ label: String, pass: Bool, threshold: String) -> some View {
        HStack(spacing: 4) {
            Image(systemName: pass ? "checkmark.circle.fill" : "xmark.circle.fill")
                .font(.system(size: 10))
                .foregroundStyle(pass ? DesignTokens.emerald : DesignTokens.crimson)
            Text(label)
                .font(.system(size: 10.5, weight: .medium))
                .foregroundStyle(DesignTokens.textPrimary)
            Spacer()
            Text(threshold)
                .font(DesignTokens.monoFont(size: 9))
                .foregroundStyle(DesignTokens.textMuted)
        }
        .padding(.horizontal, 7)
        .padding(.vertical, 5)
        .background(RoundedRectangle(cornerRadius: 6).fill(DesignTokens.elevatedSurface))
    }

    private var formatCopySection: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("COPY FORMAT (\(state.activeSwatchTarget.displayName.uppercased()))")
                .font(DesignTokens.monoFont(size: 9.5, weight: .semibold))
                .foregroundStyle(DesignTokens.textMuted)

            let color = state.activeSwatchTarget == .foreground ? state.foregroundColor : state.backgroundColor
            ForEach(ColorFormat.allCases) { format in
                let formatted = ColorMetrics.format(color, as: format)
                Button {
                    state.copyFormattedColor(color, format: format)
                } label: {
                    HStack {
                        Text(format.label)
                            .font(DesignTokens.monoFont(size: 10, weight: .semibold))
                            .foregroundStyle(DesignTokens.opticalCyan)
                            .frame(width: 52, alignment: .leading)
                        Text(formatted)
                            .font(DesignTokens.monoFont(size: 10.5))
                            .foregroundStyle(DesignTokens.textPrimary)
                            .lineLimit(1)
                            .truncationMode(.middle)
                        Spacer()
                        Image(systemName: "doc.on.doc")
                            .font(.system(size: 10))
                            .foregroundStyle(DesignTokens.textMuted)
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
                    .background(RoundedRectangle(cornerRadius: 6).fill(DesignTokens.elevatedSurface.opacity(0.8)))
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func spacingSection(_ spacing: SpacingReport) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("RULER SPACING")
                    .font(DesignTokens.monoFont(size: 9.5, weight: .semibold))
                    .foregroundStyle(DesignTokens.textMuted)
                Spacer()
                Button("Clear") {
                    state.rulerStart = nil
                    state.rulerEnd = nil
                }
                .font(.system(size: 10))
                .buttonStyle(.plain)
                .foregroundStyle(DesignTokens.opticalCyan)
            }

            HStack(spacing: 6) {
                MetricTile(label: "Pixels", value: String(format: "%.1f", spacing.pixels), accent: DesignTokens.opticalCyan)
                MetricTile(label: "Tailwind", value: "p-\(spacing.nearestTailwind.token)", accent: DesignTokens.prismIndigo, subtitle: String(format: "%.2f rem", spacing.nearestTailwind.rem))
            }
            Text(String(format: "@1x: %.1fpt · @2x: %.1fpt · @3x: %.1fpt", spacing.ptAt1x, spacing.ptAt2x, spacing.ptAt3x))
                .font(DesignTokens.monoFont(size: 10))
                .monospacedDigit()
                .foregroundStyle(DesignTokens.textSecondary)
        }
    }

    private func pixelCoordinate(from location: CGPoint, in fit: CGRect, imageSize: CGSize) -> (x: Int, y: Int)? {
        guard fit.width > 0, fit.height > 0, fit.contains(location) else { return nil }
        let fx = (location.x - fit.minX) / fit.width
        let fy = (location.y - fit.minY) / fit.height
        let px = min(Int(imageSize.width) - 1, max(0, Int((fx * imageSize.width).rounded(.down))))
        let py = min(Int(imageSize.height) - 1, max(0, Int((fy * imageSize.height).rounded(.down))))
        return (px, py)
    }
}
