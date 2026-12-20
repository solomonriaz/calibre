import CoreGraphics
import Foundation

/// Platform-neutral representation of a recognized OCR text line using Vision's normalized bottom-left coordinates.
public struct OCRLine: Identifiable, Codable, Sendable, Equatable {
    public let id: UUID
    public let text: String
    /// Normalized `(0...1)` bounding box with origin at the **bottom-left** corner (Vision convention).
    public let boundingBox: CGRect
    public let confidence: Float

    public init(id: UUID = UUID(), text: String, boundingBox: CGRect, confidence: Float = 1.0) {
        self.id = id
        self.text = text
        self.boundingBox = boundingBox
        self.confidence = min(max(confidence, 0.0), 1.0)
    }

    /// Normalized top coordinate (`0` at top of image, `1` at bottom of image).
    public var normalizedTop: Double {
        1.0 - Double(boundingBox.maxY)
    }

    /// Normalized vertical center (`0` at top, `1` at bottom).
    public var normalizedMidYTopDown: Double {
        1.0 - Double(boundingBox.midY)
    }
}

public enum OCRLayoutMode: String, CaseIterable, Identifiable, Codable, Sendable {
    case readingOrder
    case markdownTable
    case tsv
    case preserveIndent

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .readingOrder: return "Reading Order"
        case .markdownTable: return "Markdown Table"
        case .tsv: return "TSV"
        case .preserveIndent: return "Preserve Indent"
        }
    }
}

public struct OCRDocument: Sendable, Equatable {
    public let lines: [OCRLine]
    public let readingOrderText: String
    public let formattedText: String
    public let tableRows: [[String]]
    public let detectedColumns: Int
    public let isTabular: Bool
    public let averageConfidence: Double
    public let findings: [RedactionFinding]

    public init(
        lines: [OCRLine],
        readingOrderText: String,
        formattedText: String,
        tableRows: [[String]],
        detectedColumns: Int,
        isTabular: Bool,
        averageConfidence: Double,
        findings: [RedactionFinding]
    ) {
        self.lines = lines
        self.readingOrderText = readingOrderText
        self.formattedText = formattedText
        self.tableRows = tableRows
        self.detectedColumns = detectedColumns
        self.isTabular = isTabular
        self.averageConfidence = averageConfidence
        self.findings = findings
    }
}

/// Pure layout reconstruction engine turning Vision OCR fragments into reading-order text,
/// Markdown tables, TSV, or monospace-indented code blocks.
public enum OCRLayoutEngine {
    /// Groups lines into horizontal visual rows ordered top-to-bottom, with cells sorted left-to-right.
    public static func groupRows(_ lines: [OCRLine], rowTolerance: Double = 0.025) -> [[OCRLine]] {
        let nonEmpty = lines.filter { !$0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        guard !nonEmpty.isEmpty else { return [] }

        let topSorted = nonEmpty.sorted { lhs, rhs in
            if abs(lhs.normalizedMidYTopDown - rhs.normalizedMidYTopDown) > 0.001 {
                return lhs.normalizedMidYTopDown < rhs.normalizedMidYTopDown
            }
            return lhs.boundingBox.minX < rhs.boundingBox.minX
        }

        var rows: [[OCRLine]] = []
        var rowCenters: [Double] = []

        for line in topSorted {
            let midY = line.normalizedMidYTopDown
            let adaptiveTolerance = max(rowTolerance, Double(line.boundingBox.height) * 0.6)
            if let matchIdx = rowCenters.firstIndex(where: { abs($0 - midY) <= adaptiveTolerance }) {
                rows[matchIdx].append(line)
                let avg = rows[matchIdx].map(\.normalizedMidYTopDown).reduce(0.0, +) / Double(rows[matchIdx].count)
                rowCenters[matchIdx] = avg
            } else {
                rows.append([line])
                rowCenters.append(midY)
            }
        }

        return rows.map { row in
            row.sorted { $0.boundingBox.minX < $1.boundingBox.minX }
        }
    }

    public static func sortReadingOrder(_ lines: [OCRLine], rowTolerance: Double = 0.025) -> [OCRLine] {
        groupRows(lines, rowTolerance: rowTolerance).flatMap { $0 }
    }

    public static func readingOrderText(_ lines: [OCRLine], rowTolerance: Double = 0.025) -> String {
        groupRows(lines, rowTolerance: rowTolerance)
            .map { row in
                row.map { $0.text.trimmingCharacters(in: .whitespaces) }
                    .joined(separator: "  ")
            }
            .joined(separator: "\n")
    }

    /// Detects tabular column structure using left-edge X clustering across rows.
    public static func detectTable(
        _ lines: [OCRLine],
        rowTolerance: Double = 0.025,
        columnTolerance: Double = 0.055,
        minColumns: Int = 2,
        minRows: Int = 2
    ) -> [[String]]? {
        let rows = groupRows(lines, rowTolerance: rowTolerance)
        let multiCellRows = rows.filter { $0.count >= minColumns }
        guard multiCellRows.count >= minRows else {
            return nil
        }

        // Cluster cell minX anchors into canonical column positions.
        let sortedXs = multiCellRows
            .flatMap { $0.map { Double($0.boundingBox.minX) } }
            .sorted()

        var anchors: [Double] = []
        var anchorCounts: [Int] = []
        for x in sortedXs {
            if let idx = anchors.firstIndex(where: { abs($0 - x) <= columnTolerance }) {
                let count = anchorCounts[idx]
                anchors[idx] = (anchors[idx] * Double(count) + x) / Double(count + 1)
                anchorCounts[idx] = count + 1
            } else {
                anchors.append(x)
                anchorCounts.append(1)
            }
        }

        // Keep anchors backed by at least two rows (or all anchors when sparse).
        let significant = zip(anchors, anchorCounts)
            .filter { $0.1 >= 2 }
            .map(\.0)
            .sorted()
        let columns = significant.count >= minColumns ? significant : anchors.sorted()
        guard columns.count >= minColumns else {
            return nil
        }

        var table: [[String]] = []
        for row in rows {
            var cells = Array(repeating: "", count: columns.count)
            for item in row {
                let itemX = Double(item.boundingBox.minX)
                var bestCol = 0
                var bestDist = abs(itemX - columns[0])
                for col in 1..<columns.count {
                    let d = abs(itemX - columns[col])
                    if d < bestDist {
                        bestDist = d
                        bestCol = col
                    }
                }
                let text = item.text.trimmingCharacters(in: .whitespaces)
                if cells[bestCol].isEmpty {
                    cells[bestCol] = text
                } else {
                    cells[bestCol] += " " + text
                }
            }
            // Only keep rows that match the table structure cleanly (avoid stray title lines when possible).
            let populated = cells.filter { !$0.isEmpty }.count
            if populated >= 2 || rows.count <= minRows {
                table.append(cells)
            }
        }

        guard table.count >= minRows else { return nil }
        return table
    }

    public static func formatMarkdownTable(_ rows: [[String]]) -> String {
        guard let header = rows.first, !header.isEmpty else { return "" }
        let colCount = rows.map(\.count).max() ?? header.count
        func normalizeRow(_ row: [String]) -> [String] {
            var padded = row
            while padded.count < colCount { padded.append("") }
            return padded.map { $0.replacingOccurrences(of: "|", with: "\\|") }
        }

        let headLine = "| " + normalizeRow(header).joined(separator: " | ") + " |"
        let sepLine = "| " + Array(repeating: "---", count: colCount).joined(separator: " | ") + " |"
        let bodyLines = rows.dropFirst().map { row in
            "| " + normalizeRow(row).joined(separator: " | ") + " |"
        }
        return ([headLine, sepLine] + bodyLines).joined(separator: "\n")
    }

    public static func formatTSV(_ rows: [[String]]) -> String {
        rows.map { row in
            row.map { $0.replacingOccurrences(of: "\t", with: " ") }
                .joined(separator: "\t")
        }.joined(separator: "\n")
    }

    /// Reconstructs approximate monospace indentation based on normalized horizontal line offsets.
    public static func formatPreservingIndentation(_ lines: [OCRLine], rowTolerance: Double = 0.025) -> String {
        let rows = groupRows(lines, rowTolerance: rowTolerance)
        guard !rows.isEmpty else { return "" }

        let minLeft = rows.compactMap { $0.first.map { Double($0.boundingBox.minX) } }.min() ?? 0.0
        // Estimate average normalized character width across lines.
        let charWidths: [Double] = lines.compactMap { line in
            let count = line.text.count
            guard count >= 4, line.boundingBox.width > 0 else { return nil }
            return Double(line.boundingBox.width) / Double(count)
        }
        let estimatedCharWidth = max(0.008, charWidths.sorted().dropFirst(charWidths.count / 2).first ?? 0.014)

        return rows.map { row in
            var output = ""
            var cursorX = minLeft
            for (index, item) in row.enumerated() {
                let targetX = Double(item.boundingBox.minX)
                let gapWidth = max(0.0, targetX - cursorX)
                let rawSpaces = Int((gapWidth / estimatedCharWidth).rounded())
                let spaces = index == 0 ? min(rawSpaces, 24) : max(2, min(rawSpaces, 16))
                if spaces > 0 {
                    output += String(repeating: " ", count: spaces)
                }
                output += item.text
                cursorX = Double(item.boundingBox.maxX)
            }
            return output
        }.joined(separator: "\n")
    }

    public static func averageConfidence(of lines: [OCRLine]) -> Double {
        guard !lines.isEmpty else { return 0.0 }
        let total = lines.reduce(0.0) { $0 + Double($1.confidence) }
        return total / Double(lines.count)
    }

    public static func analyze(
        lines: [OCRLine],
        imageWidth: Double,
        imageHeight: Double,
        mode: OCRLayoutMode = .readingOrder,
        redactOutputText: Bool = false,
        enabledCategories: Set<SecretCategory> = SecretCategory.defaultSet,
        redactionPadding: Double = 4.0
    ) -> OCRDocument {
        let sorted = sortReadingOrder(lines)
        let plain = readingOrderText(sorted)
        let detectedTable = detectTable(sorted)
        let rows = detectedTable ?? []
        let isTabular = detectedTable != nil
        let columnCount = rows.first?.count ?? 0

        let baseFormatted: String
        switch mode {
        case .readingOrder:
            baseFormatted = plain
        case .markdownTable:
            baseFormatted = isTabular ? formatMarkdownTable(rows) : plain
        case .tsv:
            baseFormatted = isTabular ? formatTSV(rows) : plain
        case .preserveIndent:
            baseFormatted = formatPreservingIndentation(sorted)
        }

        let finalFormatted = redactOutputText
            ? SecretRedactor.redactText(baseFormatted, enabledCategories: enabledCategories)
            : baseFormatted

        let findings = SecretRedactor.scan(
            lines: sorted,
            imageWidth: imageWidth,
            imageHeight: imageHeight,
            enabledCategories: enabledCategories,
            padding: redactionPadding,
            mergeOverlap: true
        )

        return OCRDocument(
            lines: sorted,
            readingOrderText: plain,
            formattedText: finalFormatted,
            tableRows: rows,
            detectedColumns: columnCount,
            isTabular: isTabular,
            averageConfidence: averageConfidence(of: sorted),
            findings: findings
        )
    }
}
