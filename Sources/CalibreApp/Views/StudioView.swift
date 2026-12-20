import AppKit
import SwiftUI

struct StudioView: View {
    @Bindable var state: CalibreState
    @State private var columnVisibility: NavigationSplitViewVisibility = .all

    var body: some View {
        ZStack {
            NavigationSplitView(columnVisibility: $columnVisibility) {
                sidebar
                    .navigationSplitViewColumnWidth(min: 205, ideal: 222, max: 260)
            } detail: {
                ZStack(alignment: .bottom) {
                    VStack(spacing: 0) {
                        detailHeader
                        if !state.hasScreenCapturePermission {
                            permissionBanner
                        }
                        Divider().overlay(DesignTokens.hairline)
                        detailContent
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                            .background(DesignTokens.stageBackground)
                    }

                    if let toast = state.toast {
                        toastView(toast)
                            .padding(.bottom, 18)
                            .transition(.move(edge: .bottom).combined(with: .opacity))
                    }
                }
            }
            .navigationSplitViewStyle(.balanced)
            .background(DesignTokens.stageBackground)

            if state.isCommandPalettePresented {
                Color.black.opacity(0.45)
                    .ignoresSafeArea()
                    .onTapGesture {
                        state.isCommandPalettePresented = false
                    }
                CommandPaletteView(state: state)
                    .transition(.scale(scale: 0.96).combined(with: .opacity))
            }
        }
        .animation(.easeOut(duration: 0.16), value: state.isCommandPalettePresented)
        .animation(.easeOut(duration: 0.18), value: state.toast)
        .sheet(isPresented: $state.isCaptureSheetPresented) {
            CapturePickerSheet(state: state)
        }
        .onAppear {
            state.refreshPermissionStatus()
        }
    }

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Brand mark header.
            HStack(spacing: 10) {
                ZStack {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(DesignTokens.accentGradient.opacity(0.18))
                        .frame(width: 28, height: 28)
                        .overlay(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .strokeBorder(DesignTokens.opticalCyan.opacity(0.45), lineWidth: 0.75)
                        )
                    Image(systemName: "viewfinder")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(DesignTokens.opticalCyan)
                }
                VStack(alignment: .leading, spacing: 0) {
                    Text("Calibre")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(DesignTokens.textPrimary)
                    Text("OPTICAL WORKBENCH")
                        .font(.system(size: 8.5, weight: .semibold, design: .monospaced))
                        .tracking(1.1)
                        .foregroundStyle(DesignTokens.textMuted)
                }
                Spacer()
            }
            .padding(.horizontal, 14)
            .padding(.top, 16)
            .padding(.bottom, 14)

            // Primary studio navigation.
            VStack(spacing: 4) {
                ForEach(StudioSection.allCases) { section in
                    sidebarRow(section)
                }
            }
            .padding(.horizontal, 10)

            Divider()
                .overlay(DesignTokens.hairline)
                .padding(.vertical, 14)
                .padding(.horizontal, 12)

            // Quick Actions.
            VStack(alignment: .leading, spacing: 6) {
                Text("QUICK CAPTURE")
                    .font(.system(size: 9.5, weight: .semibold, design: .monospaced))
                    .tracking(0.9)
                    .foregroundStyle(DesignTokens.textMuted)
                    .padding(.horizontal, 14)

                quickSidebarButton(title: "Capture Region", shortcut: "⇧⌘1", icon: "plus.viewfinder") {
                    state.captureRegion()
                }
                quickSidebarButton(title: "Display / Window", shortcut: "⇧⌘2", icon: "display") {
                    state.openCapturePicker()
                }
                quickSidebarButton(title: "Paste Image", shortcut: "⌘V", icon: "doc.on.clipboard") {
                    state.pasteImageFromClipboard()
                }
                quickSidebarButton(title: "Open Image / PDF", shortcut: "⌘O", icon: "folder") {
                    state.openFilePicker()
                }
                quickSidebarButton(title: "Load Sample Pair", shortcut: "⇧⌘L", icon: "sparkles") {
                    state.loadSamplePairAndOpenDiff()
                }
            }

            Spacer()

            // Active lenses & ghost mode footer.
            VStack(spacing: 8) {
                if !state.activePanelIDs.isEmpty {
                    Button {
                        state.toggleAllGhostMode()
                    } label: {
                        HStack(spacing: 7) {
                            Circle()
                                .fill(state.allGhostMode ? DesignTokens.amberPip : DesignTokens.opticalCyan)
                                .frame(width: 7, height: 7)
                            Text(state.allGhostMode ? "Ghost Mode ON" : "\(state.activePanelIDs.count) Lens Active")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(DesignTokens.textPrimary)
                            Spacer()
                            Text("⌥⌘G")
                                .font(DesignTokens.monoFont(size: 9.5))
                                .foregroundStyle(DesignTokens.textMuted)
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 7)
                        .background(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(state.allGhostMode ? DesignTokens.amberPip.opacity(0.14) : DesignTokens.opticalCyan.opacity(0.12))
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .strokeBorder(
                                    state.allGhostMode ? DesignTokens.amberPip.opacity(0.45) : DesignTokens.opticalCyan.opacity(0.35),
                                    lineWidth: 0.5
                                )
                        )
                    }
                    .buttonStyle(.plain)
                }

                Button {
                    state.isCommandPalettePresented = true
                } label: {
                    HStack {
                        Image(systemName: "magnifyingglass")
                            .font(.system(size: 11))
                        Text("Command Palette")
                            .font(.system(size: 11.5, weight: .medium))
                        Spacer()
                        Text("⌘K")
                            .font(DesignTokens.monoFont(size: 10))
                            .padding(.horizontal, 5)
                            .padding(.vertical, 2)
                            .background(RoundedRectangle(cornerRadius: 4).fill(Color.white.opacity(0.08)))
                    }
                    .foregroundStyle(DesignTokens.textSecondary)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 7)
                    .background(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(DesignTokens.elevatedSurface.opacity(0.7))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .strokeBorder(DesignTokens.hairline, lineWidth: 0.5)
                    )
                }
                .buttonStyle(.plain)
            }
            .padding(12)
        }
        .background(DesignTokens.obsidian)
    }

    private func sidebarRow(_ section: StudioSection) -> some View {
        let isSelected = state.selectedSection == section
        let badgeCount: Int = {
            switch section {
            case .stage: return state.references.count
            case .diff: return state.diffResult?.regions.count ?? 0
            case .redact: return state.findings.filter(\.isEnabled).count
            case .loupe: return 0
            }
        }()

        return Button {
            state.selectedSection = section
        } label: {
            HStack(spacing: 9) {
                Image(systemName: section.symbolName)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(isSelected ? DesignTokens.opticalCyan : DesignTokens.textSecondary)
                    .frame(width: 18)
                Text(section.title)
                    .font(.system(size: 12.5, weight: isSelected ? .semibold : .medium))
                    .foregroundStyle(isSelected ? DesignTokens.textPrimary : DesignTokens.textSecondary)
                Spacer()
                if badgeCount > 0 {
                    Text("\(badgeCount)")
                        .font(DesignTokens.monoFont(size: 10, weight: .semibold))
                        .monospacedDigit()
                        .foregroundStyle(isSelected ? DesignTokens.opticalCyan : DesignTokens.textMuted)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 1.5)
                        .background(Capsule().fill(Color.white.opacity(isSelected ? 0.12 : 0.06)))
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(isSelected ? DesignTokens.opticalCyan.opacity(0.14) : Color.clear)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .strokeBorder(isSelected ? DesignTokens.opticalCyan.opacity(0.35) : Color.clear, lineWidth: 0.5)
            )
        }
        .buttonStyle(.plain)
    }

    private func quickSidebarButton(title: String, shortcut: String, icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: icon)
                    .font(.system(size: 11.5))
                    .foregroundStyle(DesignTokens.textMuted)
                    .frame(width: 16)
                Text(title)
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(DesignTokens.textSecondary)
                Spacer()
                Text(shortcut)
                    .font(DesignTokens.monoFont(size: 9.5))
                    .foregroundStyle(DesignTokens.textMuted)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 5)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var detailHeader: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 1) {
                Text(state.selectedSection.title)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(DesignTokens.textPrimary)
                Text(headerSubtitle)
                    .font(.system(size: 11.5))
                    .foregroundStyle(DesignTokens.textSecondary)
            }
            Spacer()

            HStack(spacing: 8) {
                Button {
                    state.captureRegion()
                } label: {
                    Label("Region", systemImage: "plus.viewfinder")
                        .font(.system(size: 12, weight: .medium))
                }
                .buttonStyle(.bordered)
                .controlSize(.small)

                Button {
                    state.openCapturePicker()
                } label: {
                    Label("Capture", systemImage: "camera.viewfinder")
                        .font(.system(size: 12, weight: .semibold))
                }
                .buttonStyle(.borderedProminent)
                .tint(DesignTokens.opticalCyan)
                .foregroundStyle(DesignTokens.obsidian)
                .controlSize(.small)
            }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 12)
        .background(DesignTokens.obsidian.opacity(0.92))
    }

    private var headerSubtitle: String {
        switch state.selectedSection {
        case .stage:
            return "Float click-through reference lenses across every macOS Space."
        case .diff:
            return "Detect 1px drift with Blink, Split Wipe, Heat Diff, SSIM, and alignment nudging."
        case .redact:
            return "Extract text locally with Vision and mask API keys, tokens, cards, and PII."
        case .loupe:
            return "Sample pixels, verify WCAG 2.1 contrast, compare ΔE76, and measure Tailwind spacing."
        }
    }

    private var permissionBanner: some View {
        HStack(spacing: 10) {
            Image(systemName: "lock.open.display")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(DesignTokens.amberPip)
            Text("Screen Recording is off — live capture needs permission, while Paste, Open, Drop, and the Sample Pair work offline immediately.")
                .font(.system(size: 11.5))
                .foregroundStyle(DesignTokens.textPrimary)
                .lineLimit(2)
            Spacer()
            Button("Grant Access") {
                state.requestScreenPermission()
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 8)
        .background(DesignTokens.amberPip.opacity(0.11))
        .overlay(Rectangle().frame(height: 0.5).foregroundStyle(DesignTokens.amberPip.opacity(0.35)), alignment: .bottom)
    }

    @ViewBuilder
    private var detailContent: some View {
        switch state.selectedSection {
        case .stage:
            ReferenceStageView(state: state)
        case .diff:
            BlinkDiffView(state: state)
        case .redact:
            RedactOCRView(state: state)
        case .loupe:
            LoupeContrastView(state: state)
        }
    }

    private func toastView(_ toast: ToastMessage) -> some View {
        HStack(spacing: 8) {
            Image(systemName: toast.isWarning ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                .foregroundStyle(toast.isWarning ? DesignTokens.amberPip : DesignTokens.opticalCyan)
            Text(toast.text)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(DesignTokens.textPrimary)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background(
            Capsule(style: .continuous)
                .fill(DesignTokens.elevatedSurface.opacity(0.96))
        )
        .overlay(
            Capsule(style: .continuous)
                .strokeBorder(toast.isWarning ? DesignTokens.amberPip.opacity(0.45) : DesignTokens.opticalCyan.opacity(0.4), lineWidth: 0.75)
        )
        .shadow(color: .black.opacity(0.4), radius: 14, y: 6)
    }
}
