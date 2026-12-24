<p align="center">
  <img src="./docs/assets/icon.png" width="128" height="128" alt="Calibre app icon" />
</p>

<h1 align="center">Calibre</h1>

<p align="center">
  <strong>A Mac app for checking designs against the real thing.</strong><br />
  Float a design over your running app, compare two screenshots, hide secrets before you share one, and check color contrast. Everything stays on your Mac.
</p>

<p align="center">
  <a href="https://github.com/solomonriaz/calibre/actions/workflows/ci.yml">
    <img src="https://github.com/solomonriaz/calibre/actions/workflows/ci.yml/badge.svg" alt="macOS CI" />
  </a>
  <a href="./LICENSE">
    <img src="https://img.shields.io/badge/license-MIT-38BDF8.svg" alt="MIT License" />
  </a>
  <img src="https://img.shields.io/badge/macOS-14.0%2B-818CF8.svg" alt="macOS 14.0+" />
  <img src="https://img.shields.io/badge/Swift-5.10-F59E0B.svg" alt="Swift 5.10" />
  <img src="https://img.shields.io/badge/telemetry-zero-22C55E.svg" alt="Zero Telemetry" />
</p>

---

## Why Calibre?

Designers and engineers bounce between five disconnected tools just to verify a screen: pinning a Figma export over a simulator, eyeballing a 2px regression, scrubbing API keys out of a bug-report screenshot, extracting a table via OCR, and sampling hex values to check WCAG contrast.

**Calibre** fuses those workflows into one native, keyboard-driven macOS desktop studio built with `SwiftUI`, `AppKit`, `ScreenCaptureKit`, `Vision`, and `CoreGraphics` — with zero cloud dependencies and zero telemetry.

---

## Features

### 1. Reference Stage & Ghost Lenses
- Pin screenshots, Figma exports, or page 1 of a PDF into floating, borderless `NSPanel` lenses that stay above every app and full-screen Space.
- **Ghost Mode (`⌥⌘G`)**: Toggle dynamic click-through (`ignoresMouseEvents`) across every active lens so you can interact directly with your running app underneath a translucent spec.
- Precision overlays: adjustable opacity, zoom (`50%–400%`), optical blend/filter tint (`Normal`, `Difference`, `Multiply`, `Screen`), grayscale mode, `8px`/`16px`/`32px` grid, and center crosshair.
- Atomic local persistence inside `~/Library/Application Support/Calibre/`.

### 2. Blink-Diff & Alignment Inspector
- Four inspection modes:
  - **Blink**: Timer-driven `0.5–6.0 Hz` A/B flip (plus manual toggle) that makes 1px shifts leap off the screen.
  - **Split Wipe**: Interactive draggable vertical comparator.
  - **Heat Diff**: Cyan/magenta pixel-delta heatmap layered over a darkened reference frame.
  - **Overlay**: Continuous alpha crossfade.
- Real byte-buffer analysis: **SSIM-inspired structural similarity (`0–100%`)**, exact changed pixel count & percentage, **connected-component bounding boxes** of changed regions, and **coarse-to-fine `dx/dy` translation offset detection** (±6px default).
- 1px alignment nudge pad + one-click **Auto-Align** and **Export Diff PNG**.

### 3. On-Device OCR & Smart Secret Redaction
- Local Apple `Vision` (`VNRecognizeTextRequest`, accurate mode with language correction disabled for code/tokens).
- Deterministic secret & PII scanner combining regex signatures, **Shannon entropy filtering**, and **Luhn checksum verification**:
  - AWS access keys (`AKIA` / `ASIA`)
  - GitHub tokens (`ghp_`, `gho_`, `github_pat_`)
  - OpenAI / Anthropic / Stripe keys (`sk-`, `sk-ant-`, `sk_live_`, `rk_live_`, `pk_live_` and their `_test_` forms)
  - Slack tokens (`xox[baprs]-`)
  - JWTs (`eyJ…`) & `Bearer` headers
  - PEM private key blocks
  - Luhn-verified credit cards, emails, IPv4 addresses, and phone numbers
- Three pure-CoreGraphics masking styles: **Solid Obsidian**, **Mosaic (Pixelate)**, and **Multi-Pass Box Blur** — zero fragile `CIKernel` strings.
- Smart layout extraction: **Reading Order**, **Markdown Table**, **TSV**, and **Monospace Indentation**, with optional secret scrubbing right in the copied text.

### 4. Pixel Loupe, WCAG 2.1 & Spacing Ruler
- Interactive live pixel loupe with magnified reticle and configurable sample radius (`1×1`, `3×3`, `7×7`).
- Foreground & Background swatch pairing with live **WCAG 2.1 contrast ratio** and AA/AAA badges for normal text, large text, and UI components.
- **CIE76 `ΔE`** perceptual color distance between sampled colors.
- One-click formatting copy: `HEX`, `HEXA`, `RGB`, `HSL`, `OKLCH`, SwiftUI `Color(...)`, and CSS custom property.
- Two-point spacing ruler reporting exact pixels, `@1x`/`@2x`/`@3x` values, and the nearest **Tailwind spacing token**.

### 5. Instant Sandbox — Zero Permissions Required to Try
Click **Load Sample Pair** from the Studio, Menu Bar, or `⌘K` Command Palette to explore Blink-Diff, Secret Redaction, OCR layout parsing, and Loupe/WCAG with a synthetic dark-mode UI pair (complete with a 2px pill shift, accent color regression, and realistic fake credentials) before ever granting Screen Recording permission.

---

## Architecture

```mermaid
flowchart TD
    subgraph App["CalibreApp (SwiftUI + AppKit)"]
        UI["StudioView\n(Stage · Blink-Diff · Redact & OCR · Loupe)"]
        MB["MenuBarExtra & ⌘K Command Palette"]
        FP["FloatingPanelController\n(NSPanel · Ghost Mode)"]
        SC["ScreenCaptureService\n(ScreenCaptureKit + screencapture)"]
        VO["VisionOCRService\n(VNRecognizeTextRequest)"]
        ST["CalibreState (@MainActor @Observable)"]
    end

    subgraph Core["CalibreCore (Pure, Testable Swift)"]
        CM["ColorMetrics\n(WCAG 2.1 · ΔE76 · OKLCH · Tailwind)"]
        SR["SecretRedactor\n(Entropy · Luhn · Box Merge)"]
        ID["ImageDiffEngine\n(SSIM · Regions · dx/dy Align)"]
        OL["OCRLayoutEngine\n(Reading Order · MD Table · TSV)"]
        RS["ReferenceStore\n(Atomic JSON Persistence)"]
        IU["ImageUtilities\n(CoreGraphics Redact/PNG/Sample)"]
        CS["CaptureSynthesizer\n(Sample UI Pair Generator)"]
    end

    UI --> ST
    MB --> ST
    ST --> FP
    ST --> SC
    ST --> VO
    VO --> OL
    ST --> CM
    ST --> SR
    ST --> ID
    ST --> OL
    ST --> RS
    ST --> IU
    ST --> CS
```

---

## Keyboard Shortcuts

| Shortcut | Action |
| --- | --- |
| `⌘K` | Open Command Palette |
| `⌘1` – `⌘4` | Switch between Reference Stage, Blink-Diff, Redact & OCR, and Loupe & WCAG |
| `⇧⌘1` | Capture Region (crosshair) |
| `⇧⌘2` | Open Display / Window Capture Picker |
| `⌥⌘G` | Toggle Ghost Mode (click-through) on all floating lenses |
| `⌥⌘B` | Toggle Blink-Diff timer |
| `Space` | Manual A/B flip (in Blink-Diff) |
| `⌘V` | Paste image into the active workbench |
| `⌘,` | Open Settings |

---

## Permissions & Privacy

| Permission | Purpose | Required? |
| --- | --- | --- |
| **Screen Recording** | Capturing displays, windows, or regions you explicitly trigger. | Optional — Paste, Open File, Drag-and-Drop, and **Load Sample Pair** work without it. |
| **Desktop Folder** | Reading files you explicitly select from Desktop in the Open dialog. | Optional |

**Calibre guarantees:**
- No analytics, crash reporters, or network calls.
- No continuous background screen recording or audio capture.
- Captured frames and OCR results stay strictly local on your Mac.

---

## Installation & Build

### Download Release DMG
1. Download `Calibre-macOS.dmg` from the latest [GitHub Release](https://github.com/solomonriaz/calibre/releases).
2. Drag **Calibre** into `/Applications`.
3. Because open-source releases are **ad-hoc signed** (not notarized with a paid Apple Developer ID), macOS Gatekeeper may warn on first launch. Clear the quarantine flag once:

```bash
xattr -cr /Applications/Calibre.app
```

Then open **Calibre** normally.

### Build from Source

```bash
git clone https://github.com/solomonriaz/calibre.git
cd calibre

# Run pure CalibreCore unit tests
swift test

# Install XcodeGen (if needed) and build universal arm64 + x86_64 Release app
brew install xcodegen
make dmg
```

The signed universal bundle is built at `build/DerivedData/Build/Products/Release/Calibre.app`, and the installer at `build/Calibre-macOS.dmg`.

---

## Part of the Studio Utility Suite

Explore sibling open-source native macOS utilities crafted with the same local-first philosophy:
- **[Kestrel](https://github.com/solomonriaz/kestrel)** — Companion macOS developer utility in the suite.
- **[Sluice](https://github.com/solomonriaz/sluice)** — Companion macOS workflow utility in the suite.

---

## License

Released under the [MIT License](./LICENSE) © 2026 Solomon.
