# Security Policy

## Privacy & Local Processing Guarantee

Calibre is designed as a **zero-telemetry, fully offline macOS utility**:
- Screen captures, pasted images, OCR text, detected secrets, and floating references remain strictly in memory or inside your local Application Support folder (`~/Library/Application Support/Calibre/`).
- No network requests are made by Calibre at runtime.
- Secret scanning and redaction execute locally via deterministic pattern matching, Shannon entropy scoring, and Luhn checksum validation.
- **Note on false negatives:** Heuristic secret detection is a strong safety net, not a formal proof. Always review redacted images and copied text before sharing externally.

## Permissions Used

| Permission | Why It Is Requested | Optional? |
| --- | --- | --- |
| **Screen Recording** | Capturing displays, windows, or regions you explicitly trigger via `ScreenCaptureKit` or region selection. | Yes — paste, open files, drag-and-drop, and **Load Sample Pair** work without granting it. |
| **Desktop Folder** (on-demand) | Reading image or PDF files you manually choose to import from Desktop via the system open dialog. | Yes |

Calibre does **not** run background screen watchers, install helper daemons, or record audio.

## Reporting a Vulnerability

If you discover a security or privacy issue (for example, a secret-masking bypass in `SecretRedactor`, path traversal in `ReferenceStore`, or unexpected data persistence), please avoid opening a public issue with exploit details.

Instead, report it privately via GitHub Security Advisories on [`solomonriaz/calibre`](https://github.com/solomonriaz/calibre/security/advisories/new). Include:
1. A concise description of the issue and potential impact.
2. Minimal reproduction steps (using **synthetic/fake** credentials only).
3. Your macOS version and Calibre build version.

You can expect an initial acknowledgement within 72 hours.
