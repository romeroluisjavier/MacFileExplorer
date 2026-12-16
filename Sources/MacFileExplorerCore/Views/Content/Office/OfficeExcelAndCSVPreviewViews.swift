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
                            .foregroundStyle(Color(red: 0.25, green: 0.16, blue: 0.04))
                            Spacer()
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 5)
                        .background(Color.orange.opacity(0.14))
                        .environment(\.colorScheme, .light)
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
    @ViewState private var isRenameSheetPresented: Bool = false
    @ViewState private var renameSheetIndex: Int = 0
    @ViewState private var renameSheetDraft: String = ""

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
                        Image(systemName: "info.circle.fill").foregroundStyle(PreviewRibbonPalette.officePrimaryBlue)
                        Text(loc.text(
                            es: "Formato (.\(fileURL.pathExtension.lowercased())) en solo lectura. Usá «Guardar como…» para guardar una copia o «Enviar a Drive» arriba.",
                            en: "Format (.\(fileURL.pathExtension.lowercased())) shown read-only. Use \"Save As…\" to save a copy or \"Send to Drive\" above."
                        ))
                        .font(.system(size: 11.5))
                        .foregroundStyle(PreviewRibbonPalette.officeInk)
                        Spacer()
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(PreviewRibbonPalette.officeActiveFill.opacity(0.65))
                    .environment(\.colorScheme, .light)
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
        let style = officePrefs.ribbonVisualStyle
        let barBg = style == .googleDrive
            ? Color(red: 0.973, green: 0.980, blue: 0.992) // #F8FAFD
            : PreviewRibbonPalette.officePearlSurface      // #F3F2F1
        let excelGreen = Color(red: 0x10 / 255.0, green: 0x7C / 255.0, blue: 0x41 / 255.0) // #107C41
        let tabInk = PreviewRibbonPalette.inkColor(for: style)
        let tabSecondaryInk = PreviewRibbonPalette.secondaryInkColor(for: style)
        let borderCol = PreviewRibbonPalette.dividerColor(for: style)

        return VStack(spacing: 0) {
            Rectangle()
                .fill(borderCol)
                .frame(height: 0.75)

            HStack(spacing: 6) {
                if canEditWorkbook {
                    Button {
                        addNewSheet()
                    } label: {
                        Image(systemName: "plus")
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundStyle(tabInk)
                            .frame(width: 24, height: 24)
                            .background(Color.white, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous).strokeBorder(borderCol, lineWidth: 0.75))
                    }
                    .buttonStyle(.plain)
                    .help(loc.text(es: "Agregar nueva hoja", en: "Add new sheet"))
                }

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 4) {
                        let hasVisibleSheets = workbook.sheets.contains { !$0.isHidden }
                        ForEach(Array(workbook.sheets.enumerated()), id: \.element.id) { idx, sheet in
                            if !hasVisibleSheets || !sheet.isHidden {
                            let isSelected = (idx == activeIndex)
                            let customTabAccent: Color = {
                                if let hex = sheet.table.tabColorHex, let ns = OfficeColorCodec.nsColor(fromHex: hex) {
                                    return Color(nsColor: ns)
                                }
                                return excelGreen
                            }()

                            HStack(spacing: 4) {
                                Button {
                                    activeSheetIndex = idx
                                } label: {
                                    HStack(spacing: 5) {
                                        if sheet.table.isProtected {
                                            Image(systemName: "lock.fill")
                                                .font(.system(size: 9, weight: .semibold))
                                                .foregroundStyle(.orange)
                                        } else {
                                            Image(systemName: "tablecells")
                                                .font(.system(size: 10, weight: isSelected ? .semibold : .regular))
                                                .foregroundStyle(isSelected ? customTabAccent : tabSecondaryInk)
                                        }
                                        Text(sheet.name)
                                            .font(.system(size: 11.5, weight: isSelected ? .semibold : .medium))
                                            .foregroundStyle(isSelected ? tabInk : tabSecondaryInk)
                                            .lineLimit(1)
                                        if sheet.isModified {
                                            Circle()
                                                .fill(PreviewRibbonPalette.dirtyIndicatorColor)
                                                .frame(width: 5, height: 5)
                                        }
                                    }
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)

                                if canEditWorkbook && isSelected {
                                    Menu {
                                        sheetContextMenuItems(for: idx, totalCount: workbook.sheets.count, currentName: sheet.name)
                                    } label: {
                                        Image(systemName: "chevron.down")
                                            .font(.system(size: 8.5, weight: .semibold))
                                            .foregroundStyle(tabSecondaryInk)
                                            .frame(width: 14, height: 16)
                                    }
                                    .menuStyle(.borderlessButton)
                                    .menuIndicator(.hidden)
                                    .fixedSize()
                                }
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(
                                RoundedRectangle(cornerRadius: 6, style: .continuous)
                                    .fill(isSelected ? Color.white : Color.white.opacity(0.45))
                                    .shadow(color: isSelected ? Color.black.opacity(0.06) : .clear, radius: 1.5, x: 0, y: 0.5)
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 6, style: .continuous)
                                    .strokeBorder(
                                        isSelected ? customTabAccent.opacity(0.55) : borderCol.opacity(0.85),
                                        lineWidth: isSelected ? 1.0 : 0.75
                                    )
                            )
                            .overlay(alignment: .bottom) {
                                if isSelected || sheet.table.tabColorHex != nil {
                                    Capsule()
                                        .fill(customTabAccent)
                                        .frame(height: isSelected ? 2.5 : 2.0)
                                        .padding(.horizontal, 6)
                                }
                            }
                            .contextMenu {
                                if canEditWorkbook {
                                    sheetContextMenuItems(for: idx, totalCount: workbook.sheets.count, currentName: sheet.name)
                                }
                            }
                            }
                        }
                    }
                    .padding(.vertical, 4)
                }

                Spacer(minLength: 4)

                let visibleSheets = workbook.sheets.filter { !$0.isHidden }
                let displaySheetCount = visibleSheets.isEmpty ? workbook.sheets.count : visibleSheets.count
                let displayActiveNumber: Int = {
                    if visibleSheets.isEmpty { return activeIndex + 1 }
                    let currentID = workbook.sheets[activeIndex].id
                    if let pos = visibleSheets.firstIndex(where: { $0.id == currentID }) {
                        return pos + 1
                    }
                    return 1
                }()
                Text(loc.text(
                    es: "Hoja \(displayActiveNumber) de \(displaySheetCount)",
                    en: "Sheet \(displayActiveNumber) of \(displaySheetCount)"
                ))
                .font(.system(size: 10.5, weight: .medium).monospacedDigit())
                .foregroundStyle(tabSecondaryInk)
            }
            .padding(.horizontal, PreviewRibbonPalette.rowHorizontalPadding)
            .background(barBg)
        }
        .environment(\.colorScheme, .light)
        .popover(isPresented: $isRenameSheetPresented, arrowEdge: .top) {
            renameSheetPopoverContent
        }
    }

    @ViewBuilder
    private func sheetContextMenuItems(for idx: Int, totalCount: Int, currentName: String) -> some View {
        Button {
            renameSheetIndex = idx
            renameSheetDraft = currentName
            isRenameSheetPresented = true
        } label: {
            Label(loc.text(es: "Renombrar hoja…", en: "Rename Sheet…"), systemImage: "pencil")
        }

        Button {
            duplicateSheet(at: idx)
        } label: {
            Label(loc.text(es: "Duplicar hoja", en: "Duplicate Sheet"), systemImage: "doc.on.doc")
        }

        Divider()

        Button {
            moveSheet(at: idx, delta: -1)
        } label: {
            Label(loc.text(es: "Mover a la izquierda", en: "Move Left"), systemImage: "arrow.left")
        }
        .disabled(idx <= 0)

        Button {
            moveSheet(at: idx, delta: 1)
        } label: {
            Label(loc.text(es: "Mover a la derecha", en: "Move Right"), systemImage: "arrow.right")
        }
        .disabled(idx >= totalCount - 1)

        Menu {
            Button(loc.text(es: "Verde Excel", en: "Excel Green")) { setSheetTabColor(at: idx, hex: "107C41") }
            Button(loc.text(es: "Azul Office", en: "Office Blue")) { setSheetTabColor(at: idx, hex: "185ABD") }
            Button(loc.text(es: "Rojo", en: "Red")) { setSheetTabColor(at: idx, hex: "D13438") }
            Button(loc.text(es: "Naranja", en: "Orange")) { setSheetTabColor(at: idx, hex: "EA580C") }
            Button(loc.text(es: "Ámbar", en: "Amber")) { setSheetTabColor(at: idx, hex: "D97706") }
            Button(loc.text(es: "Violeta", en: "Purple")) { setSheetTabColor(at: idx, hex: "7C3AED") }
            Divider()
            Button(loc.text(es: "Sin color", en: "No Color")) { setSheetTabColor(at: idx, hex: nil) }
        } label: {
            Label(loc.text(es: "Color de pestaña", en: "Tab Color"), systemImage: "paintpalette")
        }

        Divider()

        Button(role: .destructive) {
            deleteSheet(at: idx)
        } label: {
            Label(loc.text(es: "Eliminar hoja", en: "Delete Sheet"), systemImage: "trash")
        }
        .disabled(totalCount <= 1)
    }

    private var renameSheetPopoverContent: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(loc.text(es: "Renombrar hoja", en: "Rename Sheet"))
                .font(.system(size: 12, weight: .semibold))
            TextField(loc.text(es: "Nombre de la hoja…", en: "Sheet name…"), text: $renameSheetDraft)
                .textFieldStyle(.roundedBorder)
                .frame(width: 220)
                .onSubmit { commitRenameSheet() }
            HStack {
                Spacer()
                Button(loc.text(es: "Cancelar", en: "Cancel")) {
                    isRenameSheetPresented = false
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                Button(loc.text(es: "Guardar", en: "Save")) {
                    commitRenameSheet()
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
            }
        }
        .padding(12)
        .environment(\.colorScheme, .light)
    }

    // MARK: - Gestión de Pestañas de Hoja (Feature #10: Agregar, Renombrar, Duplicar, Mover, Color, Eliminar)

    private func uniqueSheetName(base: String, existing: [XLSXSheetModel]) -> String {
        let used = Set(existing.map { $0.name.lowercased() })
        if !used.contains(base.lowercased()) { return base }
        var n = 2
        while used.contains("\(base) \(n)".lowercased()) { n += 1 }
        return "\(base) \(n)"
    }

    private func addNewSheet() {
        guard var wb = workbook else { return }
        let basePrefix = loc.text(es: "Hoja", en: "Sheet")
        var n = wb.sheets.count + 1
        let usedNames = Set(wb.sheets.map { $0.name.lowercased() })
        while usedNames.contains("\(basePrefix)\(n)".lowercased()) { n += 1 }
        let name = "\(basePrefix)\(n)"
        let newSheet = XLSXSheetModel(
            id: "new_sheet_\(UUID().uuidString)",
            name: name,
            archivePath: "",
            table: SpreadsheetTableData(sheetName: name, rows: [[""]]),
            isModified: true
        )
        wb.sheets.append(newSheet)
        wb.hasStructuralSheetChanges = true
        workbook = wb
        activeSheetIndex = wb.sheets.count - 1
        hasUnsavedChanges = true
        showToast(loc.text(es: "Hoja «\(name)» agregada", en: "Added sheet \"\(name)\""))
    }

    private func commitRenameSheet() {
        isRenameSheetPresented = false
        guard var wb = workbook, renameSheetIndex >= 0, renameSheetIndex < wb.sheets.count else { return }
        let invalidChars = CharacterSet(charactersIn: ":\\/?*[]")
        let cleaned = renameSheetDraft
            .components(separatedBy: invalidChars)
            .joined(separator: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleaned.isEmpty else { return }
        let finalName = String(cleaned.prefix(31))
        wb.sheets[renameSheetIndex].name = finalName
        wb.sheets[renameSheetIndex].table.sheetName = finalName
        wb.sheets[renameSheetIndex].isModified = true
        wb.hasStructuralSheetChanges = true
        workbook = wb
        hasUnsavedChanges = true
        showToast(loc.text(es: "Hoja renombrada a «\(finalName)»", en: "Sheet renamed to \"\(finalName)\""))
    }

    private func duplicateSheet(at idx: Int) {
        guard var wb = workbook, idx >= 0, idx < wb.sheets.count else { return }
        let src = wb.sheets[idx]
        let copyName = uniqueSheetName(base: "\(src.name) (\(loc.text(es: "copia", en: "copy")))", existing: wb.sheets)
        var tableCopy = src.table
        tableCopy.sheetName = copyName
        let dup = XLSXSheetModel(
            id: "dup_sheet_\(UUID().uuidString)",
            name: copyName,
            archivePath: "",
            table: tableCopy,
            isModified: true
        )
        wb.sheets.insert(dup, at: idx + 1)
        wb.hasStructuralSheetChanges = true
        workbook = wb
        activeSheetIndex = idx + 1
        hasUnsavedChanges = true
        showToast(loc.text(es: "Hoja duplicada", en: "Sheet duplicated"))
    }

    private func moveSheet(at idx: Int, delta: Int) {
        guard var wb = workbook else { return }
        let dest = idx + delta
        guard idx >= 0, idx < wb.sheets.count, dest >= 0, dest < wb.sheets.count else { return }
        let item = wb.sheets.remove(at: idx)
        wb.sheets.insert(item, at: dest)
        wb.hasStructuralSheetChanges = true
        workbook = wb
        activeSheetIndex = dest
        hasUnsavedChanges = true
    }

    private func setSheetTabColor(at idx: Int, hex: String?) {
        guard var wb = workbook, idx >= 0, idx < wb.sheets.count else { return }
        wb.sheets[idx].table.tabColorHex = hex
        wb.sheets[idx].isModified = true
        workbook = wb
        hasUnsavedChanges = true
    }

    private func deleteSheet(at idx: Int) {
        guard var wb = workbook, wb.sheets.count > 1, idx >= 0, idx < wb.sheets.count else { return }
        let removedName = wb.sheets[idx].name
        wb.sheets.remove(at: idx)
        wb.hasStructuralSheetChanges = true
        workbook = wb
        activeSheetIndex = min(activeSheetIndex, wb.sheets.count - 1)
        hasUnsavedChanges = true
        showToast(loc.text(es: "Hoja «\(removedName)» eliminada", en: "Deleted sheet \"\(removedName)\""))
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
            activeSheetIndex = wb.sheets.firstIndex(where: { !$0.isHidden }) ?? 0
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
                wb.hasStructuralSheetChanges = false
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
