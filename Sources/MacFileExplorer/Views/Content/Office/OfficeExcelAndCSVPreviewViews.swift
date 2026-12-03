import AppKit
import SwiftUI
import WebKit

// MARK: - Visor / Editor Interactivo de CSV y TSV

public struct CSVSpreadsheetPreviewView: View {
    public let fileURL: URL

    @Bindable private var loc = LocalizationManager.shared
    @Bindable private var officePrefs = OfficePreferences.shared
    @ViewState private var table = SpreadsheetTableData(rows: [[""]])
    @ViewState private var delimiterOption: CSVDelimiterOption = .auto
    @ViewState private var activeDelimiter: Character = ","
    @ViewState private var alwaysQuote: Bool = false
    @ViewState private var encodingName: String = "UTF-8"
    @ViewState private var firstRowIsHeader: Bool = true
    @ViewState private var isLoading: Bool = true
    @ViewState private var loadError: String? = nil
    @ViewState private var hasUnsavedChanges: Bool = false
    @ViewState private var statusToast: String? = nil
    @ViewState private var wasTruncated: Bool = false

    public init(fileURL: URL) {
        self.fileURL = fileURL
        _firstRowIsHeader = ViewState(initialValue: OfficePreferences.shared.csvFirstRowIsHeaderByDefault)
    }

    private var detectedDelimiterLabel: String {
        switch activeDelimiter {
        case ",": return ","
        case ";": return ";"
        case "\t": return "Tab"
        case "|": return "|"
        default: return String(activeDelimiter)
        }
    }

    public var body: some View {
        Group {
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
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                VStack(spacing: 0) {
                    if wasTruncated {
                        HStack(spacing: 6) {
                            Image(systemName: "info.circle.fill").foregroundStyle(.orange)
                            Text(loc.text(
                                es: "Archivo muy grande (> 12 MB): se cargaron los primeros 12 MB para vista rápida instantánea. Usá «Guardar como…» para exportar.",
                                en: "Large file (> 12 MB): loaded the first 12 MB for instant preview. Use \"Save As…\" to export."
                            ))
                            .font(.system(size: 11))
                            Spacer()
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 5)
                        .background(Color.orange.opacity(0.12))
                    }

                    SpreadsheetEditorView(
                        table: $table,
                        fileURL: fileURL,
                        sheetKey: "\(fileURL.path)#\(delimiterOption.rawValue)",
                        isCSVMode: true,
                        isEditingEnabled: officePrefs.isOfficeEditingEnabled,
                        isSaveDisabled: wasTruncated,
                        showFormattingControls: false,
                        firstRowIsHeader: $firstRowIsHeader,
                        csvDelimiterOption: $delimiterOption,
                        csvAlwaysQuote: $alwaysQuote,
                        detectedDelimiterLabel: detectedDelimiterLabel,
                        encodingLabel: encodingName,
                        hasUnsavedChanges: hasUnsavedChanges,
                        statusToast: statusToast,
                        onMarkDirty: { hasUnsavedChanges = true },
                        onReloadCSVDelimiter: { newOpt in
                            Task { await loadCSV(delimiter: newOpt) }
                        },
                        onSave: { saveCSV(to: fileURL) },
                        onSaveCopy: { saveCSVCopy() }
                    )
                }
            }
        }
        .task(id: fileURL) {
            await loadCSV(delimiter: .auto)
        }
    }

    private func loadCSV(delimiter: CSVDelimiterOption) async {
        isLoading = true
        loadError = nil
        let targetURL = fileURL
        let result = await Task.detached(priority: .userInitiated) {
            Result { try CSVDocumentEngine.load(from: targetURL, forcedDelimiter: delimiter) }
        }.value

        switch result {
        case .success(let doc):
            table = doc.table
            activeDelimiter = doc.detectedDelimiter
            encodingName = doc.encodingName
            wasTruncated = doc.wasTruncated
            hasUnsavedChanges = false
        case .failure(let err):
            InternalErrorLogger.shared.logNonFatalError(
                category: "OFFICE_CSV_LOAD",
                error: err,
                context: ["ext": fileURL.pathExtension.lowercased()]
            )
            loadError = err.localizedDescription
        }
        isLoading = false
    }

    private func saveCSV(to url: URL) {
        if wasTruncated && url == fileURL {
            saveCSVCopy()
            return
        }
        do {
            let delimiterToWrite = delimiterOption.character ?? activeDelimiter
            try CSVDocumentEngine.save(
                rows: table.trimmedRowsForCSV(),
                delimiter: delimiterToWrite,
                alwaysQuote: alwaysQuote,
                to: url
            )
            if url == fileURL {
                hasUnsavedChanges = false
            }
            showToast(loc.text(es: "Guardado correctamente", en: "Saved successfully"))
        } catch {
            showToast(error.localizedDescription)
        }
    }

    private func saveCSVCopy() {
        guard let dest = OfficeSavePanelHelper.chooseCopyDestination(
            originalURL: fileURL,
            preferredExtension: fileURL.pathExtension.isEmpty ? "csv" : fileURL.pathExtension,
            title: loc.text(es: "Guardar copia de CSV", en: "Save CSV Copy")
        ) else { return }
        saveCSV(to: dest)
    }

    private func showToast(_ message: String) {
        statusToast = message
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(2.8))
            if statusToast == message { statusToast = nil }
        }
    }
}

// MARK: - Visor / Editor Multi-Hoja de Microsoft Excel (.xlsx / .xls)

public struct OfficeExcelPreviewView: View {
    public let fileURL: URL

    @Bindable private var loc = LocalizationManager.shared
    @Bindable private var officePrefs = OfficePreferences.shared
    @ViewState private var workbook: XLSXWorkbookModel? = nil
    @ViewState private var originalPreviewSource: ExcelOriginalPreviewSource? = nil
    @ViewState private var activeSheetIndex: Int = 0
    @ViewState private var showOriginalQuickLook: Bool = false
    @ViewState private var firstRowIsHeader: Bool = false
    @ViewState private var zoomPercent: Int = 100
    @ViewState private var openFindTrigger: UInt64 = 0
    @ViewState private var isLoading: Bool = true
    @ViewState private var loadError: String? = nil
    @ViewState private var hasUnsavedChanges: Bool = false
    @ViewState private var statusToast: String? = nil

    public init(fileURL: URL) {
        self.fileURL = fileURL
        _showOriginalQuickLook = ViewState(initialValue: OfficePreferences.shared.shouldOpenInOriginalView)
    }

    private var isXLSFile: Bool {
        fileURL.pathExtension.lowercased() == "xls"
    }

    private var isLegacyReadOnlyFormat: Bool {
        !OfficePreviewSupport.editableExcelExtensions.contains(fileURL.pathExtension.lowercased())
    }

    private var canEditWorkbook: Bool {
        !isLegacyReadOnlyFormat && officePrefs.isOfficeEditingEnabled
    }

    private var isShowingOriginalMode: Bool {
        !canEditWorkbook || showOriginalQuickLook
    }

    private var isOriginalHTMLView: Bool {
        if case .htmlDocument = originalPreviewSource { return true }
        return false
    }

    public var body: some View {
        VStack(spacing: 0) {
            if isShowingOriginalMode {
                originalViewUnifiedRibbon

                if isLegacyReadOnlyFormat {
                    HStack(spacing: 6) {
                        Image(systemName: "info.circle.fill").foregroundStyle(.blue)
                        Text(loc.text(
                            es: "Formato (.\(fileURL.pathExtension.lowercased())) en solo lectura. Usá «Guardar como…» para guardar una copia o «Enviar a Drive» arriba.",
                            en: "Format (.\(fileURL.pathExtension.lowercased())) shown read-only. Use \"Save As…\" to save a copy or \"Send to Drive\" above."
                        ))
                        .font(.system(size: 11.5))
                        Spacer()
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(Color.accentColor.opacity(0.08))
                }

                originalExcelPreviewContent
                    .frame(maxWidth: .infinity, maxHeight: .infinity)

                originalViewFooterBar
            } else if isLoading {
                originalViewUnifiedRibbon
                ProgressView()
                    .controlSize(.small)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if let loadError {
                originalViewUnifiedRibbon
                VStack(spacing: 10) {
                    Image(systemName: "exclamationmark.triangle")
                        .font(.system(size: 28))
                        .foregroundStyle(.orange)
                    Text(loadError)
                        .font(.system(size: 12.5))
                        .foregroundStyle(.secondary)
                    Button(loc.text(es: "Ver con Vista original (Quick Look)", en: "View Original Layout (Quick Look)")) {
                        showOriginalQuickLook = true
                    }
                    .buttonStyle(.borderedProminent)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if let wb = workbook, !wb.sheets.isEmpty {
                let safeIdx = min(max(0, activeSheetIndex), wb.sheets.count - 1)
                let currentSheet = wb.sheets[safeIdx]
                let sheetBinding = Binding<SpreadsheetTableData>(
                    get: { workbook?.sheets[safeIdx].table ?? SpreadsheetTableData() },
                    set: { newVal in
                        workbook?.sheets[safeIdx].table = newVal
                        workbook?.sheets[safeIdx].isModified = true
                    }
                )

                SpreadsheetEditorView(
                    table: sheetBinding,
                    fileURL: fileURL,
                    sheetKey: "\(fileURL.path)#\(currentSheet.id)",
                    isCSVMode: false,
                    isEditingEnabled: true,
                    isSaveDisabled: false,
                    showFormattingControls: true,
                    firstRowIsHeader: $firstRowIsHeader,
                    externalZoomPercent: $zoomPercent,
                    openFindTrigger: openFindTrigger,
                    hasUnsavedChanges: hasUnsavedChanges,
                    statusToast: statusToast,
                    onMarkDirty: {
                        hasUnsavedChanges = true
                        workbook?.sheets[safeIdx].isModified = true
                    },
                    onSave: { saveWorkbook(to: fileURL) },
                    onSaveCopy: { saveWorkbookCopy() },
                    onExportCSV: { exportCurrentSheetToCSV(safeIdx) },
                    modeRibbon: {
                        compactModeRibbonControls
                    },
                    bottomAccessory: {
                        sheetTabsBar(workbook: wb, activeIndex: safeIdx)
                    }
                )
            }
        }
        .task(id: fileURL) {
            await loadOriginalPreviewAndWorkbook()
        }
    }

    // MARK: - Selector Compacto Editor / Original (idéntico a Word y PowerPoint)

    @ViewBuilder
    private var compactModeRibbonControls: some View {
        if canEditWorkbook {
            HStack(spacing: 4) {
                PreviewRibbonPillButton(
                    loc.text(es: "Editor", en: "Editor"),
                    systemName: "square.and.pencil",
                    variant: !showOriginalQuickLook ? .active : .standard,
                    accentColor: PreviewRibbonPalette.excelAccent,
                    badgeDot: showOriginalQuickLook && hasUnsavedChanges ? PreviewRibbonPalette.dirtyIndicatorColor : nil,
                    help: loc.text(es: "Editar planilla con herramientas de Excel", en: "Edit spreadsheet with Excel tools")
                ) {
                    showOriginalQuickLook = false
                }

                PreviewRibbonPillButton(
                    loc.text(es: "Original", en: "Original"),
                    systemName: "eye",
                    variant: showOriginalQuickLook ? .active : .standard,
                    accentColor: PreviewRibbonPalette.excelAccent,
                    help: loc.text(es: "Ver diseño original con Quick Look", en: "View original layout with Quick Look")
                ) {
                    showOriginalQuickLook = true
                }
            }
        } else {
            Text(loc.text(es: "Solo lectura", en: "Read-Only"))
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 8)
                .frame(height: PreviewRibbonPalette.controlHeight)
                .background(
                    PreviewRibbonPalette.controlFill,
                    in: RoundedRectangle(cornerRadius: PreviewRibbonPalette.cornerRadius, style: .continuous)
                )
        }

        if isXLSFile && workbook != nil {
            PreviewRibbonPillButton(
                loc.text(es: "A .xlsx…", en: "To .xlsx…"),
                systemName: "arrow.triangle.2.circlepath",
                variant: .standard,
                accentColor: PreviewRibbonPalette.excelAccent,
                help: loc.text(
                    es: "Convertir y guardar una copia en formato moderno de Excel (.xlsx)",
                    en: "Convert and save a copy in modern Excel format (.xlsx)"
                )
            ) {
                saveAsModernXLSXCopy()
            }
        }
    }

    /// Aplica zoom en Vista Original: si es HTML amplía en vivo; si es Quick Look nativo editable, cambia suavemente al Editor para aplicar el zoom.
    private func applyZoomFromOriginalView(_ target: Int) {
        let clamped = max(50, min(250, target))
        zoomPercent = clamped
        if !isOriginalHTMLView && canEditWorkbook {
            showOriginalQuickLook = false
        }
    }

    private func openFindFromOriginalView() {
        guard canEditWorkbook else { return }
        openFindTrigger &+= 1
        showOriginalQuickLook = false
    }

    // MARK: - Cinta y Pie Unificados para Vista Original (mismo orden exacto que Editor y Word)

    private var originalViewUnifiedRibbon: some View {
        let canSaveNow = canEditWorkbook && hasUnsavedChanges && workbook != nil

        return PreviewRibbonContainer(accentColor: PreviewRibbonPalette.excelAccent) {
            // 1. Guardar (⌘S) + Guardar como… (⇧⌘S)
            PreviewSaveActionGroup(
                isDirty: hasUnsavedChanges,
                isSaveDisabled: !canSaveNow,
                isSaveAsDisabled: false,
                prominentOnlyWhenDirty: true,
                saveHelp: canSaveNow
                    ? loc.text(es: "Guardar cambios pendientes en este libro (⌘S)", en: "Save pending changes to this workbook (⌘S)")
                    : loc.text(es: "Cambiá al Editor para modificar y guardar este libro", en: "Switch to Editor to modify and save this workbook"),
                saveAsHelp: loc.text(es: "Guardar una copia nueva (⇧⌘S)", en: "Save As a new copy (⇧⌘S)"),
                accentColor: PreviewRibbonPalette.excelAccent,
                onSave: {
                    if canSaveNow {
                        saveWorkbook(to: fileURL)
                    }
                },
                onSaveAs: { saveCopyFromOriginalView() }
            )

            PreviewRibbonDivider()

            // 2. Deshacer / Rehacer (deshabilitados en Vista Original para mantener estabilidad visual)
            PreviewRibbonIconButton(
                "arrow.uturn.backward",
                accentColor: PreviewRibbonPalette.excelAccent,
                help: loc.text(es: "Deshacer (disponible en Editor)", en: "Undo (available in Editor)"),
                disabled: true
            ) {}
            PreviewRibbonIconButton(
                "arrow.uturn.forward",
                accentColor: PreviewRibbonPalette.excelAccent,
                help: loc.text(es: "Rehacer (disponible en Editor)", en: "Redo (available in Editor)"),
                disabled: true
            ) {}

            PreviewRibbonDivider()

            // 3. Menú unificado de Copiar
            PreviewCopyActionMenu(
                help: loc.text(es: "Opciones para copiar datos del libro Excel", en: "Copy options for Excel workbook")
            ) {
                if let wb = workbook, !wb.sheets.isEmpty {
                    let safeIdx = min(max(0, activeSheetIndex), wb.sheets.count - 1)
                    let table = wb.sheets[safeIdx].table

                    Button {
                        copyTextToPasteboard(
                            CSVDocumentEngine.formatForClipboard(matrix: table.rows),
                            toast: loc.text(es: "Hoja copiada como TSV", en: "Sheet copied as TSV")
                        )
                    } label: {
                        Label(loc.text(es: "Copiar hoja como TSV", en: "Copy Sheet as TSV"), systemImage: "doc.on.doc")
                    }

                    Button {
                        copyTextToPasteboard(
                            CSVDocumentEngine.formatAsMarkdownTable(rows: table.rows, firstRowIsHeader: firstRowIsHeader),
                            toast: loc.text(es: "Copiado como Markdown", en: "Copied as Markdown")
                        )
                    } label: {
                        Label(loc.text(es: "Copiar como tabla Markdown", en: "Copy as Markdown Table"), systemImage: "doc.plaintext")
                    }

                    Button {
                        copyTextToPasteboard(
                            CSVDocumentEngine.formatAsJSON(rows: table.rows, firstRowIsHeader: firstRowIsHeader),
                            toast: loc.text(es: "Copiado como JSON", en: "Copied as JSON")
                        )
                    } label: {
                        Label(loc.text(es: "Copiar como JSON", en: "Copy as JSON"), systemImage: "curlybraces")
                    }

                    Divider()
                }

                Button {
                    copyTextToPasteboard(
                        fileURL.path(percentEncoded: false),
                        toast: loc.text(es: "Ruta copiada", en: "File path copied")
                    )
                } label: {
                    Label(loc.text(es: "Copiar ruta del archivo", en: "Copy File Path"), systemImage: "link")
                }
            }

            PreviewRibbonDivider()

            // 4. Zoom unificado (50%–250%; en Quick Look nativo cambia suavemente al Editor)
            PreviewZoomControls(
                zoomPercent: zoomPercent,
                presets: PreviewZoomControls.defaultPresets,
                minZoom: 50,
                maxZoom: 250,
                onZoomOut: { applyZoomFromOriginalView(zoomPercent - 25) },
                onZoomIn: { applyZoomFromOriginalView(zoomPercent + 25) },
                onSelectZoom: { applyZoomFromOriginalView($0) },
                onFit: { applyZoomFromOriginalView(100) }
            )
            .disabled(!isOriginalHTMLView && !canEditWorkbook)
            .opacity((!isOriginalHTMLView && !canEditWorkbook) ? 0.45 : 1.0)

            PreviewRibbonDivider()

            // 5. Buscar (⌘F) -> cambia suavemente al Editor y abre Buscar y Reemplazar
            PreviewRibbonToggleButton(
                "magnifyingglass",
                isOn: false,
                accentColor: PreviewRibbonPalette.excelAccent,
                help: loc.text(es: "Buscar y reemplazar en el Editor (⌘F)", en: "Find & Replace in Editor (⌘F)"),
                disabled: !canEditWorkbook
            ) {
                openFindFromOriginalView()
            }

            PreviewRibbonDivider()

            // 6. Selector compacto Editor / Original (idéntico a Word)
            compactModeRibbonControls

            PreviewRibbonDivider()

            // 7. Menú categorizado «Herramientas»
            PreviewMoreToolsMenu(
                help: loc.text(es: "Exportar, convertir o abrir en Editor", en: "Export, convert, or open in Editor")
            ) {
                if canEditWorkbook {
                    Button {
                        showOriginalQuickLook = false
                    } label: {
                        Label(loc.text(es: "Abrir en Editor interactivo", en: "Open in Interactive Editor"), systemImage: "square.and.pencil")
                    }
                    Divider()
                }

                if isXLSFile && workbook != nil {
                    Button {
                        saveAsModernXLSXCopy()
                    } label: {
                        Label(loc.text(es: "Convertir y guardar como .xlsx…", en: "Convert & Save as .xlsx…"), systemImage: "arrow.triangle.2.circlepath")
                    }
                }

                if let wb = workbook, !wb.sheets.isEmpty {
                    let safeIdx = min(max(0, activeSheetIndex), wb.sheets.count - 1)
                    Button {
                        exportCurrentSheetToCSV(safeIdx)
                    } label: {
                        Label(loc.text(es: "Exportar hoja actual a CSV…", en: "Export Active Sheet to CSV…"), systemImage: "tablecells")
                    }
                }

                Button {
                    saveCopyFromOriginalView()
                } label: {
                    Label(loc.text(es: "Guardar copia… (⇧⌘S)", en: "Save Copy… (⇧⌘S)"), systemImage: "square.and.arrow.down")
                }
            }
        }
        .background {
            Group {
                if canSaveNow {
                    Button("") { saveWorkbook(to: fileURL) }.keyboardShortcut("s", modifiers: [.command])
                }
                Button("") { saveCopyFromOriginalView() }.keyboardShortcut("s", modifiers: [.command, .shift])
                if canEditWorkbook {
                    Button("") { openFindFromOriginalView() }.keyboardShortcut("f", modifiers: [.command])
                }
                if isOriginalHTMLView || canEditWorkbook {
                    Button("") { applyZoomFromOriginalView(zoomPercent + 25) }.keyboardShortcut("=", modifiers: [.command])
                    Button("") { applyZoomFromOriginalView(zoomPercent + 25) }.keyboardShortcut("+", modifiers: [.command])
                    Button("") { applyZoomFromOriginalView(zoomPercent - 25) }.keyboardShortcut("-", modifiers: [.command])
                    Button("") { applyZoomFromOriginalView(100) }.keyboardShortcut("0", modifiers: [.command])
                }
            }
            .opacity(0)
            .frame(width: 0, height: 0)
            .allowsHitTesting(false)
        }
    }

    private var originalViewFooterBar: some View {
        let stats: String = {
            if let wb = workbook, !wb.sheets.isEmpty {
                let safeIdx = min(max(0, activeSheetIndex), wb.sheets.count - 1)
                let table = wb.sheets[safeIdx].table
                return loc.text(
                    es: "\(wb.sheets.count) hojas · \(table.rows.count) filas × \(table.columnCount) cols · Vista original",
                    en: "\(wb.sheets.count) sheets · \(table.rows.count) rows × \(table.columnCount) cols · Original View"
                )
            }
            return loc.text(
                es: "Microsoft Excel (.\(fileURL.pathExtension.lowercased())) · Vista original",
                en: "Microsoft Excel (.\(fileURL.pathExtension.lowercased())) · Original View"
            )
        }()

        return PreviewStatusFooterBar(
            statsText: stats,
            statusMessage: statusToast,
            badgeText: isXLSFile ? "XLS" : "Excel",
            badgeColor: PreviewRibbonPalette.excelAccent,
            zoomPercent: (isOriginalHTMLView || canEditWorkbook) ? zoomPercent : nil,
            onZoomOut: { applyZoomFromOriginalView(zoomPercent - 25) },
            onZoomIn: { applyZoomFromOriginalView(zoomPercent + 25) },
            onSelectZoom: { applyZoomFromOriginalView($0) },
            onZoomFit: { applyZoomFromOriginalView(100) }
        )
    }

    @ViewBuilder
    private var originalExcelPreviewContent: some View {
        switch originalPreviewSource {
        case .htmlDocument(let html):
            LocalHTMLSpreadsheetPreviewRepresentable(
                html: html,
                magnification: CGFloat(zoomPercent) / 100.0
            )
            .id(fileURL)
        case .nativeQuickLook(let qlURL):
            NativeQLPreviewRepresentable(fileURL: qlURL)
                .id(qlURL)
        case nil:
            ProgressView()
                .controlSize(.small)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func sheetTabsBar(workbook: XLSXWorkbookModel, activeIndex: Int) -> some View {
        VStack(spacing: 0) {
            Divider()
            HStack(spacing: 8) {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 4) {
                        ForEach(Array(workbook.sheets.enumerated()), id: \.element.id) { idx, sheet in
                            let isSelected = (idx == activeIndex)
                            Button {
                                activeSheetIndex = idx
                            } label: {
                                HStack(spacing: 5) {
                                    Image(systemName: "tablecells")
                                        .font(.system(size: 10, weight: isSelected ? .semibold : .regular))
                                        .foregroundStyle(isSelected ? PreviewRibbonPalette.excelAccent : .secondary)
                                    Text(sheet.name)
                                        .font(.system(size: 11.5, weight: isSelected ? .semibold : .regular))
                                        .foregroundStyle(isSelected ? .primary : .secondary)
                                    if sheet.isModified {
                                        Circle()
                                            .fill(PreviewRibbonPalette.dirtyIndicatorColor)
                                            .frame(width: 5, height: 5)
                                    }
                                }
                                .padding(.horizontal, 10)
                                .padding(.vertical, 5)
                                .background(
                                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                                        .fill(isSelected ? Color(nsColor: .textBackgroundColor) : Color.clear)
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                                        .strokeBorder(
                                            isSelected ? PreviewRibbonPalette.excelAccent.opacity(0.65) : Color.primary.opacity(0.08),
                                            lineWidth: isSelected ? 1.0 : 0.75
                                        )
                                )
                                .overlay(alignment: .bottom) {
                                    if isSelected {
                                        Capsule()
                                            .fill(PreviewRibbonPalette.excelAccent)
                                            .frame(height: 2)
                                            .padding(.horizontal, 6)
                                    }
                                }
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.vertical, 4)
                }

                Spacer(minLength: 4)

                Text(loc.text(
                    es: "Hoja \(activeIndex + 1) de \(workbook.sheets.count)",
                    en: "Sheet \(activeIndex + 1) of \(workbook.sheets.count)"
                ))
                .font(.system(size: 10.5, weight: .medium).monospacedDigit())
                .foregroundStyle(.secondary)
            }
            .padding(.horizontal, PreviewRibbonPalette.rowHorizontalPadding)
            .background(Color(nsColor: .controlBackgroundColor).opacity(0.85))
        }
    }

    // MARK: - Carga y Guardado

    private func loadOriginalPreviewAndWorkbook() async {
        isLoading = true
        loadError = nil
        originalPreviewSource = nil
        let targetURL = fileURL
        let useXLSEngine = isXLSFile
        let skipEditableLoad = isLegacyReadOnlyFormat

        // 1. Resolver inmediatamente el origen de Vista Original (Quick Look nativo vs HTML local fiel)
        let resolvedOriginal = await Task.detached(priority: .userInitiated) {
            XLSDocumentEngine.resolveOriginalPreviewSource(for: targetURL)
        }.value
        originalPreviewSource = resolvedOriginal

        if skipEditableLoad {
            isLoading = false
            return
        }

        // 2. Precargar el libro editable en segundo plano para cambiar a "Editor" al instante
        let result = await Task.detached(priority: .userInitiated) {
            Result {
                if useXLSEngine {
                    return try XLSDocumentEngine.load(from: targetURL)
                }
                do {
                    return try XLSXDocumentEngine.load(from: targetURL)
                } catch {
                    // Fallback por si un archivo con extensión .xlsx contiene en realidad HTML o BIFF
                    return try XLSDocumentEngine.load(from: targetURL)
                }
            }
        }.value

        switch result {
        case .success(let wb):
            workbook = wb
            activeSheetIndex = 0
            hasUnsavedChanges = false
        case .failure(let err):
            InternalErrorLogger.shared.logNonFatalError(
                category: "OFFICE_EXCEL_LOAD",
                error: err,
                context: ["ext": fileURL.pathExtension.lowercased()]
            )
            loadError = err.localizedDescription
        }
        isLoading = false
    }

    private func saveWorkbook(to destinationURL: URL) {
        guard var wb = workbook else { return }
        do {
            let destExt = destinationURL.pathExtension.lowercased()
            if destExt == "xls" {
                try XLSDocumentEngine.save(workbook: wb, to: destinationURL)
            } else if isXLSFile {
                try XLSXDocumentEngine.createNew(workbook: wb, to: destinationURL)
            } else {
                try XLSXDocumentEngine.save(workbook: wb, to: destinationURL)
            }
            if destinationURL == fileURL {
                for i in wb.sheets.indices { wb.sheets[i].isModified = false }
                workbook = wb
                hasUnsavedChanges = false
            }
            showToast(loc.text(es: "Libro Excel guardado", en: "Excel workbook saved"))
        } catch {
            showToast(error.localizedDescription)
        }
    }

    private func saveCopyFromOriginalView() {
        if workbook != nil && !isLegacyReadOnlyFormat {
            saveWorkbookCopy()
            return
        }
        let ext = fileURL.pathExtension.isEmpty ? "xlsx" : fileURL.pathExtension
        guard let dest = OfficeSavePanelHelper.chooseCopyDestination(
            originalURL: fileURL,
            preferredExtension: ext,
            title: loc.text(es: "Guardar copia del archivo", en: "Save File Copy")
        ) else { return }
        do {
            let fm = FileManager.default
            if fm.fileExists(atPath: dest.path(percentEncoded: false)) {
                try fm.removeItem(at: dest)
            }
            try fm.copyItem(at: fileURL, to: dest)
            showToast(loc.text(es: "Copia guardada", en: "Copy saved"))
        } catch {
            showToast(error.localizedDescription)
        }
    }

    private func saveWorkbookCopy() {
        let primaryExt = isXLSFile ? "xls" : "xlsx"
        let extraExts = isXLSFile ? ["xlsx"] : ["xls"]
        guard let dest = OfficeSavePanelHelper.chooseCopyDestination(
            originalURL: fileURL,
            preferredExtension: primaryExt,
            additionalExtensions: extraExts,
            title: isXLSFile
                ? loc.text(es: "Guardar copia de Excel (.xls / .xlsx)", en: "Save Excel Copy (.xls / .xlsx)")
                : loc.text(es: "Guardar copia de Excel (.xlsx)", en: "Save Excel Copy (.xlsx)")
        ) else { return }
        saveWorkbook(to: dest)
    }

    private func saveAsModernXLSXCopy() {
        guard let dest = OfficeSavePanelHelper.chooseCopyDestination(
            originalURL: fileURL.deletingPathExtension().appendingPathExtension("xlsx"),
            preferredExtension: "xlsx",
            title: loc.text(es: "Convertir y guardar como Excel moderno (.xlsx)", en: "Convert & Save as Modern Excel (.xlsx)")
        ) else { return }
        saveWorkbook(to: dest)
    }

    private func exportCurrentSheetToCSV(_ sheetIdx: Int) {
        guard let wb = workbook, sheetIdx < wb.sheets.count else { return }
        let sheet = wb.sheets[sheetIdx]
        guard let dest = OfficeSavePanelHelper.chooseCopyDestination(
            originalURL: fileURL.deletingPathExtension().appendingPathExtension("csv"),
            preferredExtension: "csv",
            title: loc.text(es: "Exportar hoja «\(sheet.name)» a CSV", en: "Export sheet \"\(sheet.name)\" to CSV")
        ) else { return }
        do {
            try CSVDocumentEngine.save(rows: sheet.table.trimmedRowsForCSV(), delimiter: ",", to: dest)
            showToast(loc.text(es: "Hoja exportada a CSV", en: "Sheet exported to CSV"))
        } catch {
            showToast(error.localizedDescription)
        }
    }

    private func copyTextToPasteboard(_ text: String, toast: String) {
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(text, forType: .string)
        showToast(toast)
    }

    private func showToast(_ message: String) {
        statusToast = message
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(2.8))
            if statusToast == message { statusToast = nil }
        }
    }
}

// MARK: - Visor HTML Local Sin Conexión para `.xls`/`.xlsx` en formato HTML o XML SpreadsheetML

private struct LocalHTMLSpreadsheetPreviewRepresentable: NSViewRepresentable {
    let html: String
    var magnification: CGFloat = 1.0

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    func makeNSView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .nonPersistent()
        config.defaultWebpagePreferences.allowsContentJavaScript = false

        let webView = WKWebView(frame: NSRect(x: 0, y: 0, width: 880, height: 560), configuration: config)
        webView.allowsMagnification = true
        webView.magnification = magnification
        webView.navigationDelegate = context.coordinator
        context.coordinator.lastLoadedHTML = html
        webView.loadHTMLString(html, baseURL: nil)
        return webView
    }

    func updateNSView(_ webView: WKWebView, context: Context) {
        if context.coordinator.lastLoadedHTML != html {
            context.coordinator.lastLoadedHTML = html
            webView.loadHTMLString(html, baseURL: nil)
        }
        if abs(webView.magnification - magnification) > 0.01 {
            webView.magnification = magnification
        }
    }

    @MainActor
    final class Coordinator: NSObject, WKNavigationDelegate {
        var lastLoadedHTML: String = ""

        func webView(
            _ webView: WKWebView,
            decidePolicyFor navigationAction: WKNavigationAction,
            decisionHandler: @escaping @MainActor (WKNavigationActionPolicy) -> Void
        ) {
            // Permitir únicamente carga inicial del HTML local en memoria (sin salidas a red)
            if navigationAction.navigationType == .other,
               navigationAction.request.url?.absoluteString == "about:blank" {
                decisionHandler(.allow)
                return
            }
            decisionHandler(.cancel)
        }
    }
}
