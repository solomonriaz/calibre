import AppKit
import CoreGraphics
import Foundation
import Observation
import UniformTypeIdentifiers

enum StudioSection: String, CaseIterable, Identifiable {
    case stage
    case diff
    case redact
    case loupe

    var id: String { rawValue }

    var title: String {
        switch self {
        case .stage: return "Reference Stage"
        case .diff: return "Blink-Diff"
        case .redact: return "Redact & OCR"
        case .loupe: return "Loupe & WCAG"
        }
    }

    var shortTitle: String {
        switch self {
        case .stage: return "Stage"
        case .diff: return "Diff"
        case .redact: return "Redact"
        case .loupe: return "Loupe"
        }
    }

    var symbolName: String {
        switch self {
        case .stage: return "macwindow.on.rectangle"
        case .diff: return "square.split.2x1"
        case .redact: return "eye.slash.fill"
        case .loupe: return "eyedropper.halffull"
        }
    }
}

enum DiffDisplayMode: String, CaseIterable, Identifiable {
    case blink
    case splitWipe
    case heatmap
    case overlay

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .blink: return "Blink"
        case .splitWipe: return "Split Wipe"
        case .heatmap: return "Heat Diff"
        case .overlay: return "Overlay"
        }
    }
}

enum SwatchTarget: String, CaseIterable, Identifiable {
    case foreground
    case background

    var id: String { rawValue }
    var displayName: String { self == .foreground ? "Foreground" : "Background" }
}

enum CaptureDestination: String, CaseIterable, Identifiable {
    case stage
    case diffA
    case diffB
    case redact
    case loupe

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .stage: return "Pin to Stage"
        case .diffA: return "Diff Image A"
        case .diffB: return "Diff Image B"
        case .redact: return "Redact & OCR"
        case .loupe: return "Loupe & WCAG"
        }
    }
}

struct ToastMessage: Equatable {
    let text: String
    let isWarning: Bool
}

@MainActor
@Observable
final class CalibreState {
    // MARK: - Navigation & Global UI
    var selectedSection: StudioSection = .stage
    var hasScreenCapturePermission: Bool = ScreenCaptureService.hasPermission
    var isCommandPalettePresented = false
    var isCaptureSheetPresented = false
    var captureDestination: CaptureDestination = .stage
    var availableDisplays: [CaptureDisplayDescriptor] = []
    var availableWindows: [CaptureWindowDescriptor] = []
    var isLoadingTargets = false
    var toast: ToastMessage?
    private var toastDismissTask: Task<Void, Never>?

    // MARK: - Reference Stage
    let store = ReferenceStore()
    let panelController = FloatingPanelController()
    var references: [ReferenceItem] = []
    var referenceImages: [UUID: CGImage] = [:]
    var activePanelIDs: Set<UUID> = []
    var allGhostMode = false

    // MARK: - Blink-Diff
    var diffImageA: CGImage?
    var diffImageB: CGImage?
    var diffLabelA = "Baseline A"
    var diffLabelB = "Candidate B"
    var diffMode: DiffDisplayMode = .blink
    var diffResult: ImageDiffResult?
    var isComputingDiff = false
    var blinkHz: Double = 2.0
    var isBlinking = false
    var showingB = false
    var splitPosition: Double = 0.5
    var overlayOpacity: Double = 0.5
    var nudgeOffset: AlignmentOffset = .zero
    var pixelThreshold: Int = 10
    var showDiffBoxes = true
    private var blinkTimer: Timer?

    // MARK: - Redact & OCR
    var redactImage: CGImage?
    var redactLabel = "No capture loaded"
    var ocrLines: [OCRLine] = []
    var ocrMode: OCRLayoutMode = .readingOrder
    var redactOutputText = true
    var redactionStyle: RedactionStyle = .solidBar
    var redactionPadding: Double = 4.0
    var enabledCategories: Set<SecretCategory> = SecretCategory.defaultSet
    var findings: [RedactionFinding] = []
    var redactedPreview: CGImage?
    var showOriginalInRedact = false
    var isRunningOCR = false
    var defaultGridStep: Int = 8

    // MARK: - Loupe & WCAG
    var loupeImage: CGImage?
    var loupeLabel = "Sample Canvas"
    var cursorPixel: (x: Int, y: Int)?
    var sampledColor: RGBAColor = .opticalCyan
    var foregroundColor: RGBAColor = .white
    var backgroundColor: RGBAColor = .obsidian
    var activeSwatchTarget: SwatchTarget = .foreground
    var sampleRadius: Int = 0
    var selectedColorFormat: ColorFormat = .oklch
    var loupeSourceScale: Double = 1.0
    var rulerStart: CGPoint?
    var rulerEnd: CGPoint?
    var isRulerMode = false

    init() {
        loadSavedReferences()
        seedSampleWorkspace()
    }

    // MARK: - Persistence

    func loadSavedReferences() {
        references = store.load()
        for item in references {
            if let image = store.loadImage(fileName: item.imageFileName) {
                referenceImages[item.id] = image
            }
        }
    }

    private func persistReferences() {
        do {
            try store.save(references)
        } catch {
            showToast("Failed to save references: \(error.localizedDescription)", isWarning: true)
        }
    }

    // MARK: - Permissions & Toasts

    func refreshPermissionStatus() {
        hasScreenCapturePermission = ScreenCaptureService.hasPermission
    }

    func requestScreenPermission() {
        _ = ScreenCaptureService.requestPermission()
        refreshPermissionStatus()
        if !hasScreenCapturePermission {
            ScreenCaptureService.openScreenRecordingSettings()
        }
    }

    func showToast(_ text: String, isWarning: Bool = false) {
        toast = ToastMessage(text: text, isWarning: isWarning)
        toastDismissTask?.cancel()
        toastDismissTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(2.8))
            guard !Task.isCancelled else { return }
            self?.toast = nil
        }
    }

    // MARK: - Instant Zero-Permission Sandbox

    func seedSampleWorkspace() {
        guard let sample = CaptureSynthesizer.makeSamplePair() else { return }
        diffImageA = sample.imageA
        diffImageB = sample.imageB
        diffLabelA = "Sample Baseline"
        diffLabelB = "Sample Candidate"
        nudgeOffset = .zero
        recomputeDiff()

        redactImage = sample.imageA
        redactLabel = "Sample Release Gate Card"
        ocrLines = sample.sampleOCRLines
        rebuildRedactions()

        loupeImage = sample.imageA
        loupeLabel = "Sample Release Gate Card"
        foregroundColor = RGBAColor(red8: 0x0A, green8: 0x0B, blue8: 0x0E)
        backgroundColor = .opticalCyan
        sampledColor = .opticalCyan
    }

    func loadSamplePairAndOpenDiff(alsoPinToStage: Bool = false) {
        seedSampleWorkspace()
        if alsoPinToStage, let image = diffImageA {
            pinImage(image, title: "Sample Baseline Card", tag: "Sample")
        }
        selectedSection = .diff
        showToast("Loaded sample UI pair — zero permissions needed")
    }

    // MARK: - Reference Stage Actions

    func pinImage(_ image: CGImage, title: String, tag: String = "Spec") {
        let id = UUID()
        let fileName = "\(id.uuidString).png"
        do {
            _ = try store.saveImage(image, fileName: fileName)
        } catch {
            showToast("Could not write reference PNG: \(error.localizedDescription)", isWarning: true)
            return
        }

        let item = ReferenceItem(
            id: id,
            title: title,
            imageFileName: fileName,
            opacity: 0.85,
            isClickThrough: false,
            zoom: 1.0,
            blendMode: .normal,
            isGrayscale: false,
            showGrid: false,
            gridStep: defaultGridStep,
            showCrosshair: false,
            tag: tag,
            pixelWidth: image.width,
            pixelHeight: image.height
        )
        references.insert(item, at: 0)
        referenceImages[id] = image
        persistReferences()
        showToast("Pinned \"\(item.title)\" to Reference Stage")
    }

    func updateReference(_ updated: ReferenceItem) {
        var clean = updated
        clean.sanitize()
        guard let idx = references.firstIndex(where: { $0.id == clean.id }) else { return }
        references[idx] = clean
        panelController.updateItem(clean)
        persistReferences()
    }

    func deleteReference(id: UUID) {
        guard let idx = references.firstIndex(where: { $0.id == id }) else { return }
        let removed = references.remove(at: idx)
        panelController.close(id: id)
        activePanelIDs.remove(id)
        referenceImages.removeValue(forKey: id)
        store.deleteImage(fileName: removed.imageFileName)
        persistReferences()
        showToast("Removed \"\(removed.title)\"")
    }

    func toggleFloatingLens(for id: UUID) {
        if activePanelIDs.contains(id) {
            panelController.close(id: id)
            activePanelIDs.remove(id)
            return
        }
        guard let item = references.first(where: { $0.id == id }),
              let image = referenceImages[id] ?? store.loadImage(fileName: item.imageFileName) else {
            showToast("Reference image file is unavailable", isWarning: true)
            return
        }
        referenceImages[id] = image
        panelController.openOrFocus(
            item: item,
            image: image,
            onUpdate: { [weak self] updated in
                guard let self else { return }
                if let idx = self.references.firstIndex(where: { $0.id == updated.id }) {
                    self.references[idx] = updated
                    self.persistReferences()
                }
            },
            onCopyPNG: { [weak self] img in
                self?.copyImageToPasteboard(img, label: "Lens PNG")
            },
            onClose: { [weak self] closedID in
                self?.activePanelIDs.remove(closedID)
            }
        )
        activePanelIDs.insert(id)
        allGhostMode = references
            .filter { activePanelIDs.contains($0.id) }
            .allSatisfy(\.isClickThrough) && !activePanelIDs.isEmpty
    }

    func toggleAllGhostMode() {
        guard !activePanelIDs.isEmpty else {
            showToast("Float a reference lens first to toggle Ghost Mode", isWarning: true)
            return
        }
        allGhostMode.toggle()
        for idx in references.indices where activePanelIDs.contains(references[idx].id) {
            references[idx].isClickThrough = allGhostMode
        }
        panelController.setAllClickThrough(allGhostMode)
        persistReferences()
        showToast(allGhostMode ? "Ghost Mode ON — lenses are click-through" : "Ghost Mode OFF — lenses are interactive")
    }

    func closeAllLenses() {
        panelController.closeAll()
        activePanelIDs.removeAll()
        allGhostMode = false
        showToast("Closed all floating lenses")
    }

    func sendReference(_ item: ReferenceItem, to destination: CaptureDestination) {
        guard let image = referenceImages[item.id] ?? store.loadImage(fileName: item.imageFileName) else {
            showToast("Reference image unavailable", isWarning: true)
            return
        }
        routeImage(image, label: item.title, to: destination)
    }

    // MARK: - Capture / Import Routing

    func routeImage(_ image: CGImage, label: String, to destination: CaptureDestination) {
        switch destination {
        case .stage:
            pinImage(image, title: label, tag: "Capture")
            selectedSection = .stage
        case .diffA:
            diffImageA = image
            diffLabelA = label
            nudgeOffset = .zero
            selectedSection = .diff
            recomputeDiff()
            showToast("Loaded Diff Image A")
        case .diffB:
            diffImageB = image
            diffLabelB = label
            nudgeOffset = .zero
            selectedSection = .diff
            recomputeDiff()
            showToast("Loaded Diff Image B")
        case .redact:
            redactImage = image
            redactLabel = label
            ocrLines = []
            findings = []
            redactedPreview = image
            selectedSection = .redact
            runVisionOCR()
        case .loupe:
            loupeImage = image
            loupeLabel = label
            rulerStart = nil
            rulerEnd = nil
            selectedSection = .loupe
            showToast("Loaded image into Loupe & WCAG")
        }
    }

    func captureRegion(to destination: CaptureDestination? = nil) {
        let target = destination ?? activeDestination
        Task {
            if let image = await ScreenCaptureService.captureInteractiveRegion() {
                hasScreenCapturePermission = ScreenCaptureService.hasPermission
                let stamp = Self.timeStampLabel(prefix: "Region")
                routeImage(image, label: stamp, to: target)
            } else {
                refreshPermissionStatus()
            }
        }
    }

    func openCapturePicker(for destination: CaptureDestination? = nil) {
        captureDestination = destination ?? activeDestination
        refreshPermissionStatus()
        isCaptureSheetPresented = true
        guard hasScreenCapturePermission else { return }
        isLoadingTargets = true
        Task {
            do {
                let targets = try await ScreenCaptureService.listTargets()
                availableDisplays = targets.displays
                availableWindows = targets.windows
            } catch {
                showToast(error.localizedDescription, isWarning: true)
            }
            isLoadingTargets = false
        }
    }

    func captureDisplay(_ descriptor: CaptureDisplayDescriptor) {
        isCaptureSheetPresented = false
        Task {
            do {
                let image = try await ScreenCaptureService.captureDisplay(descriptor)
                routeImage(image, label: descriptor.title, to: captureDestination)
            } catch {
                showToast(error.localizedDescription, isWarning: true)
            }
        }
    }

    func captureWindow(_ descriptor: CaptureWindowDescriptor) {
        isCaptureSheetPresented = false
        Task {
            do {
                let image = try await ScreenCaptureService.captureWindow(descriptor)
                routeImage(image, label: descriptor.title, to: captureDestination)
            } catch {
                showToast(error.localizedDescription, isWarning: true)
            }
        }
    }

    func pasteImageFromClipboard(to destination: CaptureDestination? = nil) {
        let target = destination ?? activeDestination
        let pb = NSPasteboard.general
        if let pngData = pb.data(forType: .png), let image = ImageUtilities.decodeImage(from: pngData) {
            routeImage(image, label: Self.timeStampLabel(prefix: "Paste"), to: target)
            return
        }
        if let nsImage = NSImage(pasteboard: pb),
           let cgImage = nsImage.cgImage(forProposedRect: nil, context: nil, hints: nil) {
            routeImage(cgImage, label: Self.timeStampLabel(prefix: "Paste"), to: target)
            return
        }
        if let fileURL = pb.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true])?.first as? URL,
           let image = ImageUtilities.loadImage(from: fileURL) {
            routeImage(image, label: fileURL.deletingPathExtension().lastPathComponent, to: target)
            return
        }
        showToast("Clipboard does not contain an image", isWarning: true)
    }

    func openFilePicker(to destination: CaptureDestination? = nil) {
        let target = destination ?? activeDestination
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.allowedContentTypes = [.image, .png, .jpeg, .tiff, .heic, .pdf]
        panel.prompt = "Import"

        guard panel.runModal() == .OK, let url = panel.url else { return }
        if let image = ImageUtilities.loadImage(from: url) {
            routeImage(image, label: url.deletingPathExtension().lastPathComponent, to: target)
        } else {
            showToast("Could not decode image file", isWarning: true)
        }
    }

    var activeDestination: CaptureDestination {
        switch selectedSection {
        case .stage: return .stage
        case .diff: return diffImageA == nil ? .diffA : .diffB
        case .redact: return .redact
        case .loupe: return .loupe
        }
    }

    // MARK: - Blink-Diff Engine

    func recomputeDiff() {
        guard let imageA = diffImageA, let imageB = diffImageB else {
            diffResult = nil
            return
        }
        let threshold = pixelThreshold
        let offset = nudgeOffset
        isComputingDiff = true

        Task.detached(priority: .userInitiated) { [weak self] in
            let options = ImageDiffOptions(
                pixelThreshold: threshold,
                minRegionPixels: 16,
                maxRegions: 24,
                regionMergeGap: 8.0,
                maxAlignmentRadius: 6,
                applyOffset: offset,
                generateHeatmap: true
            )
            let result = ImageDiffEngine.compare(imageA: imageA, imageB: imageB, options: options)
            await MainActor.run {
                self?.diffResult = result
                self?.isComputingDiff = false
            }
        }
    }

    func autoAlignDiff() {
        guard let imageA = diffImageA, let imageB = diffImageB else { return }
        let residual = diffResult?.bestOffset ?? ImageDiffEngine.estimateAlignmentOffset(imageA: imageA, imageB: imageB, maxRadius: 8)
        let newOffset = AlignmentOffset(
            dx: nudgeOffset.dx + residual.dx,
            dy: nudgeOffset.dy + residual.dy,
            meanAbsoluteError: residual.meanAbsoluteError
        )
        nudgeOffset = newOffset
        recomputeDiff()
        showToast("Aligned B by dx:\(newOffset.dx)px dy:\(newOffset.dy)px")
    }

    func nudgeDiff(dx: Int, dy: Int) {
        nudgeOffset = AlignmentOffset(dx: nudgeOffset.dx + dx, dy: nudgeOffset.dy + dy, meanAbsoluteError: 0)
        recomputeDiff()
    }

    func resetDiffOffset() {
        nudgeOffset = .zero
        recomputeDiff()
    }

    func swapDiffImages() {
        let tmpImg = diffImageA
        let tmpLabel = diffLabelA
        diffImageA = diffImageB
        diffLabelA = diffLabelB
        diffImageB = tmpImg
        diffLabelB = tmpLabel
        nudgeOffset = AlignmentOffset(dx: -nudgeOffset.dx, dy: -nudgeOffset.dy, meanAbsoluteError: 0)
        recomputeDiff()
    }

    func toggleBlinking() {
        if isBlinking {
            stopBlinking()
        } else {
            startBlinking()
        }
    }

    func startBlinking() {
        stopBlinking()
        isBlinking = true
        let interval = 1.0 / max(0.5, min(blinkHz, 6.0))
        blinkTimer = Timer.scheduledTimer(withTimeInterval: interval, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.showingB.toggle()
            }
        }
    }

    func stopBlinking() {
        blinkTimer?.invalidate()
        blinkTimer = nil
        isBlinking = false
    }

    func updateBlinkFrequency(_ hz: Double) {
        blinkHz = min(max(hz, 0.5), 6.0)
        if isBlinking {
            startBlinking()
        }
    }

    func exportDiffPNG() {
        let imageToSave: CGImage?
        switch diffMode {
        case .heatmap:
            imageToSave = diffResult?.heatmap
        case .splitWipe:
            if let a = diffImageA, let b = diffImageB {
                imageToSave = ImageDiffEngine.makeSplitWipe(imageA: a, imageB: b, splitFraction: splitPosition, offset: nudgeOffset)
            } else {
                imageToSave = nil
            }
        case .overlay:
            if let a = diffImageA, let b = diffImageB {
                imageToSave = ImageDiffEngine.makeOverlay(imageA: a, imageB: b, opacityB: overlayOpacity, offset: nudgeOffset)
            } else {
                imageToSave = nil
            }
        case .blink:
            imageToSave = diffResult?.heatmap ?? diffImageB ?? diffImageA
        }

        guard let image = imageToSave else {
            showToast("No diff image available to export", isWarning: true)
            return
        }
        saveImageWithPanel(image, suggestedName: "calibre-diff.png")
    }

    // MARK: - Redact & OCR Engine

    func runVisionOCR() {
        guard let image = redactImage else {
            showToast("Load an image before running OCR", isWarning: true)
            return
        }
        isRunningOCR = true
        Task {
            do {
                let recognized = try await VisionOCRService.recognizeLines(in: image)
                ocrLines = recognized
                rebuildRedactions()
                showToast("Recognized \(recognized.count) lines · \(findings.count) secrets flagged")
            } catch {
                showToast("OCR failed: \(error.localizedDescription)", isWarning: true)
            }
            isRunningOCR = false
        }
    }

    func rebuildRedactions() {
        guard let image = redactImage else {
            findings = []
            redactedPreview = nil
            return
        }
        let doc = OCRLayoutEngine.analyze(
            lines: ocrLines,
            imageWidth: Double(image.width),
            imageHeight: Double(image.height),
            mode: ocrMode,
            redactOutputText: redactOutputText,
            enabledCategories: enabledCategories,
            redactionPadding: redactionPadding
        )
        findings = doc.findings
        renderRedactedPreview()
    }

    func renderRedactedPreview() {
        guard let image = redactImage else {
            redactedPreview = nil
            return
        }
        redactedPreview = ImageUtilities.applyRedactions(to: image, findings: findings, style: redactionStyle) ?? image
    }

    func toggleFinding(id: UUID) {
        guard let idx = findings.firstIndex(where: { $0.id == id }) else { return }
        findings[idx].isEnabled.toggle()
        renderRedactedPreview()
    }

    func toggleCategory(_ category: SecretCategory) {
        if enabledCategories.contains(category) {
            enabledCategories.remove(category)
        } else {
            enabledCategories.insert(category)
        }
        rebuildRedactions()
    }

    var currentOCRDocument: OCRDocument {
        let w = Double(redactImage?.width ?? CaptureSynthesizer.sampleWidth)
        let h = Double(redactImage?.height ?? CaptureSynthesizer.sampleHeight)
        return OCRLayoutEngine.analyze(
            lines: ocrLines,
            imageWidth: w,
            imageHeight: h,
            mode: ocrMode,
            redactOutputText: redactOutputText,
            enabledCategories: enabledCategories,
            redactionPadding: redactionPadding
        )
    }

    func copyRedactedPNG() {
        guard let image = redactedPreview ?? redactImage else {
            showToast("Nothing to copy", isWarning: true)
            return
        }
        copyImageToPasteboard(image, label: "Redacted PNG")
    }

    func saveRedactedPNG() {
        guard let image = redactedPreview ?? redactImage else {
            showToast("Nothing to save", isWarning: true)
            return
        }
        saveImageWithPanel(image, suggestedName: "calibre-redacted.png")
    }

    func copyOCRText() {
        let text = currentOCRDocument.formattedText
        guard !text.isEmpty else {
            showToast("No OCR text to copy", isWarning: true)
            return
        }
        copyStringToPasteboard(text, label: ocrMode.displayName)
    }

    // MARK: - Loupe & WCAG

    func sampleLoupe(atPixelX x: Int, y: Int, commitToSwatch: Bool) {
        guard let image = loupeImage else { return }
        let clampedX = min(max(0, x), image.width - 1)
        let clampedY = min(max(0, y), image.height - 1)
        cursorPixel = (clampedX, clampedY)
        guard let color = ImageUtilities.sampleColor(in: image, x: clampedX, y: clampedY, radius: sampleRadius) else {
            return
        }
        sampledColor = color
        if commitToSwatch {
            if activeSwatchTarget == .foreground {
                foregroundColor = color
            } else {
                backgroundColor = color
            }
            showToast("Set \(activeSwatchTarget.displayName) to \(ColorMetrics.format(color, as: .hex))")
        }
    }

    func swapSwatches() {
        let tmp = foregroundColor
        foregroundColor = backgroundColor
        backgroundColor = tmp
    }

    func copyFormattedColor(_ color: RGBAColor, format: ColorFormat? = nil) {
        let fmt = format ?? selectedColorFormat
        let value = ColorMetrics.format(color, as: fmt)
        copyStringToPasteboard(value, label: fmt.label)
    }

    var wcagReport: WCAGReport {
        ColorMetrics.evaluateWCAG(foreground: foregroundColor, background: backgroundColor)
    }

    var deltaEValue: Double {
        ColorMetrics.deltaE76(foregroundColor, backgroundColor)
    }

    var rulerSpacingReport: SpacingReport? {
        guard let start = rulerStart, let end = rulerEnd else { return nil }
        let dist = hypot(Double(end.x - start.x), Double(end.y - start.y))
        return ColorMetrics.spacingReport(pixels: dist, sourceScale: loupeSourceScale)
    }

    // MARK: - Pasteboard & Save Helpers

    func copyImageToPasteboard(_ image: CGImage, label: String) {
        let pb = NSPasteboard.general
        pb.clearContents()
        let nsImage = NSImage(cgImage: image, size: NSSize(width: image.width, height: image.height))
        pb.writeObjects([nsImage])
        if let png = ImageUtilities.pngData(from: image) {
            pb.setData(png, forType: .png)
        }
        showToast("Copied \(label) to clipboard")
    }

    func copyStringToPasteboard(_ value: String, label: String) {
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(value, forType: .string)
        showToast("Copied \(label): \(value.prefix(40))")
    }

    func saveImageWithPanel(_ image: CGImage, suggestedName: String) {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.png]
        panel.nameFieldStringValue = suggestedName
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try ImageUtilities.savePNG(image, to: url)
            showToast("Saved \(url.lastPathComponent)")
        } catch {
            showToast("Save failed: \(error.localizedDescription)", isWarning: true)
        }
    }

    private static func timeStampLabel(prefix: String) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm:ss"
        return "\(prefix) \(formatter.string(from: Date()))"
    }
}
