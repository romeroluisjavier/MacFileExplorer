import Foundation

// MARK: - Estilo de Indentado Compartido (JSON / XML)

public enum StructuredIndentStyle: String, CaseIterable, Identifiable, Sendable {
    case twoSpaces
    case fourSpaces
    case tab
    case minified

    public var id: String { rawValue }

    public var unit: String {
        switch self {
        case .twoSpaces: return "  "
        case .fourSpaces: return "    "
        case .tab: return "\t"
        case .minified: return ""
        }
    }

    @MainActor
    public var localizedName: String {
        switch self {
        case .twoSpaces: return LocalizationManager.shared.text(es: "2 espacios", en: "2 spaces")
        case .fourSpaces: return LocalizationManager.shared.text(es: "4 espacios", en: "4 spaces")
        case .tab: return LocalizationManager.shared.text(es: "Tabulación", en: "Tab")
        case .minified: return LocalizationManager.shared.text(es: "Minificado", en: "Minified")
        }
    }

    public func nonLocalizedLabel(spanish: Bool) -> String {
        switch self {
        case .twoSpaces: return spanish ? "2 espacios" : "2 spaces"
        case .fourSpaces: return spanish ? "4 espacios" : "4 spaces"
        case .tab: return spanish ? "Tabulación" : "Tab"
        case .minified: return spanish ? "Minificado" : "Minified"
        }
    }
}

// MARK: - Validador de Indentado JSON

public struct JSONIndentationIssue: Equatable, Sendable {
    public let line: Int
    public let column: Int
    public let misindentedLineCount: Int
    public let usesMixedTabsAndSpaces: Bool
    public let messageES: String
    public let messageEN: String

    @MainActor
    public var localizedMessage: String {
        LocalizationManager.shared.text(es: messageES, en: messageEN)
    }
}

public enum JSONIndentationValidator {
    /// Valida que el texto JSON respete el estilo de indentado esperado (espacios/tabs, profundidad y formato de saltos de línea).
    public static func validate(
        text: String,
        canonicalFormattedText: String,
        style: StructuredIndentStyle
    ) -> JSONIndentationIssue? {
        let normalizedActual = text.replacingOccurrences(of: "\r\n", with: "\n")
        let normalizedExpected = canonicalFormattedText.replacingOccurrences(of: "\r\n", with: "\n")

        if normalizedActual == normalizedExpected {
            return nil
        }

        let actualLines = normalizedActual.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)

        // Detectar mezcla de tabs y espacios en cualquier línea
        var mixedLine: Int? = nil
        for (idx, line) in actualLines.enumerated() {
            let leading = leadingWhitespace(of: line)
            if leading.contains(" ") && leading.contains("\t") {
                mixedLine = idx + 1
                break
            }
        }

        if style == .minified {
            if actualLines.count > 1 || normalizedActual != normalizedExpected {
                let firstMismatchLine = actualLines.firstIndex(where: { !$0.isEmpty }) ?? 0
                return JSONIndentationIssue(
                    line: firstMismatchLine + 1,
                    column: 1,
                    misindentedLineCount: max(1, actualLines.count - 1),
                    usesMixedTabsAndSpaces: mixedLine != nil,
                    messageES: "El JSON no está minificado en una sola línea ni compacto.",
                    messageEN: "JSON is not compacted/minified into a single line."
                )
            }
            return nil
        }

        let expectedLines = normalizedExpected.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
        let maxCount = max(actualLines.count, expectedLines.count)
        var firstBadLine: Int? = mixedLine
        var firstBadCol = 1
        var badCount = 0

        for i in 0..<maxCount {
            let aLine = i < actualLines.count ? actualLines[i] : nil
            let eLine = i < expectedLines.count ? expectedLines[i] : nil
            guard aLine != eLine else { continue }

            badCount += 1
            if firstBadLine == nil {
                firstBadLine = i + 1
                if let aLine, let eLine {
                    let aLead = leadingWhitespace(of: aLine)
                    let eLead = leadingWhitespace(of: eLine)
                    firstBadCol = max(1, min(aLead.count, eLead.count) + 1)
                }
            }
        }

        guard badCount > 0 || mixedLine != nil else { return nil }
        let lineNum = firstBadLine ?? 1
        let styleES = style.nonLocalizedLabel(spanish: true)
        let styleEN = style.nonLocalizedLabel(spanish: false)

        if let mLine = mixedLine {
            return JSONIndentationIssue(
                line: mLine,
                column: 1,
                misindentedLineCount: max(1, badCount),
                usesMixedTabsAndSpaces: true,
                messageES: "Mezcla de tabulaciones y espacios en la línea \(mLine) (\(badCount) línea(s) fuera del estilo \(styleES)).",
                messageEN: "Mixed tabs and spaces at line \(mLine) (\(badCount) line(s) do not match \(styleEN))."
            )
        }

        return JSONIndentationIssue(
            line: lineNum,
            column: firstBadCol,
            misindentedLineCount: badCount,
            usesMixedTabsAndSpaces: false,
            messageES: "Indentado o formato inconsistente en \(badCount) línea(s) (primera diferencia en línea \(lineNum), estilo esperado: \(styleES)).",
            messageEN: "Inconsistent indentation or formatting on \(badCount) line(s) (first mismatch at line \(lineNum), expected: \(styleEN))."
        )
    }

    private static func leadingWhitespace(of line: String) -> String {
        var result = ""
        for ch in line {
            if ch == " " || ch == "\t" {
                result.append(ch)
            } else {
                break
            }
        }
        return result
    }
}

// MARK: - Motor XML (.xml): Validación Sintáctica, Validación de Indentado, Árbol y Formateo

public struct XMLSyntaxError: Equatable, Sendable {
    public let line: Int
    public let column: Int
    public let messageES: String
    public let messageEN: String

    @MainActor
    public var localizedMessage: String {
        LocalizationManager.shared.text(es: messageES, en: messageEN)
    }
}

public struct XMLIndentationIssue: Equatable, Sendable {
    public let line: Int
    public let column: Int
    public let misindentedLineCount: Int
    public let usesMixedTabsAndSpaces: Bool
    public let messageES: String
    public let messageEN: String

    @MainActor
    public var localizedMessage: String {
        LocalizationManager.shared.text(es: messageES, en: messageEN)
    }
}

public struct XMLTreeItem: Identifiable, Equatable, Sendable {
    public let id: String
    public let name: String
    public let attributes: [(key: String, value: String)]
    public let textValue: String?
    public let children: [XMLTreeItem]
    public let xPath: String

    public static func == (lhs: XMLTreeItem, rhs: XMLTreeItem) -> Bool {
        lhs.id == rhs.id
            && lhs.name == rhs.name
            && lhs.textValue == rhs.textValue
            && lhs.xPath == rhs.xPath
            && lhs.children == rhs.children
            && lhs.attributes.count == rhs.attributes.count
            && zip(lhs.attributes, rhs.attributes).allSatisfy { $0.key == $1.key && $0.value == $1.value }
    }
}

public struct XMLDocumentStats: Equatable, Sendable {
    public let elementCount: Int
    public let attributeCount: Int
    public let maxDepth: Int
    public let lineCount: Int
}

public struct XMLValidationReport: Equatable, Sendable {
    public let syntaxError: XMLSyntaxError?
    public let indentationIssue: XMLIndentationIssue?
    public let rootTree: XMLTreeItem?
    public let stats: XMLDocumentStats?

    public var isValidSyntax: Bool { syntaxError == nil }
    public var isValidIndentation: Bool { indentationIssue == nil }
}

public enum XMLDocumentEngine {
    /// Valida sintaxis XML (bien formado con línea y columna exactas), construye árbol y valida indentado.
    public static func validate(
        xmlString: String,
        expectedIndent: StructuredIndentStyle
    ) -> XMLValidationReport {
        let trimmed = xmlString.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            return XMLValidationReport(
                syntaxError: XMLSyntaxError(
                    line: 1,
                    column: 1,
                    messageES: "El documento XML está vacío: falta un elemento raíz.",
                    messageEN: "XML document is empty: missing root element."
                ),
                indentationIssue: nil,
                rootTree: nil,
                stats: nil
            )
        }

        // 1. Validación estricta con XMLParser (reporta línea y columna exactas)
        if let parserErr = parseWithXMLParser(xmlString) {
            return XMLValidationReport(
                syntaxError: parserErr,
                indentationIssue: nil,
                rootTree: nil,
                stats: nil
            )
        }

        // 2. Parsear con XMLDocument para construir árbol y calcular estadísticas
        do {
            let doc = try XMLDocument(xmlString: xmlString, options: [.nodePreserveAll])
            guard let rootEl = doc.rootElement() else {
                return XMLValidationReport(
                    syntaxError: XMLSyntaxError(
                        line: 1,
                        column: 1,
                        messageES: "Falta el elemento raíz en el XML.",
                        messageEN: "Missing root element in XML."
                    ),
                    indentationIssue: nil,
                    rootTree: nil,
                    stats: nil
                )
            }

            var elementCount = 0
            var attributeCount = 0
            var maxDepth = 0
            let rootTree = buildTree(
                element: rootEl,
                parentXPath: "",
                siblingIndex: nil,
                depth: 1,
                elementCount: &elementCount,
                attributeCount: &attributeCount,
                maxDepth: &maxDepth
            )

            let lineCount = max(1, xmlString.replacingOccurrences(of: "\r\n", with: "\n")
                .split(separator: "\n", omittingEmptySubsequences: false).count)
            let stats = XMLDocumentStats(
                elementCount: elementCount,
                attributeCount: attributeCount,
                maxDepth: maxDepth,
                lineCount: lineCount
            )

            let indentIssue = validateIndentation(xmlString: xmlString, style: expectedIndent)
            return XMLValidationReport(
                syntaxError: nil,
                indentationIssue: indentIssue,
                rootTree: rootTree,
                stats: stats
            )
        } catch {
            let nsErr = error as NSError
            return XMLValidationReport(
                syntaxError: XMLSyntaxError(
                    line: 1,
                    column: 1,
                    messageES: "Error XML: \(nsErr.localizedDescription)",
                    messageEN: "XML Error: \(nsErr.localizedDescription)"
                ),
                indentationIssue: nil,
                rootTree: nil,
                stats: nil
            )
        }
    }

    /// Formatea / indenta un documento XML válido según el estilo elegido (`2 espacios`, `4 espacios`, `Tab` o `Minificado`).
    public static func formatPretty(_ xmlString: String, indent: StructuredIndentStyle) throws -> String {
        if let err = parseWithXMLParser(xmlString) {
            throw NSError(
                domain: "MacFileExplorer.XML",
                code: 1,
                userInfo: [NSLocalizedDescriptionKey: "Line \(err.line), Col \(err.column): \(err.messageEN)"]
            )
        }
        let doc = try XMLDocument(xmlString: xmlString, options: [.nodePreserveAll])
        if indent == .minified {
            return minify(doc: doc, originalString: xmlString)
        }

        var lines: [String] = []
        let trimmedStart = xmlString.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmedStart.hasPrefix("<?xml") {
            if let endIdx = trimmedStart.range(of: "?>")?.upperBound {
                lines.append(String(trimmedStart[..<endIdx]))
            }
        }

        if let children = doc.children {
            for node in children {
                appendFormatted(node: node, depth: 0, unit: indent.unit, to: &lines)
            }
        } else if let root = doc.rootElement() {
            appendFormatted(node: root, depth: 0, unit: indent.unit, to: &lines)
        }

        return lines.joined(separator: "\n") + "\n"
    }

    /// Valida el indentado línea por línea de un XML bien formado respecto a `style`.
    public static func validateIndentation(
        xmlString: String,
        style: StructuredIndentStyle
    ) -> XMLIndentationIssue? {
        let normalizedActual = xmlString.replacingOccurrences(of: "\r\n", with: "\n")
        let actualLines = normalizedActual.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)

        // Detectar mezcla de tabs y espacios
        var mixedLine: Int? = nil
        for (idx, line) in actualLines.enumerated() {
            var leading = ""
            for ch in line {
                if ch == " " || ch == "\t" { leading.append(ch) } else { break }
            }
            if leading.contains(" ") && leading.contains("\t") {
                mixedLine = idx + 1
                break
            }
        }

        guard let formatted = try? formatPretty(xmlString, indent: style) else {
            return nil
        }
        let normalizedExpected = formatted.replacingOccurrences(of: "\r\n", with: "\n")
        if normalizedActual == normalizedExpected
            || normalizedActual.trimmingCharacters(in: .newlines) == normalizedExpected.trimmingCharacters(in: .newlines) {
            return nil
        }

        if style == .minified {
            if actualLines.count > 1 {
                return XMLIndentationIssue(
                    line: 2,
                    column: 1,
                    misindentedLineCount: actualLines.count - 1,
                    usesMixedTabsAndSpaces: mixedLine != nil,
                    messageES: "El XML no está minificado en una sola línea.",
                    messageEN: "XML is not minified into a single line."
                )
            }
            return nil
        }

        let expectedLines = normalizedExpected.trimmingCharacters(in: .newlines)
            .split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
        let actualTrimmedLines = normalizedActual.trimmingCharacters(in: .newlines)
            .split(separator: "\n", omittingEmptySubsequences: false).map(String.init)

        let maxCount = max(actualTrimmedLines.count, expectedLines.count)
        var firstBadLine: Int? = mixedLine
        var firstBadCol = 1
        var badCount = 0

        for i in 0..<maxCount {
            let aLine = i < actualTrimmedLines.count ? actualTrimmedLines[i] : nil
            let eLine = i < expectedLines.count ? expectedLines[i] : nil
            guard aLine != eLine else { continue }
            badCount += 1
            if firstBadLine == nil {
                firstBadLine = i + 1
                if let aLine, let eLine {
                    let aLead = aLine.prefix(while: { $0 == " " || $0 == "\t" })
                    let eLead = eLine.prefix(while: { $0 == " " || $0 == "\t" })
                    firstBadCol = max(1, min(aLead.count, eLead.count) + 1)
                }
            }
        }

        guard badCount > 0 || mixedLine != nil else { return nil }
        let lineNum = firstBadLine ?? 1
        let styleES = style.nonLocalizedLabel(spanish: true)
        let styleEN = style.nonLocalizedLabel(spanish: false)

        if let mLine = mixedLine {
            return XMLIndentationIssue(
                line: mLine,
                column: 1,
                misindentedLineCount: max(1, badCount),
                usesMixedTabsAndSpaces: true,
                messageES: "Mezcla de tabulaciones y espacios en la línea \(mLine) (\(badCount) línea(s) fuera del estilo \(styleES)).",
                messageEN: "Mixed tabs and spaces at line \(mLine) (\(badCount) line(s) do not match \(styleEN))."
            )
        }

        return XMLIndentationIssue(
            line: lineNum,
            column: firstBadCol,
            misindentedLineCount: badCount,
            usesMixedTabsAndSpaces: false,
            messageES: "Indentado o formato inconsistente en \(badCount) línea(s) (primera diferencia en línea \(lineNum), estilo esperado: \(styleES)).",
            messageEN: "Inconsistent indentation or formatting on \(badCount) line(s) (first mismatch at line \(lineNum), expected: \(styleEN))."
        )
    }

    // MARK: - Helpers Privados de XML

    private static func parseWithXMLParser(_ xmlString: String) -> XMLSyntaxError? {
        guard let data = xmlString.data(using: .utf8) else {
            return XMLSyntaxError(
                line: 1,
                column: 1,
                messageES: "Codificación UTF-8 inválida.",
                messageEN: "Invalid UTF-8 encoding."
            )
        }
        let delegate = StrictXMLParserDelegate()
        let parser = XMLParser(data: data)
        parser.delegate = delegate
        parser.shouldProcessNamespaces = false
        parser.shouldReportNamespacePrefixes = false
        parser.shouldResolveExternalEntities = false
        _ = parser.parse()
        return delegate.capturedError
    }

    private static func buildTree(
        element: XMLElement,
        parentXPath: String,
        siblingIndex: Int?,
        depth: Int,
        elementCount: inout Int,
        attributeCount: inout Int,
        maxDepth: inout Int
    ) -> XMLTreeItem {
        elementCount += 1
        maxDepth = max(maxDepth, depth)

        let tagName = element.name ?? "node"
        let suffix = siblingIndex.map { "[\($0)]" } ?? ""
        let xPath = "\(parentXPath)/\(tagName)\(suffix)"

        let attrs: [(key: String, value: String)] = (element.attributes ?? []).map { attr in
            (key: attr.name ?? "", value: attr.stringValue ?? "")
        }
        attributeCount += attrs.count

        let childElements = (element.children ?? []).compactMap { $0 as? XMLElement }
        var countsByName: [String: Int] = [:]
        for child in childElements {
            countsByName[child.name ?? "node", default: 0] += 1
        }
        var seenByName: [String: Int] = [:]
        let childItems: [XMLTreeItem] = childElements.map { child in
            let name = child.name ?? "node"
            let totalSame = countsByName[name, default: 1]
            let nextIdx = seenByName[name, default: 0] + 1
            seenByName[name] = nextIdx
            return buildTree(
                element: child,
                parentXPath: xPath,
                siblingIndex: totalSame > 1 ? nextIdx : nil,
                depth: depth + 1,
                elementCount: &elementCount,
                attributeCount: &attributeCount,
                maxDepth: &maxDepth
            )
        }

        let directText: String? = {
            guard childElements.isEmpty else { return nil }
            let raw = (element.stringValue ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            return raw.isEmpty ? nil : raw
        }()

        return XMLTreeItem(
            id: xPath,
            name: tagName,
            attributes: attrs,
            textValue: directText,
            children: childItems,
            xPath: xPath
        )
    }

    private static func appendFormatted(
        node: XMLNode,
        depth: Int,
        unit: String,
        to lines: inout [String]
    ) {
        let indent = String(repeating: unit, count: depth)
        switch node.kind {
        case .element:
            guard let element = node as? XMLElement else { return }
            let name = element.name ?? "element"
            let attrPart = formatAttributes(element.attributes)
            let children = (element.children ?? []).filter { child in
                if child.kind == .text {
                    return !(child.stringValue ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                }
                return true
            }

            if children.isEmpty {
                lines.append("\(indent)<\(name)\(attrPart)/>")
                return
            }

            if children.count == 1, children[0].kind == .text {
                let text = escapeXMLText((children[0].stringValue ?? "").trimmingCharacters(in: .whitespacesAndNewlines))
                if !text.contains("\n") {
                    lines.append("\(indent)<\(name)\(attrPart)>\(text)</\(name)>")
                    return
                }
            }

            lines.append("\(indent)<\(name)\(attrPart)>")
            for child in children {
                appendFormatted(node: child, depth: depth + 1, unit: unit, to: &lines)
            }
            lines.append("\(indent)</\(name)>")

        case .comment:
            let comment = (node.stringValue ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            lines.append("\(indent)<!-- \(comment) -->")

        case .processingInstruction:
            let piName = node.name ?? "pi"
            let piVal = (node.stringValue ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            lines.append("\(indent)<?\(piName)\(piVal.isEmpty ? "" : " \(piVal)")?>")

        case .text:
            let text = escapeXMLText((node.stringValue ?? "").trimmingCharacters(in: .whitespacesAndNewlines))
            if !text.isEmpty {
                lines.append("\(indent)\(text)")
            }

        default:
            break
        }
    }

    private static func minify(doc: XMLDocument, originalString: String) -> String {
        var header = ""
        let trimmed = originalString.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.hasPrefix("<?xml"), let endIdx = trimmed.range(of: "?>")?.upperBound {
            header = String(trimmed[..<endIdx])
        }
        guard let root = doc.rootElement() else { return header }
        return header + minifyElement(root)
    }

    private static func minifyElement(_ element: XMLElement) -> String {
        let name = element.name ?? "element"
        let attrPart = formatAttributes(element.attributes)
        let children = (element.children ?? []).filter { child in
            if child.kind == .text {
                return !(child.stringValue ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            }
            return true
        }
        if children.isEmpty {
            return "<\(name)\(attrPart)/>"
        }
        var inner = ""
        for child in children {
            switch child.kind {
            case .element:
                if let childEl = child as? XMLElement {
                    inner += minifyElement(childEl)
                }
            case .text:
                inner += escapeXMLText((child.stringValue ?? "").trimmingCharacters(in: .whitespacesAndNewlines))
            case .comment:
                inner += "<!--\((child.stringValue ?? "").trimmingCharacters(in: .whitespacesAndNewlines))-->"
            default:
                break
            }
        }
        return "<\(name)\(attrPart)>\(inner)</\(name)>"
    }

    private static func formatAttributes(_ attributes: [XMLNode]?) -> String {
        guard let attributes, !attributes.isEmpty else { return "" }
        return attributes.compactMap { attr -> String? in
            guard let key = attr.name, !key.isEmpty else { return nil }
            let val = escapeXMLAttribute(attr.stringValue ?? "")
            return " \(key)=\"\(val)\""
        }.joined()
    }

    private static func escapeXMLText(_ text: String) -> String {
        text.replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
    }

    private static func escapeXMLAttribute(_ text: String) -> String {
        escapeXMLText(text)
            .replacingOccurrences(of: "\"", with: "&quot;")
    }
}

private final class StrictXMLParserDelegate: NSObject, XMLParserDelegate {
    var capturedError: XMLSyntaxError?

    func parser(_ parser: XMLParser, parseErrorOccurred parseError: Error) {
        guard capturedError == nil else { return }
        let line = max(1, parser.lineNumber)
        let col = max(1, parser.columnNumber)
        let raw = parseError.localizedDescription
        capturedError = XMLSyntaxError(
            line: line,
            column: col,
            messageES: "XML mal formado: \(raw)",
            messageEN: "Malformed XML: \(raw)"
        )
    }

    func parser(_ parser: XMLParser, validationErrorOccurred validationError: Error) {
        guard capturedError == nil else { return }
        let line = max(1, parser.lineNumber)
        let col = max(1, parser.columnNumber)
        let raw = validationError.localizedDescription
        capturedError = XMLSyntaxError(
            line: line,
            column: col,
            messageES: "Error de validación XML: \(raw)",
            messageEN: "XML validation error: \(raw)"
        )
    }
}
