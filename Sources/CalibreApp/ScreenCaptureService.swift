import AppKit
import CoreGraphics
import CoreVideo
import Foundation
import ScreenCaptureKit

struct CaptureDisplayDescriptor: Identifiable {
    let id: CGDirectDisplayID
    let title: String
    let width: Int
    let height: Int
    let scaleFactor: CGFloat
    let display: SCDisplay
}

struct CaptureWindowDescriptor: Identifiable {
    let id: CGWindowID
    let title: String
    let appName: String
    let width: Int
    let height: Int
    let window: SCWindow
}

struct ShareableCaptureTargets {
    let displays: [CaptureDisplayDescriptor]
    let windows: [CaptureWindowDescriptor]
}

enum ScreenCaptureError: LocalizedError {
    case permissionDenied
    case captureUnavailable
    case cancelled

    var errorDescription: String? {
        switch self {
        case .permissionDenied:
            return "Screen Recording permission is not enabled. Grant access in System Settings or use Paste / Open / Load Sample Pair."
        case .captureUnavailable:
            return "macOS could not return a frame for that capture target."
        case .cancelled:
            return "Capture cancelled."
        }
    }
}

enum ScreenCaptureService {
    static var hasPermission: Bool {
        CGPreflightScreenCaptureAccess()
    }

    @discardableResult
    static func requestPermission() -> Bool {
        CGRequestScreenCaptureAccess()
    }

    static func openScreenRecordingSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture") {
            NSWorkspace.shared.open(url)
        }
    }

    static func listTargets() async throws -> ShareableCaptureTargets {
        guard hasPermission else {
            throw ScreenCaptureError.permissionDenied
        }
        let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
        let ownBundleID = Bundle.main.bundleIdentifier

        let displays: [CaptureDisplayDescriptor] = content.displays.enumerated().map { index, display in
            let screen = NSScreen.screens.first { screen in
                guard let number = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber else {
                    return false
                }
                return CGDirectDisplayID(number.uint32Value) == display.displayID
            }
            let scale = screen?.backingScaleFactor ?? 2.0
            let name = screen?.localizedName ?? "Display \(index + 1)"
            return CaptureDisplayDescriptor(
                id: display.displayID,
                title: name,
                width: display.width,
                height: display.height,
                scaleFactor: scale,
                display: display
            )
        }

        let windows: [CaptureWindowDescriptor] = content.windows.compactMap { window in
            guard window.isOnScreen,
                  window.windowLayer == 0,
                  window.frame.width >= 100,
                  window.frame.height >= 80 else {
                return nil
            }
            if let ownBundleID, window.owningApplication?.bundleIdentifier == ownBundleID {
                return nil
            }
            let appName = window.owningApplication?.applicationName ?? "Application"
            let rawTitle = (window.title ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            let displayTitle = rawTitle.isEmpty ? appName : rawTitle
            return CaptureWindowDescriptor(
                id: window.windowID,
                title: displayTitle,
                appName: appName,
                width: Int(window.frame.width.rounded()),
                height: Int(window.frame.height.rounded()),
                window: window
            )
        }

        return ShareableCaptureTargets(displays: displays, windows: windows)
    }

    static func captureDisplay(_ descriptor: CaptureDisplayDescriptor) async throws -> CGImage {
        guard hasPermission else {
            throw ScreenCaptureError.permissionDenied
        }
        let filter = SCContentFilter(display: descriptor.display, excludingWindows: [])
        let config = SCStreamConfiguration()
        config.width = max(1, Int((CGFloat(descriptor.width) * descriptor.scaleFactor).rounded()))
        config.height = max(1, Int((CGFloat(descriptor.height) * descriptor.scaleFactor).rounded()))
        config.showsCursor = false
        config.capturesAudio = false
        config.pixelFormat = kCVPixelFormatType_32BGRA

        return try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: config)
    }

    static func captureWindow(_ descriptor: CaptureWindowDescriptor) async throws -> CGImage {
        guard hasPermission else {
            throw ScreenCaptureError.permissionDenied
        }
        let filter = SCContentFilter(desktopIndependentWindow: descriptor.window)
        let scale = max(1.0, NSScreen.main?.backingScaleFactor ?? 2.0)
        let config = SCStreamConfiguration()
        config.width = max(1, Int((descriptor.window.frame.width * scale).rounded()))
        config.height = max(1, Int((descriptor.window.frame.height * scale).rounded()))
        config.showsCursor = false
        config.capturesAudio = false
        config.pixelFormat = kCVPixelFormatType_32BGRA

        return try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: config)
    }

    /// Launches macOS's native crosshair interactive region selector via `/usr/sbin/screencapture`.
    static func captureInteractiveRegion() async -> CGImage? {
        let tempURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("calibre-region-\(UUID().uuidString).png")

        return await withCheckedContinuation { continuation in
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
            process.arguments = ["-i", "-x", "-t", "png", tempURL.path]

            process.terminationHandler = { proc in
                defer {
                    try? FileManager.default.removeItem(at: tempURL)
                }
                guard proc.terminationStatus == 0,
                      FileManager.default.fileExists(atPath: tempURL.path),
                      let image = ImageUtilities.loadImage(from: tempURL) else {
                    continuation.resume(returning: nil)
                    return
                }
                continuation.resume(returning: image)
            }

            do {
                try process.run()
            } catch {
                try? FileManager.default.removeItem(at: tempURL)
                continuation.resume(returning: nil)
            }
        }
    }
}
