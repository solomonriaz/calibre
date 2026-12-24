import CoreGraphics
import Foundation

/// Categories of secrets and PII detected locally on-device.
public enum SecretCategory: String, CaseIterable, Identifiable, Codable, Sendable {
    case awsKey
    case githubToken
    case apiKey
    case slackToken
    case jwt
    case bearerToken
    case privateKey
    case creditCard
    case email
    case ipv4
    case phone

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .awsKey: return "AWS Key"
        case .githubToken: return "GitHub Token"
        case .apiKey: return "API Secret"
        case .slackToken: return "Slack Token"
        case .jwt: return "JWT"
        case .bearerToken: return "Bearer Header"
        case .privateKey: return "Private Key"
        case .creditCard: return "Credit Card"
        case .email: return "Email"
        case .ipv4: return "IPv4"
        case .phone: return "Phone"
        }
    }

    public var symbolName: String {
        switch self {
        case .awsKey, .githubToken, .apiKey, .slackToken, .privateKey:
            return "key.fill"
        case .jwt, .bearerToken:
            return "lock.shield.fill"
        case .creditCard:
            return "creditcard.fill"
        case .email:
            return "envelope.fill"
        case .ipv4:
            return "network"
        case .phone:
            return "phone.fill"
        }
    }

    public var placeholderToken: String {
        switch self {
        case .awsKey: return "[REDACTED_AWS_KEY]"
        case .githubToken: return "[REDACTED_GITHUB_TOKEN]"
        case .apiKey: return "[REDACTED_API_KEY]"
        case .slackToken: return "[REDACTED_SLACK_TOKEN]"
        case .jwt: return "[REDACTED_JWT]"
        case .bearerToken: return "Bearer [REDACTED]"
        case .privateKey: return "[REDACTED_PRIVATE_KEY]"
        case .creditCard: return "[REDACTED_CARD]"
        case .email: return "[REDACTED_EMAIL]"
        case .ipv4: return "[REDACTED_IP]"
        case .phone: return "[REDACTED_PHONE]"
        }
    }

    public var defaultEnabled: Bool {
        switch self {
        case .ipv4:
            return false
        default:
            return true
        }
    }

    public var severityRank: Int {
        switch self {
        case .privateKey: return 100
        case .awsKey, .githubToken, .apiKey, .slackToken: return 95
        case .jwt, .bearerToken: return 90
        case .creditCard: return 85
        case .email: return 50
        case .phone: return 45
        case .ipv4: return 30
        }
    }

    public static var defaultSet: Set<SecretCategory> {
        Set(allCases.filter(\.defaultEnabled))
    }
}

public enum RedactionStyle: String, CaseIterable, Identifiable, Codable, Sendable {
    case solidBar
    case pixelate
    case blur

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .solidBar: return "Obsidian Bar"
        case .pixelate: return "Mosaic"
        case .blur: return "Box Blur"
        }
    }
}

/// Top-left-origin pixel rectangle (`y = 0` at the top edge of the image).
public struct PixelRect: Codable, Sendable, Equatable, Hashable {
    public var x: Double
    public var y: Double
    public var width: Double
    public var height: Double

    public init(x: Double, y: Double, width: Double, height: Double) {
        self.x = x
        self.y = y
        self.width = max(0.0, width)
        self.height = max(0.0, height)
    }

    public var minX: Double { x }
    public var minY: Double { y }
    public var maxX: Double { x + width }
    public var maxY: Double { y + height }
    public var area: Double { width * height }

    public var cgRect: CGRect {
        CGRect(x: x, y: y, width: width, height: height)
    }

    public func expanded(by padding: Double, withinWidth imageWidth: Double, height imageHeight: Double) -> PixelRect {
        let nx = max(0.0, x - padding)
        let ny = max(0.0, y - padding)
        let nMaxX = min(imageWidth, maxX + padding)
        let nMaxY = min(imageHeight, maxY + padding)
        return PixelRect(x: nx, y: ny, width: max(0.0, nMaxX - nx), height: max(0.0, nMaxY - ny))
    }

    public func intersects(_ other: PixelRect, gap: Double = 0.0) -> Bool {
        let separated = (maxX + gap) < other.minX
            || (other.maxX + gap) < minX
            || (maxY + gap) < other.minY
            || (other.maxY + gap) < minY
        return !separated
    }

    public func union(_ other: PixelRect) -> PixelRect {
        let nx = min(minX, other.minX)
        let ny = min(minY, other.minY)
        let nMaxX = max(maxX, other.maxX)
        let nMaxY = max(maxY, other.maxY)
        return PixelRect(x: nx, y: ny, width: nMaxX - nx, height: nMaxY - ny)
    }
}

public struct SecretMatch: Sendable, Equatable {
    public let category: SecretCategory
    public let range: Range<String.Index>
    public let charOffset: Int
    public let charLength: Int
    public let matchedText: String
    public let maskedPreview: String
    public let confidence: Double
    public let entropy: Double

    public init(
        category: SecretCategory,
        range: Range<String.Index>,
        charOffset: Int,
        charLength: Int,
        matchedText: String,
        maskedPreview: String,
        confidence: Double,
        entropy: Double
    ) {
        self.category = category
        self.range = range
        self.charOffset = charOffset
        self.charLength = charLength
        self.matchedText = matchedText
        self.maskedPreview = maskedPreview
        self.confidence = confidence
        self.entropy = entropy
    }
}

public struct RedactionFinding: Identifiable, Codable, Sendable, Equatable {
    public let id: UUID
    public let category: SecretCategory
    public let matchedPreview: String
    public let rawLength: Int
    public let confidence: Double
    public let entropy: Double
    public let rect: PixelRect
    public let sourceText: String
    public var isEnabled: Bool

    public init(
        id: UUID = UUID(),
        category: SecretCategory,
        matchedPreview: String,
        rawLength: Int,
        confidence: Double,
        entropy: Double,
        rect: PixelRect,
        sourceText: String,
        isEnabled: Bool = true
    ) {
        self.id = id
        self.category = category
        self.matchedPreview = matchedPreview
        self.rawLength = rawLength
        self.confidence = min(max(confidence, 0.0), 1.0)
        self.entropy = entropy
        self.rect = rect
        self.sourceText = sourceText
        self.isEnabled = isEnabled
    }
}

/// Pure, deterministic secret & PII detector with Shannon entropy checks, Luhn verification,
/// Vision bottom-left to pixel top-left coordinate mapping, and overlapping box merging.
public enum SecretRedactor {
    private struct PatternSpec {
        let category: SecretCategory
        let regex: NSRegularExpression
        let minEntropy: Double
        let baseConfidence: Double
        let captureGroup: Int
        let requiresLuhn: Bool
    }

    private static let compiledPatterns: [PatternSpec] = {
        let rawSpecs: [(SecretCategory, String, Double, Double, Int, Bool)] = [
            // Private key PEM blocks. Without an END line, everything after the header may be the key.
            (.privateKey, "-----BEGIN [A-Z0-9 ]*PRIVATE KEY-----(?:[\\s\\S]*?-----END [A-Z0-9 ]*PRIVATE KEY-----|[\\s\\S]*)", 0.0, 0.99, 0, false),
            // AWS Access Key IDs (AKIA/ASIA).
            (.awsKey, "\\b((?:AKIA|ASIA)[0-9A-Z]{16})\\b", 3.0, 0.96, 1, false),
            // GitHub classic & fine-grained PATs / OAuth tokens.
            (.githubToken, "\\b((?:ghp|gho|ghu|ghs|ghr)_[A-Za-z0-9]{20,255}|github_pat_[A-Za-z0-9_]{22,255})\\b", 3.4, 0.98, 1, false),
            // Slack tokens.
            (.slackToken, "\\b(xox[baprs]-[A-Za-z0-9-]{16,120})\\b", 3.2, 0.97, 1, false),
            // OpenAI / Anthropic / Stripe keys.
            (.apiKey, "\\b((?:sk-ant-[A-Za-z0-9_-]{16,}|sk-(?:proj-|live-|test-)?[A-Za-z0-9_-]{18,}|(?:sk|rk|pk)_(?:live|test)_[A-Za-z0-9]{16,}))\\b", 3.3, 0.94, 1, false),
            // JWTs (header.payload.signature).
            (.jwt, "\\b(eyJ[A-Za-z0-9_-]{8,}\\.eyJ[A-Za-z0-9_-]{8,}\\.[A-Za-z0-9_-]{8,})\\b", 3.5, 0.95, 1, false),
            // Bearer authorization headers.
            (.bearerToken, "(?i)\\b(Bearer\\s+[A-Za-z0-9._~+/=-]{16,})\\b", 3.2, 0.91, 1, false),
            // Potential payment card numbers (verified by Luhn).
            (.creditCard, "(?<!\\d)(\\d(?:[ -]?\\d){12,18})(?!\\d)", 0.0, 0.92, 1, true),
            // Email addresses.
            (.email, "\\b([A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\\.[A-Za-z]{2,})\\b", 0.0, 0.89, 1, false),
            // IPv4 addresses (valid octets 0..255).
            (.ipv4, "\\b((?:25[0-5]|2[0-4]\\d|1\\d\\d|[1-9]?\\d)(?:\\.(?:25[0-5]|2[0-4]\\d|1\\d\\d|[1-9]?\\d)){3})\\b", 0.0, 0.78, 1, false),
            // International / North American phone numbers.
            (.phone, "(?<![A-Za-z0-9])(\\+?\\d{1,3}[\\s.-]?)?(?:\\(\\d{3}\\)|\\d{3})[\\s.-]\\d{3}[\\s.-]\\d{4}(?![A-Za-z0-9])", 0.0, 0.76, 0, false)
        ]

        return rawSpecs.compactMap { category, pattern, minEntropy, confidence, group, requiresLuhn in
            guard let regex = try? NSRegularExpression(pattern: pattern, options: []) else {
                return nil
            }
            return PatternSpec(
                category: category,
                regex: regex,
                minEntropy: minEntropy,
                baseConfidence: confidence,
                captureGroup: group,
                requiresLuhn: requiresLuhn
            )
        }
    }()

    /// Computes Shannon entropy in bits per character.
    public static func shannonEntropy(_ string: String) -> Double {
        guard !string.isEmpty else { return 0.0 }
        var counts: [Character: Int] = [:]
        var total = 0
        for ch in string {
            counts[ch, default: 0] += 1
            total += 1
        }
        let length = Double(total)
        var entropy = 0.0
        for count in counts.values {
            let p = Double(count) / length
            entropy -= p * log2(p)
        }
        return entropy
    }

    /// Validates a payment card candidate using the Luhn mod-10 checksum.
    public static func isValidLuhn(_ candidate: String) -> Bool {
        let digits = candidate.compactMap { ch -> Int? in
            if ch == " " || ch == "-" {
                return nil
            }
            guard let value = ch.wholeNumberValue else { return -1 }
            return value
        }
        guard !digits.contains(-1), digits.count >= 13, digits.count <= 19 else {
            return false
        }
        // Reject repeated-digit decoys like 0000... or 1111...
        if Set(digits).count <= 1 {
            return false
        }

        var sum = 0
        for (index, digit) in digits.reversed().enumerated() {
            if index % 2 == 1 {
                let doubled = digit * 2
                sum += doubled > 9 ? doubled - 9 : doubled
            } else {
                sum += digit
            }
        }
        return sum % 10 == 0
    }

    /// Produces a safe redacted preview (e.g., `AKIA••••••••MPLE`).
    public static func maskPreview(_ raw: String, category: SecretCategory) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if category == .privateKey {
            return "-----BEGIN ••• KEY-----"
        }
        if category == .email, let atIndex = trimmed.firstIndex(of: "@") {
            let local = String(trimmed[..<atIndex])
            let domain = String(trimmed[atIndex...])
            let lead = local.prefix(min(2, local.count))
            return "\(lead)••••\(domain)"
        }
        if category == .creditCard {
            let digits = trimmed.filter(\.isNumber)
            let last4 = digits.suffix(4)
            return "•••• •••• •••• \(last4)"
        }
        if trimmed.count <= 8 {
            return String(repeating: "•", count: max(4, trimmed.count))
        }
        let prefix = trimmed.prefix(4)
        let suffix = trimmed.suffix(4)
        return "\(prefix)••••\(suffix)"
    }

    /// Scans a single string for matching secrets and PII, resolving overlapping spans by priority.
    public static func scan(
        text: String,
        enabledCategories: Set<SecretCategory> = SecretCategory.defaultSet
    ) -> [SecretMatch] {
        guard !text.isEmpty, !enabledCategories.isEmpty else { return [] }
        let fullRange = NSRange(text.startIndex..., in: text)
        var candidates: [SecretMatch] = []

        for spec in compiledPatterns where enabledCategories.contains(spec.category) {
            let matches = spec.regex.matches(in: text, options: [], range: fullRange)
            for match in matches {
                let groupIndex = spec.captureGroup < match.numberOfRanges ? spec.captureGroup : 0
                let nsRange = match.range(at: groupIndex)
                guard nsRange.location != NSNotFound,
                      let swiftRange = Range(nsRange, in: text) else {
                    continue
                }

                let rawValue = String(text[swiftRange])

                // Exclude low-entropy placeholder strings for key/token classes.
                let entropyTarget: String
                if spec.category == .bearerToken {
                    let parts = rawValue.split(whereSeparator: \.isWhitespace)
                    entropyTarget = parts.count >= 2 ? String(parts[1]) : rawValue
                } else {
                    entropyTarget = rawValue
                }
                let entropy = shannonEntropy(entropyTarget)

                if spec.requiresLuhn {
                    if !isValidLuhn(rawValue) {
                        continue
                    }
                } else if spec.minEntropy > 0.0 && entropy < spec.minEntropy {
                    continue
                }

                // Skip obvious decoy API keys repeating one pattern or "example" stubs?
                // Keep AKIA...EXAMPLE detectable because AWS docs use it for testing redactors.
                if spec.category == .apiKey && isObviousPlaceholderToken(rawValue) {
                    continue
                }

                let charOffset = text.distance(from: text.startIndex, to: swiftRange.lowerBound)
                let charLength = text.distance(from: swiftRange.lowerBound, to: swiftRange.upperBound)
                let entropyBoost = spec.minEntropy > 0 ? min(0.04, max(0.0, (entropy - spec.minEntropy) * 0.03)) : 0.0
                let confidence = min(0.99, spec.baseConfidence + entropyBoost)

                candidates.append(
                    SecretMatch(
                        category: spec.category,
                        range: swiftRange,
                        charOffset: charOffset,
                        charLength: charLength,
                        matchedText: rawValue,
                        maskedPreview: maskPreview(rawValue, category: spec.category),
                        confidence: confidence,
                        entropy: entropy
                    )
                )
            }
        }

        // Deduplicate overlapping matches, keeping highest severity, then longest match.
        let sorted = candidates.sorted { lhs, rhs in
            if lhs.category.severityRank != rhs.category.severityRank {
                return lhs.category.severityRank > rhs.category.severityRank
            }
            if lhs.charLength != rhs.charLength {
                return lhs.charLength > rhs.charLength
            }
            return lhs.charOffset < rhs.charOffset
        }

        var accepted: [SecretMatch] = []
        for candidate in sorted {
            let overlaps = accepted.contains { existing in
                candidate.range.overlaps(existing.range)
            }
            if !overlaps {
                accepted.append(candidate)
            }
        }
        return accepted.sorted { $0.charOffset < $1.charOffset }
    }

    /// Converts a normalized Vision bounding box (bottom-left origin `0...1`) into a top-left pixel rect.
    public static func visionRectToPixelRect(
        _ normalizedRect: CGRect,
        imageWidth: Double,
        imageHeight: Double
    ) -> PixelRect {
        let px = Double(normalizedRect.minX) * imageWidth
        let py = (1.0 - Double(normalizedRect.maxY)) * imageHeight
        let pw = Double(normalizedRect.width) * imageWidth
        let ph = Double(normalizedRect.height) * imageHeight
        return PixelRect(x: px, y: py, width: pw, height: ph)
    }

    /// Scans OCR lines, maps inline matches to top-left pixel coordinates, adds padding, and optionally merges overlaps.
    public static func scan(
        lines: [OCRLine],
        imageWidth: Double,
        imageHeight: Double,
        enabledCategories: Set<SecretCategory> = SecretCategory.defaultSet,
        padding: Double = 4.0,
        mergeOverlap: Bool = true
    ) -> [RedactionFinding] {
        guard imageWidth > 0, imageHeight > 0 else { return [] }
        var findings: [RedactionFinding] = []
        let keyLines = enabledCategories.contains(.privateKey) ? privateKeyLines(in: lines) : []

        for line in lines {
            let matches = keyLines.contains(line.id)
                ? [wholeLine(line.text, category: .privateKey)]
                : scan(text: line.text, enabledCategories: enabledCategories)
            guard !matches.isEmpty else { continue }

            let lineRect = visionRectToPixelRect(
                line.boundingBox,
                imageWidth: imageWidth,
                imageHeight: imageHeight
            )
            let totalChars = max(1, line.text.count)

            for match in matches {
                let startFrac = Double(match.charOffset) / Double(totalChars)
                let widthFrac = Double(match.charLength) / Double(totalChars)
                let subRect = PixelRect(
                    x: lineRect.x + lineRect.width * startFrac,
                    y: lineRect.y,
                    width: max(8.0, lineRect.width * widthFrac),
                    height: max(8.0, lineRect.height)
                ).expanded(by: padding, withinWidth: imageWidth, height: imageHeight)

                findings.append(
                    RedactionFinding(
                        category: match.category,
                        matchedPreview: match.maskedPreview,
                        rawLength: match.charLength,
                        confidence: match.confidence * Double(max(0.5, line.confidence)),
                        entropy: match.entropy,
                        rect: subRect,
                        sourceText: line.text
                    )
                )
            }
        }

        if mergeOverlap {
            return mergeOverlappingFindings(findings)
        }
        return findings
    }

    /// A private key spans many lines, and only the first and the last one say so. Finds all of them,
    /// down to the END line, or to the bottom if the screenshot cuts the key off.
    private static func privateKeyLines(in lines: [OCRLine]) -> Set<UUID> {
        let sorted = lines.sorted { $0.normalizedMidYTopDown < $1.normalizedMidYTopDown }
        var found: Set<UUID> = []
        for (start, header) in sorted.enumerated() where names("BEGIN", in: header.text) {
            for line in sorted[start...] where line.boundingBox.minX < header.boundingBox.maxX
                && header.boundingBox.minX < line.boundingBox.maxX {
                found.insert(line.id)
                if names("END", in: line.text) { break }
            }
        }
        return found
    }

    private static func names(_ edge: String, in text: String) -> Bool {
        text.range(of: "\\b\(edge) [A-Z0-9 ]*PRIVATE KEY", options: .regularExpression) != nil
    }

    private static func wholeLine(_ text: String, category: SecretCategory) -> SecretMatch {
        SecretMatch(
            category: category,
            range: text.startIndex..<text.endIndex,
            charOffset: 0,
            charLength: text.count,
            matchedText: text,
            maskedPreview: maskPreview(text, category: category),
            confidence: 0.99,
            entropy: shannonEntropy(text)
        )
    }

    /// Merges overlapping pixel rectangles with optional gap tolerance.
    public static func mergeOverlappingRects(_ rects: [PixelRect], gap: Double = 0.0) -> [PixelRect] {
        var result = rects
        var didMerge = true

        while didMerge {
            didMerge = false
            var next: [PixelRect] = []
            for rect in result {
                if let index = next.firstIndex(where: { $0.intersects(rect, gap: gap) }) {
                    next[index] = next[index].union(rect)
                    didMerge = true
                } else {
                    next.append(rect)
                }
            }
            result = next
        }
        return result
    }

    /// Merges findings of the same category whose bounding boxes overlap (e.g. multi-line keys or duplicate OCR reads).
    public static func mergeOverlappingFindings(_ findings: [RedactionFinding], gap: Double = 2.0) -> [RedactionFinding] {
        var merged: [RedactionFinding] = []
        for finding in findings {
            if let idx = merged.firstIndex(where: {
                $0.category == finding.category && $0.rect.intersects(finding.rect, gap: gap)
            }) {
                let existing = merged[idx]
                merged[idx] = RedactionFinding(
                    id: existing.id,
                    category: existing.category,
                    matchedPreview: existing.rawLength >= finding.rawLength ? existing.matchedPreview : finding.matchedPreview,
                    rawLength: max(existing.rawLength, finding.rawLength),
                    confidence: max(existing.confidence, finding.confidence),
                    entropy: max(existing.entropy, finding.entropy),
                    rect: existing.rect.union(finding.rect),
                    sourceText: existing.sourceText,
                    isEnabled: existing.isEnabled || finding.isEnabled
                )
            } else {
                merged.append(finding)
            }
        }
        return merged.sorted {
            if abs($0.rect.y - $1.rect.y) > 4.0 {
                return $0.rect.y < $1.rect.y
            }
            return $0.rect.x < $1.rect.x
        }
    }

    /// Replaces detected secrets inside plain text with category placeholder tokens.
    public static func redactText(
        _ text: String,
        enabledCategories: Set<SecretCategory> = SecretCategory.defaultSet
    ) -> String {
        let matches = scan(text: text, enabledCategories: enabledCategories)
        guard !matches.isEmpty else { return text }

        var output = text
        for match in matches.reversed() {
            output.replaceSubrange(match.range, with: match.category.placeholderToken)
        }
        return output
    }

    private static func isObviousPlaceholderToken(_ token: String) -> Bool {
        let lowered = token.lowercased()
        let placeholders = ["your_api_key", "replace_me", "xxxxxxxx", "00000000", "aaaaaaaa"]
        return placeholders.contains { lowered.contains($0) }
    }
}
