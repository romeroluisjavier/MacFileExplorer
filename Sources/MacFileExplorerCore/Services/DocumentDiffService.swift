import Foundation
import PDFKit

public enum DocumentDiffLineKind: String, Sendable {
    case unchanged
    case removed
    case added
}

public struct DocumentDiffRow: Identifiable, Sendable {
    public let id: Int
    public let kind: DocumentDiffLineKind
    public let leftLineNumber: Int?
    public let rightLineNumber: Int?
    public let text: String
}

public enum DocumentDiffPairedKind: String, Sendable {
    case unchanged
    case modified
    case leftOnly
    case rightOnly
}

public struct DocumentDiffPairedRow: Identifiable, Sendable {
    public let id: Int
    public let kind: DocumentDiffPairedKind
    public let leftLineNumber: Int?
    public let rightLineNumber: Int?
    public let leftText: String
    public let rightText: String
}

public struct DocumentDiffResult: Sendable {
    public let leftTitle: String
    public let rightTitle: String
    public let leftLines: [String]
    public let rightLines: [String]
    public let rows: [DocumentDiffRow]
    public let pairedRows: [DocumentDiffPairedRow]
    public let addedCount: Int
    public let removedCount: Int
    public let unchangedCount: Int
}

/// Compara visualmente dos documentos (`.txt`, `.md`, `.json`, `.xml`, `.csv`, `.docx`, `.xlsx`, `.pdf`) línea a línea y lado a lado estilo KDiff (#37).
public enum DocumentDiffService {

    public static func compare(
        leftURL: URL,
        rightURL: URL,
        ignoreWhitespace: Bool = false
    ) async throws -> DocumentDiffResult {
        await Task.detached(priority: .userInitiated) {
            let leftLines = extractLines(from: leftURL)
            let rightLines = extractLines(from: rightURL)
            return buildResult(
                leftLines: leftLines,
                rightLines: rightLines,
                leftTitle: leftURL.lastPathComponent,
                rightTitle: rightURL.lastPathComponent,
                ignoreWhitespace: ignoreWhitespace
            )
        }.value
    }

    public static func buildResult(
        leftLines: [String],
        rightLines: [String],
        leftTitle: String,
        rightTitle: String,
        ignoreWhitespace: Bool = false
    ) -> DocumentDiffResult {
        let rows = computeLineDiff(left: leftLines, right: rightLines, ignoreWhitespace: ignoreWhitespace)
        let pairedRows = pairRowsForSideBySide(rows)

        var added = 0
        var removed = 0
        var same = 0
        for r in rows {
            switch r.kind {
            case .added: added += 1
            case .removed: removed += 1
            case .unchanged: same += 1
            }
        }

        return DocumentDiffResult(
            leftTitle: leftTitle,
            rightTitle: rightTitle,
            leftLines: leftLines,
            rightLines: rightLines,
            rows: rows,
            pairedRows: pairedRows,
            addedCount: added,
            removedCount: removed,
            unchangedCount: same
        )
    }

    public static func extractLines(from url: URL) -> [String] {
        let ext = url.pathExtension.lowercased()
        switch ext {
        case "pdf":
            if let doc = PDFDocument(url: url) {
                var lines: [String] = []
                for idx in 0..<doc.pageCount {
                    lines.append("--- Page \(idx + 1) ---")
                    let pageText = doc.page(at: idx)?.string ?? ""
                    lines.append(contentsOf: pageText.components(separatedBy: .newlines))
                }
                return lines
            }
        case "xlsx":
            if let wb = try? XLSXDocumentEngine.load(from: url) {
                var lines: [String] = []
                for sheet in wb.sheets where !sheet.isHidden {
                    lines.append("=== Sheet: \(sheet.name) ===")
                    for row in sheet.table.rows {
                        let joined = row.joined(separator: " | ").trimmingCharacters(in: .whitespaces)
                        if !joined.isEmpty { lines.append(joined) }
                    }
                }
                return lines
            }
        case "docx":
            if let doc = try? DOCXDocumentEngine.load(url: url) {
                return doc.attributedString.string.components(separatedBy: .newlines)
            }
        case "json":
            if let data = try? Data(contentsOf: url),
               let obj = try? JSONSerialization.jsonObject(with: data),
               let pretty = try? JSONSerialization.data(withJSONObject: obj, options: [.prettyPrinted, .sortedKeys]),
               let text = String(data: pretty, encoding: .utf8) {
                return text.components(separatedBy: .newlines)
            }
        default:
            break
        }

        if let text = try? String(contentsOf: url, encoding: .utf8) {
            return text.components(separatedBy: .newlines)
        }
        if let text = try? String(contentsOf: url, encoding: .isoLatin1) {
            return text.components(separatedBy: .newlines)
        }
        return []
    }

    private static func computeLineDiff(
        left: [String],
        right: [String],
        ignoreWhitespace: Bool
    ) -> [DocumentDiffRow] {
        let l = Array(left.prefix(4000))
        let r = Array(right.prefix(4000))

        let normLeft = ignoreWhitespace ? l.map { $0.trimmingCharacters(in: .whitespaces) } : l
        let normRight = ignoreWhitespace ? r.map { $0.trimmingCharacters(in: .whitespaces) } : r
        let diff = normRight.difference(from: normLeft)

        var removedSet = Set<Int>()
        var addedIndices = Set<Int>()
        for change in diff {
            switch change {
            case .remove(let offset, _, _):
                removedSet.insert(offset)
            case .insert(let offset, _, _):
                addedIndices.insert(offset)
            }
        }

        var rows: [DocumentDiffRow] = []
        var li = 0
        var ri = 0
        var rowID = 0

        while li < l.count || ri < r.count {
            if li < l.count && removedSet.contains(li) {
                rows.append(DocumentDiffRow(id: rowID, kind: .removed, leftLineNumber: li + 1, rightLineNumber: nil, text: l[li]))
                rowID += 1
                li += 1
            } else if ri < r.count && addedIndices.contains(ri) {
                rows.append(DocumentDiffRow(id: rowID, kind: .added, leftLineNumber: nil, rightLineNumber: ri + 1, text: r[ri]))
                rowID += 1
                ri += 1
            } else if li < l.count && ri < r.count {
                rows.append(DocumentDiffRow(id: rowID, kind: .unchanged, leftLineNumber: li + 1, rightLineNumber: ri + 1, text: l[li]))
                rowID += 1
                li += 1
                ri += 1
            } else if li < l.count {
                rows.append(DocumentDiffRow(id: rowID, kind: .removed, leftLineNumber: li + 1, rightLineNumber: nil, text: l[li]))
                rowID += 1
                li += 1
            } else if ri < r.count {
                rows.append(DocumentDiffRow(id: rowID, kind: .added, leftLineNumber: nil, rightLineNumber: ri + 1, text: r[ri]))
                rowID += 1
                ri += 1
            }
        }
        return rows
    }

    private static func pairRowsForSideBySide(_ rows: [DocumentDiffRow]) -> [DocumentDiffPairedRow] {
        var paired: [DocumentDiffPairedRow] = []
        var i = 0
        var idCounter = 0

        while i < rows.count {
            let row = rows[i]
            if row.kind == .unchanged {
                paired.append(DocumentDiffPairedRow(
                    id: idCounter,
                    kind: .unchanged,
                    leftLineNumber: row.leftLineNumber,
                    rightLineNumber: row.rightLineNumber,
                    leftText: row.text,
                    rightText: row.text
                ))
                idCounter += 1
                i += 1
                continue
            }

            var removedBlock: [DocumentDiffRow] = []
            while i < rows.count && rows[i].kind == .removed {
                removedBlock.append(rows[i])
                i += 1
            }
            var addedBlock: [DocumentDiffRow] = []
            while i < rows.count && rows[i].kind == .added {
                addedBlock.append(rows[i])
                i += 1
            }

            let maxCount = max(removedBlock.count, addedBlock.count)
            for j in 0..<maxCount {
                let leftItem = j < removedBlock.count ? removedBlock[j] : nil
                let rightItem = j < addedBlock.count ? addedBlock[j] : nil

                let kind: DocumentDiffPairedKind
                if leftItem != nil && rightItem != nil {
                    kind = .modified
                } else if leftItem != nil {
                    kind = .leftOnly
                } else {
                    kind = .rightOnly
                }

                paired.append(DocumentDiffPairedRow(
                    id: idCounter,
                    kind: kind,
                    leftLineNumber: leftItem?.leftLineNumber,
                    rightLineNumber: rightItem?.rightLineNumber,
                    leftText: leftItem?.text ?? "",
                    rightText: rightItem?.text ?? ""
                ))
                idCounter += 1
            }
        }
        return paired
    }
}
