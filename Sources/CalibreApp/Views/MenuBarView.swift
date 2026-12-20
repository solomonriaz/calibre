import AppKit
import SwiftUI

struct MenuBarView: View {
    @Bindable var state: CalibreState
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Image(systemName: "viewfinder.circle.fill")
                    .font(.system(size: 16))
                    .foregroundStyle(DesignTokens.opticalCyan)
                VStack(alignment: .leading, spacing: 0) {
                    Text("Calibre")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(DesignTokens.textPrimary)
                    Text(state.activePanelIDs.isEmpty ? "No floating lenses" : "\(state.activePanelIDs.count) lens active")
                        .font(.system(size: 10))
                        .foregroundStyle(DesignTokens.textSecondary)
                }
                Spacer()
                if state.allGhostMode {
                    StatusPill(text: "GHOST", color: DesignTokens.amberPip)
                }
            }

            Divider().overlay(DesignTokens.hairline)

            VStack(spacing: 4) {
                menuRow(title: "Capture Region", shortcut: "⇧⌘1", icon: "plus.viewfinder") {
                    state.captureRegion()
                }
                menuRow(title: "Capture Display / Window", shortcut: "⇧⌘2", icon: "display") {
                    openStudio()
                    state.openCapturePicker()
                }
                menuRow(title: "Load Sample Pair", shortcut: "⇧⌘L", icon: "sparkles") {
                    openStudio()
                    state.loadSamplePairAndOpenDiff(alsoPinToStage: true)
                }
                menuRow(
                    title: state.allGhostMode ? "Disable Ghost Mode" : "Ghost Mode (All Lenses)",
                    shortcut: "⌥⌘G",
                    icon: "cursorarrow.click.badge.clock"
                ) {
                    state.toggleAllGhostMode()
                }
                if !state.activePanelIDs.isEmpty {
                    menuRow(title: "Close All Floating Lenses", shortcut: "", icon: "xmark.circle") {
                        state.closeAllLenses()
                    }
                }
            }

            Divider().overlay(DesignTokens.hairline)

            HStack {
                Button("Open Studio") {
                    openStudio()
                }
                .buttonStyle(.borderedProminent)
                .tint(DesignTokens.opticalCyan)
                .foregroundStyle(DesignTokens.obsidian)
                .controlSize(.small)

                Spacer()

                Button("Quit") {
                    NSApp.terminate(nil)
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            }
        }
        .padding(14)
        .frame(width: 270)
        .background(DesignTokens.cardSurface)
    }

    private func openStudio() {
        openWindow(id: "studio")
        NSApp.activate(ignoringOtherApps: true)
    }

    private func menuRow(title: String, shortcut: String, icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: icon)
                    .font(.system(size: 11.5))
                    .foregroundStyle(DesignTokens.opticalCyan)
                    .frame(width: 18)
                Text(title)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(DesignTokens.textPrimary)
                Spacer()
                if !shortcut.isEmpty {
                    Text(shortcut)
                        .font(DesignTokens.monoFont(size: 9.5))
                        .foregroundStyle(DesignTokens.textMuted)
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
