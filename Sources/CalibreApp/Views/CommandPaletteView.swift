import SwiftUI

private struct PaletteCommand: Identifiable {
    let id = UUID()
    let title: String
    let subtitle: String
    let icon: String
    let shortcut: String
    let action: () -> Void
}

struct CommandPaletteView: View {
    @Bindable var state: CalibreState
    @State private var query = ""
    @FocusState private var isSearchFocused: Bool

    private var allCommands: [PaletteCommand] {
        [
            PaletteCommand(title: "Go to Reference Stage", subtitle: "Manage pinned floating lenses", icon: "macwindow.on.rectangle", shortcut: "⌘1") {
                state.selectedSection = .stage
            },
            PaletteCommand(title: "Go to Blink-Diff", subtitle: "Compare baseline and candidate UI frames", icon: "square.split.2x1", shortcut: "⌘2") {
                state.selectedSection = .diff
            },
            PaletteCommand(title: "Go to Redact & OCR", subtitle: "Scan secrets & copy tables locally", icon: "eye.slash.fill", shortcut: "⌘3") {
                state.selectedSection = .redact
            },
            PaletteCommand(title: "Go to Loupe & WCAG", subtitle: "Sample pixels, OKLCH & spacing", icon: "eyedropper.halffull", shortcut: "⌘4") {
                state.selectedSection = .loupe
            },
            PaletteCommand(title: "Capture Region", subtitle: "Interactive crosshair selection", icon: "plus.viewfinder", shortcut: "⇧⌘1") {
                state.captureRegion()
            },
            PaletteCommand(title: "Capture Display or Window", subtitle: "ScreenCaptureKit target picker", icon: "display", shortcut: "⇧⌘2") {
                state.openCapturePicker()
            },
            PaletteCommand(title: "Paste Image from Clipboard", subtitle: "Route into active workbench", icon: "doc.on.clipboard", shortcut: "⌘V") {
                state.pasteImageFromClipboard()
            },
            PaletteCommand(title: "Open Image or PDF…", subtitle: "Import from disk", icon: "folder", shortcut: "⌘O") {
                state.openFilePicker()
            },
            PaletteCommand(title: "Load Sample UI Pair", subtitle: "Zero-permission demo workspace", icon: "sparkles", shortcut: "⇧⌘L") {
                state.loadSamplePairAndOpenDiff(alsoPinToStage: true)
            },
            PaletteCommand(title: state.allGhostMode ? "Disable Ghost Mode" : "Enable Ghost Mode (All Lenses)", subtitle: "Toggle dynamic click-through", icon: "cursorarrow.click.badge.clock", shortcut: "⌥⌘G") {
                state.toggleAllGhostMode()
            },
            PaletteCommand(title: state.isBlinking ? "Stop Blink-Diff" : "Start Blink-Diff", subtitle: "Toggle A/B comparison timer", icon: "play.fill", shortcut: "⌥⌘B") {
                state.selectedSection = .diff
                state.toggleBlinking()
            },
            PaletteCommand(title: "Auto-Align Diff Offset", subtitle: "Estimate best dx/dy alignment", icon: "scope", shortcut: "") {
                state.selectedSection = .diff
                state.autoAlignDiff()
            },
            PaletteCommand(title: "Run Vision OCR", subtitle: "Extract text & scan for secrets", icon: "text.viewfinder", shortcut: "") {
                state.selectedSection = .redact
                state.runVisionOCR()
            },
            PaletteCommand(title: "Copy Redacted PNG", subtitle: "Masked screenshot to clipboard", icon: "doc.on.doc", shortcut: "") {
                state.copyRedactedPNG()
            },
            PaletteCommand(title: "Close All Floating Lenses", subtitle: "Dismiss every open NSPanel", icon: "xmark.circle", shortcut: "") {
                state.closeAllLenses()
            }
        ]
    }

    private var filteredCommands: [PaletteCommand] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return allCommands }
        let lowered = trimmed.lowercased()
        return allCommands.filter {
            $0.title.lowercased().contains(lowered) || $0.subtitle.lowercased().contains(lowered)
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(DesignTokens.opticalCyan)
                TextField("Type a command…", text: $query)
                    .textFieldStyle(.plain)
                    .font(.system(size: 14))
                    .foregroundStyle(DesignTokens.textPrimary)
                    .focused($isSearchFocused)
                    .onSubmit {
                        if let first = filteredCommands.first {
                            execute(first)
                        }
                    }
                Button("ESC") {
                    state.isCommandPalettePresented = false
                }
                .font(DesignTokens.monoFont(size: 10, weight: .semibold))
                .buttonStyle(.plain)
                .foregroundStyle(DesignTokens.textMuted)
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(RoundedRectangle(cornerRadius: 4).fill(Color.white.opacity(0.08)))
                .keyboardShortcut(.escape, modifiers: [])
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 13)

            Divider().overlay(DesignTokens.hairline)

            ScrollView {
                VStack(spacing: 3) {
                    ForEach(filteredCommands) { cmd in
                        Button {
                            execute(cmd)
                        } label: {
                            HStack(spacing: 10) {
                                Image(systemName: cmd.icon)
                                    .font(.system(size: 13))
                                    .foregroundStyle(DesignTokens.opticalCyan)
                                    .frame(width: 22)
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(cmd.title)
                                        .font(.system(size: 12.5, weight: .semibold))
                                        .foregroundStyle(DesignTokens.textPrimary)
                                    Text(cmd.subtitle)
                                        .font(.system(size: 10.5))
                                        .foregroundStyle(DesignTokens.textSecondary)
                                }
                                Spacer()
                                if !cmd.shortcut.isEmpty {
                                    Text(cmd.shortcut)
                                        .font(DesignTokens.monoFont(size: 10))
                                        .foregroundStyle(DesignTokens.textMuted)
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 2)
                                        .background(RoundedRectangle(cornerRadius: 4).fill(Color.white.opacity(0.06)))
                                }
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(8)
            }
            .frame(maxHeight: 330)
        }
        .frame(width: 520)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(DesignTokens.cardSurface.opacity(0.98))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(DesignTokens.opticalCyan.opacity(0.35), lineWidth: 0.75)
        )
        .shadow(color: .black.opacity(0.55), radius: 28, y: 12)
        .onAppear {
            isSearchFocused = true
        }
    }

    private func execute(_ command: PaletteCommand) {
        state.isCommandPalettePresented = false
        command.action()
    }
}
