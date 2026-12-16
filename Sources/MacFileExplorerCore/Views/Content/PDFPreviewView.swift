import AppKit
import CoreImage
import Foundation
import PDFKit
import SwiftUI
import UniformTypeIdentifiers
import Vision

// MARK: - Modos y Enumeraciones del Visor PDF Interactivo

public enum PDFPreviewToolMode: String, CaseIterable, Identifiable, Sendable {
    case selectText
    case captureImage
    case drawRectangle
    case drawRedact
    case drawCircle
    case drawLine
    case drawArrow
    case placeStickyNote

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
            return loc.text(es: "Dos páginas", en: "Two-Page Spread")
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

private enum PDFSidebarTab: String, CaseIterable, Identifiable, Sendable {
    case outline
    case annotations

    var id: String { rawValue }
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

private enum PDFPageNumberMode: String, CaseIterable, Identifiable, Sendable {
    case pageXofY
    case pageXOnly
    case batesStamp

    var id: String { rawValue }

    @MainActor
    var localizedTitle: String {
        let loc = LocalizationManager.shared
        switch self {
        case .pageXofY: return loc.text(es: "Página X de Y", en: "Page X of Y")
        case .pageXOnly: return loc.text(es: "Solo número (1, 2…)", en: "Number Only (1, 2…)")
        case .batesStamp: return loc.text(es: "Numeración Bates (DOC-0001)", en: "Bates Stamp (DOC-0001)")
        }
    }
}

private enum PDFStampCornerPosition: String, CaseIterable, Identifiable, Sendable {
    case topLeft
    case topCenter
    case topRight
    case bottomLeft
    case bottomCenter
    case bottomRight

    var id: String { rawValue }

    @MainActor
    var localizedTitle: String {
        let loc = LocalizationManager.shared
        switch self {
        case .topLeft: return loc.text(es: "Superior izquierda", en: "Top Left")
        case .topCenter: return loc.text(es: "Superior centro", en: "Top Center")
        case .topRight: return loc.text(es: "Superior derecha", en: "Top Right")
        case .bottomLeft: return loc.text(es: "Inferior izquierda", en: "Bottom Left")
        case .bottomCenter: return loc.text(es: "Inferior centro", en: "Bottom Center")
        case .bottomRight: return loc.text(es: "Inferior derecha", en: "Bottom Right")
        }
    }
}

private enum PDFMergePosition: String, CaseIterable, Identifiable, Sendable {
    case beforeCurrent
    case afterCurrent
    case atEnd

    var id: String { rawValue }
}

private enum PDFClearAnnotationsScope: Sendable {
    case currentPage
    case entireDocument
}

private struct PDFOutlineEntry: Identifiable {
    let id: String
    let label: String
    let depth: Int
    let pageIndex: Int?
    let destination: PDFDestination?
}

private struct PDFAnnotationSummaryItem: Identifiable {
    let id: String
    let pageIndex: Int
    let page: PDFPage
    let annotation: PDFAnnotation
    let typeLabel: String
    let systemImage: String
    let snippet: String
    let tintColor: Color
}

private enum PDFUndoAction {
    case addAnnotations(items: [(page: PDFPage, annotation: PDFAnnotation)], labelES: String, labelEN: String)
    case removeAnnotations(items: [(page: PDFPage, annotation: PDFAnnotation)], labelES: String, labelEN: String)
    case rotatePages(changes: [(page: PDFPage, oldRotation: Int, newRotation: Int)], labelES: String, labelEN: String)
    case cropPages(changes: [(page: PDFPage, oldCrop: CGRect, newCrop: CGRect)], labelES: String, labelEN: String)
    case insertPages(pages: [PDFPage], startIndex: Int, labelES: String, labelEN: String)
    case deletePage(page: PDFPage, index: Int)
    case movePage(fromIndex: Int, toIndex: Int)
    case reversePages
    case replaceAllPages(oldPages: [PDFPage], newPages: [PDFPage], labelES: String, labelEN: String)

    @MainActor
    var localizedLabel: String {
        let loc = LocalizationManager.shared
        switch self {
        case let .addAnnotations(_, es, en),
             let .removeAnnotations(_, es, en),
             let .rotatePages(_, es, en),
             let .cropPages(_, es, en),
             let .insertPages(_, _, es, en),
             let .replaceAllPages(_, _, es, en):
            return loc.text(es: es, en: en)
        case .deletePage:
            return loc.text(es: "eliminación de página", en: "page deletion")
        case .movePage:
            return loc.text(es: "reordenación de página", en: "page reorder")
        case .reversePages:
            return loc.text(es: "inversión de páginas", en: "reverse page order")
        }
    }
}

// MARK: - Anotaciones Personalizadas con Renderizado Nítido y Horneado Limpio al Guardar

/// Anotación PDF nativa que dibuja una imagen (`NSImage`) pegada o una firma manuscrita sobre la página
/// y se consolida de forma limpia en una copia de exportación al guardar sin mutar la sesión viva.
private final class PDFPastedImageAnnotation: PDFAnnotation {
    static let customUserName = "MacFileExplorer.PastedImage"
    static let signatureUserName = "MacFileExplorer.Signature"
    let pastedImage: NSImage
    let isSignature: Bool

    init(bounds: CGRect, image: NSImage, isSignature: Bool = false) {
        self.pastedImage = image
        self.isSignature = isSignature
        super.init(bounds: bounds, forType: .stamp, withProperties: nil)
        self.userName = isSignature ? Self.signatureUserName : Self.customUserName
        self.contents = isSignature ? "Signature" : "Image"
        self.shouldDisplay = true
        self.shouldPrint = true
    }

    required init?(coder: NSCoder) {
        self.pastedImage = NSImage()
        self.isSignature = false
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

/// Anotación de sello estilizado (Aprobado, Borrador, Confidencial, etc.) con tipografía Office/Mac y color configurables.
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

/// Anotación de marca de agua diagonal sobre página completa con fuente, ángulo, color y opacidad configurables.
private final class PDFWatermarkAnnotation: PDFAnnotation {
    static let customUserName = "MacFileExplorer.Watermark"
    let watermarkText: String
    let watermarkFont: NSFont
    let watermarkColor: NSColor
    let angleDegrees: Double
    let opacity: Double

    init(bounds: CGRect, text: String, font: NSFont, color: NSColor, angleDegrees: Double, opacity: Double) {
        self.watermarkText = text
        self.watermarkFont = font
        self.watermarkColor = color
        self.angleDegrees = angleDegrees
        self.opacity = opacity
        super.init(bounds: bounds, forType: .stamp, withProperties: nil)
        self.userName = Self.customUserName
        self.contents = text
        self.shouldDisplay = true
        self.shouldPrint = true
    }

    required init?(coder: NSCoder) {
        self.watermarkText = ""
        self.watermarkFont = NSFont.boldSystemFont(ofSize: 48)
        self.watermarkColor = .systemRed
        self.angleDegrees = -35
        self.opacity = 0.22
        super.init(coder: coder)
    }

    func drawArtwork(in context: CGContext) {
        context.saveGState()
        context.clip(to: bounds)
        context.translateBy(x: bounds.midX, y: bounds.midY)
        context.rotate(by: CGFloat(-angleDegrees * .pi / 180.0))

        let paragraph = NSMutableParagraphStyle()
        paragraph.alignment = .center
        let attrs: [NSAttributedString.Key: Any] = [
            .font: watermarkFont,
            .foregroundColor: watermarkColor.withAlphaComponent(CGFloat(max(0.05, min(0.9, opacity)))),
            .paragraphStyle: paragraph,
            .kern: 2.0
        ]
        let attrText = NSAttributedString(string: watermarkText, attributes: attrs)
        let textSize = attrText.size()
        let drawRect = CGRect(
            x: -textSize.width * 0.5 - 8,
            y: -textSize.height * 0.5,
            width: textSize.width + 16,
            height: textSize.height + 4
        )

        NSGraphicsContext.saveGraphicsState()
        let nsCtx = NSGraphicsContext(cgContext: context, flipped: false)
        NSGraphicsContext.current = nsCtx
        attrText.draw(in: drawRect)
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
    var onShapeRegionDrawn: ((PDFPreviewToolMode, PDFPage, CGRect, CGPoint, CGPoint) -> Void)?
    var onStickyNoteClicked: ((PDFPage, CGPoint) -> Void)?

    private var dragStartPoint: NSPoint?
    private var dragCurrentPoint: NSPoint?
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
        marqueeOverlayLayer.lineWidth = 2.0
        marqueeOverlayLayer.isHidden = true
        marqueeOverlayLayer.zPosition = 999
        updateMarqueeStyle()
        layer?.addSublayer(marqueeOverlayLayer)
    }

    private func updateMarqueeStyle() {
        switch toolMode {
        case .selectText, .captureImage, .placeStickyNote:
            marqueeOverlayLayer.strokeColor = NSColor.controlAccentColor.cgColor
            marqueeOverlayLayer.fillColor = NSColor.controlAccentColor.withAlphaComponent(0.16).cgColor
            marqueeOverlayLayer.lineDashPattern = [5, 4]
        case .drawRectangle, .drawCircle:
            marqueeOverlayLayer.strokeColor = shapeBorderColor.cgColor
            marqueeOverlayLayer.fillColor = shapeBorderColor.withAlphaComponent(0.12).cgColor
            marqueeOverlayLayer.lineDashPattern = nil
        case .drawLine, .drawArrow:
            marqueeOverlayLayer.strokeColor = shapeBorderColor.cgColor
            marqueeOverlayLayer.fillColor = NSColor.clear.cgColor
            marqueeOverlayLayer.lineDashPattern = nil
        case .drawRedact:
            marqueeOverlayLayer.strokeColor = NSColor.black.cgColor
            marqueeOverlayLayer.fillColor = NSColor.black.withAlphaComponent(0.72).cgColor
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
        dragCurrentPoint = nil
        marqueeRect = .zero
        marqueeOverlayLayer.isHidden = true
        marqueeOverlayLayer.path = nil
    }

    private var usesCrosshairDrag: Bool {
        switch toolMode {
        case .captureImage, .drawRectangle, .drawRedact, .drawCircle, .drawLine, .drawArrow:
            return true
        case .selectText, .placeStickyNote:
            return false
        }
    }

    override func resetCursorRects() {
        if usesCrosshairDrag || toolMode == .placeStickyNote {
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

    // MARK: - Interacción con Ratón (Recorte HD, Formas, Flechas, Censura, Nota Adhesiva)

    override func mouseDown(with event: NSEvent) {
        window?.makeFirstResponder(self)

        if toolMode == .placeStickyNote {
            let pt = convert(event.locationInWindow, from: nil)
            if let page = page(for: pt, nearest: true) {
                let pagePoint = convert(pt, to: page)
                onStickyNoteClicked?(page, pagePoint)
            }
            return
        }

        guard usesCrosshairDrag else {
            super.mouseDown(with: event)
            return
        }
        ensureMarqueeLayerAttached()
        updateMarqueeStyle()
        let pt = convert(event.locationInWindow, from: nil)
        dragStartPoint = pt
        dragCurrentPoint = pt
        marqueeRect = NSRect(origin: pt, size: .zero)
        marqueeOverlayLayer.isHidden = false
        marqueeOverlayLayer.path = previewPath(from: pt, to: pt, rect: marqueeRect)
    }

    override func mouseDragged(with event: NSEvent) {
        guard usesCrosshairDrag, let start = dragStartPoint else {
            super.mouseDragged(with: event)
            return
        }
        let current = convert(event.locationInWindow, from: nil)
        dragCurrentPoint = current
        let rect = NSRect(
            x: min(start.x, current.x),
            y: min(start.y, current.y),
            width: abs(current.x - start.x),
            height: abs(current.y - start.y)
        ).intersection(bounds)
        marqueeRect = rect
        marqueeOverlayLayer.path = previewPath(from: start, to: current, rect: rect)
    }

    override func mouseUp(with event: NSEvent) {
        guard usesCrosshairDrag, let start = dragStartPoint else {
            super.mouseUp(with: event)
            return
        }
        let end = dragCurrentPoint ?? convert(event.locationInWindow, from: nil)
        let activeTool = toolMode
        let finalRect = marqueeRect
        clearMarqueeSelection()

        let dragDist = hypot(end.x - start.x, end.y - start.y)
        guard dragDist >= 8 else { return }

        if activeTool == .captureImage {
            guard finalRect.width >= 8, finalRect.height >= 8 else { return }
            captureRegionAsImage(viewRect: finalRect)
            return
        }

        let centerPt = NSPoint(x: (start.x + end.x) * 0.5, y: (start.y + end.y) * 0.5)
        guard let page = page(for: centerPt, nearest: true) else { return }
        let pageStart = convert(start, to: page)
        let pageEnd = convert(end, to: page)
        let pageRect = convert(finalRect, to: page)
        let pageBounds = page.bounds(for: .cropBox)
        let clipped = pageRect.intersection(pageBounds)
        if activeTool == .drawLine || activeTool == .drawArrow {
            onShapeRegionDrawn?(activeTool, page, clipped, pageStart, pageEnd)
        } else {
            guard clipped.width >= 4, clipped.height >= 4 else { return }
            onShapeRegionDrawn?(activeTool, page, clipped, pageStart, pageEnd)
        }
    }

    private func previewPath(from start: NSPoint, to end: NSPoint, rect: NSRect) -> CGPath {
        switch toolMode {
        case .drawCircle:
            return CGPath(ellipseIn: rect, transform: nil)
        case .drawLine:
            let path = CGMutablePath()
            path.move(to: start)
            path.addLine(to: end)
            return path
        case .drawArrow:
            let path = CGMutablePath()
            path.move(to: start)
            path.addLine(to: end)
            let angle = atan2(end.y - start.y, end.x - start.x)
            let headLen: CGFloat = 12
            let spread: CGFloat = .pi / 6
            let p1 = CGPoint(x: end.x - headLen * cos(angle - spread), y: end.y - headLen * sin(angle - spread))
            let p2 = CGPoint(x: end.x - headLen * cos(angle + spread), y: end.y - headLen * sin(angle + spread))
            path.move(to: end)
            path.addLine(to: p1)
            path.move(to: end)
            path.addLine(to: p2)
            return path
        default:
            return CGPath(rect: rect, transform: nil)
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

    // Modos de herramienta, presentación, lectura y paneles laterales
    var toolMode: PDFPreviewToolMode = .selectText
    var displayMode: PDFDisplayModeOption = .continuous
    var displaysAsBookCover: Bool = false
    var readingMode: PDFReadingMode = .normal
    var isGrayscalePreview: Bool = false
    var showThumbnails: Bool = false
    var showSidebar: Bool = false
    var sidebarTab: PDFSidebarTab = .outline
    var isToolsRowExpanded: Bool = true
    var outlineEntries: [PDFOutlineEntry] = []
    var annotationSummaries: [PDFAnnotationSummaryItem] = []

    // Tipografía expandida (42 fuentes Office/Google + todas las fuentes del Mac) y color
    var annotationFontFamilyName: String = "Calibri"
    var annotationFontSize: Double = 13
    var annotationColorHex: String = "18181B"
    var highlightColorHex: String = "FACC15"

    // Búsqueda
    var isSearchVisible: Bool = false
    var searchQuery: String = ""
    var searchMatches: [PDFSelection] = []
    var activeMatchIndex: Int = 0

    // Nota de texto libre, nota adhesiva e "Ir a página"
    var draftNoteText: String = ""
    var noteHasCardBackground: Bool = true
    var draftStickyNoteText: String = ""
    var goToPageInput: String = ""

    // Split / Extract Page Range
    var splitRangeInput: String = "1"

    // Compress PDF
    var compressDPI: Double = 110
    var compressJPEGQuality: Double = 0.65

    // Password Protect / Encrypt
    var encryptUserPassword: String = ""
    var encryptOwnerPassword: String = ""
    var encryptConfirmPassword: String = ""

    // Watermark
    var watermarkText: String = "CONFIDENTIAL"
    var watermarkAngle: Double = -35
    var watermarkOpacity: Double = 0.22
    var watermarkFontSize: Double = 56
    var watermarkColorHex: String = "DC2626"

    // Page Numbers / Bates Stamp
    var pageNumberMode: PDFPageNumberMode = .pageXofY
    var pageNumberPosition: PDFStampCornerPosition = .bottomCenter
    var batesPrefix: String = "DOC-"
    var batesStartNumber: Int = 1
    var batesDigits: Int = 4

    // Handwritten Signature Pad
    var signatureStrokes: [[CGPoint]] = []
    var signatureInkHex: String = "18181B"
    var signatureLineWidth: CGFloat = 2.6

    // Vision OCR
    var isRunningOCR: Bool = false
    var ocrProgressText: String = ""
    var ocrExtractedText: String = ""
    var ocrSourceDescription: String = ""

    // Auto-Scroll Hands-Free Reading Mode
    var isAutoScrollBarVisible: Bool = false
    var isAutoScrolling: Bool = false
    var autoScrollSpeed: Double = 54.0 // pt/sec (range 16...200)
    private var autoScrollTask: Task<Void, Never>?

    // Historial unificado de Deshacer / Rehacer y estado guardado
    var hasUnsavedEdits: Bool = false
    private var undoStack: [PDFUndoAction] = []
    private var redoStack: [PDFUndoAction] = []
    private var savedUndoMarker: Int? = 0
    private var annotationPlacementCounter: Int = 0

    var canUndo: Bool { !undoStack.isEmpty }
    var canRedo: Bool { !redoStack.isEmpty }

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

    var currentPageAnnotationsCount: Int {
        (pdfView?.currentPage ?? document?.page(at: currentPageIndex))?.annotations.count ?? 0
    }

    // MARK: - Carga de Documento

    func load(url: URL) {
        stopAutoScroll()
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
        isGrayscalePreview = false
        ocrExtractedText = ""
        ocrProgressText = ""

        guard let doc = PDFDocument(url: url) else {
            document = nil
            pageCount = 0
            currentPageIndex = 0
            currentPageSize = .zero
            outlineEntries = []
            annotationSummaries = []
            loadError = LocalizationManager.shared.text(
                es: "No se pudo abrir este archivo PDF.",
                en: "Could not open this PDF file."
            )
            return
        }

        document = doc
        pageCount = doc.pageCount
        currentPageIndex = 0
        splitRangeInput = doc.pageCount > 1 ? "1-\(min(3, doc.pageCount))" : "1"
        rebuildOutlineEntries()
        rebuildAnnotationSummaries()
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
        pdfView.onShapeRegionDrawn = { [weak self] mode, page, rect, startPt, endPt in
            self?.createDrawnShapeAnnotation(mode: mode, on: page, bounds: rect, startPoint: startPt, endPoint: endPt)
        }
        pdfView.onStickyNoteClicked = { [weak self] page, point in
            self?.placeStickyNote(at: point, on: page)
        }

        applyDocumentToViews()
    }

    private func applyDocumentToViews() {
        guard let pdfView, let doc = document else { return }
        if pdfView.document !== doc {
            pdfView.document = doc
            pdfView.autoScales = true
            pdfView.displayMode = displayMode.pdfDisplayMode
            pdfView.displaysAsBook = displaysAsBookCover
            pdfView.displaysPageBreaks = true
            pdfView.displayDirection = .vertical
        }
        applyReadingAndColorFilters()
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
            showFeedback(loc.text(es: "Arrastrá un rectángulo para copiar el área como imagen HD", en: "Drag a rectangle to capture the area as an HD image"))
        case .drawRectangle:
            showFeedback(loc.text(es: "Arrastrá sobre la página para dibujar un recuadro", en: "Drag on the page to draw a rectangle"))
        case .drawCircle:
            showFeedback(loc.text(es: "Arrastrá sobre la página para dibujar un círculo o elipse", en: "Drag on the page to draw a circle or ellipse"))
        case .drawLine:
            showFeedback(loc.text(es: "Arrastrá sobre la página para trazar una línea", en: "Drag on the page to draw a line"))
        case .drawArrow:
            showFeedback(loc.text(es: "Arrastrá sobre la página para trazar una flecha", en: "Drag on the page to draw an arrow"))
        case .drawRedact:
            showFeedback(loc.text(es: "Arrastrá sobre el área sensible que querés ocultar", en: "Drag over the sensitive area to redact"))
        case .placeStickyNote:
            showFeedback(loc.text(es: "Hacé clic en la página para colocar una nota adhesiva", en: "Click on the page to place a sticky note"))
        }
    }

    func setDisplayMode(_ mode: PDFDisplayModeOption) {
        displayMode = mode
        pdfView?.displayMode = mode.pdfDisplayMode
        if mode != .twoUp {
            displaysAsBookCover = false
            pdfView?.displaysAsBook = false
        } else {
            pdfView?.displaysAsBook = displaysAsBookCover
        }
        pdfView?.layoutDocumentView()
        syncStateFromPDFView()
        showFeedback(mode.localizedTitle)
    }

    func toggleBookCoverMode() {
        let loc = LocalizationManager.shared
        displaysAsBookCover.toggle()
        if displaysAsBookCover && displayMode != .twoUp {
            displayMode = .twoUp
            pdfView?.displayMode = .twoUpContinuous
        }
        pdfView?.displaysAsBook = displaysAsBookCover
        pdfView?.layoutDocumentView()
        syncStateFromPDFView()
        showFeedback(
            displaysAsBookCover
                ? loc.text(es: "Portada de libro (2 páginas) activada", en: "Two-Page Book Cover enabled")
                : loc.text(es: "Portada de libro desactivada", en: "Two-Page Book Cover disabled")
        )
    }

    func setReadingMode(_ mode: PDFReadingMode) {
        readingMode = mode
        applyReadingAndColorFilters()
        showFeedback(mode.localizedTitle)
    }

    func toggleGrayscalePreview() {
        let loc = LocalizationManager.shared
        isGrayscalePreview.toggle()
        applyReadingAndColorFilters()
        showFeedback(
            isGrayscalePreview
                ? loc.text(es: "Vista en escala de grises activada", en: "Grayscale print preview enabled")
                : loc.text(es: "Vista en color restaurada", en: "Color view restored")
        )
    }

    func applyReadingAndColorFilters() {
        guard let pdfView else { return }
        pdfView.wantsLayer = true
        pdfView.layerUsesCoreImageFilters = true

        var filters: [CIFilter] = []

        switch readingMode {
        case .normal:
            pdfView.backgroundColor = NSColor(calibratedWhite: 0.925, alpha: 1.0)
        case .night:
            pdfView.backgroundColor = NSColor(calibratedWhite: 0.13, alpha: 1.0)
            if let invert = CIFilter(name: "CIColorInvert") {
                filters.append(invert)
            }
            if let hue = CIFilter(name: "CIHueAdjust") {
                hue.setValue(Double.pi, forKey: kCIInputAngleKey)
                filters.append(hue)
            }
        case .sepia:
            pdfView.backgroundColor = NSColor(calibratedRed: 0.91, green: 0.86, blue: 0.76, alpha: 1.0)
            if let sepia = CIFilter(name: "CISepiaTone") {
                sepia.setValue(0.30, forKey: kCIInputIntensityKey)
                filters.append(sepia)
            }
        }

        if isGrayscalePreview, let mono = CIFilter(name: "CIPhotoEffectMono") {
            filters.append(mono)
        }

        pdfView.contentFilters = filters
    }

    func selectAnnotationColor(hex: String) {
        annotationColorHex = hex
        pdfView?.shapeBorderColor = annotationNSColor
    }

    func toggleSidebar(tab: PDFSidebarTab) {
        if showSidebar && sidebarTab == tab {
            showSidebar = false
        } else {
            sidebarTab = tab
            showSidebar = true
            if tab == .annotations {
                rebuildAnnotationSummaries()
            } else {
                rebuildOutlineEntries()
            }
        }
    }

    // MARK: - Navegación de Páginas, Índice y Resumen de Anotaciones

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

    func jumpToAnnotation(_ item: PDFAnnotationSummaryItem) {
        let dest = PDFDestination(page: item.page, at: CGPoint(x: item.annotation.bounds.minX, y: item.annotation.bounds.maxY + 24))
        pdfView?.go(to: dest)
        syncStateFromPDFView()
    }

    func deleteSingleAnnotation(_ item: PDFAnnotationSummaryItem) {
        let loc = LocalizationManager.shared
        item.page.removeAnnotation(item.annotation)
        recordEdit(.removeAnnotations(items: [(page: item.page, annotation: item.annotation)], labelES: "anotación eliminada", labelEN: "deleted annotation"))
        refreshCanvas()
        rebuildAnnotationSummaries()
        showFeedback(loc.text(es: "Anotación eliminada (⌘Z para deshacer)", en: "Annotation deleted (⌘Z to undo)"))
    }

    func clearAnnotations(scope: PDFClearAnnotationsScope) {
        let loc = LocalizationManager.shared
        guard let document else { return }

        var removed: [(page: PDFPage, annotation: PDFAnnotation)] = []
        switch scope {
        case .currentPage:
            if let page = pdfView?.currentPage ?? document.page(at: currentPageIndex) {
                for ann in page.annotations {
                    removed.append((page: page, annotation: ann))
                }
            }
        case .entireDocument:
            for idx in 0..<document.pageCount {
                guard let page = document.page(at: idx) else { continue }
                for ann in page.annotations {
                    removed.append((page: page, annotation: ann))
                }
            }
        }

        guard !removed.isEmpty else {
            showFeedback(loc.text(es: "No hay anotaciones para limpiar.", en: "No annotations to clear."))
            return
        }

        for entry in removed {
            entry.page.removeAnnotation(entry.annotation)
        }
        recordEdit(
            .removeAnnotations(
                items: removed,
                labelES: "limpieza de \(removed.count) anotaciones",
                labelEN: "clear \(removed.count) annotations"
            )
        )
        refreshCanvas()
        rebuildAnnotationSummaries()
        showFeedback(
            loc.text(
                es: "\(removed.count) anotaciones eliminadas (⌘Z para deshacer)",
                en: "Cleared \(removed.count) annotations (⌘Z to undo)"
            )
        )
    }

    func exportAnnotationsAsMarkdown() {
        let loc = LocalizationManager.shared
        rebuildAnnotationSummaries()
        guard !annotationSummaries.isEmpty else {
            showFeedback(
                loc.text(es: "Este PDF no tiene anotaciones para exportar.", en: "This PDF has no annotations to export."),
                isError: true
            )
            return
        }

        let title = fileURL?.deletingPathExtension().lastPathComponent ?? "Document"
        var lines: [String] = [
            "# \(loc.text(es: "Notas y Anotaciones", en: "Notes & Annotations")): \(title)",
            "",
            "> \(loc.text(es: "Total de anotaciones", en: "Total annotations")): \(annotationSummaries.count)",
            ""
        ]

        let grouped = Dictionary(grouping: annotationSummaries, by: { $0.pageIndex })
        for pageIdx in grouped.keys.sorted() {
            lines.append("## \(loc.text(es: "Página", en: "Page")) \(pageIdx + 1)")
            lines.append("")
            for item in grouped[pageIdx] ?? [] {
                let text = item.snippet.replacingOccurrences(of: "\n", with: " ")
                lines.append("- **\(item.typeLabel)**: \(text)")
            }
            lines.append("")
        }

        let markdown = lines.joined(separator: "\n")
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.plainText]
        panel.nameFieldStringValue = "\(title)_notes.md"
        panel.title = loc.text(es: "Exportar anotaciones como Markdown", en: "Export Annotations as Markdown")
        panel.directoryURL = fileURL?.deletingLastPathComponent()

        guard panel.runModal() == .OK, let destinationURL = panel.url else { return }

        do {
            try markdown.write(to: destinationURL, atomically: true, encoding: .utf8)
            showFeedback(
                loc.text(
                    es: "Notas exportadas en \(destinationURL.lastPathComponent)",
                    en: "Notes exported to \(destinationURL.lastPathComponent)"
                )
            )
        } catch {
            showFeedback(
                loc.text(
                    es: "No se pudieron exportar las notas: \(error.localizedDescription)",
                    en: "Could not export notes: \(error.localizedDescription)"
                ),
                isError: true
            )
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

    func rebuildAnnotationSummaries() {
        let loc = LocalizationManager.shared
        guard let doc = document else {
            annotationSummaries = []
            return
        }

        var items: [PDFAnnotationSummaryItem] = []
        var counter = 0

        for pageIndex in 0..<doc.pageCount {
            guard let page = doc.page(at: pageIndex) else { continue }
            for ann in page.annotations {
                counter += 1
                let (typeLabel, icon, tint) = describeAnnotation(ann, loc: loc)
                var snippet = (ann.contents ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                if snippet.isEmpty,
                   let underlying = page.selection(for: ann.bounds)?.string?.trimmingCharacters(in: .whitespacesAndNewlines),
                   !underlying.isEmpty {
                    snippet = underlying
                }
                if snippet.isEmpty {
                    snippet = loc.text(
                        es: "Área \(Int(ann.bounds.width.rounded()))×\(Int(ann.bounds.height.rounded())) pt",
                        en: "Region \(Int(ann.bounds.width.rounded()))×\(Int(ann.bounds.height.rounded())) pt"
                    )
                }
                items.append(
                    PDFAnnotationSummaryItem(
                        id: "\(pageIndex)-\(counter)-\(ObjectIdentifier(ann).hashValue)",
                        pageIndex: pageIndex,
                        page: page,
                        annotation: ann,
                        typeLabel: typeLabel,
                        systemImage: icon,
                        snippet: snippet,
                        tintColor: tint
                    )
                )
            }
        }

        annotationSummaries = items
    }

    private func describeAnnotation(_ ann: PDFAnnotation, loc: LocalizationManager) -> (String, String, Color) {
        if let img = ann as? PDFPastedImageAnnotation {
            return img.isSignature
                ? (loc.text(es: "Firma manuscrita", en: "Signature"), "signature", .blue)
                : (loc.text(es: "Imagen pegada", en: "Pasted Image"), "photo", .purple)
        }
        if ann is PDFWatermarkAnnotation {
            return (loc.text(es: "Marca de agua", en: "Watermark"), "drop.halffull", .red)
        }
        if ann is PDFStampAnnotation {
            return (loc.text(es: "Sello", en: "Stamp"), "checkmark.seal", .orange)
        }
        if ann.userName == "MacFileExplorer.PageNumber" {
            return (loc.text(es: "Numeración", en: "Page Number"), "number", .gray)
        }

        let rawType = (ann.type ?? "").lowercased()
        switch rawType {
        case "highlight":
            return (loc.text(es: "Resaltado", en: "Highlight"), "highlighter", .yellow)
        case "underline":
            return (loc.text(es: "Subrayado", en: "Underline"), "underline", .blue)
        case "strikeout":
            return (loc.text(es: "Tachado", en: "Strikethrough"), "strikethrough", .red)
        case "freetext":
            return (loc.text(es: "Nota de texto", en: "Text Note"), "note.text", .orange)
        case "text":
            return (loc.text(es: "Nota adhesiva", en: "Sticky Note"), "text.bubble.fill", .yellow)
        case "circle":
            return (loc.text(es: "Círculo / Elipse", en: "Circle / Ellipse"), "circle", .teal)
        case "line":
            let isArrow = (ann.endLineStyle == .openArrow || ann.endLineStyle == .closedArrow)
            return isArrow
                ? (loc.text(es: "Flecha", en: "Arrow"), "arrow.up.right", .indigo)
                : (loc.text(es: "Línea", en: "Line"), "line.diagonal", .indigo)
        case "square":
            if ann.interiorColor == .black && ann.color == .black {
                return (loc.text(es: "Censura", en: "Redaction"), "rectangle.fill", .primary)
            }
            return (loc.text(es: "Recuadro", en: "Rectangle"), "rectangle", .blue)
        case "link":
            return (loc.text(es: "Enlace", en: "Link"), "link", .blue)
        default:
            return (loc.text(es: "Anotación", en: "Annotation"), "tag", .secondary)
        }
    }

    // MARK: - Zoom Preciso (50%–250%, Tamaño Real 100%, Ajustar a Página, Ajustar al Ancho)

    func setZoom(percent: Int) {
        guard let pdfView else { return }
        let clamped = max(Self.minZoomPercent, min(Self.maxZoomPercent, percent))
        pdfView.autoScales = false
        pdfView.scaleFactor = CGFloat(clamped) / 100.0
        zoomPercent = clamped
    }

    func zoomActualSize() {
        setZoom(percent: 100)
        let loc = LocalizationManager.shared
        showFeedback(loc.text(es: "Tamaño real (100%)", en: "Actual Size (100%)"))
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

    // MARK: - Rotación Individual y por Lotes (Todas / Pares / Impares)

    func rotateCurrentPage(deltaDegrees: Int) {
        guard let page = pdfView?.currentPage ?? document?.page(at: currentPageIndex) else { return }
        let oldRot = page.rotation
        let newRot = ((oldRot + deltaDegrees) % 360 + 360) % 360
        page.rotation = newRot
        recordEdit(
            .rotatePages(
                changes: [(page: page, oldRotation: oldRot, newRotation: newRot)],
                labelES: "rotación de página",
                labelEN: "page rotation"
            )
        )
        pdfView?.layoutDocumentView()
        syncStateFromPDFView()

        let loc = LocalizationManager.shared
        let directionText = deltaDegrees < 0
            ? loc.text(es: "izquierda", en: "left")
            : loc.text(es: "derecha", en: "right")
        showFeedback(
            loc.text(
                es: "Página \(currentPageIndex + 1) rotada 90° a la \(directionText)",
                en: "Page \(currentPageIndex + 1) rotated 90° \(directionText)"
            )
        )
    }

    func batchRotatePages(deltaDegrees: Int, filter: (Int) -> Bool, labelES: String, labelEN: String) {
        let loc = LocalizationManager.shared
        guard let document else { return }

        var changes: [(page: PDFPage, oldRotation: Int, newRotation: Int)] = []
        for idx in 0..<document.pageCount where filter(idx) {
            guard let page = document.page(at: idx) else { continue }
            let oldRot = page.rotation
            let newRot = ((oldRot + deltaDegrees) % 360 + 360) % 360
            page.rotation = newRot
            changes.append((page: page, oldRotation: oldRot, newRotation: newRot))
        }

        guard !changes.isEmpty else {
            showFeedback(loc.text(es: "No hay páginas coincidentes para rotar.", en: "No matching pages to rotate."))
            return
        }

        recordEdit(.rotatePages(changes: changes, labelES: labelES, labelEN: labelEN))
        pdfView?.layoutDocumentView()
        thumbnailView?.pdfView = nil
        thumbnailView?.pdfView = pdfView
        syncStateFromPDFView()
        showFeedback(
            loc.text(
                es: "\(changes.count) páginas rotadas (\(labelES))",
                en: "Rotated \(changes.count) pages (\(labelEN))"
            )
        )
    }

    // MARK: - Recorte de Márgenes (CropBox Presets & Reset)

    func cropMargins(insetPoints: CGFloat, allPages: Bool) {
        let loc = LocalizationManager.shared
        guard let document else { return }

        let indices: [Int] = allPages ? Array(0..<document.pageCount) : [currentPageIndex]
        var changes: [(page: PDFPage, oldCrop: CGRect, newCrop: CGRect)] = []

        for idx in indices {
            guard let page = document.page(at: idx) else { continue }
            let oldCrop = page.bounds(for: .cropBox)
            let mediaBox = page.bounds(for: .mediaBox)
            let targetCrop: CGRect
            if insetPoints <= 0 {
                targetCrop = mediaBox
            } else {
                let candidate = oldCrop.insetBy(dx: insetPoints, dy: insetPoints)
                guard candidate.width >= 100, candidate.height >= 100 else { continue }
                targetCrop = candidate
            }
            if targetCrop != oldCrop {
                page.setBounds(targetCrop, for: .cropBox)
                changes.append((page: page, oldCrop: oldCrop, newCrop: targetCrop))
            }
        }

        guard !changes.isEmpty else {
            showFeedback(
                loc.text(
                    es: "No se pudo recortar más el margen (tamaño mínimo alcanzado).",
                    en: "Cannot crop margins further (minimum page size reached)."
                ),
                isError: true
            )
            return
        }

        let labelES = insetPoints <= 0 ? "restablecer márgenes" : "recorte de márgenes"
        let labelEN = insetPoints <= 0 ? "reset margins" : "crop margins"
        recordEdit(.cropPages(changes: changes, labelES: labelES, labelEN: labelEN))
        pdfView?.layoutDocumentView()
        thumbnailView?.pdfView = nil
        thumbnailView?.pdfView = pdfView
        syncStateFromPDFView()
        showFeedback(
            insetPoints <= 0
                ? loc.text(es: "Márgenes restablecidos en \(changes.count) pág.", en: "Reset margins on \(changes.count) page(s)")
                : loc.text(es: "Márgenes recortados en \(changes.count) pág.", en: "Cropped margins on \(changes.count) page(s)")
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
                    es: "Este PDF no contiene texto seleccionable (probá OCR o copiar como imagen).",
                    en: "This PDF has no selectable text (try OCR or copy as image)."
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

    // MARK: - Anotaciones (Marcado, Notas, Formas, Flechas, Adhesivas, Sellos, Marcas de Agua, Bates, Firma, Pegar)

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
        rebuildAnnotationSummaries()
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
        rebuildAnnotationSummaries()
        showFeedback(
            loc.text(
                es: "Nota agregada en pág. \(currentPageIndex + 1) (⌘S para guardar)",
                en: "Note added on page \(currentPageIndex + 1) (⌘S to save)"
            )
        )
    }

    func addStickyNoteOnCurrentPage(text rawText: String) {
        guard let page = pdfView?.currentPage ?? document?.page(at: currentPageIndex) else { return }
        let pageBounds = page.bounds(for: .cropBox)
        let offset = CGFloat(annotationPlacementCounter % 6) * 26.0
        annotationPlacementCounter += 1
        let pt = CGPoint(
            x: max(pageBounds.minX + 36, pageBounds.maxX - 72 - offset),
            y: max(pageBounds.minY + 36, pageBounds.maxY - 72 - offset)
        )
        placeStickyNote(at: pt, on: page, customText: rawText)
    }

    private func placeStickyNote(at point: CGPoint, on page: PDFPage, customText: String? = nil) {
        let loc = LocalizationManager.shared
        let text = (customText ?? draftStickyNoteText).trimmingCharacters(in: .whitespacesAndNewlines)
        let finalContents = text.isEmpty
            ? loc.text(es: "Comentario en página \(currentPageIndex + 1)", en: "Comment on page \(currentPageIndex + 1)")
            : text

        let rect = CGRect(x: point.x - 12, y: point.y - 12, width: 24, height: 24)
        let ann = PDFAnnotation(bounds: rect, forType: .text, withProperties: nil)
        ann.contents = finalContents
        ann.color = OfficeColorCodec.nsColor(fromHex: highlightColorHex) ?? NSColor.systemYellow
        ann.iconType = .note
        page.addAnnotation(ann)

        recordEdit(.addAnnotations(items: [(page: page, annotation: ann)], labelES: "nota adhesiva", labelEN: "sticky note"))
        setToolMode(.selectText)
        refreshCanvas()
        rebuildAnnotationSummaries()
        showFeedback(loc.text(es: "Nota adhesiva colocada en pág. \(currentPageIndex + 1)", en: "Sticky note placed on page \(currentPageIndex + 1)"))
    }

    func addStamp(_ preset: PDFStampPreset, useSelectedColor: Bool = false) {
        let loc = LocalizationManager.shared
        guard let page = pdfView?.currentPage ?? document?.page(at: currentPageIndex) else { return }

        let pageBounds = page.bounds(for: .cropBox)
        let text = preset.localizedStampText
        let stampFontSize = max(14, CGFloat(annotationFontSize) * 1.45)
        let font = PreviewFontResolver.resolveNSFont(
            familyName: annotationFontFamilyName,
            size: stampFontSize,
            weight: .bold
        )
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
        rebuildAnnotationSummaries()
        showFeedback(
            loc.text(
                es: "Sello «\(text)» agregado en pág. \(currentPageIndex + 1)",
                en: "“\(text)” stamp added on page \(currentPageIndex + 1)"
            )
        )
    }

    func applyWatermarkToAllPages() {
        let loc = LocalizationManager.shared
        guard let document else { return }
        let cleaned = watermarkText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleaned.isEmpty else { return }

        let font = PreviewFontResolver.resolveNSFont(
            familyName: annotationFontFamilyName,
            size: CGFloat(max(18, min(140, watermarkFontSize))),
            weight: .bold
        )
        let color = OfficeColorCodec.nsColor(fromHex: watermarkColorHex) ?? .systemRed

        var created: [(page: PDFPage, annotation: PDFAnnotation)] = []
        for idx in 0..<document.pageCount {
            guard let page = document.page(at: idx) else { continue }
            let cropBounds = page.bounds(for: .cropBox)
            let wm = PDFWatermarkAnnotation(
                bounds: cropBounds,
                text: cleaned,
                font: font,
                color: color,
                angleDegrees: watermarkAngle,
                opacity: watermarkOpacity
            )
            page.addAnnotation(wm)
            created.append((page: page, annotation: wm))
        }

        guard !created.isEmpty else { return }
        recordEdit(.addAnnotations(items: created, labelES: "marca de agua «\(cleaned)»", labelEN: "“\(cleaned)” watermark"))
        refreshCanvas()
        rebuildAnnotationSummaries()
        showFeedback(
            loc.text(
                es: "Marca de agua «\(cleaned)» aplicada en \(created.count) páginas",
                en: "Applied “\(cleaned)” watermark to \(created.count) pages"
            )
        )
    }

    func removeAllWatermarks() {
        let loc = LocalizationManager.shared
        guard let document else { return }
        var removed: [(page: PDFPage, annotation: PDFAnnotation)] = []
        for idx in 0..<document.pageCount {
            guard let page = document.page(at: idx) else { continue }
            for ann in page.annotations where ann is PDFWatermarkAnnotation || ann.userName == PDFWatermarkAnnotation.customUserName {
                page.removeAnnotation(ann)
                removed.append((page: page, annotation: ann))
            }
        }
        guard !removed.isEmpty else {
            showFeedback(loc.text(es: "No se encontraron marcas de agua para quitar.", en: "No watermarks found to remove."))
            return
        }
        recordEdit(.removeAnnotations(items: removed, labelES: "quitar marcas de agua", labelEN: "remove watermarks"))
        refreshCanvas()
        rebuildAnnotationSummaries()
        showFeedback(loc.text(es: "Marcas de agua eliminadas", en: "Removed watermarks"))
    }

    func applyPageNumbersOrBatesToAllPages() {
        let loc = LocalizationManager.shared
        guard let document, document.pageCount > 0 else { return }

        let total = document.pageCount
        let fontSize = CGFloat(max(8, min(28, annotationFontSize)))
        let font = PreviewFontResolver.resolveNSFont(
            familyName: annotationFontFamilyName,
            size: fontSize,
            weight: .medium
        )
        let color = annotationNSColor
        let digits = max(1, min(8, batesDigits))

        var created: [(page: PDFPage, annotation: PDFAnnotation)] = []

        for idx in 0..<total {
            guard let page = document.page(at: idx) else { continue }
            let box = page.bounds(for: .cropBox)
            let labelText: String
            switch pageNumberMode {
            case .pageXofY:
                labelText = loc.text(es: "Página \(idx + 1) de \(total)", en: "Page \(idx + 1) of \(total)")
            case .pageXOnly:
                labelText = "\(idx + 1)"
            case .batesStamp:
                let num = max(0, batesStartNumber) + idx
                let formatted = String(format: "%0\(digits)d", num)
                labelText = "\(batesPrefix)\(formatted)"
            }

            let measured = (labelText as NSString).size(withAttributes: [.font: font])
            let boxW = min(box.width - 36, max(72, ceil(measured.width) + 18))
            let boxH = max(18, ceil(measured.height) + 8)
            let marginX: CGFloat = 24
            let marginY: CGFloat = 18

            let xPos: CGFloat
            let alignment: NSTextAlignment
            switch pageNumberPosition {
            case .topLeft, .bottomLeft:
                xPos = box.minX + marginX
                alignment = .left
            case .topCenter, .bottomCenter:
                xPos = box.midX - boxW * 0.5
                alignment = .center
            case .topRight, .bottomRight:
                xPos = box.maxX - boxW - marginX
                alignment = .right
            }

            let yPos: CGFloat
            switch pageNumberPosition {
            case .topLeft, .topCenter, .topRight:
                yPos = box.maxY - boxH - marginY
            case .bottomLeft, .bottomCenter, .bottomRight:
                yPos = box.minY + marginY
            }

            let ann = PDFAnnotation(bounds: CGRect(x: xPos, y: yPos, width: boxW, height: boxH), forType: .freeText, withProperties: nil)
            ann.userName = "MacFileExplorer.PageNumber"
            ann.contents = labelText
            ann.font = font
            ann.fontColor = color
            ann.alignment = alignment
            ann.color = .clear
            let border = PDFBorder()
            border.lineWidth = 0
            ann.border = border

            page.addAnnotation(ann)
            created.append((page: page, annotation: ann))
        }

        guard !created.isEmpty else { return }
        let labelES = pageNumberMode == .batesStamp ? "numeración Bates" : "números de página"
        let labelEN = pageNumberMode == .batesStamp ? "Bates stamps" : "page numbers"
        recordEdit(.addAnnotations(items: created, labelES: labelES, labelEN: labelEN))
        refreshCanvas()
        rebuildAnnotationSummaries()
        showFeedback(
            loc.text(
                es: "Se aplicaron \(labelES) en \(created.count) páginas",
                en: "Applied \(labelEN) to \(created.count) pages"
            )
        )
    }

    func stampHandwrittenSignatureOnCurrentPage(canvasSize: CGSize) {
        let loc = LocalizationManager.shared
        guard let page = pdfView?.currentPage ?? document?.page(at: currentPageIndex) else { return }
        let nonEmptyStrokes = signatureStrokes.filter { $0.count >= 2 }
        guard !nonEmptyStrokes.isEmpty else {
            showFeedback(loc.text(es: "Dibujá tu firma primero.", en: "Draw your signature first."), isError: true)
            return
        }

        // Calcular bounding box ajustado de los trazos
        var minX = CGFloat.greatestFiniteMagnitude
        var minY = CGFloat.greatestFiniteMagnitude
        var maxX = CGFloat.leastNormalMagnitude
        var maxY = CGFloat.leastNormalMagnitude
        for stroke in nonEmptyStrokes {
            for pt in stroke {
                minX = min(minX, pt.x)
                minY = min(minY, pt.y)
                maxX = max(maxX, pt.x)
                maxY = max(maxY, pt.y)
            }
        }
        let pad: CGFloat = 10
        let contentW = max(36, (maxX - minX) + pad * 2)
        let contentH = max(24, (maxY - minY) + pad * 2)
        let scale: CGFloat = 3.0
        let pixelW = max(1, Int((contentW * scale).rounded()))
        let pixelH = max(1, Int((contentH * scale).rounded()))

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
        rep.size = NSSize(width: contentW, height: contentH)

        let inkColor = OfficeColorCodec.nsColor(fromHex: signatureInkHex) ?? .black
        NSGraphicsContext.saveGraphicsState()
        if let ctx = NSGraphicsContext(bitmapImageRep: rep) {
            NSGraphicsContext.current = ctx
            let cg = ctx.cgContext
            cg.setStrokeColor(inkColor.cgColor)
            cg.setLineWidth(signatureLineWidth)
            cg.setLineCap(.round)
            cg.setLineJoin(.round)

            for stroke in nonEmptyStrokes {
                guard let first = stroke.first else { continue }
                // SwiftUI canvas tiene Y hacia abajo; el bitmap CG tiene Y hacia arriba
                cg.beginPath()
                cg.move(to: CGPoint(x: first.x - minX + pad, y: contentH - (first.y - minY + pad)))
                for pt in stroke.dropFirst() {
                    cg.addLine(to: CGPoint(x: pt.x - minX + pad, y: contentH - (pt.y - minY + pad)))
                }
                cg.strokePath()
            }
        }
        NSGraphicsContext.restoreGraphicsState()

        let image = NSImage(size: NSSize(width: contentW, height: contentH))
        image.addRepresentation(rep)

        let pageBounds = page.bounds(for: .cropBox)
        let targetW = min(pageBounds.width * 0.38, max(120, contentW * 0.72))
        let targetH = max(36, targetW * (contentH / contentW))
        let offset = CGFloat(annotationPlacementCounter % 5) * 18.0
        annotationPlacementCounter += 1

        let rect = CGRect(
            x: max(pageBounds.minX + 32, pageBounds.maxX - targetW - 44 - offset),
            y: pageBounds.minY + 56 + offset,
            width: targetW,
            height: targetH
        )
        let sigAnn = PDFPastedImageAnnotation(bounds: rect, image: image, isSignature: true)
        page.addAnnotation(sigAnn)
        recordEdit(.addAnnotations(items: [(page: page, annotation: sigAnn)], labelES: "firma manuscrita", labelEN: "handwritten signature"))
        refreshCanvas()
        rebuildAnnotationSummaries()
        showFeedback(
            loc.text(
                es: "Firma estampada en pág. \(currentPageIndex + 1) (⌘S para guardar)",
                en: "Signature stamped on page \(currentPageIndex + 1) (⌘S to save)"
            )
        )
    }

    private func createDrawnShapeAnnotation(
        mode: PDFPreviewToolMode,
        on page: PDFPage,
        bounds: CGRect,
        startPoint: CGPoint,
        endPoint: CGPoint
    ) {
        let loc = LocalizationManager.shared
        let border = PDFBorder()

        switch mode {
        case .drawRedact:
            let ann = PDFAnnotation(bounds: bounds, forType: .square, withProperties: nil)
            ann.color = NSColor.black
            ann.interiorColor = NSColor.black
            ann.userName = "MFE_REDACTION_BOX"
            border.lineWidth = 1.0
            ann.border = border
            page.addAnnotation(ann)
            recordEdit(.addAnnotations(items: [(page: page, annotation: ann)], labelES: "recuadro de censura", labelEN: "redaction box"))
            showFeedback(loc.text(es: "Censura marcada en pág. \(currentPageIndex + 1). Al guardar o aplicar censura permanente se eliminará el texto oculto.", en: "Redaction box added on page \(currentPageIndex + 1). Saving or applying permanent redaction strips underlying text."))

        case .drawRectangle:
            let ann = PDFAnnotation(bounds: bounds, forType: .square, withProperties: nil)
            ann.color = annotationNSColor
            ann.interiorColor = annotationNSColor.withAlphaComponent(0.08)
            border.lineWidth = 2.0
            ann.border = border
            page.addAnnotation(ann)
            recordEdit(.addAnnotations(items: [(page: page, annotation: ann)], labelES: "recuadro", labelEN: "rectangle"))
            showFeedback(loc.text(es: "Recuadro agregado en pág. \(currentPageIndex + 1)", en: "Rectangle added on page \(currentPageIndex + 1)"))

        case .drawCircle:
            let ann = PDFAnnotation(bounds: bounds, forType: .circle, withProperties: nil)
            ann.color = annotationNSColor
            ann.interiorColor = annotationNSColor.withAlphaComponent(0.08)
            border.lineWidth = 2.0
            ann.border = border
            page.addAnnotation(ann)
            recordEdit(.addAnnotations(items: [(page: page, annotation: ann)], labelES: "círculo/elipse", labelEN: "circle/ellipse"))
            showFeedback(loc.text(es: "Elipse agregada en pág. \(currentPageIndex + 1)", en: "Ellipse added on page \(currentPageIndex + 1)"))

        case .drawLine, .drawArrow:
            let pad: CGFloat = 12
            let lineBounds = CGRect(
                x: min(startPoint.x, endPoint.x) - pad,
                y: min(startPoint.y, endPoint.y) - pad,
                width: abs(endPoint.x - startPoint.x) + pad * 2,
                height: abs(endPoint.y - startPoint.y) + pad * 2
            )
            let ann = PDFAnnotation(bounds: lineBounds, forType: .line, withProperties: nil)
            ann.startPoint = CGPoint(x: startPoint.x - lineBounds.minX, y: startPoint.y - lineBounds.minY)
            ann.endPoint = CGPoint(x: endPoint.x - lineBounds.minX, y: endPoint.y - lineBounds.minY)
            ann.startLineStyle = .none
            ann.endLineStyle = (mode == .drawArrow) ? .openArrow : .none
            ann.color = annotationNSColor
            border.lineWidth = 2.2
            ann.border = border
            page.addAnnotation(ann)
            let labelES = (mode == .drawArrow) ? "flecha" : "línea"
            let labelEN = (mode == .drawArrow) ? "arrow" : "line"
            recordEdit(.addAnnotations(items: [(page: page, annotation: ann)], labelES: labelES, labelEN: labelEN))
            showFeedback(
                loc.text(
                    es: "\(mode == .drawArrow ? "Flecha" : "Línea") agregada en pág. \(currentPageIndex + 1)",
                    en: "\(mode == .drawArrow ? "Arrow" : "Line") added on page \(currentPageIndex + 1)"
                )
            )

        default:
            break
        }

        setToolMode(.selectText)
        refreshCanvas()
        rebuildAnnotationSummaries()
    }

    func pasteFromClipboardIntoCurrentPage() {
        let loc = LocalizationManager.shared
        guard let page = pdfView?.currentPage ?? document?.page(at: currentPageIndex) else { return }
        let pb = NSPasteboard.general
        let pageBounds = page.bounds(for: .cropBox)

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
            rebuildAnnotationSummaries()
            showFeedback(
                loc.text(
                    es: "Imagen pegada en pág. \(currentPageIndex + 1) (⌘S para guardar)",
                    en: "Image pasted on page \(currentPageIndex + 1) (⌘S to save)"
                )
            )
            return
        }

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
            rebuildAnnotationSummaries()
            showFeedback(
                loc.text(
                    es: "Texto pegado (\(rawText.count) car.) en pág. \(currentPageIndex + 1)",
                    en: "Text pasted (\(rawText.count) chars) on page \(currentPageIndex + 1)"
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
        let font = PreviewFontResolver.resolveNSFont(
            familyName: annotationFontFamilyName,
            size: CGFloat(annotationFontSize),
            weight: .regular
        )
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

    // MARK: - Gestión y Reordenación de Páginas (Mover, Invertir, Unir PDF, Dividir Rango, Aplanar)

    func moveCurrentPage(offset: Int) {
        let loc = LocalizationManager.shared
        guard let document, document.pageCount > 1 else { return }
        let fromIdx = currentPageIndex
        let toIdx = fromIdx + offset
        guard toIdx >= 0, toIdx < document.pageCount else { return }

        document.exchangePage(at: fromIdx, withPageAt: toIdx)
        recordEdit(.movePage(fromIndex: fromIdx, toIndex: toIdx))
        refreshStructureAndGo(toPageIndex: toIdx)
        showFeedback(
            loc.text(
                es: "Página movida a la posición \(toIdx + 1)",
                en: "Moved page to position \(toIdx + 1)"
            )
        )
    }

    func reverseAllPagesOrder() {
        let loc = LocalizationManager.shared
        guard let document, document.pageCount > 1 else { return }
        reversePagesInPlace(document)
        recordEdit(.reversePages)
        let newIdx = max(0, document.pageCount - 1 - currentPageIndex)
        refreshStructureAndGo(toPageIndex: newIdx)
        showFeedback(
            loc.text(
                es: "Orden de las \(document.pageCount) páginas invertido",
                en: "Reversed order of all \(document.pageCount) pages"
            )
        )
    }

    private func reversePagesInPlace(_ document: PDFDocument) {
        let count = document.pageCount
        guard count > 1 else { return }
        for i in 0..<(count / 2) {
            document.exchangePage(at: i, withPageAt: count - 1 - i)
        }
    }

    func mergeAnotherPDF(at position: PDFMergePosition) {
        let loc = LocalizationManager.shared
        guard let document else { return }

        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.pdf]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.title = loc.text(es: "Seleccionar PDF para unir / insertar", en: "Choose PDF to Merge / Insert")
        panel.directoryURL = fileURL?.deletingLastPathComponent()

        guard panel.runModal() == .OK, let externalURL = panel.url else { return }
        guard let externalDoc = PDFDocument(url: externalURL),
              externalDoc.pageCount > 0,
              let externalData = externalDoc.dataRepresentation(),
              let cleanCopy = PDFDocument(data: externalData) else {
            showFeedback(
                loc.text(es: "No se pudo leer el PDF seleccionado.", en: "Could not read the selected PDF."),
                isError: true
            )
            return
        }

        let startIndex: Int
        switch position {
        case .beforeCurrent:
            startIndex = max(0, min(document.pageCount, currentPageIndex))
        case .afterCurrent:
            startIndex = max(0, min(document.pageCount, currentPageIndex + 1))
        case .atEnd:
            startIndex = document.pageCount
        }

        var insertedPages: [PDFPage] = []
        for idx in 0..<cleanCopy.pageCount {
            if let page = cleanCopy.page(at: idx) {
                insertedPages.append(page)
            }
        }
        guard !insertedPages.isEmpty else { return }

        for (offset, page) in insertedPages.enumerated() {
            document.insert(page, at: startIndex + offset)
        }

        recordEdit(
            .insertPages(
                pages: insertedPages,
                startIndex: startIndex,
                labelES: "unir PDF (\(insertedPages.count) págs.)",
                labelEN: "merge PDF (\(insertedPages.count) pages)"
            )
        )
        refreshStructureAndGo(toPageIndex: startIndex)
        showFeedback(
            loc.text(
                es: "Insertadas \(insertedPages.count) páginas de \(externalURL.lastPathComponent)",
                en: "Inserted \(insertedPages.count) pages from \(externalURL.lastPathComponent)"
            )
        )
    }

    func parsePageRangeIndices(_ raw: String) -> [Int] {
        guard pageCount > 0 else { return [] }
        var result: [Int] = []
        var seen = Set<Int>()
        let parts = raw.split(separator: ",")

        for part in parts {
            let token = part.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !token.isEmpty else { continue }
            if token.contains("-") {
                let bounds = token.split(separator: "-").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                if bounds.count == 2, let a = Int(bounds[0]), let b = Int(bounds[1]) {
                    let lo = max(1, min(pageCount, min(a, b)))
                    let hi = max(1, min(pageCount, max(a, b)))
                    let sequence: [Int] = a <= b ? Array(lo...hi) : Array((lo...hi).reversed())
                    for p in sequence {
                        let idx = p - 1
                        if seen.insert(idx).inserted {
                            result.append(idx)
                        }
                    }
                }
            } else if let single = Int(token), single >= 1, single <= pageCount {
                let idx = single - 1
                if seen.insert(idx).inserted {
                    result.append(idx)
                }
            }
        }
        return result
    }

    func splitAndExtractPageRange() {
        let loc = LocalizationManager.shared
        guard let document else { return }
        let indices = parsePageRangeIndices(splitRangeInput)
        guard !indices.isEmpty else {
            showFeedback(
                loc.text(
                    es: "Rango inválido. Usá el formato ej: 1-3, 5 (máx. \(pageCount)).",
                    en: "Invalid page range. Use format e.g. 1-3, 5 (max \(pageCount))."
                ),
                isError: true
            )
            return
        }

        guard let fullData = buildExportPDFData(from: document),
              let sourceDoc = PDFDocument(data: fullData) else {
            showFeedback(loc.text(es: "No se pudo preparar el documento.", en: "Could not prepare document."), isError: true)
            return
        }

        let extractedDoc = PDFDocument()
        for (destIdx, srcIdx) in indices.enumerated() {
            if let page = sourceDoc.page(at: srcIdx) {
                extractedDoc.insert(page, at: destIdx)
            }
        }
        guard let outData = extractedDoc.dataRepresentation() else { return }

        let baseName = fileURL?.deletingPathExtension().lastPathComponent ?? "Document"
        let safeTag = splitRangeInput
            .replacingOccurrences(of: " ", with: "")
            .replacingOccurrences(of: ",", with: "_")
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.pdf]
        panel.nameFieldStringValue = "\(baseName)_pages_\(safeTag).pdf"
        panel.title = loc.text(es: "Extraer rango de páginas a PDF", en: "Extract Page Range to PDF")
        panel.directoryURL = fileURL?.deletingLastPathComponent()

        guard panel.runModal() == .OK, let destinationURL = panel.url else { return }

        do {
            try outData.write(to: destinationURL, options: .atomic)
            showFeedback(
                loc.text(
                    es: "Extraídas \(indices.count) páginas en \(destinationURL.lastPathComponent)",
                    en: "Extracted \(indices.count) pages to \(destinationURL.lastPathComponent)"
                )
            )
        } catch {
            showFeedback(
                loc.text(
                    es: "Error al guardar el rango: \(error.localizedDescription)",
                    en: "Could not save extracted range: \(error.localizedDescription)"
                ),
                isError: true
            )
        }
    }

    func flattenAllAnnotations() {
        let loc = LocalizationManager.shared
        guard let document, document.pageCount > 0 else { return }

        var oldPages: [PDFPage] = []
        var flattenedPages: [PDFPage] = []

        for idx in 0..<document.pageCount {
            guard let page = document.page(at: idx) else { continue }
            oldPages.append(page)

            var mediaBox = page.bounds(for: .mediaBox)
            let cropBox = page.bounds(for: .cropBox)
            let pdfData = NSMutableData()
            guard mediaBox.width > 0, mediaBox.height > 0,
                  let consumer = CGDataConsumer(data: pdfData as CFMutableData),
                  let ctx = CGContext(consumer: consumer, mediaBox: &mediaBox, nil) else {
                flattenedPages.append(page)
                continue
            }

            var pageInfo: [CFString: Any] = [
                kCGPDFContextMediaBox: Data(bytes: &mediaBox, count: MemoryLayout<CGRect>.size)
            ]
            if cropBox != mediaBox {
                var cropCopy = cropBox
                pageInfo[kCGPDFContextCropBox] = Data(bytes: &cropCopy, count: MemoryLayout<CGRect>.size)
            }

            ctx.beginPDFPage(pageInfo as CFDictionary)
            // Dibuja el contenido real de la página + TODAS las anotaciones (nativas y personalizadas)
            page.draw(with: .mediaBox, to: ctx)
            ctx.endPDFPage()
            ctx.closePDF()

            if let flatDoc = PDFDocument(data: pdfData as Data),
               let flatPage = flatDoc.page(at: 0) {
                flatPage.rotation = page.rotation
                flattenedPages.append(flatPage)
            } else {
                flattenedPages.append(page)
            }
        }

        replaceDocumentPages(with: flattenedPages)
        recordEdit(
            .replaceAllPages(
                oldPages: oldPages,
                newPages: flattenedPages,
                labelES: "aplanar anotaciones",
                labelEN: "flatten annotations"
            )
        )
        refreshStructureAndGo(toPageIndex: min(currentPageIndex, max(0, flattenedPages.count - 1)))
        showFeedback(
            loc.text(
                es: "Todas las anotaciones fueron aplanadas en \(flattenedPages.count) páginas (⌘S para guardar)",
                en: "Flattened all annotations across \(flattenedPages.count) pages (⌘S to save)"
            )
        )
    }

    private func replaceDocumentPages(with pages: [PDFPage]) {
        guard let document else { return }
        while document.pageCount > 0 {
            document.removePage(at: document.pageCount - 1)
        }
        for (idx, page) in pages.enumerated() {
            document.insert(page, at: idx)
        }
    }

    func insertBlankPageAfterCurrent() {
        let loc = LocalizationManager.shared
        guard let document else { return }

        let referenceSize = (pdfView?.currentPage ?? document.page(at: currentPageIndex))?
            .bounds(for: .mediaBox).size ?? CGSize(width: 612, height: 792)
        guard let blankPage = createBlankPDFPage(size: referenceSize) else { return }

        let insertIndex = min(document.pageCount, currentPageIndex + 1)
        document.insert(blankPage, at: insertIndex)
        recordEdit(.insertPages(pages: [blankPage], startIndex: insertIndex, labelES: "página en blanco", labelEN: "blank page"))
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
        recordEdit(.insertPages(pages: [duplicatedPage], startIndex: insertIndex, labelES: "página duplicada", labelEN: "duplicated page"))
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

    // MARK: - Deshacer / Rehacer Unificado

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
            rebuildAnnotationSummaries()

        case let .removeAnnotations(items, _, _):
            for entry in items {
                entry.page.addAnnotation(entry.annotation)
            }
            refreshCanvas()
            rebuildAnnotationSummaries()

        case let .rotatePages(changes, _, _):
            for entry in changes {
                entry.page.rotation = entry.oldRotation
            }
            pdfView?.layoutDocumentView()
            thumbnailView?.pdfView = nil
            thumbnailView?.pdfView = pdfView
            syncStateFromPDFView()

        case let .cropPages(changes, _, _):
            for entry in changes {
                entry.page.setBounds(entry.oldCrop, for: .cropBox)
            }
            pdfView?.layoutDocumentView()
            thumbnailView?.pdfView = nil
            thumbnailView?.pdfView = pdfView
            syncStateFromPDFView()

        case let .insertPages(pages, startIndex, _, _):
            if let document {
                for offset in (0..<pages.count).reversed() {
                    let idx = startIndex + offset
                    if idx >= 0, idx < document.pageCount {
                        document.removePage(at: idx)
                    }
                }
                refreshStructureAndGo(toPageIndex: max(0, min(document.pageCount - 1, startIndex - 1)))
            }

        case let .deletePage(page, index):
            if let document {
                let targetIdx = max(0, min(document.pageCount, index))
                document.insert(page, at: targetIdx)
                refreshStructureAndGo(toPageIndex: targetIdx)
            }

        case let .movePage(fromIndex, toIndex):
            if let document, fromIndex < document.pageCount, toIndex < document.pageCount {
                document.exchangePage(at: toIndex, withPageAt: fromIndex)
                refreshStructureAndGo(toPageIndex: fromIndex)
            }

        case .reversePages:
            if let document {
                reversePagesInPlace(document)
                refreshStructureAndGo(toPageIndex: max(0, document.pageCount - 1 - currentPageIndex))
            }

        case let .replaceAllPages(oldPages, _, _, _):
            replaceDocumentPages(with: oldPages)
            refreshStructureAndGo(toPageIndex: min(currentPageIndex, max(0, oldPages.count - 1)))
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
            rebuildAnnotationSummaries()

        case let .removeAnnotations(items, _, _):
            for entry in items.reversed() {
                entry.page.removeAnnotation(entry.annotation)
            }
            refreshCanvas()
            rebuildAnnotationSummaries()

        case let .rotatePages(changes, _, _):
            for entry in changes {
                entry.page.rotation = entry.newRotation
            }
            pdfView?.layoutDocumentView()
            thumbnailView?.pdfView = nil
            thumbnailView?.pdfView = pdfView
            syncStateFromPDFView()

        case let .cropPages(changes, _, _):
            for entry in changes {
                entry.page.setBounds(entry.newCrop, for: .cropBox)
            }
            pdfView?.layoutDocumentView()
            thumbnailView?.pdfView = nil
            thumbnailView?.pdfView = pdfView
            syncStateFromPDFView()

        case let .insertPages(pages, startIndex, _, _):
            if let document {
                for (offset, page) in pages.enumerated() {
                    let targetIdx = max(0, min(document.pageCount, startIndex + offset))
                    document.insert(page, at: targetIdx)
                }
                refreshStructureAndGo(toPageIndex: min(document.pageCount - 1, startIndex))
            }

        case let .deletePage(_, index):
            if let document, index >= 0, index < document.pageCount {
                document.removePage(at: index)
                refreshStructureAndGo(toPageIndex: max(0, min(document.pageCount - 1, index)))
            }

        case let .movePage(fromIndex, toIndex):
            if let document, fromIndex < document.pageCount, toIndex < document.pageCount {
                document.exchangePage(at: fromIndex, withPageAt: toIndex)
                refreshStructureAndGo(toPageIndex: toIndex)
            }

        case .reversePages:
            if let document {
                reversePagesInPlace(document)
                refreshStructureAndGo(toPageIndex: max(0, document.pageCount - 1 - currentPageIndex))
            }

        case let .replaceAllPages(_, newPages, _, _):
            replaceDocumentPages(with: newPages)
            refreshStructureAndGo(toPageIndex: min(currentPageIndex, max(0, newPages.count - 1)))
        }

        undoStack.append(action)
        updateDirtyFlag()
        showFeedback(loc.text(es: "Rehecho: \(action.localizedLabel)", en: "Redid: \(action.localizedLabel)"))
    }

    // MARK: - Guardado Seguro, Comprimido y Encriptado (sin mutar el documento vivo)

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
            showFeedback(loc.text(es: "No se pudo serializar el PDF.", en: "Could not serialize PDF."), isError: true)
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

    func saveCompressedPDF() {
        let loc = LocalizationManager.shared
        guard let document, document.pageCount > 0 else { return }

        let baseName = fileURL?.deletingPathExtension().lastPathComponent ?? "Document"
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.pdf]
        panel.nameFieldStringValue = "\(baseName)_compressed.pdf"
        panel.title = loc.text(es: "Guardar PDF comprimido…", en: "Save Compressed PDF…")
        panel.directoryURL = fileURL?.deletingLastPathComponent()

        guard panel.runModal() == .OK, let destinationURL = panel.url else { return }

        let scale = CGFloat(max(72, min(220, compressDPI)) / 72.0)
        let quality = max(0.25, min(0.95, compressJPEGQuality))
        let pdfData = NSMutableData()
        guard let consumer = CGDataConsumer(data: pdfData as CFMutableData),
              let firstPage = document.page(at: 0) else { return }

        var initialBox = firstPage.bounds(for: .cropBox)
        guard let ctx = CGContext(consumer: consumer, mediaBox: &initialBox, nil) else { return }

        for idx in 0..<document.pageCount {
            guard let page = document.page(at: idx) else { continue }
            let crop = page.bounds(for: .cropBox)
            let isSideways = (page.rotation == 90 || page.rotation == 270)
            let outW = isSideways ? crop.height : crop.width
            let outH = isSideways ? crop.width : crop.height
            guard outW > 0, outH > 0 else { continue }

            guard let rendered = renderPageToImage(page, scale: scale),
                  let tiff = rendered.tiffRepresentation,
                  let rep = NSBitmapImageRep(data: tiff),
                  let jpegData = rep.representation(using: .jpeg, properties: [.compressionFactor: NSNumber(value: quality)]),
                  let jpegImg = NSImage(data: jpegData)?.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
                continue
            }

            var pageBox = CGRect(x: 0, y: 0, width: outW, height: outH)
            let pageInfo: [CFString: Any] = [
                kCGPDFContextMediaBox: Data(bytes: &pageBox, count: MemoryLayout<CGRect>.size)
            ]
            ctx.beginPDFPage(pageInfo as CFDictionary)
            ctx.interpolationQuality = .high
            ctx.draw(jpegImg, in: pageBox)
            ctx.endPDFPage()
        }
        ctx.closePDF()

        let finalData = pdfData as Data
        do {
            try finalData.write(to: destinationURL, options: .atomic)
            let origSize = fileSizeBytes > 0 ? fileSizeBytes : Int64(document.dataRepresentation()?.count ?? finalData.count)
            let newSize = Int64(finalData.count)
            let origText = ByteCountFormatter.string(fromByteCount: origSize, countStyle: .file)
            let newText = ByteCountFormatter.string(fromByteCount: newSize, countStyle: .file)
            let pctDelta = origSize > 0 ? Int(((Double(origSize - newSize) / Double(origSize)) * 100.0).rounded()) : 0
            let deltaLabel = pctDelta >= 0 ? "-\(pctDelta)%" : "+\(abs(pctDelta))%"
            showFeedback(
                loc.text(
                    es: "Comprimido: \(origText) → \(newText) (\(deltaLabel))",
                    en: "Compressed: \(origText) → \(newText) (\(deltaLabel))"
                )
            )
        } catch {
            showFeedback(
                loc.text(
                    es: "Error al guardar PDF comprimido: \(error.localizedDescription)",
                    en: "Could not save compressed PDF: \(error.localizedDescription)"
                ),
                isError: true
            )
        }
    }

    func saveEncryptedPDF() -> Bool {
        let loc = LocalizationManager.shared
        guard let document else { return false }

        let userPwd = encryptUserPassword
        let confirmPwd = encryptConfirmPassword
        let ownerPwd = encryptOwnerPassword.isEmpty ? userPwd : encryptOwnerPassword

        guard !userPwd.isEmpty else {
            showFeedback(loc.text(es: "Ingresá una contraseña de apertura.", en: "Enter a password to protect the PDF."), isError: true)
            return false
        }
        guard userPwd == confirmPwd else {
            showFeedback(loc.text(es: "Las contraseñas no coinciden.", en: "Passwords do not match."), isError: true)
            return false
        }

        guard let exportData = buildExportPDFData(from: document),
              let exportDoc = PDFDocument(data: exportData) else {
            showFeedback(loc.text(es: "No se pudo preparar el PDF para encriptar.", en: "Could not prepare PDF for encryption."), isError: true)
            return false
        }

        let baseName = fileURL?.deletingPathExtension().lastPathComponent ?? "Document"
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.pdf]
        panel.nameFieldStringValue = "\(baseName)_protected.pdf"
        panel.title = loc.text(es: "Guardar PDF protegido con contraseña…", en: "Save Password-Protected PDF…")
        panel.directoryURL = fileURL?.deletingLastPathComponent()

        guard panel.runModal() == .OK, let destinationURL = panel.url else { return false }

        let options: [PDFDocumentWriteOption: Any] = [
            .userPasswordOption: userPwd,
            .ownerPasswordOption: ownerPwd
        ]

        if exportDoc.write(to: destinationURL, withOptions: options) {
            encryptUserPassword = ""
            encryptOwnerPassword = ""
            encryptConfirmPassword = ""
            showFeedback(
                loc.text(
                    es: "PDF encriptado guardado en \(destinationURL.lastPathComponent)",
                    en: "Encrypted PDF saved to \(destinationURL.lastPathComponent)"
                )
            )
            return true
        } else {
            showFeedback(
                loc.text(es: "No se pudo guardar el PDF encriptado.", en: "Could not save encrypted PDF."),
                isError: true
            )
            return false
        }
    }

    func exportGrayscalePDF() {
        let loc = LocalizationManager.shared
        guard let document, document.pageCount > 0 else { return }

        let baseName = fileURL?.deletingPathExtension().lastPathComponent ?? "Document"
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.pdf]
        panel.nameFieldStringValue = "\(baseName)_grayscale.pdf"
        panel.title = loc.text(es: "Exportar PDF en escala de grises…", en: "Export Grayscale PDF…")
        panel.directoryURL = fileURL?.deletingLastPathComponent()

        guard panel.runModal() == .OK, let destinationURL = panel.url else { return }

        let scale: CGFloat = 2.0
        let graySpace = CGColorSpaceCreateDeviceGray()
        let pdfData = NSMutableData()
        guard let consumer = CGDataConsumer(data: pdfData as CFMutableData),
              let firstPage = document.page(at: 0) else { return }
        var initBox = firstPage.bounds(for: .cropBox)
        guard let pdfCtx = CGContext(consumer: consumer, mediaBox: &initBox, nil) else { return }

        for idx in 0..<document.pageCount {
            guard let page = document.page(at: idx) else { continue }
            let crop = page.bounds(for: .cropBox)
            let isSideways = (page.rotation == 90 || page.rotation == 270)
            let outW = isSideways ? crop.height : crop.width
            let outH = isSideways ? crop.width : crop.height
            guard outW > 0, outH > 0 else { continue }

            let pixelW = max(1, Int((outW * scale).rounded()))
            let pixelH = max(1, Int((outH * scale).rounded()))

            guard let rendered = renderPageToImage(page, scale: scale),
                  let colorCG = rendered.cgImage(forProposedRect: nil, context: nil, hints: nil),
                  let grayCtx = CGContext(
                    data: nil,
                    width: pixelW,
                    height: pixelH,
                    bitsPerComponent: 8,
                    bytesPerRow: 0,
                    space: graySpace,
                    bitmapInfo: CGImageAlphaInfo.none.rawValue
                  ) else {
                continue
            }

            grayCtx.setFillColor(gray: 1.0, alpha: 1.0)
            grayCtx.fill(CGRect(x: 0, y: 0, width: pixelW, height: pixelH))
            grayCtx.interpolationQuality = .high
            grayCtx.draw(colorCG, in: CGRect(x: 0, y: 0, width: pixelW, height: pixelH))

            guard let grayImage = grayCtx.makeImage() else { continue }
            var pageBox = CGRect(x: 0, y: 0, width: outW, height: outH)
            let pageInfo: [CFString: Any] = [
                kCGPDFContextMediaBox: Data(bytes: &pageBox, count: MemoryLayout<CGRect>.size)
            ]
            pdfCtx.beginPDFPage(pageInfo as CFDictionary)
            pdfCtx.interpolationQuality = .high
            pdfCtx.draw(grayImage, in: pageBox)
            pdfCtx.endPDFPage()
        }
        pdfCtx.closePDF()

        do {
            try (pdfData as Data).write(to: destinationURL, options: .atomic)
            showFeedback(
                loc.text(
                    es: "PDF en escala de grises guardado en \(destinationURL.lastPathComponent)",
                    en: "Grayscale PDF saved to \(destinationURL.lastPathComponent)"
                )
            )
        } catch {
            showFeedback(
                loc.text(
                    es: "No se pudo exportar en escala de grises: \(error.localizedDescription)",
                    en: "Could not export grayscale PDF: \(error.localizedDescription)"
                ),
                isError: true
            )
        }
    }

    /// Genera los bytes finales del PDF consolidando las anotaciones personalizadas (imágenes, firmas, sellos y marcas de agua)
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
            let customWatermarks = livePage.annotations.compactMap { $0 as? PDFWatermarkAnnotation }
            let redactions = livePage.annotations.filter { $0.userName == "MFE_REDACTION_BOX" }

            if !redactions.isEmpty {
                if let flattened = flattenRedactedPage(
                    livePage: livePage,
                    redactions: redactions,
                    customImages: customImages,
                    customStamps: customStamps,
                    customWatermarks: customWatermarks
                ) {
                    exportDoc.insert(flattened, at: pageIndex)
                    exportDoc.removePage(at: pageIndex + 1)
                }
                continue
            }

            guard !customImages.isEmpty || !customStamps.isEmpty || !customWatermarks.isEmpty else { continue }

            guard let bakedPage = bakeCustomAnnotations(
                livePage: livePage,
                exportPage: exportPage,
                customImages: customImages,
                customStamps: customStamps,
                customWatermarks: customWatermarks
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
        customStamps: [PDFStampAnnotation],
        customWatermarks: [PDFWatermarkAnnotation]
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
        for wmAnn in customWatermarks {
            wmAnn.drawArtwork(in: pdfContext)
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
               ann.userName == PDFPastedImageAnnotation.signatureUserName ||
               ann.userName == PDFStampAnnotation.customUserName ||
               ann.userName == PDFWatermarkAnnotation.customUserName ||
               ann.userName == "MFE_REDACTION_BOX" {
                continue
            }
            bakedPage.addAnnotation(ann)
        }
        return bakedPage
    }

    /// Aplana permanentemente una página con recuadros de censura (#36) rasterizándola para destruir el texto subyacente.
    private func flattenRedactedPage(
        livePage: PDFPage,
        redactions: [PDFAnnotation],
        customImages: [PDFPastedImageAnnotation],
        customStamps: [PDFStampAnnotation],
        customWatermarks: [PDFWatermarkAnnotation]
    ) -> PDFPage? {
        let mediaBox = livePage.bounds(for: .mediaBox)
        guard mediaBox.width > 0, mediaBox.height > 0 else { return nil }
        let scale: CGFloat = 2.0
        let pixelWidth = max(1, Int((mediaBox.width * scale).rounded()))
        let pixelHeight = max(1, Int((mediaBox.height * scale).rounded()))
        guard let colorSpace = CGColorSpace(name: CGColorSpace.sRGB),
              let ctx = CGContext(
                data: nil,
                width: pixelWidth,
                height: pixelHeight,
                bitsPerComponent: 8,
                bytesPerRow: 0,
                space: colorSpace,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
              ) else {
            return nil
        }

        ctx.setFillColor(NSColor.white.cgColor)
        ctx.fill(CGRect(x: 0, y: 0, width: pixelWidth, height: pixelHeight))
        ctx.saveGState()
        ctx.scaleBy(x: scale, y: scale)
        ctx.translateBy(x: -mediaBox.origin.x, y: -mediaBox.origin.y)
        if let cgPage = livePage.pageRef {
            ctx.drawPDFPage(cgPage)
        }
        for wmAnn in customWatermarks { wmAnn.drawArtwork(in: ctx) }
        for imgAnn in customImages { imgAnn.drawArtwork(in: ctx) }
        for stampAnn in customStamps { stampAnn.drawArtwork(in: ctx) }

        ctx.setFillColor(NSColor.black.cgColor)
        for redaction in redactions {
            ctx.fill(redaction.bounds)
        }
        ctx.restoreGState()

        guard let cgImage = ctx.makeImage() else { return nil }
        let nsImage = NSImage(cgImage: cgImage, size: mediaBox.size)
        guard let flatPage = PDFPage(image: nsImage) else { return nil }
        flatPage.setBounds(mediaBox, for: .mediaBox)
        flatPage.rotation = livePage.rotation
        return flatPage
    }

    public func applyPermanentRedactions() {
        guard let document else { return }
        let loc = LocalizationManager.shared
        var flattenedCount = 0
        for idx in 0..<document.pageCount {
            guard let page = document.page(at: idx) else { continue }
            let redactions = page.annotations.filter { $0.userName == "MFE_REDACTION_BOX" }
            guard !redactions.isEmpty else { continue }
            let customImages = page.annotations.compactMap { $0 as? PDFPastedImageAnnotation }
            let customStamps = page.annotations.compactMap { $0 as? PDFStampAnnotation }
            let customWatermarks = page.annotations.compactMap { $0 as? PDFWatermarkAnnotation }
            if let flatPage = flattenRedactedPage(
                livePage: page,
                redactions: redactions,
                customImages: customImages,
                customStamps: customStamps,
                customWatermarks: customWatermarks
            ) {
                document.insert(flatPage, at: idx)
                document.removePage(at: idx + 1)
                flattenedCount += 1
            }
        }
        if flattenedCount > 0 {
            hasUnsavedEdits = true
            pdfView?.layoutDocumentView()
            pdfView?.needsDisplay = true
            showFeedback(loc.text(
                es: "Censura permanente aplicada en \(flattenedCount) pág. (texto oculto eliminado)",
                en: "Permanent redaction applied on \(flattenedCount) page(s) (underlying text stripped)"
            ))
        } else {
            showFeedback(loc.text(
                es: "Dibujá primero un recuadro de censura negra para aplicarla",
                en: "Draw a redaction box first before applying permanent redaction"
            ))
        }
    }

    // MARK: - Vision OCR (Página Actual o PDF Completo)

    func runVisionOCR(fullDocument: Bool) {
        let loc = LocalizationManager.shared
        guard let document, document.pageCount > 0 else { return }

        let targetIndices: [Int] = fullDocument ? Array(0..<document.pageCount) : [currentPageIndex]
        isRunningOCR = true
        ocrExtractedText = ""
        ocrSourceDescription = fullDocument
            ? loc.text(es: "PDF completo (\(targetIndices.count) págs.)", en: "Full PDF (\(targetIndices.count) pages)")
            : loc.text(es: "Página \(currentPageIndex + 1)", en: "Page \(currentPageIndex + 1)")
        ocrProgressText = loc.text(es: "Preparando imágenes para OCR…", en: "Preparing pages for OCR…")

        // Renderizar páginas en el MainActor como PNG Data (Sendable para Swift 6)
        var pagePayload: [(pageNumber: Int, pngData: Data)] = []
        for idx in targetIndices {
            guard let page = document.page(at: idx),
                  let image = renderPageToImage(page, scale: 2.0),
                  let tiff = image.tiffRepresentation,
                  let rep = NSBitmapImageRep(data: tiff),
                  let png = rep.representation(using: .png, properties: [:]) else {
                continue
            }
            pagePayload.append((pageNumber: idx + 1, pngData: png))
        }

        guard !pagePayload.isEmpty else {
            isRunningOCR = false
            ocrProgressText = ""
            showFeedback(loc.text(es: "No se pudieron renderizar páginas para OCR.", en: "Could not render pages for OCR."), isError: true)
            return
        }

        let total = pagePayload.count
        Task { @MainActor [weak self] in
            var sections: [String] = []

            for (offset, item) in pagePayload.enumerated() {
                self?.ocrProgressText = loc.text(
                    es: "Reconociendo texto: página \(offset + 1) de \(total)…",
                    en: "Recognizing text: page \(offset + 1) of \(total)…"
                )
                let pngBytes = item.pngData
                let pageText: String = await Task.detached(priority: .userInitiated) {
                    guard let rep = NSBitmapImageRep(data: pngBytes),
                          let cgImage = rep.cgImage else {
                        return ""
                    }
                    let request = VNRecognizeTextRequest()
                    request.recognitionLevel = .accurate
                    request.usesLanguageCorrection = true
                    request.recognitionLanguages = ["es-ES", "en-US"]
                    let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])
                    do {
                        try handler.perform([request])
                        let observations = request.results ?? []
                        return observations.compactMap { $0.topCandidates(1).first?.string }.joined(separator: "\n")
                    } catch {
                        return ""
                    }
                }.value

                let trimmed = pageText.trimmingCharacters(in: .whitespacesAndNewlines)
                if fullDocument {
                    let header = "--- \(loc.text(es: "Página", en: "Page")) \(item.pageNumber) ---"
                    sections.append(trimmed.isEmpty ? "\(header)\n[\(loc.text(es: "Sin texto detectado", en: "No text detected"))]" : "\(header)\n\(trimmed)")
                } else {
                    sections.append(trimmed)
                }
            }

            guard let self else { return }
            self.isRunningOCR = false
            self.ocrProgressText = ""
            let combined = sections.joined(separator: "\n\n").trimmingCharacters(in: .whitespacesAndNewlines)
            self.ocrExtractedText = combined
            if combined.isEmpty {
                self.showFeedback(loc.text(es: "OCR no detectó texto legible.", en: "OCR detected no readable text."), isError: true)
            } else {
                let words = combined.split(whereSeparator: { $0.isWhitespace || $0.isNewline }).count
                self.showFeedback(
                    loc.text(
                        es: "OCR completado: \(words) palabras reconocidas",
                        en: "OCR complete: \(words) words recognized"
                    )
                )
            }
        }
    }

    func copyOCRText() {
        let loc = LocalizationManager.shared
        guard !ocrExtractedText.isEmpty else { return }
        writeTextToPasteboard(ocrExtractedText)
        showFeedback(loc.text(es: "Texto OCR copiado al portapapeles", en: "OCR text copied to clipboard"))
    }

    func saveOCRTextToFile() {
        let loc = LocalizationManager.shared
        guard !ocrExtractedText.isEmpty else { return }
        let baseName = fileURL?.deletingPathExtension().lastPathComponent ?? "Document"
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.plainText]
        panel.nameFieldStringValue = "\(baseName)_ocr.txt"
        panel.title = loc.text(es: "Guardar texto OCR (.txt)", en: "Save OCR Text (.txt)")
        panel.directoryURL = fileURL?.deletingLastPathComponent()

        guard panel.runModal() == .OK, let destinationURL = panel.url else { return }
        do {
            try ocrExtractedText.write(to: destinationURL, atomically: true, encoding: .utf8)
            showFeedback(loc.text(es: "Texto OCR guardado en \(destinationURL.lastPathComponent)", en: "OCR text saved to \(destinationURL.lastPathComponent)"))
        } catch {
            showFeedback(loc.text(es: "No se pudo guardar el texto OCR: \(error.localizedDescription)", en: "Could not save OCR text: \(error.localizedDescription)"), isError: true)
        }
    }

    // MARK: - Auto-Scroll (Lectura Manos Libres con Velocidad Ajustable)

    func toggleAutoScrollBar() {
        if isAutoScrollBarVisible {
            stopAutoScroll()
            isAutoScrollBarVisible = false
        } else {
            isAutoScrollBarVisible = true
            startAutoScroll()
        }
    }

    func toggleAutoScrollPlayback() {
        if isAutoScrolling {
            stopAutoScroll()
        } else {
            startAutoScroll()
        }
    }

    func startAutoScroll() {
        guard document != nil else { return }
        autoScrollTask?.cancel()
        isAutoScrolling = true

        autoScrollTask = Task { @MainActor [weak self] in
            let tickSeconds: Double = 1.0 / 60.0
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(16))
                guard !Task.isCancelled, let self, self.isAutoScrolling else { break }
                let delta = CGFloat(self.autoScrollSpeed * tickSeconds)
                let didAdvance = self.advanceScroll(by: delta)
                if !didAdvance {
                    self.isAutoScrolling = false
                    let loc = LocalizationManager.shared
                    self.showFeedback(loc.text(es: "Fin del documento alcanzado", en: "Reached end of document"))
                    break
                }
            }
        }
    }

    func stopAutoScroll() {
        autoScrollTask?.cancel()
        autoScrollTask = nil
        isAutoScrolling = false
    }

    private func advanceScroll(by delta: CGFloat) -> Bool {
        guard let pdfView else { return false }
        let scrollView = pdfView.subviews.first(where: { $0 is NSScrollView }) as? NSScrollView
            ?? pdfView.documentView?.enclosingScrollView
        guard let scrollView, let docView = scrollView.documentView else { return false }

        let clipView = scrollView.contentView
        let visible = clipView.bounds
        let docHeight = docView.bounds.height
        guard docHeight > visible.height + 1 else { return false }

        if docView.isFlipped {
            let maxY = max(0, docHeight - visible.height)
            let nextY = min(maxY, visible.origin.y + delta)
            if nextY <= visible.origin.y + 0.05 { return false }
            clipView.scroll(to: NSPoint(x: visible.origin.x, y: nextY))
        } else {
            let nextY = max(0, visible.origin.y - delta)
            if nextY >= visible.origin.y - 0.05 { return false }
            clipView.scroll(to: NSPoint(x: visible.origin.x, y: nextY))
        }
        scrollView.reflectScrolledClipView(clipView)
        return true
    }

    // MARK: - Exportación (TXT, PNG, Carpeta de PNGs) e Impresión (⌘P)

    func exportAllTextToFile() {
        let loc = LocalizationManager.shared
        guard let fullText = document?.string?.trimmingCharacters(in: .whitespacesAndNewlines),
              !fullText.isEmpty else {
            showFeedback(
                loc.text(es: "Este PDF no contiene texto extraíble (probá OCR).", en: "This PDF has no extractable text (try OCR)."),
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

    func exportAllPagesAsPNGFolder() {
        let loc = LocalizationManager.shared
        guard let document, document.pageCount > 0 else { return }

        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.allowsMultipleSelection = false
        panel.prompt = loc.text(es: "Exportar aquí", en: "Export Here")
        panel.title = loc.text(es: "Elegí la carpeta para exportar todas las páginas como PNG", en: "Choose Folder to Export All Pages as PNG")
        panel.directoryURL = fileURL?.deletingLastPathComponent()

        guard panel.runModal() == .OK, let folderURL = panel.url else { return }

        let baseName = fileURL?.deletingPathExtension().lastPathComponent ?? "Document"
        let digits = max(3, String(document.pageCount).count)
        var exportedCount = 0

        for idx in 0..<document.pageCount {
            guard let page = document.page(at: idx),
                  let image = renderPageToImage(page, scale: 2.0),
                  let tiff = image.tiffRepresentation,
                  let rep = NSBitmapImageRep(data: tiff),
                  let pngData = rep.representation(using: .png, properties: [:]) else {
                continue
            }
            let numStr = String(format: "%0\(digits)d", idx + 1)
            let targetFile = folderURL.appendingPathComponent("\(baseName)_page_\(numStr).png")
            do {
                try pngData.write(to: targetFile, options: .atomic)
                exportedCount += 1
            } catch {
                continue
            }
        }

        if exportedCount > 0 {
            showFeedback(
                loc.text(
                    es: "Exportadas \(exportedCount) imágenes PNG en \(folderURL.lastPathComponent)",
                    en: "Exported \(exportedCount) PNG images to \(folderURL.lastPathComponent)"
                )
            )
        } else {
            showFeedback(
                loc.text(es: "No se pudieron exportar las páginas como PNG.", en: "Could not export pages as PNG."),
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
        if isGrayscalePreview {
            parts.append(loc.text(es: "Grises", en: "Grayscale"))
        }
        if isAutoScrolling {
            parts.append(loc.text(es: "Auto-scroll", en: "Auto-Scroll"))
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
        rebuildAnnotationSummaries()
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
            try? await Task.sleep(for: .seconds(3.0))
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

// MARK: - Puente `NSViewRepresentable` (PDFView + Barra Lateral de Miniaturas en Modo Claro)

private struct InteractivePDFCanvasRepresentable: NSViewRepresentable {
    let controller: PDFPreviewController
    let showThumbnails: Bool
    let toolMode: PDFPreviewToolMode
    let readingMode: PDFReadingMode
    let isGrayscalePreview: Bool

    func makeNSView(context: Context) -> NSSplitView {
        let split = NSSplitView()
        split.isVertical = true
        split.dividerStyle = .thin
        split.appearance = NSAppearance(named: .aqua)

        let thumbView = PDFThumbnailView()
        thumbView.thumbnailSize = NSSize(width: 92, height: 120)
        thumbView.appearance = NSAppearance(named: .aqua)
        thumbView.backgroundColor = NSColor(calibratedWhite: 0.965, alpha: 1.0)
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
        thumbView.appearance = NSAppearance(named: .aqua)
        thumbView.backgroundColor = NSColor(calibratedWhite: 0.965, alpha: 1.0)

        if thumbView.isHidden == showThumbnails {
            thumbView.isHidden = !showThumbnails
            if showThumbnails {
                nsView.setPosition(128, ofDividerAt: 0)
            }
        }
        if pdfView.toolMode != toolMode {
            pdfView.toolMode = toolMode
        }
        controller.applyReadingAndColorFilters()
    }
}

// MARK: - Vista Principal del Visor PDF Interactivo para Quick Look

/// Visor y editor rápido nativo de PDF (`PDFKit` + `Vision`) con cinta blanca adaptable (**Microsoft Office** / **Google Drive**),
/// catálogo completo de fuentes (42 fuentes Office/Google + todas las fuentes del Mac) y más de 40 herramientas funcionales:
/// guardado seguro/comprimido/encriptado, OCR con Vision, firma manuscrita, marcas de agua, numeración de páginas/Bates,
/// recorte de márgenes, reordenación/unión/división de páginas, formas y flechas, notas adhesivas, resumen de anotaciones,
/// aplanado, rotación por lotes, modo libro, vista/exportación en escala de grises, lectura auto-scroll y exportación masiva a PNG.
public struct PDFPreviewView: View {
    public let fileURL: URL

    @Bindable private var loc = LocalizationManager.shared
    @Bindable private var officePrefs = OfficePreferences.shared
    @ViewState private var controller = PDFPreviewController()

    // Popovers interactivos
    @ViewState private var isGoToPagePopoverPresented: Bool = false
    @ViewState private var isNotePopoverPresented: Bool = false
    @ViewState private var isStickyNotePopoverPresented: Bool = false
    @ViewState private var isMetadataPopoverPresented: Bool = false
    @ViewState private var isSignaturePopoverPresented: Bool = false
    @ViewState private var isWatermarkPopoverPresented: Bool = false
    @ViewState private var isPageNumbersPopoverPresented: Bool = false
    @ViewState private var isSplitRangePopoverPresented: Bool = false
    @ViewState private var isCompressPopoverPresented: Bool = false
    @ViewState private var isEncryptPopoverPresented: Bool = false
    @ViewState private var isOCRPopoverPresented: Bool = false
    @ViewState private var pendingClearScope: PDFClearAnnotationsScope? = nil
    @ViewState private var isClearConfirmPresented: Bool = false
    @ViewState private var isFlattenConfirmPresented: Bool = false

    private let accent = PreviewRibbonPalette.pdfAccent

    public init(fileURL: URL) {
        self.fileURL = fileURL
    }

    private var ribbonStyle: OfficeRibbonVisualStyle {
        officePrefs.ribbonVisualStyle
    }

    public var body: some View {
        VStack(spacing: 0) {
            pdfUnifiedRibbon

            if controller.isSearchVisible {
                pdfSearchBar
                    .environment(\.colorScheme, .light)
                Divider()
            }

            if controller.isAutoScrollBarVisible {
                autoScrollBar
                    .environment(\.colorScheme, .light)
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
                    if controller.showSidebar {
                        leftInspectorSidebar
                            .environment(\.colorScheme, .light)
                        Divider()
                    }

                    InteractivePDFCanvasRepresentable(
                        controller: controller,
                        showThumbnails: controller.showThumbnails,
                        toolMode: controller.toolMode,
                        readingMode: controller.readingMode,
                        isGrayscalePreview: controller.isGrayscalePreview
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
        .onDisappear {
            controller.stopAutoScroll()
        }
        .confirmationDialog(
            pendingClearScope == .entireDocument
                ? loc.text(es: "¿Limpiar todas las anotaciones del PDF?", en: "Clear all annotations in this PDF?")
                : loc.text(es: "¿Limpiar las anotaciones de la página actual?", en: "Clear annotations on the current page?"),
            isPresented: $isClearConfirmPresented,
            titleVisibility: .visible
        ) {
            Button(
                loc.text(es: "Limpiar anotaciones", en: "Clear Annotations"),
                role: .destructive
            ) {
                if let scope = pendingClearScope {
                    controller.clearAnnotations(scope: scope)
                }
                pendingClearScope = nil
            }
            Button(loc.text(es: "Cancelar", en: "Cancel"), role: .cancel) {
                pendingClearScope = nil
            }
        } message: {
            let count = pendingClearScope == .entireDocument
                ? controller.totalAnnotationsCount
                : controller.currentPageAnnotationsCount
            Text(
                loc.text(
                    es: "Se eliminarán \(count) anotaciones. Podrás recuperarlas con Deshacer (⌘Z).",
                    en: "\(count) annotation(s) will be removed. You can recover them with Undo (⌘Z)."
                )
            )
        }
        .confirmationDialog(
            loc.text(es: "¿Aplanar todas las anotaciones?", en: "Flatten all annotations?"),
            isPresented: $isFlattenConfirmPresented,
            titleVisibility: .visible
        ) {
            Button(
                loc.text(es: "Aplanar ahora", en: "Flatten Now"),
                role: .destructive
            ) {
                controller.flattenAllAnnotations()
            }
            Button(loc.text(es: "Cancelar", en: "Cancel"), role: .cancel) {}
        } message: {
            Text(
                loc.text(
                    es: "Las anotaciones, sellos, firmas y marcas de agua se grabarán permanentemente dentro de cada página. Podés deshacer antes de guardar.",
                    en: "Annotations, stamps, signatures, and watermarks will be burned into each PDF page. You can still undo before saving."
                )
            )
        }
    }

    // MARK: - Cinta Blanca Adaptable (Microsoft Office vs Google Drive)

    private var pdfUnifiedRibbon: some View {
        PreviewRibbonContainer(
            accentColor: accent,
            isSecondaryExpanded: $controller.isToolsRowExpanded,
            secondaryToggleTitle: loc.text(es: "Anotar y Firmar", en: "Annotate & Sign")
        ) {
            if ribbonStyle == .googleDrive {
                googleDrivePrimaryRow
            } else {
                officePrimaryRow
            }
        } secondary: {
            secondaryRibbonRow
        }
    }

    // MARK: Fila 1 — Estilo Microsoft Office (agrupada con PreviewRibbonGroup)

    @ViewBuilder
    private var officePrimaryRow: some View {
        PreviewRibbonGroup(loc.text(es: "Archivo", en: "File")) {
            PreviewSaveActionGroup(
                isDirty: controller.hasUnsavedEdits,
                isSaveDisabled: controller.document == nil,
                isSaveAsDisabled: controller.document == nil,
                prominentOnlyWhenDirty: true,
                accentColor: accent,
                onSave: { controller.saveDocumentChanges() },
                onSaveAs: { controller.saveDocumentAs() }
            )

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

            copyActionMenu

            PreviewRibbonIconButton(
                "printer",
                accentColor: accent,
                help: loc.text(es: "Imprimir PDF (⌘P)", en: "Print PDF (⌘P)"),
                disabled: controller.document == nil
            ) {
                controller.printDocument()
            }
        }

        PreviewRibbonDivider()

        PreviewRibbonGroup(loc.text(es: "Vista y Zoom", en: "View & Zoom")) {
            sidebarAndPageNavControls
            zoomAndFitControls
            displayAndReadingControls
        }

        PreviewRibbonDivider()

        PreviewRibbonGroup(loc.text(es: "Páginas", en: "Pages")) {
            rotateAndPageQuickControls
        }

        PreviewRibbonDivider()

        PreviewRibbonGroup(loc.text(es: "Herramientas", en: "Tools")) {
            searchAndMoreToolsControls
        }
    }

    // MARK: Fila 1 — Estilo Google Drive / Docs (barra píldora limpia y ágil)

    @ViewBuilder
    private var googleDrivePrimaryRow: some View {
        PreviewRibbonIconButton(
            "magnifyingglass",
            active: controller.isSearchVisible,
            accentColor: accent,
            help: loc.text(es: "Buscar en el PDF (⌘F)", en: "Search in PDF (⌘F)"),
            disabled: controller.document == nil
        ) {
            if controller.isSearchVisible {
                controller.clearSearch()
            } else {
                controller.isSearchVisible = true
            }
        }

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

        PreviewRibbonIconButton(
            "printer",
            accentColor: accent,
            help: loc.text(es: "Imprimir (⌘P)", en: "Print (⌘P)"),
            disabled: controller.document == nil
        ) {
            controller.printDocument()
        }

        PreviewRibbonDivider()

        sidebarAndPageNavControls

        PreviewRibbonDivider()

        zoomAndFitControls
        displayAndReadingControls

        PreviewRibbonDivider()

        PreviewSaveActionGroup(
            isDirty: controller.hasUnsavedEdits,
            isSaveDisabled: controller.document == nil,
            isSaveAsDisabled: controller.document == nil,
            prominentOnlyWhenDirty: true,
            accentColor: accent,
            onSave: { controller.saveDocumentChanges() },
            onSaveAs: { controller.saveDocumentAs() }
        )

        copyActionMenu
        rotateAndPageQuickControls
        ocrButtonControl
        moreToolsMenu
    }

    // MARK: Bloques Reutilizables de Fila 1

    private var copyActionMenu: some View {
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
                    Label(loc.text(es: "Copiar todo el texto de esta página", en: "Copy Current Page Text"), systemImage: "doc.text")
                }
            }

            Button {
                controller.copyAllDocumentText()
            } label: {
                Label(loc.text(es: "Copiar todo el texto del PDF", en: "Copy All PDF Text"), systemImage: "doc.plaintext")
            }

            Divider()

            Button {
                controller.copyCurrentPageAsImage()
            } label: {
                Label(loc.text(es: "Copiar página actual como PNG (HD)", en: "Copy Current Page as PNG (HD)"), systemImage: "photo.on.rectangle")
            }

            Button {
                controller.setToolMode(.captureImage)
            } label: {
                Label(loc.text(es: "Recortar área como imagen HD…", en: "Capture Area as HD Image…"), systemImage: "crop")
            }
        }
    }

    @ViewBuilder
    private var sidebarAndPageNavControls: some View {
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
            active: controller.showSidebar && controller.sidebarTab == .outline,
            accentColor: accent,
            badgeDot: controller.outlineEntries.isEmpty ? nil : accent.opacity(0.75),
            help: loc.text(es: "Mostrar u ocultar índice y marcadores", en: "Toggle outline & bookmarks"),
            disabled: controller.document == nil
        ) {
            controller.toggleSidebar(tab: .outline)
        }

        PreviewRibbonIconButton(
            "text.bubble",
            active: controller.showSidebar && controller.sidebarTab == .annotations,
            accentColor: accent,
            badgeDot: controller.annotationSummaries.isEmpty ? nil : Color.orange,
            help: loc.text(es: "Panel resumen de anotaciones", en: "Annotations summary sidebar"),
            disabled: controller.document == nil
        ) {
            controller.toggleSidebar(tab: .annotations)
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
                .environment(\.colorScheme, .light)
        }

        PreviewRibbonIconButton(
            "chevron.down",
            accentColor: accent,
            help: loc.text(es: "Página siguiente", en: "Next page"),
            disabled: controller.currentPageIndex >= max(controller.pageCount - 1, 0)
        ) {
            controller.goToNextPage()
        }
    }

    @ViewBuilder
    private var zoomAndFitControls: some View {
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

        PreviewRibbonMenu(
            nil,
            systemName: "arrow.up.left.and.arrow.down.right",
            accentColor: accent,
            help: loc.text(es: "Ajustes precisos de zoom (100%, Ancho, Página)", en: "Precision zoom presets (100%, Fit Width, Fit Page)"),
            disabled: controller.document == nil
        ) {
            Button {
                controller.zoomActualSize()
            } label: {
                Label(loc.text(es: "Tamaño real (100%)", en: "Actual Size (100%)"), systemImage: "1.magnifyingglass")
            }

            Button {
                controller.zoomFitWidth()
            } label: {
                Label(loc.text(es: "Ajustar al ancho", en: "Fit Width"), systemImage: "arrow.left.and.right.square")
            }

            Button {
                controller.zoomFitPage()
            } label: {
                Label(loc.text(es: "Ajustar a la página (⌘0)", en: "Fit Page (⌘0)"), systemImage: "rectangle.arrowtriangle.2.inward")
            }
        }
    }

    @ViewBuilder
    private var displayAndReadingControls: some View {
        PreviewRibbonMenu(
            nil,
            systemName: controller.displayMode.systemImage,
            active: controller.displaysAsBookCover,
            accentColor: accent,
            help: loc.text(es: "Modo de visualización y portada de libro", en: "Display mode & book cover"),
            disabled: controller.document == nil
        ) {
            Section(loc.text(es: "Disposición", en: "Layout")) {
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

            Divider()

            Button {
                controller.toggleBookCoverMode()
            } label: {
                HStack {
                    Label(loc.text(es: "Portada de libro (2 páginas)", en: "Two-Page Book Cover"), systemImage: "book.closed")
                    if controller.displaysAsBookCover {
                        Image(systemName: "checkmark")
                    }
                }
            }
        }

        PreviewRibbonIconButton(
            controller.isAutoScrolling ? "pause.circle.fill" : "play.circle",
            active: controller.isAutoScrollBarVisible,
            accentColor: accent,
            help: loc.text(es: "Lectura manos libres (Auto-Scroll)", en: "Hands-free Auto-Scroll reading"),
            disabled: controller.document == nil
        ) {
            controller.toggleAutoScrollBar()
        }
    }

    @ViewBuilder
    private var rotateAndPageQuickControls: some View {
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
            ribbonStyle == .microsoftOffice ? loc.text(es: "Páginas", en: "Pages") : nil,
            systemName: "doc.badge.plus",
            accentColor: accent,
            help: loc.text(es: "Gestionar, reordenar, recortar, unir o dividir páginas", en: "Manage, reorder, crop, merge or split pages"),
            disabled: controller.document == nil
        ) {
            pageManagementMenuItems
        }
    }

    private var ocrButtonControl: some View {
        PreviewRibbonPillButton(
            loc.text(es: "OCR", en: "OCR"),
            systemName: "text.viewfinder",
            variant: isOCRPopoverPresented ? .active : .standard,
            accentColor: accent,
            help: loc.text(es: "Reconocer texto con Vision OCR", en: "Recognize text with Vision OCR"),
            disabled: controller.document == nil
        ) {
            isOCRPopoverPresented.toggle()
        }
        .popover(isPresented: $isOCRPopoverPresented, arrowEdge: .bottom) {
            ocrPopoverContent
                .environment(\.colorScheme, .light)
        }
    }

    @ViewBuilder
    private var searchAndMoreToolsControls: some View {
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

        ocrButtonControl
        moreToolsMenu
    }

    // MARK: Fila 2 — Anotar, Formas, Tipografía Completa, Firmar y Proteger

    @ViewBuilder
    private var secondaryRibbonRow: some View {
        PreviewRibbonGroup(loc.text(es: "Anotar", en: "Annotate")) {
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
                isOn: controller.toolMode == .captureImage,
                accentColor: accent,
                help: loc.text(es: "Recortar área como imagen HD", en: "Capture area as HD image"),
                disabled: controller.document == nil
            ) {
                controller.setToolMode(controller.toolMode == .captureImage ? .selectText : .captureImage)
            }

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

            PreviewRibbonPillButton(
                loc.text(es: "Nota", en: "Note"),
                systemName: "note.text.badge.plus",
                variant: isNotePopoverPresented ? .active : .standard,
                accentColor: accent,
                help: loc.text(es: "Agregar nota de texto libre con fuente y color", en: "Add free text note using selected font & color"),
                disabled: controller.document == nil
            ) {
                isNotePopoverPresented.toggle()
            }
            .popover(isPresented: $isNotePopoverPresented, arrowEdge: .bottom) {
                freeTextNotePopoverContent
                    .environment(\.colorScheme, .light)
            }

            PreviewRibbonIconButton(
                "text.bubble.fill",
                active: isStickyNotePopoverPresented || controller.toolMode == .placeStickyNote,
                accentColor: accent,
                help: loc.text(es: "Agregar nota adhesiva desplegable", en: "Add popup sticky note"),
                disabled: controller.document == nil
            ) {
                isStickyNotePopoverPresented.toggle()
            }
            .popover(isPresented: $isStickyNotePopoverPresented, arrowEdge: .bottom) {
                stickyNotePopoverContent
                    .environment(\.colorScheme, .light)
            }

            // Formas y Callouts (Flecha, Línea, Círculo, Rectángulo, Censura)
            PreviewRibbonMenu(
                loc.text(es: "Formas", en: "Shapes"),
                systemName: activeShapeIconName,
                active: isShapeToolActive,
                accentColor: accent,
                help: loc.text(es: "Dibujar flecha, línea, círculo, recuadro o censura", en: "Draw arrow, line, circle, rectangle, or redact"),
                disabled: controller.document == nil
            ) {
                Button {
                    controller.setToolMode(.drawArrow)
                } label: {
                    Label(loc.text(es: "Flecha", en: "Arrow"), systemImage: "arrow.up.right")
                }

                Button {
                    controller.setToolMode(.drawLine)
                } label: {
                    Label(loc.text(es: "Línea", en: "Line"), systemImage: "line.diagonal")
                }

                Button {
                    controller.setToolMode(.drawCircle)
                } label: {
                    Label(loc.text(es: "Círculo / Elipse", en: "Circle / Ellipse"), systemImage: "circle")
                }

                Button {
                    controller.setToolMode(.drawRectangle)
                } label: {
                    Label(loc.text(es: "Rectángulo", en: "Rectangle"), systemImage: "rectangle")
                }

                Divider()

                Button {
                    controller.setToolMode(.drawRedact)
                } label: {
                    Label(loc.text(es: "Censurar área (negro)", en: "Redact Box (Black)"), systemImage: "rectangle.fill")
                }
            }

            PreviewRibbonIconButton(
                "doc.on.clipboard",
                accentColor: accent,
                help: loc.text(es: "Pegar texto o imagen del portapapeles (⌘V)", en: "Paste text or image from clipboard (⌘V)"),
                disabled: controller.document == nil
            ) {
                controller.pasteFromClipboardIntoCurrentPage()
            }
        }

        PreviewRibbonDivider()

        PreviewRibbonGroup(loc.text(es: "Fuente y Color", en: "Font & Color")) {
            // Selector completo: 42 fuentes Office/Google + todas las fuentes instaladas del Mac
            PreviewFontControls(
                selectedFamilyName: controller.annotationFontFamilyName,
                fontSize: controller.annotationFontSize,
                disabled: controller.document == nil,
                accentColor: accent,
                onSelectFamilyName: { controller.annotationFontFamilyName = $0 },
                onSelectSize: { controller.annotationFontSize = $0 }
            )

            PreviewRibbonColorPicker(
                systemName: "textformat",
                selectedHex: controller.annotationColorHex,
                swatches: PreviewColorSwatch.textPalette,
                help: loc.text(es: "Color de texto, formas, flechas y numeración", en: "Color for text, shapes, arrows & numbering"),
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
                help: loc.text(es: "Color del resaltador y notas adhesivas", en: "Highlighter & sticky note color"),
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

        PreviewRibbonGroup(loc.text(es: "Firmar y Proteger", en: "Sign & Protect")) {
            PreviewRibbonPillButton(
                loc.text(es: "Firmar", en: "Sign"),
                systemName: "signature",
                variant: isSignaturePopoverPresented ? .active : .standard,
                accentColor: accent,
                help: loc.text(es: "Dibujar firma manuscrita y estampar en la página", en: "Draw handwritten signature & stamp on page"),
                disabled: controller.document == nil
            ) {
                isSignaturePopoverPresented.toggle()
            }
            .popover(isPresented: $isSignaturePopoverPresented, arrowEdge: .bottom) {
                signaturePadPopoverContent
                    .environment(\.colorScheme, .light)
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
                Section(loc.text(es: "Con color seleccionado", en: "With Selected Color")) {
                    ForEach(PDFStampPreset.allCases) { preset in
                        Button {
                            controller.addStamp(preset, useSelectedColor: true)
                        } label: {
                            Label(preset.localizedStampText, systemImage: "paintbrush")
                        }
                    }
                }
            }

            PreviewRibbonIconButton(
                "drop.halffull",
                active: isWatermarkPopoverPresented,
                accentColor: accent,
                help: loc.text(es: "Marca de agua en todas las páginas", en: "Watermark all pages"),
                disabled: controller.document == nil
            ) {
                isWatermarkPopoverPresented.toggle()
            }
            .popover(isPresented: $isWatermarkPopoverPresented, arrowEdge: .bottom) {
                watermarkPopoverContent
                    .environment(\.colorScheme, .light)
            }

            PreviewRibbonIconButton(
                "number.square",
                active: isPageNumbersPopoverPresented,
                accentColor: accent,
                help: loc.text(es: "Agregar números de página o numeración Bates", en: "Add page numbers or Bates stamps"),
                disabled: controller.document == nil
            ) {
                isPageNumbersPopoverPresented.toggle()
            }
            .popover(isPresented: $isPageNumbersPopoverPresented, arrowEdge: .bottom) {
                pageNumbersPopoverContent
                    .environment(\.colorScheme, .light)
            }

            PreviewRibbonIconButton(
                "lock.doc",
                active: isEncryptPopoverPresented,
                accentColor: accent,
                help: loc.text(es: "Proteger / Encriptar PDF con contraseña…", en: "Password protect / encrypt PDF…"),
                disabled: controller.document == nil
            ) {
                isEncryptPopoverPresented.toggle()
            }
            .popover(isPresented: $isEncryptPopoverPresented, arrowEdge: .bottom) {
                encryptPopoverContent
                    .environment(\.colorScheme, .light)
            }

            PreviewRibbonIconButton(
                "arrow.down.right.and.arrow.up.left",
                active: isCompressPopoverPresented,
                accentColor: accent,
                help: loc.text(es: "Comprimir / Optimizar tamaño del PDF…", en: "Compress / optimize PDF size…"),
                disabled: controller.document == nil
            ) {
                isCompressPopoverPresented.toggle()
            }
            .popover(isPresented: $isCompressPopoverPresented, arrowEdge: .bottom) {
                compressPopoverContent
                    .environment(\.colorScheme, .light)
            }
        }

        PreviewRibbonDivider()

        PreviewRibbonGroup(loc.text(es: "Lectura", en: "Reading")) {
            PreviewRibbonMenu(
                nil,
                systemName: controller.readingMode.systemImage,
                active: controller.readingMode != .normal || controller.isGrayscalePreview,
                accentColor: accent,
                help: loc.text(es: "Tema de lectura (Normal / Noche / Sepia / Escala de grises)", en: "Reading theme (Normal / Night / Sepia / Grayscale)"),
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
                    .environment(\.colorScheme, .light)
            }
        }
    }

    private var isShapeToolActive: Bool {
        switch controller.toolMode {
        case .drawRectangle, .drawCircle, .drawLine, .drawArrow, .drawRedact:
            return true
        default:
            return false
        }
    }

    private var activeShapeIconName: String {
        switch controller.toolMode {
        case .drawArrow: return "arrow.up.right"
        case .drawLine: return "line.diagonal"
        case .drawCircle: return "circle"
        case .drawRedact: return "rectangle.fill"
        default: return "rectangle.dashed"
        }
    }

    // MARK: - Menú Categorizado «Herramientas»

    private var moreToolsMenu: some View {
        PreviewMoreToolsMenu(disabled: controller.document == nil) {
            Section(loc.text(es: "Navegación y Zoom", en: "Navigation & Zoom")) {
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

                Button {
                    controller.zoomActualSize()
                } label: {
                    Label(loc.text(es: "Tamaño real (100%)", en: "Actual Size (100%)"), systemImage: "1.magnifyingglass")
                }

                Button {
                    controller.zoomFitWidth()
                } label: {
                    Label(loc.text(es: "Ajustar al ancho", en: "Fit Width"), systemImage: "arrow.left.and.right.square")
                }

                Button {
                    controller.toggleAutoScrollBar()
                } label: {
                    Label(
                        controller.isAutoScrollBarVisible
                            ? loc.text(es: "Ocultar Auto-Scroll", en: "Hide Auto-Scroll")
                            : loc.text(es: "Lectura Auto-Scroll manos libres", en: "Hands-Free Auto-Scroll"),
                        systemImage: "play.circle"
                    )
                }
            }

            Section(loc.text(es: "Gestión y Reordenación de Páginas", en: "Page Management & Reorder")) {
                pageManagementMenuItems
            }

            Section(loc.text(es: "Anotaciones, OCR y Protección", en: "Annotations, OCR & Protection")) {
                Button {
                    controller.applyPermanentRedactions()
                } label: {
                    Label(loc.text(es: "Aplicar censura permanente (Aplanar)", en: "Apply Permanent Redaction (Flatten)"), systemImage: "eye.slash.fill")
                }

                Button {
                    isOCRPopoverPresented = true
                    controller.runVisionOCR(fullDocument: false)
                } label: {
                    Label(loc.text(es: "OCR Vision: Página actual", en: "Vision OCR: Current Page"), systemImage: "text.viewfinder")
                }

                Button {
                    isOCRPopoverPresented = true
                    controller.runVisionOCR(fullDocument: true)
                } label: {
                    Label(loc.text(es: "OCR Vision: PDF completo", en: "Vision OCR: Full PDF"), systemImage: "doc.text.viewfinder")
                }

                Button {
                    controller.isToolsRowExpanded = true
                    isWatermarkPopoverPresented = true
                } label: {
                    Label(loc.text(es: "Marca de agua en todas las páginas…", en: "Watermark All Pages…"), systemImage: "drop.halffull")
                }

                Button {
                    controller.isToolsRowExpanded = true
                    isPageNumbersPopoverPresented = true
                } label: {
                    Label(loc.text(es: "Números de página / Sello Bates…", en: "Page Numbers / Bates Stamp…"), systemImage: "number.square")
                }

                Button {
                    controller.isToolsRowExpanded = true
                    isSignaturePopoverPresented = true
                } label: {
                    Label(loc.text(es: "Panel de firma manuscrita…", en: "Handwritten Signature Pad…"), systemImage: "signature")
                }

                Divider()

                Button {
                    isFlattenConfirmPresented = true
                } label: {
                    Label(loc.text(es: "Aplanar todas las anotaciones…", en: "Flatten All Annotations…"), systemImage: "square.stack.3d.down.forward")
                }

                Button(role: .destructive) {
                    pendingClearScope = .currentPage
                    isClearConfirmPresented = true
                } label: {
                    Label(loc.text(es: "Limpiar anotaciones de esta página…", en: "Clear Annotations on Page…"), systemImage: "eraser")
                }
                .disabled(controller.currentPageAnnotationsCount == 0)

                Button(role: .destructive) {
                    pendingClearScope = .entireDocument
                    isClearConfirmPresented = true
                } label: {
                    Label(loc.text(es: "Limpiar todas las anotaciones del PDF…", en: "Clear All Document Annotations…"), systemImage: "trash")
                }
                .disabled(controller.totalAnnotationsCount == 0)
            }

            Section(loc.text(es: "Modo de Lectura e Impresión", en: "Reading & Print Mode")) {
                readingModeMenuItems
            }

            Section(loc.text(es: "Optimizar, Proteger y Exportar", en: "Optimize, Protect & Export")) {
                Button {
                    controller.isToolsRowExpanded = true
                    isCompressPopoverPresented = true
                } label: {
                    Label(loc.text(es: "Guardar PDF comprimido / optimizado…", en: "Save Compressed / Optimized PDF…"), systemImage: "arrow.down.right.and.arrow.up.left")
                }

                Button {
                    controller.isToolsRowExpanded = true
                    isEncryptPopoverPresented = true
                } label: {
                    Label(loc.text(es: "Guardar PDF protegido con contraseña…", en: "Save Password-Protected PDF…"), systemImage: "lock.doc")
                }

                Button {
                    controller.exportGrayscalePDF()
                } label: {
                    Label(loc.text(es: "Exportar PDF en escala de grises…", en: "Export Grayscale PDF…"), systemImage: "circle.lefthalf.filled")
                }

                Divider()

                Button {
                    controller.exportAllTextToFile()
                } label: {
                    Label(loc.text(es: "Exportar todo el texto (.txt)…", en: "Export All Text (.txt)…"), systemImage: "doc.plaintext")
                }

                Button {
                    controller.exportAnnotationsAsMarkdown()
                } label: {
                    Label(loc.text(es: "Exportar anotaciones como Markdown (.md)…", en: "Export Annotations as Markdown (.md)…"), systemImage: "text.badge.checkmark")
                }

                Button {
                    controller.exportCurrentPageAsPNG()
                } label: {
                    Label(loc.text(es: "Exportar página actual como PNG…", en: "Export Current Page as PNG…"), systemImage: "photo")
                }

                Button {
                    controller.exportAllPagesAsPNGFolder()
                } label: {
                    Label(loc.text(es: "Exportar todas las páginas como carpeta PNG…", en: "Export All Pages as PNG Folder…"), systemImage: "photo.stack")
                }

                Divider()

                Button {
                    controller.printDocument()
                } label: {
                    Label(loc.text(es: "Imprimir (⌘P)…", en: "Print (⌘P)…"), systemImage: "printer")
                }

                Button {
                    controller.isToolsRowExpanded = true
                    isMetadataPopoverPresented = true
                } label: {
                    Label(loc.text(es: "Propiedades y metadatos…", en: "Properties & Metadata…"), systemImage: "info.circle")
                }
            }
        }
        .popover(isPresented: $isSplitRangePopoverPresented, arrowEdge: .bottom) {
            splitRangePopoverContent
                .environment(\.colorScheme, .light)
        }
    }

    @ViewBuilder
    private var pageManagementMenuItems: some View {
        Menu {
            Button {
                controller.moveCurrentPage(offset: -1)
            } label: {
                Label(loc.text(es: "Mover página actual arriba", en: "Move Current Page Up"), systemImage: "arrow.up")
            }
            .disabled(controller.currentPageIndex <= 0)

            Button {
                controller.moveCurrentPage(offset: 1)
            } label: {
                Label(loc.text(es: "Mover página actual abajo", en: "Move Current Page Down"), systemImage: "arrow.down")
            }
            .disabled(controller.currentPageIndex >= max(controller.pageCount - 1, 0))

            Divider()

            Button {
                controller.reverseAllPagesOrder()
            } label: {
                Label(loc.text(es: "Invertir orden de todas las páginas", en: "Reverse Page Order"), systemImage: "arrow.up.arrow.down")
            }
            .disabled(controller.pageCount <= 1)
        } label: {
            Label(loc.text(es: "Reordenar páginas", en: "Reorder Pages"), systemImage: "arrow.up.arrow.down.square")
        }

        Menu {
            Button {
                controller.cropMargins(insetPoints: 36, allPages: false)
            } label: {
                Label(loc.text(es: "Recortar 0.5\" (página actual)", en: "Trim 0.5\" (Current Page)"), systemImage: "crop")
            }

            Button {
                controller.cropMargins(insetPoints: 72, allPages: false)
            } label: {
                Label(loc.text(es: "Recortar 1.0\" (página actual)", en: "Trim 1.0\" (Current Page)"), systemImage: "crop")
            }

            Divider()

            Button {
                controller.cropMargins(insetPoints: 36, allPages: true)
            } label: {
                Label(loc.text(es: "Recortar 0.5\" (todas las páginas)", en: "Trim 0.5\" (All Pages)"), systemImage: "rectangle.compress.vertical")
            }

            Button {
                controller.cropMargins(insetPoints: 72, allPages: true)
            } label: {
                Label(loc.text(es: "Recortar 1.0\" (todas las páginas)", en: "Trim 1.0\" (All Pages)"), systemImage: "rectangle.compress.vertical")
            }

            Divider()

            Button {
                controller.cropMargins(insetPoints: 0, allPages: false)
            } label: {
                Label(loc.text(es: "Restablecer márgenes (página actual)", en: "Reset CropBox (Current Page)"), systemImage: "arrow.counterclockwise")
            }

            Button {
                controller.cropMargins(insetPoints: 0, allPages: true)
            } label: {
                Label(loc.text(es: "Restablecer márgenes (todas)", en: "Reset CropBox (All Pages)"), systemImage: "arrow.counterclockwise.circle")
            }
        } label: {
            Label(loc.text(es: "Recortar márgenes", en: "Crop Page Margins"), systemImage: "crop")
        }

        Menu {
            Button {
                controller.batchRotatePages(deltaDegrees: 90, filter: { _ in true }, labelES: "todas 90° horario", labelEN: "all 90° CW")
            } label: {
                Label(loc.text(es: "Todas 90° a la derecha", en: "Rotate All 90° CW"), systemImage: "rotate.right")
            }

            Button {
                controller.batchRotatePages(deltaDegrees: -90, filter: { _ in true }, labelES: "todas 90° antihorario", labelEN: "all 90° CCW")
            } label: {
                Label(loc.text(es: "Todas 90° a la izquierda", en: "Rotate All 90° CCW"), systemImage: "rotate.left")
            }

            Divider()

            Button {
                controller.batchRotatePages(deltaDegrees: 90, filter: { ($0 + 1) % 2 == 0 }, labelES: "páginas pares", labelEN: "even pages")
            } label: {
                Label(loc.text(es: "Rotar páginas pares (2, 4, 6…)", en: "Rotate Even Pages (2, 4, 6…)"), systemImage: "2.circle")
            }

            Button {
                controller.batchRotatePages(deltaDegrees: 90, filter: { ($0 + 1) % 2 == 1 }, labelES: "páginas impares", labelEN: "odd pages")
            } label: {
                Label(loc.text(es: "Rotar páginas impares (1, 3, 5…)", en: "Rotate Odd Pages (1, 3, 5…)"), systemImage: "1.circle")
            }
        } label: {
            Label(loc.text(es: "Rotar páginas en lote", en: "Batch Rotate Pages"), systemImage: "arrow.triangle.2.circlepath")
        }

        Menu {
            Button {
                controller.mergeAnotherPDF(at: .beforeCurrent)
            } label: {
                Label(loc.text(es: "Insertar PDF antes de esta página…", en: "Insert PDF Before Current Page…"), systemImage: "doc.badge.plus")
            }

            Button {
                controller.mergeAnotherPDF(at: .afterCurrent)
            } label: {
                Label(loc.text(es: "Insertar PDF después de esta página…", en: "Insert PDF After Current Page…"), systemImage: "doc.badge.plus")
            }

            Button {
                controller.mergeAnotherPDF(at: .atEnd)
            } label: {
                Label(loc.text(es: "Anexar otro PDF al final…", en: "Append Another PDF at End…"), systemImage: "doc.on.doc")
            }
        } label: {
            Label(loc.text(es: "Unir / Insertar otro PDF", en: "Merge / Insert Another PDF"), systemImage: "doc.badge.arrow.up")
        }

        Divider()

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

        Button {
            isSplitRangePopoverPresented = true
        } label: {
            Label(loc.text(es: "Dividir / Extraer rango de páginas…", en: "Split / Extract Page Range…"), systemImage: "scissors")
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

        Divider()

        Button {
            controller.toggleGrayscalePreview()
        } label: {
            HStack {
                Label(loc.text(es: "Vista en escala de grises (impresión)", en: "Grayscale Print Preview"), systemImage: "circle.lefthalf.filled")
                if controller.isGrayscalePreview {
                    Image(systemName: "checkmark")
                }
            }
        }

        Button {
            controller.exportGrayscalePDF()
        } label: {
            Label(loc.text(es: "Exportar PDF en escala de grises…", en: "Export Grayscale PDF…"), systemImage: "printer.filled.and.paper")
        }
    }

    // MARK: - Barra de Búsqueda Inline Clara (⌘F)

    private var pdfSearchBar: some View {
        let style = ribbonStyle
        return HStack(spacing: 8) {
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
        .background(PreviewRibbonPalette.outerBackground(for: style))
    }

    // MARK: - Barra de Lectura Auto-Scroll (Manos Libres)

    private var autoScrollBar: some View {
        let style = ribbonStyle
        let ink = PreviewRibbonPalette.inkColor(for: style)
        return HStack(spacing: 10) {
            PreviewRibbonPillButton(
                controller.isAutoScrolling
                    ? loc.text(es: "Pausar", en: "Pause")
                    : loc.text(es: "Reproducir", en: "Play"),
                systemName: controller.isAutoScrolling ? "pause.fill" : "play.fill",
                variant: controller.isAutoScrolling ? .active : .standard,
                accentColor: accent
            ) {
                controller.toggleAutoScrollPlayback()
            }

            HStack(spacing: 6) {
                Image(systemName: "tortoise")
                    .font(.system(size: 11))
                    .foregroundStyle(PreviewRibbonPalette.secondaryInkColor(for: style))
                Slider(value: $controller.autoScrollSpeed, in: 16...200)
                    .frame(width: 150)
                    .tint(accent)
                Image(systemName: "hare")
                    .font(.system(size: 11))
                    .foregroundStyle(PreviewRibbonPalette.secondaryInkColor(for: style))
                Text("\(Int(controller.autoScrollSpeed)) pt/s")
                    .font(.system(size: 11, weight: .medium).monospacedDigit())
                    .foregroundStyle(ink)
                    .frame(width: 52, alignment: .leading)
            }

            Spacer()

            PreviewRibbonPillButton(
                loc.text(es: "Cerrar", en: "Close"),
                systemName: "xmark",
                variant: .subtle
            ) {
                controller.toggleAutoScrollBar()
            }
        }
        .padding(.horizontal, PreviewRibbonPalette.rowHorizontalPadding)
        .padding(.vertical, 5)
        .background(PreviewRibbonPalette.outerBackground(for: style))
    }

    // MARK: - Panel Lateral Izquierdo Claro (Índice + Resumen de Anotaciones)

    private var leftInspectorSidebar: some View {
        let style = ribbonStyle
        return VStack(spacing: 0) {
            HStack(spacing: 6) {
                Picker("", selection: $controller.sidebarTab) {
                    Text(loc.text(es: "Índice", en: "Outline")).tag(PDFSidebarTab.outline)
                    Text("\(loc.text(es: "Notas", en: "Notes")) (\(controller.annotationSummaries.count))").tag(PDFSidebarTab.annotations)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .controlSize(.small)

                Button {
                    controller.showSidebar = false
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(PreviewRibbonPalette.secondaryInkColor(for: style))
                }
                .buttonStyle(.plain)
                .help(loc.text(es: "Ocultar panel", en: "Hide sidebar"))
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 7)
            .background(PreviewRibbonPalette.outerBackground(for: style))

            Divider()

            if controller.sidebarTab == .outline {
                outlineSidebarBody
            } else {
                annotationsSidebarBody
            }
        }
        .frame(width: 248)
        .background(Color.white)
    }

    @ViewBuilder
    private var outlineSidebarBody: some View {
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
                                    .foregroundStyle(PreviewRibbonPalette.officeInk)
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

    @ViewBuilder
    private var annotationsSidebarBody: some View {
        VStack(spacing: 0) {
            HStack(spacing: 6) {
                Button {
                    controller.exportAnnotationsAsMarkdown()
                } label: {
                    Label(loc.text(es: "Exportar .md", en: "Export .md"), systemImage: "square.and.arrow.up")
                        .font(.system(size: 11, weight: .medium))
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .disabled(controller.annotationSummaries.isEmpty)

                Spacer()

                Button {
                    controller.rebuildAnnotationSummaries()
                } label: {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 11, weight: .medium))
                }
                .buttonStyle(.plain)
                .help(loc.text(es: "Actualizar lista", en: "Refresh list"))
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .background(Color(red: 0.975, green: 0.978, blue: 0.985))

            Divider()

            if controller.annotationSummaries.isEmpty {
                VStack(spacing: 6) {
                    Image(systemName: "text.bubble")
                        .font(.system(size: 22))
                        .foregroundStyle(.secondary)
                    Text(loc.text(es: "Sin anotaciones", en: "No Annotations"))
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.secondary)
                    Text(loc.text(es: "Resaltados, notas, formas, firmas y sellos aparecerán aquí.", en: "Highlights, notes, shapes, signatures & stamps will appear here."))
                        .font(.system(size: 11))
                        .foregroundStyle(.tertiary)
                        .multilineTextAlignment(.center)
                }
                .padding(16)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 6) {
                        ForEach(controller.annotationSummaries) { item in
                            HStack(alignment: .top, spacing: 8) {
                                Button {
                                    controller.jumpToAnnotation(item)
                                } label: {
                                    HStack(alignment: .top, spacing: 7) {
                                        Image(systemName: item.systemImage)
                                            .font(.system(size: 12, weight: .semibold))
                                            .foregroundStyle(item.tintColor)
                                            .frame(width: 16, height: 16)
                                            .padding(.top, 1)

                                        VStack(alignment: .leading, spacing: 2) {
                                            HStack(spacing: 4) {
                                                Text(item.typeLabel)
                                                    .font(.system(size: 11, weight: .semibold))
                                                    .foregroundStyle(PreviewRibbonPalette.officeInk)
                                                Spacer(minLength: 4)
                                                Text("\(loc.text(es: "Pág.", en: "P.")) \(item.pageIndex + 1)")
                                                    .font(.system(size: 10, weight: .medium).monospacedDigit())
                                                    .foregroundStyle(.secondary)
                                            }
                                            Text(item.snippet)
                                                .font(.system(size: 11))
                                                .foregroundStyle(.secondary)
                                                .lineLimit(3)
                                                .multilineTextAlignment(.leading)
                                        }
                                    }
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                }
                                .buttonStyle(.plain)

                                Button {
                                    controller.deleteSingleAnnotation(item)
                                } label: {
                                    Image(systemName: "trash")
                                        .font(.system(size: 10.5))
                                        .foregroundStyle(.secondary)
                                }
                                .buttonStyle(.plain)
                                .help(loc.text(es: "Eliminar anotación", en: "Delete annotation"))
                            }
                            .padding(8)
                            .background(
                                RoundedRectangle(cornerRadius: 6, style: .continuous)
                                    .fill(Color(red: 0.972, green: 0.976, blue: 0.984))
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 6, style: .continuous)
                                    .stroke(PreviewRibbonPalette.officeBorder, lineWidth: 0.6)
                            )
                        }
                    }
                    .padding(8)
                }
            }
        }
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
                Text("\(controller.annotationFontFamilyName) · \(Int(controller.annotationFontSize)) pt")
                    .font(.system(size: 10.5))
                    .foregroundStyle(.secondary)
            }

            TextEditor(text: $controller.draftNoteText)
                .font(
                    PreviewFontResolver.resolveSwiftUIFont(
                        familyName: controller.annotationFontFamilyName,
                        size: min(16, max(11, CGFloat(controller.annotationFontSize)))
                    )
                )
                .frame(width: 280, height: 104)
                .padding(4)
                .background(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(Color.white)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .stroke(PreviewRibbonPalette.officeInputBorder, lineWidth: 1)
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

    // MARK: - Popover de Nota Adhesiva Desplegable

    private var stickyNotePopoverContent: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(
                loc.text(es: "Nota adhesiva desplegable", en: "Popup Sticky Note"),
                systemImage: "text.bubble.fill"
            )
            .font(.system(size: 12, weight: .semibold))

            TextEditor(text: $controller.draftStickyNoteText)
                .font(.system(size: 12))
                .frame(width: 250, height: 84)
                .padding(4)
                .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(Color.white))
                .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous).stroke(PreviewRibbonPalette.officeInputBorder, lineWidth: 1))

            HStack(spacing: 8) {
                Button(loc.text(es: "Colocar con clic", en: "Click to Place")) {
                    controller.setToolMode(.placeStickyNote)
                    isStickyNotePopoverPresented = false
                }
                .buttonStyle(.bordered)
                .controlSize(.small)

                Spacer()

                Button(loc.text(es: "Insertar ahora", en: "Insert Now")) {
                    controller.addStickyNoteOnCurrentPage(text: controller.draftStickyNoteText)
                    controller.draftStickyNoteText = ""
                    isStickyNotePopoverPresented = false
                }
                .buttonStyle(.borderedProminent)
                .tint(accent)
                .controlSize(.small)
            }
        }
        .padding(12)
    }

    // MARK: - Popover de Firma Manuscrita (Pad Interactivo)

    private var signaturePadPopoverContent: some View {
        let canvasSize = CGSize(width: 310, height: 132)
        let inkColors: [(hex: String, color: Color, nameES: String, nameEN: String)] = [
            ("18181B", Color(red: 0.09, green: 0.09, blue: 0.11), "Negro", "Black"),
            ("1D4ED8", Color(red: 0.11, green: 0.31, blue: 0.85), "Azul", "Blue"),
            ("1E3A8A", Color(red: 0.12, green: 0.23, blue: 0.54), "Azul marino", "Navy"),
            ("B91C1C", Color(red: 0.73, green: 0.11, blue: 0.11), "Carmesí", "Crimson")
        ]

        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label(loc.text(es: "Firma manuscrita", en: "Handwritten Signature"), systemImage: "signature")
                    .font(.system(size: 12.5, weight: .semibold))
                Spacer()
                HStack(spacing: 5) {
                    ForEach(inkColors, id: \.hex) { ink in
                        Button {
                            controller.signatureInkHex = ink.hex
                        } label: {
                            Circle()
                                .fill(ink.color)
                                .frame(width: 16, height: 16)
                                .overlay(
                                    Circle()
                                        .stroke(controller.signatureInkHex == ink.hex ? accent : Color.black.opacity(0.2), lineWidth: controller.signatureInkHex == ink.hex ? 2 : 0.75)
                                )
                        }
                        .buttonStyle(.plain)
                        .help(loc.text(es: ink.nameES, en: ink.nameEN))
                    }
                }
            }

            ZStack {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(Color.white)
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .stroke(PreviewRibbonPalette.officeInputBorder, lineWidth: 1)

                // Línea guía sutil para firmar
                Path { path in
                    path.move(to: CGPoint(x: 20, y: canvasSize.height - 28))
                    path.addLine(to: CGPoint(x: canvasSize.width - 20, y: canvasSize.height - 28))
                }
                .stroke(Color.black.opacity(0.14), style: StrokeStyle(lineWidth: 1, dash: [4, 4]))

                if controller.signatureStrokes.isEmpty {
                    Text(loc.text(es: "Dibujá tu firma aquí con el mouse o trackpad", en: "Draw your signature here with mouse or trackpad"))
                        .font(.system(size: 11.5))
                        .foregroundStyle(.secondary)
                        .allowsHitTesting(false)
                }

                Canvas { context, _ in
                    let inkColor = OfficeColorCodec.swiftUIColor(fromHex: controller.signatureInkHex) ?? .black
                    for stroke in controller.signatureStrokes where stroke.count >= 2 {
                        var path = Path()
                        path.move(to: stroke[0])
                        for pt in stroke.dropFirst() {
                            path.addLine(to: pt)
                        }
                        context.stroke(
                            path,
                            with: .color(inkColor),
                            style: StrokeStyle(lineWidth: controller.signatureLineWidth, lineCap: .round, lineJoin: .round)
                        )
                    }
                }
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { value in
                            let clamped = CGPoint(
                                x: max(4, min(canvasSize.width - 4, value.location.x)),
                                y: max(4, min(canvasSize.height - 4, value.location.y))
                            )
                            if value.translation == .zero {
                                controller.signatureStrokes.append([clamped])
                            } else if !controller.signatureStrokes.isEmpty {
                                controller.signatureStrokes[controller.signatureStrokes.count - 1].append(clamped)
                            } else {
                                controller.signatureStrokes.append([clamped])
                            }
                        }
                )
            }
            .frame(width: canvasSize.width, height: canvasSize.height)

            HStack(spacing: 8) {
                Button(loc.text(es: "Limpiar", en: "Clear")) {
                    controller.signatureStrokes.removeAll()
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .disabled(controller.signatureStrokes.isEmpty)

                Button(loc.text(es: "Deshacer trazo", en: "Undo Stroke")) {
                    _ = controller.signatureStrokes.popLast()
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .disabled(controller.signatureStrokes.isEmpty)

                Spacer()

                Button(loc.text(es: "Estampar en pág. \(controller.currentPageIndex + 1)", en: "Stamp on Page \(controller.currentPageIndex + 1)")) {
                    controller.stampHandwrittenSignatureOnCurrentPage(canvasSize: canvasSize)
                    isSignaturePopoverPresented = false
                }
                .buttonStyle(.borderedProminent)
                .tint(accent)
                .controlSize(.small)
                .disabled(controller.signatureStrokes.isEmpty)
            }
        }
        .padding(12)
    }

    // MARK: - Popover de Marca de Agua (Todas las Páginas)

    private var watermarkPopoverContent: some View {
        let presets = ["CONFIDENTIAL", "DRAFT", "COPY", "INTERNAL"]
        let colorPresets = ["DC2626", "1D4ED8", "15803D", "6B7280", "18181B"]

        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label(loc.text(es: "Marca de agua en todas las páginas", en: "Watermark All Pages"), systemImage: "drop.halffull")
                    .font(.system(size: 12.5, weight: .semibold))
                Spacer()
                Text(controller.annotationFontFamilyName)
                    .font(.system(size: 10.5))
                    .foregroundStyle(.secondary)
            }

            HStack(spacing: 5) {
                ForEach(presets, id: \.self) { preset in
                    Button(preset) {
                        controller.watermarkText = preset
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.mini)
                }
            }

            TextField(
                loc.text(es: "Texto de marca de agua…", en: "Watermark text…"),
                text: $controller.watermarkText
            )
            .textFieldStyle(.roundedBorder)

            HStack(spacing: 10) {
                Text(loc.text(es: "Ángulo", en: "Angle"))
                    .font(.system(size: 11, weight: .medium))
                    .frame(width: 58, alignment: .leading)
                Slider(value: $controller.watermarkAngle, in: -60...60)
                    .tint(accent)
                Text("\(Int(controller.watermarkAngle))°")
                    .font(.system(size: 11).monospacedDigit())
                    .frame(width: 34, alignment: .trailing)
            }

            HStack(spacing: 10) {
                Text(loc.text(es: "Opacidad", en: "Opacity"))
                    .font(.system(size: 11, weight: .medium))
                    .frame(width: 58, alignment: .leading)
                Slider(value: $controller.watermarkOpacity, in: 0.08...0.60)
                    .tint(accent)
                Text("\(Int((controller.watermarkOpacity * 100).rounded()))%")
                    .font(.system(size: 11).monospacedDigit())
                    .frame(width: 34, alignment: .trailing)
            }

            HStack(spacing: 10) {
                Text(loc.text(es: "Tamaño", en: "Size"))
                    .font(.system(size: 11, weight: .medium))
                    .frame(width: 58, alignment: .leading)
                Slider(value: $controller.watermarkFontSize, in: 24...96)
                    .tint(accent)
                Text("\(Int(controller.watermarkFontSize)) pt")
                    .font(.system(size: 11).monospacedDigit())
                    .frame(width: 38, alignment: .trailing)
            }

            HStack(spacing: 8) {
                Text(loc.text(es: "Color", en: "Color"))
                    .font(.system(size: 11, weight: .medium))
                ForEach(colorPresets, id: \.self) { hex in
                    Button {
                        controller.watermarkColorHex = hex
                    } label: {
                        Circle()
                            .fill(OfficeColorCodec.swiftUIColor(fromHex: hex) ?? .red)
                            .frame(width: 18, height: 18)
                            .overlay(
                                Circle()
                                    .stroke(controller.watermarkColorHex == hex ? accent : Color.black.opacity(0.2), lineWidth: controller.watermarkColorHex == hex ? 2 : 0.75)
                            )
                    }
                    .buttonStyle(.plain)
                }
                Spacer()
            }

            Divider()

            HStack {
                Button(loc.text(es: "Quitar marcas", en: "Remove")) {
                    controller.removeAllWatermarks()
                    isWatermarkPopoverPresented = false
                }
                .buttonStyle(.bordered)
                .controlSize(.small)

                Spacer()

                Button(loc.text(es: "Aplicar (\(controller.pageCount) págs.)", en: "Apply (\(controller.pageCount) pages)")) {
                    controller.applyWatermarkToAllPages()
                    isWatermarkPopoverPresented = false
                }
                .buttonStyle(.borderedProminent)
                .tint(accent)
                .controlSize(.small)
                .disabled(controller.watermarkText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .padding(12)
        .frame(width: 310)
    }

    // MARK: - Popover de Números de Página y Sello Bates

    private var pageNumbersPopoverContent: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label(loc.text(es: "Números de página / Sello Bates", en: "Page Numbers / Bates Stamp"), systemImage: "number.square")
                    .font(.system(size: 12.5, weight: .semibold))
                Spacer()
                Text("\(controller.annotationFontFamilyName) · \(Int(controller.annotationFontSize)) pt")
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
            }

            Picker(loc.text(es: "Formato", en: "Format"), selection: $controller.pageNumberMode) {
                ForEach(PDFPageNumberMode.allCases) { mode in
                    Text(mode.localizedTitle).tag(mode)
                }
            }
            .font(.system(size: 11.5))

            Picker(loc.text(es: "Posición", en: "Position"), selection: $controller.pageNumberPosition) {
                ForEach(PDFStampCornerPosition.allCases) { pos in
                    Text(pos.localizedTitle).tag(pos)
                }
            }
            .font(.system(size: 11.5))

            if controller.pageNumberMode == .batesStamp {
                HStack(spacing: 8) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(loc.text(es: "Prefijo", en: "Prefix"))
                            .font(.system(size: 10.5, weight: .medium))
                            .foregroundStyle(.secondary)
                        TextField("DOC-", text: $controller.batesPrefix)
                            .textFieldStyle(.roundedBorder)
                            .frame(width: 96)
                    }
                    VStack(alignment: .leading, spacing: 3) {
                        Text(loc.text(es: "Inicio", en: "Start"))
                            .font(.system(size: 10.5, weight: .medium))
                            .foregroundStyle(.secondary)
                        TextField("1", value: $controller.batesStartNumber, format: .number)
                            .textFieldStyle(.roundedBorder)
                            .frame(width: 64)
                    }
                    VStack(alignment: .leading, spacing: 3) {
                        Text(loc.text(es: "Dígitos", en: "Digits"))
                            .font(.system(size: 10.5, weight: .medium))
                            .foregroundStyle(.secondary)
                        Stepper("\(controller.batesDigits)", value: $controller.batesDigits, in: 2...8)
                            .controlSize(.small)
                    }
                }
            }

            HStack {
                Spacer()
                Button(loc.text(es: "Cancelar", en: "Cancel")) {
                    isPageNumbersPopoverPresented = false
                }
                .buttonStyle(.bordered)
                .controlSize(.small)

                Button(loc.text(es: "Estampar en todas", en: "Apply to All Pages")) {
                    controller.applyPageNumbersOrBatesToAllPages()
                    isPageNumbersPopoverPresented = false
                }
                .buttonStyle(.borderedProminent)
                .tint(accent)
                .controlSize(.small)
            }
        }
        .padding(12)
        .frame(width: 300)
    }

    // MARK: - Popover de Dividir / Extraer Rango de Páginas

    private var splitRangePopoverContent: some View {
        let parsed = controller.parsePageRangeIndices(controller.splitRangeInput)
        return VStack(alignment: .leading, spacing: 10) {
            Label(loc.text(es: "Dividir / Extraer rango de páginas", en: "Split / Extract Page Range"), systemImage: "scissors")
                .font(.system(size: 12.5, weight: .semibold))

            Text(loc.text(es: "Ingresá páginas o rangos separados por coma (ej. 1-3, 5). Total: \(controller.pageCount).", en: "Enter pages or ranges separated by commas (e.g. 1-3, 5). Total: \(controller.pageCount)."))
                .font(.system(size: 11))
                .foregroundStyle(.secondary)

            TextField("1-3, 5", text: $controller.splitRangeInput)
                .textFieldStyle(.roundedBorder)
                .onSubmit {
                    controller.splitAndExtractPageRange()
                    isSplitRangePopoverPresented = false
                }

            Text(
                parsed.isEmpty
                    ? loc.text(es: "Ninguna página válida seleccionada", en: "No valid pages selected")
                    : loc.text(es: "Se extraerán \(parsed.count) página(s)", en: "\(parsed.count) page(s) will be extracted")
            )
            .font(.system(size: 11, weight: .medium))
            .foregroundStyle(parsed.isEmpty ? Color.orange : accent)

            HStack {
                Spacer()
                Button(loc.text(es: "Cancelar", en: "Cancel")) {
                    isSplitRangePopoverPresented = false
                }
                .buttonStyle(.bordered)
                .controlSize(.small)

                Button(loc.text(es: "Extraer PDF…", en: "Extract PDF…")) {
                    controller.splitAndExtractPageRange()
                    isSplitRangePopoverPresented = false
                }
                .buttonStyle(.borderedProminent)
                .tint(accent)
                .controlSize(.small)
                .disabled(parsed.isEmpty)
            }
        }
        .padding(12)
        .frame(width: 280)
    }

    // MARK: - Popover de Comprimir / Optimizar PDF

    private var compressPopoverContent: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(loc.text(es: "Comprimir / Optimizar PDF", en: "Compress / Optimize PDF"), systemImage: "arrow.down.right.and.arrow.up.left")
                .font(.system(size: 12.5, weight: .semibold))

            Text(loc.text(es: "Tamaño actual: \(ByteCountFormatter.string(fromByteCount: controller.fileSizeBytes, countStyle: .file))", en: "Current size: \(ByteCountFormatter.string(fromByteCount: controller.fileSizeBytes, countStyle: .file))"))
                .font(.system(size: 11))
                .foregroundStyle(.secondary)

            Picker(loc.text(es: "Resolución", en: "Resolution"), selection: $controller.compressDPI) {
                Text(loc.text(es: "72 DPI (Máxima compresión / Email)", en: "72 DPI (Smallest / Email)")).tag(72.0)
                Text(loc.text(es: "110 DPI (Equilibrado)", en: "110 DPI (Balanced)")).tag(110.0)
                Text(loc.text(es: "150 DPI (Alta legibilidad)", en: "150 DPI (High Legibility)")).tag(150.0)
            }
            .font(.system(size: 11.5))

            HStack(spacing: 8) {
                Text(loc.text(es: "Calidad JPEG", en: "JPEG Quality"))
                    .font(.system(size: 11, weight: .medium))
                Slider(value: $controller.compressJPEGQuality, in: 0.35...0.90)
                    .tint(accent)
                Text("\(Int((controller.compressJPEGQuality * 100).rounded()))%")
                    .font(.system(size: 11).monospacedDigit())
                    .frame(width: 36, alignment: .trailing)
            }

            HStack {
                Spacer()
                Button(loc.text(es: "Cancelar", en: "Cancel")) {
                    isCompressPopoverPresented = false
                }
                .buttonStyle(.bordered)
                .controlSize(.small)

                Button(loc.text(es: "Guardar comprimido…", en: "Save Compressed…")) {
                    isCompressPopoverPresented = false
                    controller.saveCompressedPDF()
                }
                .buttonStyle(.borderedProminent)
                .tint(accent)
                .controlSize(.small)
            }
        }
        .padding(12)
        .frame(width: 300)
    }

    // MARK: - Popover de Proteger / Encriptar PDF con Contraseña

    private var encryptPopoverContent: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(loc.text(es: "Proteger PDF con contraseña", en: "Password Protect PDF"), systemImage: "lock.doc")
                .font(.system(size: 12.5, weight: .semibold))

            Text(loc.text(es: "Guardará una copia encriptada que requiere contraseña para abrirse.", en: "Saves an encrypted copy that requires a password to open."))
                .font(.system(size: 11))
                .foregroundStyle(.secondary)

            SecureField(loc.text(es: "Contraseña de apertura", en: "Open (User) Password"), text: $controller.encryptUserPassword)
                .textFieldStyle(.roundedBorder)

            SecureField(loc.text(es: "Confirmar contraseña", en: "Confirm Password"), text: $controller.encryptConfirmPassword)
                .textFieldStyle(.roundedBorder)

            SecureField(loc.text(es: "Contraseña de propietario (opcional)", en: "Owner Password (optional)"), text: $controller.encryptOwnerPassword)
                .textFieldStyle(.roundedBorder)

            if !controller.encryptConfirmPassword.isEmpty && controller.encryptUserPassword != controller.encryptConfirmPassword {
                Text(loc.text(es: "Las contraseñas no coinciden.", en: "Passwords do not match."))
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.red)
            }

            HStack {
                Spacer()
                Button(loc.text(es: "Cancelar", en: "Cancel")) {
                    isEncryptPopoverPresented = false
                }
                .buttonStyle(.bordered)
                .controlSize(.small)

                Button(loc.text(es: "Guardar encriptado…", en: "Save Encrypted…")) {
                    if controller.saveEncryptedPDF() {
                        isEncryptPopoverPresented = false
                    }
                }
                .buttonStyle(.borderedProminent)
                .tint(accent)
                .controlSize(.small)
                .disabled(controller.encryptUserPassword.isEmpty || controller.encryptUserPassword != controller.encryptConfirmPassword)
            }
        }
        .padding(12)
        .frame(width: 280)
    }

    // MARK: - Popover de Vision OCR (Página Actual / PDF Completo)

    private var ocrPopoverContent: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label(loc.text(es: "Reconocimiento de texto (Vision OCR)", en: "Text Recognition (Vision OCR)"), systemImage: "text.viewfinder")
                    .font(.system(size: 12.5, weight: .semibold))
                Spacer()
                if !controller.ocrSourceDescription.isEmpty {
                    Text(controller.ocrSourceDescription)
                        .font(.system(size: 10.5))
                        .foregroundStyle(.secondary)
                }
            }

            HStack(spacing: 8) {
                Button {
                    controller.runVisionOCR(fullDocument: false)
                } label: {
                    Label(loc.text(es: "OCR Página actual", en: "OCR Current Page"), systemImage: "doc.viewfinder")
                }
                .buttonStyle(.borderedProminent)
                .tint(accent)
                .controlSize(.small)
                .disabled(controller.isRunningOCR)

                Button {
                    controller.runVisionOCR(fullDocument: true)
                } label: {
                    Label(loc.text(es: "OCR Todo el PDF (\(controller.pageCount))", en: "OCR Full PDF (\(controller.pageCount))"), systemImage: "doc.text.viewfinder")
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .disabled(controller.isRunningOCR)
            }

            if controller.isRunningOCR {
                HStack(spacing: 8) {
                    ProgressView()
                        .controlSize(.small)
                    Text(controller.ocrProgressText)
                        .font(.system(size: 11.5))
                        .foregroundStyle(.secondary)
                }
                .padding(.vertical, 8)
            } else {
                TextEditor(text: $controller.ocrExtractedText)
                    .font(.system(size: 12))
                    .frame(width: 360, height: 190)
                    .padding(4)
                    .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(Color.white))
                    .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous).stroke(PreviewRibbonPalette.officeInputBorder, lineWidth: 1))
            }

            HStack(spacing: 8) {
                if !controller.ocrExtractedText.isEmpty {
                    let wordCount = controller.ocrExtractedText.split(whereSeparator: { $0.isWhitespace || $0.isNewline }).count
                    Text("\(wordCount) \(loc.text(es: "palabras", en: "words"))")
                        .font(.system(size: 11).monospacedDigit())
                        .foregroundStyle(.secondary)
                }

                Spacer()

                Button {
                    controller.copyOCRText()
                } label: {
                    Label(loc.text(es: "Copiar", en: "Copy"), systemImage: "doc.on.doc")
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .disabled(controller.ocrExtractedText.isEmpty || controller.isRunningOCR)

                Button {
                    controller.saveOCRTextToFile()
                } label: {
                    Label(loc.text(es: "Guardar .txt…", en: "Save .txt…"), systemImage: "square.and.arrow.down")
                }
                .buttonStyle(.borderedProminent)
                .tint(accent)
                .controlSize(.small)
                .disabled(controller.ocrExtractedText.isEmpty || controller.isRunningOCR)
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
