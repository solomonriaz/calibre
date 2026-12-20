import SwiftUI

struct CapturePickerSheet: View {
    @Bindable var state: CalibreState

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Capture Source")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(DesignTokens.textPrimary)
                    Text("Choose a live ScreenCaptureKit display/window, interactive region, or offline source.")
                        .font(.system(size: 11.5))
                        .foregroundStyle(DesignTokens.textSecondary)
                }
                Spacer()
                Button("Close") {
                    state.isCaptureSheetPresented = false
                }
                .keyboardShortcut(.cancelAction)
            }

            Picker("Destination", selection: $state.captureDestination) {
                ForEach(CaptureDestination.allCases) { destination in
                    Text(destination.displayName).tag(destination)
                }
            }
            .pickerStyle(.segmented)

            // Zero-permission / instant options.
            HStack(spacing: 8) {
                Button {
                    state.isCaptureSheetPresented = false
                    state.captureRegion(to: state.captureDestination)
                } label: {
                    Label("Region Crosshair", systemImage: "plus.viewfinder")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .tint(DesignTokens.opticalCyan)
                .foregroundStyle(DesignTokens.obsidian)

                Button {
                    state.isCaptureSheetPresented = false
                    state.pasteImageFromClipboard(to: state.captureDestination)
                } label: {
                    Label("Paste", systemImage: "doc.on.clipboard")
                }
                .buttonStyle(.bordered)

                Button {
                    state.isCaptureSheetPresented = false
                    state.openFilePicker(to: state.captureDestination)
                } label: {
                    Label("Open File…", systemImage: "folder")
                }
                .buttonStyle(.bordered)

                Button {
                    state.isCaptureSheetPresented = false
                    state.loadSamplePairAndOpenDiff(alsoPinToStage: state.captureDestination == .stage)
                } label: {
                    Label("Sample", systemImage: "sparkles")
                }
                .buttonStyle(.bordered)
            }

            Divider().overlay(DesignTokens.hairline)

            if !state.hasScreenCapturePermission {
                OpticalCard(padding: 18, borderColor: DesignTokens.amberPip.opacity(0.45)) {
                    VStack(alignment: .leading, spacing: 10) {
                        Label("Screen Recording permission required for live targets", systemImage: "lock.shield")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(DesignTokens.amberPip)
                        Text("Calibre never captures in the background. Enable Screen Recording in System Settings to list live displays and windows via ScreenCaptureKit, or keep using Paste, Open File, and Sample offline.")
                            .font(.system(size: 11.5))
                            .foregroundStyle(DesignTokens.textSecondary)
                        HStack {
                            Button("Open System Settings") {
                                state.requestScreenPermission()
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(DesignTokens.amberPip)
                            .foregroundStyle(DesignTokens.obsidian)

                            Button("Refresh Status") {
                                state.openCapturePicker(for: state.captureDestination)
                            }
                            .buttonStyle(.bordered)
                        }
                    }
                }
            } else if state.isLoadingTargets {
                ProgressView("Scanning shareable displays & windows…")
                    .frame(maxWidth: .infinity, minHeight: 220)
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        Text("DISPLAYS")
                            .font(DesignTokens.monoFont(size: 9.5, weight: .semibold))
                            .foregroundStyle(DesignTokens.textMuted)
                        ForEach(state.availableDisplays) { display in
                            Button {
                                state.captureDisplay(display)
                            } label: {
                                HStack {
                                    Image(systemName: "display")
                                        .foregroundStyle(DesignTokens.opticalCyan)
                                    Text(display.title)
                                        .font(.system(size: 12.5, weight: .semibold))
                                        .foregroundStyle(DesignTokens.textPrimary)
                                    Spacer()
                                    Text("\(display.width)×\(display.height) @\(Int(display.scaleFactor))x")
                                        .font(DesignTokens.monoFont(size: 10.5))
                                        .monospacedDigit()
                                        .foregroundStyle(DesignTokens.textSecondary)
                                }
                                .padding(10)
                                .background(RoundedRectangle(cornerRadius: 8).fill(DesignTokens.elevatedSurface))
                            }
                            .buttonStyle(.plain)
                        }

                        Text("WINDOWS")
                            .font(DesignTokens.monoFont(size: 9.5, weight: .semibold))
                            .foregroundStyle(DesignTokens.textMuted)
                            .padding(.top, 4)
                        ForEach(state.availableWindows) { window in
                            Button {
                                state.captureWindow(window)
                            } label: {
                                HStack {
                                    Image(systemName: "macwindow")
                                        .foregroundStyle(DesignTokens.prismIndigo)
                                    VStack(alignment: .leading, spacing: 1) {
                                        Text(window.title)
                                            .font(.system(size: 12, weight: .semibold))
                                            .foregroundStyle(DesignTokens.textPrimary)
                                            .lineLimit(1)
                                        Text(window.appName)
                                            .font(.system(size: 10.5))
                                            .foregroundStyle(DesignTokens.textSecondary)
                                    }
                                    Spacer()
                                    Text("\(window.width)×\(window.height)")
                                        .font(DesignTokens.monoFont(size: 10))
                                        .monospacedDigit()
                                        .foregroundStyle(DesignTokens.textMuted)
                                }
                                .padding(9)
                                .background(RoundedRectangle(cornerRadius: 8).fill(DesignTokens.elevatedSurface.opacity(0.85)))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .frame(minHeight: 220, maxHeight: 320)
            }
        }
        .padding(20)
        .frame(width: 580)
        .background(DesignTokens.stageBackground)
    }
}
