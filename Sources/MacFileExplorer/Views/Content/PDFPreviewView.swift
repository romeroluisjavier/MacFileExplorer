import AppKit
import CoreImage
import Foundation
import PDFKit
import SwiftUI
import UniformTypeIdentifiers

// MARK: - Modos y Enumeraciones del Visor PDF Interactivo

public enum PDFPreviewToolMode: String, CaseIterable, Identifiable, Sendable {
    case selectText
    case captureImage
    case drawRectangle
    case drawRedact

    public var id: String { rawValue }
}

private enum PDFDisplayModeOption: String, CaseIterable, Identifiable, Sendable {
    case singlePage
    case continuous
    case twoUp

    var id: String { rawValue }

    var pdfDisplayMode: PDFDisplayMode {
        switch self {
        case .singlePage: return .singlePage
        case .continuous: return .singlePageContinuous
        case .twoUp: return .twoUpContinuous
        }
    }

    var systemImage: String {
        switch self {
        case .singlePage: return "doc"
        case .continuous: return "doc.text"
        case .twoUp: return "book"
        }
    }

    @MainActor
    var localizedTitle: String {
        let loc = LocalizationManager.shared
        switch self {
        case .singlePage:
            return loc.text(es: "Una página", en: "Single Page")
        case .continuous:
            return loc.text(es: "Desplazamiento continuo", en: "Continuous Scroll")
        case .twoUp:
            return loc.text(es: "Dos páginas (libro)", en: "Two-Page Spread")
        }
    }
}

private enum PDFReadingMode: String, CaseIterable, Identifiable, Sendable {
    case normal
    case night
    case sepia

    var id: String { rawValue }

    var systemImage: String {
        switch self {
        case .normal: return "sun.max"
        case .night: return "moon.fill"
        case .sepia: return "book.pages"
        }
    }

    @MainActor
    var localizedTitle: String {
        let loc = LocalizationManager.shared
        switch self {
        case .normal:
            return loc.text(es: "Normal", en: "Normal")
        case .night:
            return loc.text(es: "Modo noche (invertido)", en: "Night Mode (Inverted)")
        case .sepia:
            return loc.text(es: "Sepia (papel cálido)", en: "Sepia (Warm Paper)")
        }
    }
}

private enum PDFStampPreset: String, CaseIterable, Identifiable, Sendable {
    case approved
    case draft
    case confidential
    case reviewed
    case finalVersion

    var id: String { rawValue }

    @MainActor
    var localizedStampText: String {
        let loc = LocalizationManager.shared
        switch self {
        case .approved:
            return loc.text(es: "APROBADO", en: "APPROVED")
        case .draft:
            return loc.text(es: "BORRADOR", en: "DRAFT")
        case .confidential:
            return loc.text(es: "CONFIDENCIAL", en: "CONFIDENTIAL")
        case .reviewed:
            return loc.text(es: "REVISADO", en: "REVIEWED")
        case .finalVersion:
            return loc.text(es: "FINAL", en: "FINAL")
        }
    }

    var defaultHex: String {
        switch self {
        case .approved: return "15803D"
        case .draft: return "D97706"
        case .confidential: return "DC2626"
        case .reviewed: return "1D4ED8"
        case .finalVersion: return "7E22CE"
        }
    }

    var systemImage: String {
        switch self {
        case .approved: return "checkmark.seal.fill"
        case .draft: return "pencil.and.outline"
        case .confidential: return "lock.shield.fill"
        case .reviewed: return "eye.circle.fill"
        case .finalVersion: return "flag.checkered"
        }
    }
}

private struct PDFOutlineEntry: Identifiable {
    let id: String
    let label: String
    let depth: Int
    let pageIndex: Int?
    let destination: PDFDestination?
}

private enum PDFUndoAction {
    case addAnnotations(items: [(page: PDFPage, annotation: PDFAnnotation)], labelES: String, labelEN: String)
    case rotatePage(page: PDFPage, oldRotation: Int, newRotation: Int)
    case insertPage(page: PDFPage, index: Int, labelES: String, labelEN: String)
    case deletePage(page: PDFPage, index: Int)

    @MainActor
    var localizedLabel: String {
        let loc = LocalizationManager.shared
        switch self {
        case let .addAnnotations(_, es, en), let .insertPage(_, _, es, en):
            return loc.text(es: es, en: en)
        case .rotatePage:
            return loc.text(es: "rotación de página", en: "page rotation")
        case .deletePage:
            return loc.text(es: "eliminación de página", en: "page deletion")
        }
    }
}

// MARK: - Anotaciones Personalizadas con Renderizado Nítido y Horneado Limpio al Guardar

/// Anotación PDF nativa que dibuja una imagen (`NSImage`) pegada desde el portapapeles sobre la página
/// y se consolida de forma limpia en una copia de exportación al guardar sin mutar la sesión viva.
private final class PDFPastedImageAnnotation: PDFAnnotation {
    static let customUserName = "MacFileExplorer.PastedImage"
    let pastedImage: NSImage

    init(bounds: CGRect, image: NSImage) {
        self.pastedImage = image
        super.init(bounds: bounds, forType: .stamp, withProperties: nil)
        self.userName = Self.customUserName
        self.shouldDisplay = true
        self.shouldPrint = true
    }

    required init?(coder: NSCoder) {
        self.pastedImage = NSImage()
        super.init(coder: coder)
    }

    func drawArtwork(in context: CGContext) {
        guard let cgImage = pastedImage.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
            return
        }
        context.saveGState()
        context.interpolationQuality = .high
        context.draw(cgImage, in: bounds)
        context.restoreGState()
    }

    override func draw(with box: PDFDisplayBox, in context: CGContext) {
        if pastedImage.cgImage(forProposedRect: nil, context: nil, hints: nil) != nil {
            drawArtwork(in: context)
        } else {
            super.draw(with: box, in: context)
        }
    }
}

/// Anotación de sello estilizado (Aprobado, Borrador, Confidencial, etc.) con tipografía y color configurables.
private final class PDFStampAnnotation: PDFAnnotation {
    static let customUserName = "MacFileExplorer.Stamp"
    let stampText: String
    let stampFont: NSFont
    let stampColor: NSColor

    init(bounds: CGRect, text: String, font: NSFont, color: NSColor) {
        self.stampText = text
        self.stampFont = font
        self.stampColor = color
        super.init(bounds: bounds, forType: .stamp, withProperties: nil)
        self.userName = Self.customUserName
        self.contents = text
        self.shouldDisplay = true
        self.shouldPrint = true
    }

    required init?(coder: NSCoder) {
        self.stampText = ""
        self.stampFont = NSFont.boldSystemFont(ofSize: 18)
        self.stampColor = .systemRed
        super.init(coder: coder)
    }

    func drawArtwork(in context: CGContext) {
        context.saveGState()

        let insetRect = bounds.insetBy(dx: 2, dy: 2)
        let cornerRadius: CGFloat = 6
        let outerPath = CGPath(roundedRect: insetRect, cornerWidth: cornerRadius, cornerHeight: cornerRadius, transform: nil)
        let innerPath = CGPath(roundedRect: insetRect.insetBy(dx: 3, dy: 3), cornerWidth: max(2, cornerRadius - 2), cornerHeight: max(2, cornerRadius - 2), transform: nil)

        context.setFillColor(stampColor.withAlphaComponent(0.11).cgColor)
        context.addPath(outerPath)
        context.fillPath()

        context.setStrokeColor(stampColor.withAlphaComponent(0.92).cgColor)
        context.setLineWidth(2.2)
        context.addPath(outerPath)
        context.strokePath()

        context.setStrokeColor(stampColor.withAlphaComponent(0.45).cgColor)
        context.setLineWidth(0.9)
        context.addPath(innerPath)
        context.strokePath()

        let paragraph = NSMutableParagraphStyle()
        paragraph.alignment = .center
        let attrs: [NSAttributedString.Key: Any] = [
            .font: stampFont,
            .foregroundColor: stampColor,
            .paragraphStyle: paragraph,
            .kern: 1.4
        ]
        let attrText = NSAttributedString(string: stampText, attributes: attrs)
        let textSize = attrText.size()
        let textRect = CGRect(
            x: insetRect.minX + 6,
            y: insetRect.midY - textSize.height * 0.5,
            width: max(10, insetRect.width - 12),
            height: textSize.height + 2
        )

        NSGraphicsContext.saveGraphicsState()
        let nsCtx = NSGraphicsContext(cgContext: context, flipped: false)
        NSGraphicsContext.current = nsCtx
        attrText.draw(in: textRect)
        NSGraphicsContext.restoreGraphicsState()

        context.restoreGState()
    }

    override func draw(with box: PDFDisplayBox, in context: CGContext) {
        drawArtwork(in: context)
    }
}

// MARK: - Subclase Interactiva de `PDFView`

@MainActor
private final class InteractiveExplorerPDFView: PDFView {
    var toolMode: PDFPreviewToolMode = .selectText {
        didSet {
            if toolMode == .selectText {
                clearMarqueeSelection()
            }
            updateMarqueeStyle()
            window?.invalidateCursorRects(for: self)
        }
    }

    var shapeBorderColor: NSColor = .systemRed {
        didSet {
            updateMarqueeStyle()
        }
    }

    var onCopySelectionTriggered: (() -> Void)?
    var onCopyPageImageTriggered: (() -> Void)?
    var onPasteTriggered: (() -> Void)?
    var onSaveTriggered: (() -> Void)?
    var onSaveAsTriggered: (() -> Void)?
    var onUndoTriggered: (() -> Void)?
    var onRedoTriggered: (() -> Void)?
    var onFindTriggered: (() -> Void)?
    var onPrintTriggered: (() -> Void)?
    var onZoomInTriggered: (() -> Void)?
    var onZoomOutTriggered: (() -> Void)?
    var onZoomFitTriggered: (() -> Void)?
    var onHighlightTriggered: (() -> Void)?
    var onImageRegionCaptured: ((NSImage, CGSize) -> Void)?
    var onShapeRegionDrawn: ((PDFPreviewToolMode, PDFPage, CGRect) -> Void)?

    private var dragStartPoint: NSPoint?
    private var marqueeRect: NSRect = .zero
    private let marqueeOverlayLayer = CAShapeLayer()

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        configureMarqueeLayer()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func configureMarqueeLayer() {
        marqueeOverlayLayer.lineWidth = 1.8
        marqueeOverlayLayer.isHidden = true
        marqueeOverlayLayer.zPosition = 999
        updateMarqueeStyle()
        layer?.addSublayer(marqueeOverlayLayer)
    }

    private func updateMarqueeStyle() {
        switch toolMode {
        case .selectText, .captureImage:
            marqueeOverlayLayer.strokeColor = NSColor.controlAccentColor.cgColor
            marqueeOverlayLayer.fillColor = NSColor.controlAccentColor.withAlphaComponent(0.16).cgColor
            marqueeOverlayLayer.lineDashPattern = [5, 4]
        case .drawRectangle:
            marqueeOverlayLayer.strokeColor = shapeBorderColor.cgColor
            marqueeOverlayLayer.fillColor = shapeBorderColor.withAlphaComponent(0.12).cgColor
            marqueeOverlayLayer.lineDashPattern = nil
        case .drawRedact:
            marqueeOverlayLayer.strokeColor = NSColor.black.cgColor
            marqueeOverlayLayer.fillColor = NSColor.black.withAlphaComponent(0.65).cgColor
            marqueeOverlayLayer.lineDashPattern = nil
        }
    }

    private func ensureMarqueeLayerAttached() {
        if marqueeOverlayLayer.superlayer == nil {
            wantsLayer = true
            layer?.addSublayer(marqueeOverlayLayer)
        }
    }

    private func clearMarqueeSelection() {
        dragStartPoint = nil
        marqueeRect = .zero
        marqueeOverlayLayer.isHidden = true
        marqueeOverlayLayer.path = nil
    }

    private var usesCrosshairDrag: Bool {
        toolMode == .captureImage || toolMode == .drawRectangle || toolMode == .drawRedact
    }

    override func resetCursorRects() {
        if usesCrosshairDrag {
            addCursorRect(bounds, cursor: .crosshair)
        } else {
            super.resetCursorRects()
        }
    }

    // MARK: - Atajos de Teclado Nativos (⌘S, ⇧⌘S, ⌘Z, ⇧⌘Z, ⌘C, ⌘V, ⌘A, ⌘F, ⌘P, ⌘+, ⌘-, ⌘0)

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        let key = event.charactersIgnoringModifiers?.lowercased() ?? ""
        let isEditingTextField = (window?.firstResponder is NSTextView) && !(window?.firstResponder === self)

        if flags == [.command, .shift] {
            switch key {
            case "s":
                onSaveAsTriggered?()
                return true
            case "z":
                if !isEditingTextField {
                    onRedoTriggered?()
                    return true
                }
            case "+", "=":
                if !isEditingTextField {
                    onZoomInTriggered?()
                    return true
                }
            default:
                break
            }
        }

        if flags == .command {
            switch key {
            case "s":
                onSaveTriggered?()
                return true
            case "f":
                onFindTriggered?()
                return true
            case "p":
                onPrintTriggered?()
                return true
            case "c":
                if !isEditingTextField {
                    onCopySelectionTriggered?()
                    return true
                }
            case "v":
                if !isEditingTextField {
                    onPasteTriggered?()
                    return true
                }
            case "a":
                if !isEditingTextField {
                    selectAll(nil)
                    return true
                }
            case "z":
                if !isEditingTextField {
                    onUndoTriggered?()
                    return true
                }
            case "+", "=":
                if !isEditingTextField {
                    onZoomInTriggered?()
                    return true
                }
            case "-":
                if !isEditingTextField {
                    onZoomOutTriggered?()
                    return true
                }
            case "0":
                if !isEditingTextField {
                    onZoomFitTriggered?()
                    return true
                }
            default:
                break
            }
        }
        return super.performKeyEquivalent(with: event)
    }

    // MARK: - Menú Contextual Enriquecido (Clic Derecho en el PDF)

    override func menu(for event: NSEvent) -> NSMenu? {
        let loc = LocalizationManager.shared
        let menu = super.menu(for: event) ?? NSMenu()
        if !menu.items.isEmpty {
            menu.insertItem(.separator(), at: 0)
        }

        let pasteItem = NSMenuItem(
            title: loc.text(es: "Pegar texto o imagen aquí (⌘V)", en: "Paste Text or Image Here (⌘V)"),
            action: #selector(handleContextPaste(_:)),
            keyEquivalent: ""
        )
        pasteItem.target = self
        menu.insertItem(pasteItem, at: 0)

        let copyPageImgItem = NSMenuItem(
            title: loc.text(es: "Copiar página actual como imagen (PNG)", en: "Copy Current Page as Image (PNG)"),
            action: #selector(handleContextCopyPageImage(_:)),
            keyEquivalent: ""
        )
        copyPageImgItem.target = self
        menu.insertItem(copyPageImgItem, at: 0)

        let hasSelection = !(currentSelection?.string?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true)
        if hasSelection {
            let highlightItem = NSMenuItem(
                title: loc.text(es: "Resaltar texto seleccionado", en: "Highlight Selected Text"),
                action: #selector(handleContextHighlight(_:)),
                keyEquivalent: ""
            )
            highlightItem.target = self
            menu.insertItem(highlightItem, at: 0)
        }

        let copyTextItem = NSMenuItem(
            title: hasSelection
                ? loc.text(es: "Copiar texto seleccionado (⌘C)", en: "Copy Selected Text (⌘C)")
                : loc.text(es: "Copiar texto de esta página (⌘C)", en: "Copy Current Page Text (⌘C)"),
            action: #selector(handleContextCopyText(_:)),
            keyEquivalent: ""
        )
        copyTextItem.target = self
        menu.insertItem(copyTextItem, at: 0)

        return menu
    }

    @objc private func handleContextCopyText(_ sender: Any?) {
        onCopySelectionTriggered?()
    }

    @objc private func handleContextHighlight(_ sender: Any?) {
        onHighlightTriggered?()
    }

    @objc private func handleContextCopyPageImage(_ sender: Any?) {
        onCopyPageImageTriggered?()
    }

    @objc private func handleContextPaste(_ sender: Any?) {
        onPasteTriggered?()
    }

    // MARK: - Selección Rectangular para Recorte HD / Rectángulo / Censura

    override func mouseDown(with event: NSEvent) {
        window?.makeFirstResponder(self)
        guard usesCrosshairDrag else {
            super.mouseDown(with: event)
            return
        }
        ensureMarqueeLayerAttached()
        updateMarqueeStyle()
        let pt = convert(event.locationInWindow, from: nil)
        dragStartPoint = pt
        marqueeRect = NSRect(origin: pt, size: .zero)
        marqueeOverlayLayer.isHidden = false
        marqueeOverlayLayer.path = CGPath(rect: marqueeRect, transform: nil)
    }

    override func mouseDragged(with event: NSEvent) {
        guard usesCrosshairDrag, let start = dragStartPoint else {
            super.mouseDragged(with: event)
            return
        }
        let current = convert(event.locationInWindow, from: nil)
        let rect = NSRect(
            x: min(start.x, current.x),
            y: min(start.y, current.y),
            width: abs(current.x - start.x),
            height: abs(current.y - start.y)
        ).intersection(bounds)
        marqueeRect = rect
        marqueeOverlayLayer.path = CGPath(rect: rect, transform: nil)
    }

    override func mouseUp(with event: NSEvent) {
        guard usesCrosshairDrag, dragStartPoint != nil else {
            super.mouseUp(with: event)
            return
        }
        let activeTool = toolMode
        let finalRect = marqueeRect
        clearMarqueeSelection()

        guard finalRect.width >= 8, finalRect.height >= 8 else {
            return
        }

        if activeTool == .captureImage {
            captureRegionAsImage(viewRect: finalRect)
        } else {
            let centerPt = NSPoint(x: finalRect.midX, y: finalRect.midY)
            guard let page = page(for: centerPt, nearest: true) else { return }
            let pageRect = convert(finalRect, to: page)
            let clipped = pageRect.intersection(page.bounds(for: .cropBox))
            guard clipped.width >= 4, clipped.height >= 4 else { return }
            onShapeRegionDrawn?(activeTool, page, clipped)
        }
    }

    private func captureRegionAsImage(viewRect: NSRect) {
        let centerPt = NSPoint(x: viewRect.midX, y: viewRect.midY)
        guard let page = page(for: centerPt, nearest: true) else { return }

        let pageRect = convert(viewRect, to: page)
        let pageBounds = page.bounds(for: .cropBox)
        let clipped = pageRect.intersection(pageBounds)
        guard clipped.width >= 4, clipped.height >= 4 else { return }

        let scale: CGFloat = 2.5
        let pixelW = max(1, Int((clipped.width * scale).rounded()))
        let pixelH = max(1, Int((clipped.height * scale).rounded()))
        guard let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: pixelW,
            pixelsHigh: pixelH,
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .deviceRGB,
            bytesPerRow: 0,
            bitsPerPixel: 0
        ) else { return }

        rep.size = NSSize(width: clipped.width, height: clipped.height)
        NSGraphicsContext.saveGraphicsState()
        if let ctx = NSGraphicsContext(bitmapImageRep: rep) {
            NSGraphicsContext.current = ctx
            let cg = ctx.cgContext
            cg.setFillColor(NSColor.white.cgColor)
            cg.fill(CGRect(x: 0, y: 0, width: clipped.width, height: clipped.height))
            cg.translateBy(x: -clipped.origin.x, y: -clipped.origin.y)
            page.draw(with: .cropBox, to: cg)
        }
        NSGraphicsContext.restoreGraphicsState()

        let image = NSImage(size: NSSize(width: clipped.width, height: clipped.height))
        image.addRepresentation(rep)
        onImageRegionCaptured?(image, CGSize(width: pixelW, height: pixelH))
    }
}

// MARK: - Controlador Observable del Visor PDF

@MainActor
@Observable
private final class PDFPreviewController: NSObject {
    static let zoomSteps: [Int] = PreviewZoomControls.defaultPresets // [50, 75, 100, 125, 150, 200, 250]
    static let minZoomPercent: Int = 50
    static let maxZoomPercent: Int = 250

    var document: PDFDocument?
    var fileURL: URL?
    var fileSizeBytes: Int64 = 0
    var currentPageIndex: Int = 0
    var pageCount: Int = 0
    var currentPageSize: CGSize = .zero
    var zoomPercent: Int = 100
    var hasTextSelection: Bool = false

    // Modos de herramienta, presentación y lectura
    var toolMode: PDFPreviewToolMode = .selectText
    var displayMode: PDFDisplayModeOption = .continuous
    var readingMode: PDFReadingMode = .normal
    var showThumbnails: Bool = false
    var showOutline: Bool = false
    var isToolsRowExpanded: Bool = true
    var outlineEntries: [PDFOutlineEntry] = []

    // Tipografía y color compartidos (estilo Office) para Notas de Texto, Texto Pegado, Sellos y Formas
    var annotationFontFamily: PreviewFontFamily = .helveticaNeue
    var annotationFontSize: Double = 13
    var annotationColorHex: String = "18181B"
    var highlightColorHex: String = "FACC15"

    // Búsqueda
    var isSearchVisible: Bool = false
    var searchQuery: String = ""
    var searchMatches: [PDFSelection] = []
    var activeMatchIndex: Int = 0

    // Nota de texto libre y diálogo "Ir a página"
    var draftNoteText: String = ""
    var noteHasCardBackground: Bool = true
    var goToPageInput: String = ""

    // Historial unificado de Deshacer / Rehacer y estado guardado
    var hasUnsavedEdits: Bool = false
    private var undoStack: [PDFUndoAction] = []
    private var redoStack: [PDFUndoAction] = []
    private var savedUndoMarker: Int? = 0
    private var annotationPlacementCounter: Int = 0

    var canUndo: Bool { !undoStack.isEmpty }
    var canRedo: Bool { !redoStack.isEmpty }
    var undoCount: Int { undoStack.count }

    var feedbackBanner: (text: String, isError: Bool)? = nil
    var loadError: String? = nil

    weak var pdfView: InteractiveExplorerPDFView?
    weak var thumbnailView: PDFThumbnailView?

    private var feedbackClearTask: Task<Void, Never>?

    var annotationNSColor: NSColor {
        OfficeColorCodec.nsColor(fromHex: annotationColorHex) ?? .black
    }

    var highlightNSColor: NSColor {
        (OfficeColorCodec.nsColor(fromHex: highlightColorHex) ?? NSColor.systemYellow).withAlphaComponent(0.45)
    }

    var totalAnnotationsCount: Int {
        guard let document else { return 0 }
        var total = 0
        for idx in 0..<document.pageCount {
            total += document.page(at: idx)?.annotations.count ?? 0
        }
        return total
    }

    // MARK: - Carga de Documento

    func load(url: URL) {
        fileURL = url
        fileSizeBytes = readFileSize(at: url)
        loadError = nil
        hasUnsavedEdits = false
        undoStack.removeAll()
        redoStack.removeAll()
        savedUndoMarker = 0
        annotationPlacementCounter = 0
        searchMatches.removeAll()
        activeMatchIndex = 0
        searchQuery = ""
        isSearchVisible = false
        toolMode = .selectText

        guard let doc = PDFDocument(url: url) else {
            document = nil
            pageCount = 0
            currentPageIndex = 0
            currentPageSize = .zero
            outlineEntries = []
            loadError = LocalizationManager.shared.text(
                es: "No se pudo abrir este archivo PDF.",
                en: "Could not open this PDF file."
            )
            return
        }

        document = doc
        pageCount = doc.pageCount
        currentPageIndex = 0
        rebuildOutlineEntries()
        applyDocumentToViews()
    }

    func attach(pdfView: InteractiveExplorerPDFView, thumbnailView: PDFThumbnailView) {
        self.pdfView = pdfView
        self.thumbnailView = thumbnailView
        thumbnailView.pdfView = pdfView

        NotificationCenter.default.removeObserver(self)
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handlePageChanged(_:)),
            name: .PDFViewPageChanged,
            object: pdfView
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleScaleChanged(_:)),
            name: .PDFViewScaleChanged,
            object: pdfView
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleSelectionChanged(_:)),
            name: .PDFViewSelectionChanged,
            object: pdfView
        )

        pdfView.toolMode = toolMode
        pdfView.shapeBorderColor = annotationNSColor
        pdfView.onCopySelectionTriggered = { [weak self] in
            self?.copySelectedOrPageText()
        }
        pdfView.onCopyPageImageTriggered = { [weak self] in
            self?.copyCurrentPageAsImage()
        }
        pdfView.onPasteTriggered = { [weak self] in
            self?.pasteFromClipboardIntoCurrentPage()
        }
        pdfView.onSaveTriggered = { [weak self] in
            self?.saveDocumentChanges()
        }
        pdfView.onSaveAsTriggered = { [weak self] in
            self?.saveDocumentAs()
        }
        pdfView.onUndoTriggered = { [weak self] in
            self?.undo()
        }
        pdfView.onRedoTriggered = { [weak self] in
            self?.redo()
        }
        pdfView.onFindTriggered = { [weak self] in
            self?.isSearchVisible = true
        }
        pdfView.onPrintTriggered = { [weak self] in
            self?.printDocument()
        }
        pdfView.onZoomInTriggered = { [weak self] in
            self?.zoomIn()
        }
        pdfView.onZoomOutTriggered = { [weak self] in
            self?.zoomOut()
        }
        pdfView.onZoomFitTriggered = { [weak self] in
            self?.zoomFitPage()
        }
        pdfView.onHighlightTriggered = { [weak self] in
            self?.applyMarkupToSelection(.highlight)
        }
        pdfView.onImageRegionCaptured = { [weak self] image, pixelSize in
            self?.writeImageToPasteboard(image)
            let loc = LocalizationManager.shared
            self?.showFeedback(
                loc.text(
                    es: "Recorte copiado como PNG (\(Int(pixelSize.width))×\(Int(pixelSize.height)) px)",
                    en: "Region copied as PNG (\(Int(pixelSize.width))×\(Int(pixelSize.height)) px)"
                )
            )
            self?.setToolMode(.selectText)
        }
        pdfView.onShapeRegionDrawn = { [weak self] mode, page, rect in
            self?.createDrawnBoxAnnotation(mode: mode, on: page, bounds: rect)
        }

        applyDocumentToViews()
    }

    private func applyDocumentToViews() {
        guard let pdfView, let doc = document else { return }
        if pdfView.document !== doc {
            pdfView.document = doc
            pdfView.autoScales = true
            pdfView.displayMode = displayMode.pdfDisplayMode
            pdfView.displaysPageBreaks = true
            pdfView.displayDirection = .vertical
        }
        applyReadingMode()
        thumbnailView?.pdfView = pdfView
        syncStateFromPDFView()
        DispatchQueue.main.async { [weak self] in
            self?.syncStateFromPDFView()
        }
    }

    func setToolMode(_ mode: PDFPreviewToolMode) {
        toolMode = mode
        pdfView?.toolMode = mode
        pdfView?.shapeBorderColor = annotationNSColor
        let loc = LocalizationManager.shared
        switch mode {
        case .selectText:
            break
        case .captureImage:
            showFeedback(
                loc.text(
                    es: "Arrastrá un rectángulo sobre el PDF para copiarlo como imagen HD",
                    en: "Drag a rectangle over the PDF to copy it as an HD image"
                )
            )
        case .drawRectangle:
            showFeedback(
                loc.text(
                    es: "Arrastrá sobre la página para dibujar un recuadro",
                    en: "Drag on the page to draw a rectangle box"
                )
            )
        case .drawRedact:
            showFeedback(
                loc.text(
                    es: "Arrastrá sobre el área que querés ocultar (censura)",
                    en: "Drag over the area you want to redact"
                )
            )
        }
    }

    func setDisplayMode(_ mode: PDFDisplayModeOption) {
        displayMode = mode
        pdfView?.displayMode = mode.pdfDisplayMode
        pdfView?.displaysAsBook = (mode == .twoUp)
        pdfView?.layoutDocumentView()
        syncStateFromPDFView()
        showFeedback(mode.localizedTitle)
    }

    func setReadingMode(_ mode: PDFReadingMode) {
        readingMode = mode
        applyReadingMode()
        showFeedback(mode.localizedTitle)
    }

    func applyReadingMode() {
        guard let pdfView else { return }
        pdfView.wantsLayer = true
        pdfView.layerUsesCoreImageFilters = true

        switch readingMode {
        case .normal:
            pdfView.backgroundColor = NSColor.underPageBackgroundColor
            pdfView.contentFilters = []
        case .night:
            pdfView.backgroundColor = NSColor(calibratedWhite: 0.13, alpha: 1.0)
            var filters: [CIFilter] = []
            if let invert = CIFilter(name: "CIColorInvert") {
                filters.append(invert)
            }
            if let hue = CIFilter(name: "CIHueAdjust") {
                hue.setValue(Double.pi, forKey: kCIInputAngleKey)
                filters.append(hue)
            }
            pdfView.contentFilters = filters
        case .sepia:
            pdfView.backgroundColor = NSColor(calibratedRed: 0.91, green: 0.86, blue: 0.76, alpha: 1.0)
            if let sepia = CIFilter(name: "CISepiaTone") {
                sepia.setValue(0.30, forKey: kCIInputIntensityKey)
                pdfView.contentFilters = [sepia]
            } else {
                pdfView.contentFilters = []
            }
        }
    }

    func selectAnnotationColor(hex: String) {
        annotationColorHex = hex
        pdfView?.shapeBorderColor = annotationNSColor
    }

    // MARK: - Navegación de Páginas e Índice (Outline)

    func goToFirstPage() {
        guard let first = document?.page(at: 0) else { return }
        pdfView?.go(to: first)
        syncStateFromPDFView()
    }

    func goToLastPage() {
        guard let doc = document, doc.pageCount > 0, let last = doc.page(at: doc.pageCount - 1) else { return }
        pdfView?.go(to: last)
        syncStateFromPDFView()
    }

    func goToPreviousPage() {
        pdfView?.goToPreviousPage(nil)
        syncStateFromPDFView()
    }

    func goToNextPage() {
        pdfView?.goToNextPage(nil)
        syncStateFromPDFView()
    }

    func goToPage(oneBasedNumber: Int) {
        guard let doc = document, doc.pageCount > 0 else { return }
        let clamped = max(1, min(doc.pageCount, oneBasedNumber))
        if let page = doc.page(at: clamped - 1) {
            pdfView?.go(to: page)
            syncStateFromPDFView()
        }
    }

    func navigateToOutline(_ entry: PDFOutlineEntry) {
        if let dest = entry.destination {
            pdfView?.go(to: dest)
            syncStateFromPDFView()
        } else if let idx = entry.pageIndex, let page = document?.page(at: idx) {
            pdfView?.go(to: page)
            syncStateFromPDFView()
        }
    }

    private func rebuildOutlineEntries() {
        guard let doc = document, let root = doc.outlineRoot else {
            outlineEntries = []
            return
        }
        var collected: [PDFOutlineEntry] = []
        var counter = 0

        func traverse(_ node: PDFOutline, depth: Int) {
            for i in 0..<node.numberOfChildren {
                guard let child = node.child(at: i) else { continue }
                counter += 1
                let label = (child.label ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                let destination = child.destination ?? (child.action as? PDFActionGoTo)?.destination
                let pageIdx: Int? = destination?.page.map { doc.index(for: $0) }
                if !label.isEmpty {
                    collected.append(
                        PDFOutlineEntry(
                            id: "\(counter)-\(depth)-\(label)",
                            label: label,
                            depth: min(depth, 4),
                            pageIndex: pageIdx,
                            destination: destination
                        )
                    )
                }
                if child.numberOfChildren > 0 {
                    traverse(child, depth: depth + 1)
                }
            }
        }

        traverse(root, depth: 0)
        outlineEntries = collected
    }

    // MARK: - Zoom (50%–250%, Ajustar a Página, Ajustar al Ancho)

    func setZoom(percent: Int) {
        guard let pdfView else { return }
        let clamped = max(Self.minZoomPercent, min(Self.maxZoomPercent, percent))
        pdfView.autoScales = false
        pdfView.scaleFactor = CGFloat(clamped) / 100.0
        zoomPercent = clamped
    }

    func zoomIn() {
        let next = Self.zoomSteps.first(where: { $0 > zoomPercent + 2 }) ?? min(Self.maxZoomPercent, zoomPercent + 25)
        setZoom(percent: next)
    }

    func zoomOut() {
        let prev = Self.zoomSteps.last(where: { $0 < zoomPercent - 2 }) ?? max(Self.minZoomPercent, zoomPercent - 25)
        setZoom(percent: prev)
    }

    func zoomFitPage() {
        guard let pdfView else { return }
        pdfView.autoScales = true
        let fitScale = pdfView.scaleFactorForSizeToFit
        if fitScale > 0 {
            pdfView.scaleFactor = fitScale
        }
        syncStateFromPDFView()
        DispatchQueue.main.async { [weak self] in
            self?.syncStateFromPDFView()
        }
    }

    func zoomFitWidth() {
        guard let pdfView,
              let page = pdfView.currentPage ?? document?.page(at: currentPageIndex) else { return }
        let pageRect = page.bounds(for: .cropBox)
        let isSideways = (page.rotation == 90 || page.rotation == 270)
        let effectiveWidth = isSideways ? pageRect.height : pageRect.width
        let availableWidth = max(120, pdfView.bounds.width - 32)
        guard effectiveWidth > 0 else { return }
        let targetScale = max(
            CGFloat(Self.minZoomPercent) / 100.0,
            min(CGFloat(Self.maxZoomPercent) / 100.0, availableWidth / effectiveWidth)
        )
        pdfView.autoScales = false
        pdfView.scaleFactor = targetScale
        syncStateFromPDFView()
    }

    // MARK: - Rotación de Páginas (con Deshacer / Rehacer)

    func rotateCurrentPage(deltaDegrees: Int) {
        guard let page = pdfView?.currentPage ?? document?.page(at: currentPageIndex) else { return }
        let oldRot = page.rotation
        let newRot = ((oldRot + deltaDegrees) % 360 + 360) % 360
        page.rotation = newRot
        recordEdit(.rotatePage(page: page, oldRotation: oldRot, newRotation: newRot))
        pdfView?.layoutDocumentView()
        syncStateFromPDFView()

        let loc = LocalizationManager.shared
        let directionText = deltaDegrees < 0
            ? loc.text(es: "izquierda", en: "left")
            : loc.text(es: "derecha", en: "right")
        showFeedback(
            loc.text(
                es: "Página \(currentPageIndex + 1) rotada 90° a la \(directionText) (⌘S para guardar)",
                en: "Page \(currentPageIndex + 1) rotated 90° \(directionText) (⌘S to save)"
            )
        )
    }

    // MARK: - Copiar Texto e Imágenes

    func copySelectedOrPageText() {
        let loc = LocalizationManager.shared
        if let selected = pdfView?.currentSelection?.string?.trimmingCharacters(in: .whitespacesAndNewlines),
           !selected.isEmpty {
            writeTextToPasteboard(selected)
            showFeedback(loc.text(es: "Texto seleccionado copiado", en: "Selected text copied"))
            return
        }
        copyCurrentPageText()
    }

    func copyCurrentPageText() {
        let loc = LocalizationManager.shared
        if let pageText = (pdfView?.currentPage ?? document?.page(at: currentPageIndex))?
            .string?.trimmingCharacters(in: .whitespacesAndNewlines),
           !pageText.isEmpty {
            writeTextToPasteboard(pageText)
            showFeedback(
                loc.text(
                    es: "Texto de la página \(currentPageIndex + 1) copiado",
                    en: "Page \(currentPageIndex + 1) text copied"
                )
            )
            return
        }
        copyCurrentPageAsImage()
    }

    func copyAllDocumentText() {
        let loc = LocalizationManager.shared
        guard let fullText = document?.string?.trimmingCharacters(in: .whitespacesAndNewlines),
              !fullText.isEmpty else {
            showFeedback(
                loc.text(
                    es: "Este PDF no contiene texto seleccionable (podés copiarlo como imagen).",
                    en: "This PDF has no selectable text (you can copy it as an image)."
                ),
                isError: true
            )
            return
        }
        writeTextToPasteboard(fullText)
        showFeedback(
            loc.text(
                es: "Todo el texto del PDF copiado (\(pageCount) págs.)",
                en: "All PDF text copied (\(pageCount) pages)"
            )
        )
    }

    func copyCurrentPageAsImage() {
        let loc = LocalizationManager.shared
        guard let page = pdfView?.currentPage ?? document?.page(at: currentPageIndex),
              let rendered = renderPageToImage(page, scale: 2.0) else { return }
        writeImageToPasteboard(rendered)
        showFeedback(
            loc.text(
                es: "Página \(currentPageIndex + 1) copiada como PNG (HD)",
                en: "Page \(currentPageIndex + 1) copied as PNG (HD)"
            )
        )
    }

    // MARK: - Anotaciones (Resaltar, Subrayar, Tachar, Nota Libre, Recuadro, Censura, Sello, Pegar)

    func applyMarkupToSelection(_ subtype: PDFAnnotationSubtype) {
        let loc = LocalizationManager.shared
        guard let selection = pdfView?.currentSelection,
              let text = selection.string?.trimmingCharacters(in: .whitespacesAndNewlines),
              !text.isEmpty else {
            showFeedback(
                loc.text(
                    es: "Seleccioná texto primero en el PDF para aplicar esta anotación.",
                    en: "Select text in the PDF first to apply this annotation."
                ),
                isError: true
            )
            return
        }

        let lineSelections = selection.selectionsByLine()
        let targets = lineSelections.isEmpty ? [selection] : lineSelections
        var created: [(page: PDFPage, annotation: PDFAnnotation)] = []

        let markupColor: NSColor
        let labelES: String
        let labelEN: String
        switch subtype {
        case .highlight:
            markupColor = highlightNSColor
            labelES = "resaltado"
            labelEN = "highlight"
        case .underline:
            markupColor = annotationNSColor
            labelES = "subrayado"
            labelEN = "underline"
        case .strikeOut:
            markupColor = annotationNSColor
            labelES = "tachado"
            labelEN = "strikethrough"
        default:
            markupColor = highlightNSColor
            labelES = "anotación"
            labelEN = "annotation"
        }

        for lineSel in targets {
            for page in lineSel.pages {
                let rect = lineSel.bounds(for: page)
                guard rect.width >= 1, rect.height >= 1 else { continue }
                let ann = PDFAnnotation(bounds: rect, forType: subtype, withProperties: nil)
                ann.color = markupColor
                page.addAnnotation(ann)
                created.append((page: page, annotation: ann))
            }
        }

        guard !created.isEmpty else { return }
        pdfView?.clearSelection()
        recordEdit(.addAnnotations(items: created, labelES: labelES, labelEN: labelEN))
        refreshCanvas()
        showFeedback(
            loc.text(
                es: "Anotación de \(labelES) aplicada (⌘S para guardar)",
                en: "Applied \(labelEN) annotation (⌘S to save)"
            )
        )
    }

    func addFreeTextNote(text rawText: String, withCardBackground: Bool) {
        let loc = LocalizationManager.shared
        let cleaned = rawText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleaned.isEmpty,
              let page = pdfView?.currentPage ?? document?.page(at: currentPageIndex) else {
            return
        }

        let annotation = buildFreeTextAnnotation(
            text: cleaned,
            on: page,
            withCardBackground: withCardBackground
        )
        page.addAnnotation(annotation)
        recordEdit(.addAnnotations(items: [(page: page, annotation: annotation)], labelES: "nota de texto", labelEN: "text note"))
        refreshCanvas()
        showFeedback(
            loc.text(
                es: "Nota agregada en pág. \(currentPageIndex + 1) (⌘S para guardar)",
                en: "Note added on page \(currentPageIndex + 1) (⌘S to save)"
            )
        )
    }

    func addStamp(_ preset: PDFStampPreset, useSelectedColor: Bool = false) {
        let loc = LocalizationManager.shared
        guard let page = pdfView?.currentPage ?? document?.page(at: currentPageIndex) else { return }

        let pageBounds = page.bounds(for: .cropBox)
        let text = preset.localizedStampText
        let stampFontSize = max(14, CGFloat(annotationFontSize) * 1.45)
        let font = annotationFontFamily.nsFont(size: stampFontSize, weight: .bold)
        let stampColor = useSelectedColor
            ? annotationNSColor
            : (OfficeColorCodec.nsColor(fromHex: preset.defaultHex) ?? .systemRed)

        let measured = (text as NSString).size(withAttributes: [.font: font, .kern: 1.4])
        let stampW = min(pageBounds.width - 48, max(124, measured.width + 38))
        let stampH = max(36, measured.height + 20)
        let offset = CGFloat(annotationPlacementCounter % 6) * 18.0
        annotationPlacementCounter += 1

        let rect = CGRect(
            x: max(pageBounds.minX + 24, pageBounds.maxX - stampW - 36 - offset),
            y: max(pageBounds.minY + 24, pageBounds.maxY - stampH - 42 - offset),
            width: stampW,
            height: stampH
        )

        let stamp = PDFStampAnnotation(bounds: rect, text: text, font: font, color: stampColor)
        page.addAnnotation(stamp)
        recordEdit(.addAnnotations(items: [(page: page, annotation: stamp)], labelES: "sello «\(text)»", labelEN: "“\(text)” stamp"))
        refreshCanvas()
        showFeedback(
            loc.text(
                es: "Sello «\(text)» agregado en pág. \(currentPageIndex + 1)",
                en: "“\(text)” stamp added on page \(currentPageIndex + 1)"
            )
        )
    }

    private func createDrawnBoxAnnotation(mode: PDFPreviewToolMode, on page: PDFPage, bounds: CGRect) {
        let loc = LocalizationManager.shared
        let ann = PDFAnnotation(bounds: bounds, forType: .square, withProperties: nil)
        let border = PDFBorder()

        if mode == .drawRedact {
            ann.color = NSColor.black
            ann.interiorColor = NSColor.black
            border.lineWidth = 1.0
            ann.border = border
            page.addAnnotation(ann)
            recordEdit(.addAnnotations(items: [(page: page, annotation: ann)], labelES: "recuadro de censura", labelEN: "redaction box"))
            showFeedback(loc.text(es: "Censura aplicada en pág. \(currentPageIndex + 1)", en: "Redaction applied on page \(currentPageIndex + 1)"))
        } else {
            ann.color = annotationNSColor
            ann.interiorColor = annotationNSColor.withAlphaComponent(0.08)
            border.lineWidth = 2.0
            ann.border = border
            page.addAnnotation(ann)
            recordEdit(.addAnnotations(items: [(page: page, annotation: ann)], labelES: "recuadro", labelEN: "rectangle box"))
            showFeedback(loc.text(es: "Recuadro agregado en pág. \(currentPageIndex + 1)", en: "Rectangle added on page \(currentPageIndex + 1)"))
        }

        setToolMode(.selectText)
        refreshCanvas()
    }

    func pasteFromClipboardIntoCurrentPage() {
        let loc = LocalizationManager.shared
        guard let page = pdfView?.currentPage ?? document?.page(at: currentPageIndex) else { return }
        let pb = NSPasteboard.general
        let pageBounds = page.bounds(for: .cropBox)

        // 1. Imagen en el portapapeles -> anotación de imagen nítida
        if let image = NSImage(pasteboard: pb), image.size.width > 1, image.size.height > 1 {
            let maxW = pageBounds.width * 0.48
            let maxH = pageBounds.height * 0.42
            let ratio = min(maxW / image.size.width, maxH / image.size.height, 1.0)
            let drawW = max(48, image.size.width * ratio)
            let drawH = max(48, image.size.height * ratio)
            let offset = CGFloat(annotationPlacementCounter % 6) * 16.0
            annotationPlacementCounter += 1

            let rect = CGRect(
                x: pageBounds.midX - drawW * 0.5 + offset,
                y: pageBounds.midY - drawH * 0.5 - offset,
                width: drawW,
                height: drawH
            )
            let annotation = PDFPastedImageAnnotation(bounds: rect, image: image)
            page.addAnnotation(annotation)
            recordEdit(.addAnnotations(items: [(page: page, annotation: annotation)], labelES: "imagen pegada", labelEN: "pasted image"))
            refreshCanvas()
            showFeedback(
                loc.text(
                    es: "Imagen pegada en pág. \(currentPageIndex + 1) (⌘S para guardar)",
                    en: "Image pasted on page \(currentPageIndex + 1) (⌘S to save)"
                )
            )
            return
        }

        // 2. Texto completo en el portapapeles (sin truncado de 420 caracteres, usando Fuente/Tamaño/Color seleccionados)
        if let rawText = pb.string(forType: .string)?.trimmingCharacters(in: .whitespacesAndNewlines),
           !rawText.isEmpty {
            let annotation = buildFreeTextAnnotation(
                text: rawText,
                on: page,
                withCardBackground: noteHasCardBackground
            )
            page.addAnnotation(annotation)
            recordEdit(.addAnnotations(items: [(page: page, annotation: annotation)], labelES: "texto pegado", labelEN: "pasted text"))
            refreshCanvas()
            showFeedback(
                loc.text(
                    es: "Texto pegado (\(rawText.count) car.) en pág. \(currentPageIndex + 1) (⌘S para guardar)",
                    en: "Text pasted (\(rawText.count) chars) on page \(currentPageIndex + 1) (⌘S to save)"
                )
            )
            return
        }

        showFeedback(
            loc.text(
                es: "El portapapeles no tiene texto ni imagen para pegar.",
                en: "Clipboard has no text or image to paste."
            ),
            isError: true
        )
    }

    private func buildFreeTextAnnotation(text: String, on page: PDFPage, withCardBackground: Bool) -> PDFAnnotation {
        let pageBounds = page.bounds(for: .cropBox)
        let font = annotationFontFamily.nsFont(size: CGFloat(annotationFontSize), weight: .regular)
        let maxBoxWidth = max(180, min(pageBounds.width - 56, 380))
        let maxBoxHeight = max(60, pageBounds.height - 64)

        let measuredRect = (text as NSString).boundingRect(
            with: NSSize(width: maxBoxWidth - 18, height: maxBoxHeight - 16),
            options: [.usesLineFragmentOrigin, .usesFontLeading],
            attributes: [.font: font]
        )

        let boxWidth = min(maxBoxWidth, max(160, ceil(measuredRect.width) + 24))
        let boxHeight = min(maxBoxHeight, max(34, ceil(measuredRect.height) + 20))
        let offset = CGFloat(annotationPlacementCounter % 6) * 18.0
        annotationPlacementCounter += 1

        let originX = min(max(pageBounds.minX + 28, pageBounds.minX + 36 + offset), max(pageBounds.minX + 20, pageBounds.maxX - boxWidth - 20))
        let originY = max(pageBounds.minY + 24, pageBounds.maxY - boxHeight - 44 - offset)
        let rect = CGRect(x: originX, y: originY, width: boxWidth, height: boxHeight)

        let annotation = PDFAnnotation(bounds: rect, forType: .freeText, withProperties: nil)
        annotation.contents = text
        annotation.font = font
        annotation.fontColor = annotationNSColor
        if withCardBackground {
            annotation.color = NSColor(calibratedRed: 1.0, green: 0.97, blue: 0.78, alpha: 0.95)
            let border = PDFBorder()
            border.lineWidth = 1.0
            annotation.border = border
        } else {
            annotation.color = NSColor.clear
            let border = PDFBorder()
            border.lineWidth = 0.0
            annotation.border = border
        }
        return annotation
    }

    // MARK: - Gestión de Páginas (Insertar en Blanco, Duplicar, Eliminar, Extraer a PDF)

    func insertBlankPageAfterCurrent() {
        let loc = LocalizationManager.shared
        guard let document else { return }

        let referenceSize = (pdfView?.currentPage ?? document.page(at: currentPageIndex))?
            .bounds(for: .mediaBox).size ?? CGSize(width: 612, height: 792)
        guard let blankPage = createBlankPDFPage(size: referenceSize) else { return }

        let insertIndex = min(document.pageCount, currentPageIndex + 1)
        document.insert(blankPage, at: insertIndex)
        recordEdit(.insertPage(page: blankPage, index: insertIndex, labelES: "página en blanco", labelEN: "blank page"))
        refreshStructureAndGo(toPageIndex: insertIndex)
        showFeedback(
            loc.text(
                es: "Página en blanco insertada (pág. \(insertIndex + 1))",
                en: "Blank page inserted (page \(insertIndex + 1))"
            )
        )
    }

    func duplicateCurrentPage() {
        let loc = LocalizationManager.shared
        guard let document,
              currentPageIndex >= 0,
              currentPageIndex < document.pageCount,
              let singleDoc = buildSinglePageExportDocument(at: currentPageIndex),
              let duplicatedPage = singleDoc.page(at: 0) else {
            return
        }

        let sourcePageNumber = currentPageIndex + 1
        let insertIndex = min(document.pageCount, currentPageIndex + 1)
        document.insert(duplicatedPage, at: insertIndex)
        recordEdit(.insertPage(page: duplicatedPage, index: insertIndex, labelES: "página duplicada", labelEN: "duplicated page"))
        refreshStructureAndGo(toPageIndex: insertIndex)
        showFeedback(
            loc.text(
                es: "Página \(sourcePageNumber) duplicada en pág. \(insertIndex + 1)",
                en: "Page \(sourcePageNumber) duplicated as page \(insertIndex + 1)"
            )
        )
    }

    func deleteCurrentPage() {
        let loc = LocalizationManager.shared
        guard let document else { return }
        guard document.pageCount > 1 else {
            showFeedback(
                loc.text(
                    es: "No se puede eliminar la única página del documento.",
                    en: "Cannot delete the only page in the document."
                ),
                isError: true
            )
            return
        }

        let targetIndex = max(0, min(document.pageCount - 1, currentPageIndex))
        guard let pageToRemove = document.page(at: targetIndex) else { return }
        document.removePage(at: targetIndex)
        recordEdit(.deletePage(page: pageToRemove, index: targetIndex))

        let nextIndex = max(0, min(document.pageCount - 1, targetIndex))
        refreshStructureAndGo(toPageIndex: nextIndex)
        showFeedback(
            loc.text(
                es: "Página \(targetIndex + 1) eliminada (⌘Z para deshacer)",
                en: "Page \(targetIndex + 1) deleted (⌘Z to undo)"
            )
        )
    }

    func extractCurrentPageToPDF() {
        let loc = LocalizationManager.shared
        guard let singleDoc = buildSinglePageExportDocument(at: currentPageIndex),
              let pdfData = singleDoc.dataRepresentation() else {
            showFeedback(
                loc.text(es: "No se pudo preparar la página para extraer.", en: "Could not prepare page for extraction."),
                isError: true
            )
            return
        }

        let baseName = fileURL?.deletingPathExtension().lastPathComponent ?? "Document"
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.pdf]
        panel.nameFieldStringValue = "\(baseName)_p\(currentPageIndex + 1).pdf"
        panel.title = loc.text(es: "Extraer página actual a PDF", en: "Extract Current Page to PDF")
        panel.directoryURL = fileURL?.deletingLastPathComponent()

        guard panel.runModal() == .OK, let destinationURL = panel.url else { return }

        do {
            try pdfData.write(to: destinationURL, options: .atomic)
            showFeedback(
                loc.text(
                    es: "Página \(currentPageIndex + 1) extraída en \(destinationURL.lastPathComponent)",
                    en: "Page \(currentPageIndex + 1) extracted to \(destinationURL.lastPathComponent)"
                )
            )
        } catch {
            showFeedback(
                loc.text(
                    es: "No se pudo guardar la página extraída: \(error.localizedDescription)",
                    en: "Could not save extracted page: \(error.localizedDescription)"
                ),
                isError: true
            )
        }
    }

    private func createBlankPDFPage(size: CGSize) -> PDFPage? {
        var mediaBox = CGRect(origin: .zero, size: CGSize(width: max(200, size.width), height: max(200, size.height)))
        let pdfData = NSMutableData()
        guard let consumer = CGDataConsumer(data: pdfData as CFMutableData),
              let ctx = CGContext(consumer: consumer, mediaBox: &mediaBox, nil) else {
            return nil
        }
        ctx.beginPDFPage(nil)
        ctx.setFillColor(NSColor.white.cgColor)
        ctx.fill(mediaBox)
        ctx.endPDFPage()
        ctx.closePDF()

        return PDFDocument(data: pdfData as Data)?.page(at: 0)
    }

    // MARK: - Deshacer / Rehacer Unificado (Anotaciones, Rotaciones y Gestión de Páginas)

    private func recordEdit(_ action: PDFUndoAction) {
        if let marker = savedUndoMarker, undoStack.count < marker {
            savedUndoMarker = nil
        }
        undoStack.append(action)
        redoStack.removeAll()
        updateDirtyFlag()
    }

    private func updateDirtyFlag() {
        if let marker = savedUndoMarker {
            hasUnsavedEdits = (undoStack.count != marker)
        } else {
            hasUnsavedEdits = true
        }
    }

    func undo() {
        let loc = LocalizationManager.shared
        guard let action = undoStack.popLast() else { return }

        switch action {
        case let .addAnnotations(items, _, _):
            for entry in items.reversed() {
                entry.page.removeAnnotation(entry.annotation)
            }
            refreshCanvas()

        case let .rotatePage(page, oldRotation, _):
            page.rotation = oldRotation
            pdfView?.layoutDocumentView()
            syncStateFromPDFView()

        case let .insertPage(_, index, _, _):
            if let document, index >= 0, index < document.pageCount {
                document.removePage(at: index)
                refreshStructureAndGo(toPageIndex: max(0, min(document.pageCount - 1, index - 1)))
            }

        case let .deletePage(page, index):
            if let document {
                let targetIdx = max(0, min(document.pageCount, index))
                document.insert(page, at: targetIdx)
                refreshStructureAndGo(toPageIndex: targetIdx)
            }
        }

        redoStack.append(action)
        updateDirtyFlag()
        showFeedback(loc.text(es: "Deshecho: \(action.localizedLabel)", en: "Undid: \(action.localizedLabel)"))
    }

    func redo() {
        let loc = LocalizationManager.shared
        guard let action = redoStack.popLast() else { return }

        switch action {
        case let .addAnnotations(items, _, _):
            for entry in items {
                entry.page.addAnnotation(entry.annotation)
            }
            refreshCanvas()

        case let .rotatePage(page, _, newRotation):
            page.rotation = newRotation
            pdfView?.layoutDocumentView()
            syncStateFromPDFView()

        case let .insertPage(page, index, _, _):
            if let document {
                let targetIdx = max(0, min(document.pageCount, index))
                document.insert(page, at: targetIdx)
                refreshStructureAndGo(toPageIndex: targetIdx)
            }

        case let .deletePage(_, index):
            if let document, index >= 0, index < document.pageCount {
                document.removePage(at: index)
                refreshStructureAndGo(toPageIndex: max(0, min(document.pageCount - 1, index)))
            }
        }

        undoStack.append(action)
        updateDirtyFlag()
        showFeedback(loc.text(es: "Rehecho: \(action.localizedLabel)", en: "Redid: \(action.localizedLabel)"))
    }

    // MARK: - Guardado Seguro sin Mutar el Documento Vivo (Guardar ⌘S y Guardar como… ⇧⌘S)

    func saveDocumentChanges() {
        let loc = LocalizationManager.shared
        guard let document, let fileURL else { return }

        guard let exportData = buildExportPDFData(from: document) else {
            showFeedback(
                loc.text(es: "No se pudo serializar el PDF para guardar.", en: "Could not serialize PDF for saving."),
                isError: true
            )
            return
        }

        do {
            try exportData.write(to: fileURL, options: .atomic)
            fileSizeBytes = readFileSize(at: fileURL)
            savedUndoMarker = undoStack.count
            updateDirtyFlag()
            showFeedback(loc.text(es: "PDF guardado correctamente", en: "PDF saved successfully"))
        } catch {
            // El documento vivo y la pila de Deshacer permanecen 100% intactos si falla la escritura
            showFeedback(
                loc.text(
                    es: "No se pudo guardar el PDF (puede ser de solo lectura). Probá «Guardar como…».",
                    en: "Could not save PDF (file may be read-only). Try “Save As…”."
                ),
                isError: true
            )
        }
    }

    func saveDocumentAs() {
        let loc = LocalizationManager.shared
        guard let document else { return }

        let baseName = fileURL?.deletingPathExtension().lastPathComponent ?? "Document"
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.pdf]
        panel.nameFieldStringValue = "\(baseName)_copy.pdf"
        panel.title = loc.text(es: "Guardar PDF como…", en: "Save PDF As…")
        panel.directoryURL = fileURL?.deletingLastPathComponent()

        guard panel.runModal() == .OK, let destinationURL = panel.url else { return }

        guard let exportData = buildExportPDFData(from: document) else {
            showFeedback(
                loc.text(es: "No se pudo serializar el PDF.", en: "Could not serialize PDF."),
                isError: true
            )
            return
        }

        do {
            try exportData.write(to: destinationURL, options: .atomic)
            if destinationURL == fileURL {
                fileSizeBytes = readFileSize(at: destinationURL)
                savedUndoMarker = undoStack.count
                updateDirtyFlag()
            }
            showFeedback(
                loc.text(
                    es: "Copia guardada en \(destinationURL.lastPathComponent)",
                    en: "Saved copy to \(destinationURL.lastPathComponent)"
                )
            )
        } catch {
            showFeedback(
                loc.text(
                    es: "No se pudo guardar la copia: \(error.localizedDescription)",
                    en: "Could not save copy: \(error.localizedDescription)"
                ),
                isError: true
            )
        }
    }

    /// Genera los bytes finales del PDF consolidando las anotaciones de imagen y sellos personalizados
    /// en una **copia temporal aislada**, sin mutar jamás `document` ni alterar el historial de Deshacer/Rehacer.
    private func buildExportPDFData(from liveDoc: PDFDocument) -> Data? {
        guard let rawData = liveDoc.dataRepresentation(),
              let exportDoc = PDFDocument(data: rawData) else {
            return nil
        }
        exportDoc.documentAttributes = liveDoc.documentAttributes

        let totalPages = min(liveDoc.pageCount, exportDoc.pageCount)
        for pageIndex in 0..<totalPages {
            guard let livePage = liveDoc.page(at: pageIndex),
                  let exportPage = exportDoc.page(at: pageIndex) else {
                continue
            }

            let customImages = livePage.annotations.compactMap { $0 as? PDFPastedImageAnnotation }
            let customStamps = livePage.annotations.compactMap { $0 as? PDFStampAnnotation }
            guard !customImages.isEmpty || !customStamps.isEmpty else { continue }

            guard let bakedPage = bakeCustomAnnotations(
                livePage: livePage,
                exportPage: exportPage,
                customImages: customImages,
                customStamps: customStamps
            ) else {
                continue
            }

            exportDoc.insert(bakedPage, at: pageIndex)
            exportDoc.removePage(at: pageIndex + 1)
        }

        return exportDoc.dataRepresentation()
    }

    private func buildSinglePageExportDocument(at pageIndex: Int) -> PDFDocument? {
        guard let document,
              pageIndex >= 0,
              pageIndex < document.pageCount,
              let fullExportData = buildExportPDFData(from: document),
              let exportDoc = PDFDocument(data: fullExportData),
              let targetPage = exportDoc.page(at: pageIndex) else {
            return nil
        }
        let singleDoc = PDFDocument()
        singleDoc.insert(targetPage, at: 0)
        return singleDoc
    }

    private func bakeCustomAnnotations(
        livePage: PDFPage,
        exportPage: PDFPage,
        customImages: [PDFPastedImageAnnotation],
        customStamps: [PDFStampAnnotation]
    ) -> PDFPage? {
        var mediaBox = livePage.bounds(for: .mediaBox)
        let cropBox = livePage.bounds(for: .cropBox)
        guard mediaBox.width > 0, mediaBox.height > 0 else { return nil }

        let pdfData = NSMutableData()
        guard let consumer = CGDataConsumer(data: pdfData as CFMutableData),
              let pdfContext = CGContext(consumer: consumer, mediaBox: &mediaBox, nil) else {
            return nil
        }

        var pageInfo: [CFString: Any] = [
            kCGPDFContextMediaBox: Data(bytes: &mediaBox, count: MemoryLayout<CGRect>.size)
        ]
        if cropBox != mediaBox {
            var cropBoxCopy = cropBox
            pageInfo[kCGPDFContextCropBox] = Data(bytes: &cropBoxCopy, count: MemoryLayout<CGRect>.size)
        }

        pdfContext.beginPDFPage(pageInfo as CFDictionary)
        if let cgPage = livePage.pageRef {
            pdfContext.drawPDFPage(cgPage)
        } else {
            pdfContext.setFillColor(NSColor.white.cgColor)
            pdfContext.fill(mediaBox)
        }
        for imgAnn in customImages {
            imgAnn.drawArtwork(in: pdfContext)
        }
        for stampAnn in customStamps {
            stampAnn.drawArtwork(in: pdfContext)
        }
        pdfContext.endPDFPage()
        pdfContext.closePDF()

        guard let bakedDoc = PDFDocument(data: pdfData as Data),
              let bakedPage = bakedDoc.page(at: 0) else {
            return nil
        }

        bakedPage.rotation = livePage.rotation
        for ann in exportPage.annotations {
            if ann.userName == PDFPastedImageAnnotation.customUserName ||
               ann.userName == PDFStampAnnotation.customUserName {
                continue
            }
            bakedPage.addAnnotation(ann)
        }
        return bakedPage
    }

    // MARK: - Exportación (TXT, PNG) e Impresión (⌘P)

    func exportAllTextToFile() {
        let loc = LocalizationManager.shared
        guard let fullText = document?.string?.trimmingCharacters(in: .whitespacesAndNewlines),
              !fullText.isEmpty else {
            showFeedback(
                loc.text(es: "Este PDF no contiene texto extraíble.", en: "This PDF has no extractable text."),
                isError: true
            )
            return
        }

        let baseName = fileURL?.deletingPathExtension().lastPathComponent ?? "Document"
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.plainText]
        panel.nameFieldStringValue = "\(baseName).txt"
        panel.title = loc.text(es: "Exportar texto del PDF (.txt)", en: "Export PDF Text (.txt)")
        panel.directoryURL = fileURL?.deletingLastPathComponent()

        guard panel.runModal() == .OK, let destinationURL = panel.url else { return }

        do {
            try fullText.write(to: destinationURL, atomically: true, encoding: .utf8)
            showFeedback(
                loc.text(
                    es: "Texto exportado en \(destinationURL.lastPathComponent)",
                    en: "Text exported to \(destinationURL.lastPathComponent)"
                )
            )
        } catch {
            showFeedback(
                loc.text(
                    es: "No se pudo exportar el texto: \(error.localizedDescription)",
                    en: "Could not export text: \(error.localizedDescription)"
                ),
                isError: true
            )
        }
    }

    func exportCurrentPageAsPNG() {
        let loc = LocalizationManager.shared
        guard let page = pdfView?.currentPage ?? document?.page(at: currentPageIndex),
              let image = renderPageToImage(page, scale: 2.5),
              let tiff = image.tiffRepresentation,
              let rep = NSBitmapImageRep(data: tiff),
              let pngData = rep.representation(using: .png, properties: [:]) else {
            showFeedback(
                loc.text(es: "No se pudo renderizar la página a PNG.", en: "Could not render page to PNG."),
                isError: true
            )
            return
        }

        let baseName = fileURL?.deletingPathExtension().lastPathComponent ?? "Document"
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.png]
        panel.nameFieldStringValue = "\(baseName)_p\(currentPageIndex + 1).png"
        panel.title = loc.text(es: "Exportar página actual como PNG", en: "Export Current Page as PNG")
        panel.directoryURL = fileURL?.deletingLastPathComponent()

        guard panel.runModal() == .OK, let destinationURL = panel.url else { return }

        do {
            try pngData.write(to: destinationURL, options: .atomic)
            showFeedback(
                loc.text(
                    es: "Página \(currentPageIndex + 1) exportada como \(destinationURL.lastPathComponent)",
                    en: "Page \(currentPageIndex + 1) exported as \(destinationURL.lastPathComponent)"
                )
            )
        } catch {
            showFeedback(
                loc.text(
                    es: "No se pudo exportar la imagen PNG: \(error.localizedDescription)",
                    en: "Could not export PNG image: \(error.localizedDescription)"
                ),
                isError: true
            )
        }
    }

    func printDocument() {
        guard let pdfView, document != nil else { return }
        let printInfo = NSPrintInfo.shared.copy() as? NSPrintInfo ?? NSPrintInfo.shared
        pdfView.print(with: printInfo, autoRotate: true)
    }

    // MARK: - Propiedades y Metadatos del Documento

    func documentMetadataRows() -> [(label: String, value: String)] {
        let loc = LocalizationManager.shared
        guard let doc = document else { return [] }
        let attrs = doc.documentAttributes ?? [:]

        var rows: [(String, String)] = []
        if let fileURL {
            rows.append((loc.text(es: "Archivo", en: "File"), fileURL.lastPathComponent))
        }
        rows.append((loc.text(es: "Tamaño", en: "File Size"), ByteCountFormatter.string(fromByteCount: fileSizeBytes, countStyle: .file)))
        rows.append((loc.text(es: "Páginas", en: "Pages"), "\(doc.pageCount)"))
        if currentPageSize.width > 0 && currentPageSize.height > 0 {
            let mmW = Int((currentPageSize.width * 25.4 / 72.0).rounded())
            let mmH = Int((currentPageSize.height * 25.4 / 72.0).rounded())
            rows.append((
                loc.text(es: "Dimensión pág. actual", en: "Current Page Size"),
                "\(Int(currentPageSize.width.rounded())) × \(Int(currentPageSize.height.rounded())) pt (\(mmW) × \(mmH) mm)"
            ))
        }
        rows.append((loc.text(es: "Versión PDF", en: "PDF Version"), "\(doc.majorVersion).\(doc.minorVersion)"))
        rows.append((
            loc.text(es: "Seguridad", en: "Security"),
            doc.isEncrypted
                ? loc.text(es: "Encriptado", en: "Encrypted")
                : loc.text(es: "Sin encriptación", en: "Unencrypted")
        ))
        rows.append((loc.text(es: "Anotaciones", en: "Annotations"), "\(totalAnnotationsCount)"))

        if let title = attrs[PDFDocumentAttribute.titleAttribute] as? String, !title.isEmpty {
            rows.append((loc.text(es: "Título", en: "Title"), title))
        }
        if let author = attrs[PDFDocumentAttribute.authorAttribute] as? String, !author.isEmpty {
            rows.append((loc.text(es: "Autor", en: "Author"), author))
        }
        if let subject = attrs[PDFDocumentAttribute.subjectAttribute] as? String, !subject.isEmpty {
            rows.append((loc.text(es: "Asunto", en: "Subject"), subject))
        }
        if let creator = attrs[PDFDocumentAttribute.creatorAttribute] as? String, !creator.isEmpty {
            rows.append((loc.text(es: "Creador", en: "Creator"), creator))
        }
        if let producer = attrs[PDFDocumentAttribute.producerAttribute] as? String, !producer.isEmpty {
            rows.append((loc.text(es: "Productor", en: "Producer"), producer))
        }

        let df = DateFormatter()
        df.dateStyle = .medium
        df.timeStyle = .short
        if let created = attrs[PDFDocumentAttribute.creationDateAttribute] as? Date {
            rows.append((loc.text(es: "Creado", en: "Created"), df.string(from: created)))
        }
        if let modified = attrs[PDFDocumentAttribute.modificationDateAttribute] as? Date {
            rows.append((loc.text(es: "Modificado", en: "Modified"), df.string(from: modified)))
        }

        let wordsCount = (doc.string ?? "").split(whereSeparator: { $0.isWhitespace || $0.isNewline }).count
        rows.append((loc.text(es: "Palabras detectadas", en: "Detected Words"), "\(wordsCount)"))
        return rows
    }

    // MARK: - Búsqueda de Texto en Vivo (⌘F)

    func performSearch() {
        let trimmed = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let document else {
            searchMatches = []
            activeMatchIndex = 0
            pdfView?.highlightedSelections = nil
            return
        }

        let results = document.findString(trimmed, withOptions: [.caseInsensitive, .diacriticInsensitive])
        searchMatches = results
        activeMatchIndex = 0
        for sel in results {
            sel.color = NSColor.systemYellow.withAlphaComponent(0.45)
        }
        pdfView?.highlightedSelections = results
        if let first = results.first {
            pdfView?.setCurrentSelection(first, animate: true)
            pdfView?.go(to: first)
            syncStateFromPDFView()
        }
    }

    func selectNextSearchMatch(offset: Int) {
        guard !searchMatches.isEmpty else { return }
        let count = searchMatches.count
        activeMatchIndex = ((activeMatchIndex + offset) % count + count) % count
        let match = searchMatches[activeMatchIndex]
        pdfView?.setCurrentSelection(match, animate: true)
        pdfView?.go(to: match)
        syncStateFromPDFView()
    }

    func clearSearch() {
        searchQuery = ""
        searchMatches = []
        activeMatchIndex = 0
        pdfView?.highlightedSelections = nil
        isSearchVisible = false
    }

    var searchMatchStatus: String? {
        guard !searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        if searchMatches.isEmpty {
            return LocalizationManager.shared.text(es: "0 resultados", en: "0 matches")
        }
        return "\(activeMatchIndex + 1)/\(searchMatches.count)"
    }

    var footerStatsText: String {
        let loc = LocalizationManager.shared
        let total = max(pageCount, 1)
        let current = min(currentPageIndex + 1, total)
        var parts: [String] = [
            loc.text(es: "Pág. \(current)/\(total)", en: "Page \(current)/\(total)")
        ]
        if currentPageSize.width > 0 && currentPageSize.height > 0 {
            parts.append("\(Int(currentPageSize.width.rounded()))×\(Int(currentPageSize.height.rounded())) pt")
        }
        if fileSizeBytes > 0 {
            parts.append(ByteCountFormatter.string(fromByteCount: fileSizeBytes, countStyle: .file))
        }
        if readingMode != .normal {
            parts.append(readingMode.localizedTitle)
        }
        if hasUnsavedEdits {
            parts.append(loc.text(es: "Sin guardar", en: "Unsaved"))
        }
        return parts.joined(separator: " · ")
    }

    // MARK: - Helpers Privados

    private func renderPageToImage(_ page: PDFPage, scale: CGFloat) -> NSImage? {
        let pageBounds = page.bounds(for: .cropBox)
        let isSideways = (page.rotation == 90 || page.rotation == 270)
        let width = isSideways ? pageBounds.height : pageBounds.width
        let height = isSideways ? pageBounds.width : pageBounds.height
        guard width > 0, height > 0 else { return nil }
        let targetSize = NSSize(width: max(1, width * scale), height: max(1, height * scale))
        return page.thumbnail(of: targetSize, for: .cropBox)
    }

    private func readFileSize(at url: URL) -> Int64 {
        let attrs = try? FileManager.default.attributesOfItem(atPath: url.path)
        return (attrs?[.size] as? NSNumber)?.int64Value ?? 0
    }

    private func refreshCanvas() {
        pdfView?.setNeedsDisplay(pdfView?.bounds ?? .zero)
    }

    private func refreshStructureAndGo(toPageIndex targetIndex: Int) {
        guard let document else { return }
        pageCount = document.pageCount
        pdfView?.layoutDocumentView()
        thumbnailView?.pdfView = nil
        thumbnailView?.pdfView = pdfView
        if targetIndex >= 0, targetIndex < document.pageCount, let page = document.page(at: targetIndex) {
            pdfView?.go(to: page)
        }
        rebuildOutlineEntries()
        syncStateFromPDFView()
    }

    private func writeTextToPasteboard(_ text: String) {
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(text, forType: .string)
    }

    private func writeImageToPasteboard(_ image: NSImage) {
        let pb = NSPasteboard.general
        pb.clearContents()
        if let tiff = image.tiffRepresentation,
           let rep = NSBitmapImageRep(data: tiff),
           let png = rep.representation(using: .png, properties: [:]) {
            pb.setData(png, forType: .png)
            pb.setData(tiff, forType: .tiff)
        } else {
            pb.writeObjects([image])
        }
    }

    private func showFeedback(_ text: String, isError: Bool = false) {
        feedbackClearTask?.cancel()
        feedbackBanner = (text: text, isError: isError)
        feedbackClearTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(2.8))
            guard !Task.isCancelled else { return }
            self?.feedbackBanner = nil
        }
    }

    private func syncStateFromPDFView() {
        guard let pdfView, let doc = document else { return }
        pageCount = doc.pageCount
        if let page = pdfView.currentPage {
            currentPageIndex = doc.index(for: page)
            let box = page.bounds(for: .cropBox)
            let sideways = (page.rotation == 90 || page.rotation == 270)
            currentPageSize = sideways ? CGSize(width: box.height, height: box.width) : box.size
        }
        zoomPercent = max(10, Int((pdfView.scaleFactor * 100.0).rounded()))
        let selected = pdfView.currentSelection?.string?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        hasTextSelection = !selected.isEmpty
    }

    @objc private func handlePageChanged(_ notification: Notification) {
        syncStateFromPDFView()
    }

    @objc private func handleScaleChanged(_ notification: Notification) {
        syncStateFromPDFView()
    }

    @objc private func handleSelectionChanged(_ notification: Notification) {
        syncStateFromPDFView()
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
    }
}

// MARK: - Puente `NSViewRepresentable` (PDFView + Barra Lateral de Miniaturas)

private struct InteractivePDFCanvasRepresentable: NSViewRepresentable {
    let controller: PDFPreviewController
    let showThumbnails: Bool
    let toolMode: PDFPreviewToolMode
    let readingMode: PDFReadingMode

    func makeNSView(context: Context) -> NSSplitView {
        let split = NSSplitView()
        split.isVertical = true
        split.dividerStyle = .thin

        let thumbView = PDFThumbnailView()
        thumbView.thumbnailSize = NSSize(width: 92, height: 120)
        thumbView.backgroundColor = NSColor.windowBackgroundColor
        thumbView.translatesAutoresizingMaskIntoConstraints = true
        thumbView.frame = NSRect(x: 0, y: 0, width: 124, height: 500)

        let pdfView = InteractiveExplorerPDFView(frame: NSRect(x: 0, y: 0, width: 760, height: 500))
        pdfView.autoScales = true
        pdfView.displayMode = .singlePageContinuous
        pdfView.displaysPageBreaks = true
        pdfView.delegate = context.coordinator

        split.addArrangedSubview(thumbView)
        split.addArrangedSubview(pdfView)
        split.setHoldingPriority(.defaultHigh, forSubviewAt: 0)
        thumbView.isHidden = !showThumbnails

        controller.attach(pdfView: pdfView, thumbnailView: thumbView)
        return split
    }

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    final class Coordinator: NSObject, PDFViewDelegate {
        func pdfViewWillClick(onLink sender: PDFView, with url: URL) {
            if url.scheme?.lowercased() == "mailto" {
                let handled = MainActor.assumeIsolated {
                    MailtoLinkHandlerService.shared.handleIncomingMailtoURL(url)
                }
                if handled {
                    return
                }
            }
            NSWorkspace.shared.open(url)
        }
    }

    func updateNSView(_ nsView: NSSplitView, context: Context) {
        guard nsView.arrangedSubviews.count == 2,
              let thumbView = nsView.arrangedSubviews[0] as? PDFThumbnailView,
              let pdfView = nsView.arrangedSubviews[1] as? InteractiveExplorerPDFView else {
            return
        }
        if thumbView.isHidden == showThumbnails {
            thumbView.isHidden = !showThumbnails
            if showThumbnails {
                nsView.setPosition(128, ofDividerAt: 0)
            }
        }
        if pdfView.toolMode != toolMode {
            pdfView.toolMode = toolMode
        }
        controller.applyReadingMode()
    }
}

// MARK: - Vista Principal del Visor PDF Interactivo para Quick Look

/// Visor y editor rápido nativo de PDF (`PDFKit`) con cinta unificada estilo Office:
/// - Guardado seguro (`⌘S`) y Guardar como… (`⇧⌘S`) sin mutar el documento vivo ni perder Deshacer/Rehacer.
/// - Más de 25 herramientas: navegación, índice/marcadores, búsqueda en vivo (`⌘F`), zoom `50%–250%` + ajustar página/ancho,
///   modos de lectura (Normal / Noche / Sepia), anotaciones (Resaltar, Subrayar, Tachar, Nota de texto con Fuente/Tamaño/Color,
///   Recuadro, Censura, Sellos, Pegado de texto completo e imágenes), gestión de páginas (Insertar en blanco, Duplicar,
///   Eliminar, Extraer a PDF), exportación a `.txt`/`.png`, propiedades del documento e impresión (`⌘P`).
public struct PDFPreviewView: View {
    public let fileURL: URL

    @Bindable private var loc = LocalizationManager.shared
    @ViewState private var controller = PDFPreviewController()
    @ViewState private var isGoToPagePopoverPresented: Bool = false
    @ViewState private var isNotePopoverPresented: Bool = false
    @ViewState private var isMetadataPopoverPresented: Bool = false

    private let accent = PreviewRibbonPalette.pdfAccent

    public init(fileURL: URL) {
        self.fileURL = fileURL
    }

    public var body: some View {
        VStack(spacing: 0) {
            pdfUnifiedRibbon

            if controller.isSearchVisible {
                pdfSearchBar
                Divider()
            }

            if let error = controller.loadError {
                VStack(spacing: 8) {
                    Image(systemName: "doc.text.fill")
                        .font(.system(size: 30))
                        .foregroundStyle(.secondary)
                    Text(error)
                        .font(.system(size: 13))
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Color(nsColor: .underPageBackgroundColor))
            } else {
                HStack(spacing: 0) {
                    if controller.showOutline {
                        outlineSidebar
                        Divider()
                    }

                    InteractivePDFCanvasRepresentable(
                        controller: controller,
                        showThumbnails: controller.showThumbnails,
                        toolMode: controller.toolMode,
                        readingMode: controller.readingMode
                    )
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }

            PreviewStatusFooterBar(
                statsText: controller.footerStatsText,
                statusMessage: controller.feedbackBanner?.text,
                isError: controller.feedbackBanner?.isError ?? false,
                badgeText: "PDF",
                badgeColor: accent,
                zoomPercent: controller.zoomPercent,
                onZoomOut: { controller.zoomOut() },
                onZoomIn: { controller.zoomIn() },
                onSelectZoom: { controller.setZoom(percent: $0) },
                onZoomFit: { controller.zoomFitPage() }
            )
        }
        .onAppear {
            controller.load(url: fileURL)
        }
        .onChange(of: fileURL) { _, newURL in
            controller.load(url: newURL)
        }
    }

    // MARK: - Cinta Unificada Estilo Office (Fila 1 + Fila 2 Colapsable)

    private var pdfUnifiedRibbon: some View {
        PreviewRibbonContainer(
            accentColor: accent,
            isSecondaryExpanded: $controller.isToolsRowExpanded,
            secondaryToggleTitle: loc.text(es: "Formato", en: "Format")
        ) {
            primaryRibbonRow
        } secondary: {
            secondaryRibbonRow
        }
    }

    @ViewBuilder
    private var primaryRibbonRow: some View {
        // 1. Guardar (⌘S) + Guardar como… (⇧⌘S) siempre visibles y unificados
        PreviewSaveActionGroup(
            isDirty: controller.hasUnsavedEdits,
            isSaveDisabled: controller.document == nil,
            isSaveAsDisabled: controller.document == nil,
            prominentOnlyWhenDirty: false,
            accentColor: accent,
            onSave: { controller.saveDocumentChanges() },
            onSaveAs: { controller.saveDocumentAs() }
        )

        PreviewRibbonDivider()

        // 2. Deshacer (⌘Z) / Rehacer (⇧⌘Z)
        HStack(spacing: PreviewRibbonPalette.groupSpacing) {
            PreviewRibbonIconButton(
                "arrow.uturn.backward",
                accentColor: accent,
                help: loc.text(es: "Deshacer (⌘Z)", en: "Undo (⌘Z)"),
                disabled: !controller.canUndo
            ) {
                controller.undo()
            }

            PreviewRibbonIconButton(
                "arrow.uturn.forward",
                accentColor: accent,
                help: loc.text(es: "Rehacer (⇧⌘Z)", en: "Redo (⇧⌘Z)"),
                disabled: !controller.canRedo
            ) {
                controller.redo()
            }
        }

        PreviewRibbonDivider()

        // 3. Menú unificado de Copiar (Selección, Página, Todo el PDF, Página PNG, Recorte HD)
        PreviewCopyActionMenu(disabled: controller.document == nil) {
            Button {
                controller.copySelectedOrPageText()
            } label: {
                Label(
                    controller.hasTextSelection
                        ? loc.text(es: "Copiar texto seleccionado (⌘C)", en: "Copy Selected Text (⌘C)")
                        : loc.text(es: "Copiar texto de esta página (⌘C)", en: "Copy Current Page Text (⌘C)"),
                    systemImage: "doc.on.doc"
                )
            }

            if controller.hasTextSelection {
                Button {
                    controller.copyCurrentPageText()
                } label: {
                    Label(
                        loc.text(es: "Copiar todo el texto de esta página", en: "Copy Current Page Text"),
                        systemImage: "doc.text"
                    )
                }
            }

            Button {
                controller.copyAllDocumentText()
            } label: {
                Label(
                    loc.text(es: "Copiar todo el texto del PDF", en: "Copy All PDF Text"),
                    systemImage: "doc.plaintext"
                )
            }

            Divider()

            Button {
                controller.copyCurrentPageAsImage()
            } label: {
                Label(
                    loc.text(es: "Copiar página actual como PNG (HD)", en: "Copy Current Page as PNG (HD)"),
                    systemImage: "photo.on.rectangle"
                )
            }

            Button {
                controller.setToolMode(.captureImage)
            } label: {
                Label(
                    loc.text(es: "Recortar área como imagen HD…", en: "Capture Area as HD Image…"),
                    systemImage: "crop"
                )
            }
        }

        PreviewRibbonDivider()

        // 4. Zoom unificado (50%–250% + Ajustar página) + Ajustar al ancho
        HStack(spacing: PreviewRibbonPalette.groupSpacing) {
            PreviewZoomControls(
                zoomPercent: controller.zoomPercent,
                presets: PDFPreviewController.zoomSteps,
                minZoom: PDFPreviewController.minZoomPercent,
                maxZoom: PDFPreviewController.maxZoomPercent,
                onZoomOut: { controller.zoomOut() },
                onZoomIn: { controller.zoomIn() },
                onSelectZoom: { controller.setZoom(percent: $0) },
                onFit: { controller.zoomFitPage() }
            )

            PreviewRibbonIconButton(
                "arrow.left.and.right.square",
                accentColor: accent,
                help: loc.text(es: "Ajustar al ancho de la ventana", en: "Fit to window width"),
                disabled: controller.document == nil
            ) {
                controller.zoomFitWidth()
            }
        }

        PreviewRibbonDivider()

        // 5. Buscar (⌘F), Paneles laterales, Navegación de Páginas, Rotación y Modo de Visualización
        HStack(spacing: PreviewRibbonPalette.groupSpacing) {
            PreviewRibbonIconButton(
                "magnifyingglass",
                active: controller.isSearchVisible,
                accentColor: accent,
                help: loc.text(es: "Buscar texto en el PDF (⌘F)", en: "Search text in PDF (⌘F)"),
                disabled: controller.document == nil
            ) {
                if controller.isSearchVisible {
                    controller.clearSearch()
                } else {
                    controller.isSearchVisible = true
                }
            }

            PreviewRibbonIconButton(
                "sidebar.left",
                active: controller.showThumbnails,
                accentColor: accent,
                help: loc.text(es: "Mostrar u ocultar miniaturas", en: "Toggle thumbnails sidebar"),
                disabled: controller.document == nil
            ) {
                controller.showThumbnails.toggle()
            }

            PreviewRibbonIconButton(
                "list.bullet.indent",
                active: controller.showOutline,
                accentColor: accent,
                badgeDot: controller.outlineEntries.isEmpty ? nil : accent.opacity(0.75),
                help: loc.text(es: "Mostrar u ocultar índice y marcadores", en: "Toggle outline & bookmarks"),
                disabled: controller.document == nil
            ) {
                controller.showOutline.toggle()
            }

            PreviewRibbonIconButton(
                "chevron.up",
                accentColor: accent,
                help: loc.text(es: "Página anterior", en: "Previous page"),
                disabled: controller.currentPageIndex <= 0
            ) {
                controller.goToPreviousPage()
            }

            Button {
                controller.goToPageInput = "\(min(controller.currentPageIndex + 1, max(controller.pageCount, 1)))"
                isGoToPagePopoverPresented.toggle()
            } label: {
                Text("\(min(controller.currentPageIndex + 1, max(controller.pageCount, 1))) / \(max(controller.pageCount, 1))")
                    .font(.system(size: 11.5, weight: .medium).monospacedDigit())
                    .padding(.horizontal, 8)
                    .frame(minWidth: 50)
            }
            .buttonStyle(PreviewRibbonButtonStyle(variant: isGoToPagePopoverPresented ? .active : .standard, accentColor: accent))
            .disabled(controller.document == nil)
            .help(loc.text(es: "Ir a una página específica", en: "Go to specific page"))
            .popover(isPresented: $isGoToPagePopoverPresented, arrowEdge: .bottom) {
                goToPagePopoverContent
            }

            PreviewRibbonIconButton(
                "chevron.down",
                accentColor: accent,
                help: loc.text(es: "Página siguiente", en: "Next page"),
                disabled: controller.currentPageIndex >= max(controller.pageCount - 1, 0)
            ) {
                controller.goToNextPage()
            }

            PreviewRibbonIconButton(
                "rotate.left",
                accentColor: accent,
                help: loc.text(es: "Rotar página 90° a la izquierda", en: "Rotate page 90° left"),
                disabled: controller.document == nil
            ) {
                controller.rotateCurrentPage(deltaDegrees: -90)
            }

            PreviewRibbonIconButton(
                "rotate.right",
                accentColor: accent,
                help: loc.text(es: "Rotar página 90° a la derecha", en: "Rotate page 90° right"),
                disabled: controller.document == nil
            ) {
                controller.rotateCurrentPage(deltaDegrees: 90)
            }

            PreviewRibbonMenu(
                nil,
                systemName: controller.displayMode.systemImage,
                accentColor: accent,
                help: loc.text(es: "Modo de visualización de páginas", en: "Page display mode"),
                disabled: controller.document == nil
            ) {
                ForEach(PDFDisplayModeOption.allCases) { option in
                    Button {
                        controller.setDisplayMode(option)
                    } label: {
                        HStack {
                            Label(option.localizedTitle, systemImage: option.systemImage)
                            if controller.displayMode == option {
                                Image(systemName: "checkmark")
                            }
                        }
                    }
                }
            }
        }

        PreviewRibbonDivider()

        // 6. Menú Categorizado «Herramientas»
        moreToolsMenu
    }

    @ViewBuilder
    private var secondaryRibbonRow: some View {
        // 1. Slot 1 (SIEMPRE PRIMERO A LA IZQUIERDA): Tipografía unificada estilo Office
        PreviewFontControls(
            selectedFamily: controller.annotationFontFamily,
            fontSize: controller.annotationFontSize,
            disabled: controller.document == nil,
            accentColor: accent,
            onSelectFamily: { controller.annotationFontFamily = $0 },
            onSelectSize: { controller.annotationFontSize = $0 }
        )

        PreviewRibbonDivider()

        // 2. Modo de cursor: Seleccionar texto vs Recortar imagen HD
        HStack(spacing: PreviewRibbonPalette.groupSpacing) {
            PreviewRibbonToggleButton(
                "text.cursor",
                title: loc.text(es: "Texto", en: "Text"),
                isOn: controller.toolMode == .selectText,
                accentColor: accent,
                help: loc.text(es: "Seleccionar texto del PDF (⌘C)", en: "Select PDF text (⌘C)"),
                disabled: controller.document == nil
            ) {
                controller.setToolMode(.selectText)
            }

            PreviewRibbonToggleButton(
                "crop",
                title: loc.text(es: "Recortar HD", en: "Capture HD"),
                isOn: controller.toolMode == .captureImage,
                accentColor: accent,
                help: loc.text(es: "Arrastrá un rectángulo para copiar cualquier zona como imagen HD", en: "Drag a rectangle to capture any area as an HD image"),
                disabled: controller.document == nil
            ) {
                controller.setToolMode(controller.toolMode == .captureImage ? .selectText : .captureImage)
            }
        }

        PreviewRibbonDivider()

        // 3. Anotaciones de marcado de texto: Resaltar, Subrayar, Tachar
        HStack(spacing: PreviewRibbonPalette.groupSpacing) {
            PreviewRibbonIconButton(
                "highlighter",
                accentColor: accent,
                help: loc.text(es: "Resaltar texto seleccionado", en: "Highlight selected text"),
                disabled: controller.document == nil
            ) {
                controller.applyMarkupToSelection(.highlight)
            }

            PreviewRibbonIconButton(
                "underline",
                accentColor: accent,
                help: loc.text(es: "Subrayar texto seleccionado", en: "Underline selected text"),
                disabled: controller.document == nil
            ) {
                controller.applyMarkupToSelection(.underline)
            }

            PreviewRibbonIconButton(
                "strikethrough",
                accentColor: accent,
                help: loc.text(es: "Tachar texto seleccionado", en: "Strikethrough selected text"),
                disabled: controller.document == nil
            ) {
                controller.applyMarkupToSelection(.strikeOut)
            }
        }

        PreviewRibbonDivider()

        // 4. Insertar y dibujar: Nota de texto, Rectángulo, Censura, Sello, Pegar (⌘V)
        HStack(spacing: PreviewRibbonPalette.groupSpacing) {
            PreviewRibbonPillButton(
                loc.text(es: "Nota", en: "Note"),
                systemName: "note.text.badge.plus",
                variant: isNotePopoverPresented ? .active : .standard,
                accentColor: accent,
                help: loc.text(es: "Agregar nota de texto con la fuente y color seleccionados", en: "Add free text note using selected font & color"),
                disabled: controller.document == nil
            ) {
                isNotePopoverPresented.toggle()
            }
            .popover(isPresented: $isNotePopoverPresented, arrowEdge: .bottom) {
                freeTextNotePopoverContent
            }

            PreviewRibbonToggleButton(
                "rectangle.dashed",
                isOn: controller.toolMode == .drawRectangle,
                accentColor: accent,
                help: loc.text(es: "Dibujar recuadro sobre la página", en: "Draw rectangle box on page"),
                disabled: controller.document == nil
            ) {
                controller.setToolMode(controller.toolMode == .drawRectangle ? .selectText : .drawRectangle)
            }

            PreviewRibbonToggleButton(
                "rectangle.fill",
                isOn: controller.toolMode == .drawRedact,
                accentColor: accent,
                help: loc.text(es: "Dibujar caja negra de censura sobre texto o datos sensibles", en: "Draw black redaction box over sensitive info"),
                disabled: controller.document == nil
            ) {
                controller.setToolMode(controller.toolMode == .drawRedact ? .selectText : .drawRedact)
            }

            PreviewRibbonMenu(
                loc.text(es: "Sello", en: "Stamp"),
                systemName: "checkmark.seal",
                accentColor: accent,
                help: loc.text(es: "Estampar sello (Aprobado, Borrador, Confidencial…)", en: "Place stamp (Approved, Draft, Confidential…)"),
                disabled: controller.document == nil
            ) {
                Section(loc.text(es: "Sellos rápidos (color sugerido)", en: "Quick Stamps (Preset Color)")) {
                    ForEach(PDFStampPreset.allCases) { preset in
                        Button {
                            controller.addStamp(preset, useSelectedColor: false)
                        } label: {
                            Label(preset.localizedStampText, systemImage: preset.systemImage)
                        }
                    }
                }
                Section(loc.text(es: "Usar color seleccionado", en: "Use Selected Color")) {
                    ForEach(PDFStampPreset.allCases) { preset in
                        Button {
                            controller.addStamp(preset, useSelectedColor: true)
                        } label: {
                            Label(preset.localizedStampText, systemImage: "paintbrush")
                        }
                    }
                }
            }

            PreviewRibbonPillButton(
                loc.text(es: "Pegar", en: "Paste"),
                systemName: "doc.on.clipboard",
                accentColor: accent,
                help: loc.text(es: "Pegar texto o imagen del portapapeles en la página (⌘V)", en: "Paste text or image from clipboard onto page (⌘V)"),
                disabled: controller.document == nil
            ) {
                controller.pasteFromClipboardIntoCurrentPage()
            }
        }

        PreviewRibbonDivider()

        // 5. Colores de anotación y resaltador
        HStack(spacing: PreviewRibbonPalette.groupSpacing) {
            PreviewRibbonColorPicker(
                systemName: "textformat",
                selectedHex: controller.annotationColorHex,
                swatches: PreviewColorSwatch.textPalette,
                help: loc.text(es: "Color de texto, subrayado, tachado y recuadros", en: "Color for text, underline, strikethrough & boxes"),
                disabled: controller.document == nil,
                onSelect: { swatch in
                    controller.selectAnnotationColor(hex: swatch.hex)
                },
                onSelectCustomColor: { _, hex in
                    controller.selectAnnotationColor(hex: hex)
                }
            )

            PreviewRibbonColorPicker(
                systemName: "highlighter",
                selectedHex: controller.highlightColorHex,
                swatches: PreviewColorSwatch.highlightPalette,
                help: loc.text(es: "Color del resaltador", en: "Highlighter color"),
                disabled: controller.document == nil,
                onSelect: { swatch in
                    controller.highlightColorHex = swatch.hex
                },
                onSelectCustomColor: { _, hex in
                    controller.highlightColorHex = hex
                }
            )
        }

        PreviewRibbonDivider()

        // 6. Páginas, Modo Lectura, Propiedades e Imprimir
        HStack(spacing: PreviewRibbonPalette.groupSpacing) {
            PreviewRibbonMenu(
                loc.text(es: "Páginas", en: "Pages"),
                systemName: "doc.badge.plus",
                accentColor: accent,
                help: loc.text(es: "Insertar, duplicar, eliminar o extraer páginas", en: "Insert, duplicate, delete or extract pages"),
                disabled: controller.document == nil
            ) {
                pageManagementMenuItems
            }

            PreviewRibbonMenu(
                nil,
                systemName: controller.readingMode.systemImage,
                active: controller.readingMode != .normal,
                accentColor: accent,
                help: loc.text(es: "Modo de lectura (Normal / Noche / Sepia)", en: "Reading mode (Normal / Night / Sepia)"),
                disabled: controller.document == nil
            ) {
                readingModeMenuItems
            }

            PreviewRibbonIconButton(
                "info.circle",
                active: isMetadataPopoverPresented,
                accentColor: accent,
                help: loc.text(es: "Propiedades y metadatos del PDF", en: "PDF properties & metadata"),
                disabled: controller.document == nil
            ) {
                isMetadataPopoverPresented.toggle()
            }
            .popover(isPresented: $isMetadataPopoverPresented, arrowEdge: .bottom) {
                metadataPopoverContent
            }

            PreviewRibbonIconButton(
                "printer",
                accentColor: accent,
                help: loc.text(es: "Imprimir PDF (⌘P)", en: "Print PDF (⌘P)"),
                disabled: controller.document == nil
            ) {
                controller.printDocument()
            }
        }
    }

    // MARK: - Menú Categorizado «Herramientas»

    private var moreToolsMenu: some View {
        PreviewMoreToolsMenu(disabled: controller.document == nil) {
            Section(loc.text(es: "Navegación", en: "Navigation")) {
                Button {
                    controller.goToFirstPage()
                } label: {
                    Label(loc.text(es: "Ir a la primera página", en: "Go to First Page"), systemImage: "backward.end")
                }
                .disabled(controller.currentPageIndex <= 0)

                Button {
                    controller.goToLastPage()
                } label: {
                    Label(loc.text(es: "Ir a la última página", en: "Go to Last Page"), systemImage: "forward.end")
                }
                .disabled(controller.currentPageIndex >= max(controller.pageCount - 1, 0))

                Button {
                    controller.goToPageInput = "\(min(controller.currentPageIndex + 1, max(controller.pageCount, 1)))"
                    isGoToPagePopoverPresented = true
                } label: {
                    Label(loc.text(es: "Ir a página…", en: "Go to Page…"), systemImage: "number")
                }
            }

            Section(loc.text(es: "Gestión de páginas", en: "Page Management")) {
                pageManagementMenuItems
            }

            Section(loc.text(es: "Modo de lectura", en: "Reading Mode")) {
                readingModeMenuItems
            }

            Section(loc.text(es: "Exportar e imprimir", en: "Export & Print")) {
                Button {
                    controller.exportAllTextToFile()
                } label: {
                    Label(loc.text(es: "Exportar todo el texto (.txt)…", en: "Export All Text (.txt)…"), systemImage: "doc.plaintext")
                }

                Button {
                    controller.exportCurrentPageAsPNG()
                } label: {
                    Label(loc.text(es: "Exportar página actual como PNG…", en: "Export Current Page as PNG…"), systemImage: "photo")
                }

                Button {
                    controller.extractCurrentPageToPDF()
                } label: {
                    Label(loc.text(es: "Extraer página actual a PDF…", en: "Extract Current Page to PDF…"), systemImage: "doc.badge.arrow.up")
                }

                Divider()

                Button {
                    controller.printDocument()
                } label: {
                    Label(loc.text(es: "Imprimir (⌘P)…", en: "Print (⌘P)…"), systemImage: "printer")
                }
            }

            Section(loc.text(es: "Documento", en: "Document")) {
                Button {
                    isMetadataPopoverPresented = true
                } label: {
                    Label(loc.text(es: "Propiedades y metadatos…", en: "Properties & Metadata…"), systemImage: "info.circle")
                }
            }
        }
    }

    @ViewBuilder
    private var pageManagementMenuItems: some View {
        Button {
            controller.insertBlankPageAfterCurrent()
        } label: {
            Label(loc.text(es: "Insertar página en blanco", en: "Insert Blank Page"), systemImage: "doc.badge.plus")
        }

        Button {
            controller.duplicateCurrentPage()
        } label: {
            Label(loc.text(es: "Duplicar página actual", en: "Duplicate Current Page"), systemImage: "plus.square.on.square")
        }

        Button {
            controller.extractCurrentPageToPDF()
        } label: {
            Label(loc.text(es: "Extraer página actual a PDF…", en: "Extract Current Page to PDF…"), systemImage: "square.and.arrow.up")
        }

        Divider()

        Button(role: .destructive) {
            controller.deleteCurrentPage()
        } label: {
            Label(loc.text(es: "Eliminar página actual", en: "Delete Current Page"), systemImage: "trash")
        }
        .disabled(controller.pageCount <= 1)
    }

    @ViewBuilder
    private var readingModeMenuItems: some View {
        ForEach(PDFReadingMode.allCases) { mode in
            Button {
                controller.setReadingMode(mode)
            } label: {
                HStack {
                    Label(mode.localizedTitle, systemImage: mode.systemImage)
                    if controller.readingMode == mode {
                        Image(systemName: "checkmark")
                    }
                }
            }
        }
    }

    // MARK: - Barra de Búsqueda Inline Unificada (⌘F)

    private var pdfSearchBar: some View {
        HStack(spacing: 8) {
            PreviewRibbonSearchField(
                text: $controller.searchQuery,
                placeholder: loc.text(es: "Buscar texto dentro del PDF…", en: "Search text inside PDF…"),
                matchStatus: controller.searchMatchStatus,
                width: 240,
                onSubmit: {
                    if controller.searchMatches.isEmpty {
                        controller.performSearch()
                    } else {
                        controller.selectNextSearchMatch(offset: 1)
                    }
                },
                onPrevious: { controller.selectNextSearchMatch(offset: -1) },
                onNext: { controller.selectNextSearchMatch(offset: 1) },
                onClear: { controller.performSearch() }
            )
            .onChange(of: controller.searchQuery) { _, _ in
                controller.performSearch()
            }

            Spacer()

            PreviewRibbonPillButton(
                loc.text(es: "Cerrar", en: "Close"),
                systemName: "xmark",
                variant: .subtle,
                help: loc.text(es: "Cerrar búsqueda", en: "Close search")
            ) {
                controller.clearSearch()
            }
        }
        .padding(.horizontal, PreviewRibbonPalette.rowHorizontalPadding)
        .padding(.vertical, 5)
        .background(PreviewRibbonPalette.secondaryRowBackground)
    }

    // MARK: - Panel Lateral de Índice / Marcadores (`PDFOutline`)

    private var outlineSidebar: some View {
        VStack(spacing: 0) {
            HStack(spacing: 6) {
                Image(systemName: "list.bullet.indent")
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(accent)
                Text(loc.text(es: "Índice", en: "Outline"))
                    .font(.system(size: 12, weight: .semibold))
                Spacer()
                Button {
                    controller.showOutline = false
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .help(loc.text(es: "Ocultar índice", en: "Hide outline"))
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .background(PreviewRibbonPalette.primaryRowBackground)

            Divider()

            if controller.outlineEntries.isEmpty {
                VStack(spacing: 6) {
                    Image(systemName: "bookmark.slash")
                        .font(.system(size: 22))
                        .foregroundStyle(.secondary)
                    Text(loc.text(es: "Sin marcadores", en: "No Bookmarks"))
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.secondary)
                    Text(loc.text(es: "Este PDF no incluye tabla de contenido.", en: "This PDF has no embedded outline."))
                        .font(.system(size: 11))
                        .foregroundStyle(.tertiary)
                        .multilineTextAlignment(.center)
                }
                .padding(16)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 2) {
                        ForEach(controller.outlineEntries) { entry in
                            Button {
                                controller.navigateToOutline(entry)
                            } label: {
                                HStack(spacing: 6) {
                                    Text(entry.label)
                                        .font(.system(size: 11.5, weight: entry.depth == 0 ? .semibold : .regular))
                                        .foregroundStyle(.primary)
                                        .lineLimit(2)
                                        .multilineTextAlignment(.leading)
                                    Spacer(minLength: 4)
                                    if let pageIdx = entry.pageIndex {
                                        Text("\(pageIdx + 1)")
                                            .font(.system(size: 10.5, weight: .medium).monospacedDigit())
                                            .foregroundStyle(.secondary)
                                    }
                                }
                                .padding(.leading, CGFloat(entry.depth) * 12 + 8)
                                .padding(.trailing, 8)
                                .padding(.vertical, 5)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(
                                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                                        .fill(
                                            entry.pageIndex == controller.currentPageIndex
                                                ? accent.opacity(0.14)
                                                : Color.clear
                                        )
                                )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(6)
                }
            }
        }
        .frame(width: 220)
        .background(Color(nsColor: .windowBackgroundColor))
    }

    // MARK: - Popover «Ir a página»

    private var goToPagePopoverContent: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(loc.text(es: "Ir a página (1–\(max(controller.pageCount, 1)))", en: "Go to Page (1–\(max(controller.pageCount, 1)))"))
                .font(.system(size: 12, weight: .semibold))

            HStack(spacing: 6) {
                TextField("1", text: $controller.goToPageInput)
                    .textFieldStyle(.roundedBorder)
                    .frame(width: 72)
                    .onSubmit {
                        submitGoToPage()
                    }

                Button(loc.text(es: "Ir", en: "Go")) {
                    submitGoToPage()
                }
                .buttonStyle(.borderedProminent)
                .tint(accent)
            }

            Divider()

            HStack(spacing: 8) {
                Button {
                    controller.goToFirstPage()
                    isGoToPagePopoverPresented = false
                } label: {
                    Label(loc.text(es: "Primera", en: "First"), systemImage: "backward.end")
                        .font(.system(size: 11.5))
                }
                .buttonStyle(.bordered)
                .controlSize(.small)

                Button {
                    controller.goToLastPage()
                    isGoToPagePopoverPresented = false
                } label: {
                    Label(loc.text(es: "Última", en: "Last"), systemImage: "forward.end")
                        .font(.system(size: 11.5))
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            }
        }
        .padding(12)
        .frame(width: 210)
    }

    private func submitGoToPage() {
        if let num = Int(controller.goToPageInput.trimmingCharacters(in: .whitespacesAndNewlines)) {
            controller.goToPage(oneBasedNumber: num)
        }
        isGoToPagePopoverPresented = false
    }

    // MARK: - Popover de Nota de Texto Libre

    private var freeTextNotePopoverContent: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label(
                    loc.text(es: "Nueva nota de texto", en: "New Free Text Note"),
                    systemImage: "note.text.badge.plus"
                )
                .font(.system(size: 12, weight: .semibold))
                Spacer()
                Text("\(controller.annotationFontFamily.displayName) · \(Int(controller.annotationFontSize)) pt")
                    .font(.system(size: 10.5))
                    .foregroundStyle(.secondary)
            }

            TextEditor(text: $controller.draftNoteText)
                .font(controller.annotationFontFamily.swiftUIFont(size: min(16, max(11, CGFloat(controller.annotationFontSize)))))
                .frame(width: 270, height: 104)
                .padding(4)
                .background(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(Color(nsColor: .textBackgroundColor))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .stroke(PreviewRibbonPalette.controlStroke, lineWidth: 1)
                )

            Toggle(
                loc.text(es: "Fondo de tarjeta amarilla", en: "Yellow note card background"),
                isOn: $controller.noteHasCardBackground
            )
            .font(.system(size: 11.5))

            HStack {
                Spacer()
                Button(loc.text(es: "Cancelar", en: "Cancel")) {
                    isNotePopoverPresented = false
                }
                .buttonStyle(.bordered)
                .controlSize(.small)

                Button(loc.text(es: "Insertar en pág. \(controller.currentPageIndex + 1)", en: "Insert on Page \(controller.currentPageIndex + 1)")) {
                    controller.addFreeTextNote(
                        text: controller.draftNoteText,
                        withCardBackground: controller.noteHasCardBackground
                    )
                    controller.draftNoteText = ""
                    isNotePopoverPresented = false
                }
                .buttonStyle(.borderedProminent)
                .tint(accent)
                .controlSize(.small)
                .disabled(controller.draftNoteText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .padding(12)
    }

    // MARK: - Popover de Metadatos y Propiedades del PDF

    private var metadataPopoverContent: some View {
        let rows = controller.documentMetadataRows()
        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                Image(systemName: "doc.text.magnifyingglass")
                    .foregroundStyle(accent)
                Text(loc.text(es: "Propiedades del documento PDF", en: "PDF Document Properties"))
                    .font(.system(size: 12.5, weight: .semibold))
                Spacer()
            }

            Divider()

            ScrollView {
                VStack(alignment: .leading, spacing: 7) {
                    ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                        HStack(alignment: .top, spacing: 10) {
                            Text(row.label)
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(.secondary)
                                .frame(width: 118, alignment: .trailing)
                            Text(row.value)
                                .font(.system(size: 11.5))
                                .foregroundStyle(.primary)
                                .textSelection(.enabled)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                }
            }
            .frame(maxHeight: 280)
        }
        .padding(14)
        .frame(width: 340)
    }
}
