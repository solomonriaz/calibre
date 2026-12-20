import AppKit
import SwiftUI
import UniformTypeIdentifiers

struct ReferenceStageView: View {
    @Bindable var state: CalibreState
    @State private var isDropTargeted = false

    private let columns = [
        GridItem(.adaptive(minimum: 270, maximum: 380), spacing: 14)
    ]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                dropBar

                if state.references.isEmpty {
                    emptyState
                } else {
                    if !state.activePanelIDs.isEmpty {
                        activeLensBanner
                    }
                    LazyVGrid(columns: columns, spacing: 14) {
                        ForEach(state.references) { item in
                            ReferenceCardView(state: state, item: item)
                        }
                    }
                }
            }
            .padding(20)
        }
        .onDrop(of: [.fileURL, .png, .image], isTargeted: $isDropTargeted) { providers in
            handleDrop(providers: providers)
        }
    }

    private var dropBar: some View {
        HStack(spacing: 14) {
            ZStack {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(DesignTokens.opticalCyan.opacity(isDropTargeted ? 0.25 : 0.12))
                    .frame(width: 40, height: 40)
                Image(systemName: isDropTargeted ? "arrow.down.circle.fill" : "plus.rectangle.on.rectangle")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(DesignTokens.opticalCyan)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(isDropTargeted ? "Release to pin onto Reference Stage" : "Drop screenshots, Figma exports, or PDFs")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(DesignTokens.textPrimary)
                Text("Or paste with ⌘V, import a file, capture a region (⇧⌘1), or try the built-in sample UI pair.")
                    .font(.system(size: 11.5))
                    .foregroundStyle(DesignTokens.textSecondary)
            }
            Spacer()
            HStack(spacing: 8) {
                Button("Open…") { state.openFilePicker(to: .stage) }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                Button("Paste") { state.pasteImageFromClipboard(to: .stage) }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                Button("Pin Sample") {
                    if let sample = CaptureSynthesizer.makeSamplePair() {
                        state.pinImage(sample.imageA, title: "Sample Release Card", tag: "Sample")
                    }
                }
                .buttonStyle(.borderedProminent)
                .tint(DesignTokens.prismIndigo)
                .foregroundStyle(DesignTokens.obsidian)
                .controlSize(.small)
            }
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: DesignTokens.cornerRadius, style: .continuous)
                .fill(isDropTargeted ? DesignTokens.opticalCyan.opacity(0.08) : DesignTokens.cardSurface)
        )
        .overlay(
            RoundedRectangle(cornerRadius: DesignTokens.cornerRadius, style: .continuous)
                .strokeBorder(
                    isDropTargeted ? DesignTokens.opticalCyan : DesignTokens.hairline,
                    style: StrokeStyle(lineWidth: isDropTargeted ? 1.5 : 0.75, dash: isDropTargeted ? [6, 4] : [])
                )
        )
    }

    private var activeLensBanner: some View {
        HStack(spacing: 10) {
            StatusPill(
                text: "\(state.activePanelIDs.count) FLOATING",
                color: state.allGhostMode ? DesignTokens.amberPip : DesignTokens.opticalCyan,
                icon: state.allGhostMode ? "cursorarrow.click.badge.clock" : "macwindow.on.rectangle"
            )
            Text(state.allGhostMode ? "All lenses are click-through (Ghost Mode). Press ⌥⌘G to interact again." : "Hover any floating lens to tweak opacity, zoom, grid, or enable Ghost Mode.")
                .font(.system(size: 11.5))
                .foregroundStyle(DesignTokens.textSecondary)
            Spacer()
            Button(state.allGhostMode ? "Exit Ghost Mode" : "Ghost All") {
                state.toggleAllGhostMode()
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
            Button("Close All") {
                state.closeAllLenses()
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(DesignTokens.elevatedSurface)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(DesignTokens.hairline, lineWidth: 0.5)
        )
    }

    private var emptyState: some View {
        ContentUnavailableView {
            Label("Stage is Ready", systemImage: "macwindow.on.rectangle")
                .foregroundStyle(DesignTokens.textPrimary)
        } description: {
            Text("Pin design specs, simulator captures, or PDF pages to float above any app with Ghost Mode click-through. Your sample UI pair is already live in Blink-Diff, Redact & OCR, and Loupe.")
                .foregroundStyle(DesignTokens.textSecondary)
        } actions: {
            HStack(spacing: 10) {
                Button("Pin Sample Card") {
                    if let sample = CaptureSynthesizer.makeSamplePair() {
                        state.pinImage(sample.imageA, title: "Sample Baseline Card", tag: "Sample")
                        if let first = state.references.first {
                            state.toggleFloatingLens(for: first.id)
                        }
                    }
                }
                .buttonStyle(.borderedProminent)
                .tint(DesignTokens.opticalCyan)
                .foregroundStyle(DesignTokens.obsidian)

                Button("Open Blink-Diff") {
                    state.selectedSection = .diff
                }
                .buttonStyle(.bordered)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 70)
    }

    private func handleDrop(providers: [NSItemProvider]) -> Bool {
        var accepted = false
        for provider in providers {
            if provider.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) {
                accepted = true
                provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { item, _ in
                    let resolvedURL: URL?
                    if let url = item as? URL {
                        resolvedURL = url
                    } else if let data = item as? Data {
                        resolvedURL = URL(dataRepresentation: data, relativeTo: nil)
                    } else {
                        resolvedURL = nil
                    }
                    guard let url = resolvedURL, let image = ImageUtilities.loadImage(from: url) else { return }
                    let label = url.deletingPathExtension().lastPathComponent
                    Task { @MainActor in
                        state.pinImage(image, title: label, tag: "Drop")
                    }
                }
            } else if provider.hasItemConformingToTypeIdentifier(UTType.png.identifier) {
                accepted = true
                provider.loadDataRepresentation(forTypeIdentifier: UTType.png.identifier) { data, _ in
                    guard let data, let image = ImageUtilities.decodeImage(from: data) else { return }
                    Task { @MainActor in
                        state.pinImage(image, title: "Dropped PNG", tag: "Drop")
                    }
                }
            }
        }
        return accepted
    }
}

private struct ReferenceCardView: View {
    @Bindable var state: CalibreState
    let item: ReferenceItem

    private var isFloating: Bool {
        state.activePanelIDs.contains(item.id)
    }

    var body: some View {
        OpticalCard(
            padding: 12,
            borderColor: isFloating
                ? (item.isClickThrough ? DesignTokens.amberPip.opacity(0.6) : DesignTokens.opticalCyan.opacity(0.55))
                : DesignTokens.hairline
        ) {
            VStack(alignment: .leading, spacing: 10) {
                // Thumbnail preview.
                ZStack(alignment: .topLeading) {
                    CheckerboardBackdrop(tileSize: 10)
                    if let image = state.referenceImages[item.id] {
                        Image(decorative: image, scale: 1.0, orientation: .up)
                            .resizable()
                            .aspectRatio(contentMode: .fit)
                            .grayscale(item.isGrayscale ? 1.0 : 0.0)
                            .opacity(item.opacity)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    } else {
                        Image(systemName: "photo")
                            .foregroundStyle(DesignTokens.textMuted)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }

                    HStack {
                        StatusPill(
                            text: isFloating ? (item.isClickThrough ? "GHOST" : "FLOATING") : item.tag.uppercased(),
                            color: isFloating
                                ? (item.isClickThrough ? DesignTokens.amberPip : DesignTokens.opticalCyan)
                                : DesignTokens.prismIndigo
                        )
                        Spacer()
                        Text("\(item.pixelWidth)×\(item.pixelHeight)")
                            .font(DesignTokens.monoFont(size: 9.5))
                            .monospacedDigit()
                            .foregroundStyle(DesignTokens.textPrimary)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(Color.black.opacity(0.65)))
                    }
                    .padding(8)
                }
                .frame(height: 148)
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .strokeBorder(DesignTokens.hairline, lineWidth: 0.5)
                )

                // Title & opacity.
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text(item.title)
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(DesignTokens.textPrimary)
                            .lineLimit(1)
                        Spacer()
                        Menu {
                            Button("Send to Diff Image A") { state.sendReference(item, to: .diffA) }
                            Button("Send to Diff Image B") { state.sendReference(item, to: .diffB) }
                            Button("Send to Redact & OCR") { state.sendReference(item, to: .redact) }
                            Button("Send to Loupe & WCAG") { state.sendReference(item, to: .loupe) }
                            Divider()
                            Button("Copy PNG") {
                                if let img = state.referenceImages[item.id] {
                                    state.copyImageToPasteboard(img, label: item.title)
                                }
                            }
                            Button("Delete Reference", role: .destructive) {
                                state.deleteReference(id: item.id)
                            }
                        } label: {
                            Image(systemName: "ellipsis.circle")
                                .foregroundStyle(DesignTokens.textSecondary)
                        }
                        .menuStyle(.borderlessButton)
                        .frame(width: 22)
                    }

                    HStack(spacing: 8) {
                        Text("OPACITY")
                            .font(DesignTokens.monoFont(size: 9))
                            .foregroundStyle(DesignTokens.textMuted)
                        Slider(
                            value: Binding(
                                get: { item.opacity },
                                set: { newVal in
                                    var updated = item
                                    updated.opacity = newVal
                                    state.updateReference(updated)
                                }
                            ),
                            in: 0.1...1.0
                        )
                        .controlSize(.mini)
                        Text("\(Int((item.opacity * 100).rounded()))%")
                            .font(DesignTokens.monoFont(size: 10))
                            .monospacedDigit()
                            .foregroundStyle(DesignTokens.textSecondary)
                            .frame(width: 34, alignment: .trailing)
                    }
                }

                // Toggles & primary float button.
                HStack(spacing: 6) {
                    toggleChip(icon: "grid", active: item.showGrid, help: "Grid overlay") {
                        var updated = item
                        updated.showGrid.toggle()
                        state.updateReference(updated)
                    }
                    toggleChip(icon: "plus", active: item.showCrosshair, help: "Crosshair") {
                        var updated = item
                        updated.showCrosshair.toggle()
                        state.updateReference(updated)
                    }
                    toggleChip(icon: "circle.lefthalf.filled", active: item.isGrayscale, help: "Grayscale") {
                        var updated = item
                        updated.isGrayscale.toggle()
                        state.updateReference(updated)
                    }
                    toggleChip(
                        icon: "cursorarrow.click.badge.clock",
                        active: item.isClickThrough,
                        activeColor: DesignTokens.amberPip,
                        help: "Ghost Mode (click-through)"
                    ) {
                        var updated = item
                        updated.isClickThrough.toggle()
                        state.updateReference(updated)
                    }
                    Spacer()
                    Button {
                        state.toggleFloatingLens(for: item.id)
                    } label: {
                        Text(isFloating ? "Hide" : "Float")
                            .font(.system(size: 11.5, weight: .semibold))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 4)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(isFloating ? DesignTokens.elevatedSurface : DesignTokens.opticalCyan)
                    .foregroundStyle(isFloating ? DesignTokens.textPrimary : DesignTokens.obsidian)
                    .controlSize(.small)
                }
            }
        }
    }

    private func toggleChip(
        icon: String,
        active: Bool,
        activeColor: Color = DesignTokens.opticalCyan,
        help: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(active ? activeColor : DesignTokens.textSecondary)
                .frame(width: 24, height: 24)
                .background(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(active ? activeColor.opacity(0.16) : DesignTokens.elevatedSurface)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .strokeBorder(active ? activeColor.opacity(0.45) : DesignTokens.hairline, lineWidth: 0.5)
                )
        }
        .buttonStyle(.plain)
        .help(help)
    }
}
