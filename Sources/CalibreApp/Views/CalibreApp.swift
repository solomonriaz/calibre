import AppKit
import SwiftUI

@main
struct CalibreApp: App {
    @State private var state = CalibreState()

    var body: some Scene {
        WindowGroup("Calibre", id: "studio") {
            StudioView(state: state)
                .preferredColorScheme(.dark)
                .frame(minWidth: 980, minHeight: 640)
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 1240, height: 780)
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("Capture Region…") {
                    state.captureRegion()
                }
                .keyboardShortcut("1", modifiers: [.command, .shift])

                Button("Capture Display or Window…") {
                    state.openCapturePicker()
                }
                .keyboardShortcut("2", modifiers: [.command, .shift])

                Button("Open Image or PDF…") {
                    state.openFilePicker()
                }
                .keyboardShortcut("o", modifiers: .command)

                Divider()

                Button("Load Sample UI Pair") {
                    state.loadSamplePairAndOpenDiff(alsoPinToStage: false)
                }
                .keyboardShortcut("l", modifiers: [.command, .shift])
            }

            CommandGroup(after: .toolbar) {
                Button("Command Palette…") {
                    state.isCommandPalettePresented.toggle()
                }
                .keyboardShortcut("k", modifiers: .command)

                Divider()

                Button("Reference Stage") {
                    state.selectedSection = .stage
                }
                .keyboardShortcut("1", modifiers: .command)

                Button("Blink-Diff") {
                    state.selectedSection = .diff
                }
                .keyboardShortcut("2", modifiers: .command)

                Button("Redact & OCR") {
                    state.selectedSection = .redact
                }
                .keyboardShortcut("3", modifiers: .command)

                Button("Loupe & WCAG") {
                    state.selectedSection = .loupe
                }
                .keyboardShortcut("4", modifiers: .command)

                Divider()

                Button(state.allGhostMode ? "Disable Ghost Mode (All Lenses)" : "Enable Ghost Mode (All Lenses)") {
                    state.toggleAllGhostMode()
                }
                .keyboardShortcut("g", modifiers: [.command, .option])

                Button(state.isBlinking ? "Stop Blink-Diff" : "Start Blink-Diff") {
                    state.selectedSection = .diff
                    state.toggleBlinking()
                }
                .keyboardShortcut("b", modifiers: [.command, .option])
            }

            CommandGroup(replacing: .pasteboard) {
                Button("Paste Image") {
                    state.pasteImageFromClipboard()
                }
                .keyboardShortcut("v", modifiers: .command)
            }
        }

        MenuBarExtra("Calibre", systemImage: state.allGhostMode ? "cursorarrow.click.badge.clock" : "viewfinder.circle") {
            MenuBarView(state: state)
                .preferredColorScheme(.dark)
        }
        .menuBarExtraStyle(.window)

        Settings {
            SettingsView(state: state)
                .preferredColorScheme(.dark)
        }
    }
}
