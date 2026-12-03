import AppKit
import Foundation
import Observation
import SwiftUI
import UniformTypeIdentifiers

// MARK: - Modelos Auxiliares del Editor de Word

public enum WordParagraphStyle: String, CaseIterable, Identifiable, Sendable {
    case body
    case title
    case heading1
    case heading2
    case heading3
    case quote
    case code

    public var id: String { rawValue }

    @MainActor
    public var displayName: String {
        let loc = LocalizationManager.shared
        switch self {
        case .body: return loc.text(es: "Cuerpo", en: "Body")
        case .title: return loc.text(es: "Título", en: "Title")
        case .heading1: return loc.text(es: "Encabezado 1", en: "Heading 1")
        case .heading2: return loc.text(es: "Encabezado 2", en: "Heading 2")
        case .heading3: return loc.text(es: "Encabezado 3", en: "Heading 3")
        case .quote: return loc.text(es: "Cita", en: "Quote")
        case .code: return loc.text(es: "Código", en: "Code")
        }
    }

    public var symbolName: String {
        switch self {
        case .body: return "text.alignleft"
        case .title: return "textformat.size.larger"
        case .heading1: return "h.square"
        case .heading2: return "h.square"
        case .heading3: return "h.square"
        case .quote: return "text.quote"
        case .code: return "chevron.left.forwardslash.chevron.right"
        }
    }
}

public enum WordTextCaseTransform: String, CaseIterable, Identifiable, Sendable {
    case uppercase
    case lowercase
    case titleCase
    case sentenceCase

    public var id: String { rawValue }

    @MainActor
    public var displayName: String {
        let loc = LocalizationManager.shared
        switch self {
        case .uppercase: return loc.text(es: "MAYÚSCULAS", en: "UPPERCASE")
        case .lowercase: return loc.text(es: "minúsculas", en: "lowercase")
        case .titleCase: return loc.text(es: "Tipo Título", en: "Title Case")
        case .sentenceCase: return loc.text(es: "Tipo oración", en: "Sentence case")
        }
    }
}

public enum WordExportFormat: String, CaseIterable, Identifiable, Sendable {
    case pdf
    case html
    case markdown
    case plainText

    public var id: String { rawValue }

    public var fileExtension: String {
        switch self {
        case .pdf: return "pdf"
        case .html: return "html"
        case .markdown: return "md"
        case .plainText: return "txt"
        }
    }

    @MainActor
    public var displayName: String {
        let loc = LocalizationManager.shared
        switch self {
        case .pdf: return loc.text(es: "Exportar como PDF (.pdf)…", en: "Export as PDF (.pdf)…")
        case .html: return loc.text(es: "Exportar como HTML (.html)…", en: "Export as HTML (.html)…")
        case .markdown: return loc.text(es: "Exportar como Markdown (.md)…", en: "Export as Markdown (.md)…")
        case .plainText: return loc.text(es: "Exportar como texto plano (.txt)…", en: "Export as Plain Text (.txt)…")
        }
    }

    public var symbolName: String {
        switch self {
        case .pdf: return "doc.richtext"
        case .html: return "globe"
        case .markdown: return "number.square"
        case .plainText: return "doc.plaintext"
        }
    }
}

public struct WordDocumentStatistics: Sendable, Equatable {
    public var wordCount: Int = 0
    public var charCountWithSpaces: Int = 0
    public var charCountWithoutSpaces: Int = 0
    public var paragraphCount: Int = 0
    public var sentenceCount: Int = 0

    public var readingTimeMinutes: Int {
        guard wordCount > 0 else { return 0 }
        return max(1, Int(ceil(Double(wordCount) / 200.0)))
    }

    public var speakingTimeMinutes: Int {
        guard wordCount > 0 else { return 0 }
        return max(1, Int(ceil(Double(wordCount) / 130.0)))
    }

    @MainActor
    public var shortReadingTimeLabel: String {
        let loc = LocalizationManager.shared
        if wordCount == 0 {
            return loc.text(es: "0 min", en: "0 min")
        }
        if wordCount < 200 {
            return loc.text(es: "< 1 min", en: "< 1 min")
        }
        return loc.text(es: "~\(readingTimeMinutes) min", en: "~\(readingTimeMinutes) min")
    }
}

public enum WordEditorError: LocalizedError {
    case documentNotLoaded
    case exportFailed

    public var errorDescription: String? {
        switch self {
        case .documentNotLoaded:
            return "El documento todavía no está listo para guardarse. / Document is not loaded yet."
        case .exportFailed:
            return "No se pudo generar el archivo exportado. / Could not generate exported file."
        }
    }
}

// MARK: - Subclase de NSTextView con Hoja Blanca estilo Word y Copiado Inteligente

private final class WordCanvasTextView: NSTextView {
    weak var wordController: WordEditorController?
    var isPageView: Bool = true
    var pageLayout: DOCXPageLayout = .standardLetter
    var paperOriginX: CGFloat = 32
    var paperWidth: CGFloat = 612

    static func deskBackdropColor() -> NSColor {
        NSColor(name: nil) { appearance in
            let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            return isDark ? NSColor(white: 0.16, alpha: 1.0) : NSColor(white: 0.90, alpha: 1.0)
        }
    }

    override func drawBackground(in rect: NSRect) {
        // Hoja blanca de Microsoft Word incluso en modo oscuro de macOS
        guard isPageView else {
            NSColor.white.setFill()
            rect.fill()
            return
        }

        // Resuelve el tono del escritorio contra la apariencia real del scroll view / app (no la hoja .aqua)
        let outerAppearance = enclosingScrollView?.effectiveAppearance ?? NSApp.effectiveAppearance
        let isDarkDesk = outerAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        let deskColor = isDarkDesk ? NSColor(white: 0.16, alpha: 1.0) : NSColor(white: 0.90, alpha: 1.0)
        deskColor.setFill()
        rect.fill()

        let clampedX = max(12, paperOriginX)
        let clampedW = max(200, min(paperWidth, bounds.width - 24))
        let visibleHeight = enclosingScrollView?.contentView.bounds.height ?? bounds.height
        let minSheetH = max(pageLayout.pageHeightPt, visibleHeight - 32)
        let paperHeight = max(bounds.height - 32, minSheetH, 260)
        let paperRect = NSRect(
            x: clampedX,
            y: 16,
            width: clampedW,
            height: paperHeight
        )
        let paperPath = NSBezierPath(roundedRect: paperRect, xRadius: 3, yRadius: 3)

        NSGraphicsContext.saveGraphicsState()
        let shadow = NSShadow()
        shadow.shadowColor = NSColor.black.withAlphaComponent(isDarkDesk ? 0.36 : 0.14)
        shadow.shadowOffset = NSSize(width: 0, height: -2)
        shadow.shadowBlurRadius = isDarkDesk ? 12 : 8
        shadow.set()
        NSColor.white.setFill()
        paperPath.fill()
        NSGraphicsContext.restoreGraphicsState()

        let borderColor = isDarkDesk
            ? NSColor(white: 0.32, alpha: 0.85)
            : NSColor(white: 0.78, alpha: 0.90)
        borderColor.setStroke()
        paperPath.lineWidth = 0.75
        paperPath.stroke()

        // Vista previa sutil de encabezado y pie de página dentro de los márgenes reales de la hoja
        let marginAttrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 9.5, weight: .regular),
            .foregroundColor: NSColor(white: 0.48, alpha: 1.0)
        ]
        let innerMarginL = min(pageLayout.marginLeftPt, paperRect.width * 0.22)
        let innerMarginR = min(pageLayout.marginRightPt, paperRect.width * 0.22)
        let textW = max(80, paperRect.width - innerMarginL - innerMarginR)

        if let header = pageLayout.headerText, !header.isEmpty, pageLayout.marginTopPt >= 26 {
            let headerRect = NSRect(
                x: paperRect.minX + innerMarginL,
                y: paperRect.minY + max(8, (pageLayout.marginTopPt - 16) * 0.45),
                width: textW,
                height: 16
            )
            if headerRect.intersects(rect) {
                (header as NSString).draw(in: headerRect, withAttributes: marginAttrs)
            }
        }

        if let footer = pageLayout.footerText, !footer.isEmpty, pageLayout.marginBottomPt >= 26 {
            let footerRect = NSRect(
                x: paperRect.minX + innerMarginL,
                y: paperRect.maxY - max(22, pageLayout.marginBottomPt * 0.55),
                width: textW,
                height: 16
            )
            if footerRect.intersects(rect) {
                (footer as NSString).draw(in: footerRect, withAttributes: marginAttrs)
            }
        }
    }

    override func copy(_ sender: Any?) {
        if selectedRange().length > 0 {
            super.copy(sender)
            wordController?.showToast(
                LocalizationManager.shared.text(es: "Selección copiada", en: "Selection copied")
            )
        } else {
            wordController?.copyRichText(onlySelectionIfPresent: false)
        }
    }
}

// MARK: - Controlador del Editor Nativo de Word (NSTextView + OOXML)

@MainActor
@Observable
public final class WordEditorController {
    public weak var textView: NSTextView?
    public weak var scrollView: NSScrollView?

    // Estado vivo persistido en memoria al alternar Editor <-> Vista original
    public private(set) var loadedFileURL: URL? = nil
    public private(set) var liveAttributedString: NSAttributedString? = nil
    public var pageLayout: DOCXPageLayout = .standardLetter
    public var themeFonts: DOCXThemeFonts = DOCXThemeFonts()
    public var sourceArchiveURL: URL? = nil
    public var savedSelection: NSRange = NSRange(location: 0, length: 0)

    // Estado tipográfico y de formato sincronizado con la selección
    public var selectedFontFamily: PreviewFontFamily = .helveticaNeue
    public var selectedFontFamilyName: String = PreviewFontFamily.helveticaNeue.familyName
    public var selectedFontSize: Double = 13
    public var currentParagraphStyle: WordParagraphStyle = .body
    public var isBold: Bool = false
    public var isItalic: Bool = false
    public var isUnderline: Bool = false
    public var isStrikethrough: Bool = false
    public var isSuperscript: Bool = false
    public var isSubscript: Bool = false
    public var selectedTextColorHex: String? = nil
    public var selectedHighlightHex: String? = nil
    public var alignment: NSTextAlignment = .left
    public var lineSpacing: Double = 1.0

    // Zoom y preferencias visuales del lienzo
    public var zoomPercent: Int = 100
    public var isPageView: Bool = true
    public var isSpellCheckEnabled: Bool = true

    // Buscar y reemplazar en línea
    public var findQuery: String = ""
    public var replaceQuery: String = ""
    public var isFindCaseSensitive: Bool = false
    public var findMatchRanges: [NSRange] = []
    public var currentFindMatchIndex: Int = 0

    // Estadísticas y estado general
    public var stats: WordDocumentStatistics = WordDocumentStatistics()
    public var wordCount: Int = 0
    public var charCount: Int = 0
    public var hasUnsavedChanges: Bool = false
    public var canUndo: Bool = false
    public var canRedo: Bool = false
    public var statusToast: String? = nil
    public var statusToastIsError: Bool = false

    public static let fontFamilies: [String] = PreviewFontFamily.allCases.map(\.familyName)
    public static let fontSizes: [Double] = PreviewFontControls.standardSizes
    public static let lineSpacingPresets: [Double] = [1.0, 1.15, 1.5, 2.0]
    public static let zoomPresets: [Int] = PreviewZoomControls.defaultPresets
    public static let minZoom: Int = 50
    public static let maxZoom: Int = 250

    public var hasLiveDocument: Bool {
        textView != nil || liveAttributedString != nil
    }

    public var findMatchStatusText: String? {
        guard !findQuery.isEmpty else { return nil }
        if findMatchRanges.isEmpty {
            return "0 / 0"
        }
        let clamped = min(max(0, currentFindMatchIndex), findMatchRanges.count - 1)
        return "\(clamped + 1) / \(findMatchRanges.count)"
    }

    // MARK: - Ciclo de Vida del Documento en Memoria

    public func resetForNewDocument(fileURL: URL) {
        loadedFileURL = fileURL
        liveAttributedString = nil
        pageLayout = .standardLetter
        themeFonts = DOCXThemeFonts()
        sourceArchiveURL = nil
        savedSelection = NSRange(location: 0, length: 0)
        hasUnsavedChanges = false
        canUndo = false
        canRedo = false
        findQuery = ""
        replaceQuery = ""
        findMatchRanges = []
        currentFindMatchIndex = 0
        stats = WordDocumentStatistics()
        wordCount = 0
        charCount = 0
        statusToast = nil
        statusToastIsError = false
    }

    /// Carga un documento OOXML `.docx` ya resuelto fielmente por `DOCXDocumentEngine` (conservando colores, temas, celdas oscuras y márgenes exactos).
    public func setLoadedDOCXDocument(_ doc: DOCXLoadedDocument) {
        loadedFileURL = doc.originalArchiveURL
        pageLayout = doc.pageLayout
        themeFonts = doc.themeFonts
        sourceArchiveURL = doc.originalArchiveURL
        liveAttributedString = doc.attributedString.copy() as? NSAttributedString ?? doc.attributedString
        savedSelection = NSRange(location: 0, length: 0)
        hasUnsavedChanges = false
        updateWordAndCharCount(from: doc.attributedString.string)
        syncFormattingFromAttributedString(doc.attributedString)
    }

    public func setInitialDocument(_ attributedString: NSAttributedString, for fileURL: URL) {
        loadedFileURL = fileURL
        pageLayout = .standardLetter
        themeFonts = DOCXThemeFonts()
        sourceArchiveURL = (fileURL.pathExtension.lowercased() == "docx") ? fileURL : nil
        let normalized = Self.normalizeForWhitePaper(attributedString)
        liveAttributedString = normalized
        savedSelection = NSRange(location: 0, length: 0)
        hasUnsavedChanges = false
        updateWordAndCharCount(from: normalized.string)
        syncFormattingFromAttributedString(normalized)
    }

    /// Normaliza únicamente tramos sin color explícito o con color dinámico del sistema (para `.doc`/`.rtf`/`.odt` o fallback AppKit).
    /// NUNCA sobrescribe colores explícitos ni texto claro sobre celdas o párrafos con sombreado oscuro.
    private static func normalizeForWhitePaper(_ attributedString: NSAttributedString) -> NSAttributedString {
        guard attributedString.length > 0 else {
            return attributedString.copy() as? NSAttributedString ?? attributedString
        }
        let mutable = NSMutableAttributedString(attributedString: attributedString)
        let fullRange = NSRange(location: 0, length: mutable.length)
        mutable.beginEditing()
        mutable.enumerateAttributes(in: fullRange, options: []) { attrs, subRange, _ in
            let fg = attrs[.foregroundColor] as? NSColor
            let isUnspecifiedOrAdaptive: Bool = {
                guard let fg else { return true }
                return fg == NSColor.textColor || fg == NSColor.labelColor || fg == NSColor.controlTextColor
            }()
            guard isUnspecifiedOrAdaptive else { return }

            // Verifica si el fondo del tramo o de la celda/bloque de párrafo es oscuro
            let runBg = attrs[.backgroundColor] as? NSColor
            let blockBg = (attrs[.paragraphStyle] as? NSParagraphStyle)?.textBlocks.last?.backgroundColor
            let effectiveBg = runBg ?? blockBg
            if let effectiveBg, let lum = DOCXDocumentEngine.perceivedLuminance(of: effectiveBg), lum < 0.44 {
                mutable.addAttribute(.foregroundColor, value: NSColor.white, range: subRange)
            } else {
                mutable.addAttribute(.foregroundColor, value: NSColor.black, range: subRange)
            }
        }
        mutable.endEditing()
        return mutable.copy() as? NSAttributedString ?? mutable
    }

    private func syncFormattingFromAttributedString(_ attrStr: NSAttributedString) {
        guard attrStr.length > 0 else { return }
        let nsStr = attrStr.string as NSString
        var inspectIndex = 0
        while inspectIndex < nsStr.length {
            let ch = nsStr.character(at: inspectIndex)
            if let scalar = UnicodeScalar(ch), !CharacterSet.whitespacesAndNewlines.contains(scalar) {
                break
            }
            inspectIndex += 1
        }
        let safeIdx = min(inspectIndex, max(0, attrStr.length - 1))
        let attrs = attrStr.attributes(at: safeIdx, effectiveRange: nil)
        applyInspectedAttributes(attrs)
    }

    /// Captura una copia fiel del documento actual en memoria para no perder cambios al alternar vistas.
    public func captureLiveSnapshot() {
        guard let tv = textView else { return }
        liveAttributedString = tv.attributedString().copy() as? NSAttributedString
        savedSelection = tv.selectedRange()
        updateWordAndCharCount(from: tv.string)
    }

    /// Devuelve el `NSAttributedString` más actualizado (priorizando el `NSTextView` vivo).
    public func currentAttributedString() -> NSAttributedString? {
        if let tv = textView {
            let copy = tv.attributedString().copy() as? NSAttributedString ?? tv.attributedString()
            liveAttributedString = copy
            return copy
        }
        return liveAttributedString
    }

    // MARK: - Sincronización desde la Selección

    public func syncFromSelection() {
        guard let tv = textView else {
            if let live = liveAttributedString {
                updateWordAndCharCount(from: live.string)
            }
            return
        }

        savedSelection = tv.selectedRange()
        let attrs = effectiveAttributesForInspection(in: tv)
        applyInspectedAttributes(attrs)
        canUndo = tv.undoManager?.canUndo ?? false
        canRedo = tv.undoManager?.canRedo ?? false
        updateWordAndCharCount(from: tv.string)
    }

    private func applyInspectedAttributes(_ attrs: [NSAttributedString.Key: Any]) {
        if let font = attrs[.font] as? NSFont {
            let traits = NSFontManager.shared.traits(of: font)
            isBold = traits.contains(.boldFontMask)
            isItalic = traits.contains(.italicFontMask)
            selectedFontSize = Double(round(font.pointSize))

            let originalOOXMLFamily = (attrs[.docxOriginalFontFamily] as? String)?
                .trimmingCharacters(in: .whitespacesAndNewlines)
            let rawFamily = (originalOOXMLFamily?.isEmpty == false ? originalOOXMLFamily : nil)
                ?? (font.familyName ?? font.displayName ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            let matched = PreviewFontFamily.matching(familyName: rawFamily)
            selectedFontFamily = matched

            if matched == .system {
                let normalized = rawFamily.lowercased()
                if rawFamily.isEmpty || normalized.hasPrefix(".applesystem") || normalized == "system" || normalized == "sistema" {
                    selectedFontFamilyName = PreviewFontFamily.system.familyName
                } else {
                    // Preserva el nombre real de fuentes arbitrarias (ej. Calibri, Aptos, Cambria, Baskerville)
                    selectedFontFamilyName = rawFamily
                }
            } else {
                selectedFontFamilyName = matched.familyName
            }
        }

        let underlineVal = (attrs[.underlineStyle] as? Int) ?? 0
        isUnderline = underlineVal != 0

        let strikeVal = (attrs[.strikethroughStyle] as? Int) ?? 0
        isStrikethrough = strikeVal != 0

        let superVal = (attrs[.superscript] as? Int) ?? 0
        isSuperscript = superVal > 0
        isSubscript = superVal < 0

        if let fg = attrs[.foregroundColor] as? NSColor {
            if fg == NSColor.textColor || fg == NSColor.labelColor {
                selectedTextColorHex = nil
            } else {
                selectedTextColorHex = OfficeColorCodec.hexRGB(from: fg)
            }
        } else {
            selectedTextColorHex = nil
        }

        if let bg = attrs[.backgroundColor] as? NSColor,
           let srgb = bg.usingColorSpace(.sRGB),
           srgb.alphaComponent > 0.02 {
            selectedHighlightHex = OfficeColorCodec.hexRGB(from: srgb)
        } else {
            selectedHighlightHex = nil
        }

        if let para = attrs[.paragraphStyle] as? NSParagraphStyle {
            alignment = para.alignment
            let mult = Double(para.lineHeightMultiple)
            if mult <= 0.05 {
                lineSpacing = 1.0
            } else if let nearest = Self.lineSpacingPresets.first(where: { abs($0 - mult) < 0.08 }) {
                lineSpacing = nearest
            } else {
                lineSpacing = (mult * 100).rounded() / 100
            }
        } else {
            alignment = .left
            lineSpacing = 1.0
        }

        currentParagraphStyle = inferParagraphStyle(from: attrs)
    }

    private func effectiveAttributesForInspection(in tv: NSTextView) -> [NSAttributedString.Key: Any] {
        let sel = tv.selectedRange()
        if let storage = tv.textStorage, storage.length > 0 {
            if sel.length > 0, sel.location < storage.length {
                return storage.attributes(at: sel.location, effectiveRange: nil)
            }
            // Si el cursor está al inicio o sin selección, inspecciona el tramo real bajo el cursor si existe
            let probeIdx = min(sel.location, storage.length - 1)
            let storageAttrs = storage.attributes(at: probeIdx, effectiveRange: nil)
            if tv.typingAttributes[.font] == nil || (sel.location == 0 && storageAttrs[.docxOriginalFontFamily] != nil) {
                return storageAttrs
            }
        }
        return tv.typingAttributes
    }

    private func inferParagraphStyle(from attrs: [NSAttributedString.Key: Any]) -> WordParagraphStyle {
        let font = attrs[.font] as? NSFont
        let size = Double(font?.pointSize ?? 13)
        let traits = font.map { NSFontManager.shared.traits(of: $0) } ?? []
        let bold = traits.contains(.boldFontMask)
        let italic = traits.contains(.italicFontMask)
        let isMono = font?.fontDescriptor.symbolicTraits.contains(.monoSpace) ?? false
        let para = attrs[.paragraphStyle] as? NSParagraphStyle
        let indent = para?.headIndent ?? 0

        if isMono && size <= 13 {
            return .code
        }
        if italic && indent >= 16 {
            return .quote
        }
        if bold && size >= 24 {
            return .title
        }
        if bold && size >= 18.5 {
            return .heading1
        }
        if bold && size >= 15 {
            return .heading2
        }
        if bold && size >= 13.5 {
            return .heading3
        }
        return .body
    }

    public func updateWordAndCharCount() {
        let text = textView?.string ?? liveAttributedString?.string ?? ""
        updateWordAndCharCount(from: text)
    }

    private func updateWordAndCharCount(from str: String) {
        let words = str.split { $0.isWhitespace || $0.isNewline }.count
        let charsWithSpaces = str.count
        let charsWithoutSpaces = str.reduce(0) { partial, ch in
            partial + ((ch.isWhitespace || ch.isNewline) ? 0 : 1)
        }
        let paragraphs = str
            .components(separatedBy: .newlines)
            .filter { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
            .count

        var sentences = 0
        str.enumerateSubstrings(in: str.startIndex..<str.endIndex, options: [.bySentences, .substringNotRequired]) { _, _, _, _ in
            sentences += 1
        }

        stats = WordDocumentStatistics(
            wordCount: words,
            charCountWithSpaces: charsWithSpaces,
            charCountWithoutSpaces: charsWithoutSpaces,
            paragraphCount: paragraphs,
            sentenceCount: sentences
        )
        wordCount = words
        charCount = charsWithSpaces
    }

    // MARK: - Zoom y Vista de Página

    public func setZoom(_ percent: Int) {
        let clamped = min(max(percent, Self.minZoom), Self.maxZoom)
        zoomPercent = clamped
        applyZoomToScrollView()
    }

    public func zoomIn() {
        if let next = Self.zoomPresets.first(where: { $0 > zoomPercent }) {
            setZoom(next)
        } else {
            setZoom(zoomPercent + 25)
        }
    }

    public func zoomOut() {
        if let prev = Self.zoomPresets.last(where: { $0 < zoomPercent }) {
            setZoom(prev)
        } else {
            setZoom(zoomPercent - 25)
        }
    }

    public func resetZoom() {
        setZoom(100)
    }

    public func applyZoomToScrollView() {
        guard let sv = scrollView else { return }
        let target = CGFloat(zoomPercent) / 100.0
        if abs(sv.magnification - target) > 0.005 {
            sv.magnification = target
        }
        updatePageMargins()
    }

    public func togglePageView() {
        isPageView.toggle()
        updatePageMargins()
        let loc = LocalizationManager.shared
        showToast(
            isPageView
                ? loc.text(es: "Vista de página activada", en: "Page View enabled")
                : loc.text(es: "Vista de ancho completo", en: "Full Width view")
        )
    }

    public func updatePageMargins() {
        guard let tv = textView, let sv = scrollView else { return }
        let visibleBounds = sv.contentView.bounds
        let visibleWidth = max(visibleBounds.width, 200)
        let unmagnifiedViewportWidth = max(sv.bounds.width, 320)
        let minHeight = max(360, visibleBounds.height)

        if isPageView {
            sv.backgroundColor = WordCanvasTextView.deskBackdropColor()
            // Mantiene el ancho exacto de página `.docx` (solo reduce si la ventana sin zoom es más angosta que la hoja)
            let targetPaperWidth = max(320, pageLayout.pageWidthPt)
            let effectivePaperWidth = min(targetPaperWidth, max(280, unmagnifiedViewportWidth - 32))
            let widthScale = effectivePaperWidth / targetPaperWidth

            let scaledLeft = max(18, floor(pageLayout.marginLeftPt * widthScale))
            let scaledRight = max(18, floor(pageLayout.marginRightPt * widthScale))
            let avgHorizontalMargin = floor((scaledLeft + scaledRight) / 2.0)
            let scaledTop = max(20, floor(pageLayout.marginTopPt * widthScale))

            // Cuando el zoom > 100% reduce `visibleWidth` en coordenadas de documento, expande el lienzo y habilita scroll horizontal
            // para magnificar la hoja sin aplastar ni reflotar líneas/tablas
            let minCanvasWidth = effectivePaperWidth + 40
            let canvasWidth = max(visibleWidth, minCanvasWidth)
            let needsHScroll = minCanvasWidth > visibleWidth + 2
            if sv.hasHorizontalScroller != needsHScroll {
                sv.hasHorizontalScroller = needsHScroll
            }
            tv.autoresizingMask = needsHScroll ? [] : [.width]

            let desiredFrameHeight = max(tv.frame.height, minHeight)
            if abs(tv.minSize.height - minHeight) > 1 || abs(tv.minSize.width - canvasWidth) > 1 {
                tv.minSize = NSSize(width: canvasWidth, height: minHeight)
            }
            if abs(tv.frame.width - canvasWidth) > 1 || tv.frame.height < minHeight {
                tv.setFrameSize(NSSize(width: canvasWidth, height: desiredFrameHeight))
            }

            let deskMargin = max(20, floor((canvasWidth - effectivePaperWidth) / 2.0))
            // Si los márgenes izquierdo y derecho difieren, compensa la posición visual de la hoja para respetar ambos márgenes
            let asymOffset = floor((scaledRight - scaledLeft) / 2.0)
            let paperX = max(12, deskMargin + asymOffset)
            let desiredInset = NSSize(width: deskMargin + avgHorizontalMargin, height: 16 + scaledTop)

            if let canvasTV = tv as? WordCanvasTextView {
                let needsRedraw = !canvasTV.isPageView
                    || canvasTV.pageLayout != pageLayout
                    || abs(canvasTV.paperOriginX - paperX) > 1
                    || abs(canvasTV.paperWidth - effectivePaperWidth) > 1
                canvasTV.isPageView = true
                canvasTV.pageLayout = pageLayout
                canvasTV.paperOriginX = paperX
                canvasTV.paperWidth = effectivePaperWidth
                if needsRedraw {
                    canvasTV.needsDisplay = true
                }
            }
            if abs(tv.textContainerInset.width - desiredInset.width) > 1 || abs(tv.textContainerInset.height - desiredInset.height) > 1 {
                tv.textContainerInset = desiredInset
                tv.needsDisplay = true
            }
        } else {
            sv.backgroundColor = NSColor.white
            if sv.hasHorizontalScroller {
                sv.hasHorizontalScroller = false
            }
            tv.autoresizingMask = [.width]
            if abs(tv.minSize.height - minHeight) > 1 || tv.minSize.width > 1 {
                tv.minSize = NSSize(width: 0, height: minHeight)
            }
            if abs(tv.frame.width - visibleWidth) > 1 || tv.frame.height < minHeight {
                tv.setFrameSize(NSSize(width: visibleWidth, height: max(tv.frame.height, minHeight)))
            }
            let desired = NSSize(width: max(24, min(pageLayout.marginLeftPt * 0.5, 42)), height: 24)
            if let canvasTV = tv as? WordCanvasTextView, canvasTV.isPageView {
                canvasTV.isPageView = false
                canvasTV.pageLayout = pageLayout
                canvasTV.needsDisplay = true
            }
            if abs(tv.textContainerInset.width - desired.width) > 1 || abs(tv.textContainerInset.height - desired.height) > 1 {
                tv.textContainerInset = desired
                tv.needsDisplay = true
            }
        }
    }

    public func toggleSpellCheck() {
        isSpellCheckEnabled.toggle()
        textView?.isContinuousSpellCheckingEnabled = isSpellCheckEnabled
        textView?.isGrammarCheckingEnabled = isSpellCheckEnabled
        let loc = LocalizationManager.shared
        showToast(
            isSpellCheckEnabled
                ? loc.text(es: "Corrector ortográfico activado", en: "Spell Check enabled")
                : loc.text(es: "Corrector ortográfico desactivado", en: "Spell Check disabled")
        )
    }

    // MARK: - Portapapeles e Historial

    public func undo() {
        textView?.undoManager?.undo()
        captureLiveSnapshot()
        syncFromSelection()
    }

    public func redo() {
        textView?.undoManager?.redo()
        captureLiveSnapshot()
        syncFromSelection()
    }

    public func cut() {
        textView?.cut(nil)
        markDirtyAndSync()
    }

    /// Copia la selección actual o, si no hay selección, copia todo el documento como texto enriquecido + plano.
    public func copy() {
        copyRichText(onlySelectionIfPresent: true)
    }

    public func copyRichText(onlySelectionIfPresent: Bool = true) {
        let loc = LocalizationManager.shared
        guard let fullAttr = currentAttributedString(), fullAttr.length > 0 else {
            showToast(loc.text(es: "No hay contenido para copiar", en: "Nothing to copy"), isError: true)
            return
        }

        let copiedAttr: NSAttributedString
        let copiedSelection: Bool
        if onlySelectionIfPresent, let tv = textView, tv.selectedRange().length > 0 {
            let sel = tv.selectedRange()
            let safeRange = NSIntersectionRange(sel, NSRange(location: 0, length: fullAttr.length))
            copiedAttr = safeRange.length > 0 ? fullAttr.attributedSubstring(from: safeRange) : fullAttr
            copiedSelection = safeRange.length > 0
        } else {
            copiedAttr = fullAttr
            copiedSelection = false
        }

        let pb = NSPasteboard.general
        pb.clearContents()
        let fullRange = NSRange(location: 0, length: copiedAttr.length)
        if let rtfData = try? copiedAttr.data(from: fullRange, documentAttributes: [.documentType: NSAttributedString.DocumentType.rtf]) {
            pb.setData(rtfData, forType: .rtf)
        }
        pb.setString(copiedAttr.string, forType: .string)

        showToast(
            copiedSelection
                ? loc.text(es: "Selección copiada", en: "Selection copied")
                : loc.text(es: "Documento completo copiado", en: "Entire document copied")
        )
    }

    public func copyPlainText() {
        let loc = LocalizationManager.shared
        guard let fullAttr = currentAttributedString(), fullAttr.length > 0 else {
            showToast(loc.text(es: "No hay texto para copiar", en: "No text to copy"), isError: true)
            return
        }

        let textToCopy: String
        let copiedSelection: Bool
        if let tv = textView, tv.selectedRange().length > 0 {
            let sel = tv.selectedRange()
            let safeRange = NSIntersectionRange(sel, NSRange(location: 0, length: fullAttr.length))
            textToCopy = safeRange.length > 0
                ? (fullAttr.string as NSString).substring(with: safeRange)
                : fullAttr.string
            copiedSelection = safeRange.length > 0
        } else {
            textToCopy = fullAttr.string
            copiedSelection = false
        }

        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(textToCopy, forType: .string)
        showToast(
            copiedSelection
                ? loc.text(es: "Selección copiada como texto plano", en: "Selection copied as plain text")
                : loc.text(es: "Texto plano copiado", en: "Plain text copied")
        )
    }

    public func copyAsMarkdown() {
        let loc = LocalizationManager.shared
        guard let fullAttr = currentAttributedString(), fullAttr.length > 0 else {
            showToast(loc.text(es: "No hay contenido para copiar", en: "Nothing to copy"), isError: true)
            return
        }

        let sourceAttr: NSAttributedString
        if let tv = textView, tv.selectedRange().length > 0 {
            let safeRange = NSIntersectionRange(tv.selectedRange(), NSRange(location: 0, length: fullAttr.length))
            sourceAttr = safeRange.length > 0 ? fullAttr.attributedSubstring(from: safeRange) : fullAttr
        } else {
            sourceAttr = fullAttr
        }

        let md = Self.attributedStringToMarkdown(sourceAttr)
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(md, forType: .string)
        showToast(loc.text(es: "Copiado como Markdown", en: "Copied as Markdown"))
    }

    public func copyFilePath(_ url: URL) {
        let loc = LocalizationManager.shared
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(url.path, forType: .string)
        showToast(loc.text(es: "Ruta copiada", en: "File path copied"))
    }

    public func pasteRich() {
        textView?.paste(nil)
        markDirtyAndSync()
    }

    public func pastePlainText() {
        textView?.pasteAsPlainText(nil)
        markDirtyAndSync()
    }

    public func selectAllText() {
        textView?.selectAll(nil)
        syncFromSelection()
    }

    // MARK: - Buscar y Reemplazar en Línea

    public func updateFindMatches(jumpToNearest: Bool = true) {
        guard let tv = textView else {
            findMatchRanges = []
            currentFindMatchIndex = 0
            return
        }

        let query = findQuery
        guard !query.isEmpty else {
            findMatchRanges = []
            currentFindMatchIndex = 0
            return
        }

        let nsText = tv.string as NSString
        let totalLength = nsText.length
        let options: NSString.CompareOptions = isFindCaseSensitive ? [] : [.caseInsensitive, .diacriticInsensitive]
        var matches: [NSRange] = []
        var searchLocation = 0

        while searchLocation < totalLength {
            let remaining = NSRange(location: searchLocation, length: totalLength - searchLocation)
            let found = nsText.range(of: query, options: options, range: remaining)
            if found.location == NSNotFound || found.length == 0 {
                break
            }
            matches.append(found)
            searchLocation = found.location + found.length
        }

        findMatchRanges = matches
        guard !matches.isEmpty else {
            currentFindMatchIndex = 0
            return
        }

        if jumpToNearest {
            let cursor = tv.selectedRange().location
            if let nextIdx = matches.firstIndex(where: { $0.location >= cursor }) {
                currentFindMatchIndex = nextIdx
            } else {
                currentFindMatchIndex = 0
            }
            selectCurrentFindMatch()
        } else {
            currentFindMatchIndex = min(currentFindMatchIndex, matches.count - 1)
        }
    }

    public func findNext() {
        guard !findQuery.isEmpty else { return }
        if findMatchRanges.isEmpty {
            updateFindMatches(jumpToNearest: true)
            return
        }
        currentFindMatchIndex = (currentFindMatchIndex + 1) % findMatchRanges.count
        selectCurrentFindMatch()
    }

    public func findPrevious() {
        guard !findQuery.isEmpty else { return }
        if findMatchRanges.isEmpty {
            updateFindMatches(jumpToNearest: true)
            return
        }
        currentFindMatchIndex = (currentFindMatchIndex - 1 + findMatchRanges.count) % findMatchRanges.count
        selectCurrentFindMatch()
    }

    public func clearFind() {
        findQuery = ""
        findMatchRanges = []
        currentFindMatchIndex = 0
    }

    public func selectCurrentFindMatch() {
        guard let tv = textView, !findMatchRanges.isEmpty else { return }
        let idx = min(max(0, currentFindMatchIndex), findMatchRanges.count - 1)
        currentFindMatchIndex = idx
        let range = findMatchRanges[idx]
        let length = (tv.string as NSString).length
        guard range.location + range.length <= length else {
            updateFindMatches(jumpToNearest: true)
            return
        }
        tv.setSelectedRange(range)
        tv.scrollRangeToVisible(range)
        tv.showFindIndicator(for: range)
    }

    public func replaceCurrentMatch() {
        guard let tv = textView, let storage = tv.textStorage, !findQuery.isEmpty else { return }
        if findMatchRanges.isEmpty {
            updateFindMatches(jumpToNearest: true)
        }
        guard !findMatchRanges.isEmpty else { return }
        let idx = min(max(0, currentFindMatchIndex), findMatchRanges.count - 1)
        let range = findMatchRanges[idx]
        guard range.location + range.length <= storage.length else {
            updateFindMatches(jumpToNearest: true)
            return
        }

        if tv.shouldChangeText(in: range, replacementString: replaceQuery) {
            storage.replaceCharacters(in: range, with: replaceQuery)
            tv.didChangeText()
            let afterPos = range.location + (replaceQuery as NSString).length
            tv.setSelectedRange(NSRange(location: min(afterPos, storage.length), length: 0))
            markDirtyAndSync()
            updateFindMatches(jumpToNearest: true)
        }
    }

    public func replaceAllMatches() {
        let loc = LocalizationManager.shared
        guard let tv = textView, let storage = tv.textStorage, !findQuery.isEmpty else { return }
        updateFindMatches(jumpToNearest: false)
        guard !findMatchRanges.isEmpty else {
            showToast(loc.text(es: "Sin coincidencias para reemplazar", en: "No matches to replace"), isError: true)
            return
        }

        let ranges = findMatchRanges
        let count = ranges.count
        tv.undoManager?.beginUndoGrouping()
        for range in ranges.reversed() {
            if range.location + range.length <= storage.length,
               tv.shouldChangeText(in: range, replacementString: replaceQuery) {
                storage.replaceCharacters(in: range, with: replaceQuery)
                tv.didChangeText()
            }
        }
        tv.undoManager?.endUndoGrouping()

        markDirtyAndSync()
        updateFindMatches(jumpToNearest: false)
        showToast(
            loc.text(
                es: "\(count) coincidencias reemplazadas",
                en: "Replaced \(count) matches"
            )
        )
    }

    // MARK: - Acciones de Formato Estilo Microsoft Office Word

    public func applyFontFamily(_ family: String) {
        guard let tv = textView, let storage = tv.textStorage else { return }
        let matched = PreviewFontFamily.matching(familyName: family)
        selectedFontFamily = matched
        let isCustomFamily = matched == .system
            && !family.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && family.lowercased() != "system"
            && family.lowercased() != "sistema"
        let resolvedFamilyLabel = isCustomFamily ? family.trimmingCharacters(in: .whitespacesAndNewlines) : matched.familyName
        selectedFontFamilyName = resolvedFamilyLabel

        func resolveFont(from currentFont: NSFont) -> NSFont {
            let traits = NSFontManager.shared.traits(of: currentFont)
            let isBoldTrait = traits.contains(.boldFontMask)
            let isItalicTrait = traits.contains(.italicFontMask)
            let size = currentFont.pointSize

            if isCustomFamily {
                return DOCXDocumentEngine.resolveNSFont(
                    family: resolvedFamilyLabel,
                    size: size,
                    bold: isBoldTrait,
                    italic: isItalicTrait
                )
            }

            var resolved: NSFont
            switch matched {
            case .system, .sfPro:
                resolved = NSFont.systemFont(ofSize: size, weight: isBoldTrait ? .bold : .regular)
            case .sfMono:
                resolved = NSFont.monospacedSystemFont(ofSize: size, weight: isBoldTrait ? .bold : .regular)
            default:
                return DOCXDocumentEngine.resolveNSFont(
                    family: matched.familyName,
                    size: size,
                    bold: isBoldTrait,
                    italic: isItalicTrait
                )
            }

            if isBoldTrait {
                resolved = NSFontManager.shared.convert(resolved, toHaveTrait: .boldFontMask)
            }
            if isItalicTrait {
                resolved = NSFontManager.shared.convert(resolved, toHaveTrait: .italicFontMask)
            }
            return resolved
        }

        // Aplica `.font` y `.docxOriginalFontFamily` en una ÚNICA transacción atómica de Undo
        let range = tv.selectedRange()
        if range.length > 0 {
            if tv.shouldChangeText(in: range, replacementString: nil) {
                storage.beginEditing()
                storage.enumerateAttribute(.font, in: range) { value, subRange, _ in
                    let base = (value as? NSFont) ?? NSFont.systemFont(ofSize: CGFloat(selectedFontSize))
                    storage.addAttributes([
                        .font: resolveFont(from: base),
                        .docxOriginalFontFamily: resolvedFamilyLabel
                    ], range: subRange)
                }
                storage.endEditing()
                tv.didChangeText()
            }
        } else {
            let base = (tv.typingAttributes[.font] as? NSFont) ?? NSFont.systemFont(ofSize: CGFloat(selectedFontSize))
            tv.typingAttributes[.font] = resolveFont(from: base)
            tv.typingAttributes[.docxOriginalFontFamily] = resolvedFamilyLabel
        }
        markDirtyAndSync()
    }

    public func applyFontSize(_ size: Double) {
        let clamped = min(max(size, 8), 64)
        selectedFontSize = clamped
        applyFontTransform { currentFont in
            NSFontManager.shared.convert(currentFont, toSize: CGFloat(clamped))
        }
    }

    public func stepFontSize(delta: Double) {
        if delta < 0 {
            applyFontSize(PreviewFontControls.previousSize(from: selectedFontSize, in: Self.fontSizes, minSize: 8))
        } else {
            applyFontSize(PreviewFontControls.nextSize(from: selectedFontSize, in: Self.fontSizes, maxSize: 64))
        }
    }

    public func toggleBold() {
        let enable = !isBold
        applyFontTransform { currentFont in
            enable
                ? NSFontManager.shared.convert(currentFont, toHaveTrait: .boldFontMask)
                : NSFontManager.shared.convert(currentFont, toNotHaveTrait: .boldFontMask)
        }
    }

    public func toggleItalic() {
        let enable = !isItalic
        applyFontTransform { currentFont in
            enable
                ? NSFontManager.shared.convert(currentFont, toHaveTrait: .italicFontMask)
                : NSFontManager.shared.convert(currentFont, toNotHaveTrait: .italicFontMask)
        }
    }

    public func toggleUnderline() {
        let next = isUnderline ? 0 : NSUnderlineStyle.single.rawValue
        applyAttribute(.underlineStyle, value: next)
    }

    public func toggleStrikethrough() {
        let next = isStrikethrough ? 0 : NSUnderlineStyle.single.rawValue
        applyAttribute(.strikethroughStyle, value: next)
    }

    public func toggleSuperscript() {
        let next = isSuperscript ? 0 : 1
        applyAttribute(.superscript, value: next)
    }

    public func toggleSubscript() {
        let next = isSubscript ? 0 : -1
        applyAttribute(.superscript, value: next)
    }

    public func applyTextColor(_ color: NSColor) {
        selectedTextColorHex = (color == NSColor.black || color == NSColor.textColor || color == NSColor.labelColor)
            ? nil
            : OfficeColorCodec.hexRGB(from: color)
        applyAttribute(.foregroundColor, value: color)
    }

    public func resetTextColorToAutomatic() {
        selectedTextColorHex = nil
        applyAttribute(.foregroundColor, value: NSColor.black)
    }

    public func applyHighlightColor(_ color: NSColor?, hex: String? = nil) {
        guard let tv = textView, let storage = tv.textStorage else { return }
        if let color {
            selectedHighlightHex = hex ?? OfficeColorCodec.hexRGB(from: color)
        } else {
            selectedHighlightHex = nil
        }

        let range = tv.selectedRange()
        if range.length > 0 {
            if tv.shouldChangeText(in: range, replacementString: nil) {
                storage.beginEditing()
                if let color {
                    storage.addAttribute(.backgroundColor, value: color, range: range)
                } else {
                    storage.removeAttribute(.backgroundColor, range: range)
                }
                storage.endEditing()
                tv.didChangeText()
            }
        } else {
            var typing = tv.typingAttributes
            if let color {
                typing[.backgroundColor] = color
            } else {
                typing.removeValue(forKey: .backgroundColor)
            }
            tv.typingAttributes = typing
        }
        markDirtyAndSync()
    }

    public func clearFormatting() {
        guard let tv = textView, let storage = tv.textStorage else { return }
        let range = tv.selectedRange()
        let baseFont = NSFont.systemFont(ofSize: 13)
        let basePara = NSMutableParagraphStyle()
        basePara.alignment = .left
        basePara.lineHeightMultiple = 1.15
        let defaultAttrs: [NSAttributedString.Key: Any] = [
            .font: baseFont,
            .foregroundColor: NSColor.black,
            .underlineStyle: 0,
            .strikethroughStyle: 0,
            .superscript: 0,
            .paragraphStyle: basePara
        ]
        if range.length > 0 {
            if tv.shouldChangeText(in: range, replacementString: nil) {
                storage.beginEditing()
                storage.removeAttribute(.backgroundColor, range: range)
                storage.removeAttribute(.docxOriginalFontFamily, range: range)
                storage.removeAttribute(.docxParagraphFillHex, range: range)
                storage.removeAttribute(.docxParagraphBorderBottomHex, range: range)
                storage.addAttributes(defaultAttrs, range: range)
                storage.endEditing()
                tv.didChangeText()
            }
        } else {
            tv.typingAttributes = defaultAttrs
        }
        markDirtyAndSync()
    }

    public func applyParagraphStyle(_ style: WordParagraphStyle) {
        guard let tv = textView, let storage = tv.textStorage else { return }
        currentParagraphStyle = style

        let existingPara = (effectiveAttributesForInspection(in: tv)[.paragraphStyle] as? NSParagraphStyle)
        let para = (existingPara?.mutableCopy() as? NSMutableParagraphStyle) ?? NSMutableParagraphStyle()
        para.headIndent = 0
        para.firstLineHeadIndent = 0
        para.paragraphSpacingBefore = 0
        para.paragraphSpacing = 4
        para.lineHeightMultiple = 1.15

        let font: NSFont
        var fgColor: NSColor = .black
        var bgColor: NSColor? = nil

        switch style {
        case .title:
            font = NSFont.systemFont(ofSize: 26, weight: .bold)
            para.paragraphSpacing = 10
        case .heading1:
            font = NSFont.systemFont(ofSize: 20, weight: .bold)
            para.paragraphSpacingBefore = 10
            para.paragraphSpacing = 6
        case .heading2:
            font = NSFont.systemFont(ofSize: 16, weight: .semibold)
            para.paragraphSpacingBefore = 8
            para.paragraphSpacing = 4
        case .heading3:
            font = NSFont.systemFont(ofSize: 14, weight: .semibold)
            para.paragraphSpacingBefore = 6
            para.paragraphSpacing = 3
        case .body:
            font = NSFont.systemFont(ofSize: 13, weight: .regular)
            para.paragraphSpacing = 4
        case .quote:
            let base = NSFont.systemFont(ofSize: 13, weight: .regular)
            font = NSFontManager.shared.convert(base, toHaveTrait: .italicFontMask)
            fgColor = NSColor(white: 0.32, alpha: 1.0)
            para.headIndent = 24
            para.firstLineHeadIndent = 24
            para.paragraphSpacing = 6
        case .code:
            font = NSFont(name: "Menlo", size: 11.5) ?? NSFont.monospacedSystemFont(ofSize: 11.5, weight: .regular)
            bgColor = NSColor(white: 0.94, alpha: 1.0)
            para.headIndent = 10
            para.firstLineHeadIndent = 10
            para.lineHeightMultiple = 1.2
        }

        var attrs: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: fgColor,
            .paragraphStyle: para,
            .superscript: 0
        ]
        let styleFontFamily: String? = (style == .code) ? "Menlo" : nil
        if let styleFontFamily {
            attrs[.docxOriginalFontFamily] = styleFontFamily
        }
        if let bgColor {
            attrs[.backgroundColor] = bgColor
        }

        let nsString = storage.string as NSString
        let sel = tv.selectedRange()
        let paraRange = nsString.paragraphRange(for: sel)

        if paraRange.length > 0 {
            if tv.shouldChangeText(in: paraRange, replacementString: nil) {
                storage.beginEditing()
                if bgColor == nil {
                    storage.removeAttribute(.backgroundColor, range: paraRange)
                }
                if styleFontFamily == nil {
                    storage.removeAttribute(.docxOriginalFontFamily, range: paraRange)
                }
                storage.addAttributes(attrs, range: paraRange)
                storage.endEditing()
                tv.didChangeText()
            }
        }

        var typing = tv.typingAttributes
        for (k, v) in attrs {
            typing[k] = v
        }
        if bgColor == nil {
            typing.removeValue(forKey: .backgroundColor)
        }
        if styleFontFamily == nil {
            typing.removeValue(forKey: .docxOriginalFontFamily)
        }
        tv.typingAttributes = typing
        markDirtyAndSync()
    }

    public func applyAlignment(_ target: NSTextAlignment) {
        guard let tv = textView, let storage = tv.textStorage else { return }
        alignment = target
        let nsString = storage.string as NSString
        let sel = tv.selectedRange()
        let paraRange = nsString.paragraphRange(for: sel)
        if paraRange.length > 0 {
            if tv.shouldChangeText(in: paraRange, replacementString: nil) {
                storage.beginEditing()
                storage.enumerateAttribute(.paragraphStyle, in: paraRange) { value, subRange, _ in
                    let mutable = ((value as? NSParagraphStyle)?.mutableCopy() as? NSMutableParagraphStyle) ?? NSMutableParagraphStyle()
                    mutable.alignment = target
                    storage.addAttribute(.paragraphStyle, value: mutable, range: subRange)
                }
                storage.endEditing()
                tv.didChangeText()
            }
        }
        let mutable = ((tv.typingAttributes[.paragraphStyle] as? NSParagraphStyle)?.mutableCopy() as? NSMutableParagraphStyle) ?? NSMutableParagraphStyle()
        mutable.alignment = target
        tv.typingAttributes[.paragraphStyle] = mutable
        markDirtyAndSync()
    }

    public func applyLineSpacing(_ multiple: Double) {
        guard let tv = textView, let storage = tv.textStorage else { return }
        lineSpacing = multiple
        let nsString = storage.string as NSString
        let sel = tv.selectedRange()
        let paraRange = nsString.paragraphRange(for: sel)
        if paraRange.length > 0 {
            if tv.shouldChangeText(in: paraRange, replacementString: nil) {
                storage.beginEditing()
                storage.enumerateAttribute(.paragraphStyle, in: paraRange) { value, subRange, _ in
                    let mutable = ((value as? NSParagraphStyle)?.mutableCopy() as? NSMutableParagraphStyle) ?? NSMutableParagraphStyle()
                    mutable.lineHeightMultiple = CGFloat(multiple)
                    storage.addAttribute(.paragraphStyle, value: mutable, range: subRange)
                }
                storage.endEditing()
                tv.didChangeText()
            }
        }
        let mutable = ((tv.typingAttributes[.paragraphStyle] as? NSParagraphStyle)?.mutableCopy() as? NSMutableParagraphStyle) ?? NSMutableParagraphStyle()
        mutable.lineHeightMultiple = CGFloat(multiple)
        tv.typingAttributes[.paragraphStyle] = mutable
        markDirtyAndSync()
    }

    public func insertList(numbered: Bool) {
        guard let tv = textView, let storage = tv.textStorage else { return }
        let nsString = storage.string as NSString
        let sel = tv.selectedRange()
        let paraRange = nsString.paragraphRange(for: sel)
        let chunk = nsString.substring(with: paraRange)

        // Si el párrafo está vacío, inserta el primer elemento directamente
        if chunk.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            let prefix = numbered ? "1. " : "• "
            if tv.shouldChangeText(in: sel, replacementString: prefix) {
                storage.replaceCharacters(in: sel, with: prefix)
                tv.didChangeText()
                markDirtyAndSync()
            }
            return
        }

        let lines = chunk.components(separatedBy: "\n")
        var counter = 1
        let transformed = lines.map { line -> String in
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.isEmpty { return line }

            let leadingSpaces = String(line.prefix { $0 == " " || $0 == "\t" })
            let body = String(line.dropFirst(leadingSpaces.count))

            let hasBullet = body.hasPrefix("• ")
            let strippedNumbered = Self.stripNumberedPrefix(from: body)
            let hasNumber = strippedNumbered != nil

            let nextPrefix = numbered ? "\(counter). " : "• "
            counter += 1

            if numbered {
                if hasNumber, let clean = strippedNumbered {
                    return leadingSpaces + clean
                }
                if hasBullet {
                    return leadingSpaces + nextPrefix + String(body.dropFirst(2))
                }
                return leadingSpaces + nextPrefix + body
            } else {
                if hasBullet {
                    return leadingSpaces + String(body.dropFirst(2))
                }
                if hasNumber, let clean = strippedNumbered {
                    return leadingSpaces + nextPrefix + clean
                }
                return leadingSpaces + nextPrefix + body
            }
        }.joined(separator: "\n")

        if tv.shouldChangeText(in: paraRange, replacementString: transformed) {
            storage.replaceCharacters(in: paraRange, with: transformed)
            tv.didChangeText()
            markDirtyAndSync()
        }
    }

    private static func stripNumberedPrefix(from text: String) -> String? {
        var idx = text.startIndex
        var sawDigit = false
        while idx < text.endIndex && text[idx].isNumber {
            sawDigit = true
            idx = text.index(after: idx)
        }
        guard sawDigit, idx < text.endIndex, text[idx] == "." else { return nil }
        let afterDot = text.index(after: idx)
        guard afterDot < text.endIndex, text[afterDot] == " " else { return nil }
        return String(text[text.index(after: afterDot)...])
    }

    public func adjustIndent(delta: CGFloat) {
        guard let tv = textView, let storage = tv.textStorage else { return }
        let nsString = storage.string as NSString
        let paraRange = nsString.paragraphRange(for: tv.selectedRange())
        if paraRange.length > 0 {
            if tv.shouldChangeText(in: paraRange, replacementString: nil) {
                storage.beginEditing()
                storage.enumerateAttribute(.paragraphStyle, in: paraRange) { value, subRange, _ in
                    let mutable = ((value as? NSParagraphStyle)?.mutableCopy() as? NSMutableParagraphStyle) ?? NSMutableParagraphStyle()
                    mutable.headIndent = max(0, mutable.headIndent + delta)
                    mutable.firstLineHeadIndent = max(0, mutable.firstLineHeadIndent + delta)
                    storage.addAttribute(.paragraphStyle, value: mutable, range: subRange)
                }
                storage.endEditing()
                tv.didChangeText()
            }
        }
        let mutable = ((tv.typingAttributes[.paragraphStyle] as? NSParagraphStyle)?.mutableCopy() as? NSMutableParagraphStyle) ?? NSMutableParagraphStyle()
        mutable.headIndent = max(0, mutable.headIndent + delta)
        mutable.firstLineHeadIndent = max(0, mutable.firstLineHeadIndent + delta)
        tv.typingAttributes[.paragraphStyle] = mutable
        markDirtyAndSync()
    }

    // MARK: - Transformación de Mayúsculas / Minúsculas (Conservando Formato)

    public func transformTextCase(_ mode: WordTextCaseTransform) {
        let loc = LocalizationManager.shared
        guard let tv = textView, let storage = tv.textStorage, storage.length > 0 else { return }

        var targetRange = tv.selectedRange()
        if targetRange.length == 0 {
            // Si no hay selección, aplica al párrafo donde está el cursor
            targetRange = (storage.string as NSString).paragraphRange(for: targetRange)
        }
        guard targetRange.length > 0 else {
            showToast(loc.text(es: "Seleccioná texto para transformar", en: "Select text to transform"), isError: true)
            return
        }

        let originalText = (storage.string as NSString).substring(with: targetRange)
        let transformedFull = Self.applyCaseTransform(originalText, mode: mode)
        guard tv.shouldChangeText(in: targetRange, replacementString: transformedFull) else { return }

        // Preserva atributos por subrango siempre que la longitud UTF-16 coincida; si no, conserva atributos base
        let originalSubAttr = storage.attributedSubstring(from: targetRange)
        let rebuilt = NSMutableAttributedString()
        var isFirstSentenceChar = true

        originalSubAttr.enumerateAttributes(in: NSRange(location: 0, length: originalSubAttr.length), options: []) { attrs, subRange, _ in
            let piece = (originalSubAttr.string as NSString).substring(with: subRange)
            let converted: String
            switch mode {
            case .uppercase:
                converted = piece.localizedUppercase
            case .lowercase:
                converted = piece.localizedLowercase
            case .titleCase:
                converted = piece.localizedCapitalized
            case .sentenceCase:
                converted = Self.sentenceCasePiece(piece, startOfSentence: &isFirstSentenceChar)
            }
            rebuilt.append(NSAttributedString(string: converted, attributes: attrs))
        }

        storage.beginEditing()
        storage.replaceCharacters(in: targetRange, with: rebuilt)
        storage.endEditing()
        tv.didChangeText()
        tv.setSelectedRange(NSRange(location: targetRange.location, length: rebuilt.length))
        markDirtyAndSync()
        showToast(mode.displayName)
    }

    private static func applyCaseTransform(_ text: String, mode: WordTextCaseTransform) -> String {
        switch mode {
        case .uppercase:
            return text.localizedUppercase
        case .lowercase:
            return text.localizedLowercase
        case .titleCase:
            return text.localizedCapitalized
        case .sentenceCase:
            var start = true
            return sentenceCasePiece(text, startOfSentence: &start)
        }
    }

    private static func sentenceCasePiece(_ text: String, startOfSentence: inout Bool) -> String {
        var result = ""
        result.reserveCapacity(text.count)
        for ch in text {
            if startOfSentence && ch.isLetter {
                result.append(String(ch).localizedUppercase)
                startOfSentence = false
            } else {
                result.append(String(ch).localizedLowercase)
                if ch == "." || ch == "!" || ch == "?" || ch == "\n" {
                    startOfSentence = true
                }
            }
        }
        return result
    }

    // MARK: - Inserciones Rápidas (Fecha y Hora, Línea Horizontal, Salto de Página, Tabla)

    public func insertDateTime() {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .short
        let stamp = formatter.string(from: Date())
        insertAttributedSnippet(NSAttributedString(string: stamp, attributes: textView?.typingAttributes ?? [.font: NSFont.systemFont(ofSize: 13), .foregroundColor: NSColor.black]))
    }

    public func insertHorizontalRule() {
        let para = NSMutableParagraphStyle()
        para.alignment = .center
        para.paragraphSpacingBefore = 6
        para.paragraphSpacing = 6

        let ruleAttrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 11),
            .foregroundColor: NSColor(white: 0.62, alpha: 1.0),
            .paragraphStyle: para
        ]
        let normalAttrs = textView?.typingAttributes ?? [.font: NSFont.systemFont(ofSize: 13), .foregroundColor: NSColor.black]

        let snippet = NSMutableAttributedString()
        snippet.append(NSAttributedString(string: "\n", attributes: normalAttrs))
        snippet.append(NSAttributedString(string: "────────────────────────────────────────\n", attributes: ruleAttrs))
        snippet.append(NSAttributedString(string: "", attributes: normalAttrs))
        insertAttributedSnippet(snippet)
    }

    public func insertPageBreak() {
        let normalAttrs = textView?.typingAttributes ?? [.font: NSFont.systemFont(ofSize: 13), .foregroundColor: NSColor.black]
        let snippet = NSAttributedString(string: "\n\u{0C}\n", attributes: normalAttrs)
        insertAttributedSnippet(snippet)
        let loc = LocalizationManager.shared
        showToast(loc.text(es: "Salto de página insertado", en: "Page break inserted"))
    }

    public func insertSimpleTable(rows: Int = 3, columns: Int = 3) {
        let loc = LocalizationManager.shared
        let table = NSTextTable()
        table.numberOfColumns = columns
        table.collapsesBorders = true
        table.hidesEmptyCells = false
        table.setContentWidth(100, type: .percentageValueType)

        let snippet = NSMutableAttributedString()
        let baseFont = NSFont.systemFont(ofSize: 12.5, weight: .regular)
        let headerFont = NSFont.systemFont(ofSize: 12.5, weight: .semibold)
        let normalPara = NSMutableParagraphStyle()
        normalPara.paragraphSpacing = 4

        snippet.append(NSAttributedString(string: "\n", attributes: [.font: baseFont, .foregroundColor: NSColor.black, .paragraphStyle: normalPara]))

        for row in 0..<rows {
            for col in 0..<columns {
                let block = NSTextTableBlock(
                    table: table,
                    startingRow: row,
                    rowSpan: 1,
                    startingColumn: col,
                    columnSpan: 1
                )
                block.setWidth(0.75, type: .absoluteValueType, for: .border)
                block.setBorderColor(NSColor(white: 0.78, alpha: 1.0))
                block.setWidth(7, type: .absoluteValueType, for: .padding, edge: .minX)
                block.setWidth(7, type: .absoluteValueType, for: .padding, edge: .maxX)
                block.setWidth(5, type: .absoluteValueType, for: .padding, edge: .minY)
                block.setWidth(5, type: .absoluteValueType, for: .padding, edge: .maxY)

                if row == 0 {
                    block.backgroundColor = NSColor(srgbRed: 0.12, green: 0.45, blue: 0.92, alpha: 0.10)
                }

                let cellPara = NSMutableParagraphStyle()
                cellPara.textBlocks = [block]
                cellPara.lineHeightMultiple = 1.1

                let cellText: String
                if row == 0 {
                    cellText = loc.text(es: "Columna \(col + 1)\n", en: "Column \(col + 1)\n")
                } else {
                    cellText = loc.text(es: "Dato \(row)-\(col + 1)\n", en: "Cell \(row)-\(col + 1)\n")
                }

                let cellAttrs: [NSAttributedString.Key: Any] = [
                    .font: row == 0 ? headerFont : baseFont,
                    .foregroundColor: NSColor.black,
                    .paragraphStyle: cellPara
                ]
                snippet.append(NSAttributedString(string: cellText, attributes: cellAttrs))
            }
        }

        snippet.append(NSAttributedString(string: "\n", attributes: [
            .font: baseFont,
            .foregroundColor: NSColor.black,
            .paragraphStyle: normalPara
        ]))

        insertAttributedSnippet(snippet)
        showToast(loc.text(es: "Tabla \(rows)×\(columns) insertada", en: "\(rows)×\(columns) table inserted"))
    }

    private func insertAttributedSnippet(_ snippet: NSAttributedString) {
        guard let tv = textView, let storage = tv.textStorage else { return }
        let range = tv.selectedRange()
        guard tv.shouldChangeText(in: range, replacementString: snippet.string) else { return }
        storage.beginEditing()
        storage.replaceCharacters(in: range, with: snippet)
        storage.endEditing()
        tv.didChangeText()
        let endPos = min(range.location + snippet.length, storage.length)
        tv.setSelectedRange(NSRange(location: endPos, length: 0))
        tv.scrollRangeToVisible(NSRange(location: endPos, length: 0))
        markDirtyAndSync()
    }

    // MARK: - Guardado Nativo (.docx / .rtf / .odt), Exportación e Impresión

    /// Guarda el documento vivo (`textView` o copia viva en memoria). Nunca retorna silenciosamente sin escribir.
    public func save(to url: URL) throws {
        guard let attrStr = currentAttributedString() else {
            throw WordEditorError.documentNotLoaded
        }
        let ext = url.pathExtension.lowercased()

        // Usa el escritor OOXML de alta fidelidad para .docx (conservando tema, márgenes, tablas e imágenes)
        if ext == "docx" || (ext != "rtf" && ext != "odt") {
            try DOCXDocumentEngine.save(
                attributedString: attrStr,
                pageLayout: pageLayout,
                themeFonts: themeFonts,
                sourceURL: sourceArchiveURL,
                to: url
            )
            if url.standardizedFileURL == loadedFileURL?.standardizedFileURL {
                sourceArchiveURL = url
            }
            return
        }

        let fullRange = NSRange(location: 0, length: attrStr.length)
        let docType: NSAttributedString.DocumentType = (ext == "rtf") ? .rtf : .openDocument
        let data = try attrStr.data(from: fullRange, documentAttributes: [.documentType: docType])
        try data.write(to: url, options: .atomic)
    }

    public func export(format: WordExportFormat, to url: URL) throws {
        guard let attrStr = currentAttributedString() else {
            throw WordEditorError.documentNotLoaded
        }

        switch format {
        case .pdf:
            try exportPDF(attrStr, to: url)
        case .html:
            let fullRange = NSRange(location: 0, length: attrStr.length)
            let data = try attrStr.data(
                from: fullRange,
                documentAttributes: [
                    .documentType: NSAttributedString.DocumentType.html,
                    .characterEncoding: String.Encoding.utf8.rawValue
                ]
            )
            try data.write(to: url, options: .atomic)
        case .markdown:
            let md = Self.attributedStringToMarkdown(attrStr)
            try Data(md.utf8).write(to: url, options: .atomic)
        case .plainText:
            try Data(attrStr.string.utf8).write(to: url, options: .atomic)
        }
    }

    private func exportPDF(_ attrStr: NSAttributedString, to url: URL) throws {
        let printInfo = Self.makeStandardPrintInfo(for: pageLayout)
        let printableView = Self.makePrintableTextView(for: attrStr, printInfo: printInfo)

        let pdfData = NSMutableData()
        let operation = NSPrintOperation.pdfOperation(
            with: printableView,
            inside: printableView.bounds,
            to: pdfData,
            printInfo: printInfo
        )
        operation.showsPrintPanel = false
        operation.showsProgressPanel = false

        guard operation.run(), pdfData.length > 0 else {
            throw WordEditorError.exportFailed
        }
        try (pdfData as Data).write(to: url, options: .atomic)
    }

    public func printDocument() {
        let loc = LocalizationManager.shared
        guard let attrStr = currentAttributedString() else {
            showToast(loc.text(es: "El documento todavía no está listo para imprimir", en: "Document is not ready to print"), isError: true)
            return
        }

        let printInfo = Self.makeStandardPrintInfo(for: pageLayout)
        let printableView = Self.makePrintableTextView(for: attrStr, printInfo: printInfo)
        let operation = NSPrintOperation(view: printableView, printInfo: printInfo)
        operation.showsPrintPanel = true
        operation.showsProgressPanel = true

        if let window = textView?.window ?? NSApp.keyWindow {
            operation.runModal(for: window, delegate: nil, didRun: nil, contextInfo: nil)
        } else {
            operation.run()
        }
    }

    private static func makeStandardPrintInfo(for layout: DOCXPageLayout = .standardLetter) -> NSPrintInfo {
        let printInfo = (NSPrintInfo.shared.copy() as? NSPrintInfo) ?? NSPrintInfo()
        printInfo.paperSize = NSSize(width: layout.pageWidthPt, height: layout.pageHeightPt)
        printInfo.orientation = layout.isLandscape ? .landscape : .portrait
        printInfo.topMargin = layout.marginTopPt
        printInfo.bottomMargin = layout.marginBottomPt
        printInfo.leftMargin = layout.marginLeftPt
        printInfo.rightMargin = layout.marginRightPt
        printInfo.horizontalPagination = .fit
        printInfo.verticalPagination = .automatic
        printInfo.isHorizontallyCentered = false
        printInfo.isVerticallyCentered = false
        return printInfo
    }

    private static func makePrintableTextView(for attrStr: NSAttributedString, printInfo: NSPrintInfo) -> NSTextView {
        let printableWidth = max(240, printInfo.paperSize.width - printInfo.leftMargin - printInfo.rightMargin)
        let textStorage = NSTextStorage(attributedString: attrStr)
        let layoutManager = NSLayoutManager()
        textStorage.addLayoutManager(layoutManager)
        let textContainer = NSTextContainer(containerSize: NSSize(width: printableWidth, height: CGFloat.greatestFiniteMagnitude))
        textContainer.widthTracksTextView = true
        layoutManager.addTextContainer(textContainer)

        let view = NSTextView(frame: NSRect(x: 0, y: 0, width: printableWidth, height: 800), textContainer: textContainer)
        // Fuerza apariencia clara para que texto dinámico (NSColor.textColor) salga en negro sobre papel blanco incluso en modo oscuro
        view.appearance = NSAppearance(named: .aqua)
        view.drawsBackground = true
        view.backgroundColor = .white
        view.isVerticallyResizable = true
        view.isHorizontallyResizable = false
        view.textContainerInset = .zero
        layoutManager.ensureLayout(for: textContainer)
        view.sizeToFit()
        return view
    }

    // MARK: - Conversión Limpia de NSAttributedString a Markdown

    public static func attributedStringToMarkdown(_ attrStr: NSAttributedString) -> String {
        let fullText = attrStr.string as NSString
        guard fullText.length > 0 else { return "" }

        var outputLines: [String] = []
        var location = 0

        while location < fullText.length {
            let paraRange = fullText.paragraphRange(for: NSRange(location: location, length: 0))
            let rawPara = fullText.substring(with: paraRange)
            let trimmedNewlines = rawPara.trimmingCharacters(in: CharacterSet.newlines)
            location = paraRange.location + paraRange.length

            if trimmedNewlines.isEmpty {
                outputLines.append("")
                continue
            }

            if trimmedNewlines.contains("\u{0C}") {
                outputLines.append("---")
                continue
            }

            if trimmedNewlines.allSatisfy({ $0 == "─" || $0 == "-" || $0 == "—" || $0 == " " }) && trimmedNewlines.count >= 5 {
                outputLines.append("---")
                continue
            }

            // Determina estilo principal del párrafo a partir del primer carácter visible
            let effectiveLength = max(0, paraRange.length - (rawPara.hasSuffix("\n") ? 1 : 0))
            let contentRange = NSRange(location: paraRange.location, length: effectiveLength)
            guard contentRange.length > 0 else {
                outputLines.append("")
                continue
            }

            let firstAttrs = attrStr.attributes(at: contentRange.location, effectiveRange: nil)
            let firstFont = firstAttrs[.font] as? NSFont
            let firstSize = Double(firstFont?.pointSize ?? 13)
            let firstTraits = firstFont.map { NSFontManager.shared.traits(of: $0) } ?? []
            let firstIsBold = firstTraits.contains(.boldFontMask)
            let firstIsItalic = firstTraits.contains(.italicFontMask)
            let firstIsMono = firstFont?.fontDescriptor.symbolicTraits.contains(.monoSpace) ?? false
            let paraStyle = firstAttrs[.paragraphStyle] as? NSParagraphStyle
            let indent = paraStyle?.headIndent ?? 0

            // Código de bloque
            if firstIsMono && firstSize <= 13 && firstAttrs[.backgroundColor] != nil {
                outputLines.append("```")
                outputLines.append(trimmedNewlines)
                outputLines.append("```")
                continue
            }

            // Encabezados
            if firstIsBold && firstSize >= 24 {
                outputLines.append("# \(trimmedNewlines)")
                continue
            } else if firstIsBold && firstSize >= 18.5 {
                outputLines.append("## \(trimmedNewlines)")
                continue
            } else if firstIsBold && firstSize >= 15 {
                outputLines.append("### \(trimmedNewlines)")
                continue
            } else if firstIsBold && firstSize >= 13.5 && trimmedNewlines.count <= 90 {
                outputLines.append("#### \(trimmedNewlines)")
                continue
            }

            // Construcción inline conservando negrita, cursiva, tachado y código inline
            var inline = ""
            attrStr.enumerateAttributes(in: contentRange, options: []) { attrs, subRange, _ in
                let segment = fullText.substring(with: subRange)
                guard !segment.isEmpty else { return }
                let trimmedSeg = segment.trimmingCharacters(in: .whitespaces)
                if trimmedSeg.isEmpty {
                    inline.append(segment)
                    return
                }

                let leadingWS = String(segment.prefix { $0.isWhitespace })
                let trailingWS = String(segment.reversed().prefix { $0.isWhitespace }.reversed())
                let core = String(segment.dropFirst(leadingWS.count).dropLast(trailingWS.count))

                let f = attrs[.font] as? NSFont
                let t = f.map { NSFontManager.shared.traits(of: $0) } ?? []
                let b = t.contains(.boldFontMask)
                let i = t.contains(.italicFontMask)
                let s = ((attrs[.strikethroughStyle] as? Int) ?? 0) != 0
                let mono = f?.fontDescriptor.symbolicTraits.contains(.monoSpace) ?? false

                var formatted = core
                if mono {
                    formatted = "`\(formatted)`"
                } else if b && i {
                    formatted = "***\(formatted)***"
                } else if b {
                    formatted = "**\(formatted)**"
                } else if i && !(firstIsItalic && indent >= 16) {
                    formatted = "*\(formatted)*"
                }
                if s {
                    formatted = "~~\(formatted)~~"
                }

                inline.append(leadingWS + formatted + trailingWS)
            }

            if inline.hasPrefix("• ") {
                outputLines.append("- " + String(inline.dropFirst(2)))
            } else if firstIsItalic && indent >= 16 {
                outputLines.append("> " + inline)
            } else {
                outputLines.append(inline)
            }
        }

        return outputLines.joined(separator: "\n")
    }

    // MARK: - Notificaciones / Toasts

    public func showToast(_ message: String, isError: Bool = false) {
        statusToast = message
        statusToastIsError = isError
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(3.0))
            if statusToast == message {
                statusToast = nil
                statusToastIsError = false
            }
        }
    }

    // MARK: - Helpers Privados

    private func applyFontTransform(_ transform: (NSFont) -> NSFont) {
        guard let tv = textView, let storage = tv.textStorage else { return }
        let range = tv.selectedRange()
        if range.length > 0 {
            if tv.shouldChangeText(in: range, replacementString: nil) {
                storage.beginEditing()
                storage.enumerateAttribute(.font, in: range) { value, subRange, _ in
                    let base = (value as? NSFont) ?? NSFont.systemFont(ofSize: CGFloat(selectedFontSize))
                    storage.addAttribute(.font, value: transform(base), range: subRange)
                }
                storage.endEditing()
                tv.didChangeText()
            }
        } else {
            let base = (tv.typingAttributes[.font] as? NSFont) ?? NSFont.systemFont(ofSize: CGFloat(selectedFontSize))
            tv.typingAttributes[.font] = transform(base)
        }
        markDirtyAndSync()
    }

    private func applyAttribute(_ key: NSAttributedString.Key, value: Any) {
        guard let tv = textView, let storage = tv.textStorage else { return }
        let range = tv.selectedRange()
        if range.length > 0 {
            if tv.shouldChangeText(in: range, replacementString: nil) {
                storage.beginEditing()
                storage.addAttribute(key, value: value, range: range)
                storage.endEditing()
                tv.didChangeText()
            }
        } else {
            tv.typingAttributes[key] = value
        }
        markDirtyAndSync()
    }

    private func markDirtyAndSync() {
        hasUnsavedChanges = true
        syncFromSelection()
    }
}

// MARK: - Envoltorio NSViewRepresentable sobre NSTextView con Zoom y Vista de Página

private struct WordRichTextEditorRepresentable: NSViewRepresentable {
    let fileURL: URL
    let controller: WordEditorController
    let zoomPercent: Int
    let isPageView: Bool
    let isSpellCheckEnabled: Bool
    let pageLayout: DOCXPageLayout

    func makeCoordinator() -> Coordinator {
        Coordinator(controller: controller, fileURL: fileURL)
    }

    func makeNSView(context: Context) -> NSScrollView {
        let scrollView = NSScrollView()
        scrollView.hasVerticalScroller = true
        scrollView.hasHorizontalScroller = false
        scrollView.autohidesScrollers = true
        scrollView.drawsBackground = true
        scrollView.backgroundColor = isPageView ? WordCanvasTextView.deskBackdropColor() : NSColor.white
        scrollView.allowsMagnification = true
        scrollView.minMagnification = CGFloat(WordEditorController.minZoom) / 100.0
        scrollView.maxMagnification = CGFloat(WordEditorController.maxZoom) / 100.0
        scrollView.postsFrameChangedNotifications = true

        let initialSize = NSSize(width: max(480, pageLayout.pageWidthPt), height: max(500, pageLayout.pageHeightPt))
        let textStorage = NSTextStorage()
        let layoutManager = NSLayoutManager()
        textStorage.addLayoutManager(layoutManager)
        let textContainer = NSTextContainer(containerSize: NSSize(width: initialSize.width, height: CGFloat.greatestFiniteMagnitude))
        textContainer.widthTracksTextView = true
        layoutManager.addTextContainer(textContainer)

        let textView = WordCanvasTextView(frame: NSRect(origin: .zero, size: initialSize), textContainer: textContainer)
        textView.wordController = controller
        textView.isPageView = isPageView
        textView.pageLayout = pageLayout
        textView.delegate = context.coordinator
        textView.minSize = NSSize(width: 0, height: 0)
        textView.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        textView.isVerticallyResizable = true
        textView.isHorizontallyResizable = false
        textView.autoresizingMask = [.width]
        textView.isEditable = true
        textView.isSelectable = true
        textView.isRichText = true
        textView.importsGraphics = true
        textView.allowsUndo = true
        textView.usesFindBar = false
        textView.isAutomaticQuoteSubstitutionEnabled = false
        textView.isContinuousSpellCheckingEnabled = isSpellCheckEnabled
        textView.isGrammarCheckingEnabled = isSpellCheckEnabled
        // Hoja blanca estilo Microsoft Word: fuerza apariencia clara (.aqua) con tinta y cursor negros incluso en Dark Mode
        textView.appearance = NSAppearance(named: .aqua)
        textView.backgroundColor = NSColor.white
        textView.insertionPointColor = NSColor.black
        textView.textColor = NSColor.black
        textView.drawsBackground = true
        textView.typingAttributes[.foregroundColor] = NSColor.black

        // Restaura siempre desde el estado vivo en memoria para conservar cambios al alternar Editor <-> Vista original
        if controller.loadedFileURL == fileURL, let liveContent = controller.liveAttributedString {
            textStorage.setAttributedString(liveContent)
            if liveContent.length > 0 {
                textView.typingAttributes = liveContent.attributes(at: 0, effectiveRange: nil)
            }
        }

        scrollView.documentView = textView
        controller.scrollView = scrollView
        controller.textView = textView

        // Restaura zoom, márgenes de página y posición del cursor
        scrollView.magnification = CGFloat(zoomPercent) / 100.0
        let maxLen = textStorage.length
        let savedSel = controller.savedSelection
        let safeLoc = min(max(0, savedSel.location), maxLen)
        let safeLen = min(max(0, savedSel.length), maxLen - safeLoc)
        textView.setSelectedRange(NSRange(location: safeLoc, length: safeLen))

        context.coordinator.installObservers(on: scrollView)

        DispatchQueue.main.async {
            controller.applyZoomToScrollView()
            controller.updatePageMargins()
            controller.syncFromSelection()
        }

        return scrollView
    }

    func updateNSView(_ nsView: NSScrollView, context: Context) {
        if let textView = nsView.documentView as? NSTextView {
            if controller.textView !== textView {
                controller.textView = textView
            }
            if controller.scrollView !== nsView {
                controller.scrollView = nsView
            }
            if textView.isContinuousSpellCheckingEnabled != isSpellCheckEnabled {
                textView.isContinuousSpellCheckingEnabled = isSpellCheckEnabled
                textView.isGrammarCheckingEnabled = isSpellCheckEnabled
            }
        }

        let targetZoom = CGFloat(zoomPercent) / 100.0
        if abs(nsView.magnification - targetZoom) > 0.005 {
            nsView.magnification = targetZoom
        }
        controller.updatePageMargins()
    }

    static func dismantleNSView(_ nsView: NSScrollView, coordinator: Coordinator) {
        coordinator.removeObservers()
        if let tv = nsView.documentView as? NSTextView,
           coordinator.controller.textView === tv,
           coordinator.controller.loadedFileURL == coordinator.fileURL {
            coordinator.controller.captureLiveSnapshot()
            coordinator.controller.textView = nil
            if coordinator.controller.scrollView === nsView {
                coordinator.controller.scrollView = nil
            }
        }
    }

    @MainActor
    final class Coordinator: NSObject, NSTextViewDelegate {
        let controller: WordEditorController
        let fileURL: URL
        private var observerTokens: [NSObjectProtocol] = []

        init(controller: WordEditorController, fileURL: URL) {
            self.controller = controller
            self.fileURL = fileURL
        }

        func installObservers(on scrollView: NSScrollView) {
            removeObservers()
            let nc = NotificationCenter.default

            let frameToken = nc.addObserver(
                forName: NSView.frameDidChangeNotification,
                object: scrollView,
                queue: .main
            ) { [weak controller] _ in
                Task { @MainActor in
                    controller?.updatePageMargins()
                }
            }

            let magnifyToken = nc.addObserver(
                forName: NSScrollView.didEndLiveMagnifyNotification,
                object: scrollView,
                queue: .main
            ) { [weak controller, weak scrollView] _ in
                Task { @MainActor in
                    guard let controller, let scrollView else { return }
                    let pct = Int((scrollView.magnification * 100.0).rounded())
                    let clamped = min(max(pct, WordEditorController.minZoom), WordEditorController.maxZoom)
                    if controller.zoomPercent != clamped {
                        controller.zoomPercent = clamped
                    }
                    controller.updatePageMargins()
                }
            }

            observerTokens = [frameToken, magnifyToken]
        }

        func removeObservers() {
            let nc = NotificationCenter.default
            for token in observerTokens {
                nc.removeObserver(token)
            }
            observerTokens.removeAll()
        }

        func textDidChange(_ notification: Notification) {
            controller.hasUnsavedChanges = true
            controller.syncFromSelection()
            if !controller.findQuery.isEmpty {
                controller.updateFindMatches(jumpToNearest: false)
            }
        }

        func textViewDidChangeSelection(_ notification: Notification) {
            controller.syncFromSelection()
        }
    }
}

// MARK: - Vista Principal de Microsoft Word (.docx / .doc / .rtf / .odt)

public struct OfficeWordPreviewView: View {
    public let fileURL: URL

    @Bindable private var loc = LocalizationManager.shared
    @Bindable private var officePrefs = OfficePreferences.shared
    @ViewState private var controller = WordEditorController()
    @ViewState private var isLoading: Bool = true
    @ViewState private var loadError: String? = nil
    @ViewState private var showOriginalQuickLook: Bool = false
    @ViewState private var isFormatBarExpanded: Bool = true
    @ViewState private var isFindBarVisible: Bool = false
    @ViewState private var isStatsPopoverPresented: Bool = false
    @ViewState private var qlRefreshToken: Int = 0

    public init(fileURL: URL) {
        self.fileURL = fileURL
        _showOriginalQuickLook = ViewState(initialValue: OfficePreferences.shared.shouldOpenInOriginalView)
    }

    private var effectiveShowOriginal: Bool {
        !officePrefs.isOfficeEditingEnabled || showOriginalQuickLook
    }

    private var isEditorInteractive: Bool {
        !effectiveShowOriginal
            && !isLoading
            && loadError == nil
            && controller.hasLiveDocument
            && controller.loadedFileURL == fileURL
    }

    /// Verdadero cuando el documento está listo y la edición está habilitada (permite pasar sin fricción desde Vista original al Editor).
    private var canSwitchToEditor: Bool {
        officePrefs.isOfficeEditingEnabled
            && !isLoading
            && loadError == nil
            && controller.hasLiveDocument
            && controller.loadedFileURL == fileURL
    }

    /// Evita falsos guardados: solo permite guardar directo cuando hay documento vivo y editable
    /// (en Vista original solo si existen cambios pendientes capturados en memoria).
    private var canSaveDirectly: Bool {
        guard canSwitchToEditor else {
            return false
        }
        if effectiveShowOriginal {
            return controller.hasUnsavedChanges
        }
        return true
    }

    private var canExportOrCopy: Bool {
        !isLoading && loadError == nil && controller.hasLiveDocument && controller.loadedFileURL == fileURL
    }

    private var formatBarBinding: Binding<Bool> {
        Binding(
            get: { !effectiveShowOriginal && isFormatBarExpanded },
            set: { wantExpanded in
                if wantExpanded && showOriginalQuickLook && officePrefs.isOfficeEditingEnabled {
                    showOriginalQuickLook = false
                    isFormatBarExpanded = true
                } else {
                    isFormatBarExpanded = wantExpanded
                }
            }
        )
    }

    private func switchToEditorAndApplyImmediate(_ action: () -> Void) {
        guard canSwitchToEditor else { return }
        if showOriginalQuickLook {
            showOriginalQuickLook = false
        }
        action()
    }

    private func performInEditor(_ action: @escaping @MainActor () -> Void) {
        if isEditorInteractive {
            action()
            return
        }
        guard canSwitchToEditor else { return }
        showOriginalQuickLook = false
        Task { @MainActor in
            await Task.yield()
            action()
        }
    }

    public var body: some View {
        VStack(spacing: 0) {
            unifiedRibbon

            if isEditorInteractive && isFindBarVisible {
                inlineFindAndReplaceBar
                Divider()
            }

            documentCanvas

            unifiedStatusFooter
        }
        .background(Color(nsColor: .windowBackgroundColor))
        .task(id: fileURL) {
            await loadWordDocument()
        }
        .onChange(of: showOriginalQuickLook) { _, nowOriginal in
            if nowOriginal {
                controller.captureLiveSnapshot()
                isFindBarVisible = false
            }
        }
        .background {
            Group {
                Button("") {
                    if canSaveDirectly {
                        saveDocument()
                    }
                }
                .keyboardShortcut("s", modifiers: [.command])

                Button("") {
                    saveDocumentCopy()
                }
                .keyboardShortcut("s", modifiers: [.command, .shift])

                Button("") {
                    triggerFindShortcut()
                }
                .keyboardShortcut("f", modifiers: [.command])

                Button("") {
                    controller.printDocument()
                }
                .keyboardShortcut("p", modifiers: [.command])

                Button("") {
                    switchToEditorAndApplyImmediate { controller.zoomIn() }
                }
                .keyboardShortcut("+", modifiers: [.command])

                Button("") {
                    switchToEditorAndApplyImmediate { controller.zoomIn() }
                }
                .keyboardShortcut("=", modifiers: [.command])

                Button("") {
                    switchToEditorAndApplyImmediate { controller.zoomOut() }
                }
                .keyboardShortcut("-", modifiers: [.command])

                Button("") {
                    switchToEditorAndApplyImmediate { controller.resetZoom() }
                }
                .keyboardShortcut("0", modifiers: [.command])
            }
            .opacity(0)
            .frame(width: 0, height: 0)
            .allowsHitTesting(false)
        }
    }

    // MARK: - Cinta Unificada (Máx. 2 Filas: Principal + Formato Office Colapsable)

    @ViewBuilder
    private var unifiedRibbon: some View {
        if !officePrefs.isOfficeEditingEnabled {
            PreviewRibbonContainer(accentColor: PreviewRibbonPalette.wordAccent) {
                primaryToolbarRow
            }
        } else {
            PreviewRibbonContainer(
                accentColor: PreviewRibbonPalette.wordAccent,
                isSecondaryExpanded: formatBarBinding,
                secondaryToggleTitle: loc.text(es: "Formato", en: "Format")
            ) {
                primaryToolbarRow
            } secondary: {
                officeFormatToolbarRow
            }
        }
    }

    @ViewBuilder
    private var primaryToolbarRow: some View {
        // 1. Grupo unificado de Guardado: Guardar (⌘S) + Guardar como… (⇧⌘S)
        PreviewSaveActionGroup(
            isDirty: controller.hasUnsavedChanges,
            isSaveDisabled: !canSaveDirectly,
            isSaveAsDisabled: isLoading,
            prominentOnlyWhenDirty: effectiveShowOriginal,
            saveHelp: effectiveShowOriginal && !controller.hasUnsavedChanges
                ? loc.text(
                    es: "Cambiá al Editor para modificar y guardar este documento",
                    en: "Switch to Editor to modify and save this document"
                )
                : loc.text(es: "Guardar documento (⌘S)", en: "Save document (⌘S)"),
            accentColor: PreviewRibbonPalette.wordAccent,
            onSave: { saveDocument() },
            onSaveAs: { saveDocumentCopy() }
        )

        PreviewRibbonDivider()

        // 2. Historial (Deshacer / Rehacer)
        HStack(spacing: PreviewRibbonPalette.groupSpacing) {
            PreviewRibbonIconButton(
                "arrow.uturn.backward",
                accentColor: PreviewRibbonPalette.wordAccent,
                help: loc.text(es: "Deshacer (⌘Z)", en: "Undo (⌘Z)"),
                disabled: !isEditorInteractive || !controller.canUndo
            ) {
                controller.undo()
            }

            PreviewRibbonIconButton(
                "arrow.uturn.forward",
                accentColor: PreviewRibbonPalette.wordAccent,
                help: loc.text(es: "Rehacer (⇧⌘Z)", en: "Redo (⇧⌘Z)"),
                disabled: !isEditorInteractive || !controller.canRedo
            ) {
                controller.redo()
            }
        }

        PreviewRibbonDivider()

        // 3. Menú unificado de Copiado
        PreviewCopyActionMenu(disabled: isLoading) {
            Button {
                controller.copyRichText(onlySelectionIfPresent: true)
            } label: {
                Label(
                    loc.text(es: "Copiar selección o todo (enriquecido)", en: "Copy Selection / All (Rich Text)"),
                    systemImage: "doc.on.doc"
                )
            }
            .disabled(!canExportOrCopy)

            Button {
                controller.copyPlainText()
            } label: {
                Label(
                    loc.text(es: "Copiar como texto plano", en: "Copy Plain Text"),
                    systemImage: "doc.plaintext"
                )
            }
            .disabled(!canExportOrCopy)

            Button {
                controller.copyAsMarkdown()
            } label: {
                Label(
                    loc.text(es: "Copiar como Markdown", en: "Copy as Markdown"),
                    systemImage: "number.square"
                )
            }
            .disabled(!canExportOrCopy)

            Divider()

            Button {
                controller.copyFilePath(fileURL)
            } label: {
                Label(
                    loc.text(es: "Copiar ruta del archivo", en: "Copy File Path"),
                    systemImage: "link"
                )
            }
        }

        PreviewRibbonDivider()

        // 4. Zoom unificado (50%–250%, 100% reset; desde Original cambia automáticamente al Editor)
        PreviewZoomControls(
            zoomPercent: controller.zoomPercent,
            presets: WordEditorController.zoomPresets,
            minZoom: WordEditorController.minZoom,
            maxZoom: WordEditorController.maxZoom,
            onZoomOut: { switchToEditorAndApplyImmediate { controller.zoomOut() } },
            onZoomIn: { switchToEditorAndApplyImmediate { controller.zoomIn() } },
            onSelectZoom: { pct in switchToEditorAndApplyImmediate { controller.setZoom(pct) } },
            onFit: { switchToEditorAndApplyImmediate { controller.resetZoom() } }
        )
        .disabled(!canSwitchToEditor)
        .opacity(canSwitchToEditor ? 1.0 : 0.42)

        PreviewRibbonDivider()

        // 5. Buscar y reemplazar + Vista de página + Estadísticas
        HStack(spacing: PreviewRibbonPalette.groupSpacing) {
            PreviewRibbonToggleButton(
                "magnifyingglass",
                isOn: isFindBarVisible && isEditorInteractive,
                accentColor: PreviewRibbonPalette.wordAccent,
                help: loc.text(es: "Buscar y reemplazar (⌘F)", en: "Find & Replace (⌘F)"),
                disabled: !canSwitchToEditor
            ) {
                toggleFindBar()
            }

            PreviewRibbonToggleButton(
                controller.isPageView ? "doc.text" : "arrow.left.and.right.square",
                isOn: controller.isPageView && !effectiveShowOriginal,
                accentColor: PreviewRibbonPalette.wordAccent,
                help: controller.isPageView
                    ? loc.text(es: "Vista de página (clic para Ancho completo)", en: "Page View (click for Full Width)")
                    : loc.text(es: "Ancho completo (clic para Vista de página)", en: "Full Width (click for Page View)"),
                disabled: !canSwitchToEditor
            ) {
                switchToEditorAndApplyImmediate { controller.togglePageView() }
            }

            PreviewRibbonIconButton(
                "chart.bar.doc.horizontal",
                active: isStatsPopoverPresented,
                accentColor: PreviewRibbonPalette.wordAccent,
                help: loc.text(es: "Estadísticas del documento", en: "Document statistics"),
                disabled: !canExportOrCopy
            ) {
                controller.updateWordAndCharCount()
                isStatsPopoverPresented.toggle()
            }
            .popover(isPresented: $isStatsPopoverPresented, arrowEdge: .bottom) {
                documentStatsPopover
            }
        }

        PreviewRibbonDivider()

        // 6. Selector compacto Editor / Vista original integrado en Fila 1
        if officePrefs.isOfficeEditingEnabled {
            HStack(spacing: PreviewRibbonPalette.groupSpacing) {
                PreviewRibbonPillButton(
                    loc.text(es: "Editor", en: "Editor"),
                    systemName: "square.and.pencil",
                    variant: !showOriginalQuickLook ? .active : .standard,
                    accentColor: PreviewRibbonPalette.wordAccent,
                    badgeDot: showOriginalQuickLook && controller.hasUnsavedChanges ? PreviewRibbonPalette.dirtyIndicatorColor : nil,
                    help: loc.text(es: "Editar documento con herramientas de Word", en: "Edit document with Word tools")
                ) {
                    showOriginalQuickLook = false
                }

                PreviewRibbonPillButton(
                    loc.text(es: "Original", en: "Original"),
                    systemName: "eye",
                    variant: showOriginalQuickLook ? .active : .standard,
                    accentColor: PreviewRibbonPalette.wordAccent,
                    help: loc.text(es: "Ver diseño original con Quick Look", en: "View original layout with Quick Look")
                ) {
                    controller.captureLiveSnapshot()
                    showOriginalQuickLook = true
                }
            }
        } else {
            Text(loc.text(es: "Solo lectura", en: "Read-Only"))
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 8)
                .frame(height: PreviewRibbonPalette.controlHeight)
                .background(PreviewRibbonPalette.controlFill, in: RoundedRectangle(cornerRadius: PreviewRibbonPalette.cornerRadius, style: .continuous))
        }

        PreviewRibbonDivider()

        // 7. Menú categorizado «Herramientas» (Portapapeles avanzado, Insertar, Mayúsculas, Revisión, Exportar, Imprimir)
        PreviewMoreToolsMenu(disabled: isLoading) {
            Section(loc.text(es: "Edición y portapapeles", en: "Edit & Clipboard")) {
                Button {
                    performInEditor { controller.cut() }
                } label: {
                    Label(loc.text(es: "Cortar (⌘X)", en: "Cut (⌘X)"), systemImage: "scissors")
                }
                .disabled(!canSwitchToEditor)

                Button {
                    performInEditor { controller.pasteRich() }
                } label: {
                    Label(loc.text(es: "Pegar con formato (⌘V)", en: "Paste Rich Text (⌘V)"), systemImage: "doc.on.clipboard")
                }
                .disabled(!canSwitchToEditor)

                Button {
                    performInEditor { controller.pastePlainText() }
                } label: {
                    Label(loc.text(es: "Pegar sin formato (⇧⌘V)", en: "Paste Plain Text (⇧⌘V)"), systemImage: "doc.plaintext")
                }
                .disabled(!canSwitchToEditor)

                Button {
                    performInEditor { controller.selectAllText() }
                } label: {
                    Label(loc.text(es: "Seleccionar todo (⌘A)", en: "Select All (⌘A)"), systemImage: "selection.pin.in.out")
                }
                .disabled(!canSwitchToEditor)

                Button {
                    performInEditor { controller.clearFormatting() }
                } label: {
                    Label(loc.text(es: "Limpiar formato", en: "Clear Formatting"), systemImage: "eraser")
                }
                .disabled(!canSwitchToEditor)
            }

            Section(loc.text(es: "Insertar", en: "Insert")) {
                Button {
                    performInEditor { controller.insertDateTime() }
                } label: {
                    Label(loc.text(es: "Fecha y hora actual", en: "Date & Time"), systemImage: "calendar.badge.clock")
                }
                .disabled(!canSwitchToEditor)

                Button {
                    performInEditor { controller.insertHorizontalRule() }
                } label: {
                    Label(loc.text(es: "Línea divisoria horizontal", en: "Horizontal Rule"), systemImage: "minus")
                }
                .disabled(!canSwitchToEditor)

                Button {
                    performInEditor { controller.insertPageBreak() }
                } label: {
                    Label(loc.text(es: "Salto de página", en: "Page Break"), systemImage: "doc.badge.plus")
                }
                .disabled(!canSwitchToEditor)

                Button {
                    performInEditor { controller.insertSimpleTable(rows: 3, columns: 3) }
                } label: {
                    Label(loc.text(es: "Tabla simple (3×3)", en: "Simple Table (3×3)"), systemImage: "tablecells")
                }
                .disabled(!canSwitchToEditor)
            }

            Section(loc.text(es: "Texto", en: "Text")) {
                Menu {
                    ForEach(WordTextCaseTransform.allCases) { mode in
                        Button(mode.displayName) {
                            performInEditor { controller.transformTextCase(mode) }
                        }
                    }
                } label: {
                    Label(loc.text(es: "Transformar mayúsculas", en: "Change Case"), systemImage: "textformat.abc")
                }
                .disabled(!canSwitchToEditor)
            }

            Section(loc.text(es: "Vista y revisión", en: "View & Review")) {
                Button {
                    switchToEditorAndApplyImmediate { controller.togglePageView() }
                } label: {
                    Label(
                        controller.isPageView
                            ? loc.text(es: "Cambiar a Ancho completo", en: "Switch to Full Width")
                            : loc.text(es: "Cambiar a Vista de página", en: "Switch to Page View"),
                        systemImage: controller.isPageView ? "arrow.left.and.right.square" : "doc.text"
                    )
                }
                .disabled(!canSwitchToEditor)

                Button {
                    switchToEditorAndApplyImmediate { controller.toggleSpellCheck() }
                } label: {
                    Label(
                        controller.isSpellCheckEnabled
                            ? loc.text(es: "Desactivar corrector ortográfico", en: "Disable Spell Check")
                            : loc.text(es: "Activar corrector ortográfico", en: "Enable Spell Check"),
                        systemImage: controller.isSpellCheckEnabled ? "checkmark.circle" : "text.badge.checkmark"
                    )
                }
                .disabled(!canSwitchToEditor)

                Button {
                    controller.updateWordAndCharCount()
                    isStatsPopoverPresented = true
                } label: {
                    Label(loc.text(es: "Estadísticas del documento…", en: "Document Statistics…"), systemImage: "chart.bar.doc.horizontal")
                }
                .disabled(!canExportOrCopy)
            }

            Section(loc.text(es: "Exportar e imprimir", en: "Export & Print")) {
                Menu {
                    ForEach(WordExportFormat.allCases) { format in
                        Button {
                            exportDocument(as: format)
                        } label: {
                            Label(format.displayName, systemImage: format.symbolName)
                        }
                    }
                } label: {
                    Label(loc.text(es: "Exportar documento", en: "Export Document"), systemImage: "square.and.arrow.up")
                }
                .disabled(!canExportOrCopy)

                Button {
                    controller.printDocument()
                } label: {
                    Label(loc.text(es: "Imprimir… (⌘P)", en: "Print… (⌘P)"), systemImage: "printer")
                }
                .disabled(!canExportOrCopy)
            }
        }
    }

    // MARK: - Fila 2: Tira de Formato Microsoft Office Word

    @ViewBuilder
    private var officeFormatToolbarRow: some View {
        // 1. Slot 1 (SIEMPRE PRIMERO A LA IZQUIERDA): Tipografía unificada (12 fuentes Office + 8–64pt + A-/A+)
        PreviewFontControls(
            selectedFamilyName: controller.selectedFontFamilyName,
            fontSize: controller.selectedFontSize,
            availableFamilies: PreviewFontFamily.allCases,
            availableSizes: WordEditorController.fontSizes,
            minSize: 8,
            maxSize: 64,
            disabled: !isEditorInteractive,
            accentColor: PreviewRibbonPalette.wordAccent,
            onSelectFamilyName: { family in
                controller.applyFontFamily(family)
            },
            onSelectSize: { size in
                controller.applyFontSize(size)
            },
            onDecreaseSize: {
                controller.stepFontSize(delta: -1)
            },
            onIncreaseSize: {
                controller.stepFontSize(delta: 1)
            }
        )

        PreviewRibbonDivider()

        // 2. Estilos de encabezado y párrafo
        PreviewRibbonMenu(
            controller.currentParagraphStyle.displayName,
            systemName: "text.badge.star",
            active: controller.currentParagraphStyle != .body,
            accentColor: PreviewRibbonPalette.wordAccent,
            help: loc.text(es: "Estilo de párrafo y encabezados", en: "Paragraph & heading styles"),
            disabled: !isEditorInteractive
        ) {
            ForEach(WordParagraphStyle.allCases) { style in
                Button {
                    controller.applyParagraphStyle(style)
                } label: {
                    HStack {
                        Text(style.displayName)
                        if controller.currentParagraphStyle == style {
                            Image(systemName: "checkmark")
                        }
                    }
                }
            }
        }

        PreviewRibbonDivider()

        // 3. Negrita / Cursiva / Subrayado / Tachado / Superíndice / Subíndice
        HStack(spacing: PreviewRibbonPalette.groupSpacing) {
            PreviewRibbonToggleButton(
                character: "B",
                bold: true,
                isOn: controller.isBold,
                accentColor: PreviewRibbonPalette.wordAccent,
                help: loc.text(es: "Negrita (⌘B)", en: "Bold (⌘B)"),
                disabled: !isEditorInteractive
            ) {
                controller.toggleBold()
            }

            PreviewRibbonToggleButton(
                character: "I",
                italic: true,
                isOn: controller.isItalic,
                accentColor: PreviewRibbonPalette.wordAccent,
                help: loc.text(es: "Cursiva (⌘I)", en: "Italic (⌘I)"),
                disabled: !isEditorInteractive
            ) {
                controller.toggleItalic()
            }

            PreviewRibbonToggleButton(
                character: "U",
                underline: true,
                isOn: controller.isUnderline,
                accentColor: PreviewRibbonPalette.wordAccent,
                help: loc.text(es: "Subrayado (⌘U)", en: "Underline (⌘U)"),
                disabled: !isEditorInteractive
            ) {
                controller.toggleUnderline()
            }

            PreviewRibbonToggleButton(
                character: "S",
                strikethrough: true,
                isOn: controller.isStrikethrough,
                accentColor: PreviewRibbonPalette.wordAccent,
                help: loc.text(es: "Tachado", en: "Strikethrough"),
                disabled: !isEditorInteractive
            ) {
                controller.toggleStrikethrough()
            }

            PreviewRibbonToggleButton(
                "textformat.superscript",
                isOn: controller.isSuperscript,
                accentColor: PreviewRibbonPalette.wordAccent,
                help: loc.text(es: "Superíndice", en: "Superscript"),
                disabled: !isEditorInteractive
            ) {
                controller.toggleSuperscript()
            }

            PreviewRibbonToggleButton(
                "textformat.subscript",
                isOn: controller.isSubscript,
                accentColor: PreviewRibbonPalette.wordAccent,
                help: loc.text(es: "Subíndice", en: "Subscript"),
                disabled: !isEditorInteractive
            ) {
                controller.toggleSubscript()
            }
        }

        PreviewRibbonDivider()

        // 4. Color de texto y color de resaltado (PreviewRibbonColorPicker)
        HStack(spacing: PreviewRibbonPalette.groupSpacing) {
            PreviewRibbonColorPicker(
                systemName: "textformat",
                selectedHex: controller.selectedTextColorHex,
                swatches: PreviewColorSwatch.textPalette,
                allowNone: true,
                noneTitle: loc.text(es: "Automático", en: "Automatic"),
                allowCustomColor: true,
                help: loc.text(es: "Color de texto", en: "Text color"),
                disabled: !isEditorInteractive,
                onSelect: { swatch in
                    controller.applyTextColor(swatch.nsColor)
                },
                onSelectCustomColor: { nsColor, _ in
                    controller.applyTextColor(nsColor)
                },
                onClear: {
                    controller.resetTextColorToAutomatic()
                }
            )

            PreviewRibbonColorPicker(
                systemName: "highlighter",
                selectedHex: controller.selectedHighlightHex,
                indicatorColor: controller.selectedHighlightHex.flatMap { OfficeColorCodec.swiftUIColor(fromHex: $0) } ?? Color.yellow.opacity(0.65),
                swatches: PreviewColorSwatch.highlightPalette,
                allowNone: true,
                noneTitle: loc.text(es: "Sin resaltado", en: "No Highlight"),
                allowCustomColor: true,
                help: loc.text(es: "Color de resaltado", en: "Highlight color"),
                disabled: !isEditorInteractive,
                onSelect: { swatch in
                    controller.applyHighlightColor(swatch.nsColor, hex: swatch.hex)
                },
                onSelectCustomColor: { nsColor, hex in
                    controller.applyHighlightColor(nsColor.withAlphaComponent(0.38), hex: hex)
                },
                onClear: {
                    controller.applyHighlightColor(nil)
                }
            )
        }

        PreviewRibbonDivider()

        // 5. Alineación de párrafo e interlineado
        HStack(spacing: PreviewRibbonPalette.groupSpacing) {
            PreviewRibbonIconButton(
                "text.alignleft",
                active: controller.alignment == .left || controller.alignment == .natural,
                accentColor: PreviewRibbonPalette.wordAccent,
                help: loc.text(es: "Alinear a la izquierda", en: "Align Left"),
                disabled: !isEditorInteractive
            ) {
                controller.applyAlignment(.left)
            }

            PreviewRibbonIconButton(
                "text.aligncenter",
                active: controller.alignment == .center,
                accentColor: PreviewRibbonPalette.wordAccent,
                help: loc.text(es: "Centrar", en: "Align Center"),
                disabled: !isEditorInteractive
            ) {
                controller.applyAlignment(.center)
            }

            PreviewRibbonIconButton(
                "text.alignright",
                active: controller.alignment == .right,
                accentColor: PreviewRibbonPalette.wordAccent,
                help: loc.text(es: "Alinear a la derecha", en: "Align Right"),
                disabled: !isEditorInteractive
            ) {
                controller.applyAlignment(.right)
            }

            PreviewRibbonIconButton(
                "text.justify",
                active: controller.alignment == .justified,
                accentColor: PreviewRibbonPalette.wordAccent,
                help: loc.text(es: "Justificar", en: "Justify"),
                disabled: !isEditorInteractive
            ) {
                controller.applyAlignment(.justified)
            }

            // 6. Interlineado (1.0, 1.15, 1.5, 2.0)
            PreviewRibbonMenu(
                String(format: "%g×", controller.lineSpacing),
                systemName: "arrow.up.and.down.text.horizontal",
                active: abs(controller.lineSpacing - 1.0) > 0.05,
                accentColor: PreviewRibbonPalette.wordAccent,
                help: loc.text(es: "Interlineado", en: "Line spacing"),
                disabled: !isEditorInteractive
            ) {
                ForEach(WordEditorController.lineSpacingPresets, id: \.self) { spacing in
                    Button {
                        controller.applyLineSpacing(spacing)
                    } label: {
                        HStack {
                            Text(String(format: "%.2g", spacing))
                            if abs(controller.lineSpacing - spacing) < 0.05 {
                                Image(systemName: "checkmark")
                            }
                        }
                    }
                }
            }
        }

        PreviewRibbonDivider()

        // 7. Listas y sangría
        HStack(spacing: PreviewRibbonPalette.groupSpacing) {
            PreviewRibbonIconButton(
                "list.bullet",
                accentColor: PreviewRibbonPalette.wordAccent,
                help: loc.text(es: "Lista con viñetas", en: "Bulleted list"),
                disabled: !isEditorInteractive
            ) {
                controller.insertList(numbered: false)
            }

            PreviewRibbonIconButton(
                "list.number",
                accentColor: PreviewRibbonPalette.wordAccent,
                help: loc.text(es: "Lista numerada", en: "Numbered list"),
                disabled: !isEditorInteractive
            ) {
                controller.insertList(numbered: true)
            }

            PreviewRibbonIconButton(
                "decrease.indent",
                accentColor: PreviewRibbonPalette.wordAccent,
                help: loc.text(es: "Reducir sangría", en: "Decrease indent"),
                disabled: !isEditorInteractive
            ) {
                controller.adjustIndent(delta: -18)
            }

            PreviewRibbonIconButton(
                "increase.indent",
                accentColor: PreviewRibbonPalette.wordAccent,
                help: loc.text(es: "Aumentar sangría", en: "Increase indent"),
                disabled: !isEditorInteractive
            ) {
                controller.adjustIndent(delta: 18)
            }
        }

        PreviewRibbonDivider()

        // 8. Limpiar formato
        PreviewRibbonIconButton(
            "eraser",
            accentColor: PreviewRibbonPalette.wordAccent,
            help: loc.text(es: "Limpiar formato del texto seleccionado", en: "Clear formatting on selection"),
            disabled: !isEditorInteractive
        ) {
            controller.clearFormatting()
        }
    }

    // MARK: - Barra Integrada de Buscar y Reemplazar (⌘F)

    private var inlineFindAndReplaceBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                PreviewRibbonSearchField(
                    text: Binding(
                        get: { controller.findQuery },
                        set: { newValue in
                            controller.findQuery = newValue
                            controller.updateFindMatches(jumpToNearest: true)
                        }
                    ),
                    placeholder: loc.text(es: "Buscar en el documento…", en: "Find in document…"),
                    matchStatus: controller.findMatchStatusText,
                    width: 170,
                    onSubmit: { controller.findNext() },
                    onPrevious: { controller.findPrevious() },
                    onNext: { controller.findNext() },
                    onClear: { controller.clearFind() }
                )

                PreviewRibbonToggleButton(
                    character: "Aa",
                    isOn: controller.isFindCaseSensitive,
                    accentColor: PreviewRibbonPalette.wordAccent,
                    help: loc.text(es: "Distinguir mayúsculas y minúsculas", en: "Match case")
                ) {
                    controller.isFindCaseSensitive.toggle()
                    controller.updateFindMatches(jumpToNearest: true)
                }

                PreviewRibbonDivider()

                HStack(spacing: 5) {
                    Image(systemName: "arrow.triangle.2.circlepath")
                        .font(.system(size: PreviewRibbonPalette.iconSize - 1, weight: .medium))
                        .foregroundStyle(.secondary)

                    TextField(
                        loc.text(es: "Reemplazar con…", en: "Replace with…"),
                        text: Binding(
                            get: { controller.replaceQuery },
                            set: { controller.replaceQuery = $0 }
                        )
                    )
                    .textFieldStyle(.plain)
                    .font(.system(size: PreviewRibbonPalette.labelFontSize))
                    .frame(width: 150)
                    .onSubmit {
                        controller.replaceCurrentMatch()
                    }
                }
                .padding(.horizontal, 8)
                .frame(height: PreviewRibbonPalette.controlHeight)
                .background(
                    RoundedRectangle(cornerRadius: PreviewRibbonPalette.cornerRadius, style: .continuous)
                        .fill(PreviewRibbonPalette.controlFill)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: PreviewRibbonPalette.cornerRadius, style: .continuous)
                        .strokeBorder(PreviewRibbonPalette.controlStroke, lineWidth: 0.75)
                )

                PreviewRibbonPillButton(
                    loc.text(es: "Reemplazar", en: "Replace"),
                    variant: .standard,
                    accentColor: PreviewRibbonPalette.wordAccent,
                    help: loc.text(es: "Reemplazar coincidencia actual", en: "Replace current match"),
                    disabled: controller.findMatchRanges.isEmpty
                ) {
                    controller.replaceCurrentMatch()
                }

                PreviewRibbonPillButton(
                    loc.text(es: "Reemplazar todo", en: "Replace All"),
                    variant: .standard,
                    accentColor: PreviewRibbonPalette.wordAccent,
                    help: loc.text(es: "Reemplazar todas las coincidencias", en: "Replace all matches"),
                    disabled: controller.findMatchRanges.isEmpty
                ) {
                    controller.replaceAllMatches()
                }

                PreviewRibbonIconButton(
                    "xmark",
                    accentColor: PreviewRibbonPalette.wordAccent,
                    help: loc.text(es: "Cerrar búsqueda", en: "Close Find & Replace")
                ) {
                    isFindBarVisible = false
                }
            }
            .padding(.horizontal, PreviewRibbonPalette.rowHorizontalPadding)
            .padding(.vertical, 5)
        }
        .background(PreviewRibbonPalette.secondaryRowBackground)
    }

    // MARK: - Lienzo Principal

    @ViewBuilder
    private var documentCanvas: some View {
        if effectiveShowOriginal {
            NativeQLPreviewRepresentable(fileURL: fileURL)
                .id("\(fileURL.path)-\(qlRefreshToken)")
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if isLoading || controller.loadedFileURL != fileURL {
            VStack(spacing: 10) {
                ProgressView()
                    .controlSize(.small)
                Text(loc.text(es: "Cargando documento de Word…", en: "Loading Word document…"))
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if let loadError {
            VStack(spacing: 10) {
                Image(systemName: "exclamationmark.triangle")
                    .font(.system(size: 28))
                    .foregroundStyle(.orange)
                Text(loadError)
                    .font(.system(size: 12.5))
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 420)
                Button(loc.text(es: "Ver con Vista original (Quick Look)", en: "View Original Layout (Quick Look)")) {
                    showOriginalQuickLook = true
                }
                .buttonStyle(.borderedProminent)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if controller.hasLiveDocument {
            WordRichTextEditorRepresentable(
                fileURL: fileURL,
                controller: controller,
                zoomPercent: controller.zoomPercent,
                isPageView: controller.isPageView,
                isSpellCheckEnabled: controller.isSpellCheckEnabled,
                pageLayout: controller.pageLayout
            )
            .id(fileURL)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    // MARK: - Popover de Estadísticas del Documento

    private var documentStatsPopover: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                Image(systemName: OfficeDocumentKind.word.symbolName)
                    .foregroundStyle(PreviewRibbonPalette.wordAccent)
                Text(loc.text(es: "Estadísticas del documento", en: "Document Statistics"))
                    .font(.system(size: 12.5, weight: .semibold))
            }

            Divider()

            Grid(alignment: .leading, horizontalSpacing: 18, verticalSpacing: 6) {
                statRow(
                    label: loc.text(es: "Palabras", en: "Words"),
                    value: "\(controller.stats.wordCount)"
                )
                statRow(
                    label: loc.text(es: "Caracteres (con espacios)", en: "Characters (with spaces)"),
                    value: "\(controller.stats.charCountWithSpaces)"
                )
                statRow(
                    label: loc.text(es: "Caracteres (sin espacios)", en: "Characters (no spaces)"),
                    value: "\(controller.stats.charCountWithoutSpaces)"
                )
                statRow(
                    label: loc.text(es: "Párrafos", en: "Paragraphs"),
                    value: "\(controller.stats.paragraphCount)"
                )
                statRow(
                    label: loc.text(es: "Oraciones", en: "Sentences"),
                    value: "\(controller.stats.sentenceCount)"
                )
                statRow(
                    label: loc.text(es: "Tiempo de lectura", en: "Reading time"),
                    value: controller.stats.shortReadingTimeLabel
                )
                statRow(
                    label: loc.text(es: "Tiempo de exposición", en: "Speaking time"),
                    value: controller.stats.wordCount == 0
                        ? "0 min"
                        : loc.text(es: "~\(controller.stats.speakingTimeMinutes) min", en: "~\(controller.stats.speakingTimeMinutes) min")
                )
            }
            .font(.system(size: 11.5))
        }
        .padding(14)
        .frame(width: 265)
    }

    @ViewBuilder
    private func statRow(label: String, value: String) -> some View {
        GridRow {
            Text(label)
                .foregroundStyle(.secondary)
            Text(value)
                .fontWeight(.semibold)
                .monospacedDigit()
                .frame(maxWidth: .infinity, alignment: .trailing)
        }
    }

    // MARK: - Barra Inferior de Estado Unificada

    private var footerStatsText: String {
        if isLoading {
            return loc.text(es: "Cargando documento…", en: "Loading document…")
        }
        if loadError != nil {
            return effectiveShowOriginal
                ? loc.text(es: "Vista original (Quick Look)", en: "Original View (Quick Look)")
                : loc.text(es: "Error al cargar el documento", en: "Failed to load document")
        }
        return loc.text(
            es: "\(controller.stats.wordCount) palabras · \(controller.stats.charCountWithSpaces) caracteres · \(controller.stats.paragraphCount) párrafos · \(controller.stats.shortReadingTimeLabel)",
            en: "\(controller.stats.wordCount) words · \(controller.stats.charCountWithSpaces) chars · \(controller.stats.paragraphCount) paragraphs · \(controller.stats.shortReadingTimeLabel)"
        )
    }

    private var unifiedStatusFooter: some View {
        PreviewStatusFooterBar(
            statsText: footerStatsText,
            statusMessage: controller.statusToast,
            isError: controller.statusToastIsError,
            badgeText: fileURL.pathExtension.uppercased(),
            badgeColor: PreviewRibbonPalette.wordAccent,
            zoomPercent: canSwitchToEditor ? controller.zoomPercent : nil,
            onZoomOut: canSwitchToEditor ? { switchToEditorAndApplyImmediate { controller.zoomOut() } } : nil,
            onZoomIn: canSwitchToEditor ? { switchToEditorAndApplyImmediate { controller.zoomIn() } } : nil,
            onSelectZoom: canSwitchToEditor ? { pct in switchToEditorAndApplyImmediate { controller.setZoom(pct) } } : nil,
            onZoomFit: canSwitchToEditor ? { switchToEditorAndApplyImmediate { controller.resetZoom() } } : nil
        ) {
            if controller.hasUnsavedChanges {
                Text(loc.text(es: "Sin guardar", en: "Unsaved"))
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(.orange)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Color.orange.opacity(0.14), in: Capsule())
            }

            if isEditorInteractive {
                Text(
                    controller.isPageView
                        ? loc.text(es: "Página", en: "Page")
                        : loc.text(es: "Ancho completo", en: "Full Width")
                )
                .font(.system(size: 10.5, weight: .medium))
                .foregroundStyle(.tertiary)
            }
        }
    }

    // MARK: - Carga, Guardado y Exportación

    private func loadWordDocument() async {
        isLoading = true
        loadError = nil
        isFindBarVisible = false
        controller.resetForNewDocument(fileURL: fileURL)

        let targetURL = fileURL
        let ext = targetURL.pathExtension.lowercased()

        // Ruta prioritaria de alta fidelidad OOXML para `.docx` (temas, fuentes, colores, márgenes, tablas, listas, imágenes)
        if ext == "docx" {
            let ooxmlResult = await Task.detached(priority: .userInitiated) { () -> Result<DOCXLoadedDocument, Error> in
                Result { try DOCXDocumentEngine.load(url: targetURL) }
            }.value

            switch ooxmlResult {
            case .success(let loadedDoc):
                controller.setLoadedDOCXDocument(loadedDoc)
                isLoading = false
                return
            case .failure(let ooxmlError):
                InternalErrorLogger.shared.logNonFatalError(
                    category: "OFFICE_WORD_OOXML_FALLBACK",
                    error: ooxmlError,
                    context: ["ext": ext]
                )
            }
        }

        // Ruta AppKit para `.doc`, `.rtf`, `.odt` o fallback si el `.docx` estuviera malformado
        let result = await Task.detached(priority: .userInitiated) { () -> Result<Data, Error> in
            Result { try Data(contentsOf: targetURL) }
        }.value

        switch result {
        case .success(let data):
            do {
                var options: [NSAttributedString.DocumentReadingOptionKey: Any] = [:]
                switch ext {
                case "docx": options[.documentType] = NSAttributedString.DocumentType.officeOpenXML
                case "doc": options[.documentType] = NSAttributedString.DocumentType.docFormat
                case "rtf": options[.documentType] = NSAttributedString.DocumentType.rtf
                case "odt": options[.documentType] = NSAttributedString.DocumentType.openDocument
                default: break
                }
                let attr = try NSAttributedString(data: data, options: options, documentAttributes: nil)
                controller.setInitialDocument(attr, for: targetURL)
            } catch {
                InternalErrorLogger.shared.logNonFatalError(
                    category: "OFFICE_WORD_LOAD",
                    error: error,
                    context: ["ext": ext]
                )
                loadError = error.localizedDescription
            }
        case .failure(let error):
            InternalErrorLogger.shared.logNonFatalError(
                category: "OFFICE_WORD_LOAD",
                error: error,
                context: ["ext": ext]
            )
            loadError = error.localizedDescription
        }
        isLoading = false
    }

    private func saveDocument() {
        guard canSaveDirectly else {
            if !officePrefs.isOfficeEditingEnabled {
                controller.showToast(
                    loc.text(es: "Modo solo lectura activo", en: "Read-only mode is enabled"),
                    isError: true
                )
            } else if effectiveShowOriginal {
                controller.showToast(
                    loc.text(es: "No hay cambios pendientes para guardar", en: "No pending edits to save"),
                    isError: true
                )
            }
            return
        }

        let ext = fileURL.pathExtension.lowercased()
        // El formato binario `.doc` antiguo no tiene escritor nativo en macOS: ofrece guardar copia en `.docx`
        if ext == "doc" {
            saveDocumentCopy(preferredExtension: "docx")
            return
        }

        do {
            try controller.save(to: fileURL)
            controller.hasUnsavedChanges = false
            if effectiveShowOriginal {
                qlRefreshToken += 1
            }
            controller.showToast(loc.text(es: "Documento guardado", en: "Document saved"))
        } catch {
            controller.showToast(error.localizedDescription, isError: true)
        }
    }

    private func saveDocumentCopy(preferredExtension: String? = nil) {
        let originalExt = fileURL.pathExtension.lowercased()
        let ext = preferredExtension ?? (originalExt == "doc" ? "docx" : originalExt)
        guard let dest = OfficeSavePanelHelper.chooseCopyDestination(
            originalURL: fileURL,
            preferredExtension: ext,
            additionalExtensions: ["docx", "rtf", "odt"].filter { $0 != ext },
            title: loc.text(es: "Guardar como…", en: "Save As…")
        ) else { return }

        do {
            // Si estamos en Vista original sin cambios pendientes y la extensión es la misma, copia directa bit-a-bit
            if effectiveShowOriginal && !controller.hasUnsavedChanges && dest.pathExtension.lowercased() == originalExt {
                let fm = FileManager.default
                if fm.fileExists(atPath: dest.path) {
                    try fm.removeItem(at: dest)
                }
                try fm.copyItem(at: fileURL, to: dest)
            } else {
                try controller.save(to: dest)
            }
            controller.showToast(loc.text(es: "Copia guardada", en: "Copy saved"))
        } catch {
            controller.showToast(error.localizedDescription, isError: true)
        }
    }

    private func exportDocument(as format: WordExportFormat) {
        guard let dest = OfficeSavePanelHelper.chooseCopyDestination(
            originalURL: fileURL,
            preferredExtension: format.fileExtension,
            title: format.displayName
        ) else { return }

        do {
            try controller.export(format: format, to: dest)
            controller.showToast(
                loc.text(
                    es: "Exportado como .\(format.fileExtension.uppercased())",
                    en: "Exported as .\(format.fileExtension.uppercased())"
                )
            )
        } catch {
            controller.showToast(error.localizedDescription, isError: true)
        }
    }

    private func toggleFindBar() {
        guard canSwitchToEditor else { return }
        if showOriginalQuickLook {
            showOriginalQuickLook = false
            withAnimation(.easeInOut(duration: 0.14)) {
                isFindBarVisible = true
            }
            if !controller.findQuery.isEmpty {
                performInEditor { controller.updateFindMatches(jumpToNearest: true) }
            }
            return
        }
        withAnimation(.easeInOut(duration: 0.14)) {
            isFindBarVisible.toggle()
        }
        if isFindBarVisible && !controller.findQuery.isEmpty {
            controller.updateFindMatches(jumpToNearest: true)
        }
    }

    private func triggerFindShortcut() {
        guard canSwitchToEditor else { return }
        if showOriginalQuickLook {
            showOriginalQuickLook = false
            withAnimation(.easeInOut(duration: 0.14)) {
                isFindBarVisible = true
            }
            if !controller.findQuery.isEmpty {
                performInEditor { controller.findNext() }
            }
            return
        }
        if !isFindBarVisible {
            withAnimation(.easeInOut(duration: 0.14)) {
                isFindBarVisible = true
            }
        }
        if !controller.findQuery.isEmpty {
            controller.findNext()
        }
    }
}
