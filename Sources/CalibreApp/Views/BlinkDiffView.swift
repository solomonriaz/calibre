import SwiftUI

struct BlinkDiffView: View {
    @Bindable var state: CalibreState

    var body: some View {
        VStack(spacing: 14) {
            // Mode & capture toolbar.
            HStack(spacing: 10) {
                Picker("Mode", selection: $state.diffMode) {
                    ForEach(DiffDisplayMode.allCases) { mode in
                        Text(mode.displayName).tag(mode)
                    }
                }
                .pickerStyle(.segmented)
                .frame(maxWidth: 340)

                Spacer()

                Button("Load Sample Pair") {
                    state.loadSamplePairAndOpenDiff()
                }
                .buttonStyle(.bordered)
                .controlSize(.small)

                Button("Capture A") { state.openCapturePicker(for: .diffA) }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                Button("Capture B") { state.openCapturePicker(for: .diffB) }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                Button("Swap") { state.swapDiffImages() }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                Button("Export PNG") { state.exportDiffPNG() }
                    .buttonStyle(.borderedProminent)
                    .tint(DesignTokens.opticalCyan)
                    .foregroundStyle(DesignTokens.obsidian)
                    .controlSize(.small)
            }

            // Live metrics strip.
            if let result = state.diffResult {
                HStack(spacing: 10) {
                    MetricTile(
                        label: "SSIM Match",
                        value: String(format: "%.2f%%", result.structuralSimilarity * 100.0),
                        accent: result.structuralSimilarity > 0.995 ? DesignTokens.emerald : DesignTokens.opticalCyan,
                        subtitle: result.dimensionsMatched ? "\(result.width)×\(result.height)" : "Size mismatch"
                    )
                    MetricTile(
                        label: "Changed Pixels",
                        value: String(format: "%.2f%%", result.changedPercentage),
                        accent: result.changedPixelCount == 0 ? DesignTokens.emerald : DesignTokens.prismIndigo,
                        subtitle: "\(result.changedPixelCount) px delta"
                    )
                    MetricTile(
                        label: "Regions",
                        value: "\(result.regions.count)",
                        accent: result.regions.isEmpty ? DesignTokens.textSecondary : DesignTokens.amberPip,
                        subtitle: "Threshold \(state.pixelThreshold)"
                    )
                    MetricTile(
                        label: "Suggested Shift",
                        value: "(\(result.bestOffset.dx), \(result.bestOffset.dy))",
                        accent: (result.bestOffset.dx == 0 && result.bestOffset.dy == 0) ? DesignTokens.emerald : DesignTokens.amberPip,
                        subtitle: "Current nudge (\(state.nudgeOffset.dx), \(state.nudgeOffset.dy))"
                    )
                }
            }

            // Main diff stage.
            HStack(spacing: 14) {
                OpticalCard(padding: 0, background: DesignTokens.obsidian) {
                    diffCanvas
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)

                // Right-hand optical control inspector.
                OpticalCard(padding: 14) {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 16) {
                            sourceLabelSection
                            Divider().overlay(DesignTokens.hairline)
                            modeSpecificControls
                            Divider().overlay(DesignTokens.hairline)
                            alignmentSection
                            Divider().overlay(DesignTokens.hairline)
                            regionsSection
                        }
                    }
                }
                .frame(width: 256)
            }
        }
        .padding(18)
        .onDisappear {
            state.stopBlinking()
        }
    }

    @ViewBuilder
    private var diffCanvas: some View {
        if let imageA = state.diffImageA, let imageB = state.diffImageB {
            GeometryReader { geo in
                let canvasSize = geo.size
                let baseSize = CGSize(
                    width: max(imageA.width, imageB.width),
                    height: max(imageA.height, imageB.height)
                )
                let rawFit = aspectFitRect(imageSize: baseSize, in: canvasSize.insetBy(dx: 16, dy: 16))
                let fit = rawFit.offsetBy(dx: 16, dy: 16)
                let scaleX = fit.width / max(1, baseSize.width)
                let scaleY = fit.height / max(1, baseSize.height)

                ZStack(alignment: .topLeading) {
                    CheckerboardBackdrop(tileSize: 12)

                    switch state.diffMode {
                    case .blink:
                        let activeImage = state.showingB ? imageB : imageA
                        let shiftX = state.showingB ? CGFloat(state.nudgeOffset.dx) * scaleX : 0
                        let shiftY = state.showingB ? CGFloat(state.nudgeOffset.dy) * scaleY : 0
                        Image(decorative: activeImage, scale: 1.0, orientation: .up)
                            .resizable()
                            .aspectRatio(contentMode: .fit)
                            .frame(width: fit.width, height: fit.height)
                            .position(x: fit.midX + shiftX, y: fit.midY + shiftY)

                        HStack(spacing: 6) {
                            StatusPill(
                                text: state.showingB ? "B · \(state.diffLabelB)" : "A · \(state.diffLabelA)",
                                color: state.showingB ? DesignTokens.prismIndigo : DesignTokens.opticalCyan
                            )
                            if state.isBlinking {
                                StatusPill(text: String(format: "%.1f Hz", state.blinkHz), color: DesignTokens.amberPip)
                            }
                        }
                        .padding(12)

                    case .splitWipe:
                        ZStack {
                            Image(decorative: imageB, scale: 1.0, orientation: .up)
                                .resizable()
                                .aspectRatio(contentMode: .fit)
                                .frame(width: fit.width, height: fit.height)
                                .offset(x: CGFloat(state.nudgeOffset.dx) * scaleX, y: CGFloat(state.nudgeOffset.dy) * scaleY)

                            Image(decorative: imageA, scale: 1.0, orientation: .up)
                                .resizable()
                                .aspectRatio(contentMode: .fit)
                                .frame(width: fit.width, height: fit.height)
                                .mask(alignment: .leading) {
                                    Rectangle()
                                        .frame(width: max(0, fit.width * CGFloat(state.splitPosition)))
                                }
                        }
                        .position(x: fit.midX, y: fit.midY)

                        let dividerX = fit.minX + fit.width * CGFloat(state.splitPosition)
                        Rectangle()
                            .fill(DesignTokens.opticalCyan)
                            .frame(width: 1.5, height: fit.height)
                            .position(x: dividerX, y: fit.midY)
                            .shadow(color: DesignTokens.opticalCyan.opacity(0.6), radius: 4)

                        Circle()
                            .fill(DesignTokens.obsidian)
                            .frame(width: 24, height: 24)
                            .overlay(
                                Circle().strokeBorder(DesignTokens.opticalCyan, lineWidth: 1.5)
                            )
                            .overlay(
                                Image(systemName: "arrow.left.and.right")
                                    .font(.system(size: 10, weight: .bold))
                                    .foregroundStyle(DesignTokens.opticalCyan)
                            )
                            .position(x: dividerX, y: fit.midY)
                            .gesture(
                                DragGesture(minimumDistance: 0)
                                    .onChanged { value in
                                        let fraction = (value.location.x - fit.minX) / max(1, fit.width)
                                        state.splitPosition = min(max(Double(fraction), 0.0), 1.0)
                                    }
                            )

                    case .heatmap:
                        if let heatmap = state.diffResult?.heatmap {
                            Image(decorative: heatmap, scale: 1.0, orientation: .up)
                                .resizable()
                                .aspectRatio(contentMode: .fit)
                                .frame(width: fit.width, height: fit.height)
                                .position(x: fit.midX, y: fit.midY)
                        } else {
                            ProgressView("Computing heatmap…")
                                .position(x: canvasSize.width * 0.5, y: canvasSize.height * 0.5)
                        }

                    case .overlay:
                        ZStack {
                            Image(decorative: imageA, scale: 1.0, orientation: .up)
                                .resizable()
                                .aspectRatio(contentMode: .fit)
                                .frame(width: fit.width, height: fit.height)
                            Image(decorative: imageB, scale: 1.0, orientation: .up)
                                .resizable()
                                .aspectRatio(contentMode: .fit)
                                .frame(width: fit.width, height: fit.height)
                                .opacity(state.overlayOpacity)
                                .offset(x: CGFloat(state.nudgeOffset.dx) * scaleX, y: CGFloat(state.nudgeOffset.dy) * scaleY)
                        }
                        .position(x: fit.midX, y: fit.midY)
                    }

                    // Connected-component bounding boxes.
                    if state.showDiffBoxes, let regions = state.diffResult?.regions, !regions.isEmpty {
                        ForEach(regions) { region in
                            let bx = fit.minX + CGFloat(region.rect.x) * scaleX
                            let by = fit.minY + CGFloat(region.rect.y) * scaleY
                            let bw = max(4, CGFloat(region.rect.width) * scaleX)
                            let bh = max(4, CGFloat(region.rect.height) * scaleY)
                            RoundedRectangle(cornerRadius: 3, style: .continuous)
                                .strokeBorder(DesignTokens.amberPip.opacity(0.85), lineWidth: 1.2)
                                .frame(width: bw, height: bh)
                                .position(x: bx + bw * 0.5, y: by + bh * 0.5)
                                .allowsHitTesting(false)
                        }
                    }
                }
            }
        } else {
            ContentUnavailableView {
                Label("Load Two Images to Compare", systemImage: "square.split.2x1")
            } description: {
                Text("Select Baseline A and Candidate B or load the built-in sample UI pair.")
            } actions: {
                Button("Load Sample Pair") { state.loadSamplePairAndOpenDiff() }
                    .buttonStyle(.borderedProminent)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private var sourceLabelSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("SOURCES")
                .font(DesignTokens.monoFont(size: 9.5, weight: .semibold))
                .foregroundStyle(DesignTokens.textMuted)
            HStack {
                StatusPill(text: "A", color: DesignTokens.opticalCyan)
                Text(state.diffLabelA).font(.system(size: 11.5)).foregroundStyle(DesignTokens.textPrimary).lineLimit(1)
            }
            HStack {
                StatusPill(text: "B", color: DesignTokens.prismIndigo)
                Text(state.diffLabelB).font(.system(size: 11.5)).foregroundStyle(DesignTokens.textPrimary).lineLimit(1)
            }
        }
    }

    @ViewBuilder
    private var modeSpecificControls: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("INSPECTION")
                .font(DesignTokens.monoFont(size: 9.5, weight: .semibold))
                .foregroundStyle(DesignTokens.textMuted)

            if state.diffMode == .blink {
                HStack(spacing: 8) {
                    Button {
                        state.toggleBlinking()
                    } label: {
                        Label(state.isBlinking ? "Stop" : "Blink", systemImage: state.isBlinking ? "pause.fill" : "play.fill")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(state.isBlinking ? DesignTokens.amberPip : DesignTokens.opticalCyan)
                    .foregroundStyle(DesignTokens.obsidian)
                    .controlSize(.small)

                    Button("Flip A/B") {
                        state.showingB.toggle()
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .keyboardShortcut(state.isCommandPalettePresented ? nil : KeyboardShortcut(.space, modifiers: []))
                }

                VStack(alignment: .leading, spacing: 3) {
                    HStack {
                        Text("Frequency")
                            .font(.system(size: 11))
                            .foregroundStyle(DesignTokens.textSecondary)
                        Spacer()
                        Text(String(format: "%.1f Hz", state.blinkHz))
                            .font(DesignTokens.monoFont(size: 11))
                            .monospacedDigit()
                            .foregroundStyle(DesignTokens.opticalCyan)
                    }
                    Slider(
                        value: Binding(
                            get: { state.blinkHz },
                            set: { state.updateBlinkFrequency($0) }
                        ),
                        in: 0.5...6.0,
                        step: 0.5
                    )
                    .controlSize(.small)
                }
            } else if state.diffMode == .splitWipe {
                VStack(alignment: .leading, spacing: 3) {
                    HStack {
                        Text("Split Divider")
                            .font(.system(size: 11))
                            .foregroundStyle(DesignTokens.textSecondary)
                        Spacer()
                        Text("\(Int((state.splitPosition * 100).rounded()))%")
                            .font(DesignTokens.monoFont(size: 11))
                            .monospacedDigit()
                    }
                    Slider(value: $state.splitPosition, in: 0...1)
                        .controlSize(.small)
                }
            } else if state.diffMode == .overlay {
                VStack(alignment: .leading, spacing: 3) {
                    HStack {
                        Text("Candidate Opacity")
                            .font(.system(size: 11))
                            .foregroundStyle(DesignTokens.textSecondary)
                        Spacer()
                        Text("\(Int((state.overlayOpacity * 100).rounded()))%")
                            .font(DesignTokens.monoFont(size: 11))
                            .monospacedDigit()
                    }
                    Slider(value: $state.overlayOpacity, in: 0...1)
                        .controlSize(.small)
                }
            }

            VStack(alignment: .leading, spacing: 3) {
                HStack {
                    Text("Pixel Threshold")
                        .font(.system(size: 11))
                        .foregroundStyle(DesignTokens.textSecondary)
                    Spacer()
                    Text("\(state.pixelThreshold)")
                        .font(DesignTokens.monoFont(size: 11))
                        .monospacedDigit()
                }
                Slider(
                    value: Binding(
                        get: { Double(state.pixelThreshold) },
                        set: { state.pixelThreshold = Int($0.rounded()) }
                    ),
                    in: 0...60,
                    step: 1
                )
                .controlSize(.small)
                .onChange(of: state.pixelThreshold) { _, _ in
                    state.recomputeDiff()
                }
            }

            Toggle("Show Region Boxes", isOn: $state.showDiffBoxes)
                .font(.system(size: 11.5))
                .toggleStyle(.switch)
                .controlSize(.small)
        }
    }

    private var alignmentSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("1PX ALIGNMENT")
                    .font(DesignTokens.monoFont(size: 9.5, weight: .semibold))
                    .foregroundStyle(DesignTokens.textMuted)
                Spacer()
                Text("dx:\(state.nudgeOffset.dx) dy:\(state.nudgeOffset.dy)")
                    .font(DesignTokens.monoFont(size: 10))
                    .monospacedDigit()
                    .foregroundStyle(DesignTokens.opticalCyan)
            }

            HStack {
                Spacer()
                VStack(spacing: 4) {
                    nudgeButton("chevron.up") { state.nudgeDiff(dx: 0, dy: -1) }
                    HStack(spacing: 4) {
                        nudgeButton("chevron.left") { state.nudgeDiff(dx: -1, dy: 0) }
                        nudgeButton("dot.circle") { state.resetDiffOffset() }
                        nudgeButton("chevron.right") { state.nudgeDiff(dx: 1, dy: 0) }
                    }
                    nudgeButton("chevron.down") { state.nudgeDiff(dx: 0, dy: 1) }
                }
                Spacer()
            }

            Button {
                state.autoAlignDiff()
            } label: {
                Label("Auto-Align Offset", systemImage: "scope")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
        }
    }

    private func nudgeButton(_ icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 11, weight: .semibold))
                .frame(width: 28, height: 26)
        }
        .buttonStyle(.bordered)
        .controlSize(.small)
    }

    private var regionsSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("CHANGED REGIONS")
                .font(DesignTokens.monoFont(size: 9.5, weight: .semibold))
                .foregroundStyle(DesignTokens.textMuted)

            let regions = state.diffResult?.regions ?? []
            if regions.isEmpty {
                Text("No pixel drift above threshold.")
                    .font(.system(size: 11))
                    .foregroundStyle(DesignTokens.textSecondary)
            } else {
                ForEach(Array(regions.prefix(8).enumerated()), id: \.element.id) { idx, region in
                    HStack {
                        Text("#\(idx + 1)")
                            .font(DesignTokens.monoFont(size: 10, weight: .semibold))
                            .foregroundStyle(DesignTokens.amberPip)
                        Text("\(Int(region.rect.width))×\(Int(region.rect.height))")
                            .font(DesignTokens.monoFont(size: 10.5))
                            .monospacedDigit()
                            .foregroundStyle(DesignTokens.textPrimary)
                        Spacer()
                        Text("\(region.changedPixels) px")
                            .font(DesignTokens.monoFont(size: 10))
                            .monospacedDigit()
                            .foregroundStyle(DesignTokens.textSecondary)
                    }
                    .padding(.vertical, 2)
                }
            }
        }
    }
}

private extension CGSize {
    func insetBy(dx: CGFloat, dy: CGFloat) -> CGSize {
        CGSize(width: max(0, width - dx * 2), height: max(0, height - dy * 2))
    }
}
