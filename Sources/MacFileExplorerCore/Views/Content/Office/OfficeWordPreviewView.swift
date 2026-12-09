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

public enum WordFormatPainterMode: Sendable, Equatable {
    case off
    case singleUse
    case locked
}

public enum WordCharacterSpacingPreset: String, CaseIterable, Identifiable, Sendable {
    case tight
    case normal
    case expanded
    case loose

    public var id: String { rawValue }

    public var kernPt: CGFloat {
        switch self {
        case .tight: return -0.6
        case .normal: return 0.0
        case .expanded: return 1.2
        case .loose: return 2.8
        }
    }

    @MainActor
    public var displayName: String {
        let loc = LocalizationManager.shared
        switch self {
        case .tight: return loc.text(es: "Estrecho (-0.6 pt)", en: "Tight (-0.6 pt)")
        case .normal: return loc.text(es: "Normal (0 pt)", en: "Normal (0 pt)")
        case .expanded: return loc.text(es: "Expandido (+1.2 pt)", en: "Expanded (+1.2 pt)")
        case .loose: return loc.text(es: "Amplio (+2.8 pt)", en: "Loose (+2.8 pt)")
        }
    }
}

public enum WordCalloutKind: String, CaseIterable, Identifiable, Sendable {
    case note
    case tip
    case warning
    case important

    public var id: String { rawValue }

    @MainActor
    public var displayName: String {
        let loc = LocalizationManager.shared
        switch self {
        case .note: return loc.text(es: "Cuadro de Nota", en: "Note Callout")
        case .tip: return loc.text(es: "Cuadro de Consejo", en: "Tip Callout")
        case .warning: return loc.text(es: "Cuadro de Advertencia", en: "Warning Callout")
        case .important: return loc.text(es: "Cuadro de Importante", en: "Important Callout")
        }
    }

    @MainActor
    public var headerLabel: String {
        let loc = LocalizationManager.shared
        switch self {
        case .note: return loc.text(es: "NOTA", en: "NOTE")
        case .tip: return loc.text(es: "CONSEJO", en: "TIP")
        case .warning: return loc.text(es: "ADVERTENCIA", en: "WARNING")
        case .important: return loc.text(es: "IMPORTANTE", en: "IMPORTANT")
        }
    }

    @MainActor
    public var placeholderBody: String {
        let loc = LocalizationManager.shared
        switch self {
        case .note: return loc.text(es: "Escribí aquí una nota aclaratoria o detalle adicional.", en: "Write an informational note or extra detail here.")
        case .tip: return loc.text(es: "Escribí aquí una recomendación o buena práctica.", en: "Write a helpful tip or best practice here.")
        case .warning: return loc.text(es: "Escribí aquí una advertencia importante para el lector.", en: "Write an important warning for the reader here.")
        case .important: return loc.text(es: "Escribí aquí un punto clave que no debe pasarse por alto.", en: "Write a key point that must not be overlooked here.")
        }
    }

    public var accentHex: String {
        switch self {
        case .note: return "185ABD"
        case .tip: return "15803D"
        case .warning: return "D97706"
        case .important: return "DC2626"
        }
    }

    public var fillHex: String {
        switch self {
        case .note: return "EFF6FF"
        case .tip: return "ECFDF5"
        case .warning: return "FFFBEB"
        case .important: return "FEF2F2"
        }
    }

    public var symbolName: String {
        switch self {
        case .note: return "info.circle"
        case .tip: return "lightbulb"
        case .warning: return "exclamationmark.triangle"
        case .important: return "exclamationmark.octagon"
        }
    }
}

public enum WordQuickTemplateKind: String, CaseIterable, Identifiable, Sendable {
    case executiveMemo
    case meetingNotes
    case formalLetter
    case signatureBlock

    public var id: String { rawValue }

    @MainActor
    public var displayName: String {
        let loc = LocalizationManager.shared
        switch self {
        case .executiveMemo: return loc.text(es: "Memorándum ejecutivo", en: "Executive Memo")
        case .meetingNotes: return loc.text(es: "Minuta de reunión", en: "Meeting Notes")
        case .formalLetter: return loc.text(es: "Carta formal", en: "Formal Letter")
        case .signatureBlock: return loc.text(es: "Bloque de firma", en: "Signature Block")
        }
    }

    public var symbolName: String {
        switch self {
        case .executiveMemo: return "doc.text.magnifyingglass"
        case .meetingNotes: return "list.clipboard"
        case .formalLetter: return "envelope.open"
        case .signatureBlock: return "signature"
        }
    }
}

public enum WordParagraphBoxPreset: String, CaseIterable, Identifiable, Sendable {
    case accentInfo
    case softGray
    case warmHighlight
    case leftAccentBar
    case none

    public var id: String { rawValue }

    @MainActor
    public var displayName: String {
        let loc = LocalizationManager.shared
        switch self {
        case .accentInfo: return loc.text(es: "Recuadro azul suave", en: "Soft Blue Box")
        case .softGray: return loc.text(es: "Recuadro gris editorial", en: "Editorial Gray Box")
        case .warmHighlight: return loc.text(es: "Recuadro cálido destacado", en: "Warm Highlight Box")
        case .leftAccentBar: return loc.text(es: "Barra lateral de acento", en: "Left Accent Bar")
        case .none: return loc.text(es: "Quitar sombreado y borde", en: "Remove Box & Shading")
        }
    }
}

public enum WordWatermarkPreset: String, CaseIterable, Identifiable, Sendable {
    case none
    case confidential
    case draft
    case doNotCopy
    case sample

    public var id: String { rawValue }

    @MainActor
    public var displayName: String {
        let loc = LocalizationManager.shared
        switch self {
        case .none: return loc.text(es: "Sin marca de agua", en: "No Watermark")
        case .confidential: return loc.text(es: "CONFIDENCIAL", en: "CONFIDENTIAL")
        case .draft: return loc.text(es: "BORRADOR", en: "DRAFT")
        case .doNotCopy: return loc.text(es: "NO COPIAR", en: "DO NOT COPY")
        case .sample: return loc.text(es: "MUESTRA", en: "SAMPLE")
        }
    }

    @MainActor
    public var watermarkText: String? {
        self == .none ? nil : displayName
    }
}

public struct WordOutlineHeading: Identifiable, Sendable, Equatable {
    public let id: String
    public let title: String
    public let level: Int // 0 = Title, 1 = H1, 2 = H2, 3 = H3
    public let location: Int
}

// MARK: - Helpers de Dibujo de Hoja Blanca, Marca de Agua, Encabezado/Pie y Guía de Regla

private enum WordPaperDrawer {
    @MainActor
    static func lightDeskColor() -> NSColor {
        switch OfficePreferences.shared.ribbonVisualStyle {
        case .microsoftOffice:
            return NSColor(srgbRed: 0.925, green: 0.922, blue: 0.914, alpha: 1.0) // #ECEBE9
        case .googleDrive:
            return NSColor(srgbRed: 0.910, green: 0.918, blue: 0.930, alpha: 1.0) // #E8EAED
        }
    }

    static func drawPaperDecorations(
        in paperRect: NSRect,
        dirtyRect: NSRect,
        pageLayout: DOCXPageLayout,
        rulerGuideX: CGFloat? = nil,
        rulerGuideY: CGFloat? = nil
    ) {
        // 1. Marca de agua diagonal translúcida
        if let wm = pageLayout.watermarkText?.trimmingCharacters(in: .whitespacesAndNewlines), !wm.isEmpty {
            NSGraphicsContext.saveGraphicsState()
            let clipPath = NSBezierPath(rect: paperRect)
            clipPath.addClip()

            let wmFontSize = min(64, max(28, paperRect.width * 0.11))
            let wmAttrs: [NSAttributedString.Key: Any] = [
                .font: NSFont.systemFont(ofSize: wmFontSize, weight: .bold),
                .foregroundColor: NSColor(srgbRed: 0.38, green: 0.44, blue: 0.54, alpha: 0.13)
            ]
            let wmNS = wm as NSString
            let textSize = wmNS.size(withAttributes: wmAttrs)

            let centerX = paperRect.midX
            let centerY = min(paperRect.minY + pageLayout.pageHeightPt * 0.5, paperRect.midY)
            let transform = NSAffineTransform()
            transform.translateX(by: centerX, yBy: centerY)
            transform.rotate(byDegrees: -35)
            transform.concat()

            let drawRect = NSRect(
                x: -textSize.width / 2,
                y: -textSize.height / 2,
                width: textSize.width,
                height: textSize.height
            )
            wmNS.draw(in: drawRect, withAttributes: wmAttrs)
            NSGraphicsContext.restoreGraphicsState()
        }

        // 2. Encabezado y pie de página dentro de los márgenes reales de la hoja
        let marginAttrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 9.5, weight: .regular),
            .foregroundColor: NSColor(white: 0.45, alpha: 1.0)
        ]
        let innerMarginL = min(pageLayout.marginLeftPt, paperRect.width * 0.25)
        let innerMarginR = min(pageLayout.marginRightPt, paperRect.width * 0.25)
        let textW = max(80, paperRect.width - innerMarginL - innerMarginR)

        if let header = pageLayout.headerText?.trimmingCharacters(in: .whitespacesAndNewlines),
           !header.isEmpty, pageLayout.marginTopPt >= 22 {
            let headerRect = NSRect(
                x: paperRect.minX + innerMarginL,
                y: paperRect.minY + max(8, (pageLayout.marginTopPt - 16) * 0.45),
                width: textW,
                height: 16
            )
            if headerRect.intersects(dirtyRect) {
                (header as NSString).draw(in: headerRect, withAttributes: marginAttrs)
            }
        }

        if let footer = pageLayout.footerText?.trimmingCharacters(in: .whitespacesAndNewlines),
           !footer.isEmpty, pageLayout.marginBottomPt >= 22 {
            let footerRect = NSRect(
                x: paperRect.minX + innerMarginL,
                y: paperRect.maxY - max(22, pageLayout.marginBottomPt * 0.55),
                width: textW,
                height: 16
            )
            if footerRect.intersects(dirtyRect) {
                (footer as NSString).draw(in: footerRect, withAttributes: marginAttrs)
            }
        }

        // 3. Línea guía vertical azul punteada al arrastrar un marcador de la regla horizontal
        if let guideX = rulerGuideX {
            NSGraphicsContext.saveGraphicsState()
            let path = NSBezierPath()
            path.move(to: NSPoint(x: guideX, y: paperRect.minY))
            path.line(to: NSPoint(x: guideX, y: paperRect.maxY))
            path.lineWidth = 1.0
            let pattern: [CGFloat] = [4.0, 3.0]
            path.setLineDash(pattern, count: 2, phase: 0)
            NSColor(srgbRed: 0.09, green: 0.35, blue: 0.74, alpha: 0.75).setStroke()
            path.stroke()
            NSGraphicsContext.restoreGraphicsState()
        }

        // 4. Línea guía horizontal azul punteada al arrastrar un margen en la regla vertical
        if let guideY = rulerGuideY {
            NSGraphicsContext.saveGraphicsState()
            let path = NSBezierPath()
            path.move(to: NSPoint(x: paperRect.minX, y: guideY))
            path.line(to: NSPoint(x: paperRect.maxX, y: guideY))
            path.lineWidth = 1.0
            let pattern: [CGFloat] = [4.0, 3.0]
            path.setLineDash(pattern, count: 2, phase: 0)
            NSColor(srgbRed: 0.09, green: 0.35, blue: 0.74, alpha: 0.75).setStroke()
            path.stroke()
            NSGraphicsContext.restoreGraphicsState()
        }
    }
}

// MARK: - Subclase de NSTextView con Hoja Blanca Siempre Clara, Marca de Agua y Format Painter

private final class WordCanvasTextView: NSTextView {
    weak var wordController: WordEditorController?
    var isPageView: Bool = true
    var isEmbeddedColumn: Bool = false
    var pageLayout: DOCXPageLayout = .standardLetter
    var paperOriginX: CGFloat = 32
    var paperWidth: CGFloat = 612
    var rulerGuideX: CGFloat? = nil
    var rulerGuideY: CGFloat? = nil

    @MainActor
    static func deskBackdropColor() -> NSColor {
        WordPaperDrawer.lightDeskColor()
    }

    override func drawBackground(in rect: NSRect) {
        if isEmbeddedColumn {
            // Fondo transparente para que la hoja blanca y la marca de agua del host multicolumna se vean detrás
            return
        }

        // Hoja blanca de Microsoft Word SIEMPRE clara incluso en modo oscuro de macOS
        guard isPageView else {
            NSColor.white.setFill()
            rect.fill()
            WordPaperDrawer.drawPaperDecorations(
                in: bounds,
                dirtyRect: rect,
                pageLayout: pageLayout,
                rulerGuideX: rulerGuideX,
                rulerGuideY: rulerGuideY
            )
            return
        }

        WordPaperDrawer.lightDeskColor().setFill()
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
        shadow.shadowColor = NSColor.black.withAlphaComponent(0.12)
        shadow.shadowOffset = NSSize(width: 0, height: -2)
        shadow.shadowBlurRadius = 8
        shadow.set()
        NSColor.white.setFill()
        paperPath.fill()
        NSGraphicsContext.restoreGraphicsState()

        NSColor(white: 0.80, alpha: 0.95).setStroke()
        paperPath.lineWidth = 0.75
        paperPath.stroke()

        WordPaperDrawer.drawPaperDecorations(
            in: paperRect,
            dirtyRect: rect,
            pageLayout: pageLayout,
            rulerGuideX: rulerGuideX,
            rulerGuideY: rulerGuideY
        )
    }

    override func mouseUp(with event: NSEvent) {
        super.mouseUp(with: event)
        wordController?.applyFormatPainterIfArmed()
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

    override func menu(for event: NSEvent) -> NSMenu? {
        let loc = LocalizationManager.shared
        let menu = NSMenu(title: "MacDocs")
        let hasSelection = selectedRange().length > 0
        let editable = isEditable

        func makeItem(_ title: String, action: Selector, keyEquivalent: String = "", modifiers: NSEvent.ModifierFlags = [.command], systemImage: String? = nil, enabled: Bool = true) -> NSMenuItem {
            let item = NSMenuItem(title: title, action: enabled ? action : nil, keyEquivalent: keyEquivalent)
            item.target = self
            if !keyEquivalent.isEmpty { item.keyEquivalentModifierMask = modifiers }
            if let systemImage {
                item.image = NSImage(systemSymbolName: systemImage, accessibilityDescription: title)
            }
            return item
        }

        // 1. Portapapeles (igual a Google Docs)
        menu.addItem(makeItem(loc.text(es: "Cortar", en: "Cut"), action: #selector(ctxCut(_:)), keyEquivalent: "x", systemImage: "scissors", enabled: editable && hasSelection))
        menu.addItem(makeItem(loc.text(es: "Copiar", en: "Copy"), action: #selector(copy(_:)), keyEquivalent: "c", systemImage: "doc.on.doc"))
        menu.addItem(makeItem(loc.text(es: "Pegar", en: "Paste"), action: #selector(ctxPasteRich(_:)), keyEquivalent: "v", systemImage: "doc.on.clipboard", enabled: editable))
        menu.addItem(makeItem(loc.text(es: "Pegar sin formato", en: "Paste without formatting"), action: #selector(ctxPastePlain(_:)), keyEquivalent: "v", modifiers: [.command, .shift], systemImage: "doc.plaintext", enabled: editable))
        if hasSelection && editable {
            menu.addItem(makeItem(loc.text(es: "Eliminar", en: "Delete"), action: #selector(delete(_:)), systemImage: "trash"))
        }

        menu.addItem(.separator())

        // 2. Formato (submenú estilo Google Docs)
        let formatItem = NSMenuItem(title: loc.text(es: "Formato", en: "Format"), action: nil, keyEquivalent: "")
        formatItem.image = NSImage(systemSymbolName: "textformat", accessibilityDescription: nil)
        let formatMenu = NSMenu()
        formatMenu.addItem(makeItem(loc.text(es: "Negrita", en: "Bold"), action: #selector(ctxBold(_:)), keyEquivalent: "b", systemImage: "bold", enabled: editable))
        formatMenu.addItem(makeItem(loc.text(es: "Cursiva", en: "Italic"), action: #selector(ctxItalic(_:)), keyEquivalent: "i", systemImage: "italic", enabled: editable))
        formatMenu.addItem(makeItem(loc.text(es: "Subrayado", en: "Underline"), action: #selector(ctxUnderline(_:)), keyEquivalent: "u", systemImage: "underline", enabled: editable))
        formatMenu.addItem(makeItem(loc.text(es: "Tachado", en: "Strikethrough"), action: #selector(ctxStrikethrough(_:)), systemImage: "strikethrough", enabled: editable))
        formatMenu.addItem(.separator())
        formatMenu.addItem(makeItem(loc.text(es: "Borrar formato", en: "Clear formatting"), action: #selector(ctxClearFormatting(_:)), systemImage: "eraser", enabled: editable))
        formatItem.submenu = formatMenu
        menu.addItem(formatItem)

        // 3. Alineación
        let alignItem = NSMenuItem(title: loc.text(es: "Alineación", en: "Align"), action: nil, keyEquivalent: "")
        alignItem.image = NSImage(systemSymbolName: "text.alignleft", accessibilityDescription: nil)
        let alignMenu = NSMenu()
        alignMenu.addItem(makeItem(loc.text(es: "Izquierda", en: "Left"), action: #selector(ctxAlignLeft(_:)), systemImage: "text.alignleft", enabled: editable))
        alignMenu.addItem(makeItem(loc.text(es: "Centrar", en: "Center"), action: #selector(ctxAlignCenter(_:)), systemImage: "text.aligncenter", enabled: editable))
        alignMenu.addItem(makeItem(loc.text(es: "Derecha", en: "Right"), action: #selector(ctxAlignRight(_:)), systemImage: "text.alignright", enabled: editable))
        alignMenu.addItem(makeItem(loc.text(es: "Justificar", en: "Justify"), action: #selector(ctxAlignJustify(_:)), systemImage: "text.justify", enabled: editable))
        alignItem.submenu = alignMenu
        menu.addItem(alignItem)

        menu.addItem(.separator())

        // 4. Insertar (Enlace, Imagen)
        menu.addItem(makeItem(loc.text(es: "Insertar enlace…", en: "Insert link…"), action: #selector(ctxInsertLink(_:)), keyEquivalent: "k", systemImage: "link", enabled: editable))
        menu.addItem(makeItem(loc.text(es: "Insertar imagen…", en: "Insert image…"), action: #selector(ctxInsertImage(_:)), systemImage: "photo", enabled: editable))

        menu.addItem(.separator())

        // 5. Seleccionar todo / Buscar / Estadísticas
        menu.addItem(makeItem(loc.text(es: "Seleccionar todo", en: "Select all"), action: #selector(selectAll(_:)), keyEquivalent: "a", systemImage: "selection.pin.in.out"))
        menu.addItem(makeItem(loc.text(es: "Buscar y reemplazar…", en: "Find and replace…"), action: #selector(ctxFind(_:)), keyEquivalent: "f", systemImage: "magnifyingglass"))
        menu.addItem(makeItem(loc.text(es: "Conteo de palabras", en: "Word count"), action: #selector(ctxStats(_:)), systemImage: "text.word.spacing"))

        return menu
    }

    @objc private func ctxCut(_ sender: Any?) { wordController?.cut() }
    @objc private func ctxPasteRich(_ sender: Any?) { wordController?.pasteRich() }
    @objc private func ctxPastePlain(_ sender: Any?) { wordController?.pastePlainText() }
    @objc private func ctxBold(_ sender: Any?) { wordController?.toggleBold() }
    @objc private func ctxItalic(_ sender: Any?) { wordController?.toggleItalic() }
    @objc private func ctxUnderline(_ sender: Any?) { wordController?.toggleUnderline() }
    @objc private func ctxStrikethrough(_ sender: Any?) { wordController?.toggleStrikethrough() }
    @objc private func ctxClearFormatting(_ sender: Any?) { wordController?.clearFormatting() }
    @objc private func ctxAlignLeft(_ sender: Any?) { wordController?.applyAlignment(.left) }
    @objc private func ctxAlignCenter(_ sender: Any?) { wordController?.applyAlignment(.center) }
    @objc private func ctxAlignRight(_ sender: Any?) { wordController?.applyAlignment(.right) }
    @objc private func ctxAlignJustify(_ sender: Any?) { wordController?.applyAlignment(.justified) }
    @objc private func ctxInsertLink(_ sender: Any?) { NotificationCenter.default.post(name: .standaloneOfficeAction, object: StandaloneOfficeMenuAction.insertLink.rawValue) }
    @objc private func ctxInsertImage(_ sender: Any?) { wordController?.insertImageFromDisk() }
    @objc private func ctxFind(_ sender: Any?) { NotificationCenter.default.post(name: .standaloneOfficeAction, object: StandaloneOfficeMenuAction.find.rawValue) }
    @objc private func ctxStats(_ sender: Any?) { NotificationCenter.default.post(name: .standaloneOfficeAction, object: StandaloneOfficeMenuAction.showStats.rawValue) }
}

// MARK: - Vista Contenedora Multicolumna (2 o 3 Columnas Reales Enlazadas)

private final class WordMultiColumnHostView: NSView {
    override var isFlipped: Bool { true }

    var isPageView: Bool = true
    var pageLayout: DOCXPageLayout = .standardLetter
    var paperOriginX: CGFloat = 32
    var paperWidth: CGFloat = 612
    var rulerGuideX: CGFloat? = nil
    var rulerGuideY: CGFloat? = nil
    var columnTextViews: [WordCanvasTextView] = []
    let columnGutterPt: CGFloat = 24

    func layoutColumns(canvasWidth: CGFloat, minHeight: CGFloat) {
        let cols = max(2, min(3, pageLayout.columnCount))
        let paperW = isPageView ? paperWidth : canvasWidth
        let paperX = isPageView ? paperOriginX : 0
        let leftM = isPageView ? min(pageLayout.marginLeftPt, paperW * 0.22) : 24
        let rightM = isPageView ? min(pageLayout.marginRightPt, paperW * 0.22) : 24
        let topM = isPageView ? (16 + max(20, pageLayout.marginTopPt)) : 24
        let bottomM = isPageView ? (16 + max(20, pageLayout.marginBottomPt)) : 24

        let writableW = max(160, paperW - leftM - rightM)
        let colW = max(80, floor((writableW - columnGutterPt * CGFloat(cols - 1)) / CGFloat(cols)))

        // Calcula altura balanceada de las columnas según el contenido real del textStorage
        var balancedColH = max(360, pageLayout.pageHeightPt - pageLayout.marginTopPt - pageLayout.marginBottomPt)
        if let firstTV = columnTextViews.first,
           let lm = firstTV.layoutManager,
           let firstContainer = firstTV.textContainer {
            // Mide la altura total a 1 ancho de columna para balancear entre cols
            let measureContainer = NSTextContainer(containerSize: NSSize(width: colW, height: .greatestFiniteMagnitude))
            let tempStorage = NSTextStorage(attributedString: firstTV.attributedString())
            let tempLM = NSLayoutManager()
            tempStorage.addLayoutManager(tempLM)
            tempLM.addTextContainer(measureContainer)
            tempLM.ensureLayout(for: measureContainer)
            let usedRect = tempLM.usedRect(for: measureContainer)
            let estPerCol = ceil(usedRect.height / CGFloat(cols)) + 36
            balancedColH = max(260, estPerCol)
            _ = firstContainer
            _ = lm
        }

        let totalHeight = max(minHeight, topM + balancedColH + bottomM, isPageView ? (pageLayout.pageHeightPt + 32) : minHeight)
        if abs(frame.width - canvasWidth) > 1 || abs(frame.height - totalHeight) > 1 {
            setFrameSize(NSSize(width: canvasWidth, height: totalHeight))
        }

        for (idx, tv) in columnTextViews.enumerated() {
            let x = paperX + leftM + CGFloat(idx) * (colW + columnGutterPt)
            let isLast = (idx == columnTextViews.count - 1)
            let h = isLast ? max(balancedColH, totalHeight - topM - bottomM) : balancedColH
            tv.frame = NSRect(x: x, y: topM, width: colW, height: h)
            tv.textContainer?.containerSize = NSSize(width: colW, height: isLast ? .greatestFiniteMagnitude : h)
        }
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        if isPageView {
            WordPaperDrawer.lightDeskColor().setFill()
            dirtyRect.fill()

            let clampedX = max(12, paperOriginX)
            let clampedW = max(200, min(paperWidth, bounds.width - 24))
            let paperRect = NSRect(
                x: clampedX,
                y: 16,
                width: clampedW,
                height: max(260, bounds.height - 32)
            )
            let paperPath = NSBezierPath(roundedRect: paperRect, xRadius: 3, yRadius: 3)

            NSGraphicsContext.saveGraphicsState()
            let shadow = NSShadow()
            shadow.shadowColor = NSColor.black.withAlphaComponent(0.12)
            shadow.shadowOffset = NSSize(width: 0, height: -2)
            shadow.shadowBlurRadius = 8
            shadow.set()
            NSColor.white.setFill()
            paperPath.fill()
            NSGraphicsContext.restoreGraphicsState()

            NSColor(white: 0.80, alpha: 0.95).setStroke()
            paperPath.lineWidth = 0.75
            paperPath.stroke()

            WordPaperDrawer.drawPaperDecorations(
                in: paperRect,
                dirtyRect: dirtyRect,
                pageLayout: pageLayout,
                rulerGuideX: rulerGuideX,
                rulerGuideY: rulerGuideY
            )

            // Divisores sutiles entre columnas
            drawColumnDividers(in: paperRect)
        } else {
            NSColor.white.setFill()
            dirtyRect.fill()
            WordPaperDrawer.drawPaperDecorations(
                in: bounds,
                dirtyRect: dirtyRect,
                pageLayout: pageLayout,
                rulerGuideX: rulerGuideX,
                rulerGuideY: rulerGuideY
            )
            drawColumnDividers(in: bounds)
        }
    }

    private func drawColumnDividers(in paperRect: NSRect) {
        guard columnTextViews.count > 1 else { return }
        NSColor(white: 0.86, alpha: 0.9).setStroke()
        for idx in 0..<(columnTextViews.count - 1) {
            let leftCol = columnTextViews[idx].frame
            let rightCol = columnTextViews[idx + 1].frame
            let midX = (leftCol.maxX + rightCol.minX) / 2.0
            let line = NSBezierPath()
            line.move(to: NSPoint(x: midX, y: leftCol.minY))
            line.line(to: NSPoint(x: midX, y: max(leftCol.maxY, paperRect.maxY - max(24, pageLayout.marginBottomPt))))
            line.lineWidth = 0.6
            line.stroke()
        }
    }
}

// MARK: - Vista Imprimible / Exportable PDF con Encabezado, Pie y Marca de Agua

private final class WordPrintableTextView: NSTextView {
    var pageLayout: DOCXPageLayout = .standardLetter

    override func drawBackground(in rect: NSRect) {
        NSColor.white.setFill()
        rect.fill()
        WordPaperDrawer.drawPaperDecorations(
            in: bounds,
            dirtyRect: rect,
            pageLayout: pageLayout,
            rulerGuideX: nil
        )
    }
}

// MARK: - Controlador del Editor Nativo de Word (NSTextView + OOXML)

@MainActor
@Observable
public final class WordEditorController {
    public weak var textView: NSTextView?
    public weak var scrollView: NSScrollView?
    fileprivate weak var multiColumnHostView: WordMultiColumnHostView?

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
    public var characterSpacingPt: CGFloat = 0.0

    // Format Painter
    public var formatPainterMode: WordFormatPainterMode = .off
    private var capturedFormatAttributes: [NSAttributedString.Key: Any]? = nil

    // Reglas horizontal y vertical interactivas (geometría sincronizada + sangrías/tabulaciones del párrafo activo)
    public var rulerPaperOriginXInViewport: CGFloat = 32
    public var rulerEffectivePaperWidthPt: CGFloat = 612
    public var rulerPaperOriginYInViewport: CGFloat = 16
    public var rulerEffectivePaperHeightPt: CGFloat = 792
    public var rulerWidthScale: CGFloat = 1.0
    public var rulerZoomScale: CGFloat = 1.0
    public var activeFirstLineIndentPt: CGFloat = 0
    public var activeLeftIndentPt: CGFloat = 0
    public var activeRightIndentPt: CGFloat = 0
    public var activeTabStopsPt: [CGFloat] = []
    public var activeRulerGuideXInDocPt: CGFloat? = nil
    public var activeRulerGuideYInDocPt: CGFloat? = nil

    // Índice de encabezados (Outline Sidebar) y notas al pie
    public var outlineHeadings: [WordOutlineHeading] = []
    private var footnoteCounter: Int = 0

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
        formatPainterMode = .off
        capturedFormatAttributes = nil
        characterSpacingPt = 0
        activeFirstLineIndentPt = 0
        activeLeftIndentPt = 0
        activeRightIndentPt = 0
        activeTabStopsPt = []
        activeRulerGuideXInDocPt = nil
        activeRulerGuideYInDocPt = nil
        outlineHeadings = []
        footnoteCounter = 0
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
        rebuildOutlineHeadings(from: doc.attributedString)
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
        rebuildOutlineHeadings(from: normalized)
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

        if let kern = attrs[.kern] as? NSNumber {
            characterSpacingPt = CGFloat(kern.doubleValue)
        } else {
            characterSpacingPt = 0.0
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
            activeFirstLineIndentPt = max(0, para.firstLineHeadIndent)
            activeLeftIndentPt = max(0, para.headIndent)
            activeRightIndentPt = para.tailIndent < 0 ? abs(para.tailIndent) : 0
            activeTabStopsPt = para.tabStops
                .map(\.location)
                .filter { $0 > 1 && $0 < max(pageLayout.contentWidthPt, 180) }
                .sorted()
        } else {
            alignment = .left
            lineSpacing = 1.0
            activeFirstLineIndentPt = 0
            activeLeftIndentPt = 0
            activeRightIndentPt = 0
            activeTabStopsPt = []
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

    public func syncRulerViewportOrigin() {
        guard let sv = scrollView else { return }
        let zoom = max(0.25, sv.magnification)
        let scrollOffsetX = sv.contentView.bounds.origin.x
        let docPaperX: CGFloat
        if let host = multiColumnHostView {
            docPaperX = isPageView ? host.paperOriginX : 0
        } else if let canvasTV = textView as? WordCanvasTextView {
            docPaperX = isPageView ? canvasTV.paperOriginX : 0
        } else {
            docPaperX = 0
        }
        let originInViewport = (docPaperX - scrollOffsetX) * zoom
        if abs(rulerPaperOriginXInViewport - originInViewport) > 0.5 {
            rulerPaperOriginXInViewport = originInViewport
        }

        let scrollOffsetY = sv.contentView.bounds.origin.y
        let docPaperY: CGFloat = isPageView ? 16 : 0
        let originYInViewport = (docPaperY - scrollOffsetY) * zoom
        if abs(rulerPaperOriginYInViewport - originYInViewport) > 0.5 {
            rulerPaperOriginYInViewport = originYInViewport
        }

        let effectiveH: CGFloat
        if let host = multiColumnHostView {
            effectiveH = isPageView ? max(260, host.bounds.height - 32) : max(260, host.bounds.height)
        } else if let tv = textView {
            let visibleHeight = sv.contentView.bounds.height
            let minSheetH = max(pageLayout.pageHeightPt, visibleHeight - 32)
            effectiveH = isPageView ? max(tv.bounds.height - 32, minSheetH, 260) : max(tv.bounds.height, 260)
        } else {
            effectiveH = max(360, pageLayout.pageHeightPt)
        }
        if abs(rulerEffectivePaperHeightPt - effectiveH) > 0.5 {
            rulerEffectivePaperHeightPt = effectiveH
        }

        if abs(rulerZoomScale - zoom) > 0.005 {
            rulerZoomScale = zoom
        }
    }

    public func setRulerGuideY(_ docPaperLocalY: CGFloat?) {
        let docY: CGFloat? = docPaperLocalY.map { (isPageView ? 16 : 0) + $0 }
        activeRulerGuideYInDocPt = docY
        if let host = multiColumnHostView {
            host.rulerGuideY = docY
            host.needsDisplay = true
        } else if let canvasTV = textView as? WordCanvasTextView {
            canvasTV.rulerGuideY = docY
            canvasTV.needsDisplay = true
        }
    }

    public func setRulerGuideX(_ docPaperLocalX: CGFloat?) {
        let docX: CGFloat?
        if let localX = docPaperLocalX {
            if let host = multiColumnHostView {
                docX = (isPageView ? host.paperOriginX : 0) + localX
            } else if let canvasTV = textView as? WordCanvasTextView {
                docX = (isPageView ? canvasTV.paperOriginX : 0) + localX
            } else {
                docX = localX
            }
        } else {
            docX = nil
        }
        activeRulerGuideXInDocPt = docX
        if let host = multiColumnHostView {
            host.rulerGuideX = docX
            host.needsDisplay = true
        } else if let canvasTV = textView as? WordCanvasTextView {
            canvasTV.rulerGuideX = docX
            canvasTV.needsDisplay = true
        }
    }

    public func updatePageMargins() {
        guard let sv = scrollView else { return }
        let visibleBounds = sv.contentView.bounds
        let visibleWidth = max(visibleBounds.width, 200)
        let unmagnifiedViewportWidth = max(sv.bounds.width, 320)
        let minHeight = max(360, visibleBounds.height)

        let targetPaperWidth = max(320, pageLayout.pageWidthPt)
        let effectivePaperWidth = isPageView
            ? min(targetPaperWidth, max(280, unmagnifiedViewportWidth - 32))
            : visibleWidth
        let widthScale = isPageView ? (effectivePaperWidth / targetPaperWidth) : 1.0

        let scaledLeft = max(18, floor(pageLayout.marginLeftPt * widthScale))
        let scaledRight = max(18, floor(pageLayout.marginRightPt * widthScale))
        let avgHorizontalMargin = floor((scaledLeft + scaledRight) / 2.0)
        let scaledTop = max(20, floor(pageLayout.marginTopPt * widthScale))

        // Modo Multicolumna (2 o 3 columnas enlazadas)
        if let host = multiColumnHostView {
            sv.backgroundColor = isPageView ? WordCanvasTextView.deskBackdropColor() : NSColor.white
            let minCanvasWidth = isPageView ? (effectivePaperWidth + 40) : visibleWidth
            let canvasWidth = max(visibleWidth, minCanvasWidth)
            let needsHScroll = isPageView && (minCanvasWidth > visibleWidth + 2)
            if sv.hasHorizontalScroller != needsHScroll {
                sv.hasHorizontalScroller = needsHScroll
            }
            let deskMargin = isPageView ? max(20, floor((canvasWidth - effectivePaperWidth) / 2.0)) : 0
            host.isPageView = isPageView
            host.pageLayout = pageLayout
            host.paperOriginX = deskMargin
            host.paperWidth = effectivePaperWidth
            host.layoutColumns(canvasWidth: canvasWidth, minHeight: minHeight)
            rulerEffectivePaperWidthPt = effectivePaperWidth
            rulerWidthScale = widthScale
            syncRulerViewportOrigin()
            return
        }

        guard let tv = textView else { return }

        if isPageView {
            sv.backgroundColor = WordCanvasTextView.deskBackdropColor()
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

        rulerEffectivePaperWidthPt = effectivePaperWidth
        rulerWidthScale = widthScale
        syncRulerViewportOrigin()
    }

    // MARK: - Acciones Interactivas de la Regla Horizontal (Márgenes, Sangrías, Tabulaciones)

    public func setLeftMarginPt(_ newMarginPt: CGFloat) {
        let maxAllowed = max(24, pageLayout.pageWidthPt - pageLayout.marginRightPt - 140)
        let clamped = min(max(18, newMarginPt.rounded()), maxAllowed)
        guard abs(pageLayout.marginLeftPt - clamped) >= 0.5 else { return }
        pageLayout.marginLeftPt = clamped
        hasUnsavedChanges = true
        updatePageMargins()
    }

    public func setRightMarginPt(_ newMarginPt: CGFloat) {
        let maxAllowed = max(24, pageLayout.pageWidthPt - pageLayout.marginLeftPt - 140)
        let clamped = min(max(18, newMarginPt.rounded()), maxAllowed)
        guard abs(pageLayout.marginRightPt - clamped) >= 0.5 else { return }
        pageLayout.marginRightPt = clamped
        hasUnsavedChanges = true
        updatePageMargins()
    }

    public func setTopMarginPt(_ newMarginPt: CGFloat) {
        let maxAllowed = max(24, pageLayout.pageHeightPt - pageLayout.marginBottomPt - 140)
        let clamped = min(max(18, newMarginPt.rounded()), maxAllowed)
        guard abs(pageLayout.marginTopPt - clamped) >= 0.5 else { return }
        pageLayout.marginTopPt = clamped
        hasUnsavedChanges = true
        updatePageMargins()
        multiColumnHostView?.needsDisplay = true
        textView?.needsDisplay = true
    }

    public func setBottomMarginPt(_ newMarginPt: CGFloat) {
        let maxAllowed = max(24, pageLayout.pageHeightPt - pageLayout.marginTopPt - 140)
        let clamped = min(max(18, newMarginPt.rounded()), maxAllowed)
        guard abs(pageLayout.marginBottomPt - clamped) >= 0.5 else { return }
        pageLayout.marginBottomPt = clamped
        hasUnsavedChanges = true
        updatePageMargins()
        multiColumnHostView?.needsDisplay = true
        textView?.needsDisplay = true
    }

    public func applyParagraphFirstLineIndent(_ indentPt: CGFloat) {
        let clamped = min(max(0, indentPt.rounded()), max(40, pageLayout.contentWidthPt - 40))
        activeFirstLineIndentPt = clamped
        mutateActiveParagraphStyle { mutable in
            mutable.firstLineHeadIndent = clamped
        }
    }

    public func applyParagraphLeftIndent(_ indentPt: CGFloat) {
        let clamped = min(max(0, indentPt.rounded()), max(40, pageLayout.contentWidthPt - 40))
        activeLeftIndentPt = clamped
        mutateActiveParagraphStyle { mutable in
            mutable.headIndent = clamped
        }
    }

    public func applyParagraphBothLeftIndents(newHeadIndentPt: CGFloat) {
        let delta = newHeadIndentPt - activeLeftIndentPt
        let maxIndent = max(40, pageLayout.contentWidthPt - 40)
        let nextHead = min(max(0, newHeadIndentPt.rounded()), maxIndent)
        let nextFirst = min(max(0, (activeFirstLineIndentPt + delta).rounded()), maxIndent)
        activeLeftIndentPt = nextHead
        activeFirstLineIndentPt = nextFirst
        mutateActiveParagraphStyle { mutable in
            mutable.headIndent = nextHead
            mutable.firstLineHeadIndent = nextFirst
        }
    }

    public func applyParagraphRightIndent(_ insetFromRightPt: CGFloat) {
        let clamped = min(max(0, insetFromRightPt.rounded()), max(40, pageLayout.contentWidthPt - 40))
        activeRightIndentPt = clamped
        mutateActiveParagraphStyle { mutable in
            mutable.tailIndent = clamped > 0.5 ? -clamped : 0
        }
    }

    public func addParagraphTabStop(atPt locationPt: CGFloat) {
        let clamped = min(max(8, locationPt.rounded()), max(40, pageLayout.contentWidthPt - 8))
        guard !activeTabStopsPt.contains(where: { abs($0 - clamped) < 6 }) else { return }
        var updated = activeTabStopsPt
        updated.append(clamped)
        updated.sort()
        activeTabStopsPt = updated
        mutateActiveParagraphStyle { mutable in
            mutable.tabStops = updated.map { NSTextTab(textAlignment: .left, location: $0) }
        }
    }

    public func moveParagraphTabStop(atIndex index: Int, toPt locationPt: CGFloat) {
        guard index >= 0, index < activeTabStopsPt.count else { return }
        let clamped = min(max(8, locationPt.rounded()), max(40, pageLayout.contentWidthPt - 8))
        var updated = activeTabStopsPt
        updated[index] = clamped
        updated.sort()
        activeTabStopsPt = updated
        mutateActiveParagraphStyle { mutable in
            mutable.tabStops = updated.map { NSTextTab(textAlignment: .left, location: $0) }
        }
    }

    public func removeParagraphTabStop(atIndex index: Int) {
        guard index >= 0, index < activeTabStopsPt.count else { return }
        var updated = activeTabStopsPt
        updated.remove(at: index)
        activeTabStopsPt = updated
        mutateActiveParagraphStyle { mutable in
            mutable.tabStops = updated.map { NSTextTab(textAlignment: .left, location: $0) }
        }
    }

    private func mutateActiveParagraphStyle(_ transform: (NSMutableParagraphStyle) -> Void) {
        guard let tv = textView, let storage = tv.textStorage else { return }
        let nsString = storage.string as NSString
        let paraRange = nsString.paragraphRange(for: tv.selectedRange())
        if paraRange.length > 0 {
            if tv.shouldChangeText(in: paraRange, replacementString: nil) {
                storage.beginEditing()
                storage.enumerateAttribute(.paragraphStyle, in: paraRange) { value, subRange, _ in
                    let mutable = ((value as? NSParagraphStyle)?.mutableCopy() as? NSMutableParagraphStyle) ?? NSMutableParagraphStyle()
                    transform(mutable)
                    storage.addAttribute(.paragraphStyle, value: mutable, range: subRange)
                }
                storage.endEditing()
                tv.didChangeText()
            }
        }
        let mutable = ((tv.typingAttributes[.paragraphStyle] as? NSParagraphStyle)?.mutableCopy() as? NSMutableParagraphStyle) ?? NSMutableParagraphStyle()
        transform(mutable)
        tv.typingAttributes[.paragraphStyle] = mutable
        hasUnsavedChanges = true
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
        let trimmed = family.trimmingCharacters(in: .whitespacesAndNewlines)
        let matched = PreviewFontFamily.matching(familyName: trimmed)
        selectedFontFamily = matched
        let isCustomFamily = matched == .system
            && !trimmed.isEmpty
            && trimmed.lowercased() != "system"
            && trimmed.lowercased() != "sistema"
        let resolvedFamilyLabel = isCustomFamily ? trimmed : matched.familyName
        selectedFontFamilyName = resolvedFamilyLabel

        func resolveFont(from currentFont: NSFont) -> NSFont {
            let traits = NSFontManager.shared.traits(of: currentFont)
            let isBoldTrait = traits.contains(.boldFontMask)
            let isItalicTrait = traits.contains(.italicFontMask)
            let size = currentFont.pointSize
            return PreviewFontResolver.resolveNSFont(
                familyName: resolvedFamilyLabel,
                size: size,
                weight: isBoldTrait ? .bold : .regular,
                italic: isItalicTrait
            )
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

    // MARK: - 20 Herramientas Avanzadas de Microsoft Word / Google Docs

    /// 1. Format Painter (captura formato en cursor/selección y lo aplica a la siguiente selección; soporta bloqueo continuo).
    public func toggleFormatPainter(locked: Bool = false) {
        let loc = LocalizationManager.shared
        if formatPainterMode != .off && !locked {
            cancelFormatPainter()
            return
        }
        guard let tv = textView else { return }
        let inspected = effectiveAttributesForInspection(in: tv)
        let keysToCopy: [NSAttributedString.Key] = [
            .font, .docxOriginalFontFamily, .foregroundColor, .backgroundColor,
            .underlineStyle, .strikethroughStyle, .superscript, .kern, .paragraphStyle
        ]
        var captured: [NSAttributedString.Key: Any] = [:]
        for key in keysToCopy {
            if let val = inspected[key] {
                captured[key] = val
            }
        }
        capturedFormatAttributes = captured
        formatPainterMode = locked ? .locked : .singleUse
        showToast(
            locked
                ? loc.text(es: "Copiar formato bloqueado (seleccioná varios tramos)", en: "Format Painter locked (select multiple spans)")
                : loc.text(es: "Copiar formato activo: seleccioná texto para aplicarlo", en: "Format Painter active: select text to apply")
        )
    }

    public func cancelFormatPainter() {
        formatPainterMode = .off
        capturedFormatAttributes = nil
    }

    public func applyFormatPainterIfArmed() {
        guard formatPainterMode != .off,
              let captured = capturedFormatAttributes,
              let tv = textView,
              let storage = tv.textStorage else { return }
        let sel = tv.selectedRange()
        guard sel.length > 0 else { return }

        if tv.shouldChangeText(in: sel, replacementString: nil) {
            storage.beginEditing()
            if captured[.backgroundColor] == nil {
                storage.removeAttribute(.backgroundColor, range: sel)
            }
            if captured[.underlineStyle] == nil {
                storage.removeAttribute(.underlineStyle, range: sel)
            }
            if captured[.strikethroughStyle] == nil {
                storage.removeAttribute(.strikethroughStyle, range: sel)
            }
            if captured[.superscript] == nil {
                storage.removeAttribute(.superscript, range: sel)
            }
            if captured[.kern] == nil {
                storage.removeAttribute(.kern, range: sel)
            }
            storage.addAttributes(captured, range: sel)
            storage.endEditing()
            tv.didChangeText()
            markDirtyAndSync()
        }

        if formatPainterMode == .singleUse {
            cancelFormatPainter()
            let loc = LocalizationManager.shared
            showToast(loc.text(es: "Formato aplicado", en: "Formatting applied"))
        }
    }

    /// 3. Editor en vivo de Encabezado y Pie de página (visual en hoja + persistido en DOCX e impresión).
    public func updateHeaderFooter(header: String, footer: String) {
        let cleanHeader = header.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanFooter = footer.trimmingCharacters(in: .whitespacesAndNewlines)
        pageLayout.headerText = cleanHeader.isEmpty ? nil : cleanHeader
        pageLayout.footerText = cleanFooter.isEmpty ? nil : cleanFooter
        hasUnsavedChanges = true
        updatePageMargins()
        textView?.needsDisplay = true
        multiColumnHostView?.needsDisplay = true
        let loc = LocalizationManager.shared
        showToast(loc.text(es: "Encabezado y pie actualizados", en: "Header & Footer updated"))
    }

    /// 4. Marca de agua diagonal en la hoja e impresión.
    public func applyWatermark(_ text: String?) {
        let clean = text?.trimmingCharacters(in: .whitespacesAndNewlines)
        pageLayout.watermarkText = (clean?.isEmpty == false) ? clean : nil
        hasUnsavedChanges = true
        updatePageMargins()
        textView?.needsDisplay = true
        multiColumnHostView?.needsDisplay = true
        let loc = LocalizationManager.shared
        if let wm = pageLayout.watermarkText {
            showToast(loc.text(es: "Marca de agua: \(wm)", en: "Watermark: \(wm)"))
        } else {
            showToast(loc.text(es: "Marca de agua eliminada", en: "Watermark removed"))
        }
    }

    /// 5. Diseño multicolumna (1 / 2 / 3 columnas).
    public func applyColumnCount(_ count: Int) {
        let clamped = min(max(1, count), 3)
        guard pageLayout.columnCount != clamped else { return }
        captureLiveSnapshot()
        pageLayout.columnCount = clamped
        hasUnsavedChanges = true
        let loc = LocalizationManager.shared
        showToast(
            clamped == 1
                ? loc.text(es: "Diseño de 1 columna", en: "1-Column layout")
                : loc.text(es: "Diseño de \(clamped) columnas", en: "\(clamped)-Column layout")
        )
    }

    /// 6. Espaciado entre caracteres / Kerning.
    public func applyCharacterSpacing(_ preset: WordCharacterSpacingPreset) {
        characterSpacingPt = preset.kernPt
        applyAttribute(.kern, value: preset.kernPt)
        showToast(preset.displayName)
    }

    /// 7. Sombreado y borde de recuadro alrededor del párrafo activo.
    public func applyParagraphBox(_ preset: WordParagraphBoxPreset) {
        guard let tv = textView, let storage = tv.textStorage else { return }
        let nsString = storage.string as NSString
        let paraRange = nsString.paragraphRange(for: tv.selectedRange())
        guard paraRange.length > 0 else { return }
        guard tv.shouldChangeText(in: paraRange, replacementString: nil) else { return }

        storage.beginEditing()
        storage.enumerateAttribute(.paragraphStyle, in: paraRange) { value, subRange, _ in
            let mutable = ((value as? NSParagraphStyle)?.mutableCopy() as? NSMutableParagraphStyle) ?? NSMutableParagraphStyle()
            // Mantiene bloques de tabla si el cursor está dentro de una tabla
            if mutable.textBlocks.contains(where: { $0 is NSTextTableBlock }) {
                return
            }
            switch preset {
            case .none:
                mutable.textBlocks = []
                storage.removeAttribute(.docxParagraphFillHex, range: subRange)
                storage.removeAttribute(.docxParagraphBorderBottomHex, range: subRange)
            case .accentInfo:
                let b = Self.makeStyledParagraphBlock(fillHex: "EFF6FF", borderHex: "93C5FD", borderWidth: 0.9, leftAccentWidth: 3.0, leftAccentHex: "185ABD")
                mutable.textBlocks = [b]
                storage.addAttribute(.docxParagraphFillHex, value: "EFF6FF", range: subRange)
            case .softGray:
                let b = Self.makeStyledParagraphBlock(fillHex: "F3F4F6", borderHex: "D1D5DB", borderWidth: 0.85, leftAccentWidth: 0.85, leftAccentHex: "D1D5DB")
                mutable.textBlocks = [b]
                storage.addAttribute(.docxParagraphFillHex, value: "F3F4F6", range: subRange)
            case .warmHighlight:
                let b = Self.makeStyledParagraphBlock(fillHex: "FFFBEB", borderHex: "FCD34D", borderWidth: 0.9, leftAccentWidth: 3.0, leftAccentHex: "D97706")
                mutable.textBlocks = [b]
                storage.addAttribute(.docxParagraphFillHex, value: "FFFBEB", range: subRange)
            case .leftAccentBar:
                let b = Self.makeStyledParagraphBlock(fillHex: "F8FAFC", borderHex: nil, borderWidth: 0, leftAccentWidth: 3.5, leftAccentHex: "185ABD")
                mutable.textBlocks = [b]
                storage.addAttribute(.docxParagraphFillHex, value: "F8FAFC", range: subRange)
            }
            storage.addAttribute(.paragraphStyle, value: mutable, range: subRange)
        }
        storage.endEditing()
        tv.didChangeText()
        markDirtyAndSync()
        showToast(preset.displayName)
    }

    private static func makeStyledParagraphBlock(
        fillHex: String,
        borderHex: String?,
        borderWidth: CGFloat,
        leftAccentWidth: CGFloat,
        leftAccentHex: String
    ) -> NSTextBlock {
        let block = NSTextBlock()
        block.setContentWidth(100, type: .percentageValueType)
        block.backgroundColor = OfficeColorCodec.nsColor(fromHex: fillHex)
        block.setWidth(10, type: .absoluteValueType, for: .padding, edge: .minX)
        block.setWidth(10, type: .absoluteValueType, for: .padding, edge: .maxX)
        block.setWidth(7, type: .absoluteValueType, for: .padding, edge: .minY)
        block.setWidth(7, type: .absoluteValueType, for: .padding, edge: .maxY)
        if let borderHex, borderWidth > 0, let bCol = OfficeColorCodec.nsColor(fromHex: borderHex) {
            for edge: NSRectEdge in [.minY, .maxY, .maxX] {
                block.setWidth(borderWidth, type: .absoluteValueType, for: .border, edge: edge)
                block.setBorderColor(bCol, for: edge)
            }
        }
        if leftAccentWidth > 0, let lCol = OfficeColorCodec.nsColor(fromHex: leftAccentHex) {
            block.setWidth(leftAccentWidth, type: .absoluteValueType, for: .border, edge: .minX)
            block.setBorderColor(lCol, for: .minX)
        }
        return block
    }

    /// 8. Letra capital (Drop Cap) clásica al inicio del párrafo activo.
    public func toggleDropCap() {
        let loc = LocalizationManager.shared
        guard let tv = textView, let storage = tv.textStorage, storage.length > 0 else { return }
        let nsString = storage.string as NSString
        let paraRange = nsString.paragraphRange(for: tv.selectedRange())
        guard paraRange.length > 0 else { return }

        // Encuentra la primera letra visible del párrafo
        var firstIdx = paraRange.location
        let paraEnd = paraRange.location + paraRange.length
        while firstIdx < paraEnd {
            let ch = nsString.character(at: firstIdx)
            if let scalar = UnicodeScalar(ch), CharacterSet.letters.contains(scalar) {
                break
            }
            firstIdx += 1
        }
        guard firstIdx < paraEnd else {
            showToast(loc.text(es: "El párrafo no tiene texto para letra capital", en: "Paragraph has no text for Drop Cap"), isError: true)
            return
        }

        let charRange = NSRange(location: firstIdx, length: 1)
        let existingFont = (storage.attribute(.font, at: firstIdx, effectiveRange: nil) as? NSFont)
            ?? NSFont.systemFont(ofSize: 13)
        let isAlreadyDropCap = existingFont.pointSize >= 30

        guard tv.shouldChangeText(in: charRange, replacementString: nil) else { return }
        storage.beginEditing()
        if isAlreadyDropCap {
            let normalFont = PreviewFontResolver.resolveNSFont(familyName: selectedFontFamilyName, size: 13, weight: .regular)
            storage.addAttributes([
                .font: normalFont,
                .foregroundColor: NSColor.black,
                .kern: 0
            ], range: charRange)
        } else {
            let dropFont = PreviewFontResolver.resolveNSFont(familyName: "Georgia", size: 36, weight: .bold)
            storage.addAttributes([
                .font: dropFont,
                .docxOriginalFontFamily: "Georgia",
                .foregroundColor: NSColor(srgbRed: 0.09, green: 0.35, blue: 0.74, alpha: 1.0),
                .kern: 1.5
            ], range: charRange)
        }
        storage.endEditing()
        tv.didChangeText()
        markDirtyAndSync()
        showToast(
            isAlreadyDropCap
                ? loc.text(es: "Letra capital quitada", en: "Drop Cap removed")
                : loc.text(es: "Letra capital aplicada", en: "Drop Cap applied")
        )
    }

    /// 9. Insertar hipervínculo clickable (`⌘K`).
    public func insertHyperlink(text: String, urlString: String) {
        let loc = LocalizationManager.shared
        let rawURL = urlString.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !rawURL.isEmpty else {
            showToast(loc.text(es: "Ingresá una URL válida", en: "Enter a valid URL"), isError: true)
            return
        }
        let normalizedURLString = rawURL.contains("://") || rawURL.hasPrefix("mailto:")
            ? rawURL
            : "https://\(rawURL)"
        guard let url = URL(string: normalizedURLString) else {
            showToast(loc.text(es: "La URL no es válida", en: "Invalid URL"), isError: true)
            return
        }

        let displayText = text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? rawURL : text
        var attrs = textView?.typingAttributes ?? [:]
        if attrs[.font] == nil {
            attrs[.font] = PreviewFontResolver.resolveNSFont(familyName: selectedFontFamilyName, size: CGFloat(selectedFontSize))
        }
        attrs[.link] = url
        attrs[.foregroundColor] = NSColor(srgbRed: 0.02, green: 0.39, blue: 0.76, alpha: 1.0)
        attrs[.underlineStyle] = NSUnderlineStyle.single.rawValue

        insertAttributedSnippet(NSAttributedString(string: displayText, attributes: attrs))
        showToast(loc.text(es: "Enlace insertado", en: "Hyperlink inserted"))
    }

    public func currentSelectedTextForLink() -> String {
        guard let tv = textView, tv.selectedRange().length > 0 else { return "" }
        let ns = tv.string as NSString
        let safe = NSIntersectionRange(tv.selectedRange(), NSRange(location: 0, length: ns.length))
        return safe.length > 0 ? ns.substring(with: safe) : ""
    }

    /// 10. Insertar imagen desde disco (`NSOpenPanel` PNG/JPEG/HEIC -> `NSTextAttachment`).
    public func insertImageFromDisk() {
        let loc = LocalizationManager.shared
        let panel = NSOpenPanel()
        panel.title = loc.text(es: "Insertar imagen en el documento", en: "Insert Image into Document")
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.allowedContentTypes = [.png, .jpeg, .heic, .tiff, .gif, .bmp, .webP]
        guard panel.runModal() == .OK, let imgURL = panel.url else { return }

        guard let image = NSImage(contentsOf: imgURL) else {
            showToast(loc.text(es: "No se pudo leer la imagen seleccionada", en: "Could not read selected image"), isError: true)
            return
        }

        let maxW = max(180, pageLayout.contentWidthPt - 12)
        var w = max(24, image.size.width)
        var h = max(24, image.size.height)
        if w > maxW {
            let scale = maxW / w
            w = maxW
            h = max(24, h * scale)
        }

        let attachment = NSTextAttachment()
        attachment.image = image
        attachment.bounds = CGRect(x: 0, y: 0, width: w, height: h)

        let snippet = NSMutableAttributedString(string: "\n", attributes: [.font: NSFont.systemFont(ofSize: 12), .foregroundColor: NSColor.black])
        snippet.append(NSAttributedString(attachment: attachment))
        snippet.append(NSAttributedString(string: "\n", attributes: [.font: NSFont.systemFont(ofSize: 12), .foregroundColor: NSColor.black]))
        insertAttributedSnippet(snippet)
        showToast(loc.text(es: "Imagen insertada", en: "Image inserted"))
    }

    /// 11. Insertar Cuadro de Llamada / Aviso (Nota, Consejo, Advertencia, Importante).
    public func insertCalloutBox(_ kind: WordCalloutKind) {
        let block = Self.makeStyledParagraphBlock(
            fillHex: kind.fillHex,
            borderHex: kind.accentHex,
            borderWidth: 0.6,
            leftAccentWidth: 4.0,
            leftAccentHex: kind.accentHex
        )

        let para = NSMutableParagraphStyle()
        para.textBlocks = [block]
        para.lineHeightMultiple = 1.2
        para.paragraphSpacing = 4

        let accentColor = OfficeColorCodec.nsColor(fromHex: kind.accentHex) ?? NSColor.systemBlue
        let headerFont = PreviewFontResolver.resolveNSFont(familyName: selectedFontFamilyName, size: 11.5, weight: .bold)
        let bodyFont = PreviewFontResolver.resolveNSFont(familyName: selectedFontFamilyName, size: 12.5, weight: .regular)

        let snippet = NSMutableAttributedString()
        snippet.append(NSAttributedString(string: "\n", attributes: [.font: bodyFont, .foregroundColor: NSColor.black]))
        snippet.append(NSAttributedString(string: "\(kind.headerLabel): ", attributes: [
            .font: headerFont,
            .foregroundColor: accentColor,
            .paragraphStyle: para,
            .docxParagraphFillHex: kind.fillHex
        ]))
        snippet.append(NSAttributedString(string: "\(kind.placeholderBody)\n", attributes: [
            .font: bodyFont,
            .foregroundColor: NSColor.black,
            .paragraphStyle: para,
            .docxParagraphFillHex: kind.fillHex
        ]))
        snippet.append(NSAttributedString(string: "\n", attributes: [.font: bodyFont, .foregroundColor: NSColor.black]))
        insertAttributedSnippet(snippet)
        showToast(kind.displayName)
    }

    /// 12. Insertar bloque de código monoespaciado con sombreado y borde editorial.
    public func insertCodeBlock() {
        let loc = LocalizationManager.shared
        let block = Self.makeStyledParagraphBlock(
            fillHex: "F4F5F7",
            borderHex: "D8DDE6",
            borderWidth: 0.85,
            leftAccentWidth: 0.85,
            leftAccentHex: "D8DDE6"
        )
        let para = NSMutableParagraphStyle()
        para.textBlocks = [block]
        para.lineHeightMultiple = 1.25

        let codeFont = PreviewFontResolver.resolveNSFont(familyName: "Menlo", size: 11.0, weight: .regular)
        let sample = loc.text(es: "// Escribí tu bloque de código aquí\nlet resultado = true\n", en: "// Write your code snippet here\nlet result = true\n")
        let snippet = NSMutableAttributedString()
        snippet.append(NSAttributedString(string: "\n", attributes: [.font: NSFont.systemFont(ofSize: 12), .foregroundColor: NSColor.black]))
        snippet.append(NSAttributedString(string: sample, attributes: [
            .font: codeFont,
            .docxOriginalFontFamily: "Menlo",
            .foregroundColor: NSColor(white: 0.14, alpha: 1.0),
            .paragraphStyle: para,
            .docxParagraphFillHex: "F4F5F7"
        ]))
        snippet.append(NSAttributedString(string: "\n", attributes: [.font: NSFont.systemFont(ofSize: 12), .foregroundColor: NSColor.black]))
        insertAttributedSnippet(snippet)
        showToast(loc.text(es: "Bloque de código insertado", en: "Code block inserted"))
    }

    /// 13. Insertar Plantilla Rápida o Bloque de Firma.
    public func insertQuickTemplate(_ kind: WordQuickTemplateKind) {
        let loc = LocalizationManager.shared
        let dateFormatter = DateFormatter()
        dateFormatter.dateStyle = .long
        let today = dateFormatter.string(from: Date())

        let titleFont = PreviewFontResolver.resolveNSFont(familyName: selectedFontFamilyName, size: 18, weight: .bold)
        let headingFont = PreviewFontResolver.resolveNSFont(familyName: selectedFontFamilyName, size: 13.5, weight: .bold)
        let labelFont = PreviewFontResolver.resolveNSFont(familyName: selectedFontFamilyName, size: 12, weight: .semibold)
        let bodyFont = PreviewFontResolver.resolveNSFont(familyName: selectedFontFamilyName, size: 12, weight: .regular)
        let mutedColor = NSColor(white: 0.42, alpha: 1.0)
        let accentColor = NSColor(srgbRed: 0.09, green: 0.35, blue: 0.74, alpha: 1.0)

        let pNormal = NSMutableParagraphStyle()
        pNormal.paragraphSpacing = 5
        pNormal.lineHeightMultiple = 1.15

        let snippet = NSMutableAttributedString()
        func appendLine(_ text: String, font: NSFont, color: NSColor = .black) {
            snippet.append(NSAttributedString(string: text + "\n", attributes: [
                .font: font,
                .foregroundColor: color,
                .paragraphStyle: pNormal
            ]))
        }

        switch kind {
        case .executiveMemo:
            appendLine(loc.text(es: "MEMORÁNDUM EJECUTIVO", en: "EXECUTIVE MEMORANDUM"), font: titleFont, color: accentColor)
            appendLine(loc.text(es: "Para: Equipo Directivo", en: "To: Leadership Team"), font: labelFont)
            appendLine(loc.text(es: "De: [Tu Nombre]", en: "From: [Your Name]"), font: labelFont)
            appendLine(loc.text(es: "Fecha: \(today)", en: "Date: \(today)"), font: labelFont)
            appendLine(loc.text(es: "Asunto: [Resumen del proyecto o decisión]", en: "Subject: [Project Update or Decision]"), font: labelFont)
            appendLine("────────────────────────────────────────", font: bodyFont, color: mutedColor)
            appendLine(loc.text(es: "Resumen Ejecutivo", en: "Executive Summary"), font: headingFont)
            appendLine(loc.text(es: "Describí aquí el contexto clave, objetivos y próximos pasos recomendados.", en: "Outline key context, objectives, and recommended next steps here."), font: bodyFont)
        case .meetingNotes:
            appendLine(loc.text(es: "Minuta de Reunión", en: "Meeting Notes"), font: titleFont, color: accentColor)
            appendLine(loc.text(es: "Fecha: \(today)  ·  Asistentes: [Nombres]", en: "Date: \(today)  ·  Attendees: [Names]"), font: bodyFont, color: mutedColor)
            appendLine(loc.text(es: "Agenda y Puntos Tratados", en: "Agenda & Discussion"), font: headingFont)
            appendLine(loc.text(es: "• Tema 1: [Notas principales]", en: "• Topic 1: [Key discussion notes]"), font: bodyFont)
            appendLine(loc.text(es: "• Tema 2: [Decisiones tomadas]", en: "• Topic 2: [Decisions reached]"), font: bodyFont)
            appendLine(loc.text(es: "Acciones y Responsables", en: "Action Items"), font: headingFont)
            appendLine(loc.text(es: "• [Responsable] — [Entregable] (Fecha límite)", en: "• [Owner] — [Deliverable] (Due date)"), font: bodyFont)
        case .formalLetter:
            appendLine(today, font: bodyFont, color: mutedColor)
            appendLine("", font: bodyFont)
            appendLine(loc.text(es: "Estimado/a [Nombre del destinatario],", en: "Dear [Recipient Name],"), font: labelFont)
            appendLine(loc.text(es: "Por medio de la presente me comunico con usted en relación con [motivo de la carta].", en: "I am writing to follow up regarding [purpose of the letter]."), font: bodyFont)
            appendLine(loc.text(es: "Quedo a disposición para ampliar cualquier detalle adicional que resulte necesario.", en: "Please let me know if you need any additional details or clarification."), font: bodyFont)
            appendLine(loc.text(es: "Atentamente,", en: "Sincerely,"), font: bodyFont)
            appendLine(loc.text(es: "[Tu Nombre y Cargo]", en: "[Your Name & Title]"), font: labelFont)
        case .signatureBlock:
            appendLine("", font: bodyFont)
            appendLine("──────────────────────────", font: bodyFont, color: mutedColor)
            appendLine(loc.text(es: "[Tu Nombre Completo]", en: "[Your Full Name]"), font: headingFont)
            appendLine(loc.text(es: "[Cargo / Departamento]", en: "[Title / Department]"), font: bodyFont, color: mutedColor)
            appendLine(loc.text(es: "correo@ejemplo.com · +1 (000) 000-0000", en: "email@example.com · +1 (000) 000-0000"), font: bodyFont, color: mutedColor)
        }

        insertAttributedSnippet(snippet)
        showToast(kind.displayName)
    }

    /// 14. Insertar sello de Número de Página o Conteo de Palabras.
    public func insertPageNumberStamp() {
        let loc = LocalizationManager.shared
        let estPages = max(1, Int(ceil(Double(max(1, stats.wordCount)) / 300.0)))
        let text = loc.text(es: "Página 1 de \(estPages)", en: "Page 1 of \(estPages)")
        let attrs = textView?.typingAttributes ?? [.font: NSFont.systemFont(ofSize: 12), .foregroundColor: NSColor.black]
        insertAttributedSnippet(NSAttributedString(string: text, attributes: attrs))
    }

    public func insertWordCountStamp() {
        let loc = LocalizationManager.shared
        updateWordAndCharCount()
        let text = loc.text(es: "\(stats.wordCount) palabras", en: "\(stats.wordCount) words")
        let attrs = textView?.typingAttributes ?? [.font: NSFont.systemFont(ofSize: 12), .foregroundColor: NSColor.black]
        insertAttributedSnippet(NSAttributedString(string: text, attributes: attrs))
    }

    /// 15. Conversor de Comillas Tipográficas (“…”) ↔ Comillas Rectas ("…") preservando formato.
    public func convertQuotes(toSmart: Bool) {
        let loc = LocalizationManager.shared
        guard let tv = textView, let storage = tv.textStorage, storage.length > 0 else { return }
        let targetRange = tv.selectedRange().length > 0
            ? tv.selectedRange()
            : NSRange(location: 0, length: storage.length)
        let originalSub = storage.attributedSubstring(from: targetRange)
        let rebuilt = NSMutableAttributedString()
        var convertedCount = 0
        var prevChar: Character = " "

        originalSub.enumerateAttributes(in: NSRange(location: 0, length: originalSub.length), options: []) { attrs, subRange, _ in
            let piece = (originalSub.string as NSString).substring(with: subRange)
            var out = ""
            out.reserveCapacity(piece.count)
            for ch in piece {
                if toSmart {
                    if ch == "\"" {
                        let isOpening = prevChar.isWhitespace || prevChar == "(" || prevChar == "[" || prevChar == "{" || prevChar == "—"
                        out.append(isOpening ? "“" : "”")
                        convertedCount += 1
                    } else if ch == "'" {
                        let isOpening = prevChar.isWhitespace || prevChar == "(" || prevChar == "["
                        out.append(isOpening ? "‘" : "’")
                        convertedCount += 1
                    } else {
                        out.append(ch)
                    }
                } else {
                    if ch == "“" || ch == "”" {
                        out.append("\"")
                        convertedCount += 1
                    } else if ch == "‘" || ch == "’" {
                        out.append("'")
                        convertedCount += 1
                    } else {
                        out.append(ch)
                    }
                }
                prevChar = ch
            }
            rebuilt.append(NSAttributedString(string: out, attributes: attrs))
        }

        guard convertedCount > 0 else {
            showToast(loc.text(es: "No se encontraron comillas para convertir", en: "No quotes found to convert"))
            return
        }
        guard tv.shouldChangeText(in: targetRange, replacementString: rebuilt.string) else { return }
        storage.beginEditing()
        storage.replaceCharacters(in: targetRange, with: rebuilt)
        storage.endEditing()
        tv.didChangeText()
        markDirtyAndSync()
        showToast(
            toSmart
                ? loc.text(es: "\(convertedCount) comillas convertidas a tipográficas", en: "Converted \(convertedCount) smart quotes")
                : loc.text(es: "\(convertedCount) comillas convertidas a rectas", en: "Converted \(convertedCount) straight quotes")
        )
    }

    /// 16. Limpiar ruido de formato (espacios dobles, espacios al final de línea, líneas en blanco redundantes).
    public func cleanFormattingNoise() {
        let loc = LocalizationManager.shared
        guard let tv = textView, let storage = tv.textStorage, storage.length > 0 else { return }
        let targetRange = tv.selectedRange().length > 0
            ? tv.selectedRange()
            : NSRange(location: 0, length: storage.length)
        let originalSub = storage.attributedSubstring(from: targetRange)
        let mutable = NSMutableAttributedString(attributedString: originalSub)
        let patterns: [(String, String)] = [
            (#"[ \t]+(?=\n)"#, ""),      // espacios sobrantes al final de cada línea
            (#" {2,}"#, " "),            // múltiples espacios consecutivos
            (#"\n{3,}"#, "\n\n")         // 3+ saltos de línea -> máximo 1 línea en blanco
        ]

        var totalFixes = 0
        for (pattern, replacement) in patterns {
            guard let regex = try? NSRegularExpression(pattern: pattern) else { continue }
            let fullNS = mutable.string as NSString
            let matches = regex.matches(in: mutable.string, range: NSRange(location: 0, length: fullNS.length))
            for match in matches.reversed() {
                mutable.replaceCharacters(in: match.range, with: replacement)
                totalFixes += 1
            }
        }

        guard totalFixes > 0 else {
            showToast(loc.text(es: "El texto ya está limpio", en: "Text is already clean"))
            return
        }
        guard tv.shouldChangeText(in: targetRange, replacementString: mutable.string) else { return }
        storage.beginEditing()
        storage.replaceCharacters(in: targetRange, with: mutable)
        storage.endEditing()
        tv.didChangeText()
        markDirtyAndSync()
        showToast(loc.text(es: "Limpieza completada (\(totalFixes) ajustes)", en: "Cleaned \(totalFixes) formatting issues"))
    }

    /// 17. Ordenar párrafos / líneas seleccionadas (A→Z o Z→A) conservando los atributos ricos de cada línea.
    public func sortSelectedParagraphs(ascending: Bool) {
        let loc = LocalizationManager.shared
        guard let tv = textView, let storage = tv.textStorage, storage.length > 0 else { return }
        let nsStr = storage.string as NSString
        let targetRange = tv.selectedRange().length > 0
            ? nsStr.paragraphRange(for: tv.selectedRange())
            : NSRange(location: 0, length: storage.length)

        var lines: [(text: String, attr: NSAttributedString, hadTrailingNewline: Bool)] = []
        var cursor = targetRange.location
        let endLoc = targetRange.location + targetRange.length

        while cursor < endLoc {
            let pRange = nsStr.paragraphRange(for: NSRange(location: cursor, length: 0))
            let clampedEnd = min(pRange.location + pRange.length, endLoc)
            let sliceRange = NSRange(location: pRange.location, length: max(0, clampedEnd - pRange.location))
            guard sliceRange.length > 0 else { break }

            let rawText = nsStr.substring(with: sliceRange)
            let hasNL = rawText.hasSuffix("\n")
            let contentRange = NSRange(location: sliceRange.location, length: hasNL ? sliceRange.length - 1 : sliceRange.length)
            let contentAttr = contentRange.length > 0
                ? storage.attributedSubstring(from: contentRange)
                : NSAttributedString()
            lines.append((contentAttr.string, contentAttr, hasNL))
            cursor = clampedEnd
        }

        guard lines.count > 1 else {
            showToast(loc.text(es: "Seleccioná 2 o más líneas para ordenar", en: "Select 2 or more lines to sort"), isError: true)
            return
        }

        let sorted = lines.sorted { a, b in
            let cmp = a.text.trimmingCharacters(in: .whitespaces).localizedStandardCompare(b.text.trimmingCharacters(in: .whitespaces))
            return ascending ? (cmp == .orderedAscending) : (cmp == .orderedDescending)
        }

        let hadFinalNL = lines.last?.hadTrailingNewline ?? false
        let rebuilt = NSMutableAttributedString()
        for (idx, item) in sorted.enumerated() {
            rebuilt.append(item.attr)
            if idx < sorted.count - 1 || hadFinalNL {
                let nlAttrs: [NSAttributedString.Key: Any] = item.attr.length > 0
                    ? item.attr.attributes(at: item.attr.length - 1, effectiveRange: nil)
                    : [.font: NSFont.systemFont(ofSize: 13), .foregroundColor: NSColor.black]
                rebuilt.append(NSAttributedString(string: "\n", attributes: nlAttrs))
            }
        }

        guard tv.shouldChangeText(in: targetRange, replacementString: rebuilt.string) else { return }
        storage.beginEditing()
        storage.replaceCharacters(in: targetRange, with: rebuilt)
        storage.endEditing()
        tv.didChangeText()
        tv.setSelectedRange(NSRange(location: targetRange.location, length: rebuilt.length))
        markDirtyAndSync()
        showToast(
            ascending
                ? loc.text(es: "\(sorted.count) líneas ordenadas (A→Z)", en: "Sorted \(sorted.count) lines (A→Z)")
                : loc.text(es: "\(sorted.count) líneas ordenadas (Z→A)", en: "Sorted \(sorted.count) lines (Z→A)")
        )
    }

    /// 18. Índice de encabezados del documento (Outline Sidebar).
    public func rebuildOutlineHeadings(from sourceAttr: NSAttributedString? = nil) {
        let attr = sourceAttr ?? textView?.attributedString() ?? liveAttributedString
        guard let attr, attr.length > 0 else {
            outlineHeadings = []
            return
        }
        let nsText = attr.string as NSString
        var headings: [WordOutlineHeading] = []
        var loc = 0

        while loc < nsText.length {
            let paraRange = nsText.paragraphRange(for: NSRange(location: loc, length: 0))
            loc = paraRange.location + paraRange.length
            let raw = nsText.substring(with: paraRange).trimmingCharacters(in: .whitespacesAndNewlines)
            guard !raw.isEmpty, raw.count <= 140 else { continue }
            guard paraRange.location < attr.length else { continue }

            let attrs = attr.attributes(at: paraRange.location, effectiveRange: nil)
            let style = inferParagraphStyle(from: attrs)
            let level: Int?
            switch style {
            case .title: level = 0
            case .heading1: level = 1
            case .heading2: level = 2
            case .heading3: level = 3
            default: level = nil
            }

            if let level {
                headings.append(
                    WordOutlineHeading(
                        id: "\(paraRange.location)-\(raw.prefix(24))",
                        title: raw,
                        level: level,
                        location: paraRange.location
                    )
                )
            }
        }
        outlineHeadings = headings
    }

    public func jumpToOutlineHeading(_ heading: WordOutlineHeading) {
        guard let tv = textView, let storage = tv.textStorage, storage.length > 0 else { return }
        let safeLoc = min(max(0, heading.location), storage.length - 1)
        let paraRange = (storage.string as NSString).paragraphRange(for: NSRange(location: safeLoc, length: 0))
        tv.setSelectedRange(NSRange(location: safeLoc, length: 0))
        tv.scrollRangeToVisible(paraRange)
        tv.showFindIndicator(for: paraRange)
        syncFromSelection()
    }

    /// 20. Insertar Nota al Pie (referencia superíndice numerada en el cursor + nota numerada al final).
    public func insertFootnote() {
        let loc = LocalizationManager.shared
        guard let tv = textView, let storage = tv.textStorage else { return }
        footnoteCounter += 1
        let num = footnoteCounter
        let insertLoc = min(tv.selectedRange().location, storage.length)

        let refFont = PreviewFontResolver.resolveNSFont(familyName: selectedFontFamilyName, size: max(9, CGFloat(selectedFontSize) - 2), weight: .semibold)
        let refAttr = NSAttributedString(string: "[\(num)]", attributes: [
            .font: refFont,
            .foregroundColor: NSColor(srgbRed: 0.09, green: 0.35, blue: 0.74, alpha: 1.0),
            .superscript: 1
        ])

        let footnoteFont = PreviewFontResolver.resolveNSFont(familyName: selectedFontFamilyName, size: 10.5, weight: .regular)
        let notePara = NSMutableParagraphStyle()
        notePara.paragraphSpacing = 3
        let footerBlock = NSMutableAttributedString()
        if num == 1 {
            footerBlock.append(NSAttributedString(string: "\n────────────────────────\n", attributes: [
                .font: NSFont.systemFont(ofSize: 9.5),
                .foregroundColor: NSColor(white: 0.62, alpha: 1.0),
                .paragraphStyle: notePara
            ]))
        } else {
            footerBlock.append(NSAttributedString(string: "\n", attributes: [.font: footnoteFont, .foregroundColor: NSColor.black]))
        }
        footerBlock.append(NSAttributedString(string: "\(num). ", attributes: [
            .font: PreviewFontResolver.resolveNSFont(familyName: selectedFontFamilyName, size: 10.5, weight: .semibold),
            .foregroundColor: NSColor(srgbRed: 0.09, green: 0.35, blue: 0.74, alpha: 1.0),
            .paragraphStyle: notePara
        ]))
        let placeholder = loc.text(es: "Escribí aquí la nota al pie \(num).", en: "Write footnote \(num) here.")
        footerBlock.append(NSAttributedString(string: placeholder, attributes: [
            .font: footnoteFont,
            .foregroundColor: NSColor(white: 0.25, alpha: 1.0),
            .paragraphStyle: notePara
        ]))

        tv.undoManager?.beginUndoGrouping()
        let insertRange = NSRange(location: insertLoc, length: 0)
        if tv.shouldChangeText(in: insertRange, replacementString: refAttr.string) {
            storage.replaceCharacters(in: insertRange, with: refAttr)
            tv.didChangeText()
        }
        let endRange = NSRange(location: storage.length, length: 0)
        if tv.shouldChangeText(in: endRange, replacementString: footerBlock.string) {
            storage.replaceCharacters(in: endRange, with: footerBlock)
            tv.didChangeText()
        }
        tv.undoManager?.endUndoGrouping()

        let selectNoteRange = NSRange(location: max(0, storage.length - (placeholder as NSString).length), length: (placeholder as NSString).length)
        tv.setSelectedRange(selectNoteRange)
        tv.scrollRangeToVisible(selectNoteRange)
        markDirtyAndSync()
        showToast(loc.text(es: "Nota al pie \(num) insertada", en: "Footnote \(num) inserted"))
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
        let printableView = Self.makePrintableTextView(for: attrStr, printInfo: printInfo, pageLayout: pageLayout)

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
        let printableView = Self.makePrintableTextView(for: attrStr, printInfo: printInfo, pageLayout: pageLayout)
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

    private static func makePrintableTextView(for attrStr: NSAttributedString, printInfo: NSPrintInfo, pageLayout: DOCXPageLayout) -> NSTextView {
        let printableWidth = max(240, printInfo.paperSize.width - printInfo.leftMargin - printInfo.rightMargin)
        let textStorage = NSTextStorage(attributedString: attrStr)
        let layoutManager = NSLayoutManager()
        textStorage.addLayoutManager(layoutManager)
        let textContainer = NSTextContainer(containerSize: NSSize(width: printableWidth, height: CGFloat.greatestFiniteMagnitude))
        textContainer.widthTracksTextView = true
        layoutManager.addTextContainer(textContainer)

        let view = WordPrintableTextView(frame: NSRect(x: 0, y: 0, width: printableWidth, height: 800), textContainer: textContainer)
        view.pageLayout = pageLayout
        // Fuerza apariencia clara para que texto salga en negro sobre papel blanco incluso en modo oscuro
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
        rebuildOutlineHeadings()
    }
}

// MARK: - Regla Horizontal Interactiva Estilo Microsoft Word / Google Docs

private struct WordHorizontalRulerView: View {
    @Bindable var controller: WordEditorController
    @Bindable private var officePrefs = OfficePreferences.shared
    @Bindable private var loc = LocalizationManager.shared

    @ViewState private var activeTooltip: String? = nil
    @ViewState private var activeTooltipX: CGFloat = 0
    @ViewState private var dragStartValuePt: CGFloat? = nil
    @ViewState private var draggedTabIndex: Int? = nil

    private let rulerHeight: CGFloat = 24
    private let unitToggleWidth: CGFloat = 34

    private var unit: WordRulerUnit { officePrefs.wordRulerUnit }
    private var style: OfficeRibbonVisualStyle { officePrefs.ribbonVisualStyle }

    /// Escala efectiva de puntos del documento (.docx) a píxeles de pantalla en la regla.
    private var ptsToScreenScale: CGFloat {
        max(0.25, controller.rulerWidthScale * controller.rulerZoomScale)
    }

    private var paperOriginX: CGFloat {
        controller.rulerPaperOriginXInViewport
    }

    private var paperScreenWidth: CGFloat {
        controller.rulerEffectivePaperWidthPt * controller.rulerZoomScale
    }

    private var leftMarginScreenX: CGFloat {
        paperOriginX + controller.pageLayout.marginLeftPt * ptsToScreenScale
    }

    private var rightMarginScreenX: CGFloat {
        paperOriginX + paperScreenWidth - controller.pageLayout.marginRightPt * ptsToScreenScale
    }

    private func formatMeasurement(_ pt: CGFloat) -> String {
        let value = pt / max(1, unit.pointsPerUnit)
        return String(format: "%.2f %@", value, unit.shortUnitLabel)
    }

    var body: some View {
        ZStack(alignment: .leading) {
            GeometryReader { geo in
                let totalW = geo.size.width
                let leftMX = leftMarginScreenX
                let rightMX = max(leftMX + 40, rightMarginScreenX)
                let trackColor = style == .microsoftOffice
                    ? Color(red: 0.953, green: 0.949, blue: 0.945)
                    : Color(red: 0.973, green: 0.976, blue: 0.984)
                let marginZoneColor = Color(red: 0.875, green: 0.890, blue: 0.910)
                let tickColor = Color(red: 0.34, green: 0.37, blue: 0.42)
                let handleAccent = PreviewRibbonPalette.primaryAccent(for: style)

                ZStack(alignment: .topLeading) {
                    // 1. Fondo y zonas de margen + pista blanca + marcas numéricas (cm / in)
                    Canvas { context, size in
                        context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(trackColor))

                        // Zona de hoja completa
                        let paperRect = CGRect(x: paperOriginX, y: 2, width: paperScreenWidth, height: size.height - 4)
                        context.fill(Path(paperRect), with: .color(marginZoneColor))

                        // Zona blanca editable entre margen izquierdo y margen derecho
                        let writableRect = CGRect(
                            x: leftMX,
                            y: 2,
                            width: max(0, rightMX - leftMX),
                            height: size.height - 4
                        )
                        context.fill(Path(writableRect), with: .color(.white))
                        context.stroke(Path(paperRect), with: .color(Color(white: 0.80)), lineWidth: 0.6)

                        // Marcas de graduación (0 en el margen izquierdo)
                        let pxPerUnit = unit.pointsPerUnit * ptsToScreenScale
                        guard pxPerUnit >= 8 else { return }
                        let subdivisions = 4
                        let stepPx = pxPerUnit / CGFloat(subdivisions)

                        let minUnitIdx = Int(floor((paperOriginX - leftMX) / pxPerUnit)) - 1
                        let maxUnitIdx = Int(ceil((paperOriginX + paperScreenWidth - leftMX) / pxPerUnit)) + 1

                        for unitIdx in minUnitIdx...maxUnitIdx {
                            for sub in 0..<subdivisions {
                                let x = leftMX + CGFloat(unitIdx) * pxPerUnit + CGFloat(sub) * stepPx
                                guard x >= paperOriginX + 1 && x <= paperOriginX + paperScreenWidth - 1 else { continue }
                                let tickH: CGFloat = (sub == 0) ? 9 : (sub == 2 ? 6 : 3.5)
                                var tickPath = Path()
                                tickPath.move(to: CGPoint(x: x, y: size.height - 2))
                                tickPath.addLine(to: CGPoint(x: x, y: size.height - 2 - tickH))
                                context.stroke(tickPath, with: .color(tickColor.opacity(sub == 0 ? 0.78 : 0.45)), lineWidth: 0.7)

                                if sub == 0 && unitIdx != 0 && pxPerUnit >= 18 {
                                    let labelText = Text("\(abs(unitIdx))")
                                        .font(.system(size: 8.5, weight: .medium).monospacedDigit())
                                        .foregroundStyle(tickColor)
                                    context.draw(labelText, at: CGPoint(x: x, y: 7.5), anchor: .center)
                                }
                            }
                        }
                    }
                    .contentShape(Rectangle())
                    .onTapGesture { location in
                        // Clic sobre la pista blanca: agrega una tabulación izquierda (`L`)
                        guard location.x > leftMX + 6 && location.x < rightMX - 6 else { return }
                        let ptFromLeftMargin = (location.x - leftMX) / ptsToScreenScale
                        controller.addParagraphTabStop(atPt: ptFromLeftMargin)
                    }

                    // 2. Marcadores interactivos de Tab Stops (`L`)
                    ForEach(Array(controller.activeTabStopsPt.enumerated()), id: \.offset) { idx, tabPt in
                        let tabX = leftMX + tabPt * ptsToScreenScale
                        if tabX >= paperOriginX && tabX <= paperOriginX + paperScreenWidth {
                            Path { p in
                                p.move(to: CGPoint(x: 3, y: 2))
                                p.addLine(to: CGPoint(x: 3, y: 9))
                                p.addLine(to: CGPoint(x: 9, y: 9))
                            }
                            .stroke(Color(white: 0.22), lineWidth: 1.5)
                            .frame(width: 12, height: 12)
                            .contentShape(Rectangle())
                            .position(x: tabX, y: rulerHeight - 7)
                            .help(loc.text(es: "Tabulación (arrastrá para mover o hacia abajo para quitar)", en: "Tab stop (drag to move or pull down to remove)"))
                            .gesture(
                                DragGesture(minimumDistance: 1)
                                    .onChanged { value in
                                        if draggedTabIndex == nil { draggedTabIndex = idx }
                                        let targetIndex = draggedTabIndex ?? idx
                                        if value.translation.height > 18 {
                                            activeTooltip = loc.text(es: "Soltar para quitar tab", en: "Release to remove tab")
                                            activeTooltipX = tabX
                                            controller.setRulerGuideX(nil)
                                        } else {
                                            let newPt = max(6, (value.location.x - leftMX) / ptsToScreenScale)
                                            controller.moveParagraphTabStop(atIndex: targetIndex, toPt: newPt)
                                            let localDocX = (controller.pageLayout.marginLeftPt + newPt) * controller.rulerWidthScale
                                            controller.setRulerGuideX(localDocX)
                                            activeTooltip = "⇥ \(formatMeasurement(newPt))"
                                            activeTooltipX = value.location.x
                                        }
                                    }
                                    .onEnded { value in
                                        if let targetIndex = draggedTabIndex, value.translation.height > 18 {
                                            controller.removeParagraphTabStop(atIndex: targetIndex)
                                        }
                                        draggedTabIndex = nil
                                        activeTooltip = nil
                                        controller.setRulerGuideX(nil)
                                    }
                            )
                        }
                    }

                    // 3. Control de Margen Izquierdo (zona de arrastre en el borde del margen izquierdo)
                    Rectangle()
                        .fill(Color.clear)
                        .frame(width: 10, height: rulerHeight)
                        .overlay(
                            Rectangle()
                                .fill(handleAccent.opacity(0.45))
                                .frame(width: 1.5, height: rulerHeight - 6)
                        )
                        .contentShape(Rectangle())
                        .position(x: leftMX, y: rulerHeight / 2)
                        .onHover { hovering in
                            if hovering { NSCursor.resizeLeftRight.push() } else { NSCursor.pop() }
                        }
                        .help(loc.text(es: "Arrastrá para ajustar el margen izquierdo", en: "Drag to adjust left page margin"))
                        .gesture(
                            DragGesture(minimumDistance: 1)
                                .onChanged { value in
                                    if dragStartValuePt == nil { dragStartValuePt = controller.pageLayout.marginLeftPt }
                                    let base = dragStartValuePt ?? controller.pageLayout.marginLeftPt
                                    let nextPt = base + (value.translation.width / ptsToScreenScale)
                                    controller.setLeftMarginPt(nextPt)
                                    controller.setRulerGuideX(controller.pageLayout.marginLeftPt * controller.rulerWidthScale)
                                    activeTooltip = loc.text(es: "Margen izq.: ", en: "Left margin: ") + formatMeasurement(controller.pageLayout.marginLeftPt)
                                    activeTooltipX = leftMarginScreenX
                                }
                                .onEnded { _ in
                                    dragStartValuePt = nil
                                    activeTooltip = nil
                                    controller.setRulerGuideX(nil)
                                }
                        )

                    // 4. Control de Margen Derecho
                    Rectangle()
                        .fill(Color.clear)
                        .frame(width: 10, height: rulerHeight)
                        .overlay(
                            Rectangle()
                                .fill(handleAccent.opacity(0.45))
                                .frame(width: 1.5, height: rulerHeight - 6)
                        )
                        .contentShape(Rectangle())
                        .position(x: rightMX, y: rulerHeight / 2)
                        .onHover { hovering in
                            if hovering { NSCursor.resizeLeftRight.push() } else { NSCursor.pop() }
                        }
                        .help(loc.text(es: "Arrastrá para ajustar el margen derecho", en: "Drag to adjust right page margin"))
                        .gesture(
                            DragGesture(minimumDistance: 1)
                                .onChanged { value in
                                    if dragStartValuePt == nil { dragStartValuePt = controller.pageLayout.marginRightPt }
                                    let base = dragStartValuePt ?? controller.pageLayout.marginRightPt
                                    let nextPt = base - (value.translation.width / ptsToScreenScale)
                                    controller.setRightMarginPt(nextPt)
                                    let docLocalX = (controller.pageLayout.pageWidthPt - controller.pageLayout.marginRightPt) * controller.rulerWidthScale
                                    controller.setRulerGuideX(docLocalX)
                                    activeTooltip = loc.text(es: "Margen der.: ", en: "Right margin: ") + formatMeasurement(controller.pageLayout.marginRightPt)
                                    activeTooltipX = rightMarginScreenX
                                }
                                .onEnded { _ in
                                    dragStartValuePt = nil
                                    activeTooltip = nil
                                    controller.setRulerGuideX(nil)
                                }
                        )

                    // 5. Triángulo superior: Sangría de Primera Línea (`firstLineHeadIndent`)
                    let firstLineX = leftMX + controller.activeFirstLineIndentPt * ptsToScreenScale
                    Path { p in
                        p.move(to: CGPoint(x: 1, y: 1))
                        p.addLine(to: CGPoint(x: 11, y: 1))
                        p.addLine(to: CGPoint(x: 11, y: 5))
                        p.addLine(to: CGPoint(x: 6, y: 10))
                        p.addLine(to: CGPoint(x: 1, y: 5))
                        p.closeSubpath()
                    }
                    .fill(handleAccent)
                    .overlay(
                        Path { p in
                            p.move(to: CGPoint(x: 1, y: 1))
                            p.addLine(to: CGPoint(x: 11, y: 1))
                            p.addLine(to: CGPoint(x: 11, y: 5))
                            p.addLine(to: CGPoint(x: 6, y: 10))
                            p.addLine(to: CGPoint(x: 1, y: 5))
                            p.closeSubpath()
                        }
                        .stroke(Color.white, lineWidth: 0.7)
                    )
                    .frame(width: 12, height: 11)
                    .contentShape(Rectangle())
                    .position(x: firstLineX, y: 6)
                    .help(loc.text(es: "Sangría de primera línea", en: "First-line indent"))
                    .gesture(
                        DragGesture(minimumDistance: 1)
                            .onChanged { value in
                                if dragStartValuePt == nil { dragStartValuePt = controller.activeFirstLineIndentPt }
                                let base = dragStartValuePt ?? controller.activeFirstLineIndentPt
                                let nextPt = base + (value.translation.width / ptsToScreenScale)
                                controller.applyParagraphFirstLineIndent(nextPt)
                                let docLocalX = (controller.pageLayout.marginLeftPt + controller.activeFirstLineIndentPt) * controller.rulerWidthScale
                                controller.setRulerGuideX(docLocalX)
                                activeTooltip = loc.text(es: "1ª línea: ", en: "First line: ") + formatMeasurement(controller.activeFirstLineIndentPt)
                                activeTooltipX = leftMX + controller.activeFirstLineIndentPt * ptsToScreenScale
                            }
                            .onEnded { _ in
                                dragStartValuePt = nil
                                activeTooltip = nil
                                controller.setRulerGuideX(nil)
                            }
                    )

                    // 6. Triángulo inferior: Sangría Francesa / Izquierda (`headIndent`) + base para mover ambas
                    let leftIndentX = leftMX + controller.activeLeftIndentPt * ptsToScreenScale
                    VStack(spacing: 0.5) {
                        Path { p in
                            p.move(to: CGPoint(x: 6, y: 0))
                            p.addLine(to: CGPoint(x: 11, y: 6))
                            p.addLine(to: CGPoint(x: 1, y: 6))
                            p.closeSubpath()
                        }
                        .fill(handleAccent)
                        .frame(width: 12, height: 6.5)
                        .contentShape(Rectangle())
                        .help(loc.text(es: "Sangría francesa (líneas siguientes)", en: "Hanging indent"))
                        .gesture(
                            DragGesture(minimumDistance: 1)
                                .onChanged { value in
                                    if dragStartValuePt == nil { dragStartValuePt = controller.activeLeftIndentPt }
                                    let base = dragStartValuePt ?? controller.activeLeftIndentPt
                                    let nextPt = base + (value.translation.width / ptsToScreenScale)
                                    controller.applyParagraphLeftIndent(nextPt)
                                    let docLocalX = (controller.pageLayout.marginLeftPt + controller.activeLeftIndentPt) * controller.rulerWidthScale
                                    controller.setRulerGuideX(docLocalX)
                                    activeTooltip = loc.text(es: "Sangría izq.: ", en: "Left indent: ") + formatMeasurement(controller.activeLeftIndentPt)
                                    activeTooltipX = leftMX + controller.activeLeftIndentPt * ptsToScreenScale
                                }
                                .onEnded { _ in
                                    dragStartValuePt = nil
                                    activeTooltip = nil
                                    controller.setRulerGuideX(nil)
                                }
                        )

                        RoundedRectangle(cornerRadius: 1)
                            .fill(handleAccent.opacity(0.88))
                            .frame(width: 10, height: 4)
                            .contentShape(Rectangle())
                            .help(loc.text(es: "Sangría izquierda completa (mueve primera línea + párrafo)", en: "Left indent (moves first line & paragraph together)"))
                            .gesture(
                                DragGesture(minimumDistance: 1)
                                    .onChanged { value in
                                        if dragStartValuePt == nil { dragStartValuePt = controller.activeLeftIndentPt }
                                        let base = dragStartValuePt ?? controller.activeLeftIndentPt
                                        let nextPt = base + (value.translation.width / ptsToScreenScale)
                                        controller.applyParagraphBothLeftIndents(newHeadIndentPt: nextPt)
                                        let docLocalX = (controller.pageLayout.marginLeftPt + controller.activeLeftIndentPt) * controller.rulerWidthScale
                                        controller.setRulerGuideX(docLocalX)
                                        activeTooltip = loc.text(es: "Sangría: ", en: "Indent: ") + formatMeasurement(controller.activeLeftIndentPt)
                                        activeTooltipX = leftMX + controller.activeLeftIndentPt * ptsToScreenScale
                                    }
                                    .onEnded { _ in
                                        dragStartValuePt = nil
                                        activeTooltip = nil
                                        controller.setRulerGuideX(nil)
                                    }
                            )
                    }
                    .position(x: leftIndentX, y: rulerHeight - 6)

                    // 7. Triángulo inferior derecho: Sangría Derecha del Párrafo (`tailIndent`)
                    let rightIndentX = rightMX - controller.activeRightIndentPt * ptsToScreenScale
                    Path { p in
                        p.move(to: CGPoint(x: 6, y: 1))
                        p.addLine(to: CGPoint(x: 11, y: 9))
                        p.addLine(to: CGPoint(x: 1, y: 9))
                        p.closeSubpath()
                    }
                    .fill(handleAccent)
                    .overlay(
                        Path { p in
                            p.move(to: CGPoint(x: 6, y: 1))
                            p.addLine(to: CGPoint(x: 11, y: 9))
                            p.addLine(to: CGPoint(x: 1, y: 9))
                            p.closeSubpath()
                        }
                        .stroke(Color.white, lineWidth: 0.7)
                    )
                    .frame(width: 12, height: 10)
                    .contentShape(Rectangle())
                    .position(x: rightIndentX, y: rulerHeight - 6)
                    .help(loc.text(es: "Sangría derecha del párrafo", en: "Right paragraph indent"))
                    .gesture(
                        DragGesture(minimumDistance: 1)
                            .onChanged { value in
                                if dragStartValuePt == nil { dragStartValuePt = controller.activeRightIndentPt }
                                let base = dragStartValuePt ?? controller.activeRightIndentPt
                                let nextPt = base - (value.translation.width / ptsToScreenScale)
                                controller.applyParagraphRightIndent(nextPt)
                                let docLocalX = (controller.pageLayout.pageWidthPt - controller.pageLayout.marginRightPt - controller.activeRightIndentPt) * controller.rulerWidthScale
                                controller.setRulerGuideX(docLocalX)
                                activeTooltip = loc.text(es: "Sangría der.: ", en: "Right indent: ") + formatMeasurement(controller.activeRightIndentPt)
                                activeTooltipX = rightMX - controller.activeRightIndentPt * ptsToScreenScale
                            }
                            .onEnded { _ in
                                dragStartValuePt = nil
                                activeTooltip = nil
                                controller.setRulerGuideX(nil)
                            }
                    )

                    // 8. Tooltip en vivo mientras se arrastra cualquier marcador de la regla
                    if let tooltip = activeTooltip {
                        Text(tooltip)
                            .font(.system(size: 10, weight: .semibold).monospacedDigit())
                            .foregroundStyle(.white)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2)
                            .background(handleAccent, in: Capsule())
                            .shadow(color: Color.black.opacity(0.18), radius: 3, y: 1)
                            .position(
                                x: min(max(64, activeTooltipX), max(64, totalW - 64)),
                                y: rulerHeight / 2
                            )
                            .allowsHitTesting(false)
                    }
                }
            }

            // Botón compacto de unidad `cm` / `in` anclado al borde izquierdo de la regla
            Button {
                officePrefs.wordRulerUnit = (officePrefs.wordRulerUnit == .centimeters) ? .inches : .centimeters
            } label: {
                Text(unit.shortUnitLabel)
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundStyle(Color(red: 0.25, green: 0.28, blue: 0.34))
                    .frame(width: unitToggleWidth - 6, height: 16)
                    .background(Color.white, in: RoundedRectangle(cornerRadius: 4, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 4, style: .continuous)
                            .strokeBorder(Color(white: 0.78), lineWidth: 0.65)
                    )
            }
            .buttonStyle(.plain)
            .padding(.leading, 6)
            .help(loc.text(es: "Cambiar unidad de la regla (cm / in)", en: "Switch ruler unit (cm / in)"))
        }
        .frame(height: rulerHeight)
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(Color(white: 0.84))
                .frame(height: 0.75)
        }
        .environment(\.colorScheme, .light)
    }
}

// MARK: - Regla Vertical Interactiva Estilo Microsoft Word / Google Docs

private struct WordVerticalRulerView: View {
    @Bindable var controller: WordEditorController
    @Bindable private var officePrefs = OfficePreferences.shared
    @Bindable private var loc = LocalizationManager.shared

    @ViewState private var activeTooltip: String? = nil
    @ViewState private var activeTooltipY: CGFloat = 0
    @ViewState private var dragStartValuePt: CGFloat? = nil

    private let rulerWidth: CGFloat = 24

    private var unit: WordRulerUnit { officePrefs.wordRulerUnit }
    private var style: OfficeRibbonVisualStyle { officePrefs.ribbonVisualStyle }

    private var ptsToScreenScale: CGFloat {
        max(0.25, controller.rulerWidthScale * controller.rulerZoomScale)
    }

    private var paperOriginY: CGFloat {
        controller.rulerPaperOriginYInViewport
    }

    private var paperScreenHeight: CGFloat {
        controller.rulerEffectivePaperHeightPt * controller.rulerZoomScale
    }

    private var topMarginScreenY: CGFloat {
        paperOriginY + controller.pageLayout.marginTopPt * ptsToScreenScale
    }

    private var bottomMarginScreenY: CGFloat {
        paperOriginY + paperScreenHeight - controller.pageLayout.marginBottomPt * ptsToScreenScale
    }

    private func formatMeasurement(_ pt: CGFloat) -> String {
        let value = pt / max(1, unit.pointsPerUnit)
        return String(format: "%.2f %@", value, unit.shortUnitLabel)
    }

    var body: some View {
        GeometryReader { geo in
            let totalH = geo.size.height
            let topMY = topMarginScreenY
            let bottomMY = max(topMY + 40, bottomMarginScreenY)
            let trackColor = style == .microsoftOffice
                ? Color(red: 0.953, green: 0.949, blue: 0.945)
                : Color(red: 0.973, green: 0.976, blue: 0.984)
            let marginZoneColor = Color(red: 0.875, green: 0.890, blue: 0.910)
            let tickColor = Color(red: 0.34, green: 0.37, blue: 0.42)
            let handleAccent = PreviewRibbonPalette.primaryAccent(for: style)

            ZStack(alignment: .topLeading) {
                // 1. Fondo, zonas de margen superior/inferior, pista blanca y marcas numéricas
                Canvas { context, size in
                    context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(trackColor))

                    let clampedPaperMinY = max(-20, paperOriginY)
                    let clampedPaperMaxY = min(size.height + 20, paperOriginY + paperScreenHeight)
                    if clampedPaperMaxY > clampedPaperMinY {
                        let paperRect = CGRect(
                            x: 2,
                            y: paperOriginY,
                            width: size.width - 4,
                            height: paperScreenHeight
                        )
                        context.fill(Path(paperRect), with: .color(marginZoneColor))

                        let writableRect = CGRect(
                            x: 2,
                            y: topMY,
                            width: size.width - 4,
                            height: max(0, bottomMY - topMY)
                        )
                        context.fill(Path(writableRect), with: .color(.white))
                        context.stroke(Path(paperRect), with: .color(Color(white: 0.80)), lineWidth: 0.6)
                    }

                    // Marcas de graduación (0 en el margen superior)
                    let pxPerUnit = unit.pointsPerUnit * ptsToScreenScale
                    guard pxPerUnit >= 8 else { return }
                    let subdivisions = 4
                    let stepPx = pxPerUnit / CGFloat(subdivisions)

                    let visibleMinY = max(paperOriginY + 1, -10)
                    let visibleMaxY = min(paperOriginY + paperScreenHeight - 1, size.height + 10)
                    guard visibleMaxY > visibleMinY else { return }

                    let minUnitIdx = Int(floor((visibleMinY - topMY) / pxPerUnit)) - 1
                    let maxUnitIdx = Int(ceil((visibleMaxY - topMY) / pxPerUnit)) + 1

                    for unitIdx in minUnitIdx...maxUnitIdx {
                        for sub in 0..<subdivisions {
                            let y = topMY + CGFloat(unitIdx) * pxPerUnit + CGFloat(sub) * stepPx
                            guard y >= visibleMinY && y <= visibleMaxY else { continue }
                            let tickW: CGFloat = (sub == 0) ? 8.5 : (sub == 2 ? 5.5 : 3.5)
                            var tickPath = Path()
                            tickPath.move(to: CGPoint(x: size.width - 2, y: y))
                            tickPath.addLine(to: CGPoint(x: size.width - 2 - tickW, y: y))
                            context.stroke(tickPath, with: .color(tickColor.opacity(sub == 0 ? 0.78 : 0.45)), lineWidth: 0.7)

                            if sub == 0 && unitIdx != 0 && pxPerUnit >= 18 {
                                let labelText = Text("\(abs(unitIdx))")
                                    .font(.system(size: 8.5, weight: .medium).monospacedDigit())
                                    .foregroundStyle(tickColor)
                                context.draw(labelText, at: CGPoint(x: 7.5, y: y), anchor: .center)
                            }
                        }
                    }
                }
                .clipped()

                // 2. Control arrastrable de Margen Superior
                if topMY >= -8 && topMY <= totalH + 8 {
                    Rectangle()
                        .fill(Color.clear)
                        .frame(width: rulerWidth, height: 10)
                        .overlay(
                            Rectangle()
                                .fill(handleAccent.opacity(0.55))
                                .frame(width: rulerWidth - 6, height: 1.5)
                        )
                        .contentShape(Rectangle())
                        .position(x: rulerWidth / 2, y: topMY)
                        .onHover { hovering in
                            if hovering { NSCursor.resizeUpDown.push() } else { NSCursor.pop() }
                        }
                        .help(loc.text(es: "Arrastrá para ajustar el margen superior", en: "Drag to adjust top page margin"))
                        .gesture(
                            DragGesture(minimumDistance: 1)
                                .onChanged { value in
                                    if dragStartValuePt == nil { dragStartValuePt = controller.pageLayout.marginTopPt }
                                    let deltaPt = value.translation.height / ptsToScreenScale
                                    let targetPt = (dragStartValuePt ?? controller.pageLayout.marginTopPt) + deltaPt
                                    controller.setTopMarginPt(targetPt)
                                    let localDocY = controller.pageLayout.marginTopPt * controller.rulerWidthScale
                                    controller.setRulerGuideY(localDocY)
                                    activeTooltip = loc.text(es: "Margen sup.: ", en: "Top: ") + formatMeasurement(controller.pageLayout.marginTopPt)
                                    activeTooltipY = max(14, min(totalH - 14, topMarginScreenY))
                                }
                                .onEnded { _ in
                                    dragStartValuePt = nil
                                    activeTooltip = nil
                                    controller.setRulerGuideY(nil)
                                }
                        )
                }

                // 3. Control arrastrable de Margen Inferior
                if bottomMY >= -8 && bottomMY <= totalH + 8 {
                    Rectangle()
                        .fill(Color.clear)
                        .frame(width: rulerWidth, height: 10)
                        .overlay(
                            Rectangle()
                                .fill(handleAccent.opacity(0.55))
                                .frame(width: rulerWidth - 6, height: 1.5)
                        )
                        .contentShape(Rectangle())
                        .position(x: rulerWidth / 2, y: bottomMY)
                        .onHover { hovering in
                            if hovering { NSCursor.resizeUpDown.push() } else { NSCursor.pop() }
                        }
                        .help(loc.text(es: "Arrastrá para ajustar el margen inferior", en: "Drag to adjust bottom page margin"))
                        .gesture(
                            DragGesture(minimumDistance: 1)
                                .onChanged { value in
                                    if dragStartValuePt == nil { dragStartValuePt = controller.pageLayout.marginBottomPt }
                                    let deltaPt = -value.translation.height / ptsToScreenScale
                                    let targetPt = (dragStartValuePt ?? controller.pageLayout.marginBottomPt) + deltaPt
                                    controller.setBottomMarginPt(targetPt)
                                    let localDocY = controller.rulerEffectivePaperHeightPt - controller.pageLayout.marginBottomPt * controller.rulerWidthScale
                                    controller.setRulerGuideY(localDocY)
                                    activeTooltip = loc.text(es: "Margen inf.: ", en: "Bottom: ") + formatMeasurement(controller.pageLayout.marginBottomPt)
                                    activeTooltipY = max(14, min(totalH - 14, bottomMarginScreenY))
                                }
                                .onEnded { _ in
                                    dragStartValuePt = nil
                                    activeTooltip = nil
                                    controller.setRulerGuideY(nil)
                                }
                        )
                }

                // 4. Tooltip en vivo mientras se arrastra
                if let tip = activeTooltip {
                    Text(tip)
                        .font(.system(size: 10, weight: .semibold).monospacedDigit())
                        .foregroundStyle(.white)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(handleAccent, in: RoundedRectangle(cornerRadius: 4, style: .continuous))
                        .shadow(color: .black.opacity(0.18), radius: 3, x: 0, y: 1)
                        .fixedSize()
                        .offset(x: rulerWidth + 6, y: max(6, min(totalH - 22, activeTooltipY - 10)))
                        .allowsHitTesting(false)
                }
            }
        }
        .frame(width: rulerWidth)
        .overlay(alignment: .trailing) {
            Rectangle()
                .fill(Color(white: 0.84))
                .frame(width: 0.75)
        }
        .environment(\.colorScheme, .light)
    }
}

// MARK: - Envoltorio NSViewRepresentable sobre NSTextView con Zoom, Vista de Página y Multicolumna

private struct WordRichTextEditorRepresentable: NSViewRepresentable {
    let fileURL: URL
    let controller: WordEditorController
    let zoomPercent: Int
    let isPageView: Bool
    let isSpellCheckEnabled: Bool
    let pageLayout: DOCXPageLayout
    let ribbonStyle: OfficeRibbonVisualStyle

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
        scrollView.contentView.postsBoundsChangedNotifications = true

        let initialSize = NSSize(width: max(480, pageLayout.pageWidthPt), height: max(500, pageLayout.pageHeightPt))
        let textStorage = NSTextStorage()
        let layoutManager = NSLayoutManager()
        textStorage.addLayoutManager(layoutManager)

        if controller.loadedFileURL == fileURL, let liveContent = controller.liveAttributedString {
            textStorage.setAttributedString(liveContent)
        }

        let columns = min(max(1, pageLayout.columnCount), 3)
        let primaryTextView: WordCanvasTextView

        if columns > 1 {
            let host = WordMultiColumnHostView(frame: NSRect(origin: .zero, size: initialSize))
            host.isPageView = isPageView
            host.pageLayout = pageLayout
            host.appearance = NSAppearance(named: .aqua)

            var columnViews: [WordCanvasTextView] = []
            for idx in 0..<columns {
                let containerHeight: CGFloat = idx == columns - 1 ? CGFloat.greatestFiniteMagnitude : 600.0
                let container = NSTextContainer(containerSize: NSSize(width: 200.0, height: containerHeight))
                container.widthTracksTextView = true
                layoutManager.addTextContainer(container)

                let colTV = WordCanvasTextView(frame: NSRect(x: 0, y: 0, width: 200, height: 600), textContainer: container)
                colTV.wordController = controller
                colTV.isPageView = isPageView
                colTV.isEmbeddedColumn = true
                colTV.pageLayout = pageLayout
                colTV.delegate = context.coordinator
                colTV.isVerticallyResizable = false
                colTV.isHorizontallyResizable = false
                colTV.isEditable = true
                colTV.isSelectable = true
                colTV.isRichText = true
                colTV.importsGraphics = true
                colTV.allowsUndo = true
                colTV.usesFindBar = false
                colTV.isAutomaticQuoteSubstitutionEnabled = false
                colTV.isContinuousSpellCheckingEnabled = isSpellCheckEnabled
                colTV.isGrammarCheckingEnabled = isSpellCheckEnabled
                colTV.appearance = NSAppearance(named: .aqua)
                colTV.backgroundColor = NSColor.clear
                colTV.drawsBackground = false
                colTV.insertionPointColor = NSColor.black
                colTV.textColor = NSColor.black
                colTV.textContainerInset = NSSize.zero
                host.addSubview(colTV)
                columnViews.append(colTV)
            }
            host.columnTextViews = columnViews
            primaryTextView = columnViews[0]
            scrollView.documentView = host
            controller.multiColumnHostView = host
        } else {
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
            textView.appearance = NSAppearance(named: .aqua)
            textView.backgroundColor = NSColor.white
            textView.insertionPointColor = NSColor.black
            textView.textColor = NSColor.black
            textView.drawsBackground = true
            primaryTextView = textView
            scrollView.documentView = textView
            controller.multiColumnHostView = nil
        }

        if textStorage.length > 0 {
            primaryTextView.typingAttributes = textStorage.attributes(at: 0, effectiveRange: nil)
        } else {
            primaryTextView.typingAttributes[.foregroundColor] = NSColor.black
        }

        controller.scrollView = scrollView
        controller.textView = primaryTextView

        // Restaura zoom, márgenes de página y posición del cursor
        scrollView.magnification = CGFloat(zoomPercent) / 100.0
        let maxLen = textStorage.length
        let savedSel = controller.savedSelection
        let safeLoc = min(max(0, savedSel.location), maxLen)
        let safeLen = min(max(0, savedSel.length), maxLen - safeLoc)
        primaryTextView.setSelectedRange(NSRange(location: safeLoc, length: safeLen))

        context.coordinator.installObservers(on: scrollView)

        DispatchQueue.main.async {
            controller.applyZoomToScrollView()
            controller.updatePageMargins()
            controller.syncFromSelection()
        }

        return scrollView
    }

    func updateNSView(_ nsView: NSScrollView, context: Context) {
        if let host = nsView.documentView as? WordMultiColumnHostView {
            controller.multiColumnHostView = host
            if controller.scrollView !== nsView {
                controller.scrollView = nsView
            }
            for colTV in host.columnTextViews {
                if colTV.isContinuousSpellCheckingEnabled != isSpellCheckEnabled {
                    colTV.isContinuousSpellCheckingEnabled = isSpellCheckEnabled
                    colTV.isGrammarCheckingEnabled = isSpellCheckEnabled
                }
            }
            if controller.textView == nil, let first = host.columnTextViews.first {
                controller.textView = first
            }
        } else if let textView = nsView.documentView as? NSTextView {
            controller.multiColumnHostView = nil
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
        _ = ribbonStyle
        controller.updatePageMargins()
        nsView.documentView?.needsDisplay = true
    }

    static func dismantleNSView(_ nsView: NSScrollView, coordinator: Coordinator) {
        coordinator.removeObservers()
        let activeTV: NSTextView? = (nsView.documentView as? WordMultiColumnHostView)?.columnTextViews.first
            ?? (nsView.documentView as? NSTextView)
        if let tv = activeTV,
           coordinator.controller.loadedFileURL == coordinator.fileURL {
            let isMatchingOwner = (coordinator.controller.textView === tv)
                || ((nsView.documentView as? WordMultiColumnHostView)?.columnTextViews.contains { $0 === coordinator.controller.textView } == true)
            if isMatchingOwner {
                coordinator.controller.captureLiveSnapshot()
                coordinator.controller.textView = nil
                if coordinator.controller.multiColumnHostView === nsView.documentView {
                    coordinator.controller.multiColumnHostView = nil
                }
                if coordinator.controller.scrollView === nsView {
                    coordinator.controller.scrollView = nil
                }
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

            let boundsToken = nc.addObserver(
                forName: NSView.boundsDidChangeNotification,
                object: scrollView.contentView,
                queue: .main
            ) { [weak controller] _ in
                Task { @MainActor in
                    controller?.syncRulerViewportOrigin()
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

            observerTokens = [frameToken, boundsToken, magnifyToken]
        }

        func removeObservers() {
            let nc = NotificationCenter.default
            for token in observerTokens {
                nc.removeObserver(token)
            }
            observerTokens.removeAll()
        }

        func textDidChange(_ notification: Notification) {
            if let tv = notification.object as? NSTextView {
                controller.textView = tv
            }
            controller.hasUnsavedChanges = true
            controller.syncFromSelection()
            controller.rebuildOutlineHeadings()
            if controller.multiColumnHostView != nil {
                controller.updatePageMargins()
            }
            if !controller.findQuery.isEmpty {
                controller.updateFindMatches(jumpToNearest: false)
            }
        }

        func textViewDidChangeSelection(_ notification: Notification) {
            if let tv = notification.object as? NSTextView {
                controller.textView = tv
            }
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
    @ViewState private var isOutlineSidebarVisible: Bool = false
    @ViewState private var isFocusMode: Bool = false
    @ViewState private var isHeaderFooterPopoverPresented: Bool = false
    @ViewState private var headerDraft: String = ""
    @ViewState private var footerDraft: String = ""
    @ViewState private var isWatermarkPopoverPresented: Bool = false
    @ViewState private var customWatermarkDraft: String = ""
    @ViewState private var isHyperlinkPopoverPresented: Bool = false
    @ViewState private var linkTextDraft: String = ""
    @ViewState private var linkURLDraft: String = ""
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

    private var isGoogleStyle: Bool {
        officePrefs.ribbonVisualStyle == .googleDrive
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

    private func openHeaderFooterEditor() {
        headerDraft = controller.pageLayout.headerText ?? ""
        footerDraft = controller.pageLayout.footerText ?? ""
        isHeaderFooterPopoverPresented = true
    }

    private func openWatermarkEditor() {
        customWatermarkDraft = controller.pageLayout.watermarkText ?? ""
        isWatermarkPopoverPresented = true
    }

    private func openHyperlinkEditor() {
        guard canSwitchToEditor else { return }
        if showOriginalQuickLook {
            showOriginalQuickLook = false
        }
        linkTextDraft = controller.currentSelectedTextForLink()
        linkURLDraft = "https://"
        isHyperlinkPopoverPresented = true
    }

    public var body: some View {
        ZStack(alignment: .topTrailing) {
            VStack(spacing: 0) {
                if !isFocusMode {
                    if officePrefs.ribbonVisualStyle == .googleDrive && !GoogleWorkspaceMenuBar.isInsideStandaloneApp {
                        GoogleWorkspaceMenuBar(
                            kind: .macDocs,
                            fileURL: fileURL,
                            showAppTitleAndHeader: false,
                            showOpenInAppButton: false,
                            onOpenInDrive: { GoogleDriveUploadService.shared.sendFileToDriveAndOpen(fileURL) }
                        )
                    }
                    unifiedRibbon

                    if isEditorInteractive && isFindBarVisible {
                        inlineFindAndReplaceBar
                        Divider()
                    }

                    if isEditorInteractive && officePrefs.wordShowRuler {
                        HStack(spacing: 0) {
                            // Esquina superior izquierda entre regla horizontal y regla vertical
                            Rectangle()
                                .fill(
                                    officePrefs.ribbonVisualStyle == .microsoftOffice
                                        ? Color(red: 0.953, green: 0.949, blue: 0.945)
                                        : Color(red: 0.973, green: 0.976, blue: 0.984)
                                )
                                .frame(width: 24, height: 24)
                                .overlay(
                                    Image(systemName: "ruler")
                                        .font(.system(size: 9.5, weight: .medium))
                                        .foregroundStyle(Color(red: 0.42, green: 0.45, blue: 0.50))
                                )
                                .overlay(alignment: .trailing) {
                                    Rectangle().fill(Color(white: 0.84)).frame(width: 0.75)
                                }
                                .overlay(alignment: .bottom) {
                                    Rectangle().fill(Color(white: 0.84)).frame(height: 0.75)
                                }

                            WordHorizontalRulerView(controller: controller)
                        }
                    }
                }

                HStack(spacing: 0) {
                    if !isFocusMode && isEditorInteractive && isOutlineSidebarVisible {
                        outlineSidebarView
                        Divider()
                    }

                    if !isFocusMode && isEditorInteractive && officePrefs.wordShowRuler {
                        WordVerticalRulerView(controller: controller)
                    }

                    documentCanvas
                }

                if !isFocusMode {
                    unifiedStatusFooter
                }
            }
            .background(Color(nsColor: WordPaperDrawer.lightDeskColor()))

            if isFocusMode {
                Button {
                    withAnimation(.easeInOut(duration: 0.16)) {
                        isFocusMode = false
                    }
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "arrow.down.right.and.arrow.up.left")
                            .font(.system(size: 11, weight: .semibold))
                        Text(loc.text(es: "Salir del modo enfoque (Esc)", en: "Exit Focus Mode (Esc)"))
                            .font(.system(size: 11.5, weight: .semibold))
                    }
                    .foregroundStyle(PreviewRibbonPalette.inkColor(for: officePrefs.ribbonVisualStyle))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(Color.white.opacity(0.96), in: Capsule())
                    .overlay(
                        Capsule()
                            .strokeBorder(PreviewRibbonPalette.cardBorder(for: officePrefs.ribbonVisualStyle), lineWidth: 1)
                    )
                    .shadow(color: Color.black.opacity(0.10), radius: 6, x: 0, y: 2)
                }
                .buttonStyle(.plain)
                .padding(.top, 12)
                .padding(.trailing, 16)
                .transition(.opacity)
            }
        }
        .environment(\.colorScheme, .light)
        .task(id: fileURL) {
            await loadWordDocument()
        }
        .onChange(of: showOriginalQuickLook) { _, nowOriginal in
            if nowOriginal {
                controller.captureLiveSnapshot()
                isFindBarVisible = false
                isFocusMode = false
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .standaloneOfficeAction)) { note in
            guard let raw = note.object as? String,
                  let action = StandaloneOfficeMenuAction(rawValue: raw) else { return }
            switch action {
            case .save:
                if canSaveDirectly { saveDocument() } else { saveDocumentCopy() }
            case .saveAs:
                saveDocumentCopy()
            case .undo:
                controller.undo()
            case .redo:
                controller.redo()
            case .find:
                triggerFindShortcut()
            case .printDoc:
                controller.printDocument()
            case .zoomIn:
                controller.zoomIn()
            case .zoomOut:
                controller.zoomOut()
            case .zoomReset:
                controller.resetZoom()
            case .toggleBold:
                controller.toggleBold()
            case .toggleItalic:
                controller.toggleItalic()
            case .toggleUnderline:
                controller.toggleUnderline()
            case .toggleStrikethrough:
                controller.toggleStrikethrough()
            case .clearFormatting:
                controller.clearFormatting()
            case .insertImage:
                controller.insertImageFromDisk()
            case .insertLink:
                isHyperlinkPopoverPresented = true
            case .showStats:
                isStatsPopoverPresented = true
            default:
                break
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
                    openHyperlinkEditor()
                }
                .keyboardShortcut("k", modifiers: [.command])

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

                Button("") {
                    if controller.formatPainterMode != .off {
                        controller.cancelFormatPainter()
                    } else if isFocusMode {
                        withAnimation(.easeInOut(duration: 0.16)) {
                            isFocusMode = false
                        }
                    } else if isFindBarVisible {
                        isFindBarVisible = false
                    }
                }
                .keyboardShortcut(.escape, modifiers: [])
            }
            .opacity(0)
            .frame(width: 0, height: 0)
            .allowsHitTesting(false)
        }
    }

    // MARK: - Cinta Unificada (Máx. 2 Filas: Principal + Formato Office/Google Colapsable)

    @ViewBuilder
    private var unifiedRibbon: some View {
        if GoogleWorkspaceMenuBar.isInsideStandaloneApp && officePrefs.ribbonVisualStyle == .googleDrive {
            googleDocsSinglePillToolbar
        } else if !officePrefs.isOfficeEditingEnabled {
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

    private var googleDocsSinglePillToolbar: some View {
        VStack(spacing: 0) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 3) {
                    Button {
                        triggerFindShortcut()
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "magnifyingglass")
                                .font(.system(size: 11.5, weight: .medium))
                            Text(loc.text(es: "Menús", en: "Menus"))
                                .font(.system(size: 11.5, weight: .medium))
                        }
                        .foregroundStyle(Color(red: 0.24, green: 0.26, blue: 0.30))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(Color.white, in: Capsule())
                        .overlay(Capsule().strokeBorder(Color(red: 0.82, green: 0.85, blue: 0.90), lineWidth: 0.75))
                    }
                    .buttonStyle(.plain)
                    .padding(.trailing, 3)

                    PreviewRibbonIconButton("arrow.uturn.backward", accentColor: PreviewRibbonPalette.wordAccent, help: loc.text(es: "Deshacer (⌘Z)", en: "Undo (⌘Z)"), disabled: !canSwitchToEditor || !controller.canUndo) {
                        performInEditor { controller.undo() }
                    }
                    PreviewRibbonIconButton("arrow.uturn.forward", accentColor: PreviewRibbonPalette.wordAccent, help: loc.text(es: "Rehacer (⇧⌘Z)", en: "Redo (⇧⌘Z)"), disabled: !canSwitchToEditor || !controller.canRedo) {
                        performInEditor { controller.redo() }
                    }
                    PreviewRibbonIconButton("printer", accentColor: PreviewRibbonPalette.wordAccent, help: loc.text(es: "Imprimir (⌘P)", en: "Print (⌘P)")) {
                        controller.printDocument()
                    }
                    PreviewRibbonIconButton("paintbrush.pointed", active: controller.formatPainterMode != .off, accentColor: PreviewRibbonPalette.wordAccent, help: loc.text(es: "Copiar formato", en: "Paint format"), disabled: !canSwitchToEditor) {
                        performInEditor { controller.toggleFormatPainter(locked: false) }
                    }

                    PreviewZoomControls(
                        zoomPercent: controller.zoomPercent,
                        presets: WordEditorController.zoomPresets,
                        minZoom: WordEditorController.minZoom,
                        maxZoom: WordEditorController.maxZoom,
                        onZoomOut: { controller.zoomOut() },
                        onZoomIn: { controller.zoomIn() },
                        onSelectZoom: { pct in controller.setZoom(pct) },
                        onFit: { controller.resetZoom() }
                    )

                    if officePrefs.isOfficeEditingEnabled {
                        PreviewRibbonDivider(height: 16)
                        paragraphStyleMenuControl
                        PreviewRibbonDivider(height: 16)
                        wordFontControls
                        PreviewRibbonDivider(height: 16)
                        textStyleToggleCluster
                        PreviewRibbonDivider(height: 16)
                        textColorCluster
                        PreviewRibbonDivider(height: 16)
                        quickInsertCluster
                        PreviewRibbonDivider(height: 16)
                        alignmentAndSpacingCluster
                        PreviewRibbonDivider(height: 16)
                        listsAndIndentCluster
                        PreviewRibbonDivider(height: 16)
                        pageLayoutControlsCluster
                        PreviewRibbonDivider(height: 16)
                        clearFormattingButton
                    }

                    if officePrefs.isOfficeEditingEnabled {
                        PreviewRibbonDivider(height: 16)
                        PreviewRibbonPillButton(
                            loc.text(es: "Editor", en: "Editor"),
                            systemName: "square.and.pencil",
                            variant: !showOriginalQuickLook ? .active : .standard,
                            accentColor: PreviewRibbonPalette.wordAccent
                        ) { showOriginalQuickLook = false }
                        PreviewRibbonPillButton(
                            loc.text(es: "Original", en: "Original"),
                            systemName: "eye",
                            variant: showOriginalQuickLook ? .active : .standard,
                            accentColor: PreviewRibbonPalette.wordAccent
                        ) {
                            controller.captureLiveSnapshot()
                            showOriginalQuickLook = true
                        }
                    }
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
            }
            .background(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(Color(red: 0.929, green: 0.949, blue: 0.980))
            )
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(Color.white)

            Rectangle().fill(Color(red: 0.89, green: 0.89, blue: 0.89)).frame(height: 0.75)
        }
        .environment(\.colorScheme, .light)
    }

    @ViewBuilder
    private var primaryToolbarRow: some View {
        // 1. Grupo unificado de Guardado: Guardar (⌘S) + Guardar como… (⇧⌘S)
        PreviewRibbonGroup(loc.text(es: "Archivo", en: "File")) {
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
        }

        PreviewRibbonDivider()

        // 2. Historial (Deshacer / Rehacer + Imprimir rápido en estilo Google Docs)
        PreviewRibbonGroup(loc.text(es: "Historial", en: "History")) {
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

            if isGoogleStyle {
                PreviewRibbonIconButton(
                    "printer",
                    accentColor: PreviewRibbonPalette.wordAccent,
                    help: loc.text(es: "Imprimir… (⌘P)", en: "Print… (⌘P)"),
                    disabled: !canExportOrCopy
                ) {
                    controller.printDocument()
                }
            }
        }

        PreviewRibbonDivider()

        // 3. Portapapeles: Menú de Copiado + Copiar formato (Format Painter con bloqueo)
        PreviewRibbonGroup(loc.text(es: "Portapapeles", en: "Clipboard")) {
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

            PreviewRibbonToggleButton(
                controller.formatPainterMode == .locked ? "paintbrush.pointed.fill" : "paintbrush",
                isOn: controller.formatPainterMode != .off && isEditorInteractive,
                accentColor: PreviewRibbonPalette.wordAccent,
                help: controller.formatPainterMode == .locked
                    ? loc.text(
                        es: "Copiar formato bloqueado (clic para desactivar · clic derecho para modo único)",
                        en: "Format Painter locked (click to cancel · right-click for single-use)"
                    )
                    : loc.text(
                        es: "Copiar formato (clic: aplicar una vez · clic derecho: bloquear para varios usos)",
                        en: "Format Painter (click: single use · right-click: lock continuous)"
                    ),
                disabled: !canSwitchToEditor
            ) {
                performInEditor { controller.toggleFormatPainter(locked: false) }
            }
            .contextMenu {
                Button {
                    performInEditor { controller.toggleFormatPainter(locked: false) }
                } label: {
                    Label(loc.text(es: "Copiar formato (un solo uso)", en: "Format Painter (Single Use)"), systemImage: "paintbrush")
                }

                Button {
                    performInEditor { controller.toggleFormatPainter(locked: true) }
                } label: {
                    Label(loc.text(es: "Bloquear copiar formato (varios usos)", en: "Lock Format Painter (Continuous)"), systemImage: "lock.fill")
                }

                if controller.formatPainterMode != .off {
                    Divider()
                    Button(role: .destructive) {
                        controller.cancelFormatPainter()
                    } label: {
                        Label(loc.text(es: "Cancelar copiar formato", en: "Cancel Format Painter"), systemImage: "xmark.circle")
                    }
                }
            }

            if controller.formatPainterMode != .off && isEditorInteractive {
                PreviewRibbonToggleButton(
                    controller.formatPainterMode == .locked ? "lock.fill" : "lock.open",
                    isOn: controller.formatPainterMode == .locked,
                    accentColor: PreviewRibbonPalette.wordAccent,
                    help: loc.text(es: "Alternar bloqueo continuo de Copiar formato", en: "Toggle continuous Format Painter lock")
                ) {
                    if controller.formatPainterMode == .locked {
                        controller.cancelFormatPainter()
                    } else {
                        controller.toggleFormatPainter(locked: true)
                    }
                }
            }
        }

        PreviewRibbonDivider()

        // 4. Zoom unificado (50%–250%, 100% reset)
        PreviewRibbonGroup(loc.text(es: "Zoom", en: "Zoom")) {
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
        }

        PreviewRibbonDivider()

        // 5. Vista: Buscar, Esquema, Regla, Modo enfoque, Vista de página, Estadísticas
        PreviewRibbonGroup(loc.text(es: "Vista", en: "View")) {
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
                "list.bullet.indent",
                isOn: isOutlineSidebarVisible && isEditorInteractive,
                accentColor: PreviewRibbonPalette.wordAccent,
                help: loc.text(es: "Panel de esquema de encabezados", en: "Document Headings Outline Sidebar"),
                disabled: !canSwitchToEditor
            ) {
                switchToEditorAndApplyImmediate {
                    controller.rebuildOutlineHeadings()
                    withAnimation(.easeInOut(duration: 0.14)) {
                        isOutlineSidebarVisible.toggle()
                    }
                }
            }

            PreviewRibbonToggleButton(
                "ruler",
                isOn: officePrefs.wordShowRuler && isEditorInteractive,
                accentColor: PreviewRibbonPalette.wordAccent,
                help: loc.text(
                    es: "Mostrar u ocultar regla de márgenes y sangrías (\(officePrefs.wordRulerUnit.shortUnitLabel))",
                    en: "Show or hide margins & indents ruler (\(officePrefs.wordRulerUnit.shortUnitLabel))"
                ),
                disabled: !canSwitchToEditor
            ) {
                switchToEditorAndApplyImmediate {
                    withAnimation(.easeInOut(duration: 0.14)) {
                        officePrefs.wordShowRuler.toggle()
                    }
                }
            }

            PreviewRibbonToggleButton(
                "arrow.up.left.and.arrow.down.right",
                isOn: isFocusMode,
                accentColor: PreviewRibbonPalette.wordAccent,
                help: loc.text(es: "Modo enfoque sin distracciones", en: "Focus / Distraction-Free Mode"),
                disabled: !canSwitchToEditor
            ) {
                switchToEditorAndApplyImmediate {
                    withAnimation(.easeInOut(duration: 0.16)) {
                        isFocusMode.toggle()
                    }
                }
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
        PreviewRibbonGroup(loc.text(es: "Modo", en: "Mode")) {
            if officePrefs.isOfficeEditingEnabled {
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
            } else {
                Text(loc.text(es: "Solo lectura", en: "Read-Only"))
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(PreviewRibbonPalette.secondaryInkColor(for: officePrefs.ribbonVisualStyle))
                    .padding(.horizontal, 8)
                    .frame(height: PreviewRibbonPalette.controlHeight)
                    .background(PreviewRibbonPalette.controlFill, in: RoundedRectangle(cornerRadius: PreviewRibbonPalette.cornerRadius, style: .continuous))
            }
        }

        PreviewRibbonDivider()

        // 7. Menú categorizado «Herramientas» (incluye todas las 20 herramientas nuevas + utilidades)
        PreviewMoreToolsMenu(disabled: isLoading) {
            Section(loc.text(es: "Edición y portapapeles", en: "Edit & Clipboard")) {
                Button {
                    performInEditor { controller.toggleFormatPainter(locked: false) }
                } label: {
                    Label(loc.text(es: "Copiar formato (un uso)", en: "Format Painter (Single Use)"), systemImage: "paintbrush")
                }
                .disabled(!canSwitchToEditor)

                Button {
                    performInEditor { controller.toggleFormatPainter(locked: true) }
                } label: {
                    Label(loc.text(es: "Bloquear copiar formato (múltiple)", en: "Lock Format Painter (Continuous)"), systemImage: "paintbrush.pointed.fill")
                }
                .disabled(!canSwitchToEditor)

                Divider()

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
                    openHyperlinkEditor()
                } label: {
                    Label(loc.text(es: "Hipervínculo… (⌘K)", en: "Hyperlink… (⌘K)"), systemImage: "link")
                }
                .disabled(!canSwitchToEditor)

                Button {
                    performInEditor { controller.insertImageFromDisk() }
                } label: {
                    Label(loc.text(es: "Imagen desde archivo…", en: "Image from Disk…"), systemImage: "photo.badge.plus")
                }
                .disabled(!canSwitchToEditor)

                Menu {
                    ForEach(WordCalloutKind.allCases) { kind in
                        Button {
                            performInEditor { controller.insertCalloutBox(kind) }
                        } label: {
                            Label(kind.displayName, systemImage: kind.symbolName)
                        }
                    }
                } label: {
                    Label(loc.text(es: "Cuadro destacado / Callout", en: "Callout / Info Box"), systemImage: "text.bubble")
                }
                .disabled(!canSwitchToEditor)

                Button {
                    performInEditor { controller.insertCodeBlock() }
                } label: {
                    Label(loc.text(es: "Bloque de código monoespaciado", en: "Monospace Code Block"), systemImage: "chevron.left.forwardslash.chevron.right")
                }
                .disabled(!canSwitchToEditor)

                Menu {
                    ForEach(WordQuickTemplateKind.allCases) { tpl in
                        Button {
                            performInEditor { controller.insertQuickTemplate(tpl) }
                        } label: {
                            Label(tpl.displayName, systemImage: tpl.symbolName)
                        }
                    }
                } label: {
                    Label(loc.text(es: "Plantilla rápida / Bloque de firma", en: "Quick Template / Signature Block"), systemImage: "doc.text.below.ecg")
                }
                .disabled(!canSwitchToEditor)

                Button {
                    performInEditor { controller.insertFootnote() }
                } label: {
                    Label(loc.text(es: "Nota al pie numerada", en: "Insert Footnote"), systemImage: "text.append")
                }
                .disabled(!canSwitchToEditor)

                Divider()

                Button {
                    performInEditor { controller.insertPageNumberStamp() }
                } label: {
                    Label(loc.text(es: "Sello de número de página", en: "Page Number Stamp"), systemImage: "number.circle")
                }
                .disabled(!canSwitchToEditor)

                Button {
                    performInEditor { controller.insertWordCountStamp() }
                } label: {
                    Label(loc.text(es: "Sello de conteo de palabras", en: "Word Count Stamp"), systemImage: "character.book.closed")
                }
                .disabled(!canSwitchToEditor)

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

            Section(loc.text(es: "Diseño de página y formato avanzado", en: "Page Layout & Advanced Format")) {
                Button {
                    switchToEditorAndApplyImmediate { openHeaderFooterEditor() }
                } label: {
                    Label(loc.text(es: "Encabezado y pie de página…", en: "Header & Footer…"), systemImage: "doc.richtext")
                }
                .disabled(!canSwitchToEditor)

                Button {
                    switchToEditorAndApplyImmediate { openWatermarkEditor() }
                } label: {
                    Label(loc.text(es: "Marca de agua…", en: "Page Watermark…"), systemImage: "drop.halffull")
                }
                .disabled(!canSwitchToEditor)

                Menu {
                    ForEach([1, 2, 3], id: \.self) { count in
                        Button {
                            performInEditor { controller.applyColumnCount(count) }
                        } label: {
                            HStack {
                                Text(
                                    count == 1
                                        ? loc.text(es: "1 columna", en: "1 Column")
                                        : loc.text(es: "\(count) columnas", en: "\(count) Columns")
                                )
                                if controller.pageLayout.columnCount == count {
                                    Image(systemName: "checkmark")
                                }
                            }
                        }
                    }
                } label: {
                    Label(loc.text(es: "Columnas de página", en: "Multi-Column Layout"), systemImage: "rectangle.split.2x1")
                }
                .disabled(!canSwitchToEditor)

                Menu {
                    ForEach(WordCharacterSpacingPreset.allCases) { preset in
                        Button {
                            performInEditor { controller.applyCharacterSpacing(preset) }
                        } label: {
                            HStack {
                                Text(preset.displayName)
                                if abs(controller.characterSpacingPt - preset.kernPt) < 0.25 {
                                    Image(systemName: "checkmark")
                                }
                            }
                        }
                    }
                } label: {
                    Label(loc.text(es: "Espaciado entre caracteres", en: "Character Spacing"), systemImage: "arrow.left.and.right.text.vertical")
                }
                .disabled(!canSwitchToEditor)

                Menu {
                    ForEach(WordParagraphBoxPreset.allCases) { preset in
                        Button(preset.displayName) {
                            performInEditor { controller.applyParagraphBox(preset) }
                        }
                    }
                } label: {
                    Label(loc.text(es: "Sombreado y borde de párrafo", en: "Paragraph Shading & Border Box"), systemImage: "rectangle.inset.filled")
                }
                .disabled(!canSwitchToEditor)

                Button {
                    performInEditor { controller.toggleDropCap() }
                } label: {
                    Label(loc.text(es: "Letra capital (Drop Cap)", en: "Toggle Drop Cap"), systemImage: "textformat.size.larger")
                }
                .disabled(!canSwitchToEditor)
            }

            Section(loc.text(es: "Texto y limpieza", en: "Text & Cleanup")) {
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

                Menu {
                    Button {
                        performInEditor { controller.convertQuotes(toSmart: true) }
                    } label: {
                        Label(loc.text(es: "Convertir a comillas tipográficas (“ ”)", en: "Convert to Smart Quotes (“ ”)"), systemImage: "quote.opening")
                    }
                    Button {
                        performInEditor { controller.convertQuotes(toSmart: false) }
                    } label: {
                        Label(loc.text(es: "Convertir a comillas rectas (\" \")", en: "Convert to Straight Quotes (\" \")"), systemImage: "text.quote")
                    }
                } label: {
                    Label(loc.text(es: "Comillas tipográficas ↔ rectas", en: "Smart ↔ Straight Quotes"), systemImage: "quote.bubble")
                }
                .disabled(!canSwitchToEditor)

                Button {
                    performInEditor { controller.cleanFormattingNoise() }
                } label: {
                    Label(loc.text(es: "Limpiar espacios y saltos sobrantes", en: "Clean Formatting Noise"), systemImage: "sparkles")
                }
                .disabled(!canSwitchToEditor)

                Menu {
                    Button {
                        performInEditor { controller.sortSelectedParagraphs(ascending: true) }
                    } label: {
                        Label(loc.text(es: "Ordenar párrafos A → Z", en: "Sort Paragraphs A → Z"), systemImage: "arrow.up.arrow.down")
                    }
                    Button {
                        performInEditor { controller.sortSelectedParagraphs(ascending: false) }
                    } label: {
                        Label(loc.text(es: "Ordenar párrafos Z → A", en: "Sort Paragraphs Z → A"), systemImage: "arrow.down.arrow.up")
                    }
                } label: {
                    Label(loc.text(es: "Ordenar párrafos seleccionados", en: "Sort Selected Paragraphs"), systemImage: "line.3.horizontal.decrease.circle")
                }
                .disabled(!canSwitchToEditor)
            }

            Section(loc.text(es: "Vista y regla", en: "View & Ruler")) {
                Button {
                    switchToEditorAndApplyImmediate {
                        officePrefs.wordShowRuler.toggle()
                    }
                } label: {
                    Label(
                        officePrefs.wordShowRuler
                            ? loc.text(es: "Ocultar regla horizontal", en: "Hide Horizontal Ruler")
                            : loc.text(es: "Mostrar regla horizontal", en: "Show Horizontal Ruler"),
                        systemImage: "ruler"
                    )
                }
                .disabled(!canSwitchToEditor)

                Menu {
                    ForEach(WordRulerUnit.allCases) { unit in
                        Button {
                            officePrefs.wordRulerUnit = unit
                        } label: {
                            HStack {
                                Text(unit.localizedTitle(using: loc))
                                if officePrefs.wordRulerUnit == unit {
                                    Image(systemName: "checkmark")
                                }
                            }
                        }
                    }
                } label: {
                    Label(
                        loc.text(es: "Unidades de regla (\(officePrefs.wordRulerUnit.shortUnitLabel))", en: "Ruler Units (\(officePrefs.wordRulerUnit.shortUnitLabel))"),
                        systemImage: "ruler.fill"
                    )
                }

                Button {
                    switchToEditorAndApplyImmediate {
                        controller.rebuildOutlineHeadings()
                        isOutlineSidebarVisible.toggle()
                    }
                } label: {
                    Label(
                        isOutlineSidebarVisible
                            ? loc.text(es: "Ocultar esquema de encabezados", en: "Hide Outline Sidebar")
                            : loc.text(es: "Mostrar esquema de encabezados", en: "Show Outline Sidebar"),
                        systemImage: "list.bullet.indent"
                    )
                }
                .disabled(!canSwitchToEditor)

                Button {
                    switchToEditorAndApplyImmediate {
                        withAnimation(.easeInOut(duration: 0.16)) {
                            isFocusMode.toggle()
                        }
                    }
                } label: {
                    Label(
                        isFocusMode
                            ? loc.text(es: "Salir del modo enfoque", en: "Exit Focus Mode")
                            : loc.text(es: "Activar modo enfoque", en: "Enter Focus Mode"),
                        systemImage: "arrow.up.left.and.arrow.down.right"
                    )
                }
                .disabled(!canSwitchToEditor)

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

    // MARK: - Fila 2: Tira de Formato Adaptativa (Microsoft Office Ribbon vs Google Docs Pill Bar)

    @ViewBuilder
    private var officeFormatToolbarRow: some View {
        if isGoogleStyle {
            // Orden estilo Google Docs: Estilos → Fuente & Tamaño (- 12 +) → B/I/U/S + Colores → Insertar → Alineación/Listas → Diseño → Limpiar
            paragraphStyleMenuControl

            PreviewRibbonDivider()

            wordFontControls

            PreviewRibbonDivider()

            textStyleToggleCluster

            PreviewRibbonDivider()

            textColorCluster

            PreviewRibbonDivider()

            quickInsertCluster

            PreviewRibbonDivider()

            alignmentAndSpacingCluster

            PreviewRibbonDivider()

            listsAndIndentCluster

            PreviewRibbonDivider()

            pageLayoutControlsCluster

            PreviewRibbonDivider()

            clearFormattingButton
        } else {
            // Orden estilo Microsoft Word 365 con etiquetas de grupo `PreviewRibbonGroup`
            PreviewRibbonGroup(loc.text(es: "Fuente", en: "Font")) {
                wordFontControls
                textStyleToggleCluster
                characterSpacingMenuControl
                textColorCluster
            }

            PreviewRibbonDivider()

            PreviewRibbonGroup(loc.text(es: "Estilos", en: "Styles")) {
                paragraphStyleMenuControl
                paragraphBoxMenuControl
                dropCapButton
                clearFormattingButton
            }

            PreviewRibbonDivider()

            PreviewRibbonGroup(loc.text(es: "Párrafo", en: "Paragraph")) {
                alignmentAndSpacingCluster
                listsAndIndentCluster
            }

            PreviewRibbonDivider()

            PreviewRibbonGroup(loc.text(es: "Insertar", en: "Insert")) {
                quickInsertCluster
            }

            PreviewRibbonDivider()

            PreviewRibbonGroup(loc.text(es: "Diseño", en: "Layout")) {
                pageLayoutControlsCluster
            }
        }
    }

    // MARK: - Subgrupos Reutilizables de la Fila 2

    private var wordFontControls: some View {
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
    }

    private var paragraphStyleMenuControl: some View {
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
    }

    private var textStyleToggleCluster: some View {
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
    }

    private var characterSpacingMenuControl: some View {
        PreviewRibbonMenu(
            nil,
            systemName: "arrow.left.and.right.text.vertical",
            active: abs(controller.characterSpacingPt) > 0.2,
            accentColor: PreviewRibbonPalette.wordAccent,
            help: loc.text(es: "Espaciado entre caracteres (kerning)", en: "Character spacing (kerning)"),
            disabled: !isEditorInteractive
        ) {
            ForEach(WordCharacterSpacingPreset.allCases) { preset in
                Button {
                    controller.applyCharacterSpacing(preset)
                } label: {
                    HStack {
                        Text(preset.displayName)
                        if abs(controller.characterSpacingPt - preset.kernPt) < 0.25 {
                            Image(systemName: "checkmark")
                        }
                    }
                }
            }
        }
    }

    private var textColorCluster: some View {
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
    }

    private var paragraphBoxMenuControl: some View {
        PreviewRibbonMenu(
            nil,
            systemName: "rectangle.inset.filled",
            active: false,
            accentColor: PreviewRibbonPalette.wordAccent,
            help: loc.text(es: "Sombreado y borde de párrafo", en: "Paragraph shading & border box"),
            disabled: !isEditorInteractive
        ) {
            ForEach(WordParagraphBoxPreset.allCases) { preset in
                Button(preset.displayName) {
                    controller.applyParagraphBox(preset)
                }
            }
        }
    }

    private var dropCapButton: some View {
        PreviewRibbonIconButton(
            "textformat.size.larger",
            accentColor: PreviewRibbonPalette.wordAccent,
            help: loc.text(es: "Alternar letra capital (Drop Cap) en el párrafo", en: "Toggle Drop Cap on current paragraph"),
            disabled: !isEditorInteractive
        ) {
            controller.toggleDropCap()
        }
    }

    private var alignmentAndSpacingCluster: some View {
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
    }

    private var listsAndIndentCluster: some View {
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
    }

    private var quickInsertCluster: some View {
        HStack(spacing: PreviewRibbonPalette.groupSpacing) {
            PreviewRibbonIconButton(
                "link",
                active: isHyperlinkPopoverPresented,
                accentColor: PreviewRibbonPalette.wordAccent,
                help: loc.text(es: "Insertar hipervínculo (⌘K)", en: "Insert Hyperlink (⌘K)"),
                disabled: !isEditorInteractive
            ) {
                openHyperlinkEditor()
            }
            .popover(isPresented: $isHyperlinkPopoverPresented, arrowEdge: .bottom) {
                hyperlinkPopover
            }

            PreviewRibbonIconButton(
                "photo.badge.plus",
                accentColor: PreviewRibbonPalette.wordAccent,
                help: loc.text(es: "Insertar imagen desde archivo", en: "Insert image from disk"),
                disabled: !isEditorInteractive
            ) {
                controller.insertImageFromDisk()
            }

            PreviewRibbonMenu(
                nil,
                systemName: "plus.square.on.square",
                active: false,
                accentColor: PreviewRibbonPalette.wordAccent,
                help: loc.text(es: "Insertar bloques (Callout, Código, Plantilla, Tabla, Nota al pie)", en: "Insert blocks (Callout, Code, Template, Table, Footnote)"),
                disabled: !isEditorInteractive
            ) {
                Section(loc.text(es: "Cuadros y bloques", en: "Boxes & Blocks")) {
                    ForEach(WordCalloutKind.allCases) { kind in
                        Button {
                            controller.insertCalloutBox(kind)
                        } label: {
                            Label(kind.displayName, systemImage: kind.symbolName)
                        }
                    }

                    Button {
                        controller.insertCodeBlock()
                    } label: {
                        Label(loc.text(es: "Bloque de código", en: "Code Block"), systemImage: "chevron.left.forwardslash.chevron.right")
                    }
                }

                Section(loc.text(es: "Plantillas y referencias", en: "Templates & References")) {
                    ForEach(WordQuickTemplateKind.allCases) { tpl in
                        Button {
                            controller.insertQuickTemplate(tpl)
                        } label: {
                            Label(tpl.displayName, systemImage: tpl.symbolName)
                        }
                    }

                    Button {
                        controller.insertFootnote()
                    } label: {
                        Label(loc.text(es: "Nota al pie", en: "Footnote"), systemImage: "text.append")
                    }

                    Button {
                        controller.insertSimpleTable(rows: 3, columns: 3)
                    } label: {
                        Label(loc.text(es: "Tabla 3×3", en: "3×3 Table"), systemImage: "tablecells")
                    }
                }
            }
        }
    }

    private var pageLayoutControlsCluster: some View {
        HStack(spacing: PreviewRibbonPalette.groupSpacing) {
            PreviewRibbonIconButton(
                "doc.richtext",
                active: isHeaderFooterPopoverPresented
                    || !(controller.pageLayout.headerText ?? "").isEmpty
                    || !(controller.pageLayout.footerText ?? "").isEmpty,
                accentColor: PreviewRibbonPalette.wordAccent,
                help: loc.text(es: "Editar encabezado y pie de página", en: "Edit Header & Footer"),
                disabled: !isEditorInteractive
            ) {
                openHeaderFooterEditor()
            }
            .popover(isPresented: $isHeaderFooterPopoverPresented, arrowEdge: .bottom) {
                headerFooterPopover
            }

            PreviewRibbonIconButton(
                "drop.halffull",
                active: isWatermarkPopoverPresented
                    || !(controller.pageLayout.watermarkText ?? "").isEmpty,
                accentColor: PreviewRibbonPalette.wordAccent,
                help: loc.text(es: "Marca de agua de página", en: "Page Watermark"),
                disabled: !isEditorInteractive
            ) {
                openWatermarkEditor()
            }
            .popover(isPresented: $isWatermarkPopoverPresented, arrowEdge: .bottom) {
                watermarkPopover
            }

            PreviewRibbonMenu(
                controller.pageLayout.columnCount > 1 ? "\(controller.pageLayout.columnCount)" : nil,
                systemName: "rectangle.split.2x1",
                active: controller.pageLayout.columnCount > 1,
                accentColor: PreviewRibbonPalette.wordAccent,
                help: loc.text(es: "Columnas de página (1 / 2 / 3)", en: "Page Columns (1 / 2 / 3)"),
                disabled: !isEditorInteractive
            ) {
                ForEach([1, 2, 3], id: \.self) { count in
                    Button {
                        controller.applyColumnCount(count)
                    } label: {
                        HStack {
                            Text(
                                count == 1
                                    ? loc.text(es: "1 columna", en: "1 Column")
                                    : loc.text(es: "\(count) columnas", en: "\(count) Columns")
                            )
                            if controller.pageLayout.columnCount == count {
                                Image(systemName: "checkmark")
                            }
                        }
                    }
                }
            }
        }
    }

    private var clearFormattingButton: some View {
        PreviewRibbonIconButton(
            "eraser",
            accentColor: PreviewRibbonPalette.wordAccent,
            help: loc.text(es: "Limpiar formato del texto seleccionado", en: "Clear formatting on selection"),
            disabled: !isEditorInteractive
        ) {
            controller.clearFormatting()
        }
    }

    // MARK: - Panel Lateral de Esquema de Encabezados (Outline Sidebar)

    private var outlineSidebarView: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 6) {
                Image(systemName: "list.bullet.indent")
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(PreviewRibbonPalette.primaryAccent(for: officePrefs.ribbonVisualStyle))
                Text(loc.text(es: "Esquema", en: "Outline"))
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(PreviewRibbonPalette.inkColor(for: officePrefs.ribbonVisualStyle))
                Spacer()
                Button {
                    withAnimation(.easeInOut(duration: 0.14)) {
                        isOutlineSidebarVisible = false
                    }
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(PreviewRibbonPalette.secondaryInkColor(for: officePrefs.ribbonVisualStyle))
                        .frame(width: 20, height: 20)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help(loc.text(es: "Cerrar esquema", en: "Close outline"))
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .background(Color.white)

            Divider()

            if controller.outlineHeadings.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Text(loc.text(es: "Sin encabezados detectados", en: "No headings found"))
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(PreviewRibbonPalette.inkColor(for: officePrefs.ribbonVisualStyle))
                    Text(
                        loc.text(
                            es: "Aplicá estilos de Título o Encabezado 1–3 desde la cinta para navegar rápidamente el documento.",
                            en: "Apply Title or Heading 1–3 styles from the ribbon to navigate the document quickly."
                        )
                    )
                    .font(.system(size: 11))
                    .foregroundStyle(PreviewRibbonPalette.secondaryInkColor(for: officePrefs.ribbonVisualStyle))
                    .fixedSize(horizontal: false, vertical: true)
                }
                .padding(12)
                Spacer()
            } else {
                ScrollView(.vertical, showsIndicators: true) {
                    LazyVStack(alignment: .leading, spacing: 2) {
                        ForEach(controller.outlineHeadings) { heading in
                            Button {
                                controller.jumpToOutlineHeading(heading)
                            } label: {
                                HStack(spacing: 5) {
                                    Circle()
                                        .fill(
                                            heading.level <= 1
                                                ? PreviewRibbonPalette.primaryAccent(for: officePrefs.ribbonVisualStyle)
                                                : PreviewRibbonPalette.secondaryInkColor(for: officePrefs.ribbonVisualStyle).opacity(0.45)
                                        )
                                        .frame(width: heading.level == 0 ? 5.5 : 4, height: heading.level == 0 ? 5.5 : 4)
                                    Text(heading.title)
                                        .font(
                                            .system(
                                                size: heading.level == 0 ? 12 : (heading.level == 1 ? 11.5 : 11),
                                                weight: heading.level <= 1 ? .semibold : .regular
                                            )
                                        )
                                        .foregroundStyle(PreviewRibbonPalette.inkColor(for: officePrefs.ribbonVisualStyle))
                                        .lineLimit(2)
                                        .multilineTextAlignment(.leading)
                                    Spacer(minLength: 0)
                                }
                                .padding(.leading, CGFloat(max(0, min(heading.level, 3))) * 12 + 8)
                                .padding(.trailing, 8)
                                .padding(.vertical, 5)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.vertical, 6)
                }
            }
        }
        .frame(width: 215)
        .background(Color(red: 0.976, green: 0.980, blue: 0.986))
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
                        .foregroundStyle(PreviewRibbonPalette.secondaryInkColor(for: officePrefs.ribbonVisualStyle))

                    TextField(
                        loc.text(es: "Reemplazar con…", en: "Replace with…"),
                        text: Binding(
                            get: { controller.replaceQuery },
                            set: { controller.replaceQuery = $0 }
                        )
                    )
                    .textFieldStyle(.plain)
                    .font(.system(size: PreviewRibbonPalette.labelFontSize))
                    .foregroundStyle(PreviewRibbonPalette.inkColor(for: officePrefs.ribbonVisualStyle))
                    .frame(width: 150)
                    .onSubmit {
                        controller.replaceCurrentMatch()
                    }
                }
                .padding(.horizontal, 8)
                .frame(height: PreviewRibbonPalette.controlHeight)
                .background(
                    RoundedRectangle(cornerRadius: PreviewRibbonPalette.inputCornerRadius(for: officePrefs.ribbonVisualStyle), style: .continuous)
                        .fill(Color.white)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: PreviewRibbonPalette.inputCornerRadius(for: officePrefs.ribbonVisualStyle), style: .continuous)
                        .strokeBorder(PreviewRibbonPalette.inputBorder(for: officePrefs.ribbonVisualStyle, hovered: false), lineWidth: 0.75)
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
        .background(PreviewRibbonPalette.outerBackground(for: officePrefs.ribbonVisualStyle))
    }

    // MARK: - Lienzo Principal (Hoja Blanca Pura Siempre Clara)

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
                    .foregroundStyle(PreviewRibbonPalette.secondaryInkColor(for: officePrefs.ribbonVisualStyle))
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color(nsColor: WordPaperDrawer.lightDeskColor()))
        } else if let loadError {
            VStack(spacing: 10) {
                Image(systemName: "exclamationmark.triangle")
                    .font(.system(size: 28))
                    .foregroundStyle(.orange)
                Text(loadError)
                    .font(.system(size: 12.5))
                    .foregroundStyle(PreviewRibbonPalette.secondaryInkColor(for: officePrefs.ribbonVisualStyle))
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 420)
                Button(loc.text(es: "Ver con Vista original (Quick Look)", en: "View Original Layout (Quick Look)")) {
                    showOriginalQuickLook = true
                }
                .buttonStyle(.borderedProminent)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color(nsColor: WordPaperDrawer.lightDeskColor()))
        } else if controller.hasLiveDocument {
            WordRichTextEditorRepresentable(
                fileURL: fileURL,
                controller: controller,
                zoomPercent: controller.zoomPercent,
                isPageView: controller.isPageView,
                isSpellCheckEnabled: controller.isSpellCheckEnabled,
                pageLayout: controller.pageLayout,
                ribbonStyle: officePrefs.ribbonVisualStyle
            )
            .id("\(fileURL.path)-\(controller.pageLayout.columnCount)")
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    // MARK: - Popovers Interactivos (Encabezado/Pie, Marca de Agua, Hipervínculo, Estadísticas)

    private var headerFooterPopover: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                Image(systemName: "doc.richtext")
                    .foregroundStyle(PreviewRibbonPalette.primaryAccent(for: officePrefs.ribbonVisualStyle))
                Text(loc.text(es: "Encabezado y pie de página", en: "Header & Footer"))
                    .font(.system(size: 12.5, weight: .semibold))
            }

            Divider()

            VStack(alignment: .leading, spacing: 4) {
                Text(loc.text(es: "Encabezado (parte superior de la hoja)", en: "Header (top of page)"))
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.secondary)
                TextField(
                    loc.text(es: "Ej. Informe confidencial · 2026", en: "e.g. Confidential Report · 2026"),
                    text: $headerDraft
                )
                .textFieldStyle(.roundedBorder)
                .font(.system(size: 12))
            }

            VStack(alignment: .leading, spacing: 4) {
                Text(loc.text(es: "Pie de página (parte inferior de la hoja)", en: "Footer (bottom of page)"))
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.secondary)
                TextField(
                    loc.text(es: "Ej. Página 1 · Uso interno", en: "e.g. Page 1 · Internal use"),
                    text: $footerDraft
                )
                .textFieldStyle(.roundedBorder)
                .font(.system(size: 12))
            }

            HStack {
                Button(loc.text(es: "Limpiar", en: "Clear")) {
                    headerDraft = ""
                    footerDraft = ""
                    controller.updateHeaderFooter(header: "", footer: "")
                    isHeaderFooterPopoverPresented = false
                }
                .buttonStyle(.bordered)

                Spacer()

                Button(loc.text(es: "Cancelar", en: "Cancel")) {
                    isHeaderFooterPopoverPresented = false
                }
                .buttonStyle(.bordered)

                Button(loc.text(es: "Aplicar", en: "Apply")) {
                    controller.updateHeaderFooter(header: headerDraft, footer: footerDraft)
                    isHeaderFooterPopoverPresented = false
                }
                .buttonStyle(.borderedProminent)
            }
        }
        .padding(14)
        .frame(width: 310)
        .environment(\.colorScheme, .light)
    }

    private var watermarkPopover: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                Image(systemName: "drop.halffull")
                    .foregroundStyle(PreviewRibbonPalette.primaryAccent(for: officePrefs.ribbonVisualStyle))
                Text(loc.text(es: "Marca de agua de página", en: "Page Watermark"))
                    .font(.system(size: 12.5, weight: .semibold))
            }

            Divider()

            VStack(alignment: .leading, spacing: 4) {
                Text(loc.text(es: "Ajustes rápidos", en: "Quick Presets"))
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.secondary)

                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 6) {
                    ForEach(WordWatermarkPreset.allCases) { preset in
                        let isActive = (preset.watermarkText ?? "") == (controller.pageLayout.watermarkText ?? "")
                        Button {
                            customWatermarkDraft = preset.watermarkText ?? ""
                            controller.applyWatermark(preset.watermarkText)
                            isWatermarkPopoverPresented = false
                        } label: {
                            Text(preset.displayName)
                                .font(.system(size: 11, weight: isActive ? .semibold : .regular))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 5)
                                .background(
                                    isActive
                                        ? PreviewRibbonPalette.activeFill(for: officePrefs.ribbonVisualStyle)
                                        : PreviewRibbonPalette.controlFill,
                                    in: RoundedRectangle(cornerRadius: 6, style: .continuous)
                                )
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            Divider()

            VStack(alignment: .leading, spacing: 4) {
                Text(loc.text(es: "Texto personalizado", en: "Custom Text"))
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.secondary)

                HStack(spacing: 6) {
                    TextField(
                        loc.text(es: "Ej. SOLO REVISIÓN", en: "e.g. FOR REVIEW ONLY"),
                        text: $customWatermarkDraft
                    )
                    .textFieldStyle(.roundedBorder)
                    .font(.system(size: 12))
                    .onSubmit {
                        controller.applyWatermark(customWatermarkDraft)
                        isWatermarkPopoverPresented = false
                    }

                    Button(loc.text(es: "Aplicar", en: "Apply")) {
                        controller.applyWatermark(customWatermarkDraft)
                        isWatermarkPopoverPresented = false
                    }
                    .buttonStyle(.borderedProminent)
                }
            }
        }
        .padding(14)
        .frame(width: 295)
        .environment(\.colorScheme, .light)
    }

    private var hyperlinkPopover: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                Image(systemName: "link")
                    .foregroundStyle(PreviewRibbonPalette.primaryAccent(for: officePrefs.ribbonVisualStyle))
                Text(loc.text(es: "Insertar hipervínculo", en: "Insert Hyperlink"))
                    .font(.system(size: 12.5, weight: .semibold))
            }

            Divider()

            VStack(alignment: .leading, spacing: 4) {
                Text(loc.text(es: "Texto visible", en: "Display Text"))
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.secondary)
                TextField(
                    loc.text(es: "Ej. Abrir documentación", en: "e.g. Open documentation"),
                    text: $linkTextDraft
                )
                .textFieldStyle(.roundedBorder)
                .font(.system(size: 12))
            }

            VStack(alignment: .leading, spacing: 4) {
                Text(loc.text(es: "Dirección URL", en: "URL Address"))
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.secondary)
                TextField(
                    "https://example.com",
                    text: $linkURLDraft
                )
                .textFieldStyle(.roundedBorder)
                .font(.system(size: 12))
                .onSubmit {
                    controller.insertHyperlink(text: linkTextDraft, urlString: linkURLDraft)
                    isHyperlinkPopoverPresented = false
                }
            }

            HStack {
                Spacer()
                Button(loc.text(es: "Cancelar", en: "Cancel")) {
                    isHyperlinkPopoverPresented = false
                }
                .buttonStyle(.bordered)

                Button(loc.text(es: "Insertar", en: "Insert")) {
                    controller.insertHyperlink(text: linkTextDraft, urlString: linkURLDraft)
                    isHyperlinkPopoverPresented = false
                }
                .buttonStyle(.borderedProminent)
                .disabled(linkURLDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .padding(14)
        .frame(width: 300)
        .environment(\.colorScheme, .light)
    }

    private var documentStatsPopover: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                Image(systemName: OfficeDocumentKind.word.symbolName)
                    .foregroundStyle(PreviewRibbonPalette.primaryAccent(for: officePrefs.ribbonVisualStyle))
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
        .environment(\.colorScheme, .light)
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
            if controller.formatPainterMode != .off && isEditorInteractive {
                Text(
                    controller.formatPainterMode == .locked
                        ? loc.text(es: "Copiar formato (bloqueado)", en: "Format Painter (Locked)")
                        : loc.text(es: "Copiar formato activo", en: "Format Painter Active")
                )
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(PreviewRibbonPalette.primaryAccent(for: officePrefs.ribbonVisualStyle))
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(PreviewRibbonPalette.activeFill(for: officePrefs.ribbonVisualStyle), in: Capsule())
            }

            if controller.hasUnsavedChanges {
                Text(loc.text(es: "Sin guardar", en: "Unsaved"))
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(.orange)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Color.orange.opacity(0.14), in: Capsule())
            }

            if isEditorInteractive && controller.pageLayout.columnCount > 1 {
                Text(loc.text(es: "\(controller.pageLayout.columnCount) cols", en: "\(controller.pageLayout.columnCount) cols"))
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(PreviewRibbonPalette.secondaryInkColor(for: officePrefs.ribbonVisualStyle))
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(PreviewRibbonPalette.controlFill, in: Capsule())
            }

            if isEditorInteractive {
                Text(
                    controller.isPageView
                        ? loc.text(es: "Página", en: "Page")
                        : loc.text(es: "Ancho completo", en: "Full Width")
                )
                .font(.system(size: 10.5, weight: .medium))
                .foregroundStyle(PreviewRibbonPalette.secondaryInkColor(for: officePrefs.ribbonVisualStyle))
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
