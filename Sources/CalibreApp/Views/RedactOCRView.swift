import SwiftUI

struct RedactOCRView: View {
    @Bindable var state: CalibreState

    var body: some View {
        let document = state.currentOCRDocument

        VStack(spacing: 14) {
            // Top action toolbar.
            HStack(spacing: 10) {
                Picker("Style", selection: $state.redactionStyle) {
                    ForEach(RedactionStyle.allCases) { style in
                        Text(style.displayName).tag(style)
                    }
                }
                .pickerStyle(.segmented)
                .frame(maxWidth: 300)
                .onChange(of: state.redactionStyle) { _, _ in
                    state.renderRedactedPreview()
                }

                Toggle("Show Original", isOn: $state.showOriginalInRedact)
                    .font(.system(size: 11.5))
                    .toggleStyle(.switch)
                    .controlSize(.small)

                Spacer()

                Button {
                    state.runVisionOCR()
                } label: {
                    if state.isRunningOCR {
                        Label("Scanning…", systemImage: "hourglass")
                    } else {
                        Label("Run Vision OCR", systemImage: "text.viewfinder")
                    }
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .disabled(state.isRunningOCR || state.redactImage == nil)

                Button("Copy Clean PNG") { state.copyRedactedPNG() }
                    .buttonStyle(.bordered)
                    .controlSize(.small)

                Button("Save PNG") { state.saveRedactedPNG() }
                    .buttonStyle(.borderedProminent)
                    .tint(DesignTokens.opticalCyan)
                    .foregroundStyle(DesignTokens.obsidian)
                    .controlSize(.small)
            }

            // Preview + Inspector split.
            HStack(spacing: 14) {
                OpticalCard(padding: 0, background: DesignTokens.obsidian) {
                    redactCanvas
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)

                OpticalCard(padding: 14) {
                    VStack(alignment: .leading, spacing: 12) {
                        // Category filter pills.
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Text("DETECTED SECRETS")
                                    .font(DesignTokens.monoFont(size: 9.5, weight: .semibold))
                                    .foregroundStyle(DesignTokens.textMuted)
                                Spacer()
                                StatusPill(
                                    text: "\(state.findings.filter(\.isEnabled).count)/\(state.findings.count) MASKED",
                                    color: state.findings.isEmpty ? DesignTokens.emerald : DesignTokens.amberPip
                                )
                            }

                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 5) {
                                    ForEach(SecretCategory.allCases) { category in
                                        let enabled = state.enabledCategories.contains(category)
                                        Button {
                                            state.toggleCategory(category)
                                        } label: {
                                            Text(category.displayName)
                                                .font(.system(size: 10, weight: .semibold))
                                                .foregroundStyle(enabled ? DesignTokens.opticalCyan : DesignTokens.textMuted)
                                                .padding(.horizontal, 8)
                                                .padding(.vertical, 3)
                                                .background(
                                                    Capsule().fill(enabled ? DesignTokens.opticalCyan.opacity(0.14) : DesignTokens.elevatedSurface)
                                                )
                                                .overlay(
                                                    Capsule().strokeBorder(enabled ? DesignTokens.opticalCyan.opacity(0.45) : DesignTokens.hairline, lineWidth: 0.5)
                                                )
                                        }
                                        .buttonStyle(.plain)
                                    }
                                }
                            }
                        }

                        // Finding rows with per-item switches.
                        if state.findings.isEmpty {
                            Text("No secrets matched the enabled rules.")
                                .font(.system(size: 11.5))
                                .foregroundStyle(DesignTokens.textSecondary)
                                .padding(.vertical, 8)
                        } else {
                            ScrollView {
                                VStack(spacing: 6) {
                                    ForEach(state.findings) { finding in
                                        findingRow(finding)
                                    }
                                }
                            }
                            .frame(maxHeight: 195)
                        }

                        Divider().overlay(DesignTokens.hairline)

                        // OCR output panel.
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                Text("EXTRACTED TEXT")
                                    .font(DesignTokens.monoFont(size: 9.5, weight: .semibold))
                                    .foregroundStyle(DesignTokens.textMuted)
                                if document.isTabular {
                                    StatusPill(text: "\(document.detectedColumns) COLS", color: DesignTokens.prismIndigo)
                                }
                                Spacer()
                                Toggle("Scrub", isOn: $state.redactOutputText)
                                    .font(.system(size: 10.5))
                                    .toggleStyle(.checkbox)
                                    .controlSize(.small)
                            }

                            Picker("Layout", selection: $state.ocrMode) {
                                ForEach(OCRLayoutMode.allCases) { mode in
                                    Text(mode.displayName).tag(mode)
                                }
                            }
                            .pickerStyle(.menu)
                            .controlSize(.small)

                            ScrollView {
                                Text(document.formattedText.isEmpty ? "Run Vision OCR or load the sample card to inspect text." : document.formattedText)
                                    .font(DesignTokens.monoFont(size: 11))
                                    .foregroundStyle(DesignTokens.textPrimary)
                                    .textSelection(.enabled)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .padding(10)
                            }
                            .frame(maxHeight: .infinity)
                            .background(
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .fill(DesignTokens.obsidian)
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .strokeBorder(DesignTokens.hairline, lineWidth: 0.5)
                            )

                            Button {
                                state.copyOCRText()
                            } label: {
                                Label("Copy \(state.ocrMode.displayName)", systemImage: "doc.on.doc")
                                    .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(DesignTokens.prismIndigo)
                            .foregroundStyle(DesignTokens.obsidian)
                            .controlSize(.small)
                        }
                    }
                }
                .frame(width: 320)
            }
        }
        .padding(18)
    }

    @ViewBuilder
    private var redactCanvas: some View {
        let displayImage = state.showOriginalInRedact ? state.redactImage : (state.redactedPreview ?? state.redactImage)
        if let image = displayImage {
            GeometryReader { geo in
                let imgSize = CGSize(width: image.width, height: image.height)
                let padded = CGSize(width: max(0, geo.size.width - 24), height: max(0, geo.size.height - 24))
                let fit = aspectFitRect(imageSize: imgSize, in: padded)
                let offsetFit = fit.offsetBy(dx: 12, dy: 12)
                let sx = offsetFit.width / max(1, imgSize.width)
                let sy = offsetFit.height / max(1, imgSize.height)

                ZStack(alignment: .topLeading) {
                    CheckerboardBackdrop(tileSize: 12)
                    Image(decorative: image, scale: 1.0, orientation: .up)
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                        .frame(width: offsetFit.width, height: offsetFit.height)
                        .position(x: offsetFit.midX, y: offsetFit.midY)

                    // Highlight boxes around detected secrets (clickable to toggle!).
                    ForEach(state.findings) { finding in
                        let rx = offsetFit.minX + CGFloat(finding.rect.x) * sx
                        let ry = offsetFit.minY + CGFloat(finding.rect.y) * sy
                        let rw = max(6, CGFloat(finding.rect.width) * sx)
                        let rh = max(6, CGFloat(finding.rect.height) * sy)
                        RoundedRectangle(cornerRadius: 4, style: .continuous)
                            .strokeBorder(
                                finding.isEnabled ? DesignTokens.opticalCyan.opacity(state.showOriginalInRedact ? 0.9 : 0.45) : DesignTokens.textMuted.opacity(0.45),
                                style: StrokeStyle(lineWidth: 1.2, dash: finding.isEnabled ? [] : [4, 3])
                            )
                            .frame(width: rw, height: rh)
                            .position(x: rx + rw * 0.5, y: ry + rh * 0.5)
                            .onTapGesture {
                                state.toggleFinding(id: finding.id)
                            }
                            .help("Click to toggle redaction for \(finding.category.displayName)")
                    }

                    HStack {
                        StatusPill(
                            text: state.showOriginalInRedact ? "ORIGINAL PREVIEW" : "REDACTED · \(state.redactionStyle.displayName.uppercased())",
                            color: state.showOriginalInRedact ? DesignTokens.amberPip : DesignTokens.opticalCyan
                        )
                        Spacer()
                        Text(state.redactLabel)
                            .font(DesignTokens.monoFont(size: 10))
                            .foregroundStyle(DesignTokens.textSecondary)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(Capsule().fill(Color.black.opacity(0.65)))
                    }
                    .padding(12)
                }
            }
        } else {
            ContentUnavailableView("No Image Loaded", systemImage: "eye.slash")
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func findingRow(_ finding: RedactionFinding) -> some View {
        HStack(spacing: 8) {
            Image(systemName: finding.category.symbolName)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(finding.isEnabled ? DesignTokens.opticalCyan : DesignTokens.textMuted)
                .frame(width: 18)
            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 5) {
                    Text(finding.category.displayName)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(DesignTokens.textPrimary)
                    Text("\(Int((finding.confidence * 100).rounded()))%")
                        .font(DesignTokens.monoFont(size: 9.5))
                        .monospacedDigit()
                        .foregroundStyle(DesignTokens.textMuted)
                    if finding.entropy > 0 {
                        Text(String(format: "H:%.1f", finding.entropy))
                            .font(DesignTokens.monoFont(size: 9))
                            .monospacedDigit()
                            .foregroundStyle(DesignTokens.prismIndigo)
                    }
                }
                Text(finding.matchedPreview)
                    .font(DesignTokens.monoFont(size: 10))
                    .foregroundStyle(DesignTokens.textSecondary)
                    .lineLimit(1)
            }
            Spacer()
            Toggle("", isOn: Binding(
                get: { finding.isEnabled },
                set: { _ in state.toggleFinding(id: finding.id) }
            ))
            .labelsHidden()
            .toggleStyle(.switch)
            .controlSize(.mini)
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 6)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(DesignTokens.elevatedSurface.opacity(finding.isEnabled ? 0.9 : 0.45))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(finding.isEnabled ? DesignTokens.opticalCyan.opacity(0.28) : DesignTokens.hairline, lineWidth: 0.5)
        )
    }
}
