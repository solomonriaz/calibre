# Contributing to Calibre

Thanks for helping make **Calibre** sharper, faster, and safer for macOS designers and engineers.

## Development Setup

### Requirements
- macOS 14.0 (Sonoma) or later
- Xcode 16+ (Swift 5.10)
- [XcodeGen](https://github.com/yonaskolb/XcodeGen) (`brew install xcodegen`)

### Common Commands

```bash
# Run pure Swift unit tests for CalibreCore
swift test

# Generate Calibre.xcodeproj from project.yml (never commit .xcodeproj)
xcodegen generate

# Build universal Release app + verify signature
make build verify

# Build and launch locally
make open

# Create Calibre-macOS.dmg
make dmg
```

## Architecture Guidelines

- **`Sources/CalibreCore/`** holds pure, deterministic, unit-testable engines (`Foundation`, `CoreGraphics`, `CoreText`, `ImageIO`, `UniformTypeIdentifiers`, `CryptoKit`). Do **not** import `SwiftUI`, `AppKit`, or `ScreenCaptureKit` here.
- **`Sources/CalibreApp/`** holds the native SwiftUI + AppKit desktop studio, floating `NSPanel` lenses, `ScreenCaptureKit` capture service, and `Vision` OCR bridge.
- **`Tests/CalibreCoreTests/`** covers every algorithm in `CalibreCore`. New heuristics (diffing, redaction patterns, color math, OCR layout) must ship with deterministic unit tests.
- Keep `Calibre.xcodeproj` untracked—always edit `project.yml` and regenerate locally.
- Preserve Calibre's **100% local, zero-telemetry** contract: never add analytics SDKs, remote endpoints, or silent background capture.

## Pull Requests

1. Fork the repository and create a feature branch from `main`.
2. Ensure `swift test` and `make build verify` pass cleanly.
3. Describe visual or behavioral changes clearly in your PR (screenshots/GIFs appreciated for UI polish).
