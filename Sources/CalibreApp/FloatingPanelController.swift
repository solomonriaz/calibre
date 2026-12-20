import AppKit
import Observation
import SwiftUI

final class FloatingLensPanel: NSPanel {
    override var canBecomeKey: Bool {
        !ignoresMouseEvents
    }

    override var canBecomeMain: Bool {
        false
    }
}

@MainActor
@Observable
final class FloatingLensState {
    var item: ReferenceItem
    var image: CGImage
    var onUpdate: (ReferenceItem) -> Void
    var onCopyPNG: (CGImage) -> Void
    var onClose: (UUID) -> Void

    init(
        item: ReferenceItem,
        image: CGImage,
        onUpdate: @escaping (ReferenceItem) -> Void,
        onCopyPNG: @escaping (CGImage) -> Void,
        onClose: @escaping (UUID) -> Void
    ) {
        self.item = item
        self.image = image
        self.onUpdate = onUpdate
        self.onCopyPNG = onCopyPNG
        self.onClose = onClose
    }

    func mutate(_ transform: (inout ReferenceItem) -> Void) {
        var next = item
        transform(&next)
        next.sanitize()
        item = next
        onUpdate(next)
    }
}

struct FloatingLensView: View {
    var lensState: FloatingLensState
    @State private var isHovering = false

    private var displayWidth: CGFloat {
        let baseW = CGFloat(max(120, lensState.image.width))
        let maxInitial: CGFloat = 680
        let normalizedScale = min(1.0, maxInitial / baseW)
        return max(120, baseW * normalizedScale * CGFloat(lensState.item.zoom))
    }

    private var displayHeight: CGFloat {
        let ratio = CGFloat(lensState.image.height) / max(1.0, CGFloat(lensState.image.width))
        return max(90, displayWidth * ratio)
    }

    var body: some View {
        ZStack {
            Image(decorative: lensState.image, scale: 1.0, orientation: .up)
                .resizable()
                .interpolation(lensState.item.zoom > 1.75 ? .none : .high)
                .aspectRatio(contentMode: .fit)
                .grayscale(lensState.item.isGrayscale ? 1.0 : 0.0)
                .blendMode(lensState.item.blendMode.swiftUIBlendMode)
                .opacity(lensState.item.opacity)

            if lensState.item.showGrid {
                Canvas { context, size in
                    let step = CGFloat(max(4, lensState.item.gridStep))
                    var path = Path()
                    var x: CGFloat = step
                    while x < size.width {
                        path.move(to: CGPoint(x: x, y: 0))
                        path.addLine(to: CGPoint(x: x, y: size.height))
                        x += step
                    }
                    var y: CGFloat = step
                    while y < size.height {
                        path.move(to: CGPoint(x: 0, y: y))
                        path.addLine(to: CGPoint(x: size.width, y: y))
                        y += step
                    }
                    context.stroke(path, with: .color(DesignTokens.opticalCyan.opacity(0.32)), lineWidth: 0.5)
                }
                .allowsHitTesting(false)
            }

            if lensState.item.showCrosshair {
                Canvas { context, size in
                    let midX = size.width * 0.5
                    let midY = size.height * 0.5
                    var hPath = Path()
                    hPath.move(to: CGPoint(x: 0, y: midY))
                    hPath.addLine(to: CGPoint(x: size.width, y: midY))
                    hPath.move(to: CGPoint(x: midX, y: 0))
                    hPath.addLine(to: CGPoint(x: midX, y: size.height))
                    context.stroke(hPath, with: .color(DesignTokens.amberPip.opacity(0.75)), lineWidth: 0.75)

                    let reticle = CGRect(x: midX - 8, y: midY - 8, width: 16, height: 16)
                    context.stroke(Path(ellipseIn: reticle), with: .color(DesignTokens.amberPip.opacity(0.9)), lineWidth: 1.0)
                }
                .allowsHitTesting(false)
            }

            if lensState.item.isClickThrough {
                VStack {
                    HStack {
                        StatusPill(text: "GHOST · ⌥⌘G", color: DesignTokens.amberPip, icon: "cursorarrow.click.badge.clock")
                            .padding(8)
                        Spacer()
                    }
                    Spacer()
                }
                .allowsHitTesting(false)
            } else if isHovering {
                VStack {
                    HStack(spacing: 6) {
                        Text(lensState.item.title)
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(DesignTokens.textPrimary)
                            .lineLimit(1)
                        Spacer(minLength: 6)
                        Text("\(Int((lensState.item.opacity * 100).rounded()))%")
                            .font(DesignTokens.monoFont(size: 10))
                            .monospacedDigit()
                            .foregroundStyle(DesignTokens.opticalCyan)
                        Slider(
                            value: Binding(
                                get: { lensState.item.opacity },
                                set: { newValue in lensState.mutate { $0.opacity = newValue } }
                            ),
                            in: 0.1...1.0
                        )
                        .frame(width: 66)
                        .controlSize(.mini)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(DesignTokens.obsidian.opacity(0.84))
                    .overlay(Rectangle().frame(height: 0.5).foregroundStyle(DesignTokens.hairlineStrong), alignment: .bottom)

                    Spacer()

                    HStack(spacing: 6) {
                        lensButton(icon: "minus.magnifyingglass", help: "Zoom out") {
                            lensState.mutate { $0.zoom -= 0.15 }
                        }
                        Text("\(Int((lensState.item.zoom * 100).rounded()))%")
                            .font(DesignTokens.monoFont(size: 10))
                            .monospacedDigit()
                            .foregroundStyle(DesignTokens.textPrimary)
                        lensButton(icon: "plus.magnifyingglass", help: "Zoom in") {
                            lensState.mutate { $0.zoom += 0.15 }
                        }
                        Divider().frame(height: 12)
                        lensButton(
                            icon: "grid",
                            help: "Toggle grid",
                            isActive: lensState.item.showGrid
                        ) {
                            lensState.mutate { $0.showGrid.toggle() }
                        }
                        lensButton(
                            icon: "plus",
                            help: "Toggle crosshair",
                            isActive: lensState.item.showCrosshair
                        ) {
                            lensState.mutate { $0.showCrosshair.toggle() }
                        }
                        lensButton(
                            icon: "circle.lefthalf.filled",
                            help: "Toggle grayscale",
                            isActive: lensState.item.isGrayscale
                        ) {
                            lensState.mutate { $0.isGrayscale.toggle() }
                        }
                        lensButton(
                            icon: "cursorarrow.click.badge.clock",
                            help: "Enable Ghost Mode (click-through)"
                        ) {
                            lensState.mutate { $0.isClickThrough = true }
                        }
                        Spacer()
                        lensButton(icon: "doc.on.doc", help: "Copy PNG") {
                            lensState.onCopyPNG(lensState.image)
                        }
                        lensButton(icon: "xmark", help: "Close lens") {
                            lensState.onClose(lensState.item.id)
                        }
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
                    .background(DesignTokens.obsidian.opacity(0.84))
                }
            }
        }
        .frame(width: displayWidth, height: displayHeight)
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(
                    lensState.item.isClickThrough
                        ? DesignTokens.amberPip.opacity(0.65)
                        : DesignTokens.opticalCyan.opacity(isHovering ? 0.65 : 0.30),
                    lineWidth: lensState.item.isClickThrough ? 1.5 : 0.75
                )
        )
        .onHover { hovering in
            isHovering = hovering
        }
        .contextMenu {
            Button(lensState.item.isClickThrough ? "Disable Ghost Mode" : "Enable Ghost Mode (Click-Through)") {
                lensState.mutate { $0.isClickThrough.toggle() }
            }
            Divider()
            Button("Reset Zoom (100%)") {
                lensState.mutate { $0.zoom = 1.0 }
            }
            Button(lensState.item.showGrid ? "Hide Grid" : "Show Grid") {
                lensState.mutate { $0.showGrid.toggle() }
            }
            Button(lensState.item.showCrosshair ? "Hide Crosshair" : "Show Crosshair") {
                lensState.mutate { $0.showCrosshair.toggle() }
            }
            Button(lensState.item.isGrayscale ? "Disable Grayscale" : "Enable Grayscale") {
                lensState.mutate { $0.isGrayscale.toggle() }
            }
            Divider()
            Button("Copy PNG") {
                lensState.onCopyPNG(lensState.image)
            }
            Button("Close Lens", role: .destructive) {
                lensState.onClose(lensState.item.id)
            }
        }
    }

    private func lensButton(
        icon: String,
        help: String,
        isActive: Bool = false,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(isActive ? DesignTokens.opticalCyan : DesignTokens.textPrimary)
                .frame(width: 22, height: 22)
                .background(
                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                        .fill(isActive ? DesignTokens.opticalCyan.opacity(0.20) : Color.clear)
                )
        }
        .buttonStyle(.plain)
        .help(help)
    }
}

@MainActor
final class FloatingPanelController {
    private struct PanelEntry {
        let panel: FloatingLensPanel
        let state: FloatingLensState
    }

    private var entries: [UUID: PanelEntry] = [:]
    private var scrollMonitor: Any?

    var activeIDs: Set<UUID> {
        Set(entries.keys)
    }

    init() {
        installScrollMonitor()
    }

    deinit {
        if let monitor = scrollMonitor {
            NSEvent.removeMonitor(monitor)
        }
    }

    private func installScrollMonitor() {
        scrollMonitor = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { [weak self] event in
            guard let self,
                  let window = event.window as? FloatingLensPanel,
                  !window.ignoresMouseEvents,
                  let entry = self.entries.values.first(where: { $0.panel === window }) else {
                return event
            }
            if abs(event.scrollingDeltaY) > 0.2 {
                let delta = Double(event.scrollingDeltaY) * 0.015
                entry.state.mutate { item in
                    item.zoom += delta
                }
                self.resizePanel(entry.panel, for: entry.state)
                return nil
            }
            return event
        }
    }

    func openOrFocus(
        item: ReferenceItem,
        image: CGImage,
        onUpdate: @escaping (ReferenceItem) -> Void,
        onCopyPNG: @escaping (CGImage) -> Void,
        onClose: @escaping (UUID) -> Void
    ) {
        if let existing = entries[item.id] {
            existing.state.item = item
            existing.state.image = image
            existing.panel.ignoresMouseEvents = item.isClickThrough
            resizePanel(existing.panel, for: existing.state)
            existing.panel.orderFrontRegardless()
            return
        }

        let state = FloatingLensState(
            item: item,
            image: image,
            onUpdate: { [weak self] updated in
                guard let self else { return }
                if let entry = self.entries[updated.id] {
                    entry.panel.ignoresMouseEvents = updated.isClickThrough
                    self.resizePanel(entry.panel, for: entry.state)
                }
                onUpdate(updated)
            },
            onCopyPNG: onCopyPNG,
            onClose: { [weak self] id in
                self?.close(id: id)
                onClose(id)
            }
        )

        let rootView = FloatingLensView(lensState: state)
        let hosting = NSHostingView(rootView: rootView)
        let initialSize = targetSize(for: state)
        let origin = nextOrigin(size: initialSize)

        let panel = FloatingLensPanel(
            contentRect: NSRect(origin: origin, size: initialSize),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.isFloatingPanel = true
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.isMovableByWindowBackground = true
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = true
        panel.ignoresMouseEvents = item.isClickThrough
        panel.contentView = hosting
        panel.orderFrontRegardless()

        entries[item.id] = PanelEntry(panel: panel, state: state)
    }

    func updateItem(_ item: ReferenceItem) {
        guard let entry = entries[item.id] else { return }
        entry.state.item = item
        entry.panel.ignoresMouseEvents = item.isClickThrough
        resizePanel(entry.panel, for: entry.state)
    }

    func close(id: UUID) {
        guard let entry = entries.removeValue(forKey: id) else { return }
        entry.panel.close()
    }

    func closeAll() {
        let all = entries.values
        entries.removeAll()
        for entry in all {
            entry.panel.close()
        }
    }

    func setAllClickThrough(_ enabled: Bool) {
        for entry in entries.values {
            entry.state.item.isClickThrough = enabled
            entry.panel.ignoresMouseEvents = enabled
        }
    }

    private func targetSize(for state: FloatingLensState) -> NSSize {
        let baseW = CGFloat(max(120, state.image.width))
        let maxInitial: CGFloat = 680
        let normalizedScale = min(1.0, maxInitial / baseW)
        let width = max(120, baseW * normalizedScale * CGFloat(state.item.zoom))
        let ratio = CGFloat(state.image.height) / max(1.0, CGFloat(state.image.width))
        let height = max(90, width * ratio)
        return NSSize(width: width, height: height)
    }

    private func resizePanel(_ panel: FloatingLensPanel, for state: FloatingLensState) {
        let newSize = targetSize(for: state)
        var frame = panel.frame
        let centerX = frame.midX
        let centerY = frame.midY
        frame.size = newSize
        frame.origin.x = centerX - newSize.width * 0.5
        frame.origin.y = centerY - newSize.height * 0.5
        panel.setFrame(frame, display: true)
    }

    private func nextOrigin(size: NSSize) -> NSPoint {
        let screenFrame = NSScreen.main?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let offset = CGFloat(entries.count % 5) * 28.0
        return NSPoint(
            x: screenFrame.midX - size.width * 0.5 + offset,
            y: screenFrame.midY - size.height * 0.5 - offset
        )
    }
}
