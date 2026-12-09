import AppKit
import Foundation
import Observation
import SwiftUI
import UniformTypeIdentifiers

/// Determina si un archivo debe usar el visor enriquecido (Markdown, JSON o código con resaltado de sintaxis)
/// dentro de Quick Look (`Espacio`).
public enum RichCodePreviewSupport {
    public static let markdownExtensions: Set<String> = ["md", "markdown"]
    public static let jsonExtensions: Set<String> = ["json"]
    public static let xmlExtensions: Set<String> = ["xml"]
    public static let codeExtensions: Set<String> = [
        "swift", "py", "js", "ts", "tsx", "jsx", "html", "htm", "css", "scss",
        "yaml", "yml", "sh", "zsh", "bash", "sql", "go", "rs", "java",
        "kt", "c", "cpp", "cc", "h", "hpp", "rb", "php", "toml", "ini", "plist"
    ]

    public static func supportsRichPreview(for url: URL) -> Bool {
        let ext = url.pathExtension.lowercased()
        return markdownExtensions.contains(ext)
            || jsonExtensions.contains(ext)
            || xmlExtensions.contains(ext)
            || codeExtensions.contains(ext)
    }
}

/// Visor y editor enriquecido para Quick Look (`Espacio`):
/// - `.md` / `.markdown`: vista formateada, vista dividida en vivo y editor fuente completo con cinta unificada.
/// - `.json`: árbol interactivo editable, editor JSON formateado y vista tabular con validación, diff y exportadores.
/// - Código fuente: numeración de líneas, búsqueda, zoom y resaltado de sintaxis.
public struct RichCodePreviewView: View {
    public let fileURL: URL

    @ViewState private var loadedText: String = ""
    @ViewState private var loadError: String? = nil
    @ViewState private var isLoading: Bool = true
    @ViewState private var wasTruncated: Bool = false

    public init(fileURL: URL) {
        self.fileURL = fileURL
    }

    private var ext: String {
        fileURL.pathExtension.lowercased()
    }

    public var body: some View {
        VStack(spacing: 0) {
            if isLoading {
                ProgressView()
                    .controlSize(.small)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if let loadError {
                VStack(spacing: 8) {
                    Image(systemName: "exclamationmark.triangle")
                        .font(.system(size: 28))
                        .foregroundStyle(.orange)
                    Text(loadError)
                        .font(.system(size: 12.5))
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
                .padding(24)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if RichCodePreviewSupport.markdownExtensions.contains(ext) {
                MarkdownRichPreviewView(
                    fileURL: fileURL,
                    initialText: loadedText,
                    wasTruncated: wasTruncated
                )
                .id(fileURL)
            } else if RichCodePreviewSupport.jsonExtensions.contains(ext) {
                JSONRichPreviewView(
                    fileURL: fileURL,
                    initialText: loadedText,
                    wasTruncated: wasTruncated
                )
                .id(fileURL)
            } else if RichCodePreviewSupport.xmlExtensions.contains(ext) {
                XMLRichPreviewView(
                    fileURL: fileURL,
                    initialText: loadedText,
                    wasTruncated: wasTruncated
                )
                .id(fileURL)
            } else {
                GenericCodeRichPreviewView(
                    fileURL: fileURL,
                    initialText: loadedText,
                    language: ext
                )
                .id(fileURL)
            }
        }
        .background(Color(nsColor: .textBackgroundColor))
        .task(id: fileURL) {
            await loadFileAsync()
        }
    }

    private func loadFileAsync() async {
        isLoading = true
        loadError = nil
        wasTruncated = false
        let targetURL = fileURL
        let result = await Task.detached(priority: .userInitiated) { () -> Result<(String, Bool), Error> in
            do {
                let data = try Data(contentsOf: targetURL)
                let maxBytes = 4_000_000
                let truncated = data.count > maxBytes
                let slice = truncated ? Data(data.prefix(maxBytes)) : data
                let decoded = String(data: slice, encoding: .utf8)
                    ?? String(data: slice, encoding: .utf16)
                    ?? String(data: slice, encoding: .isoLatin1)
                if let decoded {
                    return .success((decoded, truncated))
                }
                let isES = LocalizationManager.currentLanguageIsSpanish()
                return .failure(NSError(
                    domain: "MacFileExplorer.QuickLook",
                    code: 1,
                    userInfo: [
                        NSLocalizedDescriptionKey: isES
                            ? "No se pudo decodificar el archivo de texto."
                            : "Could not decode text file."
                    ]
                ))
            } catch {
                return .failure(error)
            }
        }.value

        switch result {
        case .success(let (text, truncated)):
            loadedText = text
            wasTruncated = truncated
            loadError = nil
        case .failure(let error):
            loadedText = ""
            wasTruncated = false
            loadError = error.localizedDescription
        }
        isLoading = false
    }
}

// MARK: - Helpers Compartidos de Archivo, Portapapeles, Exportación e Impresión

@MainActor
private enum RichPreviewIO {
    static func copyText(_ text: String) {
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(text, forType: .string)
    }

    static func readPasteboardText() -> String? {
        NSPasteboard.general.string(forType: .string)
    }

    static func writeUTF8(_ text: String, to url: URL) throws {
        try text.write(to: url, atomically: true, encoding: .utf8)
    }

    static func presentSavePanel(
        defaultName: String,
        directoryURL: URL?,
        title: String,
        contentTypes: [UTType]
    ) -> URL? {
        let panel = NSSavePanel()
        panel.title = title
        panel.nameFieldStringValue = defaultName
        panel.directoryURL = directoryURL
        if !contentTypes.isEmpty {
            panel.allowedContentTypes = contentTypes
        }
        panel.canCreateDirectories = true
        panel.isExtensionHidden = false
        return panel.runModal() == .OK ? panel.url : nil
    }

    static func formatByteCount(_ bytes: Int) -> String {
        let formatter = ByteCountFormatter()
        formatter.countStyle = .file
        return formatter.string(fromByteCount: Int64(max(0, bytes)))
    }

    static func attributedStringFromHTML(_ html: String) -> NSAttributedString? {
        guard let data = html.data(using: .utf8) else { return nil }
        return try? NSAttributedString(
            data: data,
            options: [
                .documentType: NSAttributedString.DocumentType.html,
                .characterEncoding: String.Encoding.utf8.rawValue
            ],
            documentAttributes: nil
        )
    }

    static func makePrintableTextView(
        attributedString: NSAttributedString,
        width: CGFloat = 540
    ) -> NSTextView {
        let tv = NSTextView(frame: NSRect(x: 0, y: 0, width: width, height: 720))
        tv.isEditable = false
        tv.isSelectable = false
        tv.isVerticallyResizable = true
        tv.isHorizontallyResizable = false
        tv.backgroundColor = .white
        tv.textContainerInset = NSSize(width: 12, height: 12)
        tv.textContainer?.containerSize = NSSize(width: width - 24, height: CGFloat.greatestFiniteMagnitude)
        tv.textContainer?.widthTracksTextView = true
        tv.textStorage?.setAttributedString(attributedString)
        tv.sizeToFit()
        if let layoutManager = tv.layoutManager, let container = tv.textContainer {
            layoutManager.ensureLayout(for: container)
            let used = layoutManager.usedRect(for: container)
            tv.frame = NSRect(x: 0, y: 0, width: width, height: max(200, used.height + 36))
        }
        return tv
    }

    static func exportAttributedStringAsPDF(_ attributedString: NSAttributedString, to url: URL) throws {
        let printInfo = (NSPrintInfo.shared.copy() as? NSPrintInfo) ?? NSPrintInfo()
        printInfo.topMargin = 36
        printInfo.bottomMargin = 36
        printInfo.leftMargin = 36
        printInfo.rightMargin = 36
        printInfo.horizontalPagination = .fit
        printInfo.verticalPagination = .automatic
        printInfo.isHorizontallyCentered = false
        printInfo.isVerticallyCentered = false

        let printableWidth = max(320, printInfo.paperSize.width - printInfo.leftMargin - printInfo.rightMargin)
        let tv = makePrintableTextView(attributedString: attributedString, width: printableWidth)

        let pdfData = NSMutableData()
        let operation = NSPrintOperation.pdfOperation(
            with: tv,
            inside: tv.bounds,
            to: pdfData,
            printInfo: printInfo
        )
        operation.showsPrintPanel = false
        operation.showsProgressPanel = false
        operation.run()
        try (pdfData as Data).write(to: url, options: .atomic)
    }

    static func printAttributedString(_ attributedString: NSAttributedString, jobTitle: String) {
        let printInfo = (NSPrintInfo.shared.copy() as? NSPrintInfo) ?? NSPrintInfo()
        printInfo.topMargin = 36
        printInfo.bottomMargin = 36
        printInfo.leftMargin = 36
        printInfo.rightMargin = 36
        printInfo.horizontalPagination = .fit
        printInfo.verticalPagination = .automatic

        let printableWidth = max(320, printInfo.paperSize.width - printInfo.leftMargin - printInfo.rightMargin)
        let tv = makePrintableTextView(attributedString: attributedString, width: printableWidth)

        let op = NSPrintOperation(view: tv, printInfo: printInfo)
        op.jobTitle = jobTitle
        op.showsPrintPanel = true
        op.showsProgressPanel = true
        op.run()
    }

    static func findAllNSRanges(query: String, in text: String, caseSensitive: Bool) -> [NSRange] {
        guard !query.isEmpty else { return [] }
        let nsText = text as NSString
        let options: NSString.CompareOptions = caseSensitive ? [] : [.caseInsensitive]
        var ranges: [NSRange] = []
        var searchLocation = 0
        let totalLength = nsText.length
        while searchLocation < totalLength {
            let searchRange = NSRange(location: searchLocation, length: totalLength - searchLocation)
            let found = nsText.range(of: query, options: options, range: searchRange)
            if found.location == NSNotFound || found.length == 0 {
                break
            }
            ranges.append(found)
            searchLocation = found.location + found.length
            if ranges.count >= 5000 { break }
        }
        return ranges
    }
}

// MARK: - Controlador y Editor Nativo NSTextView con Números de Línea y Ajuste de Línea

@MainActor
@Observable
private final class RichSourceEditorController {
    weak var textView: NSTextView?

    func focus() {
        guard let tv = textView else { return }
        tv.window?.makeFirstResponder(tv)
    }

    func selectAndScroll(range: NSRange) {
        guard let tv = textView else { return }
        let maxLen = (tv.string as NSString).length
        guard range.location >= 0, range.location <= maxLen else { return }
        let safeLen = min(range.length, maxLen - range.location)
        let safeRange = NSRange(location: range.location, length: max(0, safeLen))
        tv.setSelectedRange(safeRange)
        tv.scrollRangeToVisible(safeRange)
        tv.showFindIndicator(for: safeRange)
    }

    func jumpToLine(_ line1Based: Int, column: Int = 1) {
        guard let tv = textView else { return }
        let text = tv.string
        let lines = text.components(separatedBy: "\n")
        let targetLineIdx = max(0, min(lines.count - 1, line1Based - 1))
        var utf16Offset = 0
        for idx in 0..<targetLineIdx {
            utf16Offset += (lines[idx] as NSString).length + 1
        }
        let lineLen = targetLineIdx < lines.count ? (lines[targetLineIdx] as NSString).length : 0
        let colOffset = max(0, min(lineLen, column - 1))
        let targetRange = NSRange(location: utf16Offset + colOffset, length: min(1, max(0, lineLen - colOffset)))
        focus()
        selectAndScroll(range: targetRange)
    }

    func wrapSelection(
        prefix: String,
        suffix: String,
        placeholder: String,
        fallbackText: String,
        applyText: (String) -> Void
    ) {
        guard let tv = textView else {
            let suffixSep = fallbackText.isEmpty || fallbackText.hasSuffix("\n") ? "" : "\n"
            applyText(fallbackText + suffixSep + prefix + placeholder + suffix)
            return
        }
        let nsString = tv.string as NSString
        let sel = tv.selectedRange()
        let selected = sel.length > 0 ? nsString.substring(with: sel) : placeholder
        let replacement = prefix + selected + suffix
        if tv.shouldChangeText(in: sel, replacementString: replacement) {
            tv.textStorage?.replaceCharacters(in: sel, with: replacement)
            tv.didChangeText()
            let innerLoc = sel.location + (prefix as NSString).length
            let innerLen = (selected as NSString).length
            tv.setSelectedRange(NSRange(location: innerLoc, length: innerLen))
            tv.scrollRangeToVisible(NSRange(location: innerLoc, length: innerLen))
            applyText(tv.string)
        }
    }

    func prefixSelectedLines(
        _ prefix: String,
        numbered: Bool = false,
        fallbackText: String,
        applyText: (String) -> Void
    ) {
        guard let tv = textView else {
            let sep = fallbackText.isEmpty || fallbackText.hasSuffix("\n") ? "" : "\n"
            applyText(fallbackText + sep + (numbered ? "1. " : prefix))
            return
        }
        let nsString = tv.string as NSString
        let sel = tv.selectedRange()
        let lineRange = nsString.lineRange(for: sel)
        let chunk = nsString.substring(with: lineRange)
        let trailingNewline = chunk.hasSuffix("\n")
        let trimmedChunk = trailingNewline ? String(chunk.dropLast()) : chunk
        let lines = trimmedChunk.components(separatedBy: "\n")
        var counter = 1
        let updated = lines.map { line -> String in
            if numbered {
                let result = "\(counter). \(line)"
                counter += 1
                return result
            }
            return prefix + line
        }.joined(separator: "\n") + (trailingNewline ? "\n" : "")

        if tv.shouldChangeText(in: lineRange, replacementString: updated) {
            tv.textStorage?.replaceCharacters(in: lineRange, with: updated)
            tv.didChangeText()
            let newRange = NSRange(location: lineRange.location, length: (updated as NSString).length)
            tv.setSelectedRange(newRange)
            applyText(tv.string)
        }
    }

    func insertAtCursor(
        _ snippet: String,
        fallbackText: String,
        applyText: (String) -> Void
    ) {
        guard let tv = textView else {
            let sep = fallbackText.isEmpty || fallbackText.hasSuffix("\n") ? "" : "\n"
            applyText(fallbackText + sep + snippet)
            return
        }
        let sel = tv.selectedRange()
        if tv.shouldChangeText(in: sel, replacementString: snippet) {
            tv.textStorage?.replaceCharacters(in: sel, with: snippet)
            tv.didChangeText()
            let caret = sel.location + (snippet as NSString).length
            tv.setSelectedRange(NSRange(location: caret, length: 0))
            tv.scrollRangeToVisible(NSRange(location: caret, length: 0))
            applyText(tv.string)
        }
    }
}

/// Regla vertical ligera que dibuja números de línea sincronizados con `NSTextView`.
@MainActor
private final class RichLineNumberRulerView: NSRulerView {
    private weak var textView: NSTextView?

    init(scrollView: NSScrollView, textView: NSTextView) {
        self.textView = textView
        super.init(scrollView: scrollView, orientation: .verticalRuler)
        self.clientView = textView
        self.ruleThickness = 42
    }

    @available(*, unavailable)
    required init(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func drawHashMarksAndLabels(in rect: NSRect) {
        guard let textView,
              let layoutManager = textView.layoutManager,
              let textContainer = textView.textContainer else {
            return
        }

        NSColor.windowBackgroundColor.withAlphaComponent(0.55).setFill()
        rect.fill()

        NSColor.separatorColor.withAlphaComponent(0.55).setStroke()
        let border = NSBezierPath()
        border.move(to: NSPoint(x: bounds.maxX - 0.5, y: rect.minY))
        border.line(to: NSPoint(x: bounds.maxX - 0.5, y: rect.maxY))
        border.lineWidth = 0.75
        border.stroke()

        let visibleRect = scrollView?.contentView.bounds ?? textView.visibleRect
        let textInset = textView.textContainerInset
        let visibleGlyphRange = layoutManager.glyphRange(
            forBoundingRect: NSRect(
                x: visibleRect.origin.x - textInset.width,
                y: visibleRect.origin.y - textInset.height,
                width: visibleRect.width,
                height: visibleRect.height
            ),
            in: textContainer
        )

        let nsString = textView.string as NSString
        let fontSize = max(9.5, min(14, (textView.font?.pointSize ?? 12.5) * 0.85))
        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.monospacedDigitSystemFont(ofSize: fontSize, weight: .regular),
            .foregroundColor: NSColor.tertiaryLabelColor
        ]

        var lineNumber = 1
        let glyphCount = layoutManager.numberOfGlyphs
        if visibleGlyphRange.length > 0 && visibleGlyphRange.location < glyphCount {
            let startCharIndex = layoutManager.characterIndexForGlyph(at: visibleGlyphRange.location)
            if startCharIndex > 0 {
                let prefix = nsString.substring(to: min(startCharIndex, nsString.length))
                lineNumber += prefix.reduce(into: 0) { count, ch in
                    if ch == "\n" { count += 1 }
                }
            }

            var glyphIndex = visibleGlyphRange.location
            let endGlyphIndex = min(NSMaxRange(visibleGlyphRange), glyphCount)

            while glyphIndex < endGlyphIndex {
                let charIndex = layoutManager.characterIndexForGlyph(at: glyphIndex)
                let lineRange = nsString.lineRange(for: NSRange(location: min(charIndex, nsString.length), length: 0))
                let lineGlyphRange = layoutManager.glyphRange(forCharacterRange: lineRange, actualCharacterRange: nil)
                guard lineGlyphRange.location < glyphCount else { break }
                let lineRect = layoutManager.lineFragmentRect(forGlyphAt: lineGlyphRange.location, effectiveRange: nil)

                let label = "\(lineNumber)" as NSString
                let labelSize = label.size(withAttributes: attrs)
                let yPos = lineRect.minY + textInset.height - visibleRect.origin.y + (lineRect.height - labelSize.height) * 0.5
                let drawPoint = NSPoint(x: ruleThickness - labelSize.width - 8, y: yPos)
                label.draw(at: drawPoint, withAttributes: attrs)

                lineNumber += 1
                glyphIndex = NSMaxRange(lineGlyphRange)
                if lineGlyphRange.length == 0 { break }
            }
        }

        if textView.string.isEmpty || textView.string.hasSuffix("\n") {
            let extraRect = layoutManager.extraLineFragmentRect
            if extraRect.height > 0 {
                let label = "\(lineNumber)" as NSString
                let labelSize = label.size(withAttributes: attrs)
                let yPos = extraRect.minY + textInset.height - visibleRect.origin.y + (extraRect.height - labelSize.height) * 0.5
                label.draw(at: NSPoint(x: ruleThickness - labelSize.width - 8, y: yPos), withAttributes: attrs)
            }
        }
    }
}

/// Editor/visor de texto plano nativo con ajuste de línea opcional, regla de números de línea y fuente dinámica.
private struct RichSourceTextEditorView: NSViewRepresentable {
    let text: String
    let font: NSFont
    let wordWrap: Bool
    let showLineNumbers: Bool
    let isEditable: Bool
    let controller: RichSourceEditorController
    let onTextChange: (String) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(onTextChange: onTextChange)
    }

    func makeNSView(context: Context) -> NSScrollView {
        let scrollView = NSTextView.scrollableTextView()
        scrollView.hasVerticalScroller = true
        scrollView.hasHorizontalScroller = !wordWrap
        scrollView.autohidesScrollers = true
        scrollView.borderType = .noBorder
        scrollView.drawsBackground = true
        scrollView.backgroundColor = NSColor.textBackgroundColor

        if let textView = scrollView.documentView as? NSTextView {
            // Forzar TextKit 1 para soporte confiable de regla de números de línea.
            _ = textView.layoutManager
            textView.delegate = context.coordinator
            textView.isEditable = isEditable
            textView.isSelectable = true
            textView.isRichText = false
            textView.importsGraphics = false
            textView.allowsUndo = true
            textView.usesFindBar = false
            textView.isAutomaticQuoteSubstitutionEnabled = false
            textView.isAutomaticDashSubstitutionEnabled = false
            textView.isAutomaticTextReplacementEnabled = false
            textView.isAutomaticSpellingCorrectionEnabled = false
            textView.backgroundColor = NSColor.textBackgroundColor
            textView.textColor = NSColor.labelColor
            textView.insertionPointColor = NSColor.labelColor
            textView.font = font
            textView.textContainerInset = NSSize(width: 14, height: 14)
            textView.string = text

            let ruler = RichLineNumberRulerView(scrollView: scrollView, textView: textView)
            scrollView.verticalRulerView = ruler
            scrollView.hasVerticalRuler = true
            scrollView.rulersVisible = showLineNumbers
            context.coordinator.rulerView = ruler

            scrollView.contentView.postsBoundsChangedNotifications = true
            context.coordinator.installScrollObserver(for: scrollView.contentView)

            applyWordWrap(wordWrap, scrollView: scrollView, textView: textView)
            controller.textView = textView
        }
        return scrollView
    }

    func updateNSView(_ scrollView: NSScrollView, context: Context) {
        context.coordinator.onTextChange = onTextChange
        guard let textView = scrollView.documentView as? NSTextView else { return }

        if controller.textView !== textView {
            controller.textView = textView
        }

        if textView.isEditable != isEditable {
            textView.isEditable = isEditable
        }

        if textView.font != font {
            textView.font = font
            context.coordinator.rulerView?.needsDisplay = true
        }

        if textView.string != text {
            let prevSelection = textView.selectedRange()
            context.coordinator.isProgrammaticUpdate = true
            textView.string = text
            let maxLen = (text as NSString).length
            let clampedLoc = min(prevSelection.location, maxLen)
            let clampedLen = min(prevSelection.length, maxLen - clampedLoc)
            textView.setSelectedRange(NSRange(location: clampedLoc, length: max(0, clampedLen)))
            context.coordinator.isProgrammaticUpdate = false
            context.coordinator.rulerView?.needsDisplay = true
        }

        if scrollView.rulersVisible != showLineNumbers {
            scrollView.rulersVisible = showLineNumbers
        }

        applyWordWrap(wordWrap, scrollView: scrollView, textView: textView)
    }

    private func applyWordWrap(_ wrap: Bool, scrollView: NSScrollView, textView: NSTextView) {
        let currentlyWrapping = textView.textContainer?.widthTracksTextView ?? true
        guard currentlyWrapping != wrap else { return }

        scrollView.hasHorizontalScroller = !wrap
        textView.isHorizontallyResizable = !wrap
        textView.isVerticallyResizable = true
        if wrap {
            let contentWidth = max(200, scrollView.contentSize.width)
            textView.maxSize = NSSize(width: contentWidth, height: CGFloat.greatestFiniteMagnitude)
            textView.textContainer?.containerSize = NSSize(width: contentWidth, height: CGFloat.greatestFiniteMagnitude)
            textView.textContainer?.widthTracksTextView = true
            var frame = textView.frame
            frame.size.width = contentWidth
            textView.frame = frame
        } else {
            textView.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
            textView.textContainer?.containerSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
            textView.textContainer?.widthTracksTextView = false
        }
    }

    @MainActor
    final class Coordinator: NSObject, NSTextViewDelegate {
        var onTextChange: (String) -> Void
        var isProgrammaticUpdate: Bool = false
        weak var rulerView: RichLineNumberRulerView?

        init(onTextChange: @escaping (String) -> Void) {
            self.onTextChange = onTextChange
        }

        func installScrollObserver(for clipView: NSClipView) {
            NotificationCenter.default.removeObserver(
                self,
                name: NSView.boundsDidChangeNotification,
                object: nil
            )
            NotificationCenter.default.addObserver(
                self,
                selector: #selector(handleBoundsChanged(_:)),
                name: NSView.boundsDidChangeNotification,
                object: clipView
            )
        }

        @objc private func handleBoundsChanged(_ notification: Notification) {
            rulerView?.needsDisplay = true
        }

        deinit {
            NotificationCenter.default.removeObserver(self)
        }

        func textDidChange(_ notification: Notification) {
            guard !isProgrammaticUpdate,
                  let tv = notification.object as? NSTextView else { return }
            rulerView?.needsDisplay = true
            onTextChange(tv.string)
        }
    }
}

// MARK: - Vista Enriquecida para Archivos de Código Fuente Genéricos

private struct GenericCodeRichPreviewView: View {
    let fileURL: URL
    let initialText: String
    let language: String

    @ViewState private var fontFamily: PreviewFontFamily = .menlo
    @ViewState private var fontSize: Double = 12.5
    @ViewState private var zoomPercent: Int = 100
    @ViewState private var showLineNumbers: Bool = true
    @ViewState private var searchQuery: String = ""
    @ViewState private var showSearchBar: Bool = false
    @ViewState private var showFormatRow: Bool = true
    @ViewState private var statusMessage: String? = nil
    @ViewState private var cachedLines: [String] = []

    private var loc: LocalizationManager { LocalizationManager.shared }

    private var effectiveFontSize: CGFloat {
        max(8, min(48, CGFloat(fontSize) * CGFloat(zoomPercent) / 100.0))
    }

    private var matchingLineIndices: [Int] {
        guard !searchQuery.isEmpty else { return [] }
        let needle = searchQuery.lowercased()
        return cachedLines.enumerated().compactMap { idx, line in
            line.lowercased().contains(needle) ? idx : nil
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            PreviewRibbonContainer(
                accentColor: PreviewRibbonPalette.markdownAccent,
                isSecondaryExpanded: $showFormatRow,
                secondaryToggleTitle: loc.text(es: "Formato", en: "Format")
            ) {
                PreviewCopyActionMenu {
                    Button {
                        RichPreviewIO.copyText(initialText)
                        showToast(loc.text(es: "Código copiado", en: "Code copied"))
                    } label: {
                        Label(loc.text(es: "Copiar todo el código", en: "Copy All Code"), systemImage: "doc.on.doc")
                    }
                    Button {
                        RichPreviewIO.copyText(fileURL.path)
                        showToast(loc.text(es: "Ruta copiada", en: "Path copied"))
                    } label: {
                        Label(loc.text(es: "Copiar ruta del archivo", en: "Copy File Path"), systemImage: "link")
                    }
                }

                PreviewRibbonDivider()

                PreviewZoomControls(
                    zoomPercent: zoomPercent,
                    minZoom: 50,
                    maxZoom: 250,
                    onZoomOut: { zoomPercent = max(50, zoomPercent - 15) },
                    onZoomIn: { zoomPercent = min(250, zoomPercent + 15) },
                    onSelectZoom: { zoomPercent = $0 },
                    onFit: { zoomPercent = 100 }
                )

                PreviewRibbonDivider()

                PreviewRibbonToggleButton(
                    "magnifyingglass",
                    isOn: $showSearchBar,
                    accentColor: PreviewRibbonPalette.markdownAccent,
                    help: loc.text(es: "Buscar en el código (⌘F)", en: "Find in code (⌘F)")
                )
            } secondary: {
                PreviewFontControls(
                    selectedFamily: fontFamily,
                    fontSize: fontSize,
                    accentColor: PreviewRibbonPalette.markdownAccent,
                    onSelectFamily: { fontFamily = $0 },
                    onSelectSize: { fontSize = $0 }
                )

                PreviewRibbonDivider(height: 14)

                PreviewRibbonToggleButton(
                    "list.number",
                    title: loc.text(es: "Líneas", en: "Lines"),
                    isOn: $showLineNumbers,
                    accentColor: PreviewRibbonPalette.markdownAccent,
                    help: loc.text(es: "Mostrar números de línea", en: "Show line numbers")
                )
            }

            if showSearchBar {
                HStack(spacing: 8) {
                    PreviewRibbonSearchField(
                        text: $searchQuery,
                        matchStatus: searchQuery.isEmpty ? nil : "\(matchingLineIndices.count)",
                        width: 200
                    )
                    Spacer()
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(PreviewRibbonPalette.secondaryRowBackground)
                Divider()
            }

            ScrollView([.vertical, .horizontal]) {
                LazyVStack(alignment: .leading, spacing: 2) {
                    ForEach(Array(cachedLines.enumerated()), id: \.offset) { idx, line in
                        let isMatch = !searchQuery.isEmpty && line.localizedCaseInsensitiveContains(searchQuery)
                        HStack(alignment: .top, spacing: 12) {
                            if showLineNumbers {
                                Text("\(idx + 1)")
                                    .font(fontFamily.swiftUIFont(size: max(9, effectiveFontSize * 0.88)))
                                    .foregroundStyle(.tertiary)
                                    .frame(width: 44, alignment: .trailing)
                            }
                            Text(highlightSyntax(line: line.isEmpty ? " " : line))
                                .font(fontFamily.swiftUIFont(size: effectiveFontSize))
                                .fixedSize(horizontal: true, vertical: false)
                                .textSelection(.enabled)
                        }
                        .padding(.horizontal, 4)
                        .background(isMatch ? Color.yellow.opacity(0.22) : Color.clear)
                        .clipShape(RoundedRectangle(cornerRadius: 3))
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(16)
            }

            PreviewStatusFooterBar(
                statsText: loc.text(
                    es: "\(cachedLines.count) líneas • \(RichPreviewIO.formatByteCount(initialText.utf8.count))",
                    en: "\(cachedLines.count) lines • \(RichPreviewIO.formatByteCount(initialText.utf8.count))"
                ),
                statusMessage: statusMessage,
                badgeText: language.uppercased(),
                badgeColor: .secondary,
                zoomPercent: zoomPercent,
                onZoomOut: { zoomPercent = max(50, zoomPercent - 15) },
                onZoomIn: { zoomPercent = min(250, zoomPercent + 15) },
                onSelectZoom: { zoomPercent = $0 },
                onZoomFit: { zoomPercent = 100 }
            )
        }
        .onAppear {
            cachedLines = initialText.components(separatedBy: .newlines)
        }
        .background {
            Group {
                Button("") { showSearchBar.toggle() }.keyboardShortcut("f", modifiers: .command)
                Button("") { zoomPercent = min(250, zoomPercent + 15) }.keyboardShortcut("=", modifiers: .command)
                Button("") { zoomPercent = max(50, zoomPercent - 15) }.keyboardShortcut("-", modifiers: .command)
                Button("") { zoomPercent = 100 }.keyboardShortcut("0", modifiers: .command)
            }
            .opacity(0)
            .allowsHitTesting(false)
        }
    }

    private func showToast(_ message: String) {
        statusMessage = message
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(2.4))
            if statusMessage == message { statusMessage = nil }
        }
    }

    private func highlightSyntax(line: String) -> AttributedString {
        var attr = AttributedString(line)
        let trimmed = line.trimmingCharacters(in: .whitespaces)
        if trimmed.hasPrefix("//") || trimmed.hasPrefix("#") || trimmed.hasPrefix("--") {
            attr.foregroundColor = .secondary
            return attr
        }

        let keywords = [
            "func", "let", "var", "struct", "class", "enum", "protocol", "import", "return",
            "if", "else", "for", "while", "switch", "case", "guard", "public", "private",
            "async", "await", "try", "catch", "throw", "def", "from", "const", "function",
            "export", "default", "true", "false", "null", "nil", "SELECT", "FROM", "WHERE"
        ]
        for kw in keywords {
            let pattern = "\\b\(NSRegularExpression.escapedPattern(for: kw))\\b"
            if let regex = try? NSRegularExpression(pattern: pattern) {
                let nsRange = NSRange(line.startIndex..., in: line)
                for match in regex.matches(in: line, range: nsRange) {
                    if let swiftRange = Range(match.range, in: line),
                       let attrRange = Range(swiftRange, in: attr) {
                        attr[attrRange].foregroundColor = .pink
                    }
                }
            }
        }
        if let strRegex = try? NSRegularExpression(pattern: "\"[^\"]*\"") {
            let nsRange = NSRange(line.startIndex..., in: line)
            for match in strRegex.matches(in: line, range: nsRange) {
                if let swiftRange = Range(match.range, in: line),
                   let attrRange = Range(swiftRange, in: attr) {
                    attr[attrRange].foregroundColor = .orange
                }
            }
        }
        return attr
    }
}

// MARK: - ============================================================================
// MARK: - SUBSISTEMA MARKDOWN (.md / .markdown)
// MARK: - ============================================================================

private enum MarkdownViewMode: String, CaseIterable, Identifiable, Sendable {
    case formatted
    case split
    case source

    var id: String { rawValue }
}

private struct MarkdownFrontmatterEntry: Equatable, Sendable {
    let key: String
    let value: String
}

private enum MarkdownBlock: Identifiable, Equatable, Sendable {
    case frontmatter(id: Int, entries: [MarkdownFrontmatterEntry], sourceLine: Int)
    case heading(id: Int, level: Int, text: String, slug: String, sourceLine: Int)
    case codeBlock(id: Int, language: String?, code: String, sourceLine: Int)
    case quote(id: Int, text: String, sourceLine: Int)
    case bullet(id: Int, indentLevel: Int, marker: String, checked: Bool?, text: String, sourceLine: Int)
    case image(id: Int, alt: String, path: String, sourceLine: Int)
    case table(id: Int, headers: [String], rows: [[String]], sourceLine: Int)
    case divider(id: Int, sourceLine: Int)
    case paragraph(id: Int, text: String, sourceLine: Int)

    var id: Int {
        switch self {
        case .frontmatter(let id, _, _),
             .heading(let id, _, _, _, _),
             .codeBlock(let id, _, _, _),
             .quote(let id, _, _),
             .bullet(let id, _, _, _, _, _),
             .image(let id, _, _, _),
             .table(let id, _, _, _),
             .divider(let id, _),
             .paragraph(let id, _, _):
            return id
        }
    }

    var sourceLine: Int {
        switch self {
        case .frontmatter(_, _, let line),
             .heading(_, _, _, _, let line),
             .codeBlock(_, _, _, let line),
             .quote(_, _, let line),
             .bullet(_, _, _, _, _, let line),
             .image(_, _, _, let line),
             .table(_, _, _, let line),
             .divider(_, let line),
             .paragraph(_, _, let line):
            return line
        }
    }

    var searchableText: String {
        switch self {
        case .frontmatter(_, let entries, _):
            return entries.map { "\($0.key): \($0.value)" }.joined(separator: " ")
        case .heading(_, _, let text, _, _):
            return text
        case .codeBlock(_, let lang, let code, _):
            return (lang ?? "") + "\n" + code
        case .quote(_, let text, _):
            return text
        case .bullet(_, _, _, _, let text, _):
            return text
        case .image(_, let alt, let path, _):
            return "\(alt) \(path)"
        case .table(_, let headers, let rows, _):
            return (headers + rows.flatMap { $0 }).joined(separator: " ")
        case .divider:
            return ""
        case .paragraph(_, let text, _):
            return text
        }
    }
}

private struct MarkdownHeadingItem: Identifiable, Equatable, Sendable {
    let id: Int
    let level: Int
    let text: String
    let slug: String
    let sourceLine: Int
}

private struct MarkdownLinkItem: Identifiable, Equatable, Sendable {
    let id: String
    let label: String
    let target: String
    let sourceLine: Int
    let isRemote: Bool
    let isAnchor: Bool
    let isBrokenLocal: Bool
    let resolvedURL: URL?
}

private struct MarkdownDocumentStats: Equatable, Sendable {
    let words: Int
    let characters: Int
    let charactersNoSpaces: Int
    let lines: Int
    let headings: Int
    let links: Int
    let codeBlocks: Int
    let tasksCompleted: Int
    let tasksTotal: Int
    let readingMinutes: Int
}

private struct MarkdownParseResult: Sendable {
    let blocks: [MarkdownBlock]
    let headings: [MarkdownHeadingItem]
    let links: [MarkdownLinkItem]
    let stats: MarkdownDocumentStats
}

private enum MarkdownDocumentParser {
    static func parse(_ rawText: String, baseDirectoryURL: URL?) -> MarkdownParseResult {
        let normalizedNewlines = rawText
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
        let lines = normalizedNewlines.components(separatedBy: "\n")

        var blocks: [MarkdownBlock] = []
        var headings: [MarkdownHeadingItem] = []
        var codeBlocksCount = 0
        var tasksTotal = 0
        var tasksCompleted = 0
        var nextID = 0

        func allocID() -> Int {
            defer { nextID += 1 }
            return nextID
        }

        var index = 0

        // 1. YAML Frontmatter opcional (`--- ... ---`)
        if lines.first?.trimmingCharacters(in: .whitespaces) == "---" {
            var endIdx: Int?
            for candidate in 1..<min(lines.count, 50) {
                let t = lines[candidate].trimmingCharacters(in: .whitespaces)
                if t == "---" || t == "..." {
                    endIdx = candidate
                    break
                }
            }
            if let endIdx, endIdx > 1 {
                var entries: [MarkdownFrontmatterEntry] = []
                for line in lines[1..<endIdx] {
                    let trimmed = line.trimmingCharacters(in: .whitespaces)
                    guard !trimmed.isEmpty, !trimmed.hasPrefix("#") else { continue }
                    if (line.hasPrefix(" ") || line.hasPrefix("\t")), !entries.isEmpty, !trimmed.hasPrefix("-") {
                        let lastIdx = entries.count - 1
                        let prev = entries[lastIdx].value
                        entries[lastIdx] = MarkdownFrontmatterEntry(
                            key: entries[lastIdx].key,
                            value: prev.isEmpty ? trimmed : "\(prev) \(trimmed)"
                        )
                    } else if let colonIdx = trimmed.firstIndex(of: ":") {
                        let key = String(trimmed[..<colonIdx]).trimmingCharacters(in: .whitespaces)
                        var val = String(trimmed[trimmed.index(after: colonIdx)...]).trimmingCharacters(in: .whitespaces)
                        if (val.hasPrefix("\"") && val.hasSuffix("\"")) || (val.hasPrefix("'") && val.hasSuffix("'")),
                           val.count >= 2 {
                            val = String(val.dropFirst().dropLast())
                        }
                        if val == "|" || val == ">" || val == "|-" || val == ">-" {
                            val = ""
                        }
                        if !key.isEmpty {
                            entries.append(MarkdownFrontmatterEntry(key: key, value: val))
                        }
                    }
                }
                if !entries.isEmpty {
                    blocks.append(.frontmatter(id: allocID(), entries: entries, sourceLine: 0))
                    index = endIdx + 1
                }
            }
        }

        var paragraphBuffer: [String] = []
        var paragraphStartLine: Int = 0
        func flushParagraph() {
            guard !paragraphBuffer.isEmpty else { return }
            let joined = paragraphBuffer.joined(separator: " ")
            blocks.append(.paragraph(id: allocID(), text: joined, sourceLine: paragraphStartLine))
            paragraphBuffer.removeAll(keepingCapacity: true)
        }

        while index < lines.count {
            let line = lines[index]
            let trimmed = line.trimmingCharacters(in: .whitespaces)

            if trimmed.isEmpty {
                flushParagraph()
                index += 1
                continue
            }

            // Bloque de código cercado (``` o ~~~)
            if let fence = codeFencePrefix(in: trimmed) {
                flushParagraph()
                let startLine = index
                let language = String(trimmed.dropFirst(fence.count)).trimmingCharacters(in: .whitespaces)
                var codeLines: [String] = []
                index += 1
                while index < lines.count {
                    let candidateTrimmed = lines[index].trimmingCharacters(in: .whitespaces)
                    if candidateTrimmed.hasPrefix(fence) {
                        index += 1
                        break
                    }
                    codeLines.append(lines[index])
                    index += 1
                }
                codeBlocksCount += 1
                blocks.append(.codeBlock(
                    id: allocID(),
                    language: language.isEmpty ? nil : language,
                    code: codeLines.joined(separator: "\n"),
                    sourceLine: startLine
                ))
                continue
            }

            // Imagen en línea independiente (`![alt](path)`)
            if let imageMatch = parseStandaloneImage(trimmed) {
                flushParagraph()
                blocks.append(.image(
                    id: allocID(),
                    alt: imageMatch.alt,
                    path: imageMatch.path,
                    sourceLine: index
                ))
                index += 1
                continue
            }

            // Divisor horizontal
            if isHorizontalRule(trimmed) {
                flushParagraph()
                blocks.append(.divider(id: allocID(), sourceLine: index))
                index += 1
                continue
            }

            // Encabezados (# hasta ######)
            if let heading = parseHeading(trimmed) {
                flushParagraph()
                let id = allocID()
                let slug = slugify(heading.text)
                blocks.append(.heading(
                    id: id,
                    level: heading.level,
                    text: heading.text,
                    slug: slug,
                    sourceLine: index
                ))
                headings.append(MarkdownHeadingItem(
                    id: id,
                    level: heading.level,
                    text: heading.text,
                    slug: slug,
                    sourceLine: index
                ))
                index += 1
                continue
            }

            // Tabla Markdown (`| ... |` + `| --- |`)
            if index + 1 < lines.count,
               trimmed.contains("|"),
               isTableSeparatorRow(lines[index + 1].trimmingCharacters(in: .whitespaces)) {
                flushParagraph()
                let startLine = index
                let headers = splitTableRow(trimmed)
                index += 2
                var rows: [[String]] = []
                while index < lines.count {
                    let rowTrimmed = lines[index].trimmingCharacters(in: .whitespaces)
                    if rowTrimmed.isEmpty || !rowTrimmed.contains("|") {
                        break
                    }
                    rows.append(splitTableRow(rowTrimmed))
                    index += 1
                }
                blocks.append(.table(id: allocID(), headers: headers, rows: rows, sourceLine: startLine))
                continue
            }

            // Citas (`> ...`)
            if trimmed.hasPrefix(">") {
                flushParagraph()
                let startLine = index
                var quoteLines: [String] = []
                while index < lines.count {
                    let qTrimmed = lines[index].trimmingCharacters(in: .whitespaces)
                    guard qTrimmed.hasPrefix(">") else { break }
                    var inner = String(qTrimmed.dropFirst())
                    if inner.hasPrefix(" ") {
                        inner.removeFirst()
                    }
                    quoteLines.append(inner)
                    index += 1
                }
                blocks.append(.quote(id: allocID(), text: quoteLines.joined(separator: "\n"), sourceLine: startLine))
                continue
            }

            // Listas (viñetas, tareas o numeradas)
            if let listItem = parseListItem(line: line) {
                flushParagraph()
                if let checked = listItem.checked {
                    tasksTotal += 1
                    if checked { tasksCompleted += 1 }
                }
                blocks.append(.bullet(
                    id: allocID(),
                    indentLevel: listItem.indentLevel,
                    marker: listItem.marker,
                    checked: listItem.checked,
                    text: listItem.text,
                    sourceLine: index
                ))
                index += 1
                continue
            }

            if paragraphBuffer.isEmpty {
                paragraphStartLine = index
            }
            paragraphBuffer.append(trimmed)
            index += 1
        }

        flushParagraph()

        let links = extractLinks(from: lines, baseDirectoryURL: baseDirectoryURL)
        let words = rawText.split { $0.isWhitespace || $0.isNewline }.count
        let chars = rawText.count
        let charsNoSpaces = rawText.filter { !$0.isWhitespace && !$0.isNewline }.count
        let readingMinutes = max(1, Int(ceil(Double(words) / 200.0)))

        let stats = MarkdownDocumentStats(
            words: words,
            characters: chars,
            charactersNoSpaces: charsNoSpaces,
            lines: max(1, lines.count),
            headings: headings.count,
            links: links.count,
            codeBlocks: codeBlocksCount,
            tasksCompleted: tasksCompleted,
            tasksTotal: tasksTotal,
            readingMinutes: words == 0 ? 0 : readingMinutes
        )

        return MarkdownParseResult(blocks: blocks, headings: headings, links: links, stats: stats)
    }

    static func normalizeInlineMarkup(_ text: String) -> String {
        var result = text
        result = result.replacingOccurrences(of: "<kbd>", with: "`")
        result = result.replacingOccurrences(of: "</kbd>", with: "`")
        result = result.replacingOccurrences(of: "<br>", with: "\n")
        result = result.replacingOccurrences(of: "<br/>", with: "\n")
        result = result.replacingOccurrences(of: "<br />", with: "\n")
        return result
    }

    static func slugify(_ heading: String) -> String {
        let lower = heading.lowercased()
            .folding(options: .diacriticInsensitive, locale: .current)
        var result = ""
        var lastWasDash = false
        for ch in lower {
            if ch.isLetter || ch.isNumber {
                result.append(ch)
                lastWasDash = false
            } else if (ch == " " || ch == "-" || ch == "_"), !lastWasDash, !result.isEmpty {
                result.append("-")
                lastWasDash = true
            }
        }
        return result.trimmingCharacters(in: CharacterSet(charactersIn: "-"))
    }

    static func resolveResourceURL(_ rawPath: String, baseDirectoryURL: URL?) -> URL? {
        let cleaned = rawPath.trimmingCharacters(in: CharacterSet(charactersIn: " <>\"'"))
        guard !cleaned.isEmpty else { return nil }
        if cleaned.hasPrefix("http://") || cleaned.hasPrefix("https://") || cleaned.hasPrefix("mailto:") {
            return URL(string: cleaned)
        }
        if cleaned.hasPrefix("file://") {
            return URL(string: cleaned)
        }
        if cleaned.hasPrefix("/") {
            return URL(fileURLWithPath: cleaned)
        }
        if let baseDirectoryURL {
            let decoded = cleaned.removingPercentEncoding ?? cleaned
            return baseDirectoryURL.appendingPathComponent(decoded).standardizedFileURL
        }
        return nil
    }

    private static func extractLinks(from lines: [String], baseDirectoryURL: URL?) -> [MarkdownLinkItem] {
        guard let regex = try? NSRegularExpression(pattern: "(?<!!)\\[([^\\]]+)\\]\\(([^\\)]+)\\)") else {
            return []
        }
        var results: [MarkdownLinkItem] = []
        var insideFence = false

        for (lineIdx, line) in lines.enumerated() {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.hasPrefix("```") || trimmed.hasPrefix("~~~") {
                insideFence.toggle()
                continue
            }
            if insideFence { continue }

            let nsLine = line as NSString
            let matches = regex.matches(in: line, range: NSRange(location: 0, length: nsLine.length))
            for (matchIdx, match) in matches.enumerated() {
                guard match.numberOfRanges >= 3 else { continue }
                let label = nsLine.substring(with: match.range(at: 1))
                var rawTarget = nsLine.substring(with: match.range(at: 2)).trimmingCharacters(in: .whitespaces)
                if let spaceIdx = rawTarget.firstIndex(of: " ") {
                    rawTarget = String(rawTarget[..<spaceIdx])
                }
                let isAnchor = rawTarget.hasPrefix("#")
                let isRemote = rawTarget.hasPrefix("http://") || rawTarget.hasPrefix("https://") || rawTarget.hasPrefix("mailto:")
                let resolved = isAnchor ? nil : resolveResourceURL(rawTarget, baseDirectoryURL: baseDirectoryURL)
                let isBrokenLocal: Bool
                if !isAnchor && !isRemote {
                    if let resolved, resolved.isFileURL {
                        let pathWithoutFragment = resolved.path.components(separatedBy: "#").first ?? resolved.path
                        isBrokenLocal = !FileManager.default.fileExists(atPath: pathWithoutFragment)
                    } else {
                        isBrokenLocal = true
                    }
                } else {
                    isBrokenLocal = false
                }
                results.append(MarkdownLinkItem(
                    id: "\(lineIdx)-\(matchIdx)-\(rawTarget)",
                    label: label,
                    target: rawTarget,
                    sourceLine: lineIdx,
                    isRemote: isRemote,
                    isAnchor: isAnchor,
                    isBrokenLocal: isBrokenLocal,
                    resolvedURL: resolved
                ))
            }
        }
        return results
    }

    private static func parseStandaloneImage(_ trimmed: String) -> (alt: String, path: String)? {
        guard trimmed.hasPrefix("!["), trimmed.hasSuffix(")") else { return nil }
        guard let closeBracket = trimmed.range(of: "](") else { return nil }
        let altStart = trimmed.index(trimmed.startIndex, offsetBy: 2)
        guard altStart <= closeBracket.lowerBound else { return nil }
        let alt = String(trimmed[altStart..<closeBracket.lowerBound])
        let pathEnd = trimmed.index(before: trimmed.endIndex)
        guard closeBracket.upperBound <= pathEnd else { return nil }
        var rawPath = String(trimmed[closeBracket.upperBound..<pathEnd]).trimmingCharacters(in: .whitespaces)
        // Eliminar título opcional `path "title"`
        if let quoteIdx = rawPath.firstIndex(of: "\"") {
            rawPath = String(rawPath[..<quoteIdx]).trimmingCharacters(in: .whitespaces)
        }
        if rawPath.hasPrefix("<") && rawPath.hasSuffix(">") && rawPath.count >= 2 {
            rawPath = String(rawPath.dropFirst().dropLast())
        }
        guard !rawPath.isEmpty else { return nil }
        return (alt, rawPath)
    }

    private static func codeFencePrefix(in trimmed: String) -> String? {
        if trimmed.hasPrefix("```") { return "```" }
        if trimmed.hasPrefix("~~~") { return "~~~" }
        return nil
    }

    private static func isHorizontalRule(_ trimmed: String) -> Bool {
        let cleaned = trimmed.replacingOccurrences(of: " ", with: "")
        guard cleaned.count >= 3 else { return false }
        return cleaned.allSatisfy { $0 == "-" }
            || cleaned.allSatisfy { $0 == "*" }
            || cleaned.allSatisfy { $0 == "_" }
    }

    private static func parseHeading(_ trimmed: String) -> (level: Int, text: String)? {
        var hashes = 0
        for ch in trimmed {
            if ch == "#" { hashes += 1 } else { break }
        }
        guard (1...6).contains(hashes) else { return nil }
        let rest = String(trimmed.dropFirst(hashes))
        guard rest.hasPrefix(" ") else { return nil }
        return (hashes, rest.trimmingCharacters(in: .whitespaces))
    }

    private static func parseListItem(
        line: String
    ) -> (indentLevel: Int, marker: String, checked: Bool?, text: String)? {
        var spaces = 0
        for ch in line {
            if ch == " " {
                spaces += 1
            } else if ch == "\t" {
                spaces += 2
            } else {
                break
            }
        }
        let indentLevel = min(spaces / 2, 4)
        let trimmed = line.trimmingCharacters(in: .whitespaces)

        for prefix in ["- ", "* ", "+ "] {
            if trimmed.hasPrefix(prefix) {
                let body = String(trimmed.dropFirst(2))
                if body.hasPrefix("[ ] ") {
                    return (indentLevel, "•", false, String(body.dropFirst(4)))
                }
                if body.hasPrefix("[x] ") || body.hasPrefix("[X] ") {
                    return (indentLevel, "•", true, String(body.dropFirst(4)))
                }
                return (indentLevel, "•", nil, body)
            }
        }

        if let dotIndex = trimmed.firstIndex(of: "."), dotIndex > trimmed.startIndex {
            let numberPart = trimmed[..<dotIndex]
            let afterDot = trimmed.index(after: dotIndex)
            if afterDot < trimmed.endIndex,
               trimmed[afterDot] == " ",
               numberPart.allSatisfy(\.isNumber) {
                let textStart = trimmed.index(after: afterDot)
                return (indentLevel, "\(numberPart).", nil, String(trimmed[textStart...]))
            }
        }
        return nil
    }

    private static func isTableSeparatorRow(_ trimmed: String) -> Bool {
        guard trimmed.contains("-") && trimmed.contains("|") else { return false }
        let allowed = CharacterSet(charactersIn: "|-: ")
        return trimmed.unicodeScalars.allSatisfy { allowed.contains($0) }
    }

    private static func splitTableRow(_ trimmed: String) -> [String] {
        var work = trimmed
        if work.hasPrefix("|") { work.removeFirst() }
        if work.hasSuffix("|") { work.removeLast() }
        return work.components(separatedBy: "|").map { $0.trimmingCharacters(in: .whitespaces) }
    }
}

private enum MarkdownExportRenderer {
    static func escapeHTML(_ text: String) -> String {
        text.replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
            .replacingOccurrences(of: "\"", with: "&quot;")
    }

    static func renderInlineHTML(_ raw: String) -> String {
        var out = escapeHTML(raw)
        // Enlaces `[label](url)`
        if let linkRegex = try? NSRegularExpression(pattern: "\\[([^\\]]+)\\]\\(([^\\)]+)\\)") {
            let range = NSRange(out.startIndex..., in: out)
            out = linkRegex.stringByReplacingMatches(in: out, range: range, withTemplate: "<a href=\"$2\">$1</a>")
        }
        // Código inline
        if let codeRegex = try? NSRegularExpression(pattern: "`([^`]+)`") {
            let range = NSRange(out.startIndex..., in: out)
            out = codeRegex.stringByReplacingMatches(in: out, range: range, withTemplate: "<code>$1</code>")
        }
        // Negrita
        if let boldRegex = try? NSRegularExpression(pattern: "\\*\\*([^*]+)\\*\\*") {
            let range = NSRange(out.startIndex..., in: out)
            out = boldRegex.stringByReplacingMatches(in: out, range: range, withTemplate: "<strong>$1</strong>")
        }
        // Tachado
        if let strikeRegex = try? NSRegularExpression(pattern: "~~([^~]+)~~") {
            let range = NSRange(out.startIndex..., in: out)
            out = strikeRegex.stringByReplacingMatches(in: out, range: range, withTemplate: "<del>$1</del>")
        }
        // Cursiva
        if let italicRegex = try? NSRegularExpression(pattern: "(?<!\\*)\\*([^*]+)\\*(?!\\*)") {
            let range = NSRange(out.startIndex..., in: out)
            out = italicRegex.stringByReplacingMatches(in: out, range: range, withTemplate: "<em>$1</em>")
        }
        return out
    }

    static func renderBodyHTML(blocks: [MarkdownBlock], baseDirectoryURL: URL?) -> String {
        var parts: [String] = []
        for block in blocks {
            switch block {
            case .frontmatter(_, let entries, _):
                let rows = entries.map { "<tr><th>\(escapeHTML($0.key))</th><td>\(escapeHTML($0.value))</td></tr>" }.joined()
                parts.append("<table class=\"frontmatter\">\(rows)</table>")
            case .heading(_, let level, let text, let slug, _):
                let lvl = max(1, min(6, level))
                parts.append("<h\(lvl) id=\"\(escapeHTML(slug))\">\(renderInlineHTML(text))</h\(lvl)>")
            case .codeBlock(_, let lang, let code, _):
                let cls = (lang?.isEmpty == false) ? " class=\"language-\(escapeHTML(lang!))\"" : ""
                parts.append("<pre><code\(cls)>\(escapeHTML(code))</code></pre>")
            case .quote(_, let text, _):
                parts.append("<blockquote>\(renderInlineHTML(text).replacingOccurrences(of: "\n", with: "<br>"))</blockquote>")
            case .bullet(_, let indent, let marker, let checked, let text, _):
                let pad = indent * 18
                let prefix: String
                if let checked {
                    prefix = checked ? "☑ " : "☐ "
                } else {
                    prefix = "\(escapeHTML(marker)) "
                }
                parts.append("<div class=\"list-item\" style=\"margin-left:\(pad)px;\">\(prefix)\(renderInlineHTML(text))</div>")
            case .image(_, let alt, let path, _):
                let src = MarkdownDocumentParser.resolveResourceURL(path, baseDirectoryURL: baseDirectoryURL)?.absoluteString ?? path
                parts.append("<figure><img src=\"\(escapeHTML(src))\" alt=\"\(escapeHTML(alt))\" style=\"max-width:100%;height:auto;\" /><figcaption>\(escapeHTML(alt))</figcaption></figure>")
            case .table(_, let headers, let rows, _):
                let headHTML = headers.map { "<th>\(renderInlineHTML($0))</th>" }.joined()
                let bodyHTML = rows.map { row in
                    let cells = (0..<headers.count).map { idx in
                        "<td>\(renderInlineHTML(idx < row.count ? row[idx] : ""))</td>"
                    }.joined()
                    return "<tr>\(cells)</tr>"
                }.joined()
                parts.append("<table><thead><tr>\(headHTML)</tr></thead><tbody>\(bodyHTML)</tbody></table>")
            case .divider:
                parts.append("<hr />")
            case .paragraph(_, let text, _):
                parts.append("<p>\(renderInlineHTML(text))</p>")
            }
        }
        return parts.joined(separator: "\n")
    }

    static func renderStyledHTML(
        blocks: [MarkdownBlock],
        title: String,
        baseDirectoryURL: URL?,
        fontFamily: PreviewFontFamily,
        fontSize: Double
    ) -> String {
        let cssFont: String = switch fontFamily {
        case .system, .sfPro:
            "-apple-system, BlinkMacSystemFont, 'SF Pro Text', 'Helvetica Neue', sans-serif"
        case .sfMono:
            "ui-monospace, 'SF Mono', Menlo, monospace"
        default:
            "'\(fontFamily.familyName)', -apple-system, sans-serif"
        }
        let body = renderBodyHTML(blocks: blocks, baseDirectoryURL: baseDirectoryURL)
        return """
        <!DOCTYPE html>
        <html lang="en">
        <head>
        <meta charset="utf-8" />
        <title>\(escapeHTML(title))</title>
        <style>
        body {
            font-family: \(cssFont);
            font-size: \(Int(fontSize.rounded()))px;
            line-height: 1.6;
            color: #1f2328;
            max-width: 780px;
            margin: 32px auto;
            padding: 0 24px;
        }
        h1, h2, h3, h4 { margin-top: 1.4em; margin-bottom: 0.5em; line-height: 1.25; }
        h1, h2 { border-bottom: 1px solid #d8dee4; padding-bottom: 0.25em; }
        code { background: #f3f4f6; padding: 2px 5px; border-radius: 4px; font-family: ui-monospace, Menlo, monospace; font-size: 0.9em; }
        pre { background: #f6f8fa; padding: 12px 14px; border-radius: 8px; overflow-x: auto; border: 1px solid #e5e7eb; }
        pre code { background: transparent; padding: 0; }
        blockquote { border-left: 3px solid #3b82f6; margin: 12px 0; padding: 4px 14px; color: #57606a; }
        table { border-collapse: collapse; width: 100%; margin: 14px 0; }
        th, td { border: 1px solid #d0d7de; padding: 6px 10px; text-align: left; }
        th { background: #f6f8fa; font-weight: 600; }
        hr { border: none; border-top: 1px solid #d8dee4; margin: 20px 0; }
        .list-item { margin: 4px 0; }
        figure { margin: 16px 0; }
        figcaption { font-size: 0.85em; color: #6b7280; margin-top: 4px; }
        </style>
        </head>
        <body>
        \(body)
        </body>
        </html>
        """
    }

    static func renderPlainText(blocks: [MarkdownBlock]) -> String {
        var lines: [String] = []
        for block in blocks {
            switch block {
            case .frontmatter(_, let entries, _):
                for entry in entries {
                    lines.append("\(entry.key): \(entry.value)")
                }
                lines.append("")
            case .heading(_, _, let text, _, _):
                lines.append(stripInlineMarkdown(text))
                lines.append("")
            case .codeBlock(_, _, let code, _):
                lines.append(code)
                lines.append("")
            case .quote(_, let text, _):
                lines.append("> \(stripInlineMarkdown(text))")
                lines.append("")
            case .bullet(_, let indent, let marker, let checked, let text, _):
                let pad = String(repeating: "  ", count: indent)
                let box = checked.map { $0 ? "[x] " : "[ ] " } ?? "\(marker) "
                lines.append("\(pad)\(box)\(stripInlineMarkdown(text))")
            case .image(_, let alt, let path, _):
                lines.append(alt.isEmpty ? "[\(path)]" : "[\(alt)] (\(path))")
            case .table(_, let headers, let rows, _):
                lines.append(headers.map(stripInlineMarkdown).joined(separator: "\t"))
                for row in rows {
                    lines.append(row.map(stripInlineMarkdown).joined(separator: "\t"))
                }
                lines.append("")
            case .divider:
                lines.append("────────────────────────")
            case .paragraph(_, let text, _):
                lines.append(stripInlineMarkdown(text))
                lines.append("")
            }
        }
        return lines.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func stripInlineMarkdown(_ raw: String) -> String {
        let normalized = MarkdownDocumentParser.normalizeInlineMarkup(raw)
        if let attr = try? AttributedString(
            markdown: normalized,
            options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace)
        ) {
            return String(attr.characters)
        }
        return normalized
    }
}

@MainActor
@Observable
private final class MarkdownDocumentStore {
    var currentFileURL: URL
    var text: String
    var savedText: String
    var wasTruncated: Bool

    // Caché de parseo (nunca se re-parsea en `body`)
    var blocks: [MarkdownBlock] = []
    var headings: [MarkdownHeadingItem] = []
    var links: [MarkdownLinkItem] = []
    var stats: MarkdownDocumentStats = MarkdownDocumentStats(
        words: 0, characters: 0, charactersNoSpaces: 0, lines: 1,
        headings: 0, links: 0, codeBlocks: 0, tasksCompleted: 0, tasksTotal: 0, readingMinutes: 0
    )

    // Modos y preferencias visuales
    var viewMode: MarkdownViewMode = .formatted
    var fontFamily: PreviewFontFamily = .system
    var fontSize: Double = 14
    var zoomPercent: Int = 100
    var isPaperMode: Bool = true
    var wordWrap: Bool = true
    var showLineNumbers: Bool = true
    var showTOCSidebar: Bool = false
    var showFormatStrip: Bool = true
    var showFindBar: Bool = false

    // Búsqueda y reemplazo
    var findQuery: String = ""
    var replaceQuery: String = ""
    var findCaseSensitive: Bool = false
    var matchRanges: [NSRange] = []
    var activeMatchIndex: Int = 0
    var matchingBlockIDs: [Int] = []

    // Navegación TOC
    var scrollTargetBlockID: Int? = nil
    var highlightedHeadingID: Int? = nil

    // Historial Undo/Redo
    private var undoStack: [String] = []
    private var redoStack: [String] = []
    private var lastTypingUndoTime: Date = .distantPast

    // Estado y feedback
    var statusMessage: String? = nil
    var statusIsError: Bool = false
    var copiedCodeBlockID: Int? = nil

    private var loc: LocalizationManager { LocalizationManager.shared }

    init(fileURL: URL, initialText: String, wasTruncated: Bool) {
        self.currentFileURL = fileURL
        self.text = initialText
        self.savedText = initialText
        self.wasTruncated = wasTruncated
        reparse()
    }

    var isDirty: Bool { text != savedText }
    var canUndo: Bool { !undoStack.isEmpty }
    var canRedo: Bool { !redoStack.isEmpty }
    var baseDirectoryURL: URL { currentFileURL.deletingLastPathComponent() }

    var effectiveBaseFontSize: CGFloat {
        max(8, min(52, CGFloat(fontSize) * CGFloat(zoomPercent) / 100.0))
    }

    var matchStatusLabel: String? {
        guard !findQuery.isEmpty else { return nil }
        if matchRanges.isEmpty { return "0 / 0" }
        return "\(min(activeMatchIndex + 1, matchRanges.count)) / \(matchRanges.count)"
    }

    func reparse() {
        let parsed = MarkdownDocumentParser.parse(text, baseDirectoryURL: baseDirectoryURL)
        blocks = parsed.blocks
        headings = parsed.headings
        links = parsed.links
        stats = parsed.stats
        recomputeFindMatches(preserveIndex: true)
    }

    func applyUserTyping(_ newText: String) {
        guard newText != text else { return }
        let now = Date()
        if now.timeIntervalSince(lastTypingUndoTime) > 1.2 || abs(newText.count - text.count) > 12 {
            pushUndoSnapshot(text)
            lastTypingUndoTime = now
        }
        text = newText
        reparse()
    }

    func applyMutation(_ newText: String) {
        guard newText != text else { return }
        pushUndoSnapshot(text)
        lastTypingUndoTime = .distantPast
        text = newText
        reparse()
    }

    private func pushUndoSnapshot(_ snapshot: String) {
        if undoStack.last == snapshot { return }
        undoStack.append(snapshot)
        if undoStack.count > 60 {
            undoStack.removeFirst()
        }
        redoStack.removeAll()
    }

    func undo() {
        guard let previous = undoStack.popLast() else { return }
        redoStack.append(text)
        text = previous
        reparse()
    }

    func redo() {
        guard let next = redoStack.popLast() else { return }
        undoStack.append(text)
        text = next
        reparse()
    }

    func toggleTaskCheckbox(atSourceLine lineIndex: Int) {
        let normalized = text.replacingOccurrences(of: "\r\n", with: "\n")
        var lines = normalized.components(separatedBy: "\n")
        guard lineIndex >= 0, lineIndex < lines.count else { return }
        let line = lines[lineIndex]
        if let range = line.range(of: "[ ] ") {
            lines[lineIndex] = line.replacingCharacters(in: range, with: "[x] ")
        } else if let range = line.range(of: "[x] ") {
            lines[lineIndex] = line.replacingCharacters(in: range, with: "[ ] ")
        } else if let range = line.range(of: "[X] ") {
            lines[lineIndex] = line.replacingCharacters(in: range, with: "[ ] ")
        } else {
            return
        }
        applyMutation(lines.joined(separator: "\n"))
        showToast(loc.text(es: "Tarea actualizada", en: "Task updated"))
    }

    func recomputeFindMatches(preserveIndex: Bool = false) {
        guard !findQuery.isEmpty else {
            matchRanges = []
            matchingBlockIDs = []
            activeMatchIndex = 0
            return
        }
        matchRanges = RichPreviewIO.findAllNSRanges(query: findQuery, in: text, caseSensitive: findCaseSensitive)
        let options: String.CompareOptions = findCaseSensitive ? [] : [.caseInsensitive]
        matchingBlockIDs = blocks.compactMap { block in
            block.searchableText.range(of: findQuery, options: options) != nil ? block.id : nil
        }
        if !preserveIndex || activeMatchIndex >= matchRanges.count {
            activeMatchIndex = 0
        }
    }

    func navigateMatch(delta: Int, controller: RichSourceEditorController) {
        recomputeFindMatches(preserveIndex: true)
        if viewMode == .formatted {
            guard !matchingBlockIDs.isEmpty else { return }
            let count = matchingBlockIDs.count
            activeMatchIndex = (activeMatchIndex + delta + count) % count
            scrollTargetBlockID = matchingBlockIDs[activeMatchIndex]
        } else {
            guard !matchRanges.isEmpty else { return }
            let count = matchRanges.count
            activeMatchIndex = (activeMatchIndex + delta + count) % count
            controller.selectAndScroll(range: matchRanges[activeMatchIndex])
            if !matchingBlockIDs.isEmpty {
                scrollTargetBlockID = matchingBlockIDs[min(activeMatchIndex, matchingBlockIDs.count - 1)]
            }
        }
    }

    func replaceCurrent(controller: RichSourceEditorController) {
        recomputeFindMatches(preserveIndex: true)
        guard !matchRanges.isEmpty else { return }
        let idx = min(activeMatchIndex, matchRanges.count - 1)
        let range = matchRanges[idx]
        let nsText = text as NSString
        let updated = nsText.replacingCharacters(in: range, with: replaceQuery)
        applyMutation(updated)
        if !matchRanges.isEmpty {
            let nextIdx = min(idx, matchRanges.count - 1)
            activeMatchIndex = nextIdx
            if viewMode != .formatted {
                controller.selectAndScroll(range: matchRanges[nextIdx])
            }
        }
        showToast(loc.text(es: "Reemplazo aplicado", en: "Replaced match"))
    }

    func replaceAll() {
        recomputeFindMatches(preserveIndex: false)
        guard !matchRanges.isEmpty else { return }
        let count = matchRanges.count
        let options: String.CompareOptions = findCaseSensitive ? [] : [.caseInsensitive]
        let updated = text.replacingOccurrences(of: findQuery, with: replaceQuery, options: options)
        applyMutation(updated)
        showToast(loc.text(es: "\(count) coincidencias reemplazadas", en: "Replaced \(count) matches"))
    }

    func jumpToHeading(_ heading: MarkdownHeadingItem, controller: RichSourceEditorController) {
        scrollTargetBlockID = heading.id
        highlightedHeadingID = heading.id
        if viewMode != .formatted {
            controller.jumpToLine(heading.sourceLine + 1, column: 1)
        }
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(1.5))
            if highlightedHeadingID == heading.id {
                highlightedHeadingID = nil
            }
        }
    }

    func insertDateTimestamp(controller: RichSourceEditorController) {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd HH:mm"
        let stamp = formatter.string(from: Date())
        if viewMode == .formatted {
            viewMode = .split
        }
        controller.insertAtCursor(stamp, fallbackText: text) { [weak self] newText in
            self?.applyMutation(newText)
        }
        showToast(loc.text(es: "Fecha insertada", en: "Timestamp inserted"))
    }

    func insertAutoGeneratedTOC(controller: RichSourceEditorController) {
        guard !headings.isEmpty else {
            showToast(loc.text(es: "No hay encabezados para generar el índice", en: "No headings found for TOC"), isError: true)
            return
        }
        let minLevel = headings.map(\.level).min() ?? 1
        var lines: [String] = [loc.text(es: "## Tabla de contenidos", en: "## Table of Contents"), ""]
        for item in headings {
            let indent = String(repeating: "  ", count: max(0, item.level - minLevel))
            lines.append("\(indent)- [\(item.text)](#\(item.slug))")
        }
        lines.append("")
        let tocBlock = lines.joined(separator: "\n")
        if viewMode == .formatted {
            viewMode = .split
        }
        controller.insertAtCursor(tocBlock, fallbackText: text) { [weak self] newText in
            self?.applyMutation(newText)
        }
        showToast(loc.text(es: "Índice (TOC) generado", en: "TOC block generated"))
    }

    // MARK: - Guardado, Copiado, Exportación e Impresión

    func save() {
        if wasTruncated {
            showToast(
                loc.text(es: "Archivo truncado: usa Guardar como… para no perder contenido", en: "Truncated file: use Save As… to avoid data loss"),
                isError: true
            )
            saveAs()
            return
        }
        do {
            try RichPreviewIO.writeUTF8(text, to: currentFileURL)
            savedText = text
            showToast(loc.text(es: "Markdown guardado", en: "Markdown saved"))
        } catch {
            showToast(
                loc.text(es: "No se pudo guardar: \(error.localizedDescription)", en: "Could not save: \(error.localizedDescription)"),
                isError: true
            )
        }
    }

    func saveAs() {
        let mdType = UTType(filenameExtension: "md") ?? .plainText
        guard let url = RichPreviewIO.presentSavePanel(
            defaultName: currentFileURL.lastPathComponent,
            directoryURL: baseDirectoryURL,
            title: loc.text(es: "Guardar Markdown como…", en: "Save Markdown As…"),
            contentTypes: [mdType, .html, .rtf, .pdf, .plainText]
        ) else { return }

        let targetExt = url.pathExtension.lowercased()
        do {
            switch targetExt {
            case "html", "htm":
                let html = MarkdownExportRenderer.renderStyledHTML(
                    blocks: blocks, title: url.deletingPathExtension().lastPathComponent,
                    baseDirectoryURL: baseDirectoryURL, fontFamily: fontFamily, fontSize: fontSize
                )
                try RichPreviewIO.writeUTF8(html, to: url)
            case "pdf":
                try exportPDF(to: url)
            case "rtf":
                try exportRTF(to: url)
            case "txt":
                try RichPreviewIO.writeUTF8(MarkdownExportRenderer.renderPlainText(blocks: blocks), to: url)
            default:
                try RichPreviewIO.writeUTF8(text, to: url)
                currentFileURL = url
                savedText = text
                wasTruncated = false
            }
            showToast(loc.text(es: "Guardado en \(url.lastPathComponent)", en: "Saved to \(url.lastPathComponent)"))
        } catch {
            showToast(error.localizedDescription, isError: true)
        }
    }

    func exportHTML() {
        let baseName = currentFileURL.deletingPathExtension().lastPathComponent
        guard let url = RichPreviewIO.presentSavePanel(
            defaultName: "\(baseName).html",
            directoryURL: baseDirectoryURL,
            title: loc.text(es: "Exportar a HTML estilizado", en: "Export Styled HTML"),
            contentTypes: [.html]
        ) else { return }
        do {
            let html = MarkdownExportRenderer.renderStyledHTML(
                blocks: blocks, title: baseName,
                baseDirectoryURL: baseDirectoryURL, fontFamily: fontFamily, fontSize: fontSize
            )
            try RichPreviewIO.writeUTF8(html, to: url)
            showToast(loc.text(es: "HTML exportado", en: "Exported HTML"))
        } catch {
            showToast(error.localizedDescription, isError: true)
        }
    }

    func exportPDF() {
        let baseName = currentFileURL.deletingPathExtension().lastPathComponent
        guard let url = RichPreviewIO.presentSavePanel(
            defaultName: "\(baseName).pdf",
            directoryURL: baseDirectoryURL,
            title: loc.text(es: "Exportar a PDF", en: "Export to PDF"),
            contentTypes: [.pdf]
        ) else { return }
        do {
            try exportPDF(to: url)
            showToast(loc.text(es: "PDF exportado", en: "Exported PDF"))
        } catch {
            showToast(error.localizedDescription, isError: true)
        }
    }

    private func exportPDF(to url: URL) throws {
        let attr = buildPrintableAttributedString()
        try RichPreviewIO.exportAttributedStringAsPDF(attr, to: url)
    }

    func exportRTF() {
        let baseName = currentFileURL.deletingPathExtension().lastPathComponent
        guard let url = RichPreviewIO.presentSavePanel(
            defaultName: "\(baseName).rtf",
            directoryURL: baseDirectoryURL,
            title: loc.text(es: "Exportar a RTF", en: "Export to RTF"),
            contentTypes: [.rtf]
        ) else { return }
        do {
            try exportRTF(to: url)
            showToast(loc.text(es: "RTF exportado", en: "Exported RTF"))
        } catch {
            showToast(error.localizedDescription, isError: true)
        }
    }

    private func exportRTF(to url: URL) throws {
        let attr = buildPrintableAttributedString()
        let data = try attr.data(
            from: NSRange(location: 0, length: attr.length),
            documentAttributes: [.documentType: NSAttributedString.DocumentType.rtf]
        )
        try data.write(to: url, options: .atomic)
    }

    func exportPlainText() {
        let baseName = currentFileURL.deletingPathExtension().lastPathComponent
        guard let url = RichPreviewIO.presentSavePanel(
            defaultName: "\(baseName).txt",
            directoryURL: baseDirectoryURL,
            title: loc.text(es: "Exportar texto plano", en: "Export Plain Text"),
            contentTypes: [.plainText]
        ) else { return }
        do {
            try RichPreviewIO.writeUTF8(MarkdownExportRenderer.renderPlainText(blocks: blocks), to: url)
            showToast(loc.text(es: "Texto exportado", en: "Exported Plain Text"))
        } catch {
            showToast(error.localizedDescription, isError: true)
        }
    }

    func printDocument() {
        let attr = buildPrintableAttributedString()
        RichPreviewIO.printAttributedString(attr, jobTitle: currentFileURL.lastPathComponent)
    }

    private func buildPrintableAttributedString() -> NSAttributedString {
        let html = MarkdownExportRenderer.renderStyledHTML(
            blocks: blocks,
            title: currentFileURL.deletingPathExtension().lastPathComponent,
            baseDirectoryURL: baseDirectoryURL,
            fontFamily: fontFamily,
            fontSize: fontSize
        )
        if let attr = RichPreviewIO.attributedStringFromHTML(html) {
            return attr
        }
        return NSAttributedString(
            string: MarkdownExportRenderer.renderPlainText(blocks: blocks),
            attributes: [.font: fontFamily.nsFont(size: CGFloat(fontSize))]
        )
    }

    func copyRawMarkdown() {
        RichPreviewIO.copyText(text)
        showToast(loc.text(es: "Markdown copiado", en: "Raw Markdown copied"))
    }

    func copyRenderedPlainText() {
        RichPreviewIO.copyText(MarkdownExportRenderer.renderPlainText(blocks: blocks))
        showToast(loc.text(es: "Texto plano copiado", en: "Rendered plain text copied"))
    }

    func copyCleanHTML() {
        let html = MarkdownExportRenderer.renderBodyHTML(blocks: blocks, baseDirectoryURL: baseDirectoryURL)
        RichPreviewIO.copyText(html)
        showToast(loc.text(es: "HTML limpio copiado", en: "Clean HTML copied"))
    }

    func copyFilePath() {
        RichPreviewIO.copyText(currentFileURL.path)
        showToast(loc.text(es: "Ruta copiada", en: "File path copied"))
    }

    func copyCodeBlock(id: Int, code: String) {
        RichPreviewIO.copyText(code)
        copiedCodeBlockID = id
        showToast(loc.text(es: "Bloque de código copiado", en: "Code block copied"))
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(1.8))
            if copiedCodeBlockID == id {
                copiedCodeBlockID = nil
            }
        }
    }

    func showToast(_ message: String, isError: Bool = false) {
        statusMessage = message
        statusIsError = isError
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(2.8))
            if statusMessage == message {
                statusMessage = nil
                statusIsError = false
            }
        }
    }
}

// MARK: - Vista Principal de Markdown (.md / .markdown)

private struct MarkdownRichPreviewView: View {
    @ViewState private var store: MarkdownDocumentStore
    @ViewState private var editorController = RichSourceEditorController()
    @ViewState private var showStatsPopover: Bool = false
    @ViewState private var showLinksPopover: Bool = false

    private var loc: LocalizationManager { LocalizationManager.shared }

    init(fileURL: URL, initialText: String, wasTruncated: Bool) {
        _store = ViewState(initialValue: MarkdownDocumentStore(
            fileURL: fileURL,
            initialText: initialText,
            wasTruncated: wasTruncated
        ))
    }

    private var isEditorVisible: Bool {
        store.viewMode == .source || store.viewMode == .split
    }

    private var footerStatsText: String {
        let s = store.stats
        var parts: [String] = [
            loc.text(es: "\(s.words) palabras", en: "\(s.words) words"),
            loc.text(es: "\(s.lines) líneas", en: "\(s.lines) lines"),
            loc.text(es: "~\(s.readingMinutes) min lectura", en: "~\(s.readingMinutes) min read")
        ]
        if s.tasksTotal > 0 {
            parts.append(loc.text(es: "Tareas \(s.tasksCompleted)/\(s.tasksTotal)", en: "Tasks \(s.tasksCompleted)/\(s.tasksTotal)"))
        }
        parts.append("UTF-8")
        return parts.joined(separator: " • ")
    }

    var body: some View {
        VStack(spacing: 0) {
            markdownRibbon

            if store.showFindBar {
                markdownFindReplaceBar
            }

            HStack(spacing: 0) {
                if store.showTOCSidebar {
                    markdownTOCSidebar
                    Divider()
                }

                markdownContentArea
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            PreviewStatusFooterBar(
                statsText: footerStatsText,
                statusMessage: store.statusMessage,
                isError: store.statusIsError,
                badgeText: store.isDirty
                    ? loc.text(es: "Markdown • Sin guardar", en: "Markdown • Unsaved")
                    : "Markdown",
                badgeColor: store.isDirty ? PreviewRibbonPalette.dirtyIndicatorColor : PreviewRibbonPalette.markdownAccent,
                zoomPercent: store.zoomPercent,
                onZoomOut: { store.zoomPercent = max(50, store.zoomPercent - 15) },
                onZoomIn: { store.zoomPercent = min(250, store.zoomPercent + 15) },
                onSelectZoom: { store.zoomPercent = $0 },
                onZoomFit: { store.zoomPercent = 100 }
            )
        }
        .background {
            Group {
                Button("") { store.save() }.keyboardShortcut("s", modifiers: .command)
                Button("") { store.saveAs() }.keyboardShortcut("s", modifiers: [.command, .shift])
                Button("") {
                    store.showFindBar.toggle()
                    store.recomputeFindMatches(preserveIndex: true)
                }.keyboardShortcut("f", modifiers: .command)
                Button("") { store.printDocument() }.keyboardShortcut("p", modifiers: .command)
                Button("") { store.zoomPercent = min(250, store.zoomPercent + 15) }.keyboardShortcut("=", modifiers: .command)
                Button("") { store.zoomPercent = max(50, store.zoomPercent - 15) }.keyboardShortcut("-", modifiers: .command)
                Button("") { store.zoomPercent = 100 }.keyboardShortcut("0", modifiers: .command)
            }
            .opacity(0)
            .allowsHitTesting(false)
        }
    }

    // MARK: - Cinta Unificada Markdown (Fila 1 + Fila 2 de Formato, posiciones fijas idénticas a todos los visores)

    private var markdownRibbon: some View {
        PreviewRibbonContainer(
            accentColor: PreviewRibbonPalette.markdownAccent,
            isSecondaryExpanded: Binding(
                get: { store.showFormatStrip },
                set: { store.showFormatStrip = $0 }
            ),
            secondaryToggleTitle: loc.text(es: "Formato", en: "Format")
        ) {
            markdownPrimaryToolbarItems
        } secondary: {
            markdownSecondaryRibbonItems
        }
    }

    @ViewBuilder
    private var markdownPrimaryToolbarItems: some View {
        // 1. Guardar (⌘S) + Guardar como… (⇧⌘S)
        PreviewSaveActionGroup(
            isDirty: store.isDirty,
            accentColor: PreviewRibbonPalette.markdownAccent,
            onSave: { store.save() },
            onSaveAs: { store.saveAs() }
        )

        PreviewRibbonDivider()

        // 2. Deshacer / Rehacer
        PreviewRibbonIconButton(
            "arrow.uturn.backward",
            accentColor: PreviewRibbonPalette.markdownAccent,
            help: loc.text(es: "Deshacer (⌘Z)", en: "Undo (⌘Z)"),
            disabled: !store.canUndo
        ) {
            store.undo()
        }

        PreviewRibbonIconButton(
            "arrow.uturn.forward",
            accentColor: PreviewRibbonPalette.markdownAccent,
            help: loc.text(es: "Rehacer (⇧⌘Z)", en: "Redo (⇧⌘Z)"),
            disabled: !store.canRedo
        ) {
            store.redo()
        }

        PreviewRibbonDivider()

        // 3. Menú unificado de Copiar
        PreviewCopyActionMenu {
            Button {
                store.copyRawMarkdown()
            } label: {
                Label(loc.text(es: "Copiar Markdown original", en: "Copy Raw Markdown"), systemImage: "doc.plaintext")
            }
            Button {
                store.copyRenderedPlainText()
            } label: {
                Label(loc.text(es: "Copiar texto plano renderizado", en: "Copy Rendered Plain Text"), systemImage: "text.alignleft")
            }
            Button {
                store.copyCleanHTML()
            } label: {
                Label(loc.text(es: "Copiar HTML limpio", en: "Copy Clean HTML"), systemImage: "chevron.left.forwardslash.chevron.right")
            }
            Divider()
            Button {
                store.copyFilePath()
            } label: {
                Label(loc.text(es: "Copiar ruta del archivo", en: "Copy File Path"), systemImage: "link")
            }
        }

        PreviewRibbonDivider()

        // 4. Zoom unificado (50%–250%)
        PreviewZoomControls(
            zoomPercent: store.zoomPercent,
            minZoom: 50,
            maxZoom: 250,
            onZoomOut: { store.zoomPercent = max(50, store.zoomPercent - 15) },
            onZoomIn: { store.zoomPercent = min(250, store.zoomPercent + 15) },
            onSelectZoom: { store.zoomPercent = $0 },
            onFit: { store.zoomPercent = 100 }
        )

        PreviewRibbonDivider()

        // 5. Buscar, Índice, Estadísticas y Selector de Modo de Vista
        PreviewRibbonToggleButton(
            "magnifyingglass",
            isOn: Binding(
                get: { store.showFindBar },
                set: {
                    store.showFindBar = $0
                    if $0 { store.recomputeFindMatches(preserveIndex: true) }
                }
            ),
            accentColor: PreviewRibbonPalette.markdownAccent,
            help: loc.text(es: "Buscar y reemplazar (⌘F)", en: "Find & Replace (⌘F)")
        )

        PreviewRibbonToggleButton(
            "list.bullet.indent",
            title: loc.text(es: "Índice", en: "TOC"),
            isOn: Binding(
                get: { store.showTOCSidebar },
                set: { store.showTOCSidebar = $0 }
            ),
            accentColor: PreviewRibbonPalette.markdownAccent,
            help: loc.text(es: "Mostrar u ocultar índice de encabezados (TOC)", en: "Toggle Table of Contents / Headings outline")
        )

        PreviewRibbonIconButton(
            "chart.bar.doc.horizontal",
            active: showStatsPopover,
            accentColor: PreviewRibbonPalette.markdownAccent,
            help: loc.text(es: "Estadísticas del documento", en: "Document statistics")
        ) {
            showStatsPopover.toggle()
        }
        .popover(isPresented: $showStatsPopover, arrowEdge: .bottom) {
            markdownStatsPopover
        }

        PreviewRibbonDivider()

        // Píldoras compactas de modo: Formateado / Dividido / Editor
        HStack(spacing: 4) {
            PreviewRibbonPillButton(
                loc.text(es: "Vista", en: "Preview"),
                systemName: "eye",
                variant: store.viewMode == .formatted ? .active : .standard,
                accentColor: PreviewRibbonPalette.markdownAccent,
                help: loc.text(es: "Vista formateada", en: "Formatted preview")
            ) {
                store.viewMode = .formatted
            }
            PreviewRibbonPillButton(
                loc.text(es: "Dividido", en: "Split"),
                systemName: "rectangle.split.2x1",
                variant: store.viewMode == .split ? .active : .standard,
                accentColor: PreviewRibbonPalette.markdownAccent,
                help: loc.text(es: "Vista dividida en vivo", en: "Live split view")
            ) {
                store.viewMode = .split
            }
            PreviewRibbonPillButton(
                loc.text(es: "Editor", en: "Editor"),
                systemName: "square.and.pencil",
                variant: store.viewMode == .source ? .active : .standard,
                accentColor: PreviewRibbonPalette.markdownAccent,
                help: loc.text(es: "Editor fuente Markdown", en: "Markdown source editor")
            ) {
                store.viewMode = .source
            }
        }

        PreviewRibbonDivider()

        // 6. Menú categorizado «Herramientas»
        PreviewMoreToolsMenu {
            Section(loc.text(es: "Lectura y Vista", en: "Reading & View")) {
                Button {
                    store.isPaperMode.toggle()
                } label: {
                    Label(
                        store.isPaperMode
                            ? loc.text(es: "Cambiar a ancho completo", en: "Switch to Full Width")
                            : loc.text(es: "Modo lectura centrada (720 pt)", en: "Reading Width / Paper Mode (720pt)"),
                        systemImage: store.isPaperMode ? "arrow.left.and.right" : "doc.richtext"
                    )
                }

                Button {
                    store.wordWrap.toggle()
                } label: {
                    Label(
                        loc.text(
                            es: store.wordWrap ? "Desactivar ajuste de línea (Editor)" : "Activar ajuste de línea (Editor)",
                            en: store.wordWrap ? "Disable Word Wrap (Source)" : "Enable Word Wrap (Source)"
                        ),
                        systemImage: "arrow.turn.down.left"
                    )
                }

                Button {
                    store.showLineNumbers.toggle()
                } label: {
                    Label(
                        loc.text(
                            es: store.showLineNumbers ? "Ocultar números de línea (Editor)" : "Mostrar números de línea (Editor)",
                            en: store.showLineNumbers ? "Hide Line Numbers (Source)" : "Show Line Numbers (Source)"
                        ),
                        systemImage: "list.number"
                    )
                }

                Button {
                    showLinksPopover = true
                } label: {
                    Label(
                        loc.text(es: "Inspector de enlaces (\(store.links.count))", en: "Link Inspector (\(store.links.count))"),
                        systemImage: "link.badge.plus"
                    )
                }
            }

            Section(loc.text(es: "Insertar", en: "Insert")) {
                Button {
                    store.insertDateTimestamp(controller: editorController)
                } label: {
                    Label(loc.text(es: "Insertar fecha y hora", en: "Insert Date / Timestamp"), systemImage: "calendar.badge.clock")
                }

                Button {
                    store.insertAutoGeneratedTOC(controller: editorController)
                } label: {
                    Label(loc.text(es: "Auto-generar bloque TOC", en: "Auto-Generate TOC Block"), systemImage: "list.bullet.rectangle")
                }
            }

            Section(loc.text(es: "Exportar e Imprimir", en: "Export & Print")) {
                Button {
                    store.exportHTML()
                } label: {
                    Label(loc.text(es: "Exportar a HTML estilizado…", en: "Export to Styled HTML…"), systemImage: "globe")
                }
                Button {
                    store.exportPDF()
                } label: {
                    Label(loc.text(es: "Exportar a PDF…", en: "Export to PDF…"), systemImage: "doc.richtext.fill")
                }
                Button {
                    store.exportRTF()
                } label: {
                    Label(loc.text(es: "Exportar a RTF…", en: "Export to RTF…"), systemImage: "doc.text")
                }
                Button {
                    store.exportPlainText()
                } label: {
                    Label(loc.text(es: "Exportar a texto plano (.txt)…", en: "Export to Plain Text (.txt)…"), systemImage: "text.alignleft")
                }
                Divider()
                Button {
                    store.printDocument()
                } label: {
                    Label(loc.text(es: "Imprimir (⌘P)…", en: "Print (⌘P)…"), systemImage: "printer")
                }
            }
        }
        .popover(isPresented: $showLinksPopover, arrowEdge: .bottom) {
            markdownLinksPopover
        }
    }

    // MARK: - Fila 2: Tipografía (Slot 1) + Tira de Formato Markdown

    @ViewBuilder
    private var markdownSecondaryRibbonItems: some View {
        PreviewFontControls(
            selectedFamily: store.fontFamily,
            fontSize: store.fontSize,
            minSize: 10,
            maxSize: 36,
            accentColor: PreviewRibbonPalette.markdownAccent,
            onSelectFamily: { store.fontFamily = $0 },
            onSelectSize: { store.fontSize = $0 }
        )

        PreviewRibbonDivider(height: 14)

        HStack(spacing: PreviewRibbonPalette.itemSpacing) {
            markdownFormattingStripItems
        }
        .disabled(!isEditorVisible)
        .opacity(isEditorVisible ? 1.0 : 0.45)
    }

    @ViewBuilder
    private var markdownFormattingStripItems: some View {
        PreviewRibbonToggleButton(
            character: "B",
            bold: true,
            isOn: false,
            accentColor: PreviewRibbonPalette.markdownAccent,
            help: loc.text(es: "Negrita (**texto**)", en: "Bold (**text**)")
        ) {
            editorController.wrapSelection(prefix: "**", suffix: "**", placeholder: loc.text(es: "negrita", en: "bold"), fallbackText: store.text) {
                store.applyMutation($0)
            }
        }

        PreviewRibbonToggleButton(
            character: "I",
            italic: true,
            isOn: false,
            accentColor: PreviewRibbonPalette.markdownAccent,
            help: loc.text(es: "Cursiva (*texto*)", en: "Italic (*text*)")
        ) {
            editorController.wrapSelection(prefix: "*", suffix: "*", placeholder: loc.text(es: "cursiva", en: "italic"), fallbackText: store.text) {
                store.applyMutation($0)
            }
        }

        PreviewRibbonToggleButton(
            character: "S",
            strikethrough: true,
            isOn: false,
            accentColor: PreviewRibbonPalette.markdownAccent,
            help: loc.text(es: "Tachado (~~texto~~)", en: "Strikethrough (~~text~~)")
        ) {
            editorController.wrapSelection(prefix: "~~", suffix: "~~", placeholder: loc.text(es: "tachado", en: "strikethrough"), fallbackText: store.text) {
                store.applyMutation($0)
            }
        }

        PreviewRibbonIconButton(
            "chevron.left.forwardslash.chevron.right",
            accentColor: PreviewRibbonPalette.markdownAccent,
            help: loc.text(es: "Código en línea (`código`)", en: "Inline Code (`code`)")
        ) {
            editorController.wrapSelection(prefix: "`", suffix: "`", placeholder: "code", fallbackText: store.text) {
                store.applyMutation($0)
            }
        }

        PreviewRibbonDivider()

        ForEach([1, 2, 3], id: \.self) { level in
            PreviewRibbonPillButton(
                "H\(level)",
                variant: .standard,
                accentColor: PreviewRibbonPalette.markdownAccent,
                help: loc.text(es: "Encabezado H\(level)", en: "Heading H\(level)")
            ) {
                let hashes = String(repeating: "#", count: level) + " "
                editorController.prefixSelectedLines(hashes, fallbackText: store.text) {
                    store.applyMutation($0)
                }
            }
        }

        PreviewRibbonIconButton(
            "text.quote",
            accentColor: PreviewRibbonPalette.markdownAccent,
            help: loc.text(es: "Cita (> )", en: "Blockquote (> )")
        ) {
            editorController.prefixSelectedLines("> ", fallbackText: store.text) {
                store.applyMutation($0)
            }
        }

        PreviewRibbonDivider()

        PreviewRibbonIconButton(
            "list.bullet",
            accentColor: PreviewRibbonPalette.markdownAccent,
            help: loc.text(es: "Lista con viñetas (- )", en: "Bullet List (- )")
        ) {
            editorController.prefixSelectedLines("- ", fallbackText: store.text) {
                store.applyMutation($0)
            }
        }

        PreviewRibbonIconButton(
            "list.number",
            accentColor: PreviewRibbonPalette.markdownAccent,
            help: loc.text(es: "Lista numerada (1. )", en: "Numbered List (1. )")
        ) {
            editorController.prefixSelectedLines("", numbered: true, fallbackText: store.text) {
                store.applyMutation($0)
            }
        }

        PreviewRibbonIconButton(
            "checklist",
            accentColor: PreviewRibbonPalette.markdownAccent,
            help: loc.text(es: "Casilla de tarea (- [ ] )", en: "Task Checkbox (- [ ] )")
        ) {
            editorController.prefixSelectedLines("- [ ] ", fallbackText: store.text) {
                store.applyMutation($0)
            }
        }

        PreviewRibbonDivider()

        PreviewRibbonIconButton(
            "link",
            accentColor: PreviewRibbonPalette.markdownAccent,
            help: loc.text(es: "Insertar enlace ([texto](url))", en: "Insert Link ([text](url))")
        ) {
            editorController.wrapSelection(prefix: "[", suffix: "](https://)", placeholder: loc.text(es: "enlace", en: "link"), fallbackText: store.text) {
                store.applyMutation($0)
            }
        }

        PreviewRibbonIconButton(
            "photo",
            accentColor: PreviewRibbonPalette.markdownAccent,
            help: loc.text(es: "Insertar imagen (![alt](ruta))", en: "Insert Image (![alt](path))")
        ) {
            editorController.insertAtCursor("![\(loc.text(es: "descripción", en: "alt text"))](image.png)", fallbackText: store.text) {
                store.applyMutation($0)
            }
        }

        PreviewRibbonIconButton(
            "curlybraces.square",
            accentColor: PreviewRibbonPalette.markdownAccent,
            help: loc.text(es: "Bloque de código cercado (```)", en: "Fenced Code Block (```)")
        ) {
            editorController.wrapSelection(prefix: "\n```swift\n", suffix: "\n```\n", placeholder: "// code", fallbackText: store.text) {
                store.applyMutation($0)
            }
        }

        PreviewRibbonIconButton(
            "tablecells",
            accentColor: PreviewRibbonPalette.markdownAccent,
            help: loc.text(es: "Insertar tabla Markdown", en: "Insert Table Snippet")
        ) {
            let tableSnippet = "\n| \(loc.text(es: "Columna 1", en: "Column 1")) | \(loc.text(es: "Columna 2", en: "Column 2")) |\n| --- | --- |\n| \(loc.text(es: "Valor 1", en: "Value 1")) | \(loc.text(es: "Valor 2", en: "Value 2")) |\n"
            editorController.insertAtCursor(tableSnippet, fallbackText: store.text) {
                store.applyMutation($0)
            }
        }

        PreviewRibbonIconButton(
            "minus",
            accentColor: PreviewRibbonPalette.markdownAccent,
            help: loc.text(es: "Línea horizontal (---)", en: "Horizontal Rule (---)")
        ) {
            editorController.insertAtCursor("\n---\n", fallbackText: store.text) {
                store.applyMutation($0)
            }
        }

        PreviewRibbonDivider()

        PreviewRibbonIconButton(
            "calendar.badge.clock",
            accentColor: PreviewRibbonPalette.markdownAccent,
            help: loc.text(es: "Insertar fecha/hora actual", en: "Insert Date/Timestamp")
        ) {
            store.insertDateTimestamp(controller: editorController)
        }

        PreviewRibbonPillButton(
            loc.text(es: "+ TOC", en: "+ TOC"),
            variant: .standard,
            accentColor: PreviewRibbonPalette.markdownAccent,
            help: loc.text(es: "Auto-generar tabla de contenidos desde encabezados", en: "Auto-generate Table of Contents block")
        ) {
            store.insertAutoGeneratedTOC(controller: editorController)
        }

        PreviewRibbonDivider()

        PreviewRibbonToggleButton(
            "arrow.turn.down.left",
            isOn: Binding(get: { store.wordWrap }, set: { store.wordWrap = $0 }),
            accentColor: PreviewRibbonPalette.markdownAccent,
            help: loc.text(es: "Ajuste de línea en el editor", en: "Toggle Word Wrap in Source Editor")
        )

        PreviewRibbonToggleButton(
            "list.number.rtl",
            isOn: Binding(get: { store.showLineNumbers }, set: { store.showLineNumbers = $0 }),
            accentColor: PreviewRibbonPalette.markdownAccent,
            help: loc.text(es: "Mostrar números de línea", en: "Toggle Line Numbers")
        )
    }

    // MARK: - Barra de Búsqueda y Reemplazo Inline (⌘F)

    private var markdownFindReplaceBar: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                PreviewRibbonSearchField(
                    text: Binding(
                        get: { store.findQuery },
                        set: {
                            store.findQuery = $0
                            store.recomputeFindMatches(preserveIndex: false)
                        }
                    ),
                    placeholder: loc.text(es: "Buscar en Markdown…", en: "Find in Markdown…"),
                    matchStatus: store.matchStatusLabel,
                    width: 170,
                    onSubmit: { store.navigateMatch(delta: 1, controller: editorController) },
                    onPrevious: { store.navigateMatch(delta: -1, controller: editorController) },
                    onNext: { store.navigateMatch(delta: 1, controller: editorController) },
                    onClear: { store.recomputeFindMatches(preserveIndex: false) }
                )

                PreviewRibbonToggleButton(
                    character: "Aa",
                    isOn: store.findCaseSensitive,
                    accentColor: PreviewRibbonPalette.markdownAccent,
                    help: loc.text(es: "Distinguir mayúsculas/minúsculas", en: "Match Case")
                ) {
                    store.findCaseSensitive.toggle()
                    store.recomputeFindMatches(preserveIndex: false)
                }

                HStack(spacing: 5) {
                    Image(systemName: "arrow.triangle.2.circlepath")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                    TextField(
                        loc.text(es: "Reemplazar con…", en: "Replace with…"),
                        text: Binding(
                            get: { store.replaceQuery },
                            set: { store.replaceQuery = $0 }
                        )
                    )
                    .textFieldStyle(.plain)
                    .font(.system(size: PreviewRibbonPalette.labelFontSize))
                    .frame(width: 140)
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
                    accentColor: PreviewRibbonPalette.markdownAccent,
                    disabled: store.matchRanges.isEmpty
                ) {
                    store.replaceCurrent(controller: editorController)
                }

                PreviewRibbonPillButton(
                    loc.text(es: "Todos", en: "All"),
                    accentColor: PreviewRibbonPalette.markdownAccent,
                    disabled: store.matchRanges.isEmpty
                ) {
                    store.replaceAll()
                }

                Spacer(minLength: 4)

                PreviewRibbonIconButton(
                    "xmark",
                    help: loc.text(es: "Cerrar búsqueda", en: "Close Find")
                ) {
                    store.showFindBar = false
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(PreviewRibbonPalette.secondaryRowBackground)
            Divider()
        }
    }

    // MARK: - Sidebar Interactivo de Tabla de Contenidos (TOC)

    private var markdownTOCSidebar: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Label(loc.text(es: "Índice", en: "Outline"), systemImage: "list.bullet.indent")
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                Text("\(store.headings.count)")
                    .font(.system(size: 10.5, weight: .medium).monospacedDigit())
                    .foregroundStyle(.tertiary)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(Color.primary.opacity(0.025))

            Divider()

            if store.headings.isEmpty {
                VStack(spacing: 6) {
                    Image(systemName: "text.alignleft")
                        .font(.system(size: 20))
                        .foregroundStyle(.tertiary)
                    Text(loc.text(es: "Sin encabezados", en: "No headings"))
                        .font(.system(size: 11.5))
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView(.vertical) {
                    LazyVStack(alignment: .leading, spacing: 2) {
                        ForEach(store.headings) { item in
                            Button {
                                store.jumpToHeading(item, controller: editorController)
                            } label: {
                                HStack(spacing: 6) {
                                    Text("H\(item.level)")
                                        .font(.system(size: 9.5, weight: .semibold, design: .monospaced))
                                        .foregroundStyle(PreviewRibbonPalette.markdownAccent.opacity(0.85))
                                        .frame(width: 18, alignment: .leading)
                                    Text(item.text)
                                        .font(.system(size: item.level <= 2 ? 12 : 11.5, weight: item.level == 1 ? .semibold : .regular))
                                        .foregroundStyle(.primary)
                                        .lineLimit(2)
                                        .multilineTextAlignment(.leading)
                                    Spacer(minLength: 2)
                                }
                                .padding(.leading, CGFloat(8 + max(0, item.level - 1) * 10))
                                .padding(.trailing, 8)
                                .padding(.vertical, 5)
                                .background(
                                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                                        .fill(store.highlightedHeadingID == item.id ? PreviewRibbonPalette.markdownAccent.opacity(0.15) : Color.clear)
                                )
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(6)
                }
            }
        }
        .frame(width: 220)
        .background(Color(nsColor: .controlBackgroundColor).opacity(0.45))
    }

    // MARK: - Área de Contenido (Formateado / Dividido / Código)

    @ViewBuilder
    private var markdownContentArea: some View {
        switch store.viewMode {
        case .formatted:
            markdownFormattedScrollView
        case .source:
            markdownSourceEditorPane
        case .split:
            HSplitView {
                markdownSourceEditorPane
                    .frame(minWidth: 260, maxWidth: .infinity, maxHeight: .infinity)
                markdownFormattedScrollView
                    .frame(minWidth: 260, maxWidth: .infinity, maxHeight: .infinity)
            }
        }
    }

    private var markdownSourceEditorPane: some View {
        RichSourceTextEditorView(
            text: store.text,
            font: store.fontFamily.nsFont(size: store.effectiveBaseFontSize),
            wordWrap: store.wordWrap,
            showLineNumbers: store.showLineNumbers,
            isEditable: true,
            controller: editorController,
            onTextChange: { newText in
                store.applyUserTyping(newText)
            }
        )
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var markdownFormattedScrollView: some View {
        ScrollViewReader { proxy in
            ScrollView(.vertical) {
                VStack(alignment: .leading, spacing: 11) {
                    ForEach(store.blocks) { block in
                        renderMarkdownBlock(block)
                            .id(block.id)
                    }
                }
                .textSelection(.enabled)
                .frame(maxWidth: store.isPaperMode ? 720 : .infinity, alignment: .leading)
                .padding(.horizontal, store.isPaperMode ? 30 : 24)
                .padding(.vertical, 24)
                .background(
                    Group {
                        if store.isPaperMode {
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .fill(Color(nsColor: .textBackgroundColor))
                                .shadow(color: Color.black.opacity(0.06), radius: 8, y: 2)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                                        .strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.75)
                                )
                        }
                    }
                )
                .padding(.vertical, store.isPaperMode ? 18 : 0)
                .padding(.horizontal, store.isPaperMode ? 20 : 0)
                .frame(maxWidth: .infinity, alignment: .center)
            }
            .background(store.isPaperMode ? Color.primary.opacity(0.025) : Color(nsColor: .textBackgroundColor))
            .onChange(of: store.scrollTargetBlockID) { _, newID in
                guard let newID else { return }
                withAnimation(.easeInOut(duration: 0.22)) {
                    proxy.scrollTo(newID, anchor: .top)
                }
                store.scrollTargetBlockID = nil
            }
        }
    }

    // MARK: - Renderizado de Bloques Markdown

    @ViewBuilder
    private func renderMarkdownBlock(_ block: MarkdownBlock) -> some View {
        let base = store.effectiveBaseFontSize

        switch block {
        case .frontmatter(_, let entries, _):
            VStack(alignment: .leading, spacing: 5) {
                ForEach(Array(entries.enumerated()), id: \.offset) { _, entry in
                    HStack(alignment: .top, spacing: 8) {
                        Text(entry.key)
                            .font(.system(size: max(10, base * 0.84), weight: .semibold, design: .monospaced))
                            .foregroundStyle(.secondary)
                            .frame(minWidth: 88, alignment: .leading)
                        Text(entry.value)
                            .font(store.fontFamily.swiftUIFont(size: max(10.5, base * 0.88)))
                            .foregroundStyle(.primary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(Color.primary.opacity(0.045))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.75)
            )

        case .heading(let id, let level, let text, _, _):
            let multiplier: CGFloat = switch level {
            case 1: 1.7
            case 2: 1.38
            case 3: 1.18
            case 4: 1.06
            default: 0.96
            }
            VStack(alignment: .leading, spacing: 5) {
                inlineMarkdownText(text)
                    .font(store.fontFamily.swiftUIFont(size: base * multiplier, weight: .bold))
                    .foregroundStyle(level >= 5 ? Color.secondary : Color.primary)
                    .fixedSize(horizontal: false, vertical: true)
                if level <= 2 {
                    Divider()
                }
            }
            .padding(.horizontal, store.highlightedHeadingID == id ? 6 : 0)
            .padding(.vertical, store.highlightedHeadingID == id ? 4 : 0)
            .background(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(store.highlightedHeadingID == id ? PreviewRibbonPalette.markdownAccent.opacity(0.16) : Color.clear)
            )
            .padding(.top, level == 1 ? 2 : 6)

        case .codeBlock(let id, let language, let code, _):
            let wasCopied = store.copiedCodeBlockID == id
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 8) {
                    Text((language?.isEmpty == false) ? language! : "code")
                        .font(.system(size: max(10, base * 0.76), weight: .semibold, design: .monospaced))
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button {
                        store.copyCodeBlock(id: id, code: code)
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: wasCopied ? "checkmark" : "doc.on.doc")
                                .font(.system(size: 10, weight: .semibold))
                            Text(wasCopied ? loc.text(es: "Copiado", en: "Copied") : loc.text(es: "Copiar código", en: "Copy Code"))
                                .font(.system(size: 10.5, weight: .medium))
                        }
                        .foregroundStyle(wasCopied ? Color.green : Color.secondary)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(
                            RoundedRectangle(cornerRadius: 4, style: .continuous)
                                .fill(Color.primary.opacity(0.06))
                        )
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(Color.primary.opacity(0.035))

                Divider().opacity(0.6)

                ScrollView(.horizontal, showsIndicators: true) {
                    Text(code.isEmpty ? " " : code)
                        .font(.system(size: max(10, base * 0.88), design: .monospaced))
                        .fixedSize(horizontal: true, vertical: false)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 10)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(Color.primary.opacity(0.045))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.09), lineWidth: 0.75)
            )
            .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))

        case .quote(_, let text, _):
            HStack(alignment: .top, spacing: 10) {
                RoundedRectangle(cornerRadius: 1.5, style: .continuous)
                    .fill(PreviewRibbonPalette.markdownAccent.opacity(0.75))
                    .frame(width: 3)
                inlineMarkdownText(text)
                    .font(store.fontFamily.swiftUIFont(size: max(11, base * 0.96)))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.vertical, 2)

        case .bullet(_, let indentLevel, let marker, let checked, let text, let sourceLine):
            HStack(alignment: .top, spacing: 8) {
                if let checked {
                    Button {
                        store.toggleTaskCheckbox(atSourceLine: sourceLine)
                    } label: {
                        Image(systemName: checked ? "checkmark.square.fill" : "square")
                            .font(.system(size: max(12, base * 0.98)))
                            .foregroundStyle(checked ? PreviewRibbonPalette.markdownAccent : Color.secondary)
                            .padding(.top, 1.5)
                    }
                    .buttonStyle(.plain)
                    .help(loc.text(es: "Haz clic para marcar o desmarcar esta tarea", en: "Click to toggle this task checkbox"))
                } else {
                    Text(marker)
                        .font(store.fontFamily.swiftUIFont(size: base, weight: marker == "•" ? .bold : .medium).monospacedDigit())
                        .foregroundStyle(.secondary)
                        .frame(minWidth: marker == "•" ? 10 : 18, alignment: .trailing)
                }
                inlineMarkdownText(text)
                    .font(store.fontFamily.swiftUIFont(size: base))
                    .strikethrough(checked == true, color: .secondary)
                    .foregroundStyle(checked == true ? Color.secondary : Color.primary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.leading, CGFloat(8 + indentLevel * 18))

        case .image(_, let alt, let path, _):
            renderMarkdownImage(alt: alt, path: path)

        case .table(_, let headers, let rows, _):
            ScrollView(.horizontal, showsIndicators: true) {
                Grid(alignment: .leading, horizontalSpacing: 0, verticalSpacing: 0) {
                    GridRow {
                        ForEach(Array(headers.enumerated()), id: \.offset) { _, cell in
                            inlineMarkdownText(cell)
                                .font(store.fontFamily.swiftUIFont(size: max(10.5, base * 0.92), weight: .semibold))
                                .padding(.horizontal, 10)
                                .padding(.vertical, 7)
                                .frame(minWidth: 90, alignment: .leading)
                        }
                    }
                    .background(Color.primary.opacity(0.06))

                    Divider()

                    ForEach(Array(rows.enumerated()), id: \.offset) { rowIndex, row in
                        GridRow {
                            ForEach(0..<headers.count, id: \.self) { colIndex in
                                let value = colIndex < row.count ? row[colIndex] : ""
                                inlineMarkdownText(value)
                                    .font(store.fontFamily.swiftUIFont(size: max(10.5, base * 0.92)))
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 6)
                                    .frame(minWidth: 90, alignment: .leading)
                            }
                        }
                        .background(rowIndex.isMultiple(of: 2) ? Color.clear : Color.primary.opacity(0.025))
                    }
                }
                .overlay(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .strokeBorder(Color.primary.opacity(0.12), lineWidth: 0.75)
                )
                .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
            }

        case .divider:
            Divider().padding(.vertical, 4)

        case .paragraph(_, let text, _):
            inlineMarkdownText(text)
                .font(store.fontFamily.swiftUIFont(size: base))
                .lineSpacing(3.5)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    @ViewBuilder
    private func renderMarkdownImage(alt: String, path: String) -> some View {
        let resolved = MarkdownDocumentParser.resolveResourceURL(path, baseDirectoryURL: store.baseDirectoryURL)
        VStack(alignment: .leading, spacing: 5) {
            if let resolved, resolved.isFileURL, let nsImage = NSImage(contentsOf: resolved) {
                Image(nsImage: nsImage)
                    .resizable()
                    .scaledToFit()
                    .frame(maxWidth: 640, maxHeight: 420, alignment: .leading)
                    .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .strokeBorder(Color.primary.opacity(0.1), lineWidth: 0.75)
                    )
            } else if let resolved, !resolved.isFileURL {
                AsyncImage(url: resolved) { phase in
                    switch phase {
                    case .success(let image):
                        image
                            .resizable()
                            .scaledToFit()
                            .frame(maxWidth: 640, maxHeight: 420, alignment: .leading)
                            .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                    case .failure:
                        missingImagePlaceholder(alt: alt, path: path)
                    case .empty:
                        ProgressView().controlSize(.small).padding(12)
                    @unknown default:
                        missingImagePlaceholder(alt: alt, path: path)
                    }
                }
            } else {
                missingImagePlaceholder(alt: alt, path: path)
            }

            if !alt.isEmpty {
                Text(alt)
                    .font(.system(size: max(10.5, store.effectiveBaseFontSize * 0.82)))
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 4)
    }

    private func missingImagePlaceholder(alt: String, path: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "photo.badge.exclamationmark")
                .foregroundStyle(.orange)
            VStack(alignment: .leading, spacing: 2) {
                Text(alt.isEmpty ? loc.text(es: "Imagen no encontrada", en: "Image not found") : alt)
                    .font(.system(size: 12, weight: .medium))
                Text(path)
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(.secondary)
            }
        }
        .padding(10)
        .background(
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .fill(Color.orange.opacity(0.08))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .strokeBorder(Color.orange.opacity(0.28), lineWidth: 0.75)
        )
    }

    private func inlineMarkdownText(_ raw: String) -> Text {
        let normalized = MarkdownDocumentParser.normalizeInlineMarkup(raw)
        let options = AttributedString.MarkdownParsingOptions(
            interpretedSyntax: .inlineOnlyPreservingWhitespace
        )
        var attr = (try? AttributedString(markdown: normalized, options: options)) ?? AttributedString(normalized)

        // Resaltado interactivo de búsqueda en vista formateada
        if !store.findQuery.isEmpty {
            let compareOptions: String.CompareOptions = store.findCaseSensitive ? [] : [.caseInsensitive]
            var searchStart = attr.startIndex
            while searchStart < attr.endIndex,
                  let found = attr[searchStart..<attr.endIndex].range(of: store.findQuery, options: compareOptions) {
                attr[found].backgroundColor = Color.yellow.opacity(0.42)
                searchStart = found.upperBound
            }
        }
        return Text(attr)
    }

    // MARK: - Popover de Estadísticas del Documento

    private var markdownStatsPopover: some View {
        let s = store.stats
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label(loc.text(es: "Estadísticas Markdown", en: "Markdown Statistics"), systemImage: "chart.bar.doc.horizontal")
                    .font(.system(size: 12.5, weight: .semibold))
                Spacer()
            }
            Divider()
            Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 6) {
                statRow(loc.text(es: "Palabras", en: "Words"), "\(s.words)")
                statRow(loc.text(es: "Caracteres", en: "Characters"), "\(s.characters)")
                statRow(loc.text(es: "Sin espacios", en: "No spaces"), "\(s.charactersNoSpaces)")
                statRow(loc.text(es: "Líneas", en: "Lines"), "\(s.lines)")
                statRow(loc.text(es: "Encabezados", en: "Headings"), "\(s.headings)")
                statRow(loc.text(es: "Enlaces", en: "Links"), "\(s.links)")
                statRow(loc.text(es: "Bloques de código", en: "Code blocks"), "\(s.codeBlocks)")
                statRow(loc.text(es: "Tareas completadas", en: "Tasks completed"), "\(s.tasksCompleted) / \(s.tasksTotal)")
                statRow(loc.text(es: "Tiempo estimado", en: "Est. reading time"), loc.text(es: "~\(s.readingMinutes) min", en: "~\(s.readingMinutes) min"))
                statRow(loc.text(es: "Tamaño", en: "Size"), RichPreviewIO.formatByteCount(store.text.utf8.count))
            }
        }
        .padding(14)
        .frame(width: 260)
    }

    private func statRow(_ label: String, _ value: String) -> some View {
        GridRow {
            Text(label)
                .font(.system(size: 11.5))
                .foregroundStyle(.secondary)
            Text(value)
                .font(.system(size: 11.5, weight: .semibold).monospacedDigit())
                .frame(maxWidth: .infinity, alignment: .trailing)
        }
    }

    // MARK: - Popover Inspector de Enlaces

    private var markdownLinksPopover: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Label(loc.text(es: "Inspector de enlaces", en: "Link Inspector"), systemImage: "link")
                    .font(.system(size: 12.5, weight: .semibold))
                Spacer()
                Text("\(store.links.count)")
                    .font(.system(size: 11, weight: .medium).monospacedDigit())
                    .foregroundStyle(.secondary)
            }
            Divider()
            if store.links.isEmpty {
                Text(loc.text(es: "No se encontraron enlaces Markdown.", en: "No Markdown links found."))
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .padding(.vertical, 8)
            } else {
                ScrollView(.vertical) {
                    VStack(alignment: .leading, spacing: 6) {
                        ForEach(store.links) { item in
                            HStack(spacing: 8) {
                                Image(systemName: item.isBrokenLocal ? "exclamationmark.triangle.fill" : (item.isRemote ? "globe" : "doc"))
                                    .font(.system(size: 11))
                                    .foregroundStyle(item.isBrokenLocal ? Color.orange : PreviewRibbonPalette.markdownAccent)
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(item.label)
                                        .font(.system(size: 11.5, weight: .medium))
                                        .lineLimit(1)
                                    Text("L\(item.sourceLine + 1): \(item.target)")
                                        .font(.system(size: 10.5, design: .monospaced))
                                        .foregroundStyle(item.isBrokenLocal ? Color.orange : Color.secondary)
                                        .lineLimit(1)
                                }
                                Spacer()
                                if let url = item.resolvedURL, !item.isBrokenLocal {
                                    Button {
                                        NSWorkspace.shared.open(url)
                                    } label: {
                                        Image(systemName: "arrow.up.right.square")
                                            .font(.system(size: 11.5))
                                    }
                                    .buttonStyle(.plain)
                                    .help(loc.text(es: "Abrir enlace", en: "Open link"))
                                }
                                Button {
                                    RichPreviewIO.copyText(item.target)
                                    store.showToast(loc.text(es: "Enlace copiado", en: "Link copied"))
                                } label: {
                                    Image(systemName: "doc.on.doc")
                                        .font(.system(size: 11))
                                }
                                .buttonStyle(.plain)
                                .help(loc.text(es: "Copiar URL", en: "Copy URL"))
                            }
                            .padding(.vertical, 3)
                        }
                    }
                }
                .frame(maxHeight: 260)
            }
        }
        .padding(14)
        .frame(width: 340)
    }
}

// MARK: - ============================================================================
// MARK: - SUBSISTEMA JSON (.json) — MOTOR, PARSER CON LÍNEA/COLUMNA Y CONVERSORES
// MARK: - ============================================================================

private enum JSONViewMode: String, CaseIterable, Identifiable, Sendable {
    case tree
    case editor
    case table

    var id: String { rawValue }
}

private enum JSONIndentStyle: String, CaseIterable, Identifiable, Sendable {
    case twoSpaces
    case fourSpaces
    case tab
    case minified

    var id: String { rawValue }

    var unit: String {
        switch self {
        case .twoSpaces: return "  "
        case .fourSpaces: return "    "
        case .tab: return "\t"
        case .minified: return ""
        }
    }

    var structuredStyle: StructuredIndentStyle {
        switch self {
        case .twoSpaces: return .twoSpaces
        case .fourSpaces: return .fourSpaces
        case .tab: return .tab
        case .minified: return .minified
        }
    }

    @MainActor
    var localizedName: String {
        switch self {
        case .twoSpaces: return LocalizationManager.shared.text(es: "2 espacios", en: "2 spaces")
        case .fourSpaces: return LocalizationManager.shared.text(es: "4 espacios", en: "4 spaces")
        case .tab: return LocalizationManager.shared.text(es: "Tabulación", en: "Tab")
        case .minified: return LocalizationManager.shared.text(es: "Minificado", en: "Minified")
        }
    }
}

private enum JSONPathSegment: Hashable, Sendable {
    case key(String)
    case index(Int)
}

private struct JSONObjectEntry: Equatable, Sendable {
    var key: String
    var value: JSONValue
}

private enum JSONValue: Equatable, Sendable {
    case object([JSONObjectEntry])
    case array([JSONValue])
    case string(String)
    case number(String)
    case bool(Bool)
    case null

    var isContainer: Bool {
        switch self {
        case .object, .array: return true
        default: return false
        }
    }

    var typeBadge: String {
        switch self {
        case .object: return "OBJ"
        case .array: return "ARR"
        case .string: return "STR"
        case .number: return "NUM"
        case .bool: return "BOOL"
        case .null: return "NULL"
        }
    }

    var rootTypeES: String {
        switch self {
        case .object: return "Objeto"
        case .array: return "Arreglo"
        case .string: return "Cadena"
        case .number: return "Número"
        case .bool: return "Booleano"
        case .null: return "Nulo"
        }
    }

    var rootTypeEN: String {
        switch self {
        case .object: return "Object"
        case .array: return "Array"
        case .string: return "String"
        case .number: return "Number"
        case .bool: return "Boolean"
        case .null: return "Null"
        }
    }

    var compactSummary: String {
        switch self {
        case .object(let entries): return "{ \(entries.count) }"
        case .array(let items): return "[ \(items.count) ]"
        case .string(let s):
            let clipped = s.count > 60 ? String(s.prefix(60)) + "…" : s
            return "\"\(clipped)\""
        case .number(let n): return n
        case .bool(let b): return b ? "true" : "false"
        case .null: return "null"
        }
    }

    var plainDisplayValue: String {
        switch self {
        case .string(let s): return s
        case .number(let n): return n
        case .bool(let b): return b ? "true" : "false"
        case .null: return "null"
        case .object, .array: return serialize(indent: .minified)
        }
    }

    var looksLikeNestedJSON: Bool {
        guard case .string(let s) = self else { return false }
        let t = s.trimmingCharacters(in: .whitespacesAndNewlines)
        guard (t.hasPrefix("{") && t.hasSuffix("}")) || (t.hasPrefix("[") && t.hasSuffix("]")) else {
            return false
        }
        if case .success = StrictJSONParser.parse(t) {
            return true
        }
        return false
    }

    // MARK: - Serialización con Indentación Configurable

    func serialize(indent: JSONIndentStyle) -> String {
        if indent == .minified {
            return serializeMinified()
        }
        var out = ""
        appendFormatted(to: &out, level: 0, unit: indent.unit)
        return out
    }

    private func serializeMinified() -> String {
        switch self {
        case .object(let entries):
            let inner = entries.map { "\(Self.escapeJSONString($0.key)):\($0.value.serializeMinified())" }.joined(separator: ",")
            return "{\(inner)}"
        case .array(let items):
            let inner = items.map { $0.serializeMinified() }.joined(separator: ",")
            return "[\(inner)]"
        case .string(let s):
            return Self.escapeJSONString(s)
        case .number(let n):
            return n
        case .bool(let b):
            return b ? "true" : "false"
        case .null:
            return "null"
        }
    }

    private func appendFormatted(to out: inout String, level: Int, unit: String) {
        switch self {
        case .object(let entries):
            if entries.isEmpty {
                out.append("{}")
                return
            }
            out.append("{\n")
            let childIndent = String(repeating: unit, count: level + 1)
            let closeIndent = String(repeating: unit, count: level)
            for (idx, entry) in entries.enumerated() {
                out.append(childIndent)
                out.append(Self.escapeJSONString(entry.key))
                out.append(": ")
                entry.value.appendFormatted(to: &out, level: level + 1, unit: unit)
                if idx < entries.count - 1 { out.append(",") }
                out.append("\n")
            }
            out.append(closeIndent)
            out.append("}")
        case .array(let items):
            if items.isEmpty {
                out.append("[]")
                return
            }
            out.append("[\n")
            let childIndent = String(repeating: unit, count: level + 1)
            let closeIndent = String(repeating: unit, count: level)
            for (idx, item) in items.enumerated() {
                out.append(childIndent)
                item.appendFormatted(to: &out, level: level + 1, unit: unit)
                if idx < items.count - 1 { out.append(",") }
                out.append("\n")
            }
            out.append(closeIndent)
            out.append("]")
        case .string(let s):
            out.append(Self.escapeJSONString(s))
        case .number(let n):
            out.append(n)
        case .bool(let b):
            out.append(b ? "true" : "false")
        case .null:
            out.append("null")
        }
    }

    static func escapeJSONString(_ value: String) -> String {
        var out = "\""
        for scalar in value.unicodeScalars {
            switch scalar {
            case "\"": out.append("\\\"")
            case "\\": out.append("\\\\")
            case "\u{08}": out.append("\\b")
            case "\u{0C}": out.append("\\f")
            case "\n": out.append("\\n")
            case "\r": out.append("\\r")
            case "\t": out.append("\\t")
            default:
                if scalar.value < 0x20 {
                    out.append(String(format: "\\u%04x", scalar.value))
                } else {
                    out.unicodeScalars.append(scalar)
                }
            }
        }
        out.append("\"")
        return out
    }

    // MARK: - Transformaciones Recursivas

    func sortedKeys(ascending: Bool) -> JSONValue {
        switch self {
        case .object(let entries):
            let sorted = entries
                .sorted { lhs, rhs in
                    let cmp = lhs.key.localizedStandardCompare(rhs.key)
                    return ascending ? (cmp == .orderedAscending) : (cmp == .orderedDescending)
                }
                .map { JSONObjectEntry(key: $0.key, value: $0.value.sortedKeys(ascending: ascending)) }
            return .object(sorted)
        case .array(let items):
            return .array(items.map { $0.sortedKeys(ascending: ascending) })
        default:
            return self
        }
    }

    func strippingNulls(includeEmpty: Bool) -> JSONValue {
        switch self {
        case .object(let entries):
            var cleaned: [JSONObjectEntry] = []
            for entry in entries {
                let sub = entry.value.strippingNulls(includeEmpty: includeEmpty)
                if Self.shouldStrip(sub, includeEmpty: includeEmpty) { continue }
                cleaned.append(JSONObjectEntry(key: entry.key, value: sub))
            }
            return .object(cleaned)
        case .array(let items):
            var cleaned: [JSONValue] = []
            for item in items {
                let sub = item.strippingNulls(includeEmpty: includeEmpty)
                if Self.shouldStrip(sub, includeEmpty: includeEmpty) { continue }
                cleaned.append(sub)
            }
            return .array(cleaned)
        default:
            return self
        }
    }

    private static func shouldStrip(_ value: JSONValue, includeEmpty: Bool) -> Bool {
        switch value {
        case .null:
            return true
        case .string(let s):
            return includeEmpty && s.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        case .array(let arr):
            return includeEmpty && arr.isEmpty
        case .object(let obj):
            return includeEmpty && obj.isEmpty
        default:
            return false
        }
    }

    func unescapingNestedJSONStrings() -> (value: JSONValue, count: Int) {
        switch self {
        case .string(let s):
            let t = s.trimmingCharacters(in: .whitespacesAndNewlines)
            if (t.hasPrefix("{") && t.hasSuffix("}")) || (t.hasPrefix("[") && t.hasSuffix("]")),
               case .success(let parsed) = StrictJSONParser.parse(t) {
                let recursive = parsed.unescapingNestedJSONStrings()
                return (recursive.value, 1 + recursive.count)
            }
            return (self, 0)
        case .object(let entries):
            var total = 0
            let mapped = entries.map { entry -> JSONObjectEntry in
                let r = entry.value.unescapingNestedJSONStrings()
                total += r.count
                return JSONObjectEntry(key: entry.key, value: r.value)
            }
            return (.object(mapped), total)
        case .array(let items):
            var total = 0
            let mapped = items.map { item -> JSONValue in
                let r = item.unescapingNestedJSONStrings()
                total += r.count
                return r.value
            }
            return (.array(mapped), total)
        default:
            return (self, 0)
        }
    }

    // MARK: - Mutaciones por JSONPath

    static func formatJSONPath(_ path: [JSONPathSegment]) -> String {
        var result = "$"
        for seg in path {
            switch seg {
            case .key(let k):
                let isSimple = !k.isEmpty && k.unicodeScalars.allSatisfy {
                    CharacterSet.alphanumerics.contains($0) || $0 == "_"
                } && !(k.first?.isNumber ?? false)
                if isSimple {
                    result.append(".\(k)")
                } else {
                    let escaped = k.replacingOccurrences(of: "'", with: "\\'")
                    result.append("['\(escaped)']")
                }
            case .index(let i):
                result.append("[\(i)]")
            }
        }
        return result
    }

    func value(at path: [JSONPathSegment]) -> JSONValue? {
        guard let first = path.first else { return self }
        let rest = Array(path.dropFirst())
        switch (self, first) {
        case (.object(let entries), .key(let k)):
            return entries.first(where: { $0.key == k })?.value.value(at: rest)
        case (.array(let items), .index(let idx)):
            guard idx >= 0, idx < items.count else { return nil }
            return items[idx].value(at: rest)
        default:
            return nil
        }
    }

    func updating(at path: [JSONPathSegment], with newValue: JSONValue) -> JSONValue {
        guard let first = path.first else { return newValue }
        let rest = Array(path.dropFirst())
        switch (self, first) {
        case (.object(var entries), .key(let k)):
            if let idx = entries.firstIndex(where: { $0.key == k }) {
                entries[idx].value = entries[idx].value.updating(at: rest, with: newValue)
            }
            return .object(entries)
        case (.array(var items), .index(let idx)):
            if idx >= 0, idx < items.count {
                items[idx] = items[idx].updating(at: rest, with: newValue)
            }
            return .array(items)
        default:
            return self
        }
    }

    func deleting(at path: [JSONPathSegment]) -> JSONValue {
        guard let first = path.first else { return self }
        let rest = Array(path.dropFirst())
        if rest.isEmpty {
            switch (self, first) {
            case (.object(var entries), .key(let k)):
                entries.removeAll { $0.key == k }
                return .object(entries)
            case (.array(var items), .index(let idx)):
                if idx >= 0, idx < items.count {
                    items.remove(at: idx)
                }
                return .array(items)
            default:
                return self
            }
        }
        switch (self, first) {
        case (.object(var entries), .key(let k)):
            if let idx = entries.firstIndex(where: { $0.key == k }) {
                entries[idx].value = entries[idx].value.deleting(at: rest)
            }
            return .object(entries)
        case (.array(var items), .index(let idx)):
            if idx >= 0, idx < items.count {
                items[idx] = items[idx].deleting(at: rest)
            }
            return .array(items)
        default:
            return self
        }
    }

    func addingObjectKey(_ key: String, value: JSONValue, at path: [JSONPathSegment]) -> JSONValue {
        if path.isEmpty {
            guard case .object(var entries) = self else { return self }
            if let idx = entries.firstIndex(where: { $0.key == key }) {
                entries[idx].value = value
            } else {
                entries.append(JSONObjectEntry(key: key, value: value))
            }
            return .object(entries)
        }
        guard let first = path.first else { return self }
        let rest = Array(path.dropFirst())
        switch (self, first) {
        case (.object(var entries), .key(let k)):
            if let idx = entries.firstIndex(where: { $0.key == k }) {
                entries[idx].value = entries[idx].value.addingObjectKey(key, value: value, at: rest)
            }
            return .object(entries)
        case (.array(var items), .index(let idx)):
            if idx >= 0, idx < items.count {
                items[idx] = items[idx].addingObjectKey(key, value: value, at: rest)
            }
            return .array(items)
        default:
            return self
        }
    }

    func appendingArrayElement(_ value: JSONValue, at path: [JSONPathSegment]) -> JSONValue {
        if path.isEmpty {
            guard case .array(var items) = self else { return self }
            items.append(value)
            return .array(items)
        }
        guard let first = path.first else { return self }
        let rest = Array(path.dropFirst())
        switch (self, first) {
        case (.object(var entries), .key(let k)):
            if let idx = entries.firstIndex(where: { $0.key == k }) {
                entries[idx].value = entries[idx].value.appendingArrayElement(value, at: rest)
            }
            return .object(entries)
        case (.array(var items), .index(let idx)):
            if idx >= 0, idx < items.count {
                items[idx] = items[idx].appendingArrayElement(value, at: rest)
            }
            return .array(items)
        default:
            return self
        }
    }
}

// MARK: - Parser JSON Estricto con Línea y Columna Exactas

private struct JSONParseError: Error, Equatable, Sendable {
    let messageES: String
    let messageEN: String
    let line: Int
    let column: Int

    @MainActor
    var localizedMessage: String {
        LocalizationManager.shared.text(es: messageES, en: messageEN)
    }
}

private struct StrictJSONParser {
    private let scalars: [UnicodeScalar]
    private var idx: Int = 0
    private var line: Int = 1
    private var col: Int = 1

    static func parse(_ text: String) -> Result<JSONValue, JSONParseError> {
        var parser = StrictJSONParser(text: text)
        do {
            parser.skipWhitespace()
            if parser.isAtEnd {
                return .failure(JSONParseError(
                    messageES: "El archivo JSON está vacío.",
                    messageEN: "JSON document is empty.",
                    line: 1,
                    column: 1
                ))
            }
            let value = try parser.parseValue(depth: 0)
            parser.skipWhitespace()
            if !parser.isAtEnd {
                let ch = String(parser.peek()!)
                return .failure(JSONParseError(
                    messageES: "Carácter inesperado '\(ch)' después del valor raíz.",
                    messageEN: "Unexpected trailing character '\(ch)' after root value.",
                    line: parser.line,
                    column: parser.col
                ))
            }
            return .success(value)
        } catch let err as JSONParseError {
            return .failure(err)
        } catch {
            return .failure(JSONParseError(
                messageES: error.localizedDescription,
                messageEN: error.localizedDescription,
                line: parser.line,
                column: parser.col
            ))
        }
    }

    private init(text: String) {
        var list = Array(text.unicodeScalars)
        // Eliminar BOM UTF-8 si existe
        if list.first == "\u{FEFF}" {
            list.removeFirst()
        }
        self.scalars = list
    }

    private var isAtEnd: Bool { idx >= scalars.count }

    private func peek() -> UnicodeScalar? {
        idx < scalars.count ? scalars[idx] : nil
    }

    private mutating func advance() -> UnicodeScalar? {
        guard idx < scalars.count else { return nil }
        let s = scalars[idx]
        idx += 1
        if s == "\n" {
            line += 1
            col = 1
        } else {
            col += 1
        }
        return s
    }

    private mutating func skipWhitespace() {
        while let s = peek() {
            if s == " " || s == "\t" || s == "\n" || s == "\r" {
                _ = advance()
            } else {
                break
            }
        }
    }

    private mutating func parseValue(depth: Int) throws -> JSONValue {
        if depth > 256 {
            throw JSONParseError(
                messageES: "Profundidad máxima de anidamiento superada.",
                messageEN: "Maximum nesting depth exceeded.",
                line: line,
                column: col
            )
        }
        skipWhitespace()
        guard let ch = peek() else {
            throw JSONParseError(
                messageES: "Fin inesperado del JSON esperando un valor.",
                messageEN: "Unexpected end of input while expecting a value.",
                line: line,
                column: col
            )
        }
        switch ch {
        case "{": return try parseObject(depth: depth + 1)
        case "[": return try parseArray(depth: depth + 1)
        case "\"": return .string(try parseString())
        case "t": return try parseLiteral("true", result: .bool(true))
        case "f": return try parseLiteral("false", result: .bool(false))
        case "n": return try parseLiteral("null", result: .null)
        case "-", "0"..."9": return try parseNumber()
        default:
            throw JSONParseError(
                messageES: "Carácter inesperado '\(String(ch))' esperando un valor JSON.",
                messageEN: "Unexpected character '\(String(ch))' while expecting a JSON value.",
                line: line,
                column: col
            )
        }
    }

    private mutating func parseObject(depth: Int) throws -> JSONValue {
        _ = advance() // '{'
        skipWhitespace()
        if peek() == "}" {
            _ = advance()
            return .object([])
        }
        var entries: [JSONObjectEntry] = []
        while true {
            skipWhitespace()
            guard peek() == "\"" else {
                let found = peek().map { String($0) } ?? "EOF"
                throw JSONParseError(
                    messageES: "Se esperaba una clave entre comillas dobles, se encontró '\(found)'.",
                    messageEN: "Expected double-quoted object key, found '\(found)'.",
                    line: line,
                    column: col
                )
            }
            let key = try parseString()
            skipWhitespace()
            guard peek() == ":" else {
                throw JSONParseError(
                    messageES: "Se esperaba ':' después de la clave \"\(key)\".",
                    messageEN: "Expected ':' after object key \"\(key)\".",
                    line: line,
                    column: col
                )
            }
            _ = advance()
            let val = try parseValue(depth: depth)
            entries.append(JSONObjectEntry(key: key, value: val))
            skipWhitespace()
            if peek() == "," {
                _ = advance()
                skipWhitespace()
                if peek() == "}" {
                    throw JSONParseError(
                        messageES: "Coma final no permitida antes de '}' (usa Auto-corregir JSONC).",
                        messageEN: "Trailing comma not allowed before '}' (use Auto-Fix JSONC).",
                        line: line,
                        column: col
                    )
                }
                continue
            }
            if peek() == "}" {
                _ = advance()
                return .object(entries)
            }
            throw JSONParseError(
                messageES: "Se esperaba ',' o '}' dentro del objeto.",
                messageEN: "Expected ',' or '}' in object.",
                line: line,
                column: col
            )
        }
    }

    private mutating func parseArray(depth: Int) throws -> JSONValue {
        _ = advance() // '['
        skipWhitespace()
        if peek() == "]" {
            _ = advance()
            return .array([])
        }
        var items: [JSONValue] = []
        while true {
            let item = try parseValue(depth: depth)
            items.append(item)
            skipWhitespace()
            if peek() == "," {
                _ = advance()
                skipWhitespace()
                if peek() == "]" {
                    throw JSONParseError(
                        messageES: "Coma final no permitida antes de ']' (usa Auto-corregir JSONC).",
                        messageEN: "Trailing comma not allowed before ']' (use Auto-Fix JSONC).",
                        line: line,
                        column: col
                    )
                }
                continue
            }
            if peek() == "]" {
                _ = advance()
                return .array(items)
            }
            throw JSONParseError(
                messageES: "Se esperaba ',' o ']' dentro del arreglo.",
                messageEN: "Expected ',' or ']' in array.",
                line: line,
                column: col
            )
        }
    }

    private mutating func parseString() throws -> String {
        let startLine = line
        let startCol = col
        _ = advance() // '"'
        var out = ""
        while let ch = advance() {
            if ch == "\"" {
                return out
            }
            if ch == "\\" {
                guard let esc = advance() else {
                    throw JSONParseError(
                        messageES: "Secuencia de escape incompleta al final de la cadena.",
                        messageEN: "Incomplete escape sequence at end of string.",
                        line: line,
                        column: col
                    )
                }
                switch esc {
                case "\"": out.append("\"")
                case "\\": out.append("\\")
                case "/": out.append("/")
                case "b": out.append("\u{08}")
                case "f": out.append("\u{0C}")
                case "n": out.append("\n")
                case "r": out.append("\r")
                case "t": out.append("\t")
                case "u":
                    let codeUnit = try parseHex4()
                    if (0xD800...0xDBFF).contains(codeUnit) {
                        // Par sustituto UTF-16
                        if peek() == "\\" {
                            _ = advance()
                            if peek() == "u" {
                                _ = advance()
                                let low = try parseHex4()
                                if (0xDC00...0xDFFF).contains(low) {
                                    let combined = 0x10000 + ((UInt32(codeUnit - 0xD800) << 10) | UInt32(low - 0xDC00))
                                    if let scalar = UnicodeScalar(combined) {
                                        out.unicodeScalars.append(scalar)
                                        continue
                                    }
                                }
                            }
                        }
                        out.append("\u{FFFD}")
                    } else if let scalar = UnicodeScalar(codeUnit) {
                        out.unicodeScalars.append(scalar)
                    } else {
                        out.append("\u{FFFD}")
                    }
                default:
                    throw JSONParseError(
                        messageES: "Escape inválido '\\\(String(esc))' en cadena.",
                        messageEN: "Invalid escape sequence '\\\(String(esc))' in string.",
                        line: line,
                        column: col
                    )
                }
            } else if ch.value < 0x20 {
                throw JSONParseError(
                    messageES: "Carácter de control sin escapar dentro de una cadena.",
                    messageEN: "Unescaped control character inside string.",
                    line: line,
                    column: col
                )
            } else {
                out.unicodeScalars.append(ch)
            }
        }
        throw JSONParseError(
            messageES: "Cadena sin cerrar que comenzó en línea \(startLine), col \(startCol).",
            messageEN: "Unterminated string starting at line \(startLine), col \(startCol).",
            line: startLine,
            column: startCol
        )
    }

    private mutating func parseHex4() throws -> UInt16 {
        var value: UInt16 = 0
        for _ in 0..<4 {
            guard let ch = advance() else {
                throw JSONParseError(
                    messageES: "Escape Unicode \\uXXXX incompleto.",
                    messageEN: "Incomplete \\uXXXX unicode escape.",
                    line: line,
                    column: col
                )
            }
            let digit: UInt16
            switch ch.value {
            case 48...57: digit = UInt16(ch.value - 48)
            case 65...70: digit = UInt16(ch.value - 55)
            case 97...102: digit = UInt16(ch.value - 87)
            default:
                throw JSONParseError(
                    messageES: "Dígito hexadecimal inválido '\(String(ch))' en escape Unicode.",
                    messageEN: "Invalid hex digit '\(String(ch))' in unicode escape.",
                    line: line,
                    column: col
                )
            }
            value = (value << 4) | digit
        }
        return value
    }

    private mutating func parseLiteral(_ expected: String, result: JSONValue) throws -> JSONValue {
        let startLine = line
        let startCol = col
        for exp in expected.unicodeScalars {
            guard advance() == exp else {
                throw JSONParseError(
                    messageES: "Token inválido; se esperaba '\(expected)'.",
                    messageEN: "Invalid literal; expected '\(expected)'.",
                    line: startLine,
                    column: startCol
                )
            }
        }
        return result
    }

    private mutating func parseNumber() throws -> JSONValue {
        let startLine = line
        let startCol = col
        var raw = ""
        if peek() == "-" {
            raw.unicodeScalars.append(advance()!)
        }
        guard let firstDigit = peek(), firstDigit >= "0", firstDigit <= "9" else {
            throw JSONParseError(
                messageES: "Número JSON inválido.",
                messageEN: "Invalid JSON number.",
                line: startLine,
                column: startCol
            )
        }
        if firstDigit == "0" {
            raw.unicodeScalars.append(advance()!)
        } else {
            while let d = peek(), d >= "0", d <= "9" {
                raw.unicodeScalars.append(advance()!)
            }
        }
        if peek() == "." {
            raw.unicodeScalars.append(advance()!)
            var hasFrac = false
            while let d = peek(), d >= "0", d <= "9" {
                raw.unicodeScalars.append(advance()!)
                hasFrac = true
            }
            if !hasFrac {
                throw JSONParseError(
                    messageES: "Número decimal incompleto tras el punto.",
                    messageEN: "Incomplete fractional number after decimal point.",
                    line: line,
                    column: col
                )
            }
        }
        if peek() == "e" || peek() == "E" {
            raw.unicodeScalars.append(advance()!)
            if peek() == "+" || peek() == "-" {
                raw.unicodeScalars.append(advance()!)
            }
            var hasExp = false
            while let d = peek(), d >= "0", d <= "9" {
                raw.unicodeScalars.append(advance()!)
                hasExp = true
            }
            if !hasExp {
                throw JSONParseError(
                    messageES: "Exponente incompleto en número JSON.",
                    messageEN: "Incomplete exponent in JSON number.",
                    line: line,
                    column: col
                )
            }
        }
        return .number(raw)
    }
}

// MARK: - Limpiador JSONC (Comentarios //, /* */ y Comas Finales)

private enum JSONTextCleaner {
    static func stripCommentsAndTrailingCommas(_ input: String) -> String {
        let chars = Array(input)
        var noComments: [Character] = []
        noComments.reserveCapacity(chars.count)

        var i = 0
        var inString = false
        var escaped = false

        while i < chars.count {
            let c = chars[i]
            if inString {
                noComments.append(c)
                if escaped {
                    escaped = false
                } else if c == "\\" {
                    escaped = true
                } else if c == "\"" {
                    inString = false
                }
                i += 1
                continue
            }

            if c == "\"" {
                inString = true
                noComments.append(c)
                i += 1
                continue
            }

            // Comentario de línea `//`
            if c == "/", i + 1 < chars.count, chars[i + 1] == "/" {
                i += 2
                while i < chars.count, chars[i] != "\n" {
                    i += 1
                }
                continue
            }

            // Comentario de bloque `/* ... */`
            if c == "/", i + 1 < chars.count, chars[i + 1] == "*" {
                i += 2
                while i + 1 < chars.count, !(chars[i] == "*" && chars[i + 1] == "/") {
                    if chars[i] == "\n" { noComments.append("\n") }
                    i += 1
                }
                i = min(chars.count, i + 2)
                continue
            }

            noComments.append(c)
            i += 1
        }

        // Segunda pasada: eliminar comas finales antes de `}` o `]`
        var result: [Character] = []
        result.reserveCapacity(noComments.count)
        inString = false
        escaped = false
        var j = 0
        while j < noComments.count {
            let c = noComments[j]
            if inString {
                result.append(c)
                if escaped {
                    escaped = false
                } else if c == "\\" {
                    escaped = true
                } else if c == "\"" {
                    inString = false
                }
                j += 1
                continue
            }
            if c == "\"" {
                inString = true
                result.append(c)
                j += 1
                continue
            }
            if c == "," {
                var look = j + 1
                while look < noComments.count, noComments[look].isWhitespace {
                    look += 1
                }
                if look < noComments.count, (noComments[look] == "}" || noComments[look] == "]") {
                    j += 1
                    continue
                }
            }
            result.append(c)
            j += 1
        }
        return String(result)
    }
}

// MARK: - Conversores JSON -> YAML, CSV, TypeScript, Swift Codable, Diff y Estadísticas

private struct JSONStats: Equatable, Sendable {
    let rootTypeES: String
    let rootTypeEN: String
    let totalKeys: Int
    let totalNodes: Int
    let maxDepth: Int
    let objectCount: Int
    let arrayCount: Int
    let stringCount: Int
    let numberCount: Int
    let boolCount: Int
    let nullCount: Int
    let currentBytes: Int
    let prettyBytes: Int
    let minifiedBytes: Int
    let savingsPercent: Double

    static func compute(value: JSONValue, rawText: String) -> JSONStats {
        var totalKeys = 0
        var totalNodes = 0
        var maxDepth = 0
        var objectCount = 0
        var arrayCount = 0
        var stringCount = 0
        var numberCount = 0
        var boolCount = 0
        var nullCount = 0

        func walk(_ node: JSONValue, depth: Int) {
            totalNodes += 1
            if depth > maxDepth { maxDepth = depth }
            switch node {
            case .object(let entries):
                objectCount += 1
                totalKeys += entries.count
                for entry in entries {
                    walk(entry.value, depth: depth + 1)
                }
            case .array(let items):
                arrayCount += 1
                for item in items {
                    walk(item, depth: depth + 1)
                }
            case .string: stringCount += 1
            case .number: numberCount += 1
            case .bool: boolCount += 1
            case .null: nullCount += 1
            }
        }
        walk(value, depth: 0)

        let currentBytes = rawText.utf8.count
        let prettyBytes = value.serialize(indent: .twoSpaces).utf8.count
        let minifiedBytes = value.serialize(indent: .minified).utf8.count
        let savings = prettyBytes > 0
            ? max(0, Double(prettyBytes - minifiedBytes) / Double(prettyBytes) * 100.0)
            : 0

        return JSONStats(
            rootTypeES: value.rootTypeES,
            rootTypeEN: value.rootTypeEN,
            totalKeys: totalKeys,
            totalNodes: totalNodes,
            maxDepth: maxDepth,
            objectCount: objectCount,
            arrayCount: arrayCount,
            stringCount: stringCount,
            numberCount: numberCount,
            boolCount: boolCount,
            nullCount: nullCount,
            currentBytes: currentBytes,
            prettyBytes: prettyBytes,
            minifiedBytes: minifiedBytes,
            savingsPercent: savings
        )
    }
}

private enum JSONDiffKind: String, Sendable {
    case added
    case removed
    case changed
}

private struct JSONDiffEntry: Identifiable, Equatable, Sendable {
    let id: String
    let kind: JSONDiffKind
    let path: String
    let oldSummary: String?
    let newSummary: String?
}

private struct JSONTableDataset: Identifiable, Equatable, Sendable {
    let id: String
    let title: String
    let columns: [String]
    let rows: [[String]]
}

private enum JSONConverters {
    // MARK: YAML

    static func toYAML(_ value: JSONValue, indent: Int = 0) -> String {
        let pad = String(repeating: "  ", count: indent)
        switch value {
        case .null: return "null"
        case .bool(let b): return b ? "true" : "false"
        case .number(let n): return n
        case .string(let s): return formatYAMLString(s)
        case .array(let items):
            if items.isEmpty { return "[]" }
            return items.map { item -> String in
                switch item {
                case .object(let entries) where !entries.isEmpty:
                    let nested = toYAML(item, indent: indent + 1)
                    let lines = nested.components(separatedBy: "\n")
                    guard let first = lines.first else { return "\(pad)- {}" }
                    let trimmedFirst = first.trimmingCharacters(in: .whitespaces)
                    let rest = lines.dropFirst().joined(separator: "\n")
                    return rest.isEmpty ? "\(pad)- \(trimmedFirst)" : "\(pad)- \(trimmedFirst)\n\(rest)"
                case .array(let sub) where !sub.isEmpty:
                    return "\(pad)-\n\(toYAML(item, indent: indent + 1))"
                default:
                    return "\(pad)- \(toYAML(item, indent: indent + 1))"
                }
            }.joined(separator: "\n")
        case .object(let entries):
            if entries.isEmpty { return "{}" }
            return entries.map { entry -> String in
                let key = formatYAMLKey(entry.key)
                switch entry.value {
                case .object(let sub) where !sub.isEmpty:
                    return "\(pad)\(key):\n\(toYAML(entry.value, indent: indent + 1))"
                case .array(let sub) where !sub.isEmpty:
                    return "\(pad)\(key):\n\(toYAML(entry.value, indent: indent + 1))"
                default:
                    return "\(pad)\(key): \(toYAML(entry.value, indent: indent + 1))"
                }
            }.joined(separator: "\n")
        }
    }

    private static func formatYAMLKey(_ key: String) -> String {
        let needsQuotes = key.isEmpty || key.contains(":") || key.contains("#") || key.contains("\n") || key.hasPrefix(" ") || key.hasSuffix(" ")
        return needsQuotes ? JSONValue.escapeJSONString(key) : key
    }

    private static func formatYAMLString(_ s: String) -> String {
        let lower = s.lowercased()
        let reserved: Set<String> = ["true", "false", "null", "~", "yes", "no", "on", "off", ""]
        let specialChars = CharacterSet(charactersIn: ":#{}[]&*!|>'\"%@`\n\r\t")
        if reserved.contains(lower)
            || Double(s) != nil
            || s.hasPrefix(" ") || s.hasSuffix(" ")
            || s.rangeOfCharacter(from: specialChars) != nil {
            return JSONValue.escapeJSONString(s)
        }
        return s
    }

    // MARK: Tablas & CSV

    static func extractTableDatasets(from value: JSONValue) -> [JSONTableDataset] {
        var datasets: [JSONTableDataset] = []
        if case .array(let items) = value, let ds = buildDatasetFromArray(items, id: "$", title: "$ (Root Array)") {
            datasets.append(ds)
        } else if case .object(let entries) = value {
            for entry in entries {
                if case .array(let items) = entry.value,
                   let ds = buildDatasetFromArray(items, id: "$.\(entry.key)", title: entry.key) {
                    datasets.append(ds)
                }
            }
            if datasets.isEmpty {
                // Tabla clave-valor para objetos simples
                let rows = entries.map { [$0.key, $0.value.typeBadge, $0.value.plainDisplayValue] }
                datasets.append(JSONTableDataset(
                    id: "$",
                    title: "$ (Object)",
                    columns: ["Key", "Type", "Value"],
                    rows: rows
                ))
            }
        } else {
            datasets.append(JSONTableDataset(
                id: "$",
                title: "$",
                columns: ["Type", "Value"],
                rows: [[value.typeBadge, value.plainDisplayValue]]
            ))
        }
        return datasets
    }

    private static func buildDatasetFromArray(_ items: [JSONValue], id: String, title: String) -> JSONTableDataset? {
        guard !items.isEmpty else { return nil }
        let hasObjects = items.contains { if case .object = $0 { return true }; return false }
        if hasObjects {
            var columns: [String] = []
            var columnSet: Set<String> = []
            var flattenedRows: [[String: String]] = []

            for item in items {
                var rowMap: [String: String] = [:]
                flattenValue(item, prefix: "", into: &rowMap, orderedKeys: &columns, keySet: &columnSet)
                flattenedRows.append(rowMap)
            }
            let matrix = flattenedRows.map { map in
                columns.map { map[$0] ?? "" }
            }
            return JSONTableDataset(id: id, title: title, columns: columns, rows: matrix)
        } else {
            let rows = items.enumerated().map { idx, val in
                ["\(idx)", val.typeBadge, val.plainDisplayValue]
            }
            return JSONTableDataset(id: id, title: title, columns: ["Index", "Type", "Value"], rows: rows)
        }
    }

    private static func flattenValue(
        _ value: JSONValue,
        prefix: String,
        into map: inout [String: String],
        orderedKeys: inout [String],
        keySet: inout Set<String>,
        depth: Int = 0
    ) {
        switch value {
        case .object(let entries) where depth < 3:
            for entry in entries {
                let nextKey = prefix.isEmpty ? entry.key : "\(prefix).\(entry.key)"
                if case .object(let sub) = entry.value, !sub.isEmpty, depth < 2 {
                    flattenValue(entry.value, prefix: nextKey, into: &map, orderedKeys: &orderedKeys, keySet: &keySet, depth: depth + 1)
                } else {
                    if !keySet.contains(nextKey) {
                        keySet.insert(nextKey)
                        orderedKeys.append(nextKey)
                    }
                    map[nextKey] = entry.value.plainDisplayValue
                }
            }
        default:
            let col = prefix.isEmpty ? "value" : prefix
            if !keySet.contains(col) {
                keySet.insert(col)
                orderedKeys.append(col)
            }
            map[col] = value.plainDisplayValue
        }
    }

    static func toCSV(from value: JSONValue) -> String {
        guard let dataset = extractTableDatasets(from: value).first else { return "" }
        var lines: [String] = [dataset.columns.map(escapeCSV).joined(separator: ",")]
        for row in dataset.rows {
            lines.append(row.map(escapeCSV).joined(separator: ","))
        }
        return lines.joined(separator: "\n")
    }

    private static func escapeCSV(_ field: String) -> String {
        if field.contains(",") || field.contains("\"") || field.contains("\n") || field.contains("\r") {
            return "\"\(field.replacingOccurrences(of: "\"", with: "\"\""))\""
        }
        return field
    }

    // MARK: TypeScript Interfaces

    static func toTypeScript(_ value: JSONValue, rootName: String = "Root") -> String {
        var declarations: [String] = []
        var emittedNames: Set<String> = []

        func inferType(_ val: JSONValue, hint: String) -> String {
            switch val {
            case .string: return "string"
            case .number: return "number"
            case .bool: return "boolean"
            case .null: return "null"
            case .array(let items):
                if items.isEmpty { return "unknown[]" }
                let objects = items.compactMap { item -> [JSONObjectEntry]? in
                    if case .object(let e) = item { return e }
                    return nil
                }
                if objects.count == items.count {
                    let elemName = uniqueTypeName(singularize(hint), used: &emittedNames)
                    emitMergedTSInterface(name: elemName, objects: objects)
                    return "\(elemName)[]"
                }
                var seen: [String] = []
                for item in items {
                    let t = inferType(item, hint: singularize(hint))
                    if !seen.contains(t) { seen.append(t) }
                }
                let union = seen.joined(separator: " | ")
                return seen.count > 1 ? "(\(union))[]" : "\(union)[]"
            case .object(let entries):
                let name = uniqueTypeName(pascalCase(hint), used: &emittedNames)
                emitMergedTSInterface(name: name, objects: [entries])
                return name
            }
        }

        func emitMergedTSInterface(name: String, objects: [[JSONObjectEntry]]) {
            var keyOrder: [String] = []
            var keyCounts: [String: Int] = [:]
            var keyTypes: [String: [String]] = [:]

            for obj in objects {
                for entry in obj {
                    if keyCounts[entry.key] == nil { keyOrder.append(entry.key) }
                    keyCounts[entry.key, default: 0] += 1
                    let inferred = inferType(entry.value, hint: entry.key)
                    var list = keyTypes[entry.key] ?? []
                    if !list.contains(inferred) { list.append(inferred) }
                    keyTypes[entry.key] = list
                }
            }

            var lines = ["export interface \(name) {"]
            for key in keyOrder {
                let optional = (keyCounts[key] ?? 0) < objects.count ? "?" : ""
                let types = (keyTypes[key] ?? ["unknown"]).joined(separator: " | ")
                let propName = isValidIdentifier(key) ? key : JSONValue.escapeJSONString(key)
                lines.append("  \(propName)\(optional): \(types);")
            }
            lines.append("}")
            declarations.append(lines.joined(separator: "\n"))
        }

        let cleanRoot = pascalCase(rootName.isEmpty ? "Root" : rootName)
        switch value {
        case .object:
            _ = inferType(value, hint: cleanRoot)
        default:
            let t = inferType(value, hint: cleanRoot)
            declarations.append("export type \(cleanRoot) = \(t);")
        }
        return declarations.reversed().joined(separator: "\n\n")
    }

    // MARK: Swift Codable Structs

    static func toSwiftCodable(_ value: JSONValue, rootName: String = "Root") -> String {
        var declarations: [String] = ["import Foundation"]
        var structs: [String] = []
        var emittedNames: Set<String> = []

        func inferSwiftType(_ val: JSONValue, hint: String) -> String {
            switch val {
            case .string: return "String"
            case .number(let raw):
                return (raw.contains(".") || raw.contains("e") || raw.contains("E")) ? "Double" : "Int"
            case .bool: return "Bool"
            case .null: return "String?"
            case .array(let items):
                if items.isEmpty { return "[String]" }
                let objects = items.compactMap { item -> [JSONObjectEntry]? in
                    if case .object(let e) = item { return e }
                    return nil
                }
                if objects.count == items.count {
                    let elemName = uniqueTypeName(singularize(hint), used: &emittedNames)
                    emitSwiftStruct(name: elemName, objects: objects)
                    return "[\(elemName)]"
                }
                let nonNull = items.first(where: { $0 != .null }) ?? .null
                let elemType = inferSwiftType(nonNull, hint: singularize(hint))
                return "[\(elemType)]"
            case .object(let entries):
                let name = uniqueTypeName(pascalCase(hint), used: &emittedNames)
                emitSwiftStruct(name: name, objects: [entries])
                return name
            }
        }

        func emitSwiftStruct(name: String, objects: [[JSONObjectEntry]]) {
            var keyOrder: [String] = []
            var keyCounts: [String: Int] = [:]
            var keyNull: Set<String> = []
            var keySamples: [String: [JSONValue]] = [:]

            for obj in objects {
                for entry in obj {
                    if keyCounts[entry.key] == nil { keyOrder.append(entry.key) }
                    keyCounts[entry.key, default: 0] += 1
                    if entry.value == .null { keyNull.insert(entry.key) }
                    keySamples[entry.key, default: []].append(entry.value)
                }
            }

            var lines = ["struct \(name): Codable, Sendable {"]
            var codingKeys: [(prop: String, raw: String)] = []
            var needsCodingKeys = false

            for rawKey in keyOrder {
                let prop = camelCaseIdentifier(rawKey)
                if prop != rawKey { needsCodingKeys = true }
                codingKeys.append((prop: prop, raw: rawKey))

                let samples = (keySamples[rawKey] ?? []).filter { $0 != .null }
                var baseType = "String"
                if let first = samples.first {
                    let types = Set(samples.map { inferSwiftType($0, hint: rawKey) })
                    if types == ["Int", "Double"] {
                        baseType = "Double"
                    } else {
                        baseType = inferSwiftType(first, hint: rawKey)
                    }
                }
                let isOptional = (keyCounts[rawKey] ?? 0) < objects.count || keyNull.contains(rawKey)
                let finalType = (isOptional && !baseType.hasSuffix("?")) ? "\(baseType)?" : baseType
                lines.append("    let \(prop): \(finalType)")
            }

            if needsCodingKeys {
                lines.append("")
                lines.append("    enum CodingKeys: String, CodingKey {")
                for ck in codingKeys {
                    if ck.prop == ck.raw {
                        lines.append("        case \(ck.prop)")
                    } else {
                        lines.append("        case \(ck.prop) = \(JSONValue.escapeJSONString(ck.raw))")
                    }
                }
                lines.append("    }")
            }
            lines.append("}")
            structs.append(lines.joined(separator: "\n"))
        }

        let cleanRoot = pascalCase(rootName.isEmpty ? "Root" : rootName)
        switch value {
        case .object:
            _ = inferSwiftType(value, hint: cleanRoot)
        default:
            let t = inferSwiftType(value, hint: cleanRoot)
            structs.append("typealias \(cleanRoot) = \(t)")
        }
        declarations.append(contentsOf: structs.reversed())
        return declarations.joined(separator: "\n\n")
    }

    // MARK: Diff Estructural con Portapapeles

    static func diff(current: JSONValue, other: JSONValue) -> [JSONDiffEntry] {
        var entries: [JSONDiffEntry] = []
        func compare(_ lhs: JSONValue, _ rhs: JSONValue, path: [JSONPathSegment]) {
            if entries.count >= 400 { return }
            let pathStr = JSONValue.formatJSONPath(path)
            switch (lhs, rhs) {
            case (.object(let a), .object(let b)):
                let aMap = Dictionary(a.map { ($0.key, $0.value) }, uniquingKeysWith: { _, last in last })
                let bMap = Dictionary(b.map { ($0.key, $0.value) }, uniquingKeysWith: { _, last in last })
                var allKeys = a.map(\.key)
                for entry in b where aMap[entry.key] == nil {
                    allKeys.append(entry.key)
                }
                for key in allKeys {
                    let subPath = path + [.key(key)]
                    let subPathStr = JSONValue.formatJSONPath(subPath)
                    switch (aMap[key], bMap[key]) {
                    case (let av?, let bv?):
                        compare(av, bv, path: subPath)
                    case (let av?, nil):
                        entries.append(JSONDiffEntry(
                            id: "rem-\(subPathStr)",
                            kind: .removed,
                            path: subPathStr,
                            oldSummary: av.compactSummary,
                            newSummary: nil
                        ))
                    case (nil, let bv?):
                        entries.append(JSONDiffEntry(
                            id: "add-\(subPathStr)",
                            kind: .added,
                            path: subPathStr,
                            oldSummary: nil,
                            newSummary: bv.compactSummary
                        ))
                    case (nil, nil):
                        break
                    }
                }
            case (.array(let a), .array(let b)):
                let maxCount = max(a.count, b.count)
                for idx in 0..<maxCount {
                    let subPath = path + [.index(idx)]
                    let subPathStr = JSONValue.formatJSONPath(subPath)
                    if idx < a.count, idx < b.count {
                        compare(a[idx], b[idx], path: subPath)
                    } else if idx < a.count {
                        entries.append(JSONDiffEntry(
                            id: "rem-\(subPathStr)",
                            kind: .removed,
                            path: subPathStr,
                            oldSummary: a[idx].compactSummary,
                            newSummary: nil
                        ))
                    } else {
                        entries.append(JSONDiffEntry(
                            id: "add-\(subPathStr)",
                            kind: .added,
                            path: subPathStr,
                            oldSummary: nil,
                            newSummary: b[idx].compactSummary
                        ))
                    }
                }
            default:
                if lhs != rhs {
                    entries.append(JSONDiffEntry(
                        id: "chg-\(pathStr)",
                        kind: .changed,
                        path: pathStr,
                        oldSummary: lhs.compactSummary,
                        newSummary: rhs.compactSummary
                    ))
                }
            }
        }
        compare(current, other, path: [])
        return entries
    }

    // MARK: Helpers de Nombres de Tipos

    private static func isValidIdentifier(_ s: String) -> Bool {
        guard let first = s.unicodeScalars.first else { return false }
        let startOK = CharacterSet.letters.contains(first) || first == "_" || first == "$"
        let bodyOK = s.unicodeScalars.allSatisfy { CharacterSet.alphanumerics.contains($0) || $0 == "_" || $0 == "$" }
        return startOK && bodyOK
    }

    private static func pascalCase(_ s: String) -> String {
        let parts = s.components(separatedBy: CharacterSet.alphanumerics.inverted).filter { !$0.isEmpty }
        guard !parts.isEmpty else { return "Item" }
        let joined = parts.map { part in
            part.prefix(1).uppercased() + part.dropFirst()
        }.joined()
        if let first = joined.first, first.isNumber {
            return "Type\(joined)"
        }
        return joined
    }

    private static func camelCaseIdentifier(_ s: String) -> String {
        let pascal = pascalCase(s)
        let camel = pascal.prefix(1).lowercased() + pascal.dropFirst()
        let swiftKeywords: Set<String> = [
            "class", "struct", "enum", "protocol", "func", "let", "var", "default",
            "case", "switch", "import", "return", "in", "for", "while", "if", "else",
            "true", "false", "nil", "self", "Self", "Type", "operator", "internal", "public", "private"
        ]
        return swiftKeywords.contains(camel) ? "`\(camel)`" : camel
    }

    private static func singularize(_ s: String) -> String {
        let base = pascalCase(s)
        if base.hasSuffix("ies") && base.count > 4 {
            return String(base.dropLast(3)) + "y"
        }
        if base.hasSuffix("s") && !base.hasSuffix("ss") && base.count > 3 {
            return String(base.dropLast())
        }
        return base + "Item"
    }

    private static func uniqueTypeName(_ base: String, used: inout Set<String>) -> String {
        if !used.contains(base) {
            used.insert(base)
            return base
        }
        var n = 2
        while used.contains("\(base)\(n)") { n += 1 }
        let candidate = "\(base)\(n)"
        used.insert(candidate)
        return candidate
    }
}

// MARK: - Store Observable de Estado JSON (Caché de Parseo, Undo/Redo, Árbol y Acciones)

@MainActor
@Observable
private final class JSONDocumentStore {
    var currentFileURL: URL
    var text: String
    var savedText: String
    var wasTruncated: Bool

    // Caché de parseo (nunca se re-parsea en `body`)
    var parsedValue: JSONValue? = nil
    var parseError: JSONParseError? = nil
    var indentationIssue: JSONIndentationIssue? = nil
    var stats: JSONStats? = nil
    var tableDatasets: [JSONTableDataset] = []
    var selectedDatasetIndex: Int = 0
    var tableSortColumn: String? = nil
    var tableSortAscending: Bool = true

    // Estado visual y preferencias
    var viewMode: JSONViewMode = .tree
    var indentStyle: JSONIndentStyle = .twoSpaces {
        didSet {
            if indentStyle != oldValue {
                recomputeIndentationIssue()
            }
        }
    }
    var fontFamily: PreviewFontFamily = .menlo
    var fontSize: Double = 12.5
    var zoomPercent: Int = 100
    var wordWrap: Bool = true
    var showLineNumbers: Bool = true
    var showTypeBadges: Bool = true
    var showArrayIndices: Bool = true
    var showToolsRow: Bool = true
    var showFindBar: Bool = false

    // Estado del árbol
    var expandedPaths: Set<String> = ["$"]
    var selectedPath: [JSONPathSegment] = []

    // Búsqueda y reemplazo
    var findQuery: String = ""
    var replaceQuery: String = ""
    var findCaseSensitive: Bool = false
    var editorMatchRanges: [NSRange] = []
    var treeMatchingPaths: Set<String> = []
    var treeOrderedMatchPaths: [String] = []
    var activeMatchIndex: Int = 0

    // Undo / Redo
    private var undoStack: [String] = []
    private var redoStack: [String] = []
    private var lastTypingUndoTime: Date = .distantPast

    // Feedback
    var statusMessage: String? = nil
    var statusIsError: Bool = false

    private var loc: LocalizationManager { LocalizationManager.shared }

    init(fileURL: URL, initialText: String, wasTruncated: Bool) {
        self.currentFileURL = fileURL
        self.text = initialText
        self.savedText = initialText
        self.wasTruncated = wasTruncated
        self.indentStyle = Self.detectIndentStyle(in: initialText)
        reparse(initialExpand: true)
    }

    var isDirty: Bool { text != savedText }
    var canUndo: Bool { !undoStack.isEmpty }
    var canRedo: Bool { !redoStack.isEmpty }
    var baseDirectoryURL: URL { currentFileURL.deletingLastPathComponent() }

    var effectiveFontSize: CGFloat {
        max(8, min(48, CGFloat(fontSize) * CGFloat(zoomPercent) / 100.0))
    }

    var selectedPathString: String {
        JSONValue.formatJSONPath(selectedPath)
    }

    var matchStatusLabel: String? {
        guard !findQuery.isEmpty else { return nil }
        if viewMode == .tree {
            let count = treeOrderedMatchPaths.count
            if count == 0 { return "0 / 0" }
            return "\(min(activeMatchIndex + 1, count)) / \(count)"
        }
        let count = editorMatchRanges.count
        if count == 0 { return "0 / 0" }
        return "\(min(activeMatchIndex + 1, count)) / \(count)"
    }

    private static func detectIndentStyle(in raw: String) -> JSONIndentStyle {
        let lines = raw.components(separatedBy: "\n")
        if lines.count <= 1 { return .minified }
        for line in lines.prefix(30) {
            if line.hasPrefix("\t") { return .tab }
            if line.hasPrefix("    ") { return .fourSpaces }
            if line.hasPrefix("  ") { return .twoSpaces }
        }
        return .twoSpaces
    }

    func reparse(initialExpand: Bool = false) {
        switch StrictJSONParser.parse(text) {
        case .success(let value):
            parsedValue = value
            parseError = nil
            stats = JSONStats.compute(value: value, rawText: text)
            tableDatasets = JSONConverters.extractTableDatasets(from: value)
            if selectedDatasetIndex >= tableDatasets.count {
                selectedDatasetIndex = 0
            }
            recomputeIndentationIssue()
            if initialExpand {
                expandToDepth(1, silent: true)
            }
        case .failure(let error):
            parsedValue = nil
            parseError = error
            indentationIssue = nil
            stats = nil
            tableDatasets = []
            if initialExpand {
                viewMode = .editor
            }
        }
        recomputeSearch(preserveIndex: true)
    }

    func recomputeIndentationIssue() {
        guard let value = parsedValue else {
            indentationIssue = nil
            return
        }
        let canonical = value.serialize(indent: indentStyle)
        indentationIssue = JSONIndentationValidator.validate(
            text: text,
            canonicalFormattedText: canonical,
            style: indentStyle.structuredStyle
        )
    }

    func applyUserTyping(_ newText: String) {
        guard newText != text else { return }
        let now = Date()
        if now.timeIntervalSince(lastTypingUndoTime) > 1.2 || abs(newText.count - text.count) > 12 {
            pushUndo(text)
            lastTypingUndoTime = now
        }
        text = newText
        reparse()
    }

    func applyMutationText(_ newText: String) {
        guard newText != text else { return }
        pushUndo(text)
        lastTypingUndoTime = .distantPast
        text = newText
        reparse()
    }

    func applyStructuredMutation(_ newValue: JSONValue) {
        let serialized = newValue.serialize(indent: indentStyle == .minified ? .twoSpaces : indentStyle)
        applyMutationText(serialized)
    }

    private func pushUndo(_ snapshot: String) {
        if undoStack.last == snapshot { return }
        undoStack.append(snapshot)
        if undoStack.count > 60 { undoStack.removeFirst() }
        redoStack.removeAll()
    }

    func undo() {
        guard let prev = undoStack.popLast() else { return }
        redoStack.append(text)
        text = prev
        reparse()
    }

    func redo() {
        guard let next = redoStack.popLast() else { return }
        undoStack.append(text)
        text = next
        reparse()
    }

    // MARK: - Expansión del Árbol

    func isExpanded(_ pathString: String) -> Bool {
        expandedPaths.contains(pathString)
    }

    func toggleExpanded(_ pathString: String) {
        if expandedPaths.contains(pathString) {
            expandedPaths.remove(pathString)
        } else {
            expandedPaths.insert(pathString)
        }
    }

    func expandAll() {
        guard let root = parsedValue else { return }
        var paths: Set<String> = []
        var visited = 0
        let limit = 2000

        func walk(_ node: JSONValue, path: [JSONPathSegment]) {
            guard visited < limit else { return }
            let pathStr = JSONValue.formatJSONPath(path)
            switch node {
            case .object(let entries):
                paths.insert(pathStr)
                visited += 1
                for entry in entries {
                    walk(entry.value, path: path + [.key(entry.key)])
                }
            case .array(let items):
                paths.insert(pathStr)
                visited += 1
                for (i, item) in items.enumerated() {
                    walk(item, path: path + [.index(i)])
                }
            default:
                break
            }
        }
        walk(root, path: [])
        expandedPaths = paths
        if visited >= limit {
            showToast(loc.text(es: "Expandidos los primeros \(limit) nodos", en: "Expanded first \(limit) nodes"))
        }
    }

    func collapseAll() {
        expandedPaths = ["$"]
    }

    func expandToDepth(_ maxDepth: Int, silent: Bool = false) {
        guard let root = parsedValue else { return }
        var paths: Set<String> = []
        func walk(_ node: JSONValue, path: [JSONPathSegment], depth: Int) {
            guard depth < maxDepth else { return }
            let pathStr = JSONValue.formatJSONPath(path)
            switch node {
            case .object(let entries):
                paths.insert(pathStr)
                for entry in entries {
                    walk(entry.value, path: path + [.key(entry.key)], depth: depth + 1)
                }
            case .array(let items):
                paths.insert(pathStr)
                for (i, item) in items.enumerated() {
                    walk(item, path: path + [.index(i)], depth: depth + 1)
                }
            default:
                break
            }
        }
        walk(root, path: [], depth: 0)
        expandedPaths = paths
        if !silent {
            showToast(loc.text(es: "Expandido hasta nivel \(maxDepth)", en: "Expanded to depth \(maxDepth)"))
        }
    }

    // MARK: - Formateo, Minificación, Ordenado y Limpieza

    func formatJSON(style: JSONIndentStyle) {
        guard let root = parsedValue else {
            showToast(loc.text(es: "Corrige los errores de sintaxis antes de formatear", en: "Fix syntax errors before formatting"), isError: true)
            return
        }
        indentStyle = style
        applyMutationText(root.serialize(indent: style))
        showToast(
            style == .minified
                ? loc.text(es: "JSON minificado en una línea", en: "JSON minified to single line")
                : loc.text(es: "JSON formateado (\(style.localizedName))", en: "Formatted JSON (\(style.localizedName))")
        )
    }

    func sortKeys(ascending: Bool) {
        guard let root = parsedValue else {
            showToast(loc.text(es: "JSON inválido", en: "Invalid JSON"), isError: true)
            return
        }
        let sorted = root.sortedKeys(ascending: ascending)
        let targetStyle = indentStyle == .minified ? .minified : indentStyle
        applyMutationText(sorted.serialize(indent: targetStyle))
        showToast(ascending
            ? loc.text(es: "Claves ordenadas A → Z", en: "Keys sorted A → Z")
            : loc.text(es: "Claves ordenadas Z → A", en: "Keys sorted Z → A")
        )
    }

    func stripJSONCCommentsAndTrailingCommas() {
        let cleaned = JSONTextCleaner.stripCommentsAndTrailingCommas(text)
        switch StrictJSONParser.parse(cleaned) {
        case .success(let value):
            let style = indentStyle == .minified ? .twoSpaces : indentStyle
            applyMutationText(value.serialize(indent: style))
            showToast(loc.text(es: "Comentarios y comas finales eliminados (JSON válido)", en: "Stripped JSONC comments & trailing commas (Valid JSON)"))
        case .failure:
            if cleaned != text {
                applyMutationText(cleaned)
                showToast(loc.text(es: "Comentarios eliminados, pero persiste un error de sintaxis", en: "Comments stripped, syntax error still remains"), isError: true)
            } else {
                showToast(loc.text(es: "No se encontraron comentarios ni comas finales", en: "No JSONC comments or trailing commas found"))
            }
        }
    }

    func stripNulls(includeEmpty: Bool) {
        guard let root = parsedValue else { return }
        let cleaned = root.strippingNulls(includeEmpty: includeEmpty)
        if cleaned == root {
            showToast(loc.text(es: "No se encontraron valores para eliminar", en: "No matching null/empty values found"))
            return
        }
        applyStructuredMutation(cleaned)
        showToast(includeEmpty
            ? loc.text(es: "Valores nulos y vacíos eliminados", en: "Stripped null & empty values")
            : loc.text(es: "Valores nulos eliminados", en: "Stripped null values")
        )
    }

    func unescapeAllNestedJSON() {
        guard let root = parsedValue else { return }
        let result = root.unescapingNestedJSONStrings()
        if result.count == 0 {
            showToast(loc.text(es: "No se encontraron cadenas JSON anidadas", en: "No nested JSON strings found"))
            return
        }
        applyStructuredMutation(result.value)
        showToast(loc.text(es: "\(result.count) cadenas JSON parseadas", en: "Unescaped \(result.count) nested JSON string(s)"))
    }

    func unescapeNode(at path: [JSONPathSegment]) {
        guard let root = parsedValue,
              case .string(let s) = root.value(at: path),
              case .success(let parsed) = StrictJSONParser.parse(s.trimmingCharacters(in: .whitespacesAndNewlines)) else {
            return
        }
        applyStructuredMutation(root.updating(at: path, with: parsed))
        expandedPaths.insert(JSONValue.formatJSONPath(path))
        showToast(loc.text(es: "Cadena JSON expandida a nodo", en: "Nested JSON string parsed"))
    }

    // MARK: - Edición Inline en el Árbol

    func updateLeafNode(at path: [JSONPathSegment], newValue: JSONValue) {
        guard let root = parsedValue else { return }
        applyStructuredMutation(root.updating(at: path, with: newValue))
        showToast(loc.text(es: "Nodo actualizado", en: "Node updated"))
    }

    func addObjectKey(_ key: String, value: JSONValue, at path: [JSONPathSegment]) {
        guard let root = parsedValue, !key.isEmpty else { return }
        applyStructuredMutation(root.addingObjectKey(key, value: value, at: path))
        expandedPaths.insert(JSONValue.formatJSONPath(path))
        showToast(loc.text(es: "Clave \"\(key)\" agregada", en: "Added key \"\(key)\""))
    }

    func appendArrayElement(_ value: JSONValue, at path: [JSONPathSegment]) {
        guard let root = parsedValue else { return }
        applyStructuredMutation(root.appendingArrayElement(value, at: path))
        expandedPaths.insert(JSONValue.formatJSONPath(path))
        showToast(loc.text(es: "Elemento agregado al arreglo", en: "Appended array element"))
    }

    func deleteNode(at path: [JSONPathSegment]) {
        guard let root = parsedValue, !path.isEmpty else { return }
        applyStructuredMutation(root.deleting(at: path))
        selectedPath = Array(path.dropLast())
        showToast(loc.text(es: "Nodo eliminado", en: "Node deleted"))
    }

    // MARK: - Búsqueda y Reemplazo

    func recomputeSearch(preserveIndex: Bool = false) {
        guard !findQuery.isEmpty else {
            editorMatchRanges = []
            treeMatchingPaths = []
            treeOrderedMatchPaths = []
            activeMatchIndex = 0
            return
        }

        editorMatchRanges = RichPreviewIO.findAllNSRanges(query: findQuery, in: text, caseSensitive: findCaseSensitive)

        var matches: Set<String> = []
        var ordered: [String] = []
        var autoExpand: Set<String> = []
        let options: String.CompareOptions = findCaseSensitive ? [] : [.caseInsensitive]

        if let root = parsedValue {
            func scan(_ node: JSONValue, keyName: String?, path: [JSONPathSegment]) -> Bool {
                let pathStr = JSONValue.formatJSONPath(path)
                var selfMatches = false
                if let keyName, keyName.range(of: findQuery, options: options) != nil {
                    selfMatches = true
                }
                var childMatches = false
                switch node {
                case .object(let entries):
                    for entry in entries {
                        if scan(entry.value, keyName: entry.key, path: path + [.key(entry.key)]) {
                            childMatches = true
                        }
                    }
                case .array(let items):
                    for (i, item) in items.enumerated() {
                        if scan(item, keyName: nil, path: path + [.index(i)]) {
                            childMatches = true
                        }
                    }
                default:
                    if node.plainDisplayValue.range(of: findQuery, options: options) != nil {
                        selfMatches = true
                    }
                }
                if selfMatches {
                    matches.insert(pathStr)
                    ordered.append(pathStr)
                }
                if childMatches {
                    autoExpand.insert(pathStr)
                }
                return selfMatches || childMatches
            }
            _ = scan(root, keyName: nil, path: [])
        }

        treeMatchingPaths = matches
        treeOrderedMatchPaths = ordered
        if !autoExpand.isEmpty {
            expandedPaths.formUnion(autoExpand)
        }

        let maxCount = viewMode == .tree ? ordered.count : editorMatchRanges.count
        if !preserveIndex || activeMatchIndex >= maxCount {
            activeMatchIndex = 0
        }
    }

    func navigateMatch(delta: Int, controller: RichSourceEditorController) {
        recomputeSearch(preserveIndex: true)
        if viewMode == .editor {
            guard !editorMatchRanges.isEmpty else { return }
            let count = editorMatchRanges.count
            activeMatchIndex = (activeMatchIndex + delta + count) % count
            controller.selectAndScroll(range: editorMatchRanges[activeMatchIndex])
        } else if viewMode == .tree {
            guard !treeOrderedMatchPaths.isEmpty else { return }
            let count = treeOrderedMatchPaths.count
            activeMatchIndex = (activeMatchIndex + delta + count) % count
        }
    }

    func replaceCurrent(controller: RichSourceEditorController) {
        recomputeSearch(preserveIndex: true)
        guard !editorMatchRanges.isEmpty else { return }
        let idx = min(activeMatchIndex, editorMatchRanges.count - 1)
        let range = editorMatchRanges[idx]
        let updated = (text as NSString).replacingCharacters(in: range, with: replaceQuery)
        applyMutationText(updated)
        if !editorMatchRanges.isEmpty {
            let nextIdx = min(idx, editorMatchRanges.count - 1)
            activeMatchIndex = nextIdx
            if viewMode == .editor {
                controller.selectAndScroll(range: editorMatchRanges[nextIdx])
            }
        }
        showToast(loc.text(es: "Reemplazo aplicado", en: "Replaced match"))
    }

    func replaceAll() {
        recomputeSearch(preserveIndex: false)
        guard !editorMatchRanges.isEmpty else { return }
        let count = editorMatchRanges.count
        let options: String.CompareOptions = findCaseSensitive ? [] : [.caseInsensitive]
        let updated = text.replacingOccurrences(of: findQuery, with: replaceQuery, options: options)
        applyMutationText(updated)
        showToast(loc.text(es: "\(count) coincidencias reemplazadas", en: "Replaced \(count) matches"))
    }

    // MARK: - Diff con Portapapeles

    func computeClipboardDiff() -> JSONClipboardDiffResult {
        guard let current = parsedValue else {
            return .error(loc.text(es: "El JSON actual tiene errores de sintaxis.", en: "Current JSON has syntax errors."))
        }
        guard let clip = RichPreviewIO.readPasteboardText(), !clip.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return .error(loc.text(es: "El portapapeles no contiene texto.", en: "Clipboard does not contain text."))
        }
        switch StrictJSONParser.parse(clip) {
        case .success(let other):
            return .entries(JSONConverters.diff(current: current, other: other))
        case .failure(let err):
            return .error(loc.text(
                es: "El portapapeles no es JSON válido (Línea \(err.line), Col \(err.column)).",
                en: "Clipboard is not valid JSON (Line \(err.line), Col \(err.column))."
            ))
        }
    }

    // MARK: - Guardado, Copiado, Exportación e Impresión

    func save() {
        if wasTruncated {
            showToast(
                loc.text(es: "Archivo truncado: usa Guardar como… para no perder datos", en: "Truncated file: use Save As… to avoid data loss"),
                isError: true
            )
            saveAs()
            return
        }
        do {
            try RichPreviewIO.writeUTF8(text, to: currentFileURL)
            savedText = text
            showToast(loc.text(es: "JSON guardado", en: "JSON saved"))
        } catch {
            showToast(error.localizedDescription, isError: true)
        }
    }

    func saveAs() {
        guard let url = RichPreviewIO.presentSavePanel(
            defaultName: currentFileURL.lastPathComponent,
            directoryURL: baseDirectoryURL,
            title: loc.text(es: "Guardar JSON como…", en: "Save JSON As…"),
            contentTypes: [.json, .plainText]
        ) else { return }
        do {
            try RichPreviewIO.writeUTF8(text, to: url)
            currentFileURL = url
            savedText = text
            wasTruncated = false
            showToast(loc.text(es: "Guardado en \(url.lastPathComponent)", en: "Saved to \(url.lastPathComponent)"))
        } catch {
            showToast(error.localizedDescription, isError: true)
        }
    }

    func copyPrettyJSON() {
        let out = parsedValue?.serialize(indent: indentStyle == .minified ? .twoSpaces : indentStyle) ?? text
        RichPreviewIO.copyText(out)
        showToast(loc.text(es: "JSON formateado copiado", en: "Pretty JSON copied"))
    }

    func copyMinifiedJSON() {
        guard let root = parsedValue else {
            RichPreviewIO.copyText(text)
            return
        }
        RichPreviewIO.copyText(root.serialize(indent: .minified))
        showToast(loc.text(es: "JSON minificado copiado", en: "Minified JSON copied"))
    }

    func copyEscapedJSONString() {
        let compact = parsedValue?.serialize(indent: .minified) ?? text
        RichPreviewIO.copyText(JSONValue.escapeJSONString(compact))
        showToast(loc.text(es: "Cadena JSON escapada copiada", en: "Escaped JSON string copied"))
    }

    func copyAsYAML() {
        guard let root = parsedValue else {
            showToast(loc.text(es: "JSON inválido para convertir a YAML", en: "Invalid JSON for YAML conversion"), isError: true)
            return
        }
        RichPreviewIO.copyText(JSONConverters.toYAML(root))
        showToast(loc.text(es: "Copiado como YAML", en: "Copied as YAML"))
    }

    func copyFilePath() {
        RichPreviewIO.copyText(currentFileURL.path)
        showToast(loc.text(es: "Ruta copiada", en: "File path copied"))
    }

    func exportCSV() {
        guard let root = parsedValue else { return }
        let baseName = currentFileURL.deletingPathExtension().lastPathComponent
        guard let url = RichPreviewIO.presentSavePanel(
            defaultName: "\(baseName).csv",
            directoryURL: baseDirectoryURL,
            title: loc.text(es: "Exportar JSON a CSV", en: "Export JSON to CSV"),
            contentTypes: [.commaSeparatedText]
        ) else { return }
        do {
            try RichPreviewIO.writeUTF8(JSONConverters.toCSV(from: root), to: url)
            showToast(loc.text(es: "CSV exportado", en: "Exported CSV"))
        } catch {
            showToast(error.localizedDescription, isError: true)
        }
    }

    func exportYAML() {
        guard let root = parsedValue else { return }
        let baseName = currentFileURL.deletingPathExtension().lastPathComponent
        let yamlType = UTType(filenameExtension: "yaml") ?? .plainText
        guard let url = RichPreviewIO.presentSavePanel(
            defaultName: "\(baseName).yaml",
            directoryURL: baseDirectoryURL,
            title: loc.text(es: "Exportar JSON a YAML", en: "Export JSON to YAML"),
            contentTypes: [yamlType, .plainText]
        ) else { return }
        do {
            try RichPreviewIO.writeUTF8(JSONConverters.toYAML(root), to: url)
            showToast(loc.text(es: "YAML exportado", en: "Exported YAML"))
        } catch {
            showToast(error.localizedDescription, isError: true)
        }
    }

    func exportTypeScript() {
        guard let root = parsedValue else { return }
        let baseName = currentFileURL.deletingPathExtension().lastPathComponent
        let tsType = UTType(filenameExtension: "ts") ?? .plainText
        guard let url = RichPreviewIO.presentSavePanel(
            defaultName: "\(baseName).ts",
            directoryURL: baseDirectoryURL,
            title: loc.text(es: "Exportar interfaz TypeScript", en: "Export TypeScript Interface"),
            contentTypes: [tsType, .plainText]
        ) else { return }
        do {
            try RichPreviewIO.writeUTF8(JSONConverters.toTypeScript(root, rootName: baseName), to: url)
            showToast(loc.text(es: "Interfaz TypeScript exportada", en: "Exported TypeScript Interface"))
        } catch {
            showToast(error.localizedDescription, isError: true)
        }
    }

    func exportSwiftCodable() {
        guard let root = parsedValue else { return }
        let baseName = currentFileURL.deletingPathExtension().lastPathComponent
        let swiftType = UTType(filenameExtension: "swift") ?? .plainText
        guard let url = RichPreviewIO.presentSavePanel(
            defaultName: "\(baseName).swift",
            directoryURL: baseDirectoryURL,
            title: loc.text(es: "Exportar struct Swift Codable", en: "Export Swift Codable Struct"),
            contentTypes: [swiftType, .plainText]
        ) else { return }
        do {
            try RichPreviewIO.writeUTF8(JSONConverters.toSwiftCodable(root, rootName: baseName), to: url)
            showToast(loc.text(es: "Struct Swift Codable exportado", en: "Exported Swift Codable Struct"))
        } catch {
            showToast(error.localizedDescription, isError: true)
        }
    }

    func printDocument() {
        let printable = parsedValue?.serialize(indent: .twoSpaces) ?? text
        let attr = NSAttributedString(
            string: printable,
            attributes: [
                .font: fontFamily.nsFont(size: CGFloat(fontSize)),
                .foregroundColor: NSColor.black
            ]
        )
        RichPreviewIO.printAttributedString(attr, jobTitle: currentFileURL.lastPathComponent)
    }

    func showToast(_ message: String, isError: Bool = false) {
        statusMessage = message
        statusIsError = isError
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(2.8))
            if statusMessage == message {
                statusMessage = nil
                statusIsError = false
            }
        }
    }
}

// MARK: - Vista Principal de JSON (.json)

private enum JSONClipboardDiffResult: Sendable {
    case entries([JSONDiffEntry])
    case error(String)
}

private struct JSONRichPreviewView: View {
    @ViewState private var store: JSONDocumentStore
    @ViewState private var editorController = RichSourceEditorController()
    @ViewState private var showStatsPopover: Bool = false
    @ViewState private var showDiffPopover: Bool = false
    @ViewState private var diffResult: JSONClipboardDiffResult? = nil
    @ViewState private var showSaveValidationAlert: Bool = false
    @ViewState private var pendingSaveAsAfterAlert: Bool = false

    private var loc: LocalizationManager { LocalizationManager.shared }

    init(fileURL: URL, initialText: String, wasTruncated: Bool) {
        _store = ViewState(initialValue: JSONDocumentStore(
            fileURL: fileURL,
            initialText: initialText,
            wasTruncated: wasTruncated
        ))
    }

    private var footerStatsText: String {
        let sizeText = RichPreviewIO.formatByteCount(store.text.utf8.count)
        if let err = store.parseError {
            return loc.text(
                es: "JSON inválido (Línea \(err.line), Col \(err.column)) • \(sizeText)",
                en: "Invalid JSON (Line \(err.line), Col \(err.column)) • \(sizeText)"
            )
        }
        if let stats = store.stats {
            return loc.text(
                es: "JSON válido • \(stats.totalKeys) claves • Prof. \(stats.maxDepth) • \(sizeText) • \(store.indentStyle.localizedName)",
                en: "Valid JSON • \(stats.totalKeys) keys • Depth \(stats.maxDepth) • \(sizeText) • \(store.indentStyle.localizedName)"
            )
        }
        return sizeText
    }

    var body: some View {
        VStack(spacing: 0) {
            jsonRibbon

            if store.showFindBar {
                jsonFindReplaceBar
            }

            if let error = store.parseError {
                jsonValidationBanner(error)
            } else if let indentIssue = store.indentationIssue {
                jsonIndentationBanner(indentIssue)
            }

            jsonMainContent
                .frame(maxWidth: .infinity, maxHeight: .infinity)

            PreviewStatusFooterBar(
                statsText: footerStatsText,
                statusMessage: store.statusMessage,
                isError: store.statusIsError,
                badgeText: store.parseError != nil
                    ? loc.text(es: "JSON • Error", en: "JSON • Invalid")
                    : (store.indentationIssue != nil
                        ? loc.text(es: "JSON • Indentado", en: "JSON • Indent")
                        : (store.isDirty ? loc.text(es: "JSON • Sin guardar", en: "JSON • Unsaved") : "JSON")),
                badgeColor: store.parseError != nil
                    ? .red
                    : (store.indentationIssue != nil
                        ? .orange
                        : (store.isDirty ? PreviewRibbonPalette.dirtyIndicatorColor : PreviewRibbonPalette.jsonAccent)),
                zoomPercent: store.zoomPercent,
                onZoomOut: { store.zoomPercent = max(50, store.zoomPercent - 15) },
                onZoomIn: { store.zoomPercent = min(250, store.zoomPercent + 15) },
                onSelectZoom: { store.zoomPercent = $0 },
                onZoomFit: { store.zoomPercent = 100 }
            )
        }
        .background {
            Group {
                Button("") { requestValidatedSave(saveAs: false) }.keyboardShortcut("s", modifiers: .command)
                Button("") { requestValidatedSave(saveAs: true) }.keyboardShortcut("s", modifiers: [.command, .shift])
                Button("") {
                    store.showFindBar.toggle()
                    store.recomputeSearch(preserveIndex: true)
                }.keyboardShortcut("f", modifiers: .command)
                Button("") { store.printDocument() }.keyboardShortcut("p", modifiers: .command)
                Button("") { store.zoomPercent = min(250, store.zoomPercent + 15) }.keyboardShortcut("=", modifiers: .command)
                Button("") { store.zoomPercent = max(50, store.zoomPercent - 15) }.keyboardShortcut("-", modifiers: .command)
                Button("") { store.zoomPercent = 100 }.keyboardShortcut("0", modifiers: .command)
            }
            .opacity(0)
            .allowsHitTesting(false)
        }
        .alert(
            store.parseError != nil
                ? loc.text(es: "Error de formato JSON", en: "JSON Format Error")
                : loc.text(es: "Indentado JSON inconsistente", en: "Inconsistent JSON Indentation"),
            isPresented: $showSaveValidationAlert
        ) {
            if let err = store.parseError {
                Button(loc.text(es: "Ir al error", en: "Jump to Error")) {
                    store.viewMode = .editor
                    Task { @MainActor in
                        editorController.jumpToLine(err.line, column: err.column)
                    }
                }
                Button(loc.text(es: "Guardar igual", en: "Save Anyway"), role: .destructive) {
                    if pendingSaveAsAfterAlert { store.saveAs() } else { store.save() }
                }
                Button(loc.text(es: "Cancelar", en: "Cancel"), role: .cancel) {}
            } else {
                Button(loc.text(es: "Formatear y guardar", en: "Format & Save")) {
                    store.formatJSON(style: store.indentStyle == .minified ? .twoSpaces : store.indentStyle)
                    if pendingSaveAsAfterAlert { store.saveAs() } else { store.save() }
                }
                Button(loc.text(es: "Guardar sin formatear", en: "Save Without Formatting")) {
                    if pendingSaveAsAfterAlert { store.saveAs() } else { store.save() }
                }
                Button(loc.text(es: "Cancelar", en: "Cancel"), role: .cancel) {}
            }
        } message: {
            if let err = store.parseError {
                Text(loc.text(
                    es: "El archivo tiene un error de sintaxis en la línea \(err.line), columna \(err.column): \(err.localizedMessage)",
                    en: "The file has a syntax error at line \(err.line), column \(err.column): \(err.localizedMessage)"
                ))
            } else if let issue = store.indentationIssue {
                Text(issue.localizedMessage)
            }
        }
    }

    private func requestValidatedSave(saveAs: Bool) {
        if store.parseError != nil || store.indentationIssue != nil {
            pendingSaveAsAfterAlert = saveAs
            showSaveValidationAlert = true
            return
        }
        if saveAs {
            store.saveAs()
        } else {
            store.save()
        }
    }

    // MARK: - Cinta Unificada JSON (Fila 1 + Fila 2 Contextual, posiciones fijas idénticas a todos los visores)

    private var jsonRibbon: some View {
        PreviewRibbonContainer(
            accentColor: PreviewRibbonPalette.jsonAccent,
            isSecondaryExpanded: Binding(
                get: { store.showToolsRow },
                set: { store.showToolsRow = $0 }
            ),
            secondaryToggleTitle: loc.text(es: "Formato", en: "Format")
        ) {
            // 1. Guardar (⌘S) + Guardar como… (⇧⌘S)
            PreviewSaveActionGroup(
                isDirty: store.isDirty,
                accentColor: PreviewRibbonPalette.jsonAccent,
                onSave: { requestValidatedSave(saveAs: false) },
                onSaveAs: { requestValidatedSave(saveAs: true) }
            )

            PreviewRibbonDivider()

            // 2. Deshacer / Rehacer
            PreviewRibbonIconButton(
                "arrow.uturn.backward",
                accentColor: PreviewRibbonPalette.jsonAccent,
                help: loc.text(es: "Deshacer (⌘Z)", en: "Undo (⌘Z)"),
                disabled: !store.canUndo
            ) {
                store.undo()
            }

            PreviewRibbonIconButton(
                "arrow.uturn.forward",
                accentColor: PreviewRibbonPalette.jsonAccent,
                help: loc.text(es: "Rehacer (⇧⌘Z)", en: "Redo (⇧⌘Z)"),
                disabled: !store.canRedo
            ) {
                store.redo()
            }

            PreviewRibbonDivider()

            // 3. Menú unificado de Copiar
            PreviewCopyActionMenu {
                Button {
                    store.copyPrettyJSON()
                } label: {
                    Label(loc.text(es: "Copiar JSON formateado", en: "Copy Pretty JSON"), systemImage: "curlybraces")
                }
                Button {
                    store.copyMinifiedJSON()
                } label: {
                    Label(loc.text(es: "Copiar JSON minificado", en: "Copy Minified JSON"), systemImage: "arrow.right.and.line.vertical.and.arrow.left")
                }
                Button {
                    store.copyEscapedJSONString()
                } label: {
                    Label(loc.text(es: "Copiar como cadena escapada", en: "Copy Escaped String"), systemImage: "quote.opening")
                }
                Button {
                    store.copyAsYAML()
                } label: {
                    Label(loc.text(es: "Copiar como YAML", en: "Copy as YAML"), systemImage: "list.bullet.indent")
                }
                Divider()
                Button {
                    store.copyFilePath()
                } label: {
                    Label(loc.text(es: "Copiar ruta del archivo", en: "Copy File Path"), systemImage: "link")
                }
            }

            PreviewRibbonDivider()

            // 4. Zoom unificado (50%–250%)
            PreviewZoomControls(
                zoomPercent: store.zoomPercent,
                minZoom: 50,
                maxZoom: 250,
                onZoomOut: { store.zoomPercent = max(50, store.zoomPercent - 15) },
                onZoomIn: { store.zoomPercent = min(250, store.zoomPercent + 15) },
                onSelectZoom: { store.zoomPercent = $0 },
                onFit: { store.zoomPercent = 100 }
            )

            PreviewRibbonDivider()

            // 5. Buscar, Diff, Estadísticas y Píldoras de Modo de Vista
            PreviewRibbonToggleButton(
                "magnifyingglass",
                isOn: Binding(
                    get: { store.showFindBar },
                    set: {
                        store.showFindBar = $0
                        if $0 { store.recomputeSearch(preserveIndex: true) }
                    }
                ),
                accentColor: PreviewRibbonPalette.jsonAccent,
                help: loc.text(es: "Buscar y filtrar (⌘F)", en: "Search & Filter (⌘F)")
            )

            PreviewRibbonIconButton(
                "arrow.left.arrow.right.square",
                active: showDiffPopover,
                accentColor: PreviewRibbonPalette.jsonAccent,
                help: loc.text(es: "Comparar (Diff) con el JSON del portapapeles", en: "Diff with Clipboard JSON")
            ) {
                diffResult = store.computeClipboardDiff()
                showDiffPopover.toggle()
            }
            .popover(isPresented: $showDiffPopover, arrowEdge: .bottom) {
                jsonDiffPopover
            }

            PreviewRibbonIconButton(
                "chart.bar.xaxis",
                active: showStatsPopover,
                accentColor: PreviewRibbonPalette.jsonAccent,
                help: loc.text(es: "Inspector de estadísticas JSON", en: "JSON Statistics Inspector")
            ) {
                showStatsPopover.toggle()
            }
            .popover(isPresented: $showStatsPopover, arrowEdge: .bottom) {
                jsonStatsPopover
            }

            PreviewRibbonDivider()

            // Píldoras compactas de modo: Árbol / Editor / Tabla
            HStack(spacing: 4) {
                PreviewRibbonPillButton(
                    loc.text(es: "Árbol", en: "Tree"),
                    systemName: "list.bullet.indent",
                    variant: store.viewMode == .tree ? .active : .standard,
                    accentColor: PreviewRibbonPalette.jsonAccent,
                    help: loc.text(es: "Vista de árbol interactivo", en: "Interactive tree view")
                ) {
                    store.viewMode = .tree
                }
                PreviewRibbonPillButton(
                    loc.text(es: "Editor", en: "Editor"),
                    systemName: "square.and.pencil",
                    variant: store.viewMode == .editor ? .active : .standard,
                    accentColor: PreviewRibbonPalette.jsonAccent,
                    help: loc.text(es: "Editor JSON formateado", en: "Editable pretty JSON")
                ) {
                    store.viewMode = .editor
                }
                PreviewRibbonPillButton(
                    loc.text(es: "Tabla", en: "Table"),
                    systemName: "tablecells",
                    variant: store.viewMode == .table ? .active : .standard,
                    accentColor: PreviewRibbonPalette.jsonAccent,
                    help: loc.text(es: "Vista de tabla ordenable", en: "Sortable table view")
                ) {
                    store.viewMode = .table
                }
            }

            PreviewRibbonDivider()

            // 6. Menú categorizado «Herramientas»
            PreviewMoreToolsMenu {
                Section(loc.text(es: "Formato y Limpieza", en: "Format & Cleanup")) {
                    Button { store.formatJSON(style: .twoSpaces) } label: {
                        Label(loc.text(es: "Formatear (2 espacios)", en: "Pretty-Print (2 spaces)"), systemImage: "text.alignleft")
                    }
                    Button { store.formatJSON(style: .fourSpaces) } label: {
                        Label(loc.text(es: "Formatear (4 espacios)", en: "Pretty-Print (4 spaces)"), systemImage: "text.alignleft")
                    }
                    Button { store.formatJSON(style: .tab) } label: {
                        Label(loc.text(es: "Formatear (Tabulación)", en: "Pretty-Print (Tab)"), systemImage: "arrow.right.to.line")
                    }
                    Button { store.formatJSON(style: .minified) } label: {
                        Label(loc.text(es: "Minificar (1 línea)", en: "Minify (Single Line)"), systemImage: "rectangle.compress.vertical")
                    }
                    Divider()
                    Button { store.sortKeys(ascending: true) } label: {
                        Label(loc.text(es: "Ordenar claves (A → Z)", en: "Sort Keys Recursively (A → Z)"), systemImage: "arrow.up.arrow.down")
                    }
                    Button { store.sortKeys(ascending: false) } label: {
                        Label(loc.text(es: "Ordenar claves (Z → A)", en: "Sort Keys Recursively (Z → A)"), systemImage: "arrow.up.arrow.down")
                    }
                    Divider()
                    Button { store.stripJSONCCommentsAndTrailingCommas() } label: {
                        Label(loc.text(es: "Limpiar comentarios JSONC y comas finales", en: "Strip JSONC Comments & Trailing Commas"), systemImage: "wand.and.stars")
                    }
                    Button { store.stripNulls(includeEmpty: false) } label: {
                        Label(loc.text(es: "Eliminar valores nulos (null)", en: "Strip Null Values"), systemImage: "trash.slash")
                    }
                    Button { store.stripNulls(includeEmpty: true) } label: {
                        Label(loc.text(es: "Eliminar nulos y valores vacíos", en: "Strip Null & Empty Values"), systemImage: "sparkles")
                    }
                    Button { store.unescapeAllNestedJSON() } label: {
                        Label(loc.text(es: "Desescapar cadenas JSON anidadas", en: "Unescape Nested JSON Strings"), systemImage: "arrow.up.left.and.arrow.down.right")
                    }
                }

                Section(loc.text(es: "Opciones de Vista", en: "View Options")) {
                    Button { store.showTypeBadges.toggle() } label: {
                        Label(
                            loc.text(
                                es: store.showTypeBadges ? "Ocultar etiquetas de tipo" : "Mostrar etiquetas de tipo",
                                en: store.showTypeBadges ? "Hide Type Badges" : "Show Type Badges"
                            ),
                            systemImage: "tag"
                        )
                    }
                    Button { store.showArrayIndices.toggle() } label: {
                        Label(
                            loc.text(
                                es: store.showArrayIndices ? "Ocultar índices de arreglo" : "Mostrar índices de arreglo",
                                en: store.showArrayIndices ? "Hide Array Indices" : "Show Array Indices"
                            ),
                            systemImage: "number"
                        )
                    }
                    Button { store.wordWrap.toggle() } label: {
                        Label(
                            loc.text(
                                es: store.wordWrap ? "Desactivar ajuste de línea" : "Activar ajuste de línea",
                                en: store.wordWrap ? "Disable Word Wrap" : "Enable Word Wrap"
                            ),
                            systemImage: "arrow.turn.down.left"
                        )
                    }
                    Button { store.showLineNumbers.toggle() } label: {
                        Label(
                            loc.text(
                                es: store.showLineNumbers ? "Ocultar números de línea" : "Mostrar números de línea",
                                en: store.showLineNumbers ? "Hide Line Numbers" : "Show Line Numbers"
                            ),
                            systemImage: "list.number"
                        )
                    }
                }

                Section(loc.text(es: "Exportar e Imprimir", en: "Export & Print")) {
                    Button { store.exportCSV() } label: {
                        Label(loc.text(es: "Exportar a CSV (.csv)…", en: "Export to CSV (.csv)…"), systemImage: "tablecells")
                    }
                    Button { store.exportYAML() } label: {
                        Label(loc.text(es: "Exportar a YAML (.yaml)…", en: "Export to YAML (.yaml)…"), systemImage: "doc.text")
                    }
                    Button { store.exportTypeScript() } label: {
                        Label(loc.text(es: "Exportar interfaz TypeScript (.ts)…", en: "Export TypeScript Interface (.ts)…"), systemImage: "chevron.left.forwardslash.chevron.right")
                    }
                    Button { store.exportSwiftCodable() } label: {
                        Label(loc.text(es: "Exportar struct Swift Codable (.swift)…", en: "Export Swift Codable Struct (.swift)…"), systemImage: "swift")
                    }
                    Divider()
                    Button { store.printDocument() } label: {
                        Label(loc.text(es: "Imprimir (⌘P)…", en: "Print (⌘P)…"), systemImage: "printer")
                    }
                }
            }
        } secondary: {
            jsonSecondaryToolsItems
        }
    }

    @ViewBuilder
    private var jsonSecondaryToolsItems: some View {
        // Slot 1 (siempre primero a la izquierda): Tipografía + Tamaño + A-/A+
        PreviewFontControls(
            selectedFamily: store.fontFamily,
            fontSize: store.fontSize,
            minSize: 9,
            maxSize: 32,
            accentColor: PreviewRibbonPalette.jsonAccent,
            onSelectFamily: { store.fontFamily = $0 },
            onSelectSize: { store.fontSize = $0 }
        )

        PreviewRibbonDivider(height: 14)

        PreviewRibbonPillButton(
            loc.text(es: "Expandir todo", en: "Expand All"),
            systemName: "chevron.down.square",
            accentColor: PreviewRibbonPalette.jsonAccent,
            disabled: store.parsedValue == nil
        ) {
            store.expandAll()
        }

        PreviewRibbonPillButton(
            loc.text(es: "Colapsar", en: "Collapse All"),
            systemName: "chevron.right.square",
            accentColor: PreviewRibbonPalette.jsonAccent,
            disabled: store.parsedValue == nil
        ) {
            store.collapseAll()
        }

        PreviewRibbonMenu(
            loc.text(es: "Nivel", en: "Depth"),
            systemName: "list.bullet.indent",
            accentColor: PreviewRibbonPalette.jsonAccent,
            help: loc.text(es: "Expandir árbol hasta un nivel", en: "Expand tree to depth"),
            disabled: store.parsedValue == nil
        ) {
            Button(loc.text(es: "Nivel 1", en: "Depth 1")) { store.expandToDepth(1) }
            Button(loc.text(es: "Nivel 2", en: "Depth 2")) { store.expandToDepth(2) }
            Button(loc.text(es: "Nivel 3", en: "Depth 3")) { store.expandToDepth(3) }
            Divider()
            Button(loc.text(es: "Expandir todo", en: "Expand All")) { store.expandAll() }
        }

        PreviewRibbonDivider()

        PreviewRibbonMenu(
            loc.text(es: "Formatear", en: "Format"),
            systemName: "text.alignleft",
            accentColor: PreviewRibbonPalette.jsonAccent,
            help: loc.text(es: "Formatear con indentación", en: "Pretty-print with indentation"),
            disabled: store.parsedValue == nil
        ) {
            Button(loc.text(es: "2 espacios", en: "2 spaces")) { store.formatJSON(style: .twoSpaces) }
            Button(loc.text(es: "4 espacios", en: "4 spaces")) { store.formatJSON(style: .fourSpaces) }
            Button(loc.text(es: "Tabulación", en: "Tab")) { store.formatJSON(style: .tab) }
        }

        PreviewRibbonPillButton(
            loc.text(es: "Minificar", en: "Minify"),
            systemName: "rectangle.compress.vertical",
            accentColor: PreviewRibbonPalette.jsonAccent,
            disabled: store.parsedValue == nil
        ) {
            store.formatJSON(style: .minified)
        }

        PreviewRibbonMenu(
            loc.text(es: "Ordenar", en: "Sort Keys"),
            systemName: "arrow.up.arrow.down",
            accentColor: PreviewRibbonPalette.jsonAccent,
            disabled: store.parsedValue == nil
        ) {
            Button(loc.text(es: "Claves A → Z", en: "Keys A → Z")) { store.sortKeys(ascending: true) }
            Button(loc.text(es: "Claves Z → A", en: "Keys Z → A")) { store.sortKeys(ascending: false) }
        }

        PreviewRibbonDivider()

        PreviewRibbonPillButton(
            loc.text(es: "Fix JSONC", en: "Fix JSONC"),
            systemName: "wand.and.stars",
            accentColor: PreviewRibbonPalette.jsonAccent,
            help: loc.text(es: "Eliminar comentarios // /* */ y comas finales", en: "Strip JSONC comments & trailing commas")
        ) {
            store.stripJSONCCommentsAndTrailingCommas()
        }

        PreviewRibbonPillButton(
            loc.text(es: "Sin nulos", en: "Strip Nulls"),
            systemName: "trash.slash",
            accentColor: PreviewRibbonPalette.jsonAccent,
            disabled: store.parsedValue == nil
        ) {
            store.stripNulls(includeEmpty: false)
        }

        PreviewRibbonPillButton(
            loc.text(es: "Desescapar", en: "Unescape"),
            systemName: "curlybraces.square",
            accentColor: PreviewRibbonPalette.jsonAccent,
            help: loc.text(es: "Parsear cadenas JSON anidadas", en: "Parse nested JSON string values"),
            disabled: store.parsedValue == nil
        ) {
            store.unescapeAllNestedJSON()
        }

        PreviewRibbonDivider()

        PreviewRibbonToggleButton(
            "tag",
            isOn: Binding(get: { store.showTypeBadges }, set: { store.showTypeBadges = $0 }),
            accentColor: PreviewRibbonPalette.jsonAccent,
            help: loc.text(es: "Mostrar etiquetas de tipo (STR, NUM, BOOL)", en: "Toggle Type Badges")
        )

        PreviewRibbonToggleButton(
            "number",
            isOn: Binding(get: { store.showArrayIndices }, set: { store.showArrayIndices = $0 }),
            accentColor: PreviewRibbonPalette.jsonAccent,
            help: loc.text(es: "Mostrar índices de arreglo [0], [1]…", en: "Toggle Array Indices")
        )

        PreviewRibbonToggleButton(
            "arrow.turn.down.left",
            isOn: Binding(get: { store.wordWrap }, set: { store.wordWrap = $0 }),
            accentColor: PreviewRibbonPalette.jsonAccent,
            help: loc.text(es: "Ajuste de línea en el editor", en: "Toggle Word Wrap in Editor")
        )

        PreviewRibbonToggleButton(
            "list.number",
            isOn: Binding(get: { store.showLineNumbers }, set: { store.showLineNumbers = $0 }),
            accentColor: PreviewRibbonPalette.jsonAccent,
            help: loc.text(es: "Mostrar números de línea en el editor", en: "Toggle Line Numbers in Editor")
        )
    }

    // MARK: - Barra de Búsqueda, Filtro y Reemplazo (⌘F)

    private var jsonFindReplaceBar: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                PreviewRibbonSearchField(
                    text: Binding(
                        get: { store.findQuery },
                        set: {
                            store.findQuery = $0
                            store.recomputeSearch(preserveIndex: false)
                        }
                    ),
                    placeholder: loc.text(es: "Buscar clave o valor…", en: "Search keys or values…"),
                    matchStatus: store.matchStatusLabel,
                    width: 175,
                    onSubmit: { store.navigateMatch(delta: 1, controller: editorController) },
                    onPrevious: { store.navigateMatch(delta: -1, controller: editorController) },
                    onNext: { store.navigateMatch(delta: 1, controller: editorController) },
                    onClear: { store.recomputeSearch(preserveIndex: false) }
                )

                PreviewRibbonToggleButton(
                    character: "Aa",
                    isOn: store.findCaseSensitive,
                    accentColor: PreviewRibbonPalette.jsonAccent,
                    help: loc.text(es: "Distinguir mayúsculas/minúsculas", en: "Match Case")
                ) {
                    store.findCaseSensitive.toggle()
                    store.recomputeSearch(preserveIndex: false)
                }

                if store.viewMode == .editor {
                    HStack(spacing: 5) {
                        Image(systemName: "arrow.triangle.2.circlepath")
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                        TextField(
                            loc.text(es: "Reemplazar con…", en: "Replace with…"),
                            text: Binding(
                                get: { store.replaceQuery },
                                set: { store.replaceQuery = $0 }
                            )
                        )
                        .textFieldStyle(.plain)
                        .font(.system(size: PreviewRibbonPalette.labelFontSize))
                        .frame(width: 135)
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
                        accentColor: PreviewRibbonPalette.jsonAccent,
                        disabled: store.editorMatchRanges.isEmpty
                    ) {
                        store.replaceCurrent(controller: editorController)
                    }

                    PreviewRibbonPillButton(
                        loc.text(es: "Todos", en: "All"),
                        accentColor: PreviewRibbonPalette.jsonAccent,
                        disabled: store.editorMatchRanges.isEmpty
                    ) {
                        store.replaceAll()
                    }
                }

                Spacer(minLength: 4)

                PreviewRibbonIconButton("xmark", help: loc.text(es: "Cerrar búsqueda", en: "Close Search")) {
                    store.showFindBar = false
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(PreviewRibbonPalette.secondaryRowBackground)
            Divider()
        }
    }

    // MARK: - Banner de Validación de Sintaxis JSON (Error + Línea/Columna)

    private func jsonValidationBanner(_ error: JSONParseError) -> some View {
        HStack(spacing: 10) {
            Image(systemName: "exclamationmark.octagon.fill")
                .font(.system(size: 14))
                .foregroundStyle(.red)
            VStack(alignment: .leading, spacing: 1) {
                Text(loc.text(
                    es: "Error de sintaxis JSON — Línea \(error.line), Columna \(error.column)",
                    en: "JSON Syntax Error — Line \(error.line), Column \(error.column)"
                ))
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(.red)
                Text(error.localizedMessage)
                    .font(.system(size: 11))
                    .foregroundStyle(.primary)
                    .lineLimit(2)
            }
            Spacer()
            Button {
                store.viewMode = .editor
                Task { @MainActor in
                    editorController.jumpToLine(error.line, column: error.column)
                }
            } label: {
                Label(loc.text(es: "Ir al error", en: "Jump to Error"), systemImage: "arrow.right.circle")
                    .font(.system(size: 11, weight: .medium))
            }
            .buttonStyle(.bordered)
            .controlSize(.small)

            Button {
                store.stripJSONCCommentsAndTrailingCommas()
            } label: {
                Label(loc.text(es: "Auto-corregir JSONC", en: "Auto-Fix JSONC"), systemImage: "wand.and.stars")
                    .font(.system(size: 11, weight: .medium))
            }
            .buttonStyle(.borderedProminent)
            .tint(.orange)
            .controlSize(.small)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background(Color.red.opacity(0.08))
        .overlay(alignment: .bottom) {
            Divider()
        }
    }

    private func jsonIndentationBanner(_ issue: JSONIndentationIssue) -> some View {
        HStack(spacing: 10) {
            Image(systemName: "text.alignleft")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(.orange)
            VStack(alignment: .leading, spacing: 1) {
                Text(loc.text(
                    es: "Validación de indentado JSON — Línea \(issue.line), Columna \(issue.column)",
                    en: "JSON Indentation Check — Line \(issue.line), Column \(issue.column)"
                ))
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(Color(red: 0.72, green: 0.38, blue: 0.0))
                Text(issue.localizedMessage)
                    .font(.system(size: 11))
                    .foregroundStyle(.primary)
                    .lineLimit(2)
            }
            Spacer()
            Button {
                store.viewMode = .editor
                Task { @MainActor in
                    editorController.jumpToLine(issue.line, column: issue.column)
                }
            } label: {
                Label(loc.text(es: "Ir a línea", en: "Jump to Line"), systemImage: "arrow.right.circle")
                    .font(.system(size: 11, weight: .medium))
            }
            .buttonStyle(.bordered)
            .controlSize(.small)

            Button {
                store.formatJSON(style: store.indentStyle == .minified ? .twoSpaces : store.indentStyle)
            } label: {
                Label(loc.text(es: "Formatear e indentar", en: "Format & Indent"), systemImage: "wand.and.stars")
                    .font(.system(size: 11, weight: .medium))
            }
            .buttonStyle(.borderedProminent)
            .tint(.orange)
            .controlSize(.small)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background(Color.orange.opacity(0.09))
        .overlay(alignment: .bottom) {
            Divider()
        }
    }

    // MARK: - Área Principal (Árbol / Editor Pretty JSON / Tabla)

    @ViewBuilder
    private var jsonMainContent: some View {
        switch store.viewMode {
        case .tree:
            if let root = store.parsedValue {
                VStack(spacing: 0) {
                    jsonPathBreadcrumbBar
                    Divider()
                    ScrollView([.vertical, .horizontal]) {
                        VStack(alignment: .leading, spacing: 2) {
                            JSONTreeNodeRowView(
                                store: store,
                                displayKey: nil,
                                arrayIndex: nil,
                                value: root,
                                path: [],
                                depth: 0
                            )
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(14)
                    }
                }
            } else {
                jsonInvalidFallbackView
            }

        case .editor:
            RichSourceTextEditorView(
                text: store.text,
                font: store.fontFamily.nsFont(size: store.effectiveFontSize),
                wordWrap: store.wordWrap,
                showLineNumbers: store.showLineNumbers,
                isEditable: true,
                controller: editorController,
                onTextChange: { newText in
                    store.applyUserTyping(newText)
                }
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity)

        case .table:
            if store.parsedValue != nil {
                jsonTableView
            } else {
                jsonInvalidFallbackView
            }
        }
    }

    private var jsonInvalidFallbackView: some View {
        VStack(spacing: 12) {
            Image(systemName: "curlybraces")
                .font(.system(size: 30))
                .foregroundStyle(.orange)
            Text(loc.text(es: "No se puede mostrar esta vista mientras el JSON tenga errores de sintaxis.", en: "Cannot render this view while JSON has syntax errors."))
                .font(.system(size: 12.5))
                .foregroundStyle(.secondary)
            HStack(spacing: 10) {
                Button(loc.text(es: "Abrir en Editor JSON", en: "Open in JSON Editor")) {
                    store.viewMode = .editor
                }
                .buttonStyle(.borderedProminent)
                Button(loc.text(es: "Auto-corregir JSONC", en: "Auto-Fix JSONC")) {
                    store.stripJSONCCommentsAndTrailingCommas()
                }
                .buttonStyle(.bordered)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - Barra JSONPath Breadcrumb

    private var jsonPathBreadcrumbBar: some View {
        HStack(spacing: 8) {
            Image(systemName: "point.topleft.down.curvedto.point.bottomright.up")
                .font(.system(size: 11))
                .foregroundStyle(PreviewRibbonPalette.jsonAccent)
            Text(store.selectedPathString)
                .font(.system(size: 11.5, weight: .medium, design: .monospaced))
                .foregroundStyle(.primary)
                .lineLimit(1)
                .truncationMode(.middle)
                .textSelection(.enabled)
            Spacer()
            Button {
                RichPreviewIO.copyText(store.selectedPathString)
                store.showToast(loc.text(es: "JSONPath copiado: \(store.selectedPathString)", en: "Copied JSONPath: \(store.selectedPathString)"))
            } label: {
                Label(loc.text(es: "Copiar ruta", en: "Copy Path"), systemImage: "doc.on.doc")
                    .font(.system(size: 10.5, weight: .medium))
            }
            .buttonStyle(.bordered)
            .controlSize(.mini)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 5)
        .background(Color.primary.opacity(0.025))
    }

    // MARK: - Vista de Tabla Ordenable para Arreglos de Objetos

    private var jsonTableView: some View {
        VStack(spacing: 0) {
            if store.tableDatasets.count > 1 {
                HStack(spacing: 8) {
                    Text(loc.text(es: "Conjunto:", en: "Dataset:"))
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(.secondary)
                    Picker(
                        "",
                        selection: Binding(
                            get: { store.selectedDatasetIndex },
                            set: {
                                store.selectedDatasetIndex = $0
                                store.tableSortColumn = nil
                            }
                        )
                    ) {
                        ForEach(Array(store.tableDatasets.enumerated()), id: \.offset) { idx, ds in
                            Text("\(ds.title) (\(ds.rows.count))").tag(idx)
                        }
                    }
                    .labelsHidden()
                    .frame(maxWidth: 260)
                    Spacer()
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(Color.primary.opacity(0.025))
                Divider()
            }

            if store.selectedDatasetIndex < store.tableDatasets.count {
                let dataset = store.tableDatasets[store.selectedDatasetIndex]
                let filteredRows = filteredAndSortedRows(for: dataset)
                let fontSz = store.effectiveFontSize

                ScrollView([.vertical, .horizontal]) {
                    LazyVStack(alignment: .leading, spacing: 0, pinnedViews: [.sectionHeaders]) {
                        Section {
                            ForEach(Array(filteredRows.enumerated()), id: \.offset) { rowIdx, row in
                                HStack(spacing: 0) {
                                    Text("\(rowIdx + 1)")
                                        .font(store.fontFamily.swiftUIFont(size: max(9.5, fontSz * 0.85)))
                                        .foregroundStyle(.tertiary)
                                        .frame(width: 44, alignment: .trailing)
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 6)

                                    ForEach(0..<dataset.columns.count, id: \.self) { colIdx in
                                        let cell = colIdx < row.count ? row[colIdx] : ""
                                        Text(cell)
                                            .font(store.fontFamily.swiftUIFont(size: fontSz))
                                            .lineLimit(2)
                                            .frame(width: 168, alignment: .leading)
                                            .padding(.horizontal, 8)
                                            .padding(.vertical, 6)
                                            .contentShape(Rectangle())
                                            .onTapGesture {
                                                RichPreviewIO.copyText(cell)
                                                store.showToast(loc.text(es: "Celda copiada", en: "Cell copied"))
                                            }
                                            .overlay(alignment: .leading) {
                                                Rectangle().fill(Color.primary.opacity(0.07)).frame(width: 0.75)
                                            }
                                    }
                                }
                                .background(rowIdx.isMultiple(of: 2) ? Color.clear : Color.primary.opacity(0.025))
                                .overlay(alignment: .bottom) {
                                    Rectangle().fill(Color.primary.opacity(0.06)).frame(height: 0.5)
                                }
                            }
                        } header: {
                            HStack(spacing: 0) {
                                Text("#")
                                    .font(.system(size: max(10, fontSz * 0.85), weight: .semibold))
                                    .foregroundStyle(.secondary)
                                    .frame(width: 44, alignment: .trailing)
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 7)

                                ForEach(dataset.columns, id: \.self) { col in
                                    let isSorted = store.tableSortColumn == col
                                    Button {
                                        if store.tableSortColumn == col {
                                            store.tableSortAscending.toggle()
                                        } else {
                                            store.tableSortColumn = col
                                            store.tableSortAscending = true
                                        }
                                    } label: {
                                        HStack(spacing: 4) {
                                            Text(col)
                                                .font(store.fontFamily.swiftUIFont(size: max(10.5, fontSz * 0.92), weight: .semibold))
                                                .lineLimit(1)
                                            Spacer(minLength: 2)
                                            if isSorted {
                                                Image(systemName: store.tableSortAscending ? "chevron.up" : "chevron.down")
                                                    .font(.system(size: 9, weight: .bold))
                                                    .foregroundStyle(PreviewRibbonPalette.jsonAccent)
                                            }
                                        }
                                        .frame(width: 168, alignment: .leading)
                                        .padding(.horizontal, 8)
                                        .padding(.vertical, 7)
                                        .contentShape(Rectangle())
                                    }
                                    .buttonStyle(.plain)
                                    .overlay(alignment: .leading) {
                                        Rectangle().fill(Color.primary.opacity(0.1)).frame(width: 0.75)
                                    }
                                }
                            }
                            .background(Color(nsColor: .controlBackgroundColor))
                            .overlay(alignment: .bottom) {
                                Divider()
                            }
                        }
                    }
                }
            } else {
                Text(loc.text(es: "No hay datos tabulares disponibles.", en: "No tabular data available."))
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
    }

    private func filteredAndSortedRows(for dataset: JSONTableDataset) -> [[String]] {
        var rows = dataset.rows
        if !store.findQuery.isEmpty {
            let options: String.CompareOptions = store.findCaseSensitive ? [] : [.caseInsensitive]
            rows = rows.filter { row in
                row.contains { $0.range(of: store.findQuery, options: options) != nil }
            }
        }
        if let sortCol = store.tableSortColumn,
           let colIdx = dataset.columns.firstIndex(of: sortCol) {
            rows.sort { lhs, rhs in
                let a = colIdx < lhs.count ? lhs[colIdx] : ""
                let b = colIdx < rhs.count ? rhs[colIdx] : ""
                if let na = Double(a), let nb = Double(b) {
                    return store.tableSortAscending ? (na < nb) : (na > nb)
                }
                let cmp = a.localizedStandardCompare(b)
                return store.tableSortAscending ? (cmp == .orderedAscending) : (cmp == .orderedDescending)
            }
        }
        return rows
    }

    // MARK: - Popover de Estadísticas JSON

    private var jsonStatsPopover: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label(loc.text(es: "Inspector JSON", en: "JSON Statistics Inspector"), systemImage: "chart.bar.xaxis")
                    .font(.system(size: 12.5, weight: .semibold))
                Spacer()
            }
            Divider()
            if let stats = store.stats {
                Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 6) {
                    jsonStatRow(loc.text(es: "Tipo raíz", en: "Root type"), loc.text(es: stats.rootTypeES, en: stats.rootTypeEN))
                    jsonStatRow(loc.text(es: "Total de claves", en: "Total keys"), "\(stats.totalKeys)")
                    jsonStatRow(loc.text(es: "Nodos totales", en: "Total nodes"), "\(stats.totalNodes)")
                    jsonStatRow(loc.text(es: "Profundidad máxima", en: "Max nesting depth"), "\(stats.maxDepth)")
                    Divider()
                    jsonStatRow(loc.text(es: "Objetos / Arreglos", en: "Objects / Arrays"), "\(stats.objectCount) / \(stats.arrayCount)")
                    jsonStatRow(loc.text(es: "Cadenas / Números", en: "Strings / Numbers"), "\(stats.stringCount) / \(stats.numberCount)")
                    jsonStatRow(loc.text(es: "Booleanos / Nulos", en: "Booleans / Nulls"), "\(stats.boolCount) / \(stats.nullCount)")
                    Divider()
                    jsonStatRow(loc.text(es: "Formateado (Pretty)", en: "Pretty size"), RichPreviewIO.formatByteCount(stats.prettyBytes))
                    jsonStatRow(loc.text(es: "Minificado", en: "Minified size"), RichPreviewIO.formatByteCount(stats.minifiedBytes))
                    jsonStatRow(loc.text(es: "Ahorro al minificar", en: "Minify savings"), String(format: "%.1f%%", stats.savingsPercent))
                }
            } else {
                Text(loc.text(es: "Corrige el error de sintaxis para inspeccionar estadísticas.", en: "Fix syntax errors to inspect JSON statistics."))
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
            }
        }
        .padding(14)
        .frame(width: 280)
    }

    private func jsonStatRow(_ label: String, _ value: String) -> some View {
        GridRow {
            Text(label)
                .font(.system(size: 11.5))
                .foregroundStyle(.secondary)
            Text(value)
                .font(.system(size: 11.5, weight: .semibold).monospacedDigit())
                .frame(maxWidth: .infinity, alignment: .trailing)
        }
    }

    // MARK: - Popover Diff con JSON del Portapapeles

    private var jsonDiffPopover: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label(loc.text(es: "Diff con Portapapeles", en: "Diff with Clipboard JSON"), systemImage: "arrow.left.arrow.right.square")
                    .font(.system(size: 12.5, weight: .semibold))
                Spacer()
                Button {
                    diffResult = store.computeClipboardDiff()
                } label: {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 11))
                }
                .buttonStyle(.plain)
                .help(loc.text(es: "Re-comparar", en: "Refresh diff"))
            }
            Divider()

            switch diffResult {
            case .none:
                ProgressView().controlSize(.small)
            case .some(.error(let message)):
                HStack(spacing: 8) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundStyle(.orange)
                    Text(message)
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                }
                .padding(.vertical, 6)
            case .some(.entries(let entries)):
                if entries.isEmpty {
                    HStack(spacing: 8) {
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundStyle(.green)
                        Text(loc.text(es: "Sin diferencias: el JSON del portapapeles es idéntico.", en: "No differences: clipboard JSON is identical."))
                            .font(.system(size: 12))
                    }
                    .padding(.vertical, 6)
                } else {
                    let added = entries.filter { $0.kind == .added }.count
                    let removed = entries.filter { $0.kind == .removed }.count
                    let changed = entries.filter { $0.kind == .changed }.count

                    HStack(spacing: 10) {
                        Text("+\(added)").font(.system(size: 11, weight: .semibold)).foregroundStyle(.green)
                        Text("-\(removed)").font(.system(size: 11, weight: .semibold)).foregroundStyle(.red)
                        Text("~\(changed)").font(.system(size: 11, weight: .semibold)).foregroundStyle(.orange)
                        Spacer()
                        Text(loc.text(es: "\(entries.count) cambios", en: "\(entries.count) diffs"))
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                    }

                    ScrollView(.vertical) {
                        VStack(alignment: .leading, spacing: 6) {
                            ForEach(entries) { entry in
                                VStack(alignment: .leading, spacing: 2) {
                                    HStack(spacing: 6) {
                                        Text(entry.kind == .added ? "+" : (entry.kind == .removed ? "−" : "~"))
                                            .font(.system(size: 11, weight: .bold, design: .monospaced))
                                            .foregroundStyle(entry.kind == .added ? Color.green : (entry.kind == .removed ? Color.red : Color.orange))
                                        Text(entry.path)
                                            .font(.system(size: 11, weight: .semibold, design: .monospaced))
                                            .lineLimit(1)
                                    }
                                    if let oldS = entry.oldSummary {
                                        Text("  − \(oldS)")
                                            .font(.system(size: 10.5, design: .monospaced))
                                            .foregroundStyle(Color.red.opacity(0.85))
                                            .lineLimit(1)
                                    }
                                    if let newS = entry.newSummary {
                                        Text("  + \(newS)")
                                            .font(.system(size: 10.5, design: .monospaced))
                                            .foregroundStyle(Color.green.opacity(0.9))
                                            .lineLimit(1)
                                    }
                                }
                                .padding(6)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(
                                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                                        .fill(Color.primary.opacity(0.035))
                                )
                            }
                        }
                    }
                    .frame(maxHeight: 280)
                }
            }
        }
        .padding(14)
        .frame(width: 390)
    }
}

// MARK: - Nodo Interactivo del Árbol JSON (Edición Inline, Agregar, Eliminar, Copiar Ruta/Subárbol)

private struct JSONTreeNodeRowView: View {
    let store: JSONDocumentStore
    let displayKey: String?
    let arrayIndex: Int?
    let value: JSONValue
    let path: [JSONPathSegment]
    let depth: Int

    @ViewState private var isHovered: Bool = false
    @ViewState private var showEditPopover: Bool = false
    @ViewState private var showAddPopover: Bool = false

    private var loc: LocalizationManager { LocalizationManager.shared }

    private var pathString: String {
        JSONValue.formatJSONPath(path)
    }

    private var isExpanded: Bool {
        store.isExpanded(pathString)
    }

    private var isSelected: Bool {
        store.selectedPath == path
    }

    private var isSearchMatch: Bool {
        store.treeMatchingPaths.contains(pathString)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            rowHeader

            if isExpanded {
                switch value {
                case .object(let entries):
                    VStack(alignment: .leading, spacing: 2) {
                        ForEach(Array(entries.enumerated()), id: \.offset) { _, entry in
                            JSONTreeNodeRowView(
                                store: store,
                                displayKey: entry.key,
                                arrayIndex: nil,
                                value: entry.value,
                                path: path + [.key(entry.key)],
                                depth: depth + 1
                            )
                        }
                    }
                    .padding(.leading, 18)

                case .array(let items):
                    VStack(alignment: .leading, spacing: 2) {
                        ForEach(Array(items.enumerated()), id: \.offset) { idx, item in
                            JSONTreeNodeRowView(
                                store: store,
                                displayKey: nil,
                                arrayIndex: idx,
                                value: item,
                                path: path + [.index(idx)],
                                depth: depth + 1
                            )
                        }
                    }
                    .padding(.leading, 18)

                default:
                    EmptyView()
                }
            }
        }
    }

    private var rowHeader: some View {
        let fontSize = store.effectiveFontSize

        return HStack(spacing: 6) {
            if value.isContainer {
                Button {
                    store.toggleExpanded(pathString)
                } label: {
                    Image(systemName: isExpanded ? "chevron.down" : "chevron.right")
                        .font(.system(size: max(9, fontSize * 0.72), weight: .semibold))
                        .foregroundStyle(.secondary)
                        .frame(width: 14, height: 14)
                }
                .buttonStyle(.plain)
            } else {
                Spacer().frame(width: 14)
            }

            if let displayKey {
                Text("\"\(displayKey)\":")
                    .font(store.fontFamily.swiftUIFont(size: fontSize, weight: .semibold))
                    .foregroundStyle(.purple)
            } else if let arrayIndex, store.showArrayIndices {
                Text("[\(arrayIndex)]")
                    .font(store.fontFamily.swiftUIFont(size: max(10, fontSize * 0.9), weight: .medium))
                    .foregroundStyle(.secondary)
            }

            if store.showTypeBadges {
                Text(value.typeBadge)
                    .font(.system(size: max(8.5, fontSize * 0.68), weight: .bold, design: .monospaced))
                    .foregroundStyle(badgeColor)
                    .padding(.horizontal, 4)
                    .padding(.vertical, 1)
                    .background(
                        RoundedRectangle(cornerRadius: 3, style: .continuous)
                            .fill(badgeColor.opacity(0.12))
                    )
            }

            valueSummaryText(fontSize: fontSize)

            if isHovered || isSelected {
                inlineQuickActions
            }
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 2.5)
        .background(
            RoundedRectangle(cornerRadius: 5, style: .continuous)
                .fill(
                    isSearchMatch
                        ? Color.yellow.opacity(0.28)
                        : (isSelected ? PreviewRibbonPalette.jsonAccent.opacity(0.13) : (isHovered ? Color.primary.opacity(0.045) : Color.clear))
                )
        )
        .contentShape(Rectangle())
        .onHover { isHovered = $0 }
        .onTapGesture {
            store.selectedPath = path
        }
        .contextMenu {
            nodeContextMenu
        }
        .popover(isPresented: $showEditPopover, arrowEdge: .trailing) {
            JSONLeafEditPopover(initialValue: value) { updated in
                store.updateLeafNode(at: path, newValue: updated)
                showEditPopover = false
            }
        }
        .popover(isPresented: $showAddPopover, arrowEdge: .trailing) {
            JSONAddNodePopover(isArrayContainer: isArrayNode) { keyName, newVal in
                if isArrayNode {
                    store.appendArrayElement(newVal, at: path)
                } else {
                    store.addObjectKey(keyName, value: newVal, at: path)
                }
                showAddPopover = false
            }
        }
    }

    private var isArrayNode: Bool {
        if case .array = value { return true }
        return false
    }

    @ViewBuilder
    private func valueSummaryText(fontSize: CGFloat) -> some View {
        switch value {
        case .object(let entries):
            Text("{ \(entries.count) }")
                .font(store.fontFamily.swiftUIFont(size: max(10, fontSize * 0.92)))
                .foregroundStyle(.secondary)
        case .array(let items):
            Text("[ \(items.count) ]")
                .font(store.fontFamily.swiftUIFont(size: max(10, fontSize * 0.92)))
                .foregroundStyle(.secondary)
        case .string(let s):
            Text("\"\(s)\"")
                .font(store.fontFamily.swiftUIFont(size: fontSize))
                .foregroundStyle(Color(nsColor: .systemGreen))
                .lineLimit(2)
                .textSelection(.enabled)
        case .number(let n):
            Text(n)
                .font(store.fontFamily.swiftUIFont(size: fontSize))
                .foregroundStyle(Color(nsColor: .systemBlue))
                .textSelection(.enabled)
        case .bool(let b):
            Text(b ? "true" : "false")
                .font(store.fontFamily.swiftUIFont(size: fontSize, weight: .semibold))
                .foregroundStyle(Color(nsColor: .systemOrange))
                .textSelection(.enabled)
        case .null:
            Text("null")
                .font(store.fontFamily.swiftUIFont(size: fontSize, weight: .medium))
                .foregroundStyle(.secondary)
                .italic()
        }
    }

    private var badgeColor: Color {
        switch value {
        case .object: return .purple
        case .array: return .teal
        case .string: return .green
        case .number: return .blue
        case .bool: return .orange
        case .null: return .secondary
        }
    }

    private var inlineQuickActions: some View {
        HStack(spacing: 4) {
            Button {
                RichPreviewIO.copyText(pathString)
                store.showToast(loc.text(es: "Ruta copiada: \(pathString)", en: "Copied path: \(pathString)"))
            } label: {
                Image(systemName: "point.topleft.down.curvedto.point.bottomright.up")
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
            .help(loc.text(es: "Copiar JSONPath (\(pathString))", en: "Copy JSONPath (\(pathString))"))

            Button {
                let payload = value.isContainer ? value.serialize(indent: .twoSpaces) : value.plainDisplayValue
                RichPreviewIO.copyText(payload)
                store.showToast(loc.text(es: "Valor copiado", en: "Node value copied"))
            } label: {
                Image(systemName: "doc.on.doc")
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
            .help(loc.text(es: "Copiar valor o subárbol", en: "Copy node value / subtree"))

            if !value.isContainer {
                Button {
                    showEditPopover = true
                } label: {
                    Image(systemName: "pencil")
                        .font(.system(size: 10))
                        .foregroundStyle(PreviewRibbonPalette.jsonAccent)
                }
                .buttonStyle(.plain)
                .help(loc.text(es: "Editar valor", en: "Edit leaf value"))
            }

            if value.looksLikeNestedJSON {
                Button {
                    store.unescapeNode(at: path)
                } label: {
                    Image(systemName: "curlybraces")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(.orange)
                }
                .buttonStyle(.plain)
                .help(loc.text(es: "Parsear JSON anidado", en: "Unescape nested JSON"))
            }

            if value.isContainer {
                Button {
                    showAddPopover = true
                } label: {
                    Image(systemName: "plus.circle")
                        .font(.system(size: 10.5))
                        .foregroundStyle(PreviewRibbonPalette.jsonAccent)
                }
                .buttonStyle(.plain)
                .help(isArrayNode
                    ? loc.text(es: "Agregar elemento al arreglo", en: "Add array element")
                    : loc.text(es: "Agregar clave al objeto", en: "Add object key"))
            }

            if !path.isEmpty {
                Button {
                    store.deleteNode(at: path)
                } label: {
                    Image(systemName: "trash")
                        .font(.system(size: 10))
                        .foregroundStyle(Color.red.opacity(0.8))
                }
                .buttonStyle(.plain)
                .help(loc.text(es: "Eliminar nodo", en: "Delete node"))
            }
        }
        .padding(.leading, 6)
    }

    @ViewBuilder
    private var nodeContextMenu: some View {
        Button {
            RichPreviewIO.copyText(pathString)
            store.showToast(loc.text(es: "JSONPath copiado", en: "JSONPath copied"))
        } label: {
            Label(loc.text(es: "Copiar JSONPath (\(pathString))", en: "Copy JSONPath (\(pathString))"), systemImage: "point.topleft.down.curvedto.point.bottomright.up")
        }

        Button {
            let payload = value.isContainer ? value.serialize(indent: .twoSpaces) : value.plainDisplayValue
            RichPreviewIO.copyText(payload)
            store.showToast(loc.text(es: "Valor copiado", en: "Value copied"))
        } label: {
            Label(
                value.isContainer
                    ? loc.text(es: "Copiar subárbol JSON", en: "Copy Subtree JSON")
                    : loc.text(es: "Copiar valor", en: "Copy Node Value"),
                systemImage: "doc.on.doc"
            )
        }

        Divider()

        if !value.isContainer {
            Button {
                showEditPopover = true
            } label: {
                Label(loc.text(es: "Editar valor…", en: "Edit Value…"), systemImage: "pencil")
            }
        }

        if value.looksLikeNestedJSON {
            Button {
                store.unescapeNode(at: path)
            } label: {
                Label(loc.text(es: "Parsear JSON anidado", en: "Unescape Nested JSON"), systemImage: "curlybraces")
            }
        }

        if value.isContainer {
            Button {
                showAddPopover = true
            } label: {
                Label(
                    isArrayNode
                        ? loc.text(es: "Agregar elemento…", en: "Add Element…")
                        : loc.text(es: "Agregar clave…", en: "Add Key…"),
                    systemImage: "plus.circle"
                )
            }
        }

        if !path.isEmpty {
            Divider()
            Button(role: .destructive) {
                store.deleteNode(at: path)
            } label: {
                Label(loc.text(es: "Eliminar nodo", en: "Delete Node"), systemImage: "trash")
            }
        }
    }
}

// MARK: - Popovers de Edición Inline y Alta de Nodos JSON

private enum JSONEditableLeafKind: String, CaseIterable, Identifiable {
    case string
    case number
    case bool
    case null

    var id: String { rawValue }
}

private struct JSONLeafEditPopover: View {
    let onCommit: (JSONValue) -> Void

    @ViewState private var kind: JSONEditableLeafKind
    @ViewState private var textValue: String
    @ViewState private var boolValue: Bool

    private var loc: LocalizationManager { LocalizationManager.shared }

    init(initialValue: JSONValue, onCommit: @escaping (JSONValue) -> Void) {
        self.onCommit = onCommit
        switch initialValue {
        case .string(let s):
            _kind = ViewState(initialValue: .string)
            _textValue = ViewState(initialValue: s)
            _boolValue = ViewState(initialValue: false)
        case .number(let n):
            _kind = ViewState(initialValue: .number)
            _textValue = ViewState(initialValue: n)
            _boolValue = ViewState(initialValue: false)
        case .bool(let b):
            _kind = ViewState(initialValue: .bool)
            _textValue = ViewState(initialValue: b ? "true" : "false")
            _boolValue = ViewState(initialValue: b)
        case .null, .object, .array:
            _kind = ViewState(initialValue: .null)
            _textValue = ViewState(initialValue: "")
            _boolValue = ViewState(initialValue: false)
        }
    }

    private var isNumberValid: Bool {
        guard kind == .number else { return true }
        let trimmed = textValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return false }
        if case .success(.number) = StrictJSONParser.parse(trimmed) { return true }
        return false
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(loc.text(es: "Editar valor del nodo", en: "Edit Node Value"))
                .font(.system(size: 12, weight: .semibold))

            Picker("", selection: $kind) {
                Text("String").tag(JSONEditableLeafKind.string)
                Text("Number").tag(JSONEditableLeafKind.number)
                Text("Bool").tag(JSONEditableLeafKind.bool)
                Text("Null").tag(JSONEditableLeafKind.null)
            }
            .pickerStyle(.segmented)
            .labelsHidden()

            switch kind {
            case .string:
                TextField(loc.text(es: "Texto…", en: "Text…"), text: $textValue)
                    .textFieldStyle(.roundedBorder)
            case .number:
                TextField("0", text: $textValue)
                    .textFieldStyle(.roundedBorder)
                if !isNumberValid {
                    Text(loc.text(es: "Ingresa un número JSON válido", en: "Enter a valid JSON number"))
                        .font(.system(size: 10.5))
                        .foregroundStyle(.red)
                }
            case .bool:
                Toggle(isOn: $boolValue) {
                    Text(boolValue ? "true" : "false")
                        .font(.system(size: 12, design: .monospaced))
                }
            case .null:
                Text("null")
                    .font(.system(size: 12, design: .monospaced))
                    .foregroundStyle(.secondary)
            }

            HStack {
                Spacer()
                Button(loc.text(es: "Aplicar", en: "Apply")) {
                    let result: JSONValue = switch kind {
                    case .string: .string(textValue)
                    case .number: .number(textValue.trimmingCharacters(in: .whitespacesAndNewlines))
                    case .bool: .bool(boolValue)
                    case .null: .null
                    }
                    onCommit(result)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
                .disabled(!isNumberValid)
            }
        }
        .padding(12)
        .frame(width: 260)
    }
}

private enum JSONNewNodeKind: String, CaseIterable, Identifiable {
    case string
    case number
    case bool
    case null
    case object
    case array

    var id: String { rawValue }
}

private struct JSONAddNodePopover: View {
    let isArrayContainer: Bool
    let onAdd: (String, JSONValue) -> Void

    @ViewState private var keyName: String = ""
    @ViewState private var nodeKind: JSONNewNodeKind = .string
    @ViewState private var valueText: String = ""
    @ViewState private var boolValue: Bool = true

    private var loc: LocalizationManager { LocalizationManager.shared }

    private var canSubmit: Bool {
        if !isArrayContainer && keyName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return false
        }
        if nodeKind == .number {
            let t = valueText.trimmingCharacters(in: .whitespacesAndNewlines)
            if case .success(.number) = StrictJSONParser.parse(t) { return true }
            return false
        }
        return true
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(isArrayContainer
                 ? loc.text(es: "Agregar elemento al arreglo", en: "Append Array Element")
                 : loc.text(es: "Agregar clave al objeto", en: "Add Object Key"))
                .font(.system(size: 12, weight: .semibold))

            if !isArrayContainer {
                TextField(loc.text(es: "Nombre de la clave…", en: "Key name…"), text: $keyName)
                    .textFieldStyle(.roundedBorder)
            }

            Picker(loc.text(es: "Tipo", en: "Type"), selection: $nodeKind) {
                Text("String").tag(JSONNewNodeKind.string)
                Text("Number").tag(JSONNewNodeKind.number)
                Text("Boolean").tag(JSONNewNodeKind.bool)
                Text("Null").tag(JSONNewNodeKind.null)
                Text("Object {}").tag(JSONNewNodeKind.object)
                Text("Array []").tag(JSONNewNodeKind.array)
            }

            switch nodeKind {
            case .string:
                TextField(loc.text(es: "Valor de texto…", en: "String value…"), text: $valueText)
                    .textFieldStyle(.roundedBorder)
            case .number:
                TextField("0", text: $valueText)
                    .textFieldStyle(.roundedBorder)
            case .bool:
                Toggle(boolValue ? "true" : "false", isOn: $boolValue)
            case .null, .object, .array:
                EmptyView()
            }

            HStack {
                Spacer()
                Button(loc.text(es: "Agregar", en: "Add")) {
                    let val: JSONValue = switch nodeKind {
                    case .string: .string(valueText)
                    case .number: .number(valueText.trimmingCharacters(in: .whitespacesAndNewlines))
                    case .bool: .bool(boolValue)
                    case .null: .null
                    case .object: .object([])
                    case .array: .array([])
                    }
                    onAdd(keyName.trimmingCharacters(in: .whitespacesAndNewlines), val)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
                .disabled(!canSubmit)
            }
        }
        .padding(12)
        .frame(width: 270)
    }
}


// MARK: - ============================================================================
// MARK: - SUBSISTEMA XML (.xml) — EDITOR, ÁRBOL INTERACTIVO Y VALIDACIÓN DE SINTAXIS E INDENTADO
// MARK: - ============================================================================

private enum XMLViewMode: String, CaseIterable, Identifiable, Sendable {
    case editor
    case tree

    var id: String { rawValue }
}

@MainActor
@Observable
private final class XMLDocumentStore {
    var currentFileURL: URL
    var text: String
    var savedText: String
    var wasTruncated: Bool

    var validationReport: XMLValidationReport = XMLValidationReport(
        syntaxError: nil,
        indentationIssue: nil,
        rootTree: nil,
        stats: nil
    )

    var viewMode: XMLViewMode = .editor
    var indentStyle: StructuredIndentStyle = .twoSpaces {
        didSet {
            if indentStyle != oldValue {
                revalidate()
            }
        }
    }
    var fontFamily: PreviewFontFamily = .menlo
    var fontSize: Double = 12.5
    var zoomPercent: Int = 100
    var wordWrap: Bool = true
    var showLineNumbers: Bool = true
    var showToolsRow: Bool = true
    var showFindBar: Bool = false

    var expandedNodeIDs: Set<String> = []
    var findQuery: String = ""
    var replaceQuery: String = ""
    var findCaseSensitive: Bool = false
    var editorMatchRanges: [NSRange] = []
    var activeMatchIndex: Int = 0

    private var undoStack: [String] = []
    private var redoStack: [String] = []
    private var lastTypingUndoTime: Date = .distantPast

    var statusMessage: String? = nil
    var statusIsError: Bool = false

    private var loc: LocalizationManager { LocalizationManager.shared }

    init(fileURL: URL, initialText: String, wasTruncated: Bool) {
        self.currentFileURL = fileURL
        self.text = initialText
        self.savedText = initialText
        self.wasTruncated = wasTruncated
        self.indentStyle = Self.detectIndentStyle(in: initialText)
        revalidate(initialExpand: true)
    }

    var isDirty: Bool { text != savedText }
    var canUndo: Bool { !undoStack.isEmpty }
    var canRedo: Bool { !redoStack.isEmpty }
    var baseDirectoryURL: URL { currentFileURL.deletingLastPathComponent() }

    var effectiveFontSize: CGFloat {
        max(8, min(48, CGFloat(fontSize) * CGFloat(zoomPercent) / 100.0))
    }

    var syntaxError: XMLSyntaxError? { validationReport.syntaxError }
    var indentationIssue: XMLIndentationIssue? { validationReport.indentationIssue }

    var matchStatusLabel: String? {
        guard !findQuery.isEmpty else { return nil }
        if editorMatchRanges.isEmpty { return "0 / 0" }
        return "\(min(activeMatchIndex + 1, editorMatchRanges.count)) / \(editorMatchRanges.count)"
    }

    private static func detectIndentStyle(in raw: String) -> StructuredIndentStyle {
        let lines = raw.components(separatedBy: "\n")
        if lines.count <= 1 { return .minified }
        for line in lines.prefix(30) {
            if line.hasPrefix("\t") { return .tab }
            if line.hasPrefix("    ") { return .fourSpaces }
            if line.hasPrefix("  ") { return .twoSpaces }
        }
        return .twoSpaces
    }

    func revalidate(initialExpand: Bool = false) {
        validationReport = XMLDocumentEngine.validate(xmlString: text, expectedIndent: indentStyle)
        if initialExpand, let root = validationReport.rootTree {
            var expanded: Set<String> = [root.id]
            for child in root.children.prefix(12) {
                expanded.insert(child.id)
            }
            expandedNodeIDs = expanded
        }
        recomputeSearch(preserveIndex: true)
    }

    func applyUserTyping(_ newText: String) {
        guard newText != text else { return }
        let now = Date()
        if now.timeIntervalSince(lastTypingUndoTime) > 1.2 || abs(newText.count - text.count) > 12 {
            pushUndo(text)
            lastTypingUndoTime = now
        }
        text = newText
        revalidate()
    }

    func applyMutationText(_ newText: String) {
        guard newText != text else { return }
        pushUndo(text)
        lastTypingUndoTime = .distantPast
        text = newText
        revalidate()
    }

    private func pushUndo(_ snapshot: String) {
        if undoStack.last == snapshot { return }
        undoStack.append(snapshot)
        if undoStack.count > 60 { undoStack.removeFirst() }
        redoStack.removeAll()
    }

    func undo() {
        guard let prev = undoStack.popLast() else { return }
        redoStack.append(text)
        text = prev
        revalidate()
    }

    func redo() {
        guard let next = redoStack.popLast() else { return }
        undoStack.append(text)
        text = next
        revalidate()
    }

    func formatPretty() {
        do {
            let style = (indentStyle == .minified) ? StructuredIndentStyle.twoSpaces : indentStyle
            if indentStyle == .minified { indentStyle = .twoSpaces }
            let formatted = try XMLDocumentEngine.formatPretty(text, indent: style)
            applyMutationText(formatted)
            showToast(loc.text(es: "XML formateado e indentado", en: "XML formatted and indented"))
        } catch {
            showToast(
                loc.text(es: "Corrige el error de sintaxis antes de formatear", en: "Fix XML syntax errors before formatting"),
                isError: true
            )
        }
    }

    func minify() {
        do {
            indentStyle = .minified
            let compacted = try XMLDocumentEngine.formatPretty(text, indent: .minified)
            applyMutationText(compacted)
            showToast(loc.text(es: "XML minificado", en: "XML minified"))
        } catch {
            showToast(
                loc.text(es: "Corrige el error de sintaxis antes de minificar", en: "Fix XML syntax errors before minifying"),
                isError: true
            )
        }
    }

    func validateNowAndNotify() {
        revalidate()
        if let err = syntaxError {
            showToast(
                loc.text(es: "Error XML en línea \(err.line), col \(err.column)", en: "XML error at line \(err.line), col \(err.column)"),
                isError: true
            )
        } else if let indentErr = indentationIssue {
            showToast(indentErr.localizedMessage, isError: true)
        } else {
            showToast(loc.text(es: "XML válido e indentado correctamente", en: "Valid XML & proper indentation"))
        }
    }

    func recomputeSearch(preserveIndex: Bool) {
        let q = findQuery
        guard !q.isEmpty else {
            editorMatchRanges = []
            activeMatchIndex = 0
            return
        }
        let ns = text as NSString
        let options: NSString.CompareOptions = findCaseSensitive ? [] : [.caseInsensitive]
        var ranges: [NSRange] = []
        var searchLocation = 0
        while searchLocation < ns.length {
            let found = ns.range(of: q, options: options, range: NSRange(location: searchLocation, length: ns.length - searchLocation))
            if found.location == NSNotFound { break }
            ranges.append(found)
            searchLocation = found.location + max(1, found.length)
        }
        editorMatchRanges = ranges
        if !preserveIndex || activeMatchIndex >= ranges.count {
            activeMatchIndex = 0
        }
    }

    func replaceCurrentMatch(using controller: RichSourceEditorController) {
        guard !editorMatchRanges.isEmpty else { return }
        let idx = min(activeMatchIndex, editorMatchRanges.count - 1)
        let range = editorMatchRanges[idx]
        let ns = NSMutableString(string: text)
        ns.replaceCharacters(in: range, with: replaceQuery)
        applyMutationText(ns as String)
        controller.selectAndScroll(range: NSRange(location: range.location, length: (replaceQuery as NSString).length))
    }

    func replaceAllMatches() {
        guard !findQuery.isEmpty else { return }
        let options: NSString.CompareOptions = findCaseSensitive ? [] : [.caseInsensitive]
        let mutable = NSMutableString(string: text)
        let count = mutable.replaceOccurrences(of: findQuery, with: replaceQuery, options: options, range: NSRange(location: 0, length: mutable.length))
        guard count > 0 else {
            showToast(loc.text(es: "Sin coincidencias", en: "No matches"))
            return
        }
        applyMutationText(mutable as String)
        showToast(loc.text(es: "\(count) reemplazo(s)", en: "\(count) replacement(s)"))
    }

    func save() {
        if wasTruncated {
            showToast(
                loc.text(es: "Archivo truncado: usa Guardar como… para no perder datos", en: "Truncated file: use Save As… to avoid data loss"),
                isError: true
            )
            saveAs()
            return
        }
        do {
            try RichPreviewIO.writeUTF8(text, to: currentFileURL)
            savedText = text
            showToast(loc.text(es: "XML guardado", en: "XML saved"))
        } catch {
            showToast(error.localizedDescription, isError: true)
        }
    }

    func saveAs() {
        guard let url = RichPreviewIO.presentSavePanel(
            defaultName: currentFileURL.lastPathComponent,
            directoryURL: baseDirectoryURL,
            title: loc.text(es: "Guardar XML como…", en: "Save XML As…"),
            contentTypes: [.xml, .plainText]
        ) else { return }
        do {
            try RichPreviewIO.writeUTF8(text, to: url)
            currentFileURL = url
            savedText = text
            wasTruncated = false
            showToast(loc.text(es: "Guardado en \(url.lastPathComponent)", en: "Saved to \(url.lastPathComponent)"))
        } catch {
            showToast(error.localizedDescription, isError: true)
        }
    }

    func printDocument() {
        let attr = NSAttributedString(
            string: text,
            attributes: [.font: PreviewFontFamily.menlo.nsFont(size: 11)]
        )
        RichPreviewIO.printAttributedString(attr, jobTitle: currentFileURL.lastPathComponent)
    }

    func showToast(_ message: String, isError: Bool = false) {
        statusMessage = message
        statusIsError = isError
        Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(2.8))
            if self?.statusMessage == message {
                self?.statusMessage = nil
                self?.statusIsError = false
            }
        }
    }
}

private struct XMLRichPreviewView: View {
    @ViewState private var store: XMLDocumentStore
    @ViewState private var editorController = RichSourceEditorController()
    @ViewState private var showSaveValidationAlert: Bool = false
    @ViewState private var pendingSaveAsAfterAlert: Bool = false

    private var loc: LocalizationManager { LocalizationManager.shared }

    init(fileURL: URL, initialText: String, wasTruncated: Bool) {
        _store = ViewState(initialValue: XMLDocumentStore(
            fileURL: fileURL,
            initialText: initialText,
            wasTruncated: wasTruncated
        ))
    }

    private var footerStatsText: String {
        let sizeText = RichPreviewIO.formatByteCount(store.text.utf8.count)
        if let err = store.syntaxError {
            return loc.text(
                es: "XML inválido (Línea \(err.line), Col \(err.column)) • \(sizeText)",
                en: "Invalid XML (Line \(err.line), Col \(err.column)) • \(sizeText)"
            )
        }
        if let stats = store.validationReport.stats {
            let indentLabel = store.indentationIssue == nil
                ? loc.text(es: "Indentado OK", en: "Indent OK")
                : loc.text(es: "Indentado inconsistente", en: "Indent mismatch")
            return loc.text(
                es: "XML válido • \(stats.elementCount) nodos • \(stats.attributeCount) atrib. • Prof. \(stats.maxDepth) • \(indentLabel) • \(sizeText)",
                en: "Valid XML • \(stats.elementCount) nodes • \(stats.attributeCount) attrs • Depth \(stats.maxDepth) • \(indentLabel) • \(sizeText)"
            )
        }
        return sizeText
    }

    var body: some View {
        VStack(spacing: 0) {
            xmlRibbon

            if store.showFindBar {
                xmlFindReplaceBar
            }

            if let error = store.syntaxError {
                xmlSyntaxBanner(error)
            } else if let indentIssue = store.indentationIssue {
                xmlIndentationBanner(indentIssue)
            }

            xmlMainContent
                .frame(maxWidth: .infinity, maxHeight: .infinity)

            PreviewStatusFooterBar(
                statsText: footerStatsText,
                statusMessage: store.statusMessage,
                isError: store.statusIsError,
                badgeText: store.syntaxError != nil
                    ? loc.text(es: "XML • Error", en: "XML • Invalid")
                    : (store.indentationIssue != nil
                        ? loc.text(es: "XML • Indentado", en: "XML • Indent")
                        : (store.isDirty ? loc.text(es: "XML • Sin guardar", en: "XML • Unsaved") : "XML")),
                badgeColor: store.syntaxError != nil
                    ? .red
                    : (store.indentationIssue != nil
                        ? .orange
                        : (store.isDirty ? PreviewRibbonPalette.dirtyIndicatorColor : PreviewRibbonPalette.jsonAccent)),
                zoomPercent: store.zoomPercent,
                onZoomOut: { store.zoomPercent = max(50, store.zoomPercent - 15) },
                onZoomIn: { store.zoomPercent = min(250, store.zoomPercent + 15) },
                onSelectZoom: { store.zoomPercent = $0 },
                onZoomFit: { store.zoomPercent = 100 }
            )
        }
        .background {
            Group {
                Button("") { requestValidatedSave(saveAs: false) }.keyboardShortcut("s", modifiers: .command)
                Button("") { requestValidatedSave(saveAs: true) }.keyboardShortcut("s", modifiers: [.command, .shift])
                Button("") {
                    store.showFindBar.toggle()
                    store.recomputeSearch(preserveIndex: true)
                }.keyboardShortcut("f", modifiers: .command)
                Button("") { store.printDocument() }.keyboardShortcut("p", modifiers: .command)
                Button("") { store.zoomPercent = min(250, store.zoomPercent + 15) }.keyboardShortcut("=", modifiers: .command)
                Button("") { store.zoomPercent = max(50, store.zoomPercent - 15) }.keyboardShortcut("-", modifiers: .command)
                Button("") { store.zoomPercent = 100 }.keyboardShortcut("0", modifiers: .command)
            }
            .opacity(0)
            .allowsHitTesting(false)
        }
        .alert(
            store.syntaxError != nil
                ? loc.text(es: "Error de formato XML", en: "XML Format Error")
                : loc.text(es: "Indentado XML inconsistente", en: "Inconsistent XML Indentation"),
            isPresented: $showSaveValidationAlert
        ) {
            if let err = store.syntaxError {
                Button(loc.text(es: "Ir al error", en: "Jump to Error")) {
                    store.viewMode = .editor
                    Task { @MainActor in
                        editorController.jumpToLine(err.line, column: err.column)
                    }
                }
                Button(loc.text(es: "Guardar igual", en: "Save Anyway"), role: .destructive) {
                    if pendingSaveAsAfterAlert { store.saveAs() } else { store.save() }
                }
                Button(loc.text(es: "Cancelar", en: "Cancel"), role: .cancel) {}
            } else {
                Button(loc.text(es: "Formatear y guardar", en: "Format & Save")) {
                    store.formatPretty()
                    if pendingSaveAsAfterAlert { store.saveAs() } else { store.save() }
                }
                Button(loc.text(es: "Guardar sin formatear", en: "Save Without Formatting")) {
                    if pendingSaveAsAfterAlert { store.saveAs() } else { store.save() }
                }
                Button(loc.text(es: "Cancelar", en: "Cancel"), role: .cancel) {}
            }
        } message: {
            if let err = store.syntaxError {
                Text(loc.text(
                    es: "El XML tiene un error de sintaxis en la línea \(err.line), columna \(err.column): \(err.localizedMessage)",
                    en: "The XML has a syntax error at line \(err.line), column \(err.column): \(err.localizedMessage)"
                ))
            } else if let issue = store.indentationIssue {
                Text(issue.localizedMessage)
            }
        }
    }

    private func requestValidatedSave(saveAs: Bool) {
        if store.syntaxError != nil || store.indentationIssue != nil {
            pendingSaveAsAfterAlert = saveAs
            showSaveValidationAlert = true
            return
        }
        if saveAs { store.saveAs() } else { store.save() }
    }

    private var xmlRibbon: some View {
        PreviewRibbonContainer(
            accentColor: PreviewRibbonPalette.jsonAccent,
            isSecondaryExpanded: Binding(
                get: { store.showToolsRow },
                set: { store.showToolsRow = $0 }
            ),
            secondaryToggleTitle: loc.text(es: "Formato", en: "Format")
        ) {
            PreviewSaveActionGroup(
                isDirty: store.isDirty,
                accentColor: PreviewRibbonPalette.jsonAccent,
                onSave: { requestValidatedSave(saveAs: false) },
                onSaveAs: { requestValidatedSave(saveAs: true) }
            )

            PreviewRibbonDivider()

            PreviewRibbonIconButton(
                "arrow.uturn.backward",
                accentColor: PreviewRibbonPalette.jsonAccent,
                help: loc.text(es: "Deshacer (⌘Z)", en: "Undo (⌘Z)"),
                disabled: !store.canUndo
            ) {
                store.undo()
            }

            PreviewRibbonIconButton(
                "arrow.uturn.forward",
                accentColor: PreviewRibbonPalette.jsonAccent,
                help: loc.text(es: "Rehacer (⇧⌘Z)", en: "Redo (⇧⌘Z)"),
                disabled: !store.canRedo
            ) {
                store.redo()
            }

            PreviewRibbonDivider()

            PreviewCopyActionMenu {
                Button {
                    let formatted = (try? XMLDocumentEngine.formatPretty(store.text, indent: store.indentStyle == .minified ? .twoSpaces : store.indentStyle)) ?? store.text
                    RichPreviewIO.copyText(formatted)
                    store.showToast(loc.text(es: "XML formateado copiado", en: "Pretty XML copied"))
                } label: {
                    Label(loc.text(es: "Copiar XML formateado", en: "Copy Pretty XML"), systemImage: "chevron.left.forwardslash.chevron.right")
                }
                Button {
                    let minText = (try? XMLDocumentEngine.formatPretty(store.text, indent: .minified)) ?? store.text
                    RichPreviewIO.copyText(minText)
                    store.showToast(loc.text(es: "XML minificado copiado", en: "Minified XML copied"))
                } label: {
                    Label(loc.text(es: "Copiar XML minificado", en: "Copy Minified XML"), systemImage: "arrow.right.and.line.vertical.and.arrow.left")
                }
                Divider()
                Button {
                    RichPreviewIO.copyText(store.currentFileURL.path)
                    store.showToast(loc.text(es: "Ruta copiada", en: "File path copied"))
                } label: {
                    Label(loc.text(es: "Copiar ruta del archivo", en: "Copy File Path"), systemImage: "link")
                }
            }

            PreviewRibbonDivider()

            PreviewZoomControls(
                zoomPercent: store.zoomPercent,
                minZoom: 50,
                maxZoom: 250,
                onZoomOut: { store.zoomPercent = max(50, store.zoomPercent - 15) },
                onZoomIn: { store.zoomPercent = min(250, store.zoomPercent + 15) },
                onSelectZoom: { store.zoomPercent = $0 },
                onFit: { store.zoomPercent = 100 }
            )

            PreviewRibbonDivider()

            Picker("", selection: Binding(
                get: { store.viewMode },
                set: { store.viewMode = $0 }
            )) {
                Text(loc.text(es: "Editor XML", en: "XML Editor")).tag(XMLViewMode.editor)
                Text(loc.text(es: "Árbol", en: "Tree")).tag(XMLViewMode.tree)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .frame(width: 170)

            PreviewRibbonDivider()

            PreviewRibbonToggleButton(
                "magnifyingglass",
                isOn: Binding(
                    get: { store.showFindBar },
                    set: {
                        store.showFindBar = $0
                        store.recomputeSearch(preserveIndex: true)
                    }
                ),
                accentColor: PreviewRibbonPalette.jsonAccent,
                help: loc.text(es: "Buscar y reemplazar (⌘F)", en: "Find & Replace (⌘F)")
            )

            PreviewRibbonIconButton(
                "checkmark.shield",
                accentColor: PreviewRibbonPalette.jsonAccent,
                help: loc.text(es: "Validar XML e indentado", en: "Validate XML & Indentation")
            ) {
                store.validateNowAndNotify()
            }

            PreviewRibbonIconButton(
                "printer",
                accentColor: PreviewRibbonPalette.jsonAccent,
                help: loc.text(es: "Imprimir XML (⌘P)", en: "Print XML (⌘P)")
            ) {
                store.printDocument()
            }
        } secondary: {
            PreviewFontControls(
                selectedFamily: store.fontFamily,
                fontSize: store.fontSize,
                minSize: 9,
                maxSize: 28,
                accentColor: PreviewRibbonPalette.jsonAccent,
                onSelectFamily: { store.fontFamily = $0 },
                onSelectSize: { store.fontSize = $0 }
            )

            PreviewRibbonDivider()

            Menu {
                ForEach(StructuredIndentStyle.allCases) { style in
                    Button {
                        store.indentStyle = style
                    } label: {
                        if store.indentStyle == style {
                            Label(style.localizedName, systemImage: "checkmark")
                        } else {
                            Text(style.localizedName)
                        }
                    }
                }
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "increase.indent")
                        .font(.system(size: 11))
                    Text(store.indentStyle.localizedName)
                        .font(.system(size: 11.5, weight: .medium))
                }
                .padding(.horizontal, 8)
                .frame(height: 26)
                .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
            }
            .menuStyle(.borderlessButton)
            .fixedSize()
            .help(loc.text(es: "Estilo de indentado esperado", en: "Expected indentation style"))

            PreviewRibbonPillButton(
                loc.text(es: "Formatear", en: "Format"),
                systemName: "wand.and.stars",
                accentColor: PreviewRibbonPalette.jsonAccent
            ) {
                store.formatPretty()
            }

            PreviewRibbonPillButton(
                loc.text(es: "Minificar", en: "Minify"),
                systemName: "arrow.right.and.line.vertical.and.arrow.left",
                accentColor: PreviewRibbonPalette.jsonAccent
            ) {
                store.minify()
            }

            PreviewRibbonDivider()

            PreviewRibbonToggleButton(
                "list.number",
                isOn: Binding(
                    get: { store.showLineNumbers },
                    set: { store.showLineNumbers = $0 }
                ),
                accentColor: PreviewRibbonPalette.jsonAccent,
                help: loc.text(es: "Números de línea", en: "Line numbers")
            )

            PreviewRibbonToggleButton(
                "text.alignleft",
                isOn: Binding(
                    get: { store.wordWrap },
                    set: { store.wordWrap = $0 }
                ),
                accentColor: PreviewRibbonPalette.jsonAccent,
                help: loc.text(es: "Ajustar líneas", en: "Word wrap")
            )
        }
    }

    private var xmlFindReplaceBar: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
            TextField(
                loc.text(es: "Buscar en XML…", en: "Find in XML…"),
                text: Binding(
                    get: { store.findQuery },
                    set: {
                        store.findQuery = $0
                        store.recomputeSearch(preserveIndex: false)
                    }
                )
            )
            .textFieldStyle(.roundedBorder)
            .controlSize(.small)
            .frame(maxWidth: 200)

            TextField(
                loc.text(es: "Reemplazar con…", en: "Replace with…"),
                text: Binding(
                    get: { store.replaceQuery },
                    set: { store.replaceQuery = $0 }
                )
            )
            .textFieldStyle(.roundedBorder)
            .controlSize(.small)
            .frame(maxWidth: 160)

            if let matchLabel = store.matchStatusLabel {
                Text(matchLabel)
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(.secondary)
            }

            Button {
                guard !store.editorMatchRanges.isEmpty else { return }
                store.activeMatchIndex = (store.activeMatchIndex - 1 + store.editorMatchRanges.count) % store.editorMatchRanges.count
                editorController.selectAndScroll(range: store.editorMatchRanges[store.activeMatchIndex])
            } label: {
                Image(systemName: "chevron.up")
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
            .disabled(store.editorMatchRanges.isEmpty)

            Button {
                guard !store.editorMatchRanges.isEmpty else { return }
                store.activeMatchIndex = (store.activeMatchIndex + 1) % store.editorMatchRanges.count
                editorController.selectAndScroll(range: store.editorMatchRanges[store.activeMatchIndex])
            } label: {
                Image(systemName: "chevron.down")
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
            .disabled(store.editorMatchRanges.isEmpty)

            Button(loc.text(es: "Reemplazar", en: "Replace")) {
                store.replaceCurrentMatch(using: editorController)
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
            .disabled(store.editorMatchRanges.isEmpty)

            Button(loc.text(es: "Todos", en: "All")) {
                store.replaceAllMatches()
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
            .disabled(store.editorMatchRanges.isEmpty)

            Spacer()

            Button {
                store.showFindBar = false
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 10, weight: .semibold))
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background(Color(nsColor: .controlBackgroundColor))
        .overlay(alignment: .bottom) { Divider() }
        .environment(\.colorScheme, .light)
    }

    private func xmlSyntaxBanner(_ error: XMLSyntaxError) -> some View {
        HStack(spacing: 10) {
            Image(systemName: "exclamationmark.octagon.fill")
                .font(.system(size: 14))
                .foregroundStyle(.red)
            VStack(alignment: .leading, spacing: 1) {
                Text(loc.text(
                    es: "Error de sintaxis XML — Línea \(error.line), Columna \(error.column)",
                    en: "XML Syntax Error — Line \(error.line), Column \(error.column)"
                ))
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(.red)
                Text(error.localizedMessage)
                    .font(.system(size: 11))
                    .foregroundStyle(.primary)
                    .lineLimit(2)
            }
            Spacer()
            Button {
                store.viewMode = .editor
                Task { @MainActor in
                    editorController.jumpToLine(error.line, column: error.column)
                }
            } label: {
                Label(loc.text(es: "Ir al error", en: "Jump to Error"), systemImage: "arrow.right.circle")
                    .font(.system(size: 11, weight: .medium))
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background(Color.red.opacity(0.08))
        .overlay(alignment: .bottom) { Divider() }
    }

    private func xmlIndentationBanner(_ issue: XMLIndentationIssue) -> some View {
        HStack(spacing: 10) {
            Image(systemName: "text.alignleft")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(.orange)
            VStack(alignment: .leading, spacing: 1) {
                Text(loc.text(
                    es: "Validación de indentado XML — Línea \(issue.line), Columna \(issue.column)",
                    en: "XML Indentation Check — Line \(issue.line), Column \(issue.column)"
                ))
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(Color(red: 0.72, green: 0.38, blue: 0.0))
                Text(issue.localizedMessage)
                    .font(.system(size: 11))
                    .foregroundStyle(.primary)
                    .lineLimit(2)
            }
            Spacer()
            Button {
                store.viewMode = .editor
                Task { @MainActor in
                    editorController.jumpToLine(issue.line, column: issue.column)
                }
            } label: {
                Label(loc.text(es: "Ir a línea", en: "Jump to Line"), systemImage: "arrow.right.circle")
                    .font(.system(size: 11, weight: .medium))
            }
            .buttonStyle(.bordered)
            .controlSize(.small)

            Button {
                store.formatPretty()
            } label: {
                Label(loc.text(es: "Formatear e indentar", en: "Format & Indent"), systemImage: "wand.and.stars")
                    .font(.system(size: 11, weight: .medium))
            }
            .buttonStyle(.borderedProminent)
            .tint(.orange)
            .controlSize(.small)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background(Color.orange.opacity(0.09))
        .overlay(alignment: .bottom) { Divider() }
    }

    @ViewBuilder
    private var xmlMainContent: some View {
        switch store.viewMode {
        case .editor:
            RichSourceTextEditorView(
                text: store.text,
                font: store.fontFamily.nsFont(size: store.effectiveFontSize),
                wordWrap: store.wordWrap,
                showLineNumbers: store.showLineNumbers,
                isEditable: true,
                controller: editorController,
                onTextChange: { store.applyUserTyping($0) }
            )
        case .tree:
            if let root = store.validationReport.rootTree {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 2) {
                        XMLTreeNodeRowView(
                            node: root,
                            depth: 0,
                            expandedIDs: Binding(
                                get: { store.expandedNodeIDs },
                                set: { store.expandedNodeIDs = $0 }
                            ),
                            onCopyXPath: { xPath in
                                RichPreviewIO.copyText(xPath)
                                store.showToast(loc.text(es: "XPath copiado: \(xPath)", en: "XPath copied: \(xPath)"))
                            }
                        )
                    }
                    .padding(12)
                }
                .background(Color.white)
                .environment(\.colorScheme, .light)
            } else {
                VStack(spacing: 8) {
                    Image(systemName: "exclamationmark.triangle")
                        .font(.system(size: 26))
                        .foregroundStyle(.orange)
                    Text(loc.text(
                        es: "Corrige el error de sintaxis XML para visualizar el árbol.",
                        en: "Fix the XML syntax error to view the tree."
                    ))
                    .font(.system(size: 12.5))
                    .foregroundStyle(.secondary)
                    Button(loc.text(es: "Abrir Editor XML", en: "Open XML Editor")) {
                        store.viewMode = .editor
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Color.white)
                .environment(\.colorScheme, .light)
            }
        }
    }
}

private struct XMLTreeNodeRowView: View {
    let node: XMLTreeItem
    let depth: Int
    @Binding var expandedIDs: Set<String>
    let onCopyXPath: (String) -> Void

    private var isExpanded: Bool {
        expandedIDs.contains(node.id)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 6) {
                if !node.children.isEmpty {
                    Button {
                        if isExpanded {
                            expandedIDs.remove(node.id)
                        } else {
                            expandedIDs.insert(node.id)
                        }
                    } label: {
                        Image(systemName: isExpanded ? "chevron.down" : "chevron.right")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(.secondary)
                            .frame(width: 14, height: 14)
                    }
                    .buttonStyle(.plain)
                } else {
                    Color.clear.frame(width: 14, height: 14)
                }

                Text("<\(node.name)>")
                    .font(.system(size: 12, weight: .semibold, design: .monospaced))
                    .foregroundStyle(Color(red: 0.06, green: 0.34, blue: 0.65))

                ForEach(Array(node.attributes.prefix(4).enumerated()), id: \.offset) { _, attr in
                    Text("\(attr.key)=\"\(attr.value)\"")
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(Color(red: 0.50, green: 0.25, blue: 0.05))
                        .padding(.horizontal, 4)
                        .padding(.vertical, 1)
                        .background(Color.orange.opacity(0.08), in: RoundedRectangle(cornerRadius: 4))
                }

                if let textVal = node.textValue {
                    Text(textVal)
                        .font(.system(size: 11.5, design: .monospaced))
                        .foregroundStyle(Color(red: 0.12, green: 0.45, blue: 0.18))
                        .lineLimit(1)
                }

                if !node.children.isEmpty {
                    Text("(\(node.children.count))")
                        .font(.system(size: 10.5))
                        .foregroundStyle(.secondary)
                }

                Spacer()
            }
            .padding(.leading, CGFloat(depth) * 16)
            .padding(.vertical, 3)
            .contentShape(Rectangle())
            .contextMenu {
                Button {
                    onCopyXPath(node.xPath)
                } label: {
                    Label("Copy XPath", systemImage: "link")
                }
            }

            if isExpanded {
                ForEach(node.children) { child in
                    XMLTreeNodeRowView(
                        node: child,
                        depth: depth + 1,
                        expandedIDs: $expandedIDs,
                        onCopyXPath: onCopyXPath
                    )
                }
            }
        }
    }
}
