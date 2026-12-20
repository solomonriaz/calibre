import SwiftUI

struct SettingsView: View {
    @Bindable var state: CalibreState

    var body: some View {
        TabView {
            generalTab
                .tabItem { Label("General", systemImage: "gearshape") }
            redactionTab
                .tabItem { Label("Redaction", systemImage: "eye.slash") }
            permissionsTab
                .tabItem { Label("Permissions", systemImage: "lock.shield") }
        }
        .padding(18)
        .frame(width: 500, height: 390)
        .background(DesignTokens.stageBackground)
    }

    private var generalTab: some View {
        Form {
            Section("Blink-Diff") {
                HStack {
                    Text("Default Blink Rate")
                    Spacer()
                    Text(String(format: "%.1f Hz", state.blinkHz))
                        .font(DesignTokens.monoFont(size: 11.5))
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

                Stepper("Pixel Threshold: \(state.pixelThreshold)", value: $state.pixelThreshold, in: 0...60)
                    .onChange(of: state.pixelThreshold) { _, _ in
                        state.recomputeDiff()
                    }
            }

            Section("Reference Grid") {
                Picker("Grid Step", selection: $state.defaultGridStep) {
                    Text("4 px").tag(4)
                    Text("8 px").tag(8)
                    Text("16 px").tag(16)
                    Text("32 px").tag(32)
                }
                Picker("Default Copy Format", selection: $state.selectedColorFormat) {
                    ForEach(ColorFormat.allCases) { format in
                        Text(format.label).tag(format)
                    }
                }
            }
        }
        .formStyle(.grouped)
    }

    private var redactionTab: some View {
        Form {
            Section("Masking Style") {
                Picker("Style", selection: $state.redactionStyle) {
                    ForEach(RedactionStyle.allCases) { style in
                        Text(style.displayName).tag(style)
                    }
                }
                .onChange(of: state.redactionStyle) { _, _ in
                    state.renderRedactedPreview()
                }

                HStack {
                    Text("Padding")
                    Spacer()
                    Text(String(format: "%.0f px", state.redactionPadding))
                        .font(DesignTokens.monoFont(size: 11))
                        .monospacedDigit()
                }
                Slider(value: $state.redactionPadding, in: 0...14, step: 1)
                    .onChange(of: state.redactionPadding) { _, _ in
                        state.rebuildRedactions()
                    }
            }

            Section("Enabled Secret Detectors") {
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], alignment: .leading, spacing: 6) {
                    ForEach(SecretCategory.allCases) { category in
                        Toggle(
                            category.displayName,
                            isOn: Binding(
                                get: { state.enabledCategories.contains(category) },
                                set: { isOn in
                                    if isOn {
                                        state.enabledCategories.insert(category)
                                    } else {
                                        state.enabledCategories.remove(category)
                                    }
                                    state.rebuildRedactions()
                                }
                            )
                        )
                        .toggleStyle(.checkbox)
                    }
                }
            }
        }
        .formStyle(.grouped)
    }

    private var permissionsTab: some View {
        VStack(alignment: .leading, spacing: 14) {
            OpticalCard(padding: 16) {
                HStack(spacing: 12) {
                    Image(systemName: state.hasScreenCapturePermission ? "checkmark.shield.fill" : "exclamationmark.shield.fill")
                        .font(.system(size: 24))
                        .foregroundStyle(state.hasScreenCapturePermission ? DesignTokens.emerald : DesignTokens.amberPip)
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Screen Recording")
                            .font(.system(size: 13.5, weight: .semibold))
                            .foregroundStyle(DesignTokens.textPrimary)
                        Text(state.hasScreenCapturePermission ? "Enabled for on-demand display, window, and region capture." : "Not enabled. Paste, Open File, Drop, and Sample Pair work offline without it.")
                            .font(.system(size: 11.5))
                            .foregroundStyle(DesignTokens.textSecondary)
                    }
                    Spacer()
                }
            }

            HStack {
                Button("Open System Settings") {
                    state.requestScreenPermission()
                }
                .buttonStyle(.borderedProminent)
                .tint(DesignTokens.opticalCyan)
                .foregroundStyle(DesignTokens.obsidian)

                Button("Refresh Status") {
                    state.refreshPermissionStatus()
                }
                .buttonStyle(.bordered)
            }

            Text("Calibre performs zero network requests and zero background screen watching. References persist locally in ~/Library/Application Support/Calibre/.")
                .font(.system(size: 11))
                .foregroundStyle(DesignTokens.textMuted)
            Spacer()
        }
        .padding(8)
    }
}
