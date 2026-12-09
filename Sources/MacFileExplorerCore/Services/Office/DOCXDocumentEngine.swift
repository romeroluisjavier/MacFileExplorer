import AppKit
import Foundation

// MARK: - Atributos Personalizados para Fidelidad OOXML en Round-Trip

public extension NSAttributedString.Key {
    /// Nombre exacto de familia OOXML original (ej. `"Calibri"`, `"Aptos"`, `"Cambria"`) aunque macOS use sustitución visual.
    static let docxOriginalFontFamily = NSAttributedString.Key("com.macfileexplorer.docx.originalFontFamily")
    /// Color hexadecimal RGB del sombreado de párrafo (`<w:pPr><w:shd>`).
    static let docxParagraphFillHex = NSAttributedString.Key("com.macfileexplorer.docx.paragraphFillHex")
    /// Color hexadecimal RGB del borde inferior de párrafo (`<w:pPr><w:pBdr><w:bottom>`).
    static let docxParagraphBorderBottomHex = NSAttributedString.Key("com.macfileexplorer.docx.paragraphBorderBottomHex")
    /// Marcador interno para el salto visual sintético después de una tabla (evita acumular párrafos vacíos al guardar).
    static let docxSyntheticTableSpacer = NSAttributedString.Key("com.macfileexplorer.docx.syntheticTableSpacer")
}

// MARK: - Modelos Públicos de Documento Word (.docx)

public struct DOCXPageLayout: Sendable, Equatable {
    public var pageWidthPt: CGFloat
    public var pageHeightPt: CGFloat
    public var marginTopPt: CGFloat
    public var marginRightPt: CGFloat
    public var marginBottomPt: CGFloat
    public var marginLeftPt: CGFloat
    public var isLandscape: Bool
    public var headerText: String?
    public var footerText: String?
    public var columnCount: Int
    public var watermarkText: String?

    public init(
        pageWidthPt: CGFloat = 612,
        pageHeightPt: CGFloat = 792,
        marginTopPt: CGFloat = 72,
        marginRightPt: CGFloat = 72,
        marginBottomPt: CGFloat = 72,
        marginLeftPt: CGFloat = 72,
        isLandscape: Bool = false,
        headerText: String? = nil,
        footerText: String? = nil,
        columnCount: Int = 1,
        watermarkText: String? = nil
    ) {
        self.pageWidthPt = pageWidthPt
        self.pageHeightPt = pageHeightPt
        self.marginTopPt = marginTopPt
        self.marginRightPt = marginRightPt
        self.marginBottomPt = marginBottomPt
        self.marginLeftPt = marginLeftPt
        self.isLandscape = isLandscape
        self.headerText = headerText
        self.footerText = footerText
        self.columnCount = min(max(1, columnCount), 3)
        self.watermarkText = watermarkText
    }

    public static let standardLetter = DOCXPageLayout()

    public var contentWidthPt: CGFloat {
        max(180, pageWidthPt - marginLeftPt - marginRightPt)
    }
}

public struct DOCXThemeFonts: Sendable, Equatable {
    public var majorLatin: String
    public var minorLatin: String

    public init(majorLatin: String = "Calibri Light", minorLatin: String = "Calibri") {
        self.majorLatin = majorLatin
        self.minorLatin = minorLatin
    }
}

public struct DOCXLoadedDocument: @unchecked Sendable {
    public let attributedString: NSAttributedString
    public let pageLayout: DOCXPageLayout
    public let themeFonts: DOCXThemeFonts
    public let originalArchiveURL: URL

    public init(
        attributedString: NSAttributedString,
        pageLayout: DOCXPageLayout,
        themeFonts: DOCXThemeFonts,
        originalArchiveURL: URL
    ) {
        self.attributedString = attributedString
        self.pageLayout = pageLayout
        self.themeFonts = themeFonts
        self.originalArchiveURL = originalArchiveURL
    }
}

public enum DOCXEngineError: LocalizedError {
    case missingDocumentXML
    case invalidXML(String)

    public var errorDescription: String? {
        let isES = LocalizationManager.currentLanguageIsSpanish()
        switch self {
        case .missingDocumentXML:
            return isES
                ? "El archivo .docx no contiene word/document.xml."
                : "The .docx archive is missing word/document.xml."
        case .invalidXML(let part):
            return isES
                ? "No se pudo interpretar el contenido XML (\(part))."
                : "Could not parse OOXML content (\(part))."
        }
    }
}

// MARK: - Motor Nativo OOXML para Microsoft Word (.docx)

public enum DOCXDocumentEngine {

    // MARK: - Estructuras Internas de Estilo, Tema, Numeración y Relaciones

    private struct ThemePalette {
        var colors: [String: String] = [
            "dk1": "000000",
            "lt1": "FFFFFF",
            "dk2": "44546A",
            "lt2": "E7E6E6",
            "accent1": "4472C4",
            "accent2": "ED7D31",
            "accent3": "A5A5A5",
            "accent4": "FFC000",
            "accent5": "5B9BD5",
            "accent6": "70AD47",
            "hlink": "0563C1",
            "folHlink": "954F72"
        ]
        var fonts = DOCXThemeFonts()

        func resolveThemeColor(_ rawKey: String) -> String? {
            let key = rawKey.trimmingCharacters(in: .whitespacesAndNewlines)
            switch key {
            case "dk1", "dark1", "text1": return colors["dk1"]
            case "lt1", "light1", "background1": return colors["lt1"]
            case "dk2", "dark2", "text2": return colors["dk2"]
            case "lt2", "light2", "background2": return colors["lt2"]
            case "hlink", "hyperlink": return colors["hlink"]
            case "folHlink", "followedHyperlink": return colors["folHlink"]
            default: return colors[key]
            }
        }
    }

    private struct RelationshipEntry {
        let id: String
        let type: String
        let target: String
        let isExternal: Bool
    }

    private struct BorderSpec {
        var style: String = "none"
        var widthPt: CGFloat = 0
        var colorHex: String? = nil

        var isVisible: Bool {
            let lower = style.lowercased()
            return !lower.isEmpty && lower != "none" && lower != "nil" && widthPt > 0
        }
    }

    private struct BorderSet {
        var top: BorderSpec? = nil
        var bottom: BorderSpec? = nil
        var left: BorderSpec? = nil
        var right: BorderSpec? = nil
        var insideH: BorderSpec? = nil
        var insideV: BorderSpec? = nil

        mutating func merge(from override: BorderSet) {
            if let v = override.top { top = v }
            if let v = override.bottom { bottom = v }
            if let v = override.left { left = v }
            if let v = override.right { right = v }
            if let v = override.insideH { insideH = v }
            if let v = override.insideV { insideV = v }
        }
    }

    private struct CellMargins {
        var top: CGFloat? = nil
        var bottom: CGFloat? = nil
        var left: CGFloat? = nil
        var right: CGFloat? = nil

        mutating func merge(from override: CellMargins) {
            if let v = override.top { top = v }
            if let v = override.bottom { bottom = v }
            if let v = override.left { left = v }
            if let v = override.right { right = v }
        }
    }

    private struct TabStopSpec {
        var alignment: NSTextAlignment
        var positionPt: CGFloat
        var isClear: Bool
        var leader: String?
    }

    private struct RunProps {
        var fontFamily: String? = nil
        var fontSizePt: CGFloat? = nil
        var isBold: Bool? = nil
        var isItalic: Bool? = nil
        var isUnderline: Bool? = nil
        var isStrikethrough: Bool? = nil
        var vertAlign: Int? = nil // 1 = superscript, -1 = subscript, 0 = baseline
        var allCaps: Bool? = nil
        var colorHex: String? = nil
        var isAutoColor: Bool = false
        var highlightHex: String? = nil
        var shadingHex: String? = nil
        var charStyleId: String? = nil
        var kernPt: CGFloat? = nil

        mutating func merge(from override: RunProps) {
            if let v = override.fontFamily { fontFamily = v }
            if let v = override.fontSizePt { fontSizePt = v }
            if let v = override.isBold { isBold = v }
            if let v = override.isItalic { isItalic = v }
            if let v = override.isUnderline { isUnderline = v }
            if let v = override.isStrikethrough { isStrikethrough = v }
            if let v = override.vertAlign { vertAlign = v }
            if let v = override.allCaps { allCaps = v }
            if let v = override.colorHex {
                colorHex = v
                isAutoColor = false
            } else if override.isAutoColor {
                colorHex = nil
                isAutoColor = true
            }
            if let v = override.highlightHex { highlightHex = v }
            if let v = override.shadingHex { shadingHex = v }
            if let v = override.charStyleId { charStyleId = v }
            if let v = override.kernPt { kernPt = v }
        }
    }

    private struct ParagraphProps {
        var styleId: String? = nil
        var alignment: NSTextAlignment? = nil
        var spaceBeforePt: CGFloat? = nil
        var spaceAfterPt: CGFloat? = nil
        var lineSpacingMultiple: CGFloat? = nil
        var exactLineHeightPt: CGFloat? = nil
        var atLeastLineHeightPt: CGFloat? = nil
        var leftIndentPt: CGFloat? = nil
        var rightIndentPt: CGFloat? = nil
        var firstLineIndentPt: CGFloat? = nil
        var hangingIndentPt: CGFloat? = nil
        var numId: Int? = nil
        var ilvl: Int? = nil
        var shadingHex: String? = nil
        var borders: BorderSet = BorderSet()
        var tabStops: [TabStopSpec] = []
        var pageBreakBefore: Bool = false

        mutating func merge(from override: ParagraphProps) {
            if let v = override.styleId { styleId = v }
            if let v = override.alignment { alignment = v }
            if let v = override.spaceBeforePt { spaceBeforePt = v }
            if let v = override.spaceAfterPt { spaceAfterPt = v }
            if let v = override.lineSpacingMultiple {
                lineSpacingMultiple = v
                exactLineHeightPt = nil
                atLeastLineHeightPt = nil
            }
            if let v = override.exactLineHeightPt {
                exactLineHeightPt = v
                lineSpacingMultiple = nil
                atLeastLineHeightPt = nil
            }
            if let v = override.atLeastLineHeightPt {
                atLeastLineHeightPt = v
                lineSpacingMultiple = nil
                exactLineHeightPt = nil
            }
            if let v = override.leftIndentPt { leftIndentPt = v }
            if let v = override.rightIndentPt { rightIndentPt = v }
            if let v = override.firstLineIndentPt {
                firstLineIndentPt = v
                hangingIndentPt = nil
            }
            if let v = override.hangingIndentPt {
                hangingIndentPt = v
                firstLineIndentPt = nil
            }
            if let v = override.numId { numId = v }
            if let v = override.ilvl { ilvl = v }
            if let v = override.shadingHex { shadingHex = v }
            borders.merge(from: override.borders)
            if !override.tabStops.isEmpty {
                for tab in override.tabStops {
                    if tab.isClear {
                        tabStops.removeAll { abs($0.positionPt - tab.positionPt) < 1.0 }
                    } else {
                        tabStops.removeAll { abs($0.positionPt - tab.positionPt) < 1.0 }
                        tabStops.append(tab)
                    }
                }
            }
            if override.pageBreakBefore { pageBreakBefore = true }
        }
    }

    private struct TableConditionalStyle {
        var rPr = RunProps()
        var pPr = ParagraphProps()
        var cellFillHex: String? = nil
        var borders = BorderSet()
    }

    private struct StyleDefinition {
        let styleId: String
        let type: String // paragraph, character, table
        let name: String
        let basedOn: String?
        let isDefault: Bool
        var pPr = ParagraphProps()
        var rPr = RunProps()
        var tableBorders = BorderSet()
        var tableCellMargins = CellMargins()
        var tableFillHex: String? = nil
        var tableConditionals: [String: TableConditionalStyle] = [:]
    }

    private struct StylesCatalog {
        var docDefaultRun = RunProps()
        var docDefaultPara = ParagraphProps()
        var stylesById: [String: StyleDefinition] = [:]
        var defaultParagraphStyleId: String? = nil

        func resolveParagraph(styleId: String?) -> (ParagraphProps, RunProps) {
            var pOut = docDefaultPara
            var rOut = docDefaultRun

            let effectiveId = styleId ?? defaultParagraphStyleId
            if let effectiveId {
                var chain: [StyleDefinition] = []
                var visited: Set<String> = []
                var cursor: String? = effectiveId
                while let cid = cursor, !visited.contains(cid), let def = stylesById[cid] {
                    visited.insert(cid)
                    chain.append(def)
                    cursor = def.basedOn
                }
                // Si el estilo no hereda explícitamente del estilo por defecto y es diferente, aplica Normal como base
                if let defId = defaultParagraphStyleId,
                   !visited.contains(defId),
                   let normalDef = stylesById[defId] {
                    pOut.merge(from: normalDef.pPr)
                    rOut.merge(from: normalDef.rPr)
                }
                for def in chain.reversed() {
                    pOut.merge(from: def.pPr)
                    rOut.merge(from: def.rPr)
                }
            }
            return (pOut, rOut)
        }

        func resolveCharacter(styleId: String?) -> RunProps {
            guard let styleId else { return RunProps() }
            var chain: [StyleDefinition] = []
            var visited: Set<String> = []
            var cursor: String? = styleId
            while let cid = cursor, !visited.contains(cid), let def = stylesById[cid] {
                visited.insert(cid)
                chain.append(def)
                cursor = def.basedOn
            }
            var rOut = RunProps()
            for def in chain.reversed() {
                rOut.merge(from: def.rPr)
            }
            return rOut
        }

        func resolveTableStyle(styleId: String?) -> (
            borders: BorderSet,
            margins: CellMargins,
            fillHex: String?,
            rPr: RunProps,
            pPr: ParagraphProps,
            conditionals: [String: TableConditionalStyle]
        ) {
            guard let styleId else {
                return (BorderSet(), CellMargins(), nil, RunProps(), ParagraphProps(), [:])
            }
            var chain: [StyleDefinition] = []
            var visited: Set<String> = []
            var cursor: String? = styleId
            while let cid = cursor, !visited.contains(cid), let def = stylesById[cid] {
                visited.insert(cid)
                chain.append(def)
                cursor = def.basedOn
            }
            var borders = BorderSet()
            var margins = CellMargins()
            var fillHex: String? = nil
            var rPr = RunProps()
            var pPr = ParagraphProps()
            var conditionals: [String: TableConditionalStyle] = [:]

            for def in chain.reversed() {
                borders.merge(from: def.tableBorders)
                margins.merge(from: def.tableCellMargins)
                if let f = def.tableFillHex { fillHex = f }
                rPr.merge(from: def.rPr)
                pPr.merge(from: def.pPr)
                for (condKey, condVal) in def.tableConditionals {
                    if var existing = conditionals[condKey] {
                        existing.rPr.merge(from: condVal.rPr)
                        existing.pPr.merge(from: condVal.pPr)
                        if let f = condVal.cellFillHex { existing.cellFillHex = f }
                        existing.borders.merge(from: condVal.borders)
                        conditionals[condKey] = existing
                    } else {
                        conditionals[condKey] = condVal
                    }
                }
            }
            return (borders, margins, fillHex, rPr, pPr, conditionals)
        }
    }

    private struct NumberingLevel {
        let ilvl: Int
        let numFmt: String
        let lvlText: String
        let start: Int
        let suff: String
        let leftIndentPt: CGFloat?
        let hangingIndentPt: CGFloat?
        let rPr: RunProps
    }

    private struct NumberingCatalog {
        var abstractLevels: [Int: [Int: NumberingLevel]] = [:]
        var numToAbstract: [Int: Int] = [:]
        var startOverrides: [Int: [Int: Int]] = [:]
        var counters: [Int: [Int: Int]] = [:]

        mutating func nextLabelAndIndent(numId: Int, ilvl: Int) -> (label: String, leftPt: CGFloat?, hangingPt: CGFloat?, rPr: RunProps)? {
            guard numId > 0,
                  let absId = numToAbstract[numId],
                  let levelMap = abstractLevels[absId],
                  let lvl = levelMap[ilvl] else {
                return nil
            }

            if lvl.numFmt == "none" {
                return ("", lvl.leftIndentPt, lvl.hangingIndentPt, lvl.rPr)
            }

            var numCounters = counters[numId] ?? [:]
            if let existing = numCounters[ilvl] {
                numCounters[ilvl] = existing + 1
            } else {
                let startVal = startOverrides[numId]?[ilvl] ?? lvl.start
                numCounters[ilvl] = startVal
            }
            // Reinicia niveles más profundos al avanzar un nivel superior
            for deeper in (ilvl + 1)...8 {
                numCounters.removeValue(forKey: deeper)
            }
            counters[numId] = numCounters

            let suffix: String
            switch lvl.suff {
            case "space": suffix = " "
            case "nothing": suffix = ""
            default: suffix = "\t"
            }

            if lvl.numFmt == "bullet" {
                let cleanBullet = Self.normalizeBulletGlyph(lvl.lvlText, ilvl: ilvl)
                return (cleanBullet + suffix, lvl.leftIndentPt, lvl.hangingIndentPt, lvl.rPr)
            }

            var rendered = lvl.lvlText
            for lvIdx in 0...8 {
                let placeholder = "%\(lvIdx + 1)"
                if rendered.contains(placeholder) {
                    let countVal = numCounters[lvIdx] ?? (levelMap[lvIdx]?.start ?? 1)
                    let fmt = levelMap[lvIdx]?.numFmt ?? "decimal"
                    let formatted = Self.formatCounter(countVal, format: fmt)
                    rendered = rendered.replacingOccurrences(of: placeholder, with: formatted)
                }
            }
            return (rendered + suffix, lvl.leftIndentPt, lvl.hangingIndentPt, lvl.rPr)
        }

        private static func normalizeBulletGlyph(_ raw: String, ilvl: Int) -> String {
            let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.isEmpty {
                return ilvl == 0 ? "•" : (ilvl == 1 ? "◦" : "▪")
            }
            if let scalar = trimmed.unicodeScalars.first {
                switch scalar.value {
                case 0xF0B7, 0x2022, 0xF06C: return "•"
                case 0xF06F, 0x25CB, 0x25E6: return "◦"
                case 0xF0A7, 0xF0A8, 0x25AA, 0x25A0: return "▪"
                case 0xF0D8, 0x25B8, 0x27A2: return "▸"
                case 0xF0FC, 0x2713: return "✓"
                default:
                    if trimmed == "o" { return "◦" }
                    if scalar.value >= 0xF000 && scalar.value <= 0xF8FF {
                        return ilvl == 0 ? "•" : (ilvl == 1 ? "◦" : "▪")
                    }
                    return trimmed
                }
            }
            return "•"
        }

        private static func formatCounter(_ value: Int, format: String) -> String {
            let n = max(1, value)
            switch format {
            case "lowerLetter":
                return alphabeticLabel(n, uppercase: false)
            case "upperLetter":
                return alphabeticLabel(n, uppercase: true)
            case "lowerRoman":
                return romanNumeral(n).lowercased()
            case "upperRoman":
                return romanNumeral(n)
            default:
                return "\(n)"
            }
        }

        private static func alphabeticLabel(_ n: Int, uppercase: Bool) -> String {
            var num = n
            var chars: [Character] = []
            let base: UInt32 = uppercase ? 65 : 97
            while num > 0 {
                num -= 1
                if let scalar = UnicodeScalar(base + UInt32(num % 26)) {
                    chars.append(Character(scalar))
                }
                num /= 26
            }
            return String(chars.reversed())
        }

        private static func romanNumeral(_ n: Int) -> String {
            let values: [(Int, String)] = [
                (1000, "M"), (900, "CM"), (500, "D"), (400, "CD"),
                (100, "C"), (90, "XC"), (50, "L"), (40, "XL"),
                (10, "X"), (9, "IX"), (5, "V"), (4, "IV"), (1, "I")
            ]
            var rem = min(n, 3999)
            var out = ""
            for (v, sym) in values {
                while rem >= v {
                    out += sym
                    rem -= v
                }
            }
            return out
        }
    }

    private struct ParseContext {
        let rootDir: URL
        let theme: ThemePalette
        let styles: StylesCatalog
        var numbering: NumberingCatalog
        let rels: [String: RelationshipEntry]
        var pageLayout: DOCXPageLayout
    }

    // MARK: - 1. Lector OOXML de Alta Fidelidad (.docx)

    public static func load(url: URL) throws -> DOCXLoadedDocument {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("mfe_docx_read_\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        try OOXMLArchiveUtility.unzip(archiveURL: url, to: tempDir)

        let wordDir = tempDir.appendingPathComponent("word", isDirectory: true)
        let docXMLURL = wordDir.appendingPathComponent("document.xml")
        guard FileManager.default.fileExists(atPath: docXMLURL.path(percentEncoded: false)) else {
            throw DOCXEngineError.missingDocumentXML
        }

        let theme = parseTheme(at: wordDir.appendingPathComponent("theme/theme1.xml"))
        let styles = parseStyles(at: wordDir.appendingPathComponent("styles.xml"), theme: theme)
        let numbering = parseNumbering(at: wordDir.appendingPathComponent("numbering.xml"), theme: theme)
        let rels = parseRelationships(at: wordDir.appendingPathComponent("_rels/document.xml.rels"))

        let docXML = try XMLDocument(contentsOf: docXMLURL, options: [.nodePreserveWhitespace])
        guard let docRoot = docXML.rootElement(),
              let bodyEl = OOXMLArchiveUtility.firstChild(of: docRoot, localName: "body") else {
            throw DOCXEngineError.invalidXML("word/document.xml")
        }

        let pageLayout = parseSectionLayout(in: bodyEl, rels: rels, wordDir: wordDir)

        var ctx = ParseContext(
            rootDir: tempDir,
            theme: theme,
            styles: styles,
            numbering: numbering,
            rels: rels,
            pageLayout: pageLayout
        )

        let output = NSMutableAttributedString()
        let bodyChildren = (bodyEl.children ?? []).compactMap { $0 as? XMLElement }
        for (idx, child) in bodyChildren.enumerated() {
            let local = child.localName ?? child.name ?? ""
            switch local {
            case "p":
                let isLast = (idx == bodyChildren.count - 1)
                    || ((bodyChildren.dropFirst(idx + 1).allSatisfy { ($0.localName ?? $0.name ?? "") == "sectPr" }))
                let paraAttr = buildParagraph(
                    child,
                    ctx: &ctx,
                    maxContentWidthPt: ctx.pageLayout.contentWidthPt,
                    inheritedTableRunProps: nil,
                    inheritedTableParaProps: nil,
                    enclosingBgHex: nil,
                    tableBlock: nil,
                    appendTrailingNewline: !isLast
                )
                output.append(paraAttr)
            case "tbl":
                let tblAttr = buildTable(child, ctx: &ctx, maxContentWidthPt: ctx.pageLayout.contentWidthPt)
                output.append(tblAttr)
            case "sdt":
                // Content controls (ej. Tabla de Contenidos moderna en Word)
                if let sdtContent = OOXMLArchiveUtility.firstChild(of: child, localName: "sdtContent") {
                    appendContainerChildren(of: sdtContent, into: output, ctx: &ctx)
                }
            default:
                break
            }
        }

        // Asegura que un documento vacío tenga al menos atributos base del tema
        if output.length == 0 {
            let (_, baseRun) = ctx.styles.resolveParagraph(styleId: nil)
            let baseAttrs = buildNSAttributes(from: baseRun, theme: ctx.theme, enclosingBgHex: nil, linkURL: nil)
            let pStyle = NSMutableParagraphStyle()
            pStyle.lineHeightMultiple = 1.15
            var attrs = baseAttrs
            attrs[.paragraphStyle] = pStyle
            output.append(NSAttributedString(string: "", attributes: attrs))
        }

        return DOCXLoadedDocument(
            attributedString: output.copy() as? NSAttributedString ?? output,
            pageLayout: ctx.pageLayout,
            themeFonts: ctx.theme.fonts,
            originalArchiveURL: url
        )
    }

    private static func appendContainerChildren(of container: XMLElement, into output: NSMutableAttributedString, ctx: inout ParseContext) {
        let elements = (container.children ?? []).compactMap { $0 as? XMLElement }
        for child in elements {
            let local = child.localName ?? child.name ?? ""
            switch local {
            case "p":
                output.append(
                    buildParagraph(
                        child,
                        ctx: &ctx,
                        maxContentWidthPt: ctx.pageLayout.contentWidthPt,
                        inheritedTableRunProps: nil,
                        inheritedTableParaProps: nil,
                        enclosingBgHex: nil,
                        tableBlock: nil,
                        appendTrailingNewline: true
                    )
                )
            case "tbl":
                output.append(buildTable(child, ctx: &ctx, maxContentWidthPt: ctx.pageLayout.contentWidthPt))
            case "sdt":
                if let inner = OOXMLArchiveUtility.firstChild(of: child, localName: "sdtContent") {
                    appendContainerChildren(of: inner, into: output, ctx: &ctx)
                }
            default:
                break
            }
        }
    }

    // MARK: - Parser de word/theme/theme1.xml

    private static func parseTheme(at url: URL) -> ThemePalette {
        var palette = ThemePalette()
        guard FileManager.default.fileExists(atPath: url.path(percentEncoded: false)),
              let xml = try? XMLDocument(contentsOf: url, options: []),
              let root = xml.rootElement(),
              let themeElements = OOXMLArchiveUtility.firstChild(of: root, localName: "themeElements") else {
            return palette
        }

        if let clrScheme = OOXMLArchiveUtility.firstChild(of: themeElements, localName: "clrScheme") {
            let slots = ["dk1", "lt1", "dk2", "lt2", "accent1", "accent2", "accent3", "accent4", "accent5", "accent6", "hlink", "folHlink"]
            for slot in slots {
                guard let slotEl = OOXMLArchiveUtility.firstChild(of: clrScheme, localName: slot) else { continue }
                if let srgb = OOXMLArchiveUtility.firstChild(of: slotEl, localName: "srgbClr"),
                   let val = OOXMLArchiveUtility.attributeValue(of: srgb, localName: "val"),
                   let clean = normalizeHex6(val) {
                    palette.colors[slot] = clean
                } else if let sys = OOXMLArchiveUtility.firstChild(of: slotEl, localName: "sysClr"),
                          let lastClr = OOXMLArchiveUtility.attributeValue(of: sys, localName: "lastClr"),
                          let clean = normalizeHex6(lastClr) {
                    palette.colors[slot] = clean
                }
            }
        }

        if let fontScheme = OOXMLArchiveUtility.firstChild(of: themeElements, localName: "fontScheme") {
            if let majorFont = OOXMLArchiveUtility.firstChild(of: fontScheme, localName: "majorFont"),
               let latin = OOXMLArchiveUtility.firstChild(of: majorFont, localName: "latin"),
               let typeface = OOXMLArchiveUtility.attributeValue(of: latin, localName: "typeface"),
               !typeface.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                palette.fonts.majorLatin = typeface
            }
            if let minorFont = OOXMLArchiveUtility.firstChild(of: fontScheme, localName: "minorFont"),
               let latin = OOXMLArchiveUtility.firstChild(of: minorFont, localName: "latin"),
               let typeface = OOXMLArchiveUtility.attributeValue(of: latin, localName: "typeface"),
               !typeface.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                palette.fonts.minorLatin = typeface
            }
        }

        return palette
    }

    // MARK: - Parser de word/styles.xml

    private static func parseStyles(at url: URL, theme: ThemePalette) -> StylesCatalog {
        var catalog = StylesCatalog()
        // Valores por defecto estándar de WordprocessingML si docDefaults no especifica
        catalog.docDefaultRun.fontFamily = theme.fonts.minorLatin
        catalog.docDefaultRun.fontSizePt = 11.0
        catalog.docDefaultRun.isAutoColor = true
        catalog.docDefaultPara.spaceAfterPt = 8.0
        catalog.docDefaultPara.lineSpacingMultiple = 1.08

        guard FileManager.default.fileExists(atPath: url.path(percentEncoded: false)),
              let xml = try? XMLDocument(contentsOf: url, options: []),
              let root = xml.rootElement() else {
            return catalog
        }

        if let docDefaults = OOXMLArchiveUtility.firstChild(of: root, localName: "docDefaults") {
            if let rPrDefault = OOXMLArchiveUtility.firstChild(of: docDefaults, localName: "rPrDefault"),
               let rPrEl = OOXMLArchiveUtility.firstChild(of: rPrDefault, localName: "rPr") {
                let parsed = parseRunProps(rPrEl, theme: theme)
                catalog.docDefaultRun.merge(from: parsed)
            }
            if let pPrDefault = OOXMLArchiveUtility.firstChild(of: docDefaults, localName: "pPrDefault"),
               let pPrEl = OOXMLArchiveUtility.firstChild(of: pPrDefault, localName: "pPr") {
                let parsed = parseParagraphProps(pPrEl, theme: theme)
                catalog.docDefaultPara.merge(from: parsed)
            }
        }

        for styleEl in OOXMLArchiveUtility.childElements(of: root, localName: "style") {
            guard let styleId = OOXMLArchiveUtility.attributeValue(of: styleEl, localName: "styleId") else { continue }
            let type = OOXMLArchiveUtility.attributeValue(of: styleEl, localName: "type") ?? "paragraph"
            let isDefaultAttr = OOXMLArchiveUtility.attributeValue(of: styleEl, localName: "default")
            let isDefault = (isDefaultAttr == "1" || isDefaultAttr?.lowercased() == "true")
            let name = OOXMLArchiveUtility.firstChild(of: styleEl, localName: "name")
                .flatMap { OOXMLArchiveUtility.attributeValue(of: $0, localName: "val") } ?? styleId
            let basedOn = OOXMLArchiveUtility.firstChild(of: styleEl, localName: "basedOn")
                .flatMap { OOXMLArchiveUtility.attributeValue(of: $0, localName: "val") }

            var def = StyleDefinition(
                styleId: styleId,
                type: type,
                name: name,
                basedOn: basedOn,
                isDefault: isDefault
            )

            if let pPrEl = OOXMLArchiveUtility.firstChild(of: styleEl, localName: "pPr") {
                def.pPr = parseParagraphProps(pPrEl, theme: theme)
            }
            if let rPrEl = OOXMLArchiveUtility.firstChild(of: styleEl, localName: "rPr") {
                def.rPr = parseRunProps(rPrEl, theme: theme)
            }
            if type == "table" {
                if let tblPrEl = OOXMLArchiveUtility.firstChild(of: styleEl, localName: "tblPr") {
                    if let bordersEl = OOXMLArchiveUtility.firstChild(of: tblPrEl, localName: "tblBorders") {
                        def.tableBorders = parseBorderSet(bordersEl, theme: theme)
                    }
                    if let marEl = OOXMLArchiveUtility.firstChild(of: tblPrEl, localName: "tblCellMar") {
                        def.tableCellMargins = parseCellMargins(marEl)
                    }
                    if let shdEl = OOXMLArchiveUtility.firstChild(of: tblPrEl, localName: "shd") {
                        def.tableFillHex = parseShadingColor(shdEl, theme: theme)
                    }
                }
                if let tcPrEl = OOXMLArchiveUtility.firstChild(of: styleEl, localName: "tcPr") {
                    if let shdEl = OOXMLArchiveUtility.firstChild(of: tcPrEl, localName: "shd"),
                       let fill = parseShadingColor(shdEl, theme: theme) {
                        def.tableFillHex = fill
                    }
                    if let tcBorders = OOXMLArchiveUtility.firstChild(of: tcPrEl, localName: "tcBorders") {
                        def.tableBorders.merge(from: parseBorderSet(tcBorders, theme: theme))
                    }
                }
                for condEl in OOXMLArchiveUtility.childElements(of: styleEl, localName: "tblStylePr") {
                    guard let condType = OOXMLArchiveUtility.attributeValue(of: condEl, localName: "type") else { continue }
                    var cond = TableConditionalStyle()
                    if let rPrEl = OOXMLArchiveUtility.firstChild(of: condEl, localName: "rPr") {
                        cond.rPr = parseRunProps(rPrEl, theme: theme)
                    }
                    if let pPrEl = OOXMLArchiveUtility.firstChild(of: condEl, localName: "pPr") {
                        cond.pPr = parseParagraphProps(pPrEl, theme: theme)
                    }
                    if let tcPrEl = OOXMLArchiveUtility.firstChild(of: condEl, localName: "tcPr") {
                        if let shdEl = OOXMLArchiveUtility.firstChild(of: tcPrEl, localName: "shd") {
                            cond.cellFillHex = parseShadingColor(shdEl, theme: theme)
                        }
                        if let bEl = OOXMLArchiveUtility.firstChild(of: tcPrEl, localName: "tcBorders") {
                            cond.borders = parseBorderSet(bEl, theme: theme)
                        }
                    }
                    def.tableConditionals[condType] = cond
                }
            }

            if isDefault && type == "paragraph" {
                catalog.defaultParagraphStyleId = styleId
            }
            catalog.stylesById[styleId] = def
        }

        if catalog.defaultParagraphStyleId == nil, catalog.stylesById["Normal"] != nil {
            catalog.defaultParagraphStyleId = "Normal"
        }

        return catalog
    }

    // MARK: - Parser de word/numbering.xml

    private static func parseNumbering(at url: URL, theme: ThemePalette) -> NumberingCatalog {
        var catalog = NumberingCatalog()
        guard FileManager.default.fileExists(atPath: url.path(percentEncoded: false)),
              let xml = try? XMLDocument(contentsOf: url, options: []),
              let root = xml.rootElement() else {
            return catalog
        }

        for absEl in OOXMLArchiveUtility.childElements(of: root, localName: "abstractNum") {
            guard let absIdStr = OOXMLArchiveUtility.attributeValue(of: absEl, localName: "abstractNumId"),
                  let absId = Int(absIdStr) else { continue }
            var levels: [Int: NumberingLevel] = [:]
            for lvlEl in OOXMLArchiveUtility.childElements(of: absEl, localName: "lvl") {
                guard let ilvlStr = OOXMLArchiveUtility.attributeValue(of: lvlEl, localName: "ilvl"),
                      let ilvl = Int(ilvlStr) else { continue }
                let numFmt = OOXMLArchiveUtility.firstChild(of: lvlEl, localName: "numFmt")
                    .flatMap { OOXMLArchiveUtility.attributeValue(of: $0, localName: "val") } ?? "decimal"
                let lvlText = OOXMLArchiveUtility.firstChild(of: lvlEl, localName: "lvlText")
                    .flatMap { OOXMLArchiveUtility.attributeValue(of: $0, localName: "val") } ?? "•"
                let start = OOXMLArchiveUtility.firstChild(of: lvlEl, localName: "start")
                    .flatMap { OOXMLArchiveUtility.attributeValue(of: $0, localName: "val") }
                    .flatMap(Int.init) ?? 1
                let suff = OOXMLArchiveUtility.firstChild(of: lvlEl, localName: "suff")
                    .flatMap { OOXMLArchiveUtility.attributeValue(of: $0, localName: "val") } ?? "tab"

                var leftPt: CGFloat? = nil
                var hangingPt: CGFloat? = nil
                if let pPrEl = OOXMLArchiveUtility.firstChild(of: lvlEl, localName: "pPr"),
                   let indEl = OOXMLArchiveUtility.firstChild(of: pPrEl, localName: "ind") {
                    if let l = twipsToPoints(OOXMLArchiveUtility.attributeValue(of: indEl, localName: "left")
                                             ?? OOXMLArchiveUtility.attributeValue(of: indEl, localName: "start")) {
                        leftPt = l
                    }
                    if let h = twipsToPoints(OOXMLArchiveUtility.attributeValue(of: indEl, localName: "hanging")) {
                        hangingPt = h
                    }
                }
                let rPr = OOXMLArchiveUtility.firstChild(of: lvlEl, localName: "rPr")
                    .map { parseRunProps($0, theme: theme) } ?? RunProps()

                levels[ilvl] = NumberingLevel(
                    ilvl: ilvl,
                    numFmt: numFmt,
                    lvlText: lvlText,
                    start: start,
                    suff: suff,
                    leftIndentPt: leftPt,
                    hangingIndentPt: hangingPt,
                    rPr: rPr
                )
            }
            catalog.abstractLevels[absId] = levels
        }

        for numEl in OOXMLArchiveUtility.childElements(of: root, localName: "num") {
            guard let numIdStr = OOXMLArchiveUtility.attributeValue(of: numEl, localName: "numId"),
                  let numId = Int(numIdStr),
                  let absRefEl = OOXMLArchiveUtility.firstChild(of: numEl, localName: "abstractNumId"),
                  let absIdStr = OOXMLArchiveUtility.attributeValue(of: absRefEl, localName: "val"),
                  let absId = Int(absIdStr) else { continue }
            catalog.numToAbstract[numId] = absId

            for ovEl in OOXMLArchiveUtility.childElements(of: numEl, localName: "lvlOverride") {
                guard let ilvlStr = OOXMLArchiveUtility.attributeValue(of: ovEl, localName: "ilvl"),
                      let ilvl = Int(ilvlStr),
                      let startOv = OOXMLArchiveUtility.firstChild(of: ovEl, localName: "startOverride"),
                      let startVal = OOXMLArchiveUtility.attributeValue(of: startOv, localName: "val").flatMap(Int.init) else {
                    continue
                }
                var map = catalog.startOverrides[numId] ?? [:]
                map[ilvl] = startVal
                catalog.startOverrides[numId] = map
            }
        }

        return catalog
    }

    // MARK: - Parser de Relaciones (_rels/document.xml.rels)

    private static func parseRelationships(at url: URL) -> [String: RelationshipEntry] {
        var result: [String: RelationshipEntry] = [:]
        guard FileManager.default.fileExists(atPath: url.path(percentEncoded: false)),
              let xml = try? XMLDocument(contentsOf: url, options: []),
              let root = xml.rootElement() else {
            return result
        }
        for rel in OOXMLArchiveUtility.childElements(of: root, localName: "Relationship") {
            guard let id = OOXMLArchiveUtility.attributeValue(of: rel, localName: "Id"),
                  let target = OOXMLArchiveUtility.attributeValue(of: rel, localName: "Target") else { continue }
            let type = OOXMLArchiveUtility.attributeValue(of: rel, localName: "Type") ?? ""
            let mode = OOXMLArchiveUtility.attributeValue(of: rel, localName: "TargetMode") ?? ""
            result[id] = RelationshipEntry(
                id: id,
                type: type,
                target: target,
                isExternal: mode.lowercased() == "external"
            )
        }
        return result
    }

    // MARK: - Parser de Sección (<w:sectPr>: Tamaño de Página, Márgenes, Encabezado y Pie)

    private static func parseSectionLayout(
        in bodyEl: XMLElement,
        rels: [String: RelationshipEntry],
        wordDir: URL
    ) -> DOCXPageLayout {
        var layout = DOCXPageLayout.standardLetter

        // Busca el <w:sectPr> principal en <w:body> o el último <w:pPr><w:sectPr>
        var sectPr = OOXMLArchiveUtility.firstChild(of: bodyEl, localName: "sectPr")
        if sectPr == nil {
            for pEl in OOXMLArchiveUtility.childElements(of: bodyEl, localName: "p").reversed() {
                if let pPr = OOXMLArchiveUtility.firstChild(of: pEl, localName: "pPr"),
                   let found = OOXMLArchiveUtility.firstChild(of: pPr, localName: "sectPr") {
                    sectPr = found
                    break
                }
            }
        }

        guard let sectPr else { return layout }

        if let pgSz = OOXMLArchiveUtility.firstChild(of: sectPr, localName: "pgSz") {
            let orient = OOXMLArchiveUtility.attributeValue(of: pgSz, localName: "orient")?.lowercased()
            layout.isLandscape = (orient == "landscape")
            if let wPt = twipsToPoints(OOXMLArchiveUtility.attributeValue(of: pgSz, localName: "w")), wPt >= 180 {
                layout.pageWidthPt = wPt
            }
            if let hPt = twipsToPoints(OOXMLArchiveUtility.attributeValue(of: pgSz, localName: "h")), hPt >= 180 {
                layout.pageHeightPt = hPt
            }
            if layout.isLandscape && layout.pageWidthPt < layout.pageHeightPt {
                swap(&layout.pageWidthPt, &layout.pageHeightPt)
            }
        }

        if let pgMar = OOXMLArchiveUtility.firstChild(of: sectPr, localName: "pgMar") {
            if let v = twipsToPoints(OOXMLArchiveUtility.attributeValue(of: pgMar, localName: "top")), v >= 0 {
                layout.marginTopPt = v
            }
            if let v = twipsToPoints(OOXMLArchiveUtility.attributeValue(of: pgMar, localName: "right")), v >= 0 {
                layout.marginRightPt = v
            }
            if let v = twipsToPoints(OOXMLArchiveUtility.attributeValue(of: pgMar, localName: "bottom")), v >= 0 {
                layout.marginBottomPt = v
            }
            if let v = twipsToPoints(OOXMLArchiveUtility.attributeValue(of: pgMar, localName: "left")), v >= 0 {
                layout.marginLeftPt = v
            }
        }

        if let colsEl = OOXMLArchiveUtility.firstChild(of: sectPr, localName: "cols"),
           let numStr = OOXMLArchiveUtility.attributeValue(of: colsEl, localName: "num"),
           let colsNum = Int(numStr) {
            layout.columnCount = min(max(1, colsNum), 3)
        }

        // Encabezado y pie de página opcionales (tipo "default" prioritario)
        let headerRefs = OOXMLArchiveUtility.childElements(of: sectPr, localName: "headerReference")
        let chosenHeader = headerRefs.first { OOXMLArchiveUtility.attributeValue(of: $0, localName: "type") == "default" } ?? headerRefs.first
        if let hRef = chosenHeader,
           let rid = OOXMLArchiveUtility.relationshipID(of: hRef),
           let rel = rels[rid], !rel.isExternal {
            layout.headerText = extractPlainTextFromPart(resolveWordPartURL(target: rel.target, wordDir: wordDir))
        }

        let footerRefs = OOXMLArchiveUtility.childElements(of: sectPr, localName: "footerReference")
        let chosenFooter = footerRefs.first { OOXMLArchiveUtility.attributeValue(of: $0, localName: "type") == "default" } ?? footerRefs.first
        if let fRef = chosenFooter,
           let rid = OOXMLArchiveUtility.relationshipID(of: fRef),
           let rel = rels[rid], !rel.isExternal {
            layout.footerText = extractPlainTextFromPart(resolveWordPartURL(target: rel.target, wordDir: wordDir))
        }

        return layout
    }

    private static func extractPlainTextFromPart(_ url: URL) -> String? {
        guard FileManager.default.fileExists(atPath: url.path(percentEncoded: false)),
              let xml = try? XMLDocument(contentsOf: url, options: []),
              let root = xml.rootElement() else {
            return nil
        }
        var lines: [String] = []
        for pEl in OOXMLArchiveUtility.childElements(of: root, localName: "p") {
            var line = ""
            collectVisibleText(from: pEl, into: &line)
            let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty {
                lines.append(trimmed)
            }
        }
        let joined = lines.joined(separator: " · ")
        return joined.isEmpty ? nil : joined
    }

    private static func collectVisibleText(from element: XMLElement, into buffer: inout String) {
        var skipFieldInstr = false
        for node in element.children ?? [] {
            guard let child = node as? XMLElement else { continue }
            let local = child.localName ?? child.name ?? ""
            if local == "r" {
                if let fldChar = OOXMLArchiveUtility.firstChild(of: child, localName: "fldChar"),
                   let fldType = OOXMLArchiveUtility.attributeValue(of: fldChar, localName: "fldCharType") {
                    if fldType == "begin" { skipFieldInstr = true }
                    else if fldType == "separate" || fldType == "end" { skipFieldInstr = false }
                }
                if !skipFieldInstr {
                    for rChild in (child.children ?? []).compactMap({ $0 as? XMLElement }) {
                        let rl = rChild.localName ?? rChild.name ?? ""
                        if rl == "t" {
                            buffer.append(rChild.stringValue ?? "")
                        } else if rl == "tab" {
                            buffer.append("  ")
                        }
                    }
                }
            } else if local == "hyperlink" {
                collectVisibleText(from: child, into: &buffer)
            }
        }
    }

    // MARK: - Parsers de Propiedades de Párrafo y Run

    private static func parseRunProps(_ rPr: XMLElement, theme: ThemePalette) -> RunProps {
        var props = RunProps()

        if let rStyle = OOXMLArchiveUtility.firstChild(of: rPr, localName: "rStyle"),
           let val = OOXMLArchiveUtility.attributeValue(of: rStyle, localName: "val") {
            props.charStyleId = val
        }

        if let rFonts = OOXMLArchiveUtility.firstChild(of: rPr, localName: "rFonts") {
            let asciiTheme = OOXMLArchiveUtility.attributeValue(of: rFonts, localName: "asciiTheme")
                ?? OOXMLArchiveUtility.attributeValue(of: rFonts, localName: "hAnsiTheme")
            if let themeKey = asciiTheme?.lowercased() {
                if themeKey.hasPrefix("major") {
                    props.fontFamily = theme.fonts.majorLatin
                } else if themeKey.hasPrefix("minor") {
                    props.fontFamily = theme.fonts.minorLatin
                }
            }
            if props.fontFamily == nil {
                let rawFont = OOXMLArchiveUtility.attributeValue(of: rFonts, localName: "ascii")
                    ?? OOXMLArchiveUtility.attributeValue(of: rFonts, localName: "hAnsi")
                    ?? OOXMLArchiveUtility.attributeValue(of: rFonts, localName: "cs")
                    ?? OOXMLArchiveUtility.attributeValue(of: rFonts, localName: "eastAsia")
                if let rawFont, !rawFont.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    props.fontFamily = resolveThemeFontPlaceholder(rawFont, theme: theme)
                }
            }
        }

        if let szEl = OOXMLArchiveUtility.firstChild(of: rPr, localName: "sz") ?? OOXMLArchiveUtility.firstChild(of: rPr, localName: "szCs"),
           let valStr = OOXMLArchiveUtility.attributeValue(of: szEl, localName: "val"),
           let halfPts = Double(valStr), halfPts > 0 {
            props.fontSizePt = CGFloat(halfPts / 2.0)
        }

        if let bEl = OOXMLArchiveUtility.firstChild(of: rPr, localName: "b") {
            props.isBold = parseOOXMLBoolToggle(bEl)
        }
        if let iEl = OOXMLArchiveUtility.firstChild(of: rPr, localName: "i") {
            props.isItalic = parseOOXMLBoolToggle(iEl)
        }
        if let uEl = OOXMLArchiveUtility.firstChild(of: rPr, localName: "u") {
            let val = OOXMLArchiveUtility.attributeValue(of: uEl, localName: "val")?.lowercased() ?? "single"
            props.isUnderline = (val != "none" && val != "false" && val != "0")
        }
        if let sEl = OOXMLArchiveUtility.firstChild(of: rPr, localName: "strike")
            ?? OOXMLArchiveUtility.firstChild(of: rPr, localName: "dstrike") {
            props.isStrikethrough = parseOOXMLBoolToggle(sEl)
        }
        if let capsEl = OOXMLArchiveUtility.firstChild(of: rPr, localName: "caps") {
            props.allCaps = parseOOXMLBoolToggle(capsEl)
        }
        if let vaEl = OOXMLArchiveUtility.firstChild(of: rPr, localName: "vertAlign"),
           let val = OOXMLArchiveUtility.attributeValue(of: vaEl, localName: "val")?.lowercased() {
            switch val {
            case "superscript": props.vertAlign = 1
            case "subscript": props.vertAlign = -1
            default: props.vertAlign = 0
            }
        }

        if let colorEl = OOXMLArchiveUtility.firstChild(of: rPr, localName: "color") {
            if let resolved = resolveColorElement(colorEl, theme: theme) {
                props.colorHex = resolved
                props.isAutoColor = false
            } else if OOXMLArchiveUtility.attributeValue(of: colorEl, localName: "val")?.lowercased() == "auto" {
                props.isAutoColor = true
            }
        }

        if let hlEl = OOXMLArchiveUtility.firstChild(of: rPr, localName: "highlight"),
           let val = OOXMLArchiveUtility.attributeValue(of: hlEl, localName: "val")?.lowercased(),
           let hex = namedHighlightHex(val) {
            props.highlightHex = hex
        }

        if let shdEl = OOXMLArchiveUtility.firstChild(of: rPr, localName: "shd"),
           let fill = parseShadingColor(shdEl, theme: theme) {
            props.shadingHex = fill
        }

        if let spacingEl = OOXMLArchiveUtility.firstChild(of: rPr, localName: "spacing"),
           let kern = twipsToPoints(OOXMLArchiveUtility.attributeValue(of: spacingEl, localName: "val")) {
            props.kernPt = kern
        }

        return props
    }

    private static func parseParagraphProps(_ pPr: XMLElement, theme: ThemePalette) -> ParagraphProps {
        var props = ParagraphProps()

        if let pStyle = OOXMLArchiveUtility.firstChild(of: pPr, localName: "pStyle"),
           let val = OOXMLArchiveUtility.attributeValue(of: pStyle, localName: "val") {
            props.styleId = val
        }

        if let jc = OOXMLArchiveUtility.firstChild(of: pPr, localName: "jc"),
           let val = OOXMLArchiveUtility.attributeValue(of: jc, localName: "val")?.lowercased() {
            switch val {
            case "center": props.alignment = .center
            case "right", "end": props.alignment = .right
            case "both", "distribute": props.alignment = .justified
            default: props.alignment = .left
            }
        }

        if let spacing = OOXMLArchiveUtility.firstChild(of: pPr, localName: "spacing") {
            if let before = twipsToPoints(OOXMLArchiveUtility.attributeValue(of: spacing, localName: "before")) {
                props.spaceBeforePt = max(0, before)
            }
            if let after = twipsToPoints(OOXMLArchiveUtility.attributeValue(of: spacing, localName: "after")) {
                props.spaceAfterPt = max(0, after)
            }
            if let lineStr = OOXMLArchiveUtility.attributeValue(of: spacing, localName: "line"),
               let lineVal = Double(lineStr), lineVal > 0 {
                let rule = OOXMLArchiveUtility.attributeValue(of: spacing, localName: "lineRule")?.lowercased() ?? "auto"
                switch rule {
                case "exact":
                    props.exactLineHeightPt = CGFloat(lineVal / 20.0)
                case "atleast":
                    props.atLeastLineHeightPt = CGFloat(lineVal / 20.0)
                default:
                    props.lineSpacingMultiple = max(0.8, CGFloat(lineVal / 240.0))
                }
            }
        }

        if let ind = OOXMLArchiveUtility.firstChild(of: pPr, localName: "ind") {
            if let left = twipsToPoints(OOXMLArchiveUtility.attributeValue(of: ind, localName: "left")
                                        ?? OOXMLArchiveUtility.attributeValue(of: ind, localName: "start")) {
                props.leftIndentPt = max(0, left)
            }
            if let right = twipsToPoints(OOXMLArchiveUtility.attributeValue(of: ind, localName: "right")
                                         ?? OOXMLArchiveUtility.attributeValue(of: ind, localName: "end")) {
                props.rightIndentPt = max(0, right)
            }
            if let firstLine = twipsToPoints(OOXMLArchiveUtility.attributeValue(of: ind, localName: "firstLine")) {
                props.firstLineIndentPt = max(0, firstLine)
            }
            if let hanging = twipsToPoints(OOXMLArchiveUtility.attributeValue(of: ind, localName: "hanging")) {
                props.hangingIndentPt = max(0, hanging)
            }
        }

        if let numPr = OOXMLArchiveUtility.firstChild(of: pPr, localName: "numPr") {
            if let numIdEl = OOXMLArchiveUtility.firstChild(of: numPr, localName: "numId"),
               let numId = OOXMLArchiveUtility.attributeValue(of: numIdEl, localName: "val").flatMap(Int.init) {
                props.numId = numId
            }
            if let ilvlEl = OOXMLArchiveUtility.firstChild(of: numPr, localName: "ilvl"),
               let ilvl = OOXMLArchiveUtility.attributeValue(of: ilvlEl, localName: "val").flatMap(Int.init) {
                props.ilvl = ilvl
            }
        }

        if let shdEl = OOXMLArchiveUtility.firstChild(of: pPr, localName: "shd") {
            props.shadingHex = parseShadingColor(shdEl, theme: theme)
        }

        if let pBdrEl = OOXMLArchiveUtility.firstChild(of: pPr, localName: "pBdr") {
            props.borders = parseBorderSet(pBdrEl, theme: theme)
        }

        if let tabsEl = OOXMLArchiveUtility.firstChild(of: pPr, localName: "tabs") {
            for tabEl in OOXMLArchiveUtility.childElements(of: tabsEl, localName: "tab") {
                guard let posPt = twipsToPoints(OOXMLArchiveUtility.attributeValue(of: tabEl, localName: "pos")) else { continue }
                let val = OOXMLArchiveUtility.attributeValue(of: tabEl, localName: "val")?.lowercased() ?? "left"
                let leader = OOXMLArchiveUtility.attributeValue(of: tabEl, localName: "leader")?.lowercased()
                if val == "clear" {
                    props.tabStops.append(TabStopSpec(alignment: .left, positionPt: posPt, isClear: true, leader: nil))
                } else {
                    let align: NSTextAlignment
                    let effectiveLeader: String?
                    switch val {
                    case "right", "end":
                        align = .right
                        effectiveLeader = leader
                    case "center":
                        align = .center
                        effectiveLeader = leader
                    case "decimal":
                        align = .right
                        effectiveLeader = "decimal"
                    default:
                        align = .left
                        effectiveLeader = leader
                    }
                    props.tabStops.append(TabStopSpec(alignment: align, positionPt: posPt, isClear: false, leader: effectiveLeader))
                }
            }
        }

        if let pbEl = OOXMLArchiveUtility.firstChild(of: pPr, localName: "pageBreakBefore") {
            props.pageBreakBefore = parseOOXMLBoolToggle(pbEl)
        }

        return props
    }

    private static func parseBorderSet(_ el: XMLElement, theme: ThemePalette) -> BorderSet {
        var set = BorderSet()
        if let b = OOXMLArchiveUtility.firstChild(of: el, localName: "top") { set.top = parseBorderSpec(b, theme: theme) }
        if let b = OOXMLArchiveUtility.firstChild(of: el, localName: "bottom") { set.bottom = parseBorderSpec(b, theme: theme) }
        if let b = OOXMLArchiveUtility.firstChild(of: el, localName: "left") ?? OOXMLArchiveUtility.firstChild(of: el, localName: "start") {
            set.left = parseBorderSpec(b, theme: theme)
        }
        if let b = OOXMLArchiveUtility.firstChild(of: el, localName: "right") ?? OOXMLArchiveUtility.firstChild(of: el, localName: "end") {
            set.right = parseBorderSpec(b, theme: theme)
        }
        if let b = OOXMLArchiveUtility.firstChild(of: el, localName: "insideH") { set.insideH = parseBorderSpec(b, theme: theme) }
        if let b = OOXMLArchiveUtility.firstChild(of: el, localName: "insideV") { set.insideV = parseBorderSpec(b, theme: theme) }
        return set
    }

    private static func parseBorderSpec(_ el: XMLElement, theme: ThemePalette) -> BorderSpec {
        let style = OOXMLArchiveUtility.attributeValue(of: el, localName: "val") ?? "none"
        let szEighths = OOXMLArchiveUtility.attributeValue(of: el, localName: "sz").flatMap(Double.init) ?? 4.0
        let widthPt = (style.lowercased() == "none" || style.lowercased() == "nil")
            ? 0
            : max(0.5, CGFloat(szEighths / 8.0))
        let colorHex = resolveColorElement(el, theme: theme) ?? "BFBFBF"
        return BorderSpec(style: style, widthPt: widthPt, colorHex: colorHex)
    }

    private static func parseCellMargins(_ el: XMLElement) -> CellMargins {
        var m = CellMargins()
        m.top = OOXMLArchiveUtility.firstChild(of: el, localName: "top")
            .flatMap { twipsToPoints(OOXMLArchiveUtility.attributeValue(of: $0, localName: "w")) }
        m.bottom = OOXMLArchiveUtility.firstChild(of: el, localName: "bottom")
            .flatMap { twipsToPoints(OOXMLArchiveUtility.attributeValue(of: $0, localName: "w")) }
        m.left = (OOXMLArchiveUtility.firstChild(of: el, localName: "left") ?? OOXMLArchiveUtility.firstChild(of: el, localName: "start"))
            .flatMap { twipsToPoints(OOXMLArchiveUtility.attributeValue(of: $0, localName: "w")) }
        m.right = (OOXMLArchiveUtility.firstChild(of: el, localName: "right") ?? OOXMLArchiveUtility.firstChild(of: el, localName: "end"))
            .flatMap { twipsToPoints(OOXMLArchiveUtility.attributeValue(of: $0, localName: "w")) }
        return m
    }

    // MARK: - Construcción de Párrafos (<w:p>)

    private static func buildParagraph(
        _ pEl: XMLElement,
        ctx: inout ParseContext,
        maxContentWidthPt: CGFloat,
        inheritedTableRunProps: RunProps?,
        inheritedTableParaProps: ParagraphProps?,
        enclosingBgHex: String?,
        tableBlock: NSTextTableBlock?,
        appendTrailingNewline: Bool
    ) -> NSAttributedString {
        let directPPrEl = OOXMLArchiveUtility.firstChild(of: pEl, localName: "pPr")
        let directPPr = directPPrEl.map { parseParagraphProps($0, theme: ctx.theme) } ?? ParagraphProps()

        var (paraProps, baseRunProps) = ctx.styles.resolveParagraph(styleId: directPPr.styleId)
        if let inheritedTableParaProps {
            paraProps.merge(from: inheritedTableParaProps)
        }
        if let inheritedTableRunProps {
            baseRunProps.merge(from: inheritedTableRunProps)
        }
        paraProps.merge(from: directPPr)

        if let pPrEl = directPPrEl,
           let pMarkRPr = OOXMLArchiveUtility.firstChild(of: pPrEl, localName: "rPr") {
            baseRunProps.merge(from: parseRunProps(pMarkRPr, theme: ctx.theme))
        }

        let effectiveBgHex = paraProps.shadingHex ?? enclosingBgHex

        // Resuelve numeración/viñetas desde numbering.xml si corresponde
        var listPrefix: (label: String, leftPt: CGFloat?, hangingPt: CGFloat?, rPr: RunProps)? = nil
        if let numId = paraProps.numId, numId > 0 {
            let ilvl = paraProps.ilvl ?? 0
            listPrefix = ctx.numbering.nextLabelAndIndent(numId: numId, ilvl: ilvl)
        }

        // Construye NSParagraphStyle fiel a OOXML
        let nsPara = NSMutableParagraphStyle()
        nsPara.alignment = paraProps.alignment ?? .left
        nsPara.paragraphSpacingBefore = paraProps.spaceBeforePt ?? 0
        nsPara.paragraphSpacing = paraProps.spaceAfterPt ?? (tableBlock != nil ? 2 : 6)

        if let mult = paraProps.lineSpacingMultiple {
            nsPara.lineHeightMultiple = mult
        } else if let exact = paraProps.exactLineHeightPt {
            nsPara.minimumLineHeight = exact
            nsPara.maximumLineHeight = exact
        } else if let atLeast = paraProps.atLeastLineHeightPt {
            nsPara.minimumLineHeight = atLeast
        } else {
            nsPara.lineHeightMultiple = 1.08
        }

        let leftIndent = paraProps.leftIndentPt ?? listPrefix?.leftPt ?? 0
        let hanging = paraProps.hangingIndentPt ?? listPrefix?.hangingPt
        let firstLine = paraProps.firstLineIndentPt
        nsPara.headIndent = max(0, leftIndent)
        if let hanging {
            nsPara.firstLineHeadIndent = max(0, leftIndent - hanging)
        } else if let firstLine {
            nsPara.firstLineHeadIndent = max(0, leftIndent + firstLine)
        } else {
            nsPara.firstLineHeadIndent = max(0, leftIndent)
        }
        if let rightIndent = paraProps.rightIndentPt, rightIndent > 0 {
            nsPara.tailIndent = -rightIndent
        }

        // Tab stops (incluyendo TOC con alineación derecha)
        var textTabs: [NSTextTab] = []
        if let listPrefix, let listLeft = listPrefix.leftPt, listLeft > 0 {
            textTabs.append(NSTextTab(textAlignment: .left, location: listLeft))
        }
        for tab in paraProps.tabStops where !tab.isClear {
            let clampedPos = min(max(0, tab.positionPt), maxContentWidthPt)
            if tab.leader == "decimal" {
                textTabs.append(
                    NSTextTab(
                        textAlignment: .right,
                        location: clampedPos,
                        options: [.columnTerminators: NSTextTab.columnTerminators(for: Locale.current)]
                    )
                )
            } else {
                textTabs.append(NSTextTab(textAlignment: tab.alignment, location: clampedPos))
            }
        }
        if !textTabs.isEmpty {
            nsPara.tabStops = textTabs.sorted { $0.location < $1.location }
        }

        // Bloques de tabla o bordes/sombreado de párrafo nativos (NSTextBlock)
        if let tableBlock {
            nsPara.textBlocks = [tableBlock]
        } else if hasVisibleParagraphBoxOrShading(paraProps) {
            let pBlock = NSTextBlock()
            pBlock.setContentWidth(100, type: .percentageValueType)
            if let fillHex = paraProps.shadingHex, let fillColor = OfficeColorCodec.nsColor(fromHex: fillHex) {
                pBlock.backgroundColor = fillColor
                pBlock.setWidth(8, type: .absoluteValueType, for: .padding, edge: .minX)
                pBlock.setWidth(8, type: .absoluteValueType, for: .padding, edge: .maxX)
                pBlock.setWidth(5, type: .absoluteValueType, for: .padding, edge: .minY)
                pBlock.setWidth(5, type: .absoluteValueType, for: .padding, edge: .maxY)
            }
            applyBorderSpec(paraProps.borders.top, to: pBlock, edge: .minY)
            applyBorderSpec(paraProps.borders.bottom, to: pBlock, edge: .maxY)
            applyBorderSpec(paraProps.borders.left, to: pBlock, edge: .minX)
            applyBorderSpec(paraProps.borders.right, to: pBlock, edge: .maxX)
            if paraProps.borders.bottom?.isVisible == true && paraProps.shadingHex == nil {
                pBlock.setWidth(3, type: .absoluteValueType, for: .padding, edge: .maxY)
            }
            if paraProps.borders.left?.isVisible == true && paraProps.shadingHex == nil {
                pBlock.setWidth(8, type: .absoluteValueType, for: .padding, edge: .minX)
            }
            nsPara.textBlocks = [pBlock]
        }

        let result = NSMutableAttributedString()

        if paraProps.pageBreakBefore && tableBlock == nil {
            result.append(NSAttributedString(string: "\u{0C}\n", attributes: [.paragraphStyle: nsPara]))
        }

        // Prefijo de lista (viñeta o número)
        if let listPrefix, !listPrefix.label.isEmpty {
            var markerRun = baseRunProps
            markerRun.merge(from: listPrefix.rPr)
            // Evita que fuentes Symbol/Wingdings de Word corrompan nuestro glifo Unicode ya normalizado
            if let fam = markerRun.fontFamily?.lowercased(),
               fam.contains("symbol") || fam.contains("wingding") || fam.contains("webding") {
                markerRun.fontFamily = baseRunProps.fontFamily ?? ctx.theme.fonts.minorLatin
            }
            var attrs = buildNSAttributes(from: markerRun, theme: ctx.theme, enclosingBgHex: effectiveBgHex, linkURL: nil)
            attrs[.paragraphStyle] = nsPara
            if let fillHex = paraProps.shadingHex { attrs[.docxParagraphFillHex] = fillHex }
            if let bHex = paraProps.borders.bottom?.colorHex, paraProps.borders.bottom?.isVisible == true {
                attrs[.docxParagraphBorderBottomHex] = bHex
            }
            result.append(NSAttributedString(string: listPrefix.label, attributes: attrs))
        }

        // Recorre runs, hipervínculos y campos anidados dentro del párrafo (ej. HYPERLINK + PAGEREF en TOCs)
        struct FieldFrame {
            var inInstruction: Bool
            var instrBuffer: String
            var linkURL: URL?
        }
        var fieldStack: [FieldFrame] = []

        func processParagraphChildren(of container: XMLElement, explicitLinkURL: URL?) {
            for node in container.children ?? [] {
                guard let child = node as? XMLElement else { continue }
                let local = child.localName ?? child.name ?? ""

                switch local {
                case "r":
                    // Detecta delimitadores de campo (<w:fldChar>) usando pila para campos anidados
                    if let fldChar = OOXMLArchiveUtility.firstChild(of: child, localName: "fldChar"),
                       let fldType = OOXMLArchiveUtility.attributeValue(of: fldChar, localName: "fldCharType") {
                        switch fldType {
                        case "begin":
                            fieldStack.append(FieldFrame(inInstruction: true, instrBuffer: "", linkURL: nil))
                        case "separate":
                            if !fieldStack.isEmpty {
                                let topIdx = fieldStack.count - 1
                                fieldStack[topIdx].inInstruction = false
                                fieldStack[topIdx].linkURL = extractHyperlinkFromFieldInstruction(fieldStack[topIdx].instrBuffer)
                            }
                        case "end":
                            if !fieldStack.isEmpty {
                                fieldStack.removeLast()
                            }
                        default:
                            break
                        }
                        continue
                    }

                    if fieldStack.contains(where: \.inInstruction) {
                        if !fieldStack.isEmpty {
                            let topIdx = fieldStack.count - 1
                            for instrEl in OOXMLArchiveUtility.childElements(of: child, localName: "instrText") {
                                fieldStack[topIdx].instrBuffer.append(instrEl.stringValue ?? "")
                            }
                        }
                        continue
                    }

                    let activeFieldLinkURL = fieldStack.reversed().compactMap(\.linkURL).first
                    let effectiveLink = explicitLinkURL ?? activeFieldLinkURL
                    let runAttr = buildRun(
                        child,
                        baseRunProps: baseRunProps,
                        paraStyle: nsPara,
                        paraFillHex: paraProps.shadingHex,
                        paraBorderBottomHex: (paraProps.borders.bottom?.isVisible == true) ? paraProps.borders.bottom?.colorHex : nil,
                        enclosingBgHex: effectiveBgHex,
                        linkURL: effectiveLink,
                        maxContentWidthPt: maxContentWidthPt,
                        ctx: ctx
                    )
                    result.append(runAttr)

                case "hyperlink":
                    var linkURL: URL? = explicitLinkURL
                    if let rid = OOXMLArchiveUtility.relationshipID(of: child),
                       let rel = ctx.rels[rid],
                       let parsedURL = URL(string: rel.target) {
                        linkURL = parsedURL
                    }
                    processParagraphChildren(of: child, explicitLinkURL: linkURL)

                case "fldSimple":
                    var linkURL = explicitLinkURL
                    if let instr = OOXMLArchiveUtility.attributeValue(of: child, localName: "instr") {
                        linkURL = extractHyperlinkFromFieldInstruction(instr) ?? linkURL
                    }
                    processParagraphChildren(of: child, explicitLinkURL: linkURL)

                case "ins", "smartTag", "sdt", "sdtContent":
                    processParagraphChildren(of: child, explicitLinkURL: explicitLinkURL)

                default:
                    break
                }
            }
        }

        processParagraphChildren(of: pEl, explicitLinkURL: nil)

        // Añade salto de párrafo conservando atributos de párrafo/estilo
        if appendTrailingNewline {
            var nlAttrs = buildNSAttributes(from: baseRunProps, theme: ctx.theme, enclosingBgHex: effectiveBgHex, linkURL: nil)
            nlAttrs[.paragraphStyle] = nsPara
            if let fillHex = paraProps.shadingHex { nlAttrs[.docxParagraphFillHex] = fillHex }
            if let bHex = paraProps.borders.bottom?.colorHex, paraProps.borders.bottom?.isVisible == true {
                nlAttrs[.docxParagraphBorderBottomHex] = bHex
            }
            // No aplicar backgroundColor en el carácter \n si ya usamos NSTextBlock o celda
            if tableBlock != nil || hasVisibleParagraphBoxOrShading(paraProps) {
                nlAttrs.removeValue(forKey: .backgroundColor)
            }
            result.append(NSAttributedString(string: "\n", attributes: nlAttrs))
        }

        return result
    }

    private static func hasVisibleParagraphBoxOrShading(_ p: ParagraphProps) -> Bool {
        if p.shadingHex != nil { return true }
        return (p.borders.top?.isVisible == true)
            || (p.borders.bottom?.isVisible == true)
            || (p.borders.left?.isVisible == true)
            || (p.borders.right?.isVisible == true)
    }

    private static func extractHyperlinkFromFieldInstruction(_ instr: String) -> URL? {
        let trimmed = instr.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.uppercased().contains("HYPERLINK") else { return nil }
        let parts = trimmed.split(separator: "\"", omittingEmptySubsequences: false)
        if parts.count >= 2 {
            let candidate = String(parts[1]).trimmingCharacters(in: .whitespacesAndNewlines)
            if let url = URL(string: candidate), url.scheme != nil {
                return url
            }
        }
        return nil
    }

    // MARK: - Construcción de Runs (<w:r>) e Imágenes Embebidas

    private static func buildRun(
        _ rEl: XMLElement,
        baseRunProps: RunProps,
        paraStyle: NSParagraphStyle,
        paraFillHex: String?,
        paraBorderBottomHex: String?,
        enclosingBgHex: String?,
        linkURL: URL?,
        maxContentWidthPt: CGFloat,
        ctx: ParseContext
    ) -> NSAttributedString {
        let directRPr = OOXMLArchiveUtility.firstChild(of: rEl, localName: "rPr")
            .map { parseRunProps($0, theme: ctx.theme) } ?? RunProps()

        var merged = baseRunProps
        if let charStyleId = directRPr.charStyleId {
            merged.merge(from: ctx.styles.resolveCharacter(styleId: charStyleId))
        }
        merged.merge(from: directRPr)

        var attrs = buildNSAttributes(from: merged, theme: ctx.theme, enclosingBgHex: enclosingBgHex, linkURL: linkURL)
        attrs[.paragraphStyle] = paraStyle
        if let paraFillHex { attrs[.docxParagraphFillHex] = paraFillHex }
        if let paraBorderBottomHex { attrs[.docxParagraphBorderBottomHex] = paraBorderBottomHex }

        let allCaps = merged.allCaps ?? false
        let out = NSMutableAttributedString()

        for node in rEl.children ?? [] {
            guard let child = node as? XMLElement else { continue }
            let local = child.localName ?? child.name ?? ""

            switch local {
            case "t":
                let raw = child.stringValue ?? ""
                let text = allCaps ? raw.localizedUppercase : raw
                if !text.isEmpty {
                    out.append(NSAttributedString(string: text, attributes: attrs))
                }
            case "tab":
                out.append(NSAttributedString(string: "\t", attributes: attrs))
            case "br":
                let brType = OOXMLArchiveUtility.attributeValue(of: child, localName: "type")?.lowercased()
                if brType == "page" {
                    out.append(NSAttributedString(string: "\u{0C}", attributes: attrs))
                } else {
                    out.append(NSAttributedString(string: "\u{2028}", attributes: attrs))
                }
            case "cr":
                out.append(NSAttributedString(string: "\u{2028}", attributes: attrs))
            case "noBreakHyphen":
                out.append(NSAttributedString(string: "\u{2011}", attributes: attrs))
            case "drawing":
                if let imgAttr = buildDrawingAttachment(child, maxContentWidthPt: maxContentWidthPt, attrs: attrs, ctx: ctx) {
                    out.append(imgAttr)
                }
            case "pict":
                if let imgAttr = buildVMLImageAttachment(child, maxContentWidthPt: maxContentWidthPt, attrs: attrs, ctx: ctx) {
                    out.append(imgAttr)
                }
            default:
                break
            }
        }

        return out
    }

    private static func buildDrawingAttachment(
        _ drawingEl: XMLElement,
        maxContentWidthPt: CGFloat,
        attrs: [NSAttributedString.Key: Any],
        ctx: ParseContext
    ) -> NSAttributedString? {
        guard let blipEl = findFirstDescendant(of: drawingEl, localName: "blip") else { return nil }
        var rid: String? = nil
        for attr in blipEl.attributes ?? [] {
            let name = attr.name ?? ""
            let local = attr.localName ?? name
            if name == "r:embed" || local == "embed" || name == "r:link" || local == "link" {
                rid = attr.stringValue
                break
            }
        }
        guard let rid, let rel = ctx.rels[rid], !rel.isExternal else { return nil }

        let wordDir = ctx.rootDir.appendingPathComponent("word", isDirectory: true)
        let imgURL = resolveWordPartURL(target: rel.target, wordDir: wordDir)
        guard let imgData = try? Data(contentsOf: imgURL),
              let image = NSImage(data: imgData) else {
            return nil
        }

        var widthPt = image.size.width
        var heightPt = image.size.height

        if let extentEl = findFirstDescendant(of: drawingEl, localName: "extent") {
            if let cxStr = OOXMLArchiveUtility.attributeValue(of: extentEl, localName: "cx"),
               let cx = Double(cxStr), cx > 0 {
                widthPt = CGFloat(cx / 12700.0)
            }
            if let cyStr = OOXMLArchiveUtility.attributeValue(of: extentEl, localName: "cy"),
               let cy = Double(cyStr), cy > 0 {
                heightPt = CGFloat(cy / 12700.0)
            }
        }

        return makeImageAttachmentAttributedString(
            image: image,
            widthPt: widthPt,
            heightPt: heightPt,
            maxWidthPt: maxContentWidthPt,
            attrs: attrs
        )
    }

    private static func buildVMLImageAttachment(
        _ pictEl: XMLElement,
        maxContentWidthPt: CGFloat,
        attrs: [NSAttributedString.Key: Any],
        ctx: ParseContext
    ) -> NSAttributedString? {
        guard let imageDataEl = findFirstDescendant(of: pictEl, localName: "imagedata") else { return nil }
        let rid = OOXMLArchiveUtility.relationshipID(of: imageDataEl)
            ?? OOXMLArchiveUtility.attributeValue(of: imageDataEl, localName: "relid")
        guard let rid, let rel = ctx.rels[rid], !rel.isExternal else { return nil }

        let wordDir = ctx.rootDir.appendingPathComponent("word", isDirectory: true)
        let imgURL = resolveWordPartURL(target: rel.target, wordDir: wordDir)
        guard let imgData = try? Data(contentsOf: imgURL),
              let image = NSImage(data: imgData) else {
            return nil
        }

        var widthPt = image.size.width
        var heightPt = image.size.height
        if let shapeEl = findFirstDescendant(of: pictEl, localName: "shape"),
           let styleStr = OOXMLArchiveUtility.attributeValue(of: shapeEl, localName: "style") {
            if let parsedW = parseCSSDimensionPoints(styleStr, property: "width") { widthPt = parsedW }
            if let parsedH = parseCSSDimensionPoints(styleStr, property: "height") { heightPt = parsedH }
        }

        return makeImageAttachmentAttributedString(
            image: image,
            widthPt: widthPt,
            heightPt: heightPt,
            maxWidthPt: maxContentWidthPt,
            attrs: attrs
        )
    }

    private static func makeImageAttachmentAttributedString(
        image: NSImage,
        widthPt: CGFloat,
        heightPt: CGFloat,
        maxWidthPt: CGFloat,
        attrs: [NSAttributedString.Key: Any]
    ) -> NSAttributedString {
        var finalW = max(16, widthPt)
        var finalH = max(16, heightPt)
        let limitW = max(120, maxWidthPt - 4)
        if finalW > limitW {
            let scale = limitW / finalW
            finalW = limitW
            finalH = max(16, finalH * scale)
        }

        let attachment = NSTextAttachment()
        attachment.image = image
        attachment.bounds = CGRect(x: 0, y: 0, width: finalW, height: finalH)

        let attrStr = NSMutableAttributedString(attachment: attachment)
        var cleanAttrs = attrs
        cleanAttrs.removeValue(forKey: .backgroundColor)
        cleanAttrs.removeValue(forKey: .underlineStyle)
        cleanAttrs.removeValue(forKey: .strikethroughStyle)
        attrStr.addAttributes(cleanAttrs, range: NSRange(location: 0, length: attrStr.length))
        return attrStr
    }

    // MARK: - Construcción de Tablas (<w:tbl> -> NSTextTable + NSTextTableBlock)

    private struct ParsedTableCell {
        let tcEl: XMLElement
        let row: Int
        let col: Int
        var colSpan: Int
        var rowSpan: Int
        var isVerticallyMergedContinuation: Bool
        var fillHex: String?
        var borders: BorderSet
        var margins: CellMargins
        var vAlign: NSTextBlock.VerticalAlignment
    }

    private static func buildTable(
        _ tblEl: XMLElement,
        ctx: inout ParseContext,
        maxContentWidthPt: CGFloat
    ) -> NSAttributedString {
        let tblPr = OOXMLArchiveUtility.firstChild(of: tblEl, localName: "tblPr")
        let tblStyleId = tblPr
            .flatMap { OOXMLArchiveUtility.firstChild(of: $0, localName: "tblStyle") }
            .flatMap { OOXMLArchiveUtility.attributeValue(of: $0, localName: "val") }

        let resolvedStyle = ctx.styles.resolveTableStyle(styleId: tblStyleId)
        var tableBorders = resolvedStyle.borders
        var tableMargins = resolvedStyle.margins
        var tableFillHex = resolvedStyle.fillHex

        var firstRowEnabled = true
        var hBandingEnabled = true
        if let tblPr {
            if let bEl = OOXMLArchiveUtility.firstChild(of: tblPr, localName: "tblBorders") {
                tableBorders.merge(from: parseBorderSet(bEl, theme: ctx.theme))
            }
            if let mEl = OOXMLArchiveUtility.firstChild(of: tblPr, localName: "tblCellMar") {
                tableMargins.merge(from: parseCellMargins(mEl))
            }
            if let shdEl = OOXMLArchiveUtility.firstChild(of: tblPr, localName: "shd"),
               let fill = parseShadingColor(shdEl, theme: ctx.theme) {
                tableFillHex = fill
            }
            if let lookEl = OOXMLArchiveUtility.firstChild(of: tblPr, localName: "tblLook") {
                if let fr = OOXMLArchiveUtility.attributeValue(of: lookEl, localName: "firstRow") {
                    firstRowEnabled = (fr == "1" || fr.lowercased() == "true")
                }
                if let noHB = OOXMLArchiveUtility.attributeValue(of: lookEl, localName: "noHBand") {
                    hBandingEnabled = !(noHB == "1" || noHB.lowercased() == "true")
                }
            }
        }

        // Extrae anchos de columna desde <w:tblGrid>
        var gridColWidthsPt: [CGFloat] = []
        if let tblGrid = OOXMLArchiveUtility.firstChild(of: tblEl, localName: "tblGrid") {
            for colEl in OOXMLArchiveUtility.childElements(of: tblGrid, localName: "gridCol") {
                let wPt = twipsToPoints(OOXMLArchiveUtility.attributeValue(of: colEl, localName: "w")) ?? 80
                gridColWidthsPt.append(max(24, wPt))
            }
        }

        let trElements = OOXMLArchiveUtility.childElements(of: tblEl, localName: "tr")
        guard !trElements.isEmpty else { return NSAttributedString() }

        // Paso 1: Construir matriz lógica para resolver gridSpan y vMerge con precisión
        var rowsCells: [[ParsedTableCell]] = []
        var maxCols = gridColWidthsPt.count
        var vMergeAnchorByCol: [Int: (row: Int, cellIndex: Int)] = [:]

        for (rIdx, trEl) in trElements.enumerated() {
            let tcElements = OOXMLArchiveUtility.childElements(of: trEl, localName: "tc")
            var colCursor = 0
            var rowList: [ParsedTableCell] = []

            for tcEl in tcElements {
                let tcPr = OOXMLArchiveUtility.firstChild(of: tcEl, localName: "tcPr")
                let span = tcPr
                    .flatMap { OOXMLArchiveUtility.firstChild(of: $0, localName: "gridSpan") }
                    .flatMap { OOXMLArchiveUtility.attributeValue(of: $0, localName: "val") }
                    .flatMap(Int.init) ?? 1
                let colSpan = max(1, span)

                var isVMergeContinuation = false
                var isVMergeRestart = false
                if let tcPr, let vMergeEl = OOXMLArchiveUtility.firstChild(of: tcPr, localName: "vMerge") {
                    let val = OOXMLArchiveUtility.attributeValue(of: vMergeEl, localName: "val")?.lowercased() ?? "continue"
                    if val == "restart" {
                        isVMergeRestart = true
                    } else {
                        isVMergeContinuation = true
                    }
                }

                let cellFill = tcPr
                    .flatMap { OOXMLArchiveUtility.firstChild(of: $0, localName: "shd") }
                    .flatMap { parseShadingColor($0, theme: ctx.theme) }

                let cellBorders = tcPr
                    .flatMap { OOXMLArchiveUtility.firstChild(of: $0, localName: "tcBorders") }
                    .map { parseBorderSet($0, theme: ctx.theme) } ?? BorderSet()

                let cellMargins = tcPr
                    .flatMap { OOXMLArchiveUtility.firstChild(of: $0, localName: "tcMar") }
                    .map { parseCellMargins($0) } ?? CellMargins()

                let vAlignStr = tcPr
                    .flatMap { OOXMLArchiveUtility.firstChild(of: $0, localName: "vAlign") }
                    .flatMap { OOXMLArchiveUtility.attributeValue(of: $0, localName: "val") }?.lowercased()
                let vAlign: NSTextBlock.VerticalAlignment
                switch vAlignStr {
                case "center": vAlign = .middleAlignment
                case "bottom": vAlign = .bottomAlignment
                default: vAlign = .topAlignment
                }

                if isVMergeContinuation, let anchor = vMergeAnchorByCol[colCursor] {
                    rowsCells[anchor.row][anchor.cellIndex].rowSpan += 1
                    rowList.append(
                        ParsedTableCell(
                            tcEl: tcEl,
                            row: rIdx,
                            col: colCursor,
                            colSpan: colSpan,
                            rowSpan: 1,
                            isVerticallyMergedContinuation: true,
                            fillHex: cellFill,
                            borders: cellBorders,
                            margins: cellMargins,
                            vAlign: vAlign
                        )
                    )
                } else {
                    let idxInRow = rowList.count
                    rowList.append(
                        ParsedTableCell(
                            tcEl: tcEl,
                            row: rIdx,
                            col: colCursor,
                            colSpan: colSpan,
                            rowSpan: 1,
                            isVerticallyMergedContinuation: false,
                            fillHex: cellFill,
                            borders: cellBorders,
                            margins: cellMargins,
                            vAlign: vAlign
                        )
                    )
                    if isVMergeRestart {
                        for c in colCursor..<(colCursor + colSpan) {
                            vMergeAnchorByCol[c] = (row: rIdx, cellIndex: idxInRow)
                        }
                    } else {
                        for c in colCursor..<(colCursor + colSpan) {
                            vMergeAnchorByCol.removeValue(forKey: c)
                        }
                    }
                }

                colCursor += colSpan
            }

            maxCols = max(maxCols, colCursor)
            rowsCells.append(rowList)
        }

        guard maxCols > 0 else { return NSAttributedString() }

        // Normaliza anchos de columna a porcentajes del ancho total de la tabla
        if gridColWidthsPt.count < maxCols {
            let fallbackW = maxContentWidthPt / CGFloat(maxCols)
            while gridColWidthsPt.count < maxCols {
                gridColWidthsPt.append(fallbackW)
            }
        }
        let totalGridWidth = max(1, gridColWidthsPt.prefix(maxCols).reduce(0, +))
        let tableTargetWidthPt = min(totalGridWidth, maxContentWidthPt)

        let textTable = NSTextTable()
        textTable.numberOfColumns = maxCols
        textTable.collapsesBorders = true
        textTable.hidesEmptyCells = false
        textTable.setContentWidth(100, type: .percentageValueType)

        let result = NSMutableAttributedString()
        let totalRows = rowsCells.count

        for rIdx in 0..<totalRows {
            let isFirstRow = (rIdx == 0) && firstRowEnabled
            let isBandedRow = hBandingEnabled && !isFirstRow && (rIdx % 2 == 1)

            for cell in rowsCells[rIdx] where !cell.isVerticallyMergedContinuation {
                let block = NSTextTableBlock(
                    table: textTable,
                    startingRow: cell.row,
                    rowSpan: cell.rowSpan,
                    startingColumn: cell.col,
                    columnSpan: cell.colSpan
                )

                // Ancho proporcional de la celda
                let endCol = min(maxCols, cell.col + cell.colSpan)
                let cellGridW = gridColWidthsPt[cell.col..<endCol].reduce(0, +)
                let pctWidth = max(5, min(100, (cellGridW / totalGridWidth) * 100.0))
                block.setContentWidth(pctWidth, type: .percentageValueType)
                block.verticalAlignment = cell.vAlign

                // Resuelve estilo condicional (firstRow, band1Horz) + estilo directo de celda
                var condRun = resolvedStyle.rPr
                var condPara = resolvedStyle.pPr
                var effectiveFill = tableFillHex
                var effectiveBorders = tableBorders

                if isBandedRow, let band = resolvedStyle.conditionals["band1Horz"] {
                    condRun.merge(from: band.rPr)
                    condPara.merge(from: band.pPr)
                    if let f = band.cellFillHex { effectiveFill = f }
                    effectiveBorders.merge(from: band.borders)
                }
                if isFirstRow, let first = resolvedStyle.conditionals["firstRow"] {
                    condRun.merge(from: first.rPr)
                    condPara.merge(from: first.pPr)
                    if let f = first.cellFillHex { effectiveFill = f }
                    effectiveBorders.merge(from: first.borders)
                }
                if let explicitFill = cell.fillHex {
                    effectiveFill = explicitFill
                }
                effectiveBorders.merge(from: cell.borders)

                if let effectiveFill, let nsFill = OfficeColorCodec.nsColor(fromHex: effectiveFill) {
                    block.backgroundColor = nsFill
                }

                // Bordes por arista (top/bottom/left/right o insideH/insideV)
                let topBorder = cell.borders.top ?? (cell.row == 0 ? effectiveBorders.top : effectiveBorders.insideH)
                let bottomBorder = cell.borders.bottom ?? ((cell.row + cell.rowSpan >= totalRows) ? effectiveBorders.bottom : effectiveBorders.insideH)
                let leftBorder = cell.borders.left ?? (cell.col == 0 ? effectiveBorders.left : effectiveBorders.insideV)
                let rightBorder = cell.borders.right ?? ((cell.col + cell.colSpan >= maxCols) ? effectiveBorders.right : effectiveBorders.insideV)

                applyBorderSpec(topBorder, to: block, edge: .minY)
                applyBorderSpec(bottomBorder, to: block, edge: .maxY)
                applyBorderSpec(leftBorder, to: block, edge: .minX)
                applyBorderSpec(rightBorder, to: block, edge: .maxX)

                // Márgenes internos (padding) de celda
                var mergedMargins = tableMargins
                mergedMargins.merge(from: cell.margins)
                block.setWidth(max(2, mergedMargins.left ?? 5.4), type: .absoluteValueType, for: .padding, edge: .minX)
                block.setWidth(max(2, mergedMargins.right ?? 5.4), type: .absoluteValueType, for: .padding, edge: .maxX)
                block.setWidth(max(2, mergedMargins.top ?? 3.5), type: .absoluteValueType, for: .padding, edge: .minY)
                block.setWidth(max(2, mergedMargins.bottom ?? 3.5), type: .absoluteValueType, for: .padding, edge: .maxY)

                let cellContentWidth = max(40, tableTargetWidthPt * (pctWidth / 100.0) - 12)
                let cellParagraphs = OOXMLArchiveUtility.childElements(of: cell.tcEl, localName: "p")

                if cellParagraphs.isEmpty {
                    let emptyPara = NSMutableParagraphStyle()
                    emptyPara.textBlocks = [block]
                    result.append(NSAttributedString(string: "\n", attributes: [
                        .font: resolveNSFont(family: ctx.theme.fonts.minorLatin, size: 10.5, bold: false, italic: false),
                        .foregroundColor: defaultInkColor(forBackgroundHex: effectiveFill),
                        .paragraphStyle: emptyPara
                    ]))
                } else {
                    for pEl in cellParagraphs {
                        let pAttr = buildParagraph(
                            pEl,
                            ctx: &ctx,
                            maxContentWidthPt: cellContentWidth,
                            inheritedTableRunProps: condRun,
                            inheritedTableParaProps: condPara,
                            enclosingBgHex: effectiveFill,
                            tableBlock: block,
                            appendTrailingNewline: true
                        )
                        result.append(pAttr)
                    }
                }
            }
        }

        // Espaciado visual sutil después de la tabla (etiquetado como sintético para no duplicar párrafos en round-trip)
        let spacerPara = NSMutableParagraphStyle()
        spacerPara.paragraphSpacing = 4
        result.append(NSAttributedString(string: "\n", attributes: [
            .font: NSFont.systemFont(ofSize: 4),
            .foregroundColor: NSColor.black,
            .paragraphStyle: spacerPara,
            .docxSyntheticTableSpacer: true
        ]))

        return result
    }

    private static func applyBorderSpec(_ spec: BorderSpec?, to block: NSTextBlock, edge: NSRectEdge) {
        guard let spec, spec.isVisible else {
            block.setWidth(0, type: .absoluteValueType, for: .border, edge: edge)
            return
        }
        block.setWidth(spec.widthPt, type: .absoluteValueType, for: .border, edge: edge)
        let color = spec.colorHex.flatMap { OfficeColorCodec.nsColor(fromHex: $0) } ?? NSColor(white: 0.75, alpha: 1.0)
        block.setBorderColor(color, for: edge)
    }

    // MARK: - Resolución de Atributos Cocoa (Fuentes, Colores y Contraste)

    private static func buildNSAttributes(
        from run: RunProps,
        theme: ThemePalette,
        enclosingBgHex: String?,
        linkURL: URL?
    ) -> [NSAttributedString.Key: Any] {
        let originalFamily = run.fontFamily ?? theme.fonts.minorLatin
        let sizePt = run.fontSizePt ?? 11.0
        let bold = run.isBold ?? false
        let italic = run.isItalic ?? false

        let font = resolveNSFont(family: originalFamily, size: sizePt, bold: bold, italic: italic)

        var attrs: [NSAttributedString.Key: Any] = [
            .font: font,
            .docxOriginalFontFamily: originalFamily
        ]

        // Color de texto: respeta color explícito/tema, enlaces y contraste automático en celdas oscuras
        let effectiveRunBg = run.highlightHex ?? run.shadingHex ?? enclosingBgHex
        if let explicitHex = run.colorHex, let nsColor = OfficeColorCodec.nsColor(fromHex: explicitHex) {
            attrs[.foregroundColor] = nsColor
        } else if linkURL != nil {
            let hlinkHex = theme.colors["hlink"] ?? "0563C1"
            attrs[.foregroundColor] = OfficeColorCodec.nsColor(fromHex: hlinkHex) ?? NSColor.systemBlue
        } else {
            attrs[.foregroundColor] = defaultInkColor(forBackgroundHex: effectiveRunBg)
        }

        if let isUnderline = run.isUnderline {
            attrs[.underlineStyle] = isUnderline ? NSUnderlineStyle.single.rawValue : 0
        } else if linkURL != nil {
            attrs[.underlineStyle] = NSUnderlineStyle.single.rawValue
        }

        if run.isStrikethrough == true {
            attrs[.strikethroughStyle] = NSUnderlineStyle.single.rawValue
        }

        if let va = run.vertAlign, va != 0 {
            attrs[.superscript] = va
        }

        if let kern = run.kernPt, abs(kern) > 0.01 {
            attrs[.kern] = kern
        }

        if let hlHex = run.highlightHex, let hlColor = OfficeColorCodec.nsColor(fromHex: hlHex) {
            attrs[.backgroundColor] = hlColor
        } else if let shdHex = run.shadingHex, let shdColor = OfficeColorCodec.nsColor(fromHex: shdHex) {
            attrs[.backgroundColor] = shdColor
        }

        if let linkURL {
            attrs[.link] = linkURL
        }

        return attrs
    }

    /// Determina tinta negra o blanca automáticamente cuando un run usa `w:color="auto"` sobre fondos oscuros/claros.
    public static func defaultInkColor(forBackgroundHex hex: String?) -> NSColor {
        guard let hex, let lum = perceivedLuminance(ofHex: hex) else {
            return NSColor.black
        }
        return lum < 0.44 ? NSColor.white : NSColor.black
    }

    public static func perceivedLuminance(ofHex rawHex: String) -> Double? {
        guard let clean = normalizeHex6(rawHex), let val = UInt32(clean, radix: 16) else { return nil }
        let r = Double((val >> 16) & 0xFF) / 255.0
        let g = Double((val >> 8) & 0xFF) / 255.0
        let b = Double(val & 0xFF) / 255.0
        return 0.2126 * r + 0.7152 * g + 0.0722 * b
    }

    public static func perceivedLuminance(of color: NSColor) -> Double? {
        guard let srgb = color.usingColorSpace(.sRGB) else { return nil }
        guard srgb.alphaComponent > 0.15 else { return nil }
        return 0.2126 * Double(srgb.redComponent)
            + 0.7152 * Double(srgb.greenComponent)
            + 0.0722 * Double(srgb.blueComponent)
    }

    private static func resolveThemeFontPlaceholder(_ name: String, theme: ThemePalette) -> String {
        let lower = name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if lower.hasPrefix("+mj") { return theme.fonts.majorLatin }
        if lower.hasPrefix("+mn") { return theme.fonts.minorLatin }
        return name.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Resuelve la fuente OOXML usando `PreviewFontResolver` (42 fuentes Office/Google + todas las instaladas en macOS con equivalentes métricos).
    public static func resolveNSFont(family: String, size: CGFloat, bold: Bool, italic: Bool) -> NSFont {
        let clampedSize = max(6, min(144, size))
        let trimmed = family.trimmingCharacters(in: .whitespacesAndNewlines)
        let isLightVariant = trimmed.lowercased().contains("light")
        let weight: NSFont.Weight = bold ? .bold : (isLightVariant ? .light : .regular)
        return PreviewFontResolver.resolveNSFont(
            familyName: trimmed.isEmpty ? "Helvetica Neue" : trimmed,
            size: clampedSize,
            weight: weight,
            italic: italic
        )
    }

    // MARK: - Helpers de Color OOXML (Hex, Theme, Tint/Shade HSL, Highlight, Shading)

    private static func resolveColorElement(_ el: XMLElement, theme: ThemePalette) -> String? {
        if let themeColor = OOXMLArchiveUtility.attributeValue(of: el, localName: "themeColor"),
           var baseHex = theme.resolveThemeColor(themeColor) {
            if let tint = OOXMLArchiveUtility.attributeValue(of: el, localName: "themeTint") {
                baseHex = applyThemeTint(baseHex, tintHex: tint)
            }
            if let shade = OOXMLArchiveUtility.attributeValue(of: el, localName: "themeShade") {
                baseHex = applyThemeShade(baseHex, shadeHex: shade)
            }
            return baseHex
        }

        if let val = OOXMLArchiveUtility.attributeValue(of: el, localName: "val") ?? OOXMLArchiveUtility.attributeValue(of: el, localName: "color"),
           val.lowercased() != "auto",
           let clean = normalizeHex6(val) {
            return clean
        }

        return nil
    }

    private static func parseShadingColor(_ shdEl: XMLElement, theme: ThemePalette) -> String? {
        let shdVal = OOXMLArchiveUtility.attributeValue(of: shdEl, localName: "val")?.lowercased() ?? "clear"
        if shdVal == "nil" { return nil }

        if let themeFill = OOXMLArchiveUtility.attributeValue(of: shdEl, localName: "themeFill"),
           var baseHex = theme.resolveThemeColor(themeFill) {
            if let tint = OOXMLArchiveUtility.attributeValue(of: shdEl, localName: "themeFillTint") {
                baseHex = applyThemeTint(baseHex, tintHex: tint)
            }
            if let shade = OOXMLArchiveUtility.attributeValue(of: shdEl, localName: "themeFillShade") {
                baseHex = applyThemeShade(baseHex, shadeHex: shade)
            }
            return baseHex
        }

        if let fill = OOXMLArchiveUtility.attributeValue(of: shdEl, localName: "fill"),
           fill.lowercased() != "auto",
           let clean = normalizeHex6(fill) {
            return clean
        }

        return nil
    }

    /// Aplica `w:themeTint` (00..FF) en espacio HSL según ECMA-376: `L' = L * factor + (1 - factor)`.
    public static func applyThemeTint(_ hex: String, tintHex: String) -> String {
        guard let clean = normalizeHex6(hex),
              let rgbVal = UInt32(clean, radix: 16),
              let tintByte = UInt32(tintHex.trimmingCharacters(in: .whitespacesAndNewlines), radix: 16) else {
            return hex
        }
        let factor = Double(min(255, tintByte)) / 255.0
        let r = Double((rgbVal >> 16) & 0xFF) / 255.0
        let g = Double((rgbVal >> 8) & 0xFF) / 255.0
        let b = Double(rgbVal & 0xFF) / 255.0
        let (h, s, l) = rgbToHSL(r: r, g: g, b: b)
        let newL = min(1.0, max(0.0, l * factor + (1.0 - factor)))
        let (nr, ng, nb) = hslToRGB(h: h, s: s, l: newL)
        return String(
            format: "%02X%02X%02X",
            Int(round(nr * 255)),
            Int(round(ng * 255)),
            Int(round(nb * 255))
        )
    }

    /// Aplica `w:themeShade` (00..FF) en espacio HSL según ECMA-376: `L' = L * factor`.
    public static func applyThemeShade(_ hex: String, shadeHex: String) -> String {
        guard let clean = normalizeHex6(hex),
              let rgbVal = UInt32(clean, radix: 16),
              let shadeByte = UInt32(shadeHex.trimmingCharacters(in: .whitespacesAndNewlines), radix: 16) else {
            return hex
        }
        let factor = Double(min(255, shadeByte)) / 255.0
        let r = Double((rgbVal >> 16) & 0xFF) / 255.0
        let g = Double((rgbVal >> 8) & 0xFF) / 255.0
        let b = Double(rgbVal & 0xFF) / 255.0
        let (h, s, l) = rgbToHSL(r: r, g: g, b: b)
        let newL = min(1.0, max(0.0, l * factor))
        let (nr, ng, nb) = hslToRGB(h: h, s: s, l: newL)
        return String(
            format: "%02X%02X%02X",
            Int(round(nr * 255)),
            Int(round(ng * 255)),
            Int(round(nb * 255))
        )
    }

    private static func rgbToHSL(r: Double, g: Double, b: Double) -> (Double, Double, Double) {
        let maxC = max(r, max(g, b))
        let minC = min(r, min(g, b))
        let delta = maxC - minC
        let l = (maxC + minC) / 2.0
        guard delta > 1e-6 else { return (0, 0, l) }
        let s = l > 0.5 ? delta / (2.0 - maxC - minC) : delta / (maxC + minC)
        var h: Double
        if maxC == r {
            h = (g - b) / delta + (g < b ? 6.0 : 0.0)
        } else if maxC == g {
            h = (b - r) / delta + 2.0
        } else {
            h = (r - g) / delta + 4.0
        }
        h /= 6.0
        return (h, s, l)
    }

    private static func hslToRGB(h: Double, s: Double, l: Double) -> (Double, Double, Double) {
        guard s > 1e-6 else { return (l, l, l) }
        let q = l < 0.5 ? l * (1.0 + s) : l + s - l * s
        let p = 2.0 * l - q
        func hue2rgb(_ tRaw: Double) -> Double {
            var t = tRaw
            if t < 0 { t += 1 }
            if t > 1 { t -= 1 }
            if t < 1.0 / 6.0 { return p + (q - p) * 6.0 * t }
            if t < 1.0 / 2.0 { return q }
            if t < 2.0 / 3.0 { return p + (q - p) * (2.0 / 3.0 - t) * 6.0 }
            return p
        }
        return (hue2rgb(h + 1.0 / 3.0), hue2rgb(h), hue2rgb(h - 1.0 / 3.0))
    }

    private static func namedHighlightHex(_ name: String) -> String? {
        switch name {
        case "yellow": return "FFF04D"
        case "green": return "6EE787"
        case "cyan": return "67E8F9"
        case "magenta": return "F472B6"
        case "blue": return "60A5FA"
        case "red": return "FCA5A5"
        case "darkblue": return "1E3A8A"
        case "darkcyan": return "0E7490"
        case "darkgreen": return "166534"
        case "darkmagenta": return "86198F"
        case "darkred": return "991B1B"
        case "darkyellow": return "A16207"
        case "darkgray": return "6B7280"
        case "lightgray": return "E5E7EB"
        case "black": return "000000"
        case "white": return "FFFFFF"
        default: return nil
        }
    }

    private static func normalizeHex6(_ raw: String) -> String? {
        var clean = raw.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        if clean.hasPrefix("#") { clean.removeFirst() }
        if clean.count == 8 { clean = String(clean.suffix(6)) }
        guard clean.count == 6, UInt32(clean, radix: 16) != nil else { return nil }
        return clean
    }

    private static func twipsToPoints(_ raw: String?) -> CGFloat? {
        guard let raw, let val = Double(raw.trimmingCharacters(in: .whitespacesAndNewlines)) else { return nil }
        return CGFloat(val / 20.0)
    }

    private static func parseOOXMLBoolToggle(_ el: XMLElement) -> Bool {
        guard let val = OOXMLArchiveUtility.attributeValue(of: el, localName: "val")?.lowercased() else {
            return true
        }
        return val != "0" && val != "false" && val != "off"
    }

    private static func parseCSSDimensionPoints(_ style: String, property: String) -> CGFloat? {
        let pairs = style.split(separator: ";")
        for pair in pairs {
            let kv = pair.split(separator: ":", maxSplits: 1)
            guard kv.count == 2 else { continue }
            let key = kv[0].trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            guard key == property else { continue }
            let val = kv[1].trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            if val.hasSuffix("pt"), let n = Double(val.dropLast(2)) { return CGFloat(n) }
            if val.hasSuffix("in"), let n = Double(val.dropLast(2)) { return CGFloat(n * 72.0) }
            if val.hasSuffix("px"), let n = Double(val.dropLast(2)) { return CGFloat(n * 0.75) }
            if val.hasSuffix("cm"), let n = Double(val.dropLast(2)) { return CGFloat(n * 28.3465) }
        }
        return nil
    }

    private static func findFirstDescendant(of element: XMLElement, localName: String) -> XMLElement? {
        for node in element.children ?? [] {
            guard let child = node as? XMLElement else { continue }
            let name = child.localName ?? child.name ?? ""
            if name == localName { return child }
            if let found = findFirstDescendant(of: child, localName: localName) {
                return found
            }
        }
        return nil
    }

    private static func resolveWordPartURL(target: String, wordDir: URL) -> URL {
        let trimmed = target.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.hasPrefix("/word/") {
            return wordDir.appendingPathComponent(String(trimmed.dropFirst(6)))
        }
        if trimmed.hasPrefix("/") {
            return wordDir.deletingLastPathComponent().appendingPathComponent(String(trimmed.dropFirst()))
        }
        return wordDir.appendingPathComponent(trimmed).standardizedFileURL
    }

    // MARK: - 2. Escritor OOXML de Alta Fidelidad (.docx)

    public static func save(
        attributedString: NSAttributedString,
        pageLayout: DOCXPageLayout = .standardLetter,
        themeFonts: DOCXThemeFonts = DOCXThemeFonts(),
        sourceURL: URL? = nil,
        to destinationURL: URL
    ) throws {
        let fm = FileManager.default
        let tempDir = fm.temporaryDirectory
            .appendingPathComponent("mfe_docx_write_\(UUID().uuidString)", isDirectory: true)
        defer { try? fm.removeItem(at: tempDir) }

        let wordDir = tempDir.appendingPathComponent("word", isDirectory: true)
        let wordRelsDir = wordDir.appendingPathComponent("_rels", isDirectory: true)
        let mediaDir = wordDir.appendingPathComponent("media", isDirectory: true)

        var preservedHeaderFooterRefsXML = ""
        var existingRels: [(id: String, type: String, target: String, targetMode: String?)] = []
        var usedRelNumbers: Set<Int> = []

        // Si tenemos un archivo .docx fuente, reutilizamos su tema, encabezados, pies y metadatos
        var reusedSourceArchive = false
        if let sourceURL,
           sourceURL.pathExtension.lowercased() == "docx",
           fm.fileExists(atPath: sourceURL.path(percentEncoded: false)) {
            do {
                try OOXMLArchiveUtility.unzip(archiveURL: sourceURL, to: tempDir)
                reusedSourceArchive = fm.fileExists(atPath: wordDir.appendingPathComponent("document.xml").path(percentEncoded: false))
            } catch {
                reusedSourceArchive = false
            }
        }

        if reusedSourceArchive {
            // Preserva referencias de encabezado/pie del sectPr original (tanto en <w:body><w:sectPr> como en <w:pPr><w:sectPr>)
            let docXMLURL = wordDir.appendingPathComponent("document.xml")
            if let docXML = try? XMLDocument(contentsOf: docXMLURL, options: []),
               let root = docXML.rootElement(),
               let body = OOXMLArchiveUtility.firstChild(of: root, localName: "body") {
                var sectPr = OOXMLArchiveUtility.firstChild(of: body, localName: "sectPr")
                if sectPr == nil {
                    for pEl in OOXMLArchiveUtility.childElements(of: body, localName: "p").reversed() {
                        if let pPr = OOXMLArchiveUtility.firstChild(of: pEl, localName: "pPr"),
                           let found = OOXMLArchiveUtility.firstChild(of: pPr, localName: "sectPr") {
                            sectPr = found
                            break
                        }
                    }
                }
                if let sectPr {
                    for child in (sectPr.children ?? []).compactMap({ $0 as? XMLElement }) {
                        let local = child.localName ?? child.name ?? ""
                        if local == "headerReference" || local == "footerReference" {
                            preservedHeaderFooterRefsXML += child.xmlString
                        }
                    }
                }
            }

            let relsURL = wordRelsDir.appendingPathComponent("document.xml.rels")
            if let relsXML = try? XMLDocument(contentsOf: relsURL, options: []),
               let relsRoot = relsXML.rootElement() {
                for rel in OOXMLArchiveUtility.childElements(of: relsRoot, localName: "Relationship") {
                    guard let id = OOXMLArchiveUtility.attributeValue(of: rel, localName: "Id"),
                          let type = OOXMLArchiveUtility.attributeValue(of: rel, localName: "Type"),
                          let target = OOXMLArchiveUtility.attributeValue(of: rel, localName: "Target") else { continue }
                    let mode = OOXMLArchiveUtility.attributeValue(of: rel, localName: "TargetMode")
                    // Mantiene relaciones estructurales (styles, theme, settings, headers, footers, numbering)
                    if !type.hasSuffix("/image") && !type.hasSuffix("/hyperlink") {
                        existingRels.append((id, type, target, mode))
                        if id.hasPrefix("rId"), let num = Int(id.dropFirst(3)) {
                            usedRelNumbers.insert(num)
                        }
                    }
                }
            }
        } else {
            try fm.createDirectory(at: tempDir.appendingPathComponent("_rels", isDirectory: true), withIntermediateDirectories: true)
            try fm.createDirectory(at: wordRelsDir, withIntermediateDirectories: true)
            try fm.createDirectory(at: wordDir.appendingPathComponent("theme", isDirectory: true), withIntermediateDirectories: true)

            let rootRels = """
            <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
            <Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
              <Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="word/document.xml"/>
            </Relationships>
            """
            try Data(rootRels.utf8).write(to: tempDir.appendingPathComponent("_rels/.rels"))

            let minimalStyles = makeMinimalStylesXML(themeFonts: themeFonts)
            try Data(minimalStyles.utf8).write(to: wordDir.appendingPathComponent("styles.xml"))

            let minimalTheme = makeMinimalThemeXML(themeFonts: themeFonts)
            try Data(minimalTheme.utf8).write(to: wordDir.appendingPathComponent("theme/theme1.xml"))

            existingRels = [
                ("rId1", "http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles", "styles.xml", nil),
                ("rId2", "http://schemas.openxmlformats.org/officeDocument/2006/relationships/theme", "theme/theme1.xml", nil)
            ]
            usedRelNumbers = [1, 2]
        }

        try fm.createDirectory(at: wordRelsDir, withIntermediateDirectories: true)
        try fm.createDirectory(at: mediaDir, withIntermediateDirectories: true)

        var writerState = WriterState(
            mediaDir: mediaDir,
            rels: existingRels,
            usedRelNumbers: usedRelNumbers
        )

        // Convierte párrafos y NSTextTables del NSAttributedString a OOXML
        let bodyXML = serializeBody(attributedString: attributedString, pageLayout: pageLayout, state: &writerState)

        // Persiste encabezado y pie de página editados (si el usuario definió texto en pageLayout)
        var effectiveHeaderFooterRefsXML = preservedHeaderFooterRefsXML
        var headerPartWritten = false
        var footerPartWritten = false

        if let headerText = pageLayout.headerText?.trimmingCharacters(in: .whitespacesAndNewlines), !headerText.isEmpty {
            let headerXML = """
            <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
            <w:hdr xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main">
              <w:p>
                <w:r>
                  <w:rPr><w:sz w:val="18"/><w:szCs w:val="18"/><w:color w:val="6B7280"/></w:rPr>
                  <w:t xml:space="preserve">\(OOXMLArchiveUtility.xmlEscape(headerText))</w:t>
                </w:r>
              </w:p>
            </w:hdr>
            """
            try Data(headerXML.utf8).write(to: wordDir.appendingPathComponent("header_mfe.xml"))
            writerState.rels.removeAll { $0.type.hasSuffix("/header") }
            let hRid = writerState.allocateRelId()
            writerState.rels.append((
                hRid,
                "http://schemas.openxmlformats.org/officeDocument/2006/relationships/header",
                "header_mfe.xml",
                nil
            ))
            effectiveHeaderFooterRefsXML = effectiveHeaderFooterRefsXML.replacingOccurrences(
                of: #"<w:headerReference\b[^>]*/>"#,
                with: "",
                options: .regularExpression
            )
            effectiveHeaderFooterRefsXML += "<w:headerReference w:type=\"default\" r:id=\"\(hRid)\"/>"
            headerPartWritten = true
        }

        if let footerText = pageLayout.footerText?.trimmingCharacters(in: .whitespacesAndNewlines), !footerText.isEmpty {
            let footerXML = """
            <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
            <w:ftr xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main">
              <w:p>
                <w:r>
                  <w:rPr><w:sz w:val="18"/><w:szCs w:val="18"/><w:color w:val="6B7280"/></w:rPr>
                  <w:t xml:space="preserve">\(OOXMLArchiveUtility.xmlEscape(footerText))</w:t>
                </w:r>
              </w:p>
            </w:ftr>
            """
            try Data(footerXML.utf8).write(to: wordDir.appendingPathComponent("footer_mfe.xml"))
            writerState.rels.removeAll { $0.type.hasSuffix("/footer") }
            let fRid = writerState.allocateRelId()
            writerState.rels.append((
                fRid,
                "http://schemas.openxmlformats.org/officeDocument/2006/relationships/footer",
                "footer_mfe.xml",
                nil
            ))
            effectiveHeaderFooterRefsXML = effectiveHeaderFooterRefsXML.replacingOccurrences(
                of: #"<w:footerReference\b[^>]*/>"#,
                with: "",
                options: .regularExpression
            )
            effectiveHeaderFooterRefsXML += "<w:footerReference w:type=\"default\" r:id=\"\(fRid)\"/>"
            footerPartWritten = true
        }

        let pgW = Int(round(pageLayout.pageWidthPt * 20.0))
        let pgH = Int(round(pageLayout.pageHeightPt * 20.0))
        let mTop = Int(round(pageLayout.marginTopPt * 20.0))
        let mRight = Int(round(pageLayout.marginRightPt * 20.0))
        let mBottom = Int(round(pageLayout.marginBottomPt * 20.0))
        let mLeft = Int(round(pageLayout.marginLeftPt * 20.0))
        let orientAttr = pageLayout.isLandscape ? " w:orient=\"landscape\"" : ""
        let colsXML = pageLayout.columnCount > 1
            ? "<w:cols w:num=\"\(min(max(2, pageLayout.columnCount), 3))\" w:space=\"720\"/>"
            : "<w:cols w:space=\"720\"/>"

        let documentXML = """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <w:document xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main"
                    xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships"
                    xmlns:wp="http://schemas.openxmlformats.org/drawingml/2006/wordprocessingDrawing"
                    xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main"
                    xmlns:pic="http://schemas.openxmlformats.org/drawingml/2006/picture">
          <w:body>
            \(bodyXML)
            <w:sectPr>
              \(effectiveHeaderFooterRefsXML)
              <w:pgSz w:w="\(pgW)" w:h="\(pgH)"\(orientAttr)/>
              <w:pgMar w:top="\(mTop)" w:right="\(mRight)" w:bottom="\(mBottom)" w:left="\(mLeft)" w:header="720" w:footer="720" w:gutter="0"/>
              \(colsXML)
            </w:sectPr>
          </w:body>
        </w:document>
        """
        try Data(documentXML.utf8).write(to: wordDir.appendingPathComponent("document.xml"))

        // Escribe word/_rels/document.xml.rels
        var relsEntriesXML = ""
        for rel in writerState.rels {
            let modeAttr = rel.targetMode.map { " TargetMode=\"\(OOXMLArchiveUtility.xmlEscape($0))\"" } ?? ""
            relsEntriesXML += "  <Relationship Id=\"\(OOXMLArchiveUtility.xmlEscape(rel.id))\" Type=\"\(OOXMLArchiveUtility.xmlEscape(rel.type))\" Target=\"\(OOXMLArchiveUtility.xmlEscape(rel.target))\"\(modeAttr)/>\n"
        }
        let docRelsXML = """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
        \(relsEntriesXML)</Relationships>
        """
        try Data(docRelsXML.utf8).write(to: wordRelsDir.appendingPathComponent("document.xml.rels"))

        // Garantiza [Content_Types].xml válido con PNG/JPEG y header/footer registrados
        try ensureContentTypes(
            in: tempDir,
            reusedSourceArchive: reusedSourceArchive,
            hasCustomHeader: headerPartWritten,
            hasCustomFooter: footerPartWritten
        )

        try OOXMLArchiveUtility.zip(directory: tempDir, to: destinationURL)
    }

    private struct WriterState {
        let mediaDir: URL
        var rels: [(id: String, type: String, target: String, targetMode: String?)]
        var usedRelNumbers: Set<Int>
        var nextImageIndex: Int = 1
        var nextDocPrId: Int = 1

        mutating func allocateRelId() -> String {
            var n = 1
            while usedRelNumbers.contains(n) { n += 1 }
            usedRelNumbers.insert(n)
            return "rId\(n)"
        }

        mutating func registerHyperlink(_ urlString: String) -> String {
            if let existing = rels.first(where: { $0.type.hasSuffix("/hyperlink") && $0.target == urlString }) {
                return existing.id
            }
            let id = allocateRelId()
            rels.append((
                id,
                "http://schemas.openxmlformats.org/officeDocument/2006/relationships/hyperlink",
                urlString,
                "External"
            ))
            return id
        }

        mutating func registerPNGImage(_ pngData: Data) -> String? {
            let fileName = "mfe_image_\(nextImageIndex).png"
            nextImageIndex += 1
            let dest = mediaDir.appendingPathComponent(fileName)
            do {
                try pngData.write(to: dest)
            } catch {
                return nil
            }
            let id = allocateRelId()
            rels.append((
                id,
                "http://schemas.openxmlformats.org/officeDocument/2006/relationships/image",
                "media/\(fileName)",
                nil
            ))
            return id
        }
    }

    private struct ParagraphSlice {
        let range: NSRange
        let paraStyle: NSParagraphStyle?
        let tableBlock: NSTextTableBlock?
        let nonTableBlock: NSTextBlock?
    }

    private static func serializeBody(
        attributedString: NSAttributedString,
        pageLayout: DOCXPageLayout,
        state: inout WriterState
    ) -> String {
        let nsText = attributedString.string as NSString
        guard nsText.length > 0 else {
            return "<w:p/>"
        }

        // Divide el documento en párrafos con su bloque de tabla asociado (si aplica)
        var slices: [ParagraphSlice] = []
        var loc = 0
        while loc < nsText.length {
            let paraRange = nsText.paragraphRange(for: NSRange(location: loc, length: 0))
            loc = paraRange.location + paraRange.length
            let attrs = attributedString.attributes(at: paraRange.location, effectiveRange: nil)
            let pStyle = attrs[.paragraphStyle] as? NSParagraphStyle
            let tBlock = pStyle?.textBlocks.compactMap { $0 as? NSTextTableBlock }.last
            let plainBlock = (tBlock == nil) ? pStyle?.textBlocks.first : nil
            slices.append(ParagraphSlice(range: paraRange, paraStyle: pStyle, tableBlock: tBlock, nonTableBlock: plainBlock))
        }

        var xml = ""
        var idx = 0
        while idx < slices.count {
            if let tableBlock = slices[idx].tableBlock {
                let table = tableBlock.table
                var group: [ParagraphSlice] = []
                while idx < slices.count, slices[idx].tableBlock?.table === table {
                    group.append(slices[idx])
                    idx += 1
                }
                xml += serializeTable(
                    table: table,
                    slices: group,
                    attributedString: attributedString,
                    pageLayout: pageLayout,
                    state: &state
                )
            } else {
                let slice = slices[idx]
                let isSyntheticSpacer: Bool = {
                    guard slice.range.length <= 1,
                          slice.range.location < attributedString.length else { return false }
                    let text = nsText.substring(with: slice.range)
                    guard text.trimmingCharacters(in: .newlines).isEmpty else { return false }
                    return attributedString.attribute(.docxSyntheticTableSpacer, at: slice.range.location, effectiveRange: nil) != nil
                }()
                if !isSyntheticSpacer {
                    xml += serializeParagraph(
                        slice: slice,
                        attributedString: attributedString,
                        state: &state
                    )
                }
                idx += 1
            }
        }
        return xml
    }

    private static func serializeTable(
        table: NSTextTable,
        slices: [ParagraphSlice],
        attributedString: NSAttributedString,
        pageLayout: DOCXPageLayout,
        state: inout WriterState
    ) -> String {
        let numCols = max(1, table.numberOfColumns)
        var maxRow = 0
        var cellsByCoord: [String: (block: NSTextTableBlock, paragraphs: [ParagraphSlice])] = [:]

        for slice in slices {
            guard let block = slice.tableBlock else { continue }
            maxRow = max(maxRow, block.startingRow + block.rowSpan - 1)
            let key = "\(block.startingRow):\(block.startingColumn)"
            if var existing = cellsByCoord[key] {
                existing.paragraphs.append(slice)
                cellsByCoord[key] = existing
            } else {
                cellsByCoord[key] = (block, [slice])
            }
        }

        let totalTwips = Int(round(pageLayout.contentWidthPt * 20.0))
        // Recupera anchos proporcionales de columnas desde los bloques NSTextTableBlock si están presentes
        var colPct: [CGFloat?] = Array(repeating: nil, count: numCols)
        for (_, entry) in cellsByCoord {
            let b = entry.block
            if b.columnSpan == 1, b.startingColumn < numCols,
               b.contentWidthValueType == .percentageValueType, b.contentWidth > 1 {
                colPct[b.startingColumn] = b.contentWidth
            }
        }
        let knownSum = colPct.compactMap { $0 }.reduce(0, +)
        let unknownCount = colPct.filter { $0 == nil }.count
        let fallbackPct: CGFloat = unknownCount > 0 ? max(5, (100.0 - knownSum) / CGFloat(unknownCount)) : (100.0 / CGFloat(numCols))
        let resolvedPcts = colPct.map { $0 ?? fallbackPct }
        let pctTotal = max(1, resolvedPcts.reduce(0, +))
        let colTwipsList = resolvedPcts.map { max(400, Int(round(CGFloat(totalTwips) * ($0 / pctTotal)))) }

        var xml = "<w:tbl><w:tblPr><w:tblW w:w=\"\(totalTwips)\" w:type=\"dxa\"/>"
        xml += "<w:tblBorders>"
        xml += "<w:top w:val=\"single\" w:sz=\"4\" w:space=\"0\" w:color=\"D1D5DB\"/>"
        xml += "<w:bottom w:val=\"single\" w:sz=\"4\" w:space=\"0\" w:color=\"D1D5DB\"/>"
        xml += "<w:left w:val=\"single\" w:sz=\"4\" w:space=\"0\" w:color=\"D1D5DB\"/>"
        xml += "<w:right w:val=\"single\" w:sz=\"4\" w:space=\"0\" w:color=\"D1D5DB\"/>"
        xml += "<w:insideH w:val=\"single\" w:sz=\"4\" w:space=\"0\" w:color=\"D1D5DB\"/>"
        xml += "<w:insideV w:val=\"single\" w:sz=\"4\" w:space=\"0\" w:color=\"D1D5DB\"/>"
        xml += "</w:tblBorders></w:tblPr>"

        xml += "<w:tblGrid>"
        for w in colTwipsList {
            xml += "<w:gridCol w:w=\"\(w)\"/>"
        }
        xml += "</w:tblGrid>"

        var activeVMergeUntilRow: [Int: (endRow: Int, colSpan: Int)] = [:]

        for r in 0...maxRow {
            xml += "<w:tr>"
            var c = 0
            while c < numCols {
                if let vm = activeVMergeUntilRow[c], r <= vm.endRow {
                    xml += "<w:tc><w:tcPr>"
                    if vm.colSpan > 1 { xml += "<w:gridSpan w:val=\"\(vm.colSpan)\"/>" }
                    xml += "<w:vMerge/></w:tcPr><w:p/></w:tc>"
                    c += vm.colSpan
                    continue
                }

                let key = "\(r):\(c)"
                if let entry = cellsByCoord[key] {
                    let block = entry.block
                    let span = max(1, block.columnSpan)
                    if block.rowSpan > 1 {
                        activeVMergeUntilRow[c] = (endRow: r + block.rowSpan - 1, colSpan: span)
                    }

                    xml += "<w:tc><w:tcPr>"
                    let endCol = min(numCols, c + span)
                    let cellW = colTwipsList[c..<endCol].reduce(0, +)
                    xml += "<w:tcW w:w=\"\(cellW)\" w:type=\"dxa\"/>"
                    if span > 1 { xml += "<w:gridSpan w:val=\"\(span)\"/>" }
                    if block.rowSpan > 1 { xml += "<w:vMerge w:val=\"restart\"/>" }

                    if let bg = block.backgroundColor, let hex = hexRGBCompositedOverWhite(from: bg) {
                        xml += "<w:shd w:val=\"clear\" w:color=\"auto\" w:fill=\"\(hex)\"/>"
                    }

                    xml += serializeBlockBordersXML(block, tagName: "w:tcBorders")

                    let padL = Int(round(block.width(for: .padding, edge: .minX) * 20.0))
                    let padR = Int(round(block.width(for: .padding, edge: .maxX) * 20.0))
                    let padT = Int(round(block.width(for: .padding, edge: .minY) * 20.0))
                    let padB = Int(round(block.width(for: .padding, edge: .maxY) * 20.0))
                    if padL > 0 || padR > 0 || padT > 0 || padB > 0 {
                        xml += "<w:tcMar>"
                        xml += "<w:top w:w=\"\(padT)\" w:type=\"dxa\"/>"
                        xml += "<w:left w:w=\"\(padL)\" w:type=\"dxa\"/>"
                        xml += "<w:bottom w:w=\"\(padB)\" w:type=\"dxa\"/>"
                        xml += "<w:right w:w=\"\(padR)\" w:type=\"dxa\"/>"
                        xml += "</w:tcMar>"
                    }

                    switch block.verticalAlignment {
                    case .middleAlignment: xml += "<w:vAlign w:val=\"center\"/>"
                    case .bottomAlignment: xml += "<w:vAlign w:val=\"bottom\"/>"
                    default: break
                    }

                    xml += "</w:tcPr>"
                    for pSlice in entry.paragraphs {
                        xml += serializeParagraph(slice: pSlice, attributedString: attributedString, state: &state)
                    }
                    xml += "</w:tc>"
                    c += span
                } else {
                    let fallbackW = c < colTwipsList.count ? colTwipsList[c] : max(400, totalTwips / numCols)
                    xml += "<w:tc><w:tcPr><w:tcW w:w=\"\(fallbackW)\" w:type=\"dxa\"/></w:tcPr><w:p/></w:tc>"
                    c += 1
                }
            }
            xml += "</w:tr>"
        }

        xml += "</w:tbl>"
        return xml
    }

    private static func serializeBlockBordersXML(_ block: NSTextBlock, tagName: String) -> String {
        let edges: [(NSRectEdge, String)] = [
            (.minY, "w:top"),
            (.maxY, "w:bottom"),
            (.minX, "w:left"),
            (.maxX, "w:right")
        ]
        var inner = ""
        for (edge, tag) in edges {
            let widthPt = block.width(for: .border, edge: edge)
            if widthPt > 0.05 {
                let sz = max(2, Int(round(widthPt * 8.0)))
                let hex = block.borderColor(for: edge).flatMap { OfficeColorCodec.hexRGB(from: $0) } ?? "BFBFBF"
                inner += "<\(tag) w:val=\"single\" w:sz=\"\(sz)\" w:space=\"0\" w:color=\"\(hex)\"/>"
            } else {
                inner += "<\(tag) w:val=\"none\" w:sz=\"0\" w:space=\"0\" w:color=\"auto\"/>"
            }
        }
        return "<\(tagName)>\(inner)</\(tagName)>"
    }

    private static func serializeParagraph(
        slice: ParagraphSlice,
        attributedString: NSAttributedString,
        state: inout WriterState
    ) -> String {
        let nsText = attributedString.string as NSString
        var contentLength = slice.range.length
        if contentLength > 0 {
            let lastChar = nsText.character(at: slice.range.location + contentLength - 1)
            if lastChar == 0x000A || lastChar == 0x000D {
                contentLength -= 1
            }
        }
        let contentRange = NSRange(location: slice.range.location, length: contentLength)

        var pPrXML = ""
        if let pStyle = slice.paraStyle {
            switch pStyle.alignment {
            case .center: pPrXML += "<w:jc w:val=\"center\"/>"
            case .right: pPrXML += "<w:jc w:val=\"right\"/>"
            case .justified: pPrXML += "<w:jc w:val=\"both\"/>"
            default: break
            }

            let beforeTwips = Int(round(max(0, pStyle.paragraphSpacingBefore) * 20.0))
            let afterTwips = Int(round(max(0, pStyle.paragraphSpacing) * 20.0))
            var spacingAttrs = " w:before=\"\(beforeTwips)\" w:after=\"\(afterTwips)\""
            if pStyle.maximumLineHeight > 0 && abs(pStyle.maximumLineHeight - pStyle.minimumLineHeight) < 0.5 {
                let lineTwips = Int(round(pStyle.maximumLineHeight * 20.0))
                spacingAttrs += " w:line=\"\(lineTwips)\" w:lineRule=\"exact\""
            } else if pStyle.lineHeightMultiple > 0.1 {
                let line240 = Int(round(pStyle.lineHeightMultiple * 240.0))
                spacingAttrs += " w:line=\"\(line240)\" w:lineRule=\"auto\""
            }
            pPrXML += "<w:spacing\(spacingAttrs)/>"

            let leftTwips = Int(round(max(0, pStyle.headIndent) * 20.0))
            let rightTwips = pStyle.tailIndent < 0 ? Int(round(abs(pStyle.tailIndent) * 20.0)) : 0
            let firstDiffPt = pStyle.firstLineHeadIndent - pStyle.headIndent
            var indAttrs = ""
            if leftTwips > 0 { indAttrs += " w:left=\"\(leftTwips)\"" }
            if rightTwips > 0 { indAttrs += " w:right=\"\(rightTwips)\"" }
            if firstDiffPt > 0.5 {
                indAttrs += " w:firstLine=\"\(Int(round(firstDiffPt * 20.0)))\""
            } else if firstDiffPt < -0.5 {
                indAttrs += " w:hanging=\"\(Int(round(abs(firstDiffPt) * 20.0)))\""
            }
            if !indAttrs.isEmpty {
                pPrXML += "<w:ind\(indAttrs)/>"
            }

            if !pStyle.tabStops.isEmpty {
                var tabsInner = ""
                for tab in pStyle.tabStops {
                    let posTwips = Int(round(max(0, tab.location) * 20.0))
                    let val: String
                    switch tab.alignment {
                    case .right: val = "right"
                    case .center: val = "center"
                    default: val = "left"
                    }
                    tabsInner += "<w:tab w:val=\"\(val)\" w:pos=\"\(posTwips)\"/>"
                }
                pPrXML += "<w:tabs>\(tabsInner)</w:tabs>"
            }
        }

        // Sombreado y bordes de párrafo (fuera de tabla)
        if let pBlock = slice.nonTableBlock {
            if let bg = pBlock.backgroundColor, let hex = hexRGBCompositedOverWhite(from: bg) {
                pPrXML += "<w:shd w:val=\"clear\" w:color=\"auto\" w:fill=\"\(hex)\"/>"
            }
            let hasAnyBorder = [NSRectEdge.minY, .maxY, .minX, .maxX].contains { pBlock.width(for: .border, edge: $0) > 0.05 }
            if hasAnyBorder {
                pPrXML += serializeBlockBordersXML(pBlock, tagName: "w:pBdr")
            }
        } else if slice.tableBlock == nil {
            let firstAttrs = attributedString.attributes(at: slice.range.location, effectiveRange: nil)
            if let pFill = firstAttrs[.docxParagraphFillHex] as? String {
                pPrXML += "<w:shd w:val=\"clear\" w:color=\"auto\" w:fill=\"\(pFill)\"/>"
            }
            if let bHex = firstAttrs[.docxParagraphBorderBottomHex] as? String {
                pPrXML += "<w:pBdr><w:bottom w:val=\"single\" w:sz=\"6\" w:space=\"4\" w:color=\"\(bHex)\"/></w:pBdr>"
            }
        }

        var runsXML = ""
        if contentRange.length > 0 {
            attributedString.enumerateAttributes(in: contentRange, options: []) { attrs, subRange, _ in
                let rawPiece = nsText.substring(with: subRange)
                let rPrXML = serializeRunPropsXML(attrs: attrs, insideTableOrBlock: slice.tableBlock != nil || slice.nonTableBlock != nil)

                let linkString: String? = {
                    if let url = attrs[.link] as? URL { return url.absoluteString }
                    if let str = attrs[.link] as? String { return str }
                    return nil
                }()

                var runContent = ""
                if let attachment = attrs[.attachment] as? NSTextAttachment {
                    if let drawXML = serializeAttachmentXML(attachment, state: &state) {
                        runContent = "<w:r>\(rPrXML)\(drawXML)</w:r>"
                    }
                } else {
                    runContent = serializeTextRunXML(text: rawPiece, rPrXML: rPrXML)
                }

                if let linkString, !linkString.isEmpty, !runContent.isEmpty {
                    let rid = state.registerHyperlink(linkString)
                    runsXML += "<w:hyperlink r:id=\"\(rid)\">\(runContent)</w:hyperlink>"
                } else {
                    runsXML += runContent
                }
            }
        }

        let pPrTag = pPrXML.isEmpty ? "" : "<w:pPr>\(pPrXML)</w:pPr>"
        return "<w:p>\(pPrTag)\(runsXML)</w:p>"
    }

    private static func serializeRunPropsXML(attrs: [NSAttributedString.Key: Any], insideTableOrBlock: Bool) -> String {
        var inner = ""

        if let font = attrs[.font] as? NSFont {
            let rawOrig = (attrs[.docxOriginalFontFamily] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
            let resolvedFamily: String
            if let rawOrig, !rawOrig.isEmpty {
                resolvedFamily = rawOrig
            } else if let fam = font.familyName, !fam.hasPrefix(".AppleSystem") {
                resolvedFamily = fam
            } else {
                resolvedFamily = "Calibri"
            }
            let escFam = OOXMLArchiveUtility.xmlEscape(resolvedFamily)
            inner += "<w:rFonts w:ascii=\"\(escFam)\" w:hAnsi=\"\(escFam)\" w:cs=\"\(escFam)\"/>"

            let halfPts = max(12, Int(round(font.pointSize * 2.0)))
            inner += "<w:sz w:val=\"\(halfPts)\"/><w:szCs w:val=\"\(halfPts)\"/>"

            let traits = font.fontDescriptor.symbolicTraits
            if traits.contains(.bold) { inner += "<w:b/>" }
            if traits.contains(.italic) { inner += "<w:i/>" }
        }

        if ((attrs[.underlineStyle] as? Int) ?? 0) != 0 {
            inner += "<w:u w:val=\"single\"/>"
        }
        if ((attrs[.strikethroughStyle] as? Int) ?? 0) != 0 {
            inner += "<w:strike/>"
        }
        if let sup = attrs[.superscript] as? Int {
            if sup > 0 { inner += "<w:vertAlign w:val=\"superscript\"/>" }
            else if sup < 0 { inner += "<w:vertAlign w:val=\"subscript\"/>" }
        }

        if let kernVal = attrs[.kern] as? NSNumber, abs(kernVal.doubleValue) > 0.05 {
            let twips = Int(round(kernVal.doubleValue * 20.0))
            inner += "<w:spacing w:val=\"\(twips)\"/>"
        }

        if let fg = attrs[.foregroundColor] as? NSColor,
           let hex = OfficeColorCodec.hexRGB(from: fg) {
            inner += "<w:color w:val=\"\(hex)\"/>"
        }

        if let bg = attrs[.backgroundColor] as? NSColor,
           let hex = hexRGBCompositedOverWhite(from: bg) {
            if !insideTableOrBlock || hex != "FFFFFF" {
                inner += "<w:shd w:val=\"clear\" w:color=\"auto\" w:fill=\"\(hex)\"/>"
            }
        }

        return inner.isEmpty ? "" : "<w:rPr>\(inner)</w:rPr>"
    }

    /// Compone colores translúcidos (alpha < 0.99, ej. resaltados o encabezados de tabla) sobre fondo blanco
    /// para conservar el tono pastel exacto en OOXML (que solo acepta hex RGB opaco de 6 dígitos).
    public static func hexRGBCompositedOverWhite(from color: NSColor) -> String? {
        guard let srgb = color.usingColorSpace(.sRGB) else { return nil }
        let a = Double(srgb.alphaComponent)
        guard a > 0.02 else { return nil }
        let r: Double
        let g: Double
        let b: Double
        if a < 0.99 {
            r = Double(srgb.redComponent) * a + (1.0 - a)
            g = Double(srgb.greenComponent) * a + (1.0 - a)
            b = Double(srgb.blueComponent) * a + (1.0 - a)
        } else {
            r = Double(srgb.redComponent)
            g = Double(srgb.greenComponent)
            b = Double(srgb.blueComponent)
        }
        return String(
            format: "%02X%02X%02X",
            max(0, min(255, Int(round(r * 255.0)))),
            max(0, min(255, Int(round(g * 255.0)))),
            max(0, min(255, Int(round(b * 255.0))))
        )
    }

    private static func serializeTextRunXML(text: String, rPrXML: String) -> String {
        guard !text.isEmpty else { return "" }
        var body = ""
        var buffer = ""

        func flushBuffer() {
            guard !buffer.isEmpty else { return }
            let escaped = OOXMLArchiveUtility.xmlEscape(buffer)
            body += "<w:t xml:space=\"preserve\">\(escaped)</w:t>"
            buffer = ""
        }

        for scalar in text.unicodeScalars {
            switch scalar.value {
            case 0x0009: // Tab
                flushBuffer()
                body += "<w:tab/>"
            case 0x2028, 0x000B: // Soft line break
                flushBuffer()
                body += "<w:br/>"
            case 0x000C: // Page break
                flushBuffer()
                body += "<w:br w:type=\"page\"/>"
            case 0xFFFC: // Object replacement char (handled by attachment branch)
                continue
            default:
                buffer.unicodeScalars.append(scalar)
            }
        }
        flushBuffer()
        guard !body.isEmpty else { return "" }
        return "<w:r>\(rPrXML)\(body)</w:r>"
    }

    private static func serializeAttachmentXML(_ attachment: NSTextAttachment, state: inout WriterState) -> String? {
        let image: NSImage? = attachment.image ?? attachment.fileWrapper?.regularFileContents.flatMap { NSImage(data: $0) }
        guard let image,
              let tiff = image.tiffRepresentation,
              let rep = NSBitmapImageRep(data: tiff),
              let pngData = rep.representation(using: .png, properties: [:]) else {
            return nil
        }

        guard let rid = state.registerPNGImage(pngData) else { return nil }

        let boundsSize = attachment.bounds.size
        let wPt = boundsSize.width > 4 ? boundsSize.width : max(24, image.size.width)
        let hPt = boundsSize.height > 4 ? boundsSize.height : max(24, image.size.height)
        let cx = Int(round(wPt * 12700.0))
        let cy = Int(round(hPt * 12700.0))
        let docPrId = state.nextDocPrId
        state.nextDocPrId += 1

        return """
        <w:drawing>
          <wp:inline distT="0" distB="0" distL="0" distR="0">
            <wp:extent cx="\(cx)" cy="\(cy)"/>
            <wp:docPr id="\(docPrId)" name="Picture \(docPrId)"/>
            <a:graphic>
              <a:graphicData uri="http://schemas.openxmlformats.org/drawingml/2006/picture">
                <pic:pic>
                  <pic:nvPicPr>
                    <pic:cNvPr id="\(docPrId)" name="Picture \(docPrId)"/>
                    <pic:cNvPicPr/>
                  </pic:nvPicPr>
                  <pic:blipFill>
                    <a:blip r:embed="\(rid)"/>
                    <a:stretch><a:fillRect/></a:stretch>
                  </pic:blipFill>
                  <pic:spPr>
                    <a:xfrm><a:off x="0" y="0"/><a:ext cx="\(cx)" cy="\(cy)"/></a:xfrm>
                    <a:prstGeom prst="rect"><a:avLst/></a:prstGeom>
                  </pic:spPr>
                </pic:pic>
              </a:graphicData>
            </a:graphic>
          </wp:inline>
        </w:drawing>
        """
    }

    private static func ensureContentTypes(
        in tempDir: URL,
        reusedSourceArchive: Bool,
        hasCustomHeader: Bool = false,
        hasCustomFooter: Bool = false
    ) throws {
        let ctURL = tempDir.appendingPathComponent("[Content_Types].xml")
        if reusedSourceArchive,
           let ctXML = try? XMLDocument(contentsOf: ctURL, options: []),
           let root = ctXML.rootElement() {
            let existingDefaults = Set(
                OOXMLArchiveUtility.childElements(of: root, localName: "Default")
                    .compactMap { OOXMLArchiveUtility.attributeValue(of: $0, localName: "Extension")?.lowercased() }
            )
            let needed: [(String, String)] = [
                ("png", "image/png"),
                ("jpeg", "image/jpeg"),
                ("jpg", "image/jpeg")
            ]
            for (ext, mime) in needed where !existingDefaults.contains(ext) {
                let def = XMLElement(name: "Default")
                if let extAttr = XMLNode.attribute(withName: "Extension", stringValue: ext) as? XMLNode {
                    def.addAttribute(extAttr)
                }
                if let typeAttr = XMLNode.attribute(withName: "ContentType", stringValue: mime) as? XMLNode {
                    def.addAttribute(typeAttr)
                }
                root.addChild(def)
            }

            let existingOverrides = Set(
                OOXMLArchiveUtility.childElements(of: root, localName: "Override")
                    .compactMap { OOXMLArchiveUtility.attributeValue(of: $0, localName: "PartName") }
            )
            var overridesNeeded: [(String, String)] = []
            if hasCustomHeader {
                overridesNeeded.append(("/word/header_mfe.xml", "application/vnd.openxmlformats-officedocument.wordprocessingml.header+xml"))
            }
            if hasCustomFooter {
                overridesNeeded.append(("/word/footer_mfe.xml", "application/vnd.openxmlformats-officedocument.wordprocessingml.footer+xml"))
            }
            for (partName, mime) in overridesNeeded where !existingOverrides.contains(partName) {
                let ov = XMLElement(name: "Override")
                if let pAttr = XMLNode.attribute(withName: "PartName", stringValue: partName) as? XMLNode {
                    ov.addAttribute(pAttr)
                }
                if let tAttr = XMLNode.attribute(withName: "ContentType", stringValue: mime) as? XMLNode {
                    ov.addAttribute(tAttr)
                }
                root.addChild(ov)
            }

            try ctXML.xmlData(options: .nodeCompactEmptyElement).write(to: ctURL)
            return
        }

        let hdrOverride = hasCustomHeader
            ? "\n          <Override PartName=\"/word/header_mfe.xml\" ContentType=\"application/vnd.openxmlformats-officedocument.wordprocessingml.header+xml\"/>"
            : ""
        let ftrOverride = hasCustomFooter
            ? "\n          <Override PartName=\"/word/footer_mfe.xml\" ContentType=\"application/vnd.openxmlformats-officedocument.wordprocessingml.footer+xml\"/>"
            : ""

        let ct = """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">
          <Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>
          <Default Extension="xml" ContentType="application/xml"/>
          <Default Extension="png" ContentType="image/png"/>
          <Default Extension="jpg" ContentType="image/jpeg"/>
          <Default Extension="jpeg" ContentType="image/jpeg"/>
          <Override PartName="/word/document.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml"/>
          <Override PartName="/word/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.styles+xml"/>
          <Override PartName="/word/theme/theme1.xml" ContentType="application/vnd.openxmlformats-officedocument.theme+xml"/>\(hdrOverride)\(ftrOverride)
        </Types>
        """
        try Data(ct.utf8).write(to: ctURL)
    }

    private static func makeMinimalStylesXML(themeFonts: DOCXThemeFonts) -> String {
        let minor = OOXMLArchiveUtility.xmlEscape(themeFonts.minorLatin)
        return """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <w:styles xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main">
          <w:docDefaults>
            <w:rPrDefault>
              <w:rPr>
                <w:rFonts w:ascii="\(minor)" w:hAnsi="\(minor)" w:cs="\(minor)"/>
                <w:sz w:val="22"/>
                <w:szCs w:val="22"/>
              </w:rPr>
            </w:rPrDefault>
          </w:docDefaults>
          <w:style w:type="paragraph" w:default="1" w:styleId="Normal">
            <w:name w:val="Normal"/>
          </w:style>
        </w:styles>
        """
    }

    private static func makeMinimalThemeXML(themeFonts: DOCXThemeFonts) -> String {
        let major = OOXMLArchiveUtility.xmlEscape(themeFonts.majorLatin)
        let minor = OOXMLArchiveUtility.xmlEscape(themeFonts.minorLatin)
        return """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <a:theme xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" name="Office Theme">
          <a:themeElements>
            <a:clrScheme name="Office">
              <a:dk1><a:sysClr val="windowText" lastClr="000000"/></a:dk1>
              <a:lt1><a:sysClr val="window" lastClr="FFFFFF"/></a:lt1>
              <a:dk2><a:srgbClr val="44546A"/></a:dk2>
              <a:lt2><a:srgbClr val="E7E6E6"/></a:lt2>
              <a:accent1><a:srgbClr val="4472C4"/></a:accent1>
              <a:accent2><a:srgbClr val="ED7D31"/></a:accent2>
              <a:accent3><a:srgbClr val="A5A5A5"/></a:accent3>
              <a:accent4><a:srgbClr val="FFC000"/></a:accent4>
              <a:accent5><a:srgbClr val="5B9BD5"/></a:accent5>
              <a:accent6><a:srgbClr val="70AD47"/></a:accent6>
              <a:hlink><a:srgbClr val="0563C1"/></a:hlink>
              <a:folHlink><a:srgbClr val="954F72"/></a:folHlink>
            </a:clrScheme>
            <a:fontScheme name="Office">
              <a:majorFont><a:latin typeface="\(major)"/><a:ea typeface=""/><a:cs typeface=""/></a:majorFont>
              <a:minorFont><a:latin typeface="\(minor)"/><a:ea typeface=""/><a:cs typeface=""/></a:minorFont>
            </a:fontScheme>
            <a:fmtScheme name="Office">
              <a:fillStyleLst><a:solidFill><a:schemeClr val="phClr"/></a:solidFill></a:fillStyleLst>
              <a:lnStyleLst><a:ln w="6350"><a:solidFill><a:schemeClr val="phClr"/></a:solidFill></a:ln></a:lnStyleLst>
              <a:effectStyleLst><a:effectStyle><a:effectLst/></a:effectStyle></a:effectStyleLst>
              <a:bgFillStyleLst><a:solidFill><a:schemeClr val="phClr"/></a:solidFill></a:bgFillStyleLst>
            </a:fmtScheme>
          </a:themeElements>
        </a:theme>
        """
    }
}
