import AppKit
import SwiftUI

private enum SpreadsheetEditorFormatters {
    @MainActor static let statNumberFormatter: NumberFormatter = {
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        formatter.maximumFractionDigits = 2
        return formatter
    }()
}

private enum SpreadsheetQuickChartKind: String, CaseIterable, Identifiable {
    case bar
    case line
    case pie

    var id: String { rawValue }

    var symbolName: String {
        switch self {
        case .bar: return "chart.bar.fill"
        case .line: return "chart.xyaxis.line"
        case .pie: return "chart.pie.fill"
        }
    }

    @MainActor
    func localizedTitle(using loc: LocalizationManager) -> String {
        switch self {
        case .bar: return loc.text(es: "Barras", en: "Bar")
        case .line: return loc.text(es: "Línea", en: "Line")
        case .pie: return loc.text(es: "Circular", en: "Pie")
        }
    }
}

private struct SpreadsheetChartDatum: Identifiable {
    let id: Int
    let label: String
    let value: Double
}

/// Grilla interactiva y cinta unificada estilo Microsoft Excel / Calc compartida por `.csv`/`.tsv` y `.xlsx`/`.xls`.
public struct SpreadsheetEditorView<ModeRibbon: View, BottomAccessory: View>: View {
    @Binding public var table: SpreadsheetTableData
    public let fileURL: URL?
    public let sheetKey: String
    public let isCSVMode: Bool
    public let isEditingEnabled: Bool
    public let isSaveDisabled: Bool
    public let showFormattingControls: Bool
    @Binding public var firstRowIsHeader: Bool
    @Binding public var csvDelimiterOption: CSVDelimiterOption
    @Binding public var csvAlwaysQuote: Bool
    public let externalZoomPercent: Binding<Int>?
    public let openFindTrigger: UInt64
    public let detectedDelimiterLabel: String?
    public let encodingLabel: String?
    public let hasUnsavedChanges: Bool
    public let statusToast: String?
    public let onMarkDirty: () -> Void
    public let onReloadCSVDelimiter: ((CSVDelimiterOption) -> Void)?
    public let onSave: () -> Void
    public let onSaveCopy: () -> Void
    public let onExportCSV: (() -> Void)?
    private let modeRibbon: ModeRibbon
    private let bottomAccessory: BottomAccessory

    @Bindable private var loc = LocalizationManager.shared
    @Bindable private var officePrefs = OfficePreferences.shared

    // Selección y vista
    @ViewState private var selectedCell: SpreadsheetCellCoord? = SpreadsheetCellCoord(row: 0, col: 0)
    @ViewState private var selectionAnchor: SpreadsheetCellCoord? = SpreadsheetCellCoord(row: 0, col: 0)
    @ViewState private var selectedRange: Set<SpreadsheetCellCoord> = [SpreadsheetCellCoord(row: 0, col: 0)]
    @ViewState private var selectedDisplayRect: SpreadsheetDisplayRect? = nil
    @ViewState private var searchQuery: String = ""
    @ViewState private var sortColumn: Int? = nil
    @ViewState private var sortDirection: SpreadsheetSortDirection = .ascending
    @ViewState private var wrapText: Bool = false
    @ViewState private var columnWidths: [Int: CGFloat] = [:]

    // Tipografía, zoom y visualización de grilla
    @ViewState private var gridFontFamily: PreviewFontFamily = .system
    @ViewState private var gridFontFamilyName: String = ""
    @ViewState private var gridFontSize: Double = 12
    @ViewState private var internalZoomPercent: Int = 100
    @ViewState private var showGridlines: Bool = true
    @ViewState private var showZebraStriping: Bool = true
    @ViewState private var isFormatBarExpanded: Bool = true
    @ViewState private var showFormulasMode: Bool = false

    // Copiar formato (Format Painter), Duplicados y Formato Condicional
    @ViewState private var formatPainterStyle: SpreadsheetCellStyle? = nil
    @ViewState private var highlightedDuplicateCoords: Set<SpreadsheetCellCoord> = []
    @ViewState private var cachedConditionalOverlays: [SpreadsheetCellCoord: SpreadsheetConditionalOverlay] = [:]

    // Auto-Filtro por columna (valores únicos)
    @ViewState private var columnFilters: [Int: Set<String>] = [:]
    @ViewState private var isAutoFilterPopoverPresented: Bool = false
    @ViewState private var autoFilterColumn: Int = 0
    @ViewState private var autoFilterSearch: String = ""

    // Buscar y reemplazar en línea
    @ViewState private var isFindReplaceVisible: Bool = false
    @ViewState private var findQuery: String = ""
    @ViewState private var replaceQuery: String = ""
    @ViewState private var findCaseSensitive: Bool = false
    @ViewState private var findMatches: [SpreadsheetCellCoord] = []
    @ViewState private var currentFindMatchIndex: Int = 0

    // Popovers interactivos (Encabezado, Rellenar vacíos, Estadísticas, Gráfico, Texto a Columnas, Hipervínculo, Nota)
    @ViewState private var isRenameHeaderPresented: Bool = false
    @ViewState private var renameHeaderDraft: String = ""
    @ViewState private var isFillEmptyPresented: Bool = false
    @ViewState private var fillEmptyDraft: String = "0"
    @ViewState private var isStatsPopoverPresented: Bool = false
    @ViewState private var isChartPopoverPresented: Bool = false
    @ViewState private var selectedChartKind: SpreadsheetQuickChartKind = .bar
    @ViewState private var isSplitColumnsPopoverPresented: Bool = false
    @ViewState private var splitDelimiterPreset: String = ","
    @ViewState private var splitCustomDelimiter: String = ""
    @ViewState private var isHyperlinkPopoverPresented: Bool = false
    @ViewState private var hyperlinkDraftURL: String = ""
    @ViewState private var hyperlinkDraftLabel: String = ""
    @ViewState private var isNotePopoverPresented: Bool = false
    @ViewState private var noteDraftText: String = ""

    // Toast local para acciones internas (copiar, limpiar datos, exportar, fórmulas)
    @ViewState private var localToast: String? = nil
    @ViewState private var localToastIsError: Bool = false

    // Cachés O(1) para rendimiento a 120 FPS
    @ViewState private var cachedVisibleRowIndices: [Int] = []
    @ViewState private var cachedSelectionStats: SpreadsheetSelectionStats = .empty
    @ViewState private var dataVersion: UInt64 = 0
    @ViewState private var selectionVersion: UInt64 = 0
    @ViewState private var columnWidthVersion: UInt64 = 0
    @ViewState private var scrollToSelectionVersion: UInt64 = 0
    @ViewState private var searchDebounceTask: Task<Void, Never>? = nil

    // Historial Undo/Redo estrictamente aislado por hoja (`sheetKey`) para nunca corromper otra hoja
    @ViewState private var undoStacksBySheet: [String: [SpreadsheetTableData]] = [:]
    @ViewState private var redoStacksBySheet: [String: [SpreadsheetTableData]] = [:]

    @FocusState private var isFindFieldFocused: Bool

    public init(
        table: Binding<SpreadsheetTableData>,
        fileURL: URL? = nil,
        sheetKey: String = "default",
        isCSVMode: Bool,
        isEditingEnabled: Bool = true,
        isSaveDisabled: Bool = false,
        showFormattingControls: Bool,
        firstRowIsHeader: Binding<Bool>,
        csvDelimiterOption: Binding<CSVDelimiterOption> = .constant(.auto),
        csvAlwaysQuote: Binding<Bool> = .constant(false),
        externalZoomPercent: Binding<Int>? = nil,
        openFindTrigger: UInt64 = 0,
        detectedDelimiterLabel: String? = nil,
        encodingLabel: String? = nil,
        hasUnsavedChanges: Bool,
        statusToast: String?,
        onMarkDirty: @escaping () -> Void,
        onReloadCSVDelimiter: ((CSVDelimiterOption) -> Void)? = nil,
        onSave: @escaping () -> Void,
        onSaveCopy: @escaping () -> Void,
        onExportCSV: (() -> Void)? = nil,
        @ViewBuilder modeRibbon: () -> ModeRibbon,
        @ViewBuilder bottomAccessory: () -> BottomAccessory
    ) {
        self._table = table
        self.fileURL = fileURL
        self.sheetKey = sheetKey
        self.isCSVMode = isCSVMode
        self.isEditingEnabled = isEditingEnabled
        self.isSaveDisabled = isSaveDisabled
        self.showFormattingControls = showFormattingControls
        self._firstRowIsHeader = firstRowIsHeader
        self._csvDelimiterOption = csvDelimiterOption
        self._csvAlwaysQuote = csvAlwaysQuote
        self.externalZoomPercent = externalZoomPercent
        self.openFindTrigger = openFindTrigger
        self.detectedDelimiterLabel = detectedDelimiterLabel
        self.encodingLabel = encodingLabel
        self.hasUnsavedChanges = hasUnsavedChanges
        self.statusToast = statusToast
        self.onMarkDirty = onMarkDirty
        self.onReloadCSVDelimiter = onReloadCSVDelimiter
        self.onSave = onSave
        self.onSaveCopy = onSaveCopy
        self.onExportCSV = onExportCSV
        self.modeRibbon = modeRibbon()
        self.bottomAccessory = bottomAccessory()
        _wrapText = ViewState(initialValue: OfficePreferences.shared.spreadsheetWrapTextByDefault)
        _showZebraStriping = ViewState(initialValue: isCSVMode)
    }

    private var zoomPercent: Int {
        externalZoomPercent?.wrappedValue ?? internalZoomPercent
    }

    private var hasModeRibbon: Bool {
        ModeRibbon.self != EmptyView.self
    }

    private var accentColor: Color {
        isCSVMode ? PreviewRibbonPalette.csvAccent : PreviewRibbonPalette.excelAccent
    }

    private var currentUndoStack: [SpreadsheetTableData] {
        undoStacksBySheet[sheetKey] ?? []
    }

    private var currentRedoStack: [SpreadsheetTableData] {
        redoStacksBySheet[sheetKey] ?? []
    }

    private var dataStartRowIndex: Int {
        (firstRowIsHeader && table.rows.count > 1) ? 1 : 0
    }

    /// Lienzo virtual editable estilo Excel: siempre ofrece filas y columnas vacías clicables y editables más allá de los datos actuales.
    private var virtualRowCount: Int {
        max(table.rows.count + 40, 60)
    }

    private var virtualColumnCount: Int {
        max(table.columnCount + 8, 16)
    }

    private var activeCellLabel: String {
        if let rect = selectedDisplayRect, !cachedVisibleRowIndices.isEmpty {
            return rect.referenceLabel(visibleRowIndices: cachedVisibleRowIndices)
        }
        guard let c = selectedCell else { return "A1" }
        return "\(SpreadsheetTableData.excelColumnName(for: c.col))\(c.row + 1)"
    }

    private var activeCellEditableText: String {
        guard let c = selectedCell else { return "" }
        return table.formulas[c] ?? table.value(at: c.row, col: c.col)
    }

    private var activeCellStyle: SpreadsheetCellStyle {
        guard let c = selectedCell else { return SpreadsheetCellStyle() }
        return table.styles[c] ?? SpreadsheetCellStyle()
    }

    private var effectiveEditingEnabled: Bool {
        isEditingEnabled && !table.isProtected
    }

    private var displayedFontFamilyName: String {
        if showFormattingControls, let cellFam = activeCellStyle.fontFamily, !cellFam.isEmpty {
            return cellFam
        }
        if !gridFontFamilyName.isEmpty {
            return gridFontFamilyName
        }
        return gridFontFamily.familyName
    }

    private var displayedFontSize: Double {
        if showFormattingControls, let cellSize = activeCellStyle.fontSize, cellSize > 0 {
            return cellSize
        }
        return gridFontSize
    }

    private var selectedBoundingRange: SpreadsheetCellRange? {
        let coords = activeTargetCoords()
        guard let minR = coords.map(\.row).min(),
              let maxR = coords.map(\.row).max(),
              let minC = coords.map(\.col).min(),
              let maxC = coords.map(\.col).max() else { return nil }
        return SpreadsheetCellRange(startRow: minR, startCol: minC, endRow: maxR, endCol: maxC)
    }

    private var isSelectionCurrentlyMerged: Bool {
        guard let range = selectedBoundingRange else { return false }
        return table.mergedRanges.contains { $0.overlaps(range) }
    }

    private var effectiveBadgeText: String {
        if table.isProtected {
            return loc.text(es: "Protegida", en: "Protected")
        }
        if !isEditingEnabled {
            return loc.text(es: "Solo lectura", en: "Read-Only")
        }
        if isCSVMode {
            return fileURL?.pathExtension.lowercased() == "tsv" ? "TSV" : "CSV"
        }
        return "Excel"
    }

    @ViewBuilder
    private var googleMenuHeader: some View {
        if officePrefs.ribbonVisualStyle == .googleDrive && !GoogleWorkspaceMenuBar.isInsideStandaloneApp {
            GoogleWorkspaceMenuBar(
                kind: .macSheets,
                fileURL: fileURL,
                showAppTitleAndHeader: false,
                showOpenInAppButton: false,
                onOpenInDrive: {
                    if let fileURL {
                        GoogleDriveUploadService.shared.sendFileToDriveAndOpen(fileURL)
                    }
                }
            )
        }
    }

    private var spreadsheetMainStack: some View {
        VStack(spacing: 0) {
            googleMenuHeader
            unifiedRibbon

            if isFindReplaceVisible {
                findAndReplaceBar
                Divider()
            }

            formulaAndFilterStripBar
            Divider()

            spreadsheetGrid

            bottomAccessory

            unifiedFooterBar
        }
        .background(Color(nsColor: .textBackgroundColor))
    }

    public var body: some View {
        spreadsheetMainStack
        .onAppear {
            initializeGridState()
            if openFindTrigger > 0 {
                isFindReplaceVisible = true
                isFindFieldFocused = true
            }
        }
        .onChange(of: openFindTrigger) { _, newVal in
            if newVal > 0 {
                isFindReplaceVisible = true
                isFindFieldFocused = true
            }
        }
        .onChange(of: sheetKey) { _, _ in
            initializeGridState()
            if isFindReplaceVisible && !findQuery.isEmpty {
                recomputeFindMatches(selectFirst: false)
            }
        }
        .onChange(of: detectedDelimiterLabel) { _, _ in
            undoStacksBySheet[sheetKey] = []
            redoStacksBySheet[sheetKey] = []
            initializeGridState()
        }
        .onChange(of: firstRowIsHeader) { _, _ in
            rebuildFilteredRows(immediate: true)
            dataVersion &+= 1
        }
        .onChange(of: searchQuery) { _, _ in
            rebuildFilteredRows(immediate: table.rows.count <= 1_500)
        }
        .onChange(of: findQuery) { _, _ in
            recomputeFindMatches(selectFirst: true)
        }
        .onChange(of: findCaseSensitive) { _, _ in
            recomputeFindMatches(selectFirst: true)
        }
        .onReceive(NotificationCenter.default.publisher(for: .standaloneOfficeAction), perform: handleStandaloneAction)
        .background {
            hiddenEditorShortcuts
        }
    }

    private func handleGridContextAction(_ action: SpreadsheetContextMenuAction) {
        switch action {
        case .cut: cutSelectedCellsToClipboard()
        case .copy: copySelectedCellsToClipboard()
        case .paste: pasteClipboardIntoSelection()
        case .copyAsCSV: copySelectedRangeAsCSV()
        case .copyAsMarkdown: copySelectedRangeAsMarkdown()
        case .copyAsJSON: copySelectedRangeAsJSON()
        case .insertRowAbove: insertRowAboveSelection()
        case .insertRowBelow: insertRowAfterSelection()
        case .insertColumnLeft: insertColumnBeforeSelection()
        case .insertColumnRight: insertColumnAfterSelection()
        case .deleteRow: deleteSelectedRow()
        case .deleteColumn: deleteSelectedColumn()
        case .clearCells: clearSelectedCells()
        case .sortAscending: sortByColumn(selectedCell?.col ?? 0, direction: .ascending)
        case .sortDescending: sortByColumn(selectedCell?.col ?? 0, direction: .descending)
        case .toggleFilter: isAutoFilterPopoverPresented = true
        case .toggleMerge: toggleMergeSelectedCells()
        case .freezeTopRow: table.frozenRows = table.frozenRows > 0 ? 0 : 1
        case .insertLink: isHyperlinkPopoverPresented = true
        case .insertNote: isNotePopoverPresented = true
        case .insertChart: isChartPopoverPresented = true
        case .toggleBold: toggleBoldOnSelection()
        case .toggleItalic: toggleItalicOnSelection()
        case .clearFormatting: clearFormattingOnSelection()
        }
    }

    private func handleStandaloneAction(_ note: Notification) {
        guard let raw = note.object as? String,
              let action = StandaloneOfficeMenuAction(rawValue: raw) else { return }
        switch action {
        case .save:
            onSave()
        case .saveAs:
            onSaveCopy()
        case .undo:
            performUndo()
        case .redo:
            performRedo()
        case .find:
            isFindReplaceVisible = true
            isFindFieldFocused = true
        case .printDoc:
            printCurrentTable()
        case .zoomIn:
            setZoom(zoomPercent + 15)
        case .zoomOut:
            setZoom(zoomPercent - 15)
        case .zoomReset:
            setZoom(100)
        case .toggleBold:
            toggleBoldOnSelection()
        case .toggleItalic:
            toggleItalicOnSelection()
        case .toggleUnderline:
            toggleUnderlineOnSelection()
        case .toggleStrikethrough:
            toggleStrikethroughOnSelection()
        case .clearFormatting:
            clearFormattingOnSelection()
        case .insertLink:
            isHyperlinkPopoverPresented = true
        case .insertCommentOrNote:
            isNotePopoverPresented = true
        case .insertChart:
            isChartPopoverPresented = true
        case .insertRowOrSlide:
            insertRowAboveSelection()
        case .insertColumn:
            insertColumnBeforeSelection()
        case .toggleFilter:
            isAutoFilterPopoverPresented = true
        case .sortAscending:
            sortByColumn(selectedCell?.col ?? 0, direction: .ascending)
        case .sortDescending:
            sortByColumn(selectedCell?.col ?? 0, direction: .descending)
        case .freezeRow:
            table.frozenRows = table.frozenRows > 0 ? 0 : 1
        case .showStats:
            isStatsPopoverPresented = true
        default:
            break
        }
    }

    // MARK: - Atajos de Teclado Nativos

    private var hiddenEditorShortcuts: some View {
        Group {
            if isEditingEnabled && !isSaveDisabled {
                Button("") {
                    commitPendingEdits()
                    onSave()
                }.keyboardShortcut("s", modifiers: [.command])
            }
            Button("") {
                commitPendingEdits()
                onSaveCopy()
            }.keyboardShortcut("s", modifiers: [.command, .shift])

            if effectiveEditingEnabled {
                Button("") { performUndo() }.keyboardShortcut("z", modifiers: [.command])
                Button("") { performRedo() }.keyboardShortcut("z", modifiers: [.command, .shift])
                Button("") { cutSelectedCellsToClipboard() }.keyboardShortcut("x", modifiers: [.command])
                Button("") { pasteClipboardIntoSelection() }.keyboardShortcut("v", modifiers: [.command])
                Button("") { performSeriesFillDown() }.keyboardShortcut("d", modifiers: [.command])
                Button("") { openHyperlinkPopover() }.keyboardShortcut("k", modifiers: [.command])
            }

            Button("") { copySelectedCellsToClipboard() }.keyboardShortcut("c", modifiers: [.command])
            Button("") {
                isFindReplaceVisible = true
                isFindFieldFocused = true
            }.keyboardShortcut("f", modifiers: [.command])
            Button("") { printCurrentTable() }.keyboardShortcut("p", modifiers: [.command])
            Button("") { toggleShowFormulasMode() }.keyboardShortcut("`", modifiers: [.control])

            if formatPainterStyle != nil {
                Button("") {
                    formatPainterStyle = nil
                    showLocalToast(loc.text(es: "Copiar formato cancelado", en: "Format painter cancelled"))
                }.keyboardShortcut(.escape, modifiers: [])
            }

            // Zoom rápido (⌘+ / ⌘- / ⌘0)
            Button("") { adjustZoom(by: 25) }.keyboardShortcut("=", modifiers: [.command])
            Button("") { adjustZoom(by: 25) }.keyboardShortcut("+", modifiers: [.command])
            Button("") { adjustZoom(by: -25) }.keyboardShortcut("-", modifiers: [.command])
            Button("") { setZoom(100) }.keyboardShortcut("0", modifiers: [.command])

            if effectiveEditingEnabled && showFormattingControls {
                Button("") { toggleBoldOnSelection() }.keyboardShortcut("b", modifiers: [.command])
                Button("") { toggleItalicOnSelection() }.keyboardShortcut("i", modifiers: [.command])
                Button("") { toggleUnderlineOnSelection() }.keyboardShortcut("u", modifiers: [.command])
            }
        }
        .opacity(0)
        .frame(width: 0, height: 0)
        .allowsHitTesting(false)
    }

    // MARK: - Cinta Unificada (Fila 1 + Fila 2 Colapsable)

    @ViewBuilder
    private var unifiedRibbon: some View {
        if GoogleWorkspaceMenuBar.isInsideStandaloneApp && officePrefs.ribbonVisualStyle == .googleDrive {
            googleSheetsSinglePillToolbar
        } else {
            PreviewRibbonContainer(
                accentColor: accentColor,
                isSecondaryExpanded: $isFormatBarExpanded,
                secondaryToggleTitle: loc.text(es: "Formato", en: "Format")
            ) {
                primaryRibbonRow
            } secondary: {
                secondaryRibbonRow
            }
        }
    }

    private var googleSheetsSinglePillToolbar: some View {
        VStack(spacing: 0) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 3) {
                    // 1. [🔍 Menus]
                    Button {
                        isFindReplaceVisible = true
                        isFindFieldFocused = true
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

                    // 2. Undo, Redo, Print, Paint format, Zoom 100% ▾
                    PreviewRibbonIconButton("arrow.uturn.backward", accentColor: accentColor, help: loc.text(es: "Deshacer (⌘Z)", en: "Undo (⌘Z)"), disabled: !effectiveEditingEnabled || currentUndoStack.isEmpty) { performUndo() }
                    PreviewRibbonIconButton("arrow.uturn.forward", accentColor: accentColor, help: loc.text(es: "Rehacer (⇧⌘Z)", en: "Redo (⇧⌘Z)"), disabled: !effectiveEditingEnabled || currentRedoStack.isEmpty) { performRedo() }
                    PreviewRibbonIconButton("printer", accentColor: accentColor, help: loc.text(es: "Imprimir (⌘P)", en: "Print (⌘P)")) { printCurrentTable() }
                    if showFormattingControls && effectiveEditingEnabled {
                        formatPainterButton
                    }
                    PreviewZoomControls(
                        zoomPercent: zoomPercent,
                        presets: PreviewZoomControls.defaultPresets,
                        minZoom: 50,
                        maxZoom: 250,
                        onZoomOut: { adjustZoom(by: -25) },
                        onZoomIn: { adjustZoom(by: 25) },
                        onSelectZoom: { setZoom($0) },
                        onFit: { setZoom(100) }
                    )

                    PreviewRibbonDivider(height: 16)

                    // 3. $ % .0 .00 123
                    if effectiveEditingEnabled {
                        quickCurrencyPercentDecimalButtons
                        numberFormatMenuControl
                        PreviewRibbonDivider(height: 16)
                    }

                    // 4. Font ▾ | − 12 +
                    fontPickerControl

                    if showFormattingControls && effectiveEditingEnabled {
                        PreviewRibbonDivider(height: 16)
                        // 5. B I S̶ A Fill
                        textStyleToggleButtons
                        textColorPickerControl
                        fillColorPickerControl
                        PreviewRibbonDivider(height: 16)
                        // 6. Borders Merge | Align ▾ V-Align ▾ Wrap
                        bordersMenuControl
                        mergeCellsButton
                        PreviewRibbonDivider(height: 16)
                        horizontalAlignmentMenuControl
                        verticalAlignmentMenuControl
                        wrapTextToggleButton
                        PreviewRibbonDivider(height: 16)
                    }

                    // 7. Link, Note (+), Chart, Filter, AutoSum Σ
                    if effectiveEditingEnabled {
                        hyperlinkButton
                        noteButton
                    }
                    PreviewRibbonIconButton("chart.bar.xaxis", active: isChartPopoverPresented, accentColor: accentColor, help: loc.text(es: "Insertar gráfico", en: "Insert chart")) {
                        isChartPopoverPresented.toggle()
                    }
                    .popover(isPresented: $isChartPopoverPresented, arrowEdge: .bottom) {
                        quickChartPopoverContent
                    }
                    PreviewRibbonIconButton("line.3.horizontal.decrease", active: !columnFilters.isEmpty, accentColor: accentColor, help: loc.text(es: "Crear / editar filtro", en: "Create / edit filter")) {
                        isAutoFilterPopoverPresented.toggle()
                    }
                    autoSumMenuControl

                    if hasModeRibbon {
                        PreviewRibbonDivider(height: 16)
                        modeRibbon
                    }

                    PreviewRibbonDivider(height: 16)
                    moreToolsMenu
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
            }
            .background(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(Color(red: 0.929, green: 0.949, blue: 0.980)) // #EDF2FA exact Google Workspace pill
            )
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(Color.white)

            Rectangle().fill(Color(red: 0.89, green: 0.89, blue: 0.89)).frame(height: 0.75)
        }
        .environment(\.colorScheme, .light)
        .background {
            HStack(spacing: 0) {
                Color.clear.frame(width: 1, height: 1)
                    .popover(isPresented: $isRenameHeaderPresented, arrowEdge: .bottom) { renameHeaderPopoverContent }
                Color.clear.frame(width: 1, height: 1)
                    .popover(isPresented: $isFillEmptyPresented, arrowEdge: .bottom) { fillEmptyCellsPopoverContent }
                Color.clear.frame(width: 1, height: 1)
                    .popover(isPresented: $isAutoFilterPopoverPresented, arrowEdge: .bottom) { autoFilterPopoverContent }
                Color.clear.frame(width: 1, height: 1)
                    .popover(isPresented: $isSplitColumnsPopoverPresented, arrowEdge: .bottom) { splitColumnsPopoverContent }
                Color.clear.frame(width: 1, height: 1)
                    .popover(isPresented: $isHyperlinkPopoverPresented, arrowEdge: .bottom) { hyperlinkPopoverContent }
                Color.clear.frame(width: 1, height: 1)
                    .popover(isPresented: $isNotePopoverPresented, arrowEdge: .bottom) { notePopoverContent }
                Color.clear.frame(width: 1, height: 1)
                    .popover(isPresented: $isStatsPopoverPresented, arrowEdge: .bottom) { sheetStatsPopoverContent }
            }
        }
    }

    @ViewBuilder
    private var primaryRibbonRow: some View {
        // 1. Guardar (⌘S) + Guardar como… (⇧⌘S)
        PreviewSaveActionGroup(
            isDirty: hasUnsavedChanges,
            isSaveDisabled: !isEditingEnabled || isSaveDisabled,
            isSaveAsDisabled: false,
            accentColor: accentColor,
            onSave: {
                commitPendingEdits()
                onSave()
            },
            onSaveAs: {
                commitPendingEdits()
                onSaveCopy()
            }
        )

        PreviewRibbonDivider()

        // 2. Deshacer / Rehacer aislados por hoja (mismo orden que Word y PowerPoint)
        PreviewRibbonIconButton(
            "arrow.uturn.backward",
            accentColor: accentColor,
            help: loc.text(es: "Deshacer (⌘Z)", en: "Undo (⌘Z)"),
            disabled: !effectiveEditingEnabled || currentUndoStack.isEmpty
        ) {
            performUndo()
        }
        PreviewRibbonIconButton(
            "arrow.uturn.forward",
            accentColor: accentColor,
            help: loc.text(es: "Rehacer (⇧⌘Z)", en: "Redo (⇧⌘Z)"),
            disabled: !effectiveEditingEnabled || currentRedoStack.isEmpty
        ) {
            performRedo()
        }

        PreviewRibbonDivider()

        // 3. Menú unificado de Copiar (incluye Cortar/Pegar, Exportar Rango Seleccionado y múltiples formatos)
        PreviewCopyActionMenu(
            help: loc.text(es: "Copiar celdas, rango, fila, tabla o imagen (⌘C)", en: "Copy cells, range, row, table, or image (⌘C)")
        ) {
            Button {
                copySelectedCellsToClipboard()
            } label: {
                Label(loc.text(es: "Copiar selección (⌘C · TSV)", en: "Copy Selection (⌘C · TSV)"), systemImage: "doc.on.doc")
            }

            Button {
                copyActiveCellValue()
            } label: {
                Label(loc.text(es: "Copiar celda activa", en: "Copy Active Cell"), systemImage: "square.text.square")
            }

            Button {
                copySelectedRow()
            } label: {
                Label(loc.text(es: "Copiar fila seleccionada", en: "Copy Selected Row"), systemImage: "tablecells")
            }

            if effectiveEditingEnabled {
                Divider()

                Button {
                    cutSelectedCellsToClipboard()
                } label: {
                    Label(loc.text(es: "Cortar selección (⌘X)", en: "Cut Selection (⌘X)"), systemImage: "scissors")
                }

                Button {
                    pasteClipboardIntoSelection()
                } label: {
                    Label(loc.text(es: "Pegar desde portapapeles (⌘V)", en: "Paste from Clipboard (⌘V)"), systemImage: "doc.on.clipboard")
                }
            }

            Divider()

            Menu {
                Button {
                    copySelectedRangeAsCSV()
                } label: {
                    Label(loc.text(es: "Copiar rango como CSV", en: "Copy Range as CSV"), systemImage: "tablecells")
                }
                Button {
                    copySelectedRangeAsMarkdown()
                } label: {
                    Label(loc.text(es: "Copiar rango como Markdown", en: "Copy Range as Markdown"), systemImage: "doc.plaintext")
                }
                Button {
                    copySelectedRangeAsJSON()
                } label: {
                    Label(loc.text(es: "Copiar rango como JSON", en: "Copy Range as JSON"), systemImage: "curlybraces")
                }
                Button {
                    copySelectedRangeAsPNGImage()
                } label: {
                    Label(loc.text(es: "Copiar rango como imagen PNG", en: "Copy Range as PNG Image"), systemImage: "photo")
                }
                Divider()
                Button { exportSelectedRange(as: .csv) } label: {
                    Label(loc.text(es: "Guardar rango como .csv…", en: "Export Range as .csv…"), systemImage: "square.and.arrow.down")
                }
                Button { exportSelectedRange(as: .markdown) } label: {
                    Label(loc.text(es: "Guardar rango como .md…", en: "Export Range as .md…"), systemImage: "square.and.arrow.down")
                }
                Button { exportSelectedRange(as: .json) } label: {
                    Label(loc.text(es: "Guardar rango como .json…", en: "Export Range as .json…"), systemImage: "square.and.arrow.down")
                }
                Button { exportSelectedRangeAsPNGFile() } label: {
                    Label(loc.text(es: "Guardar rango como .png…", en: "Export Range as .png…"), systemImage: "photo.badge.arrow.down")
                }
            } label: {
                Label(loc.text(es: "Exportar rango seleccionado", en: "Export Selected Range"), systemImage: "rectangle.dashed.and.paperclip")
            }

            Divider()

            Button {
                copyTableAsTSV()
            } label: {
                Label(loc.text(es: "Copiar tabla como TSV", en: "Copy Table as TSV"), systemImage: "list.bullet.rectangle")
            }

            Button {
                copyTableAsMarkdown()
            } label: {
                Label(loc.text(es: "Copiar como tabla Markdown", en: "Copy as Markdown Table"), systemImage: "doc.plaintext")
            }

            Button {
                copyTableAsJSON()
            } label: {
                Label(loc.text(es: "Copiar como JSON", en: "Copy as JSON"), systemImage: "curlybraces")
            }

            if let fileURL {
                Divider()
                Button {
                    copyFilePath(fileURL)
                } label: {
                    Label(loc.text(es: "Copiar ruta del archivo", en: "Copy File Path"), systemImage: "link")
                }
            }
        }

        PreviewRibbonDivider()

        // 4. Zoom unificado (50%–250%, 100% reset)
        PreviewZoomControls(
            zoomPercent: zoomPercent,
            presets: PreviewZoomControls.defaultPresets,
            minZoom: 50,
            maxZoom: 250,
            onZoomOut: { adjustZoom(by: -25) },
            onZoomIn: { adjustZoom(by: 25) },
            onSelectZoom: { setZoom($0) },
            onFit: { setZoom(100) }
        )

        PreviewRibbonDivider()

        // 5. Buscar y Reemplazar (⌘F) + Estadísticas avanzadas + Gráfico rápido
        PreviewRibbonToggleButton(
            "magnifyingglass",
            isOn: isFindReplaceVisible,
            accentColor: accentColor,
            help: loc.text(es: "Buscar y reemplazar (⌘F)", en: "Find & Replace (⌘F)")
        ) {
            isFindReplaceVisible.toggle()
            if isFindReplaceVisible {
                isFindFieldFocused = true
            }
        }

        PreviewRibbonIconButton(
            "chart.bar.doc.horizontal",
            active: isStatsPopoverPresented,
            accentColor: accentColor,
            help: loc.text(es: "Estadísticas avanzadas (Mediana, Desv. Est., Únicos)", en: "Advanced statistics (Median, StdDev, Unique)")
        ) {
            isStatsPopoverPresented.toggle()
        }
        .popover(isPresented: $isStatsPopoverPresented, arrowEdge: .bottom) {
            sheetStatsPopoverContent
        }

        PreviewRibbonIconButton(
            "chart.bar.xaxis",
            active: isChartPopoverPresented,
            accentColor: accentColor,
            help: loc.text(es: "Gráfico rápido de selección o columna (Barras, Línea, Circular)", en: "Quick Chart from selection or column (Bar, Line, Pie)")
        ) {
            isChartPopoverPresented.toggle()
        }
        .popover(isPresented: $isChartPopoverPresented, arrowEdge: .bottom) {
            quickChartPopoverContent
        }

        // 6. Selector compacto Editor / Original (en Excel, idéntico a Word y PowerPoint)
        if hasModeRibbon {
            PreviewRibbonDivider()
            modeRibbon
        }

        PreviewRibbonDivider()

        // 7. Menú categorizado «Herramientas» (35+ herramientas reales de Excel y CSV)
        moreToolsMenu
    }

    @ViewBuilder
    private var secondaryRibbonRow: some View {
        let style = officePrefs.ribbonVisualStyle
        Group {
            if style == .googleDrive {
                googleSheetsSecondaryRow
            } else {
                microsoftExcelSecondaryRow
            }
        }
        // Anclas únicas para popovers disparados desde menús o múltiples botones (evita popovers duplicados)
        .background {
            HStack(spacing: 0) {
                Color.clear.frame(width: 1, height: 1)
                    .popover(isPresented: $isRenameHeaderPresented, arrowEdge: .bottom) {
                        renameHeaderPopoverContent
                    }
                Color.clear.frame(width: 1, height: 1)
                    .popover(isPresented: $isFillEmptyPresented, arrowEdge: .bottom) {
                        fillEmptyCellsPopoverContent
                    }
                Color.clear.frame(width: 1, height: 1)
                    .popover(isPresented: $isAutoFilterPopoverPresented, arrowEdge: .bottom) {
                        autoFilterPopoverContent
                    }
                Color.clear.frame(width: 1, height: 1)
                    .popover(isPresented: $isSplitColumnsPopoverPresented, arrowEdge: .bottom) {
                        splitColumnsPopoverContent
                    }
                Color.clear.frame(width: 1, height: 1)
                    .popover(isPresented: $isHyperlinkPopoverPresented, arrowEdge: .bottom) {
                        hyperlinkPopoverContent
                    }
                Color.clear.frame(width: 1, height: 1)
                    .popover(isPresented: $isNotePopoverPresented, arrowEdge: .bottom) {
                        notePopoverContent
                    }
            }
        }
    }

    // MARK: - Cinta Secundaria Estilo Microsoft Excel 365 (Con Grupos Categorizados)

    @ViewBuilder
    private var microsoftExcelSecondaryRow: some View {
        if showFormattingControls && effectiveEditingEnabled {
            PreviewRibbonGroup(loc.text(es: "Portapapeles", en: "Clipboard")) {
                formatPainterButton
            }
            PreviewRibbonDivider(height: 22)
        }

        PreviewRibbonGroup(loc.text(es: "Fuente", en: "Font")) {
            fontPickerControl
            if showFormattingControls && effectiveEditingEnabled {
                textStyleToggleButtons
                bordersMenuControl
                fillColorPickerControl
                textColorPickerControl
            }
        }

        if showFormattingControls && effectiveEditingEnabled {
            PreviewRibbonDivider(height: 22)
            PreviewRibbonGroup(loc.text(es: "Alineación", en: "Alignment")) {
                horizontalAlignmentButtons
                verticalAlignmentMenuControl
                wrapTextToggleButton
                mergeCellsButton
            }
        }

        if effectiveEditingEnabled {
            PreviewRibbonDivider(height: 22)
            PreviewRibbonGroup(loc.text(es: "Número", en: "Number")) {
                numberFormatMenuControl
                quickCurrencyPercentDecimalButtons
            }
        }

        PreviewRibbonDivider(height: 22)
        PreviewRibbonGroup(loc.text(es: "Estilos", en: "Styles")) {
            conditionalFormattingMenuControl
            highlightDuplicatesButton
        }

        if effectiveEditingEnabled {
            PreviewRibbonDivider(height: 22)
            PreviewRibbonGroup(loc.text(es: "Celdas", en: "Cells")) {
                rowAndColumnButtons
            }
        }

        PreviewRibbonDivider(height: 22)
        PreviewRibbonGroup(loc.text(es: "Edición y Vista", en: "Editing & View")) {
            autoSumMenuControl
            sortAndFilterButtons
            freezePanesMenuControl
            if effectiveEditingEnabled {
                hyperlinkButton
                noteButton
            }
            protectSheetButton
            showFormulasButton
            gridVisualToggleButtons
        }

        if isCSVMode {
            PreviewRibbonDivider(height: 22)
            PreviewRibbonGroup("CSV") {
                csvSpecificControls
            }
        }
    }

    // MARK: - Cinta Secundaria Estilo Google Sheets (Orden Auténtico: $ % .0 .00 123 | Fuente | B I S Color Relleno | Bordes Combinar | Alineación | Enlace Nota Filtro)

    @ViewBuilder
    private var googleSheetsSecondaryRow: some View {
        if showFormattingControls && effectiveEditingEnabled {
            formatPainterButton
            PreviewRibbonDivider(height: 16)
        }

        if effectiveEditingEnabled {
            quickCurrencyPercentDecimalButtons
            numberFormatMenuControl
            PreviewRibbonDivider(height: 16)
        }

        fontPickerControl

        if showFormattingControls && effectiveEditingEnabled {
            PreviewRibbonDivider(height: 16)
            textStyleToggleButtons
            textColorPickerControl
            fillColorPickerControl
            PreviewRibbonDivider(height: 16)
            bordersMenuControl
            mergeCellsButton
            PreviewRibbonDivider(height: 16)
            horizontalAlignmentButtons
            verticalAlignmentMenuControl
            wrapTextToggleButton
        }

        PreviewRibbonDivider(height: 16)
        if effectiveEditingEnabled {
            hyperlinkButton
            noteButton
        }
        sortAndFilterButtons
        conditionalFormattingMenuControl
        highlightDuplicatesButton
        autoSumMenuControl

        PreviewRibbonDivider(height: 16)
        freezePanesMenuControl
        protectSheetButton
        showFormulasButton
        if effectiveEditingEnabled {
            rowAndColumnButtons
        }
        gridVisualToggleButtons

        if isCSVMode {
            PreviewRibbonDivider(height: 16)
            csvSpecificControls
        }
    }

    // MARK: - Controles Reutilizables de la Cinta Secundaria

    private var fontPickerControl: some View {
        PreviewFontControls(
            selectedFamilyName: displayedFontFamilyName,
            fontSize: displayedFontSize,
            availableSizes: [8, 9, 10, 11, 12, 13, 14, 16, 18, 20, 24, 28, 36],
            minSize: 8,
            maxSize: 36,
            accentColor: accentColor,
            onSelectFamilyName: { familyName in
                applyFontFamily(familyName)
            },
            onSelectSize: { newSize in
                applyFontSize(newSize)
            }
        )
    }

    private var formatPainterButton: some View {
        PreviewRibbonToggleButton(
            "paintbrush.pointed",
            isOn: formatPainterStyle != nil,
            accentColor: accentColor,
            help: loc.text(
                es: "Copiar formato: clic en otra celda o rango para pegar el estilo (Esc cancela)",
                en: "Format Painter: click another cell or range to paste style (Esc cancels)"
            ),
            disabled: !effectiveEditingEnabled
        ) {
            toggleFormatPainter()
        }
    }

    private var textStyleToggleButtons: some View {
        HStack(spacing: PreviewRibbonPalette.groupSpacing) {
            PreviewRibbonToggleButton(
                character: "B",
                bold: true,
                isOn: activeCellStyle.isBold,
                accentColor: accentColor,
                help: loc.text(es: "Negrita (⌘B)", en: "Bold (⌘B)")
            ) {
                toggleBoldOnSelection()
            }
            PreviewRibbonToggleButton(
                character: "I",
                italic: true,
                isOn: activeCellStyle.isItalic,
                accentColor: accentColor,
                help: loc.text(es: "Cursiva (⌘I)", en: "Italic (⌘I)")
            ) {
                toggleItalicOnSelection()
            }
            PreviewRibbonToggleButton(
                character: "U",
                underline: true,
                isOn: activeCellStyle.isUnderline,
                accentColor: accentColor,
                help: loc.text(es: "Subrayado (⌘U)", en: "Underline (⌘U)")
            ) {
                toggleUnderlineOnSelection()
            }
            PreviewRibbonToggleButton(
                character: "S",
                strikethrough: true,
                isOn: activeCellStyle.isStrikethrough,
                accentColor: accentColor,
                help: loc.text(es: "Tachado", en: "Strikethrough")
            ) {
                toggleStrikethroughOnSelection()
            }
        }
    }

    private var textColorPickerControl: some View {
        PreviewRibbonColorPicker(
            systemName: "textformat",
            selectedHex: activeCellStyle.textColorHex,
            swatches: PreviewColorSwatch.textPalette,
            allowNone: true,
            noneTitle: loc.text(es: "Color automático", en: "Automatic Color"),
            allowCustomColor: true,
            help: loc.text(es: "Color de texto de celda", en: "Cell text color"),
            onSelect: { swatch in
                applyColorToSelection(hex: swatch.hex, isBackground: false)
            },
            onSelectCustomColor: { _, hex in
                applyColorToSelection(hex: hex, isBackground: false)
            },
            onClear: {
                applyColorToSelection(hex: nil, isBackground: false)
            }
        )
    }

    private var fillColorPickerControl: some View {
        PreviewRibbonColorPicker(
            systemName: "paintbrush.fill",
            selectedHex: activeCellStyle.fillColorHex,
            swatches: PreviewColorSwatch.fillPalette,
            allowNone: true,
            noneTitle: loc.text(es: "Sin relleno", en: "No Fill"),
            allowCustomColor: true,
            help: loc.text(es: "Color de relleno de celda", en: "Cell fill color"),
            onSelect: { swatch in
                applyColorToSelection(hex: swatch.hex, isBackground: true)
            },
            onSelectCustomColor: { _, hex in
                applyColorToSelection(hex: hex, isBackground: true)
            },
            onClear: {
                applyColorToSelection(hex: nil, isBackground: true)
            }
        )
    }

    private var bordersMenuControl: some View {
        PreviewRibbonMenu(
            nil,
            systemName: "square.grid.2x2",
            active: activeCellStyle.borders != nil,
            accentColor: accentColor,
            help: loc.text(es: "Bordes de celda (Todos, Exterior, Inferior, Contabilidad)", en: "Cell Borders (All, Box, Bottom, Accounting)")
        ) {
            ForEach(SpreadsheetBorderPreset.allCases) { preset in
                Button {
                    applyBorderPresetToSelection(preset)
                } label: {
                    Text(preset.localizedTitle(using: loc))
                }
            }
        }
    }

    private var horizontalAlignmentMenuControl: some View {
        let icon: String = {
            switch activeCellStyle.alignment {
            case .leading: return "text.alignleft"
            case .center: return "text.aligncenter"
            case .trailing: return "text.alignright"
            }
        }()
        return PreviewRibbonMenu(
            nil,
            systemName: icon,
            active: activeCellStyle.alignment != .leading,
            accentColor: accentColor,
            help: loc.text(es: "Alineación horizontal (Izquierda / Centro / Derecha)", en: "Horizontal align (Left / Center / Right)")
        ) {
            Button { setAlignmentOnSelection(.leading) } label: {
                Label(loc.text(es: "Izquierda", en: "Left"), systemImage: "text.alignleft")
            }
            Button { setAlignmentOnSelection(.center) } label: {
                Label(loc.text(es: "Centro", en: "Center"), systemImage: "text.aligncenter")
            }
            Button { setAlignmentOnSelection(.trailing) } label: {
                Label(loc.text(es: "Derecha", en: "Right"), systemImage: "text.alignright")
            }
        }
    }

    private var horizontalAlignmentButtons: some View {
        HStack(spacing: PreviewRibbonPalette.groupSpacing) {
            PreviewRibbonToggleButton(
                "text.alignleft",
                isOn: activeCellStyle.alignment == .leading,
                accentColor: accentColor,
                help: loc.text(es: "Alinear a la izquierda", en: "Align Left")
            ) {
                setAlignmentOnSelection(.leading)
            }
            PreviewRibbonToggleButton(
                "text.aligncenter",
                isOn: activeCellStyle.alignment == .center,
                accentColor: accentColor,
                help: loc.text(es: "Centrar", en: "Align Center")
            ) {
                setAlignmentOnSelection(.center)
            }
            PreviewRibbonToggleButton(
                "text.alignright",
                isOn: activeCellStyle.alignment == .trailing,
                accentColor: accentColor,
                help: loc.text(es: "Alinear a la derecha", en: "Align Right")
            ) {
                setAlignmentOnSelection(.trailing)
            }
        }
    }

    private var verticalAlignmentMenuControl: some View {
        let icon: String = {
            switch activeCellStyle.verticalAlignment {
            case .top: return "align.vertical.top"
            case .middle: return "align.vertical.center"
            case .bottom: return "align.vertical.bottom"
            }
        }()
        return PreviewRibbonMenu(
            nil,
            systemName: icon,
            active: activeCellStyle.verticalAlignment != .middle,
            accentColor: accentColor,
            help: loc.text(es: "Alineación vertical (Arriba / Medio / Abajo)", en: "Vertical Alignment (Top / Middle / Bottom)")
        ) {
            Button {
                setVerticalAlignmentOnSelection(.top)
            } label: {
                Label(loc.text(es: "Arriba", en: "Top"), systemImage: "align.vertical.top")
            }
            Button {
                setVerticalAlignmentOnSelection(.middle)
            } label: {
                Label(loc.text(es: "Medio", en: "Middle"), systemImage: "align.vertical.center")
            }
            Button {
                setVerticalAlignmentOnSelection(.bottom)
            } label: {
                Label(loc.text(es: "Abajo", en: "Bottom"), systemImage: "align.vertical.bottom")
            }
        }
    }

    private var wrapTextToggleButton: some View {
        PreviewRibbonToggleButton(
            "text.justify.left",
            isOn: $wrapText,
            accentColor: accentColor,
            help: loc.text(es: "Ajustar texto en varias líneas (Wrap)", en: "Wrap text in cells")
        )
    }

    private var mergeCellsButton: some View {
        PreviewRibbonToggleButton(
            "rectangle.arrowtriangle.2.inward",
            isOn: isSelectionCurrentlyMerged,
            accentColor: accentColor,
            help: isSelectionCurrentlyMerged
                ? loc.text(es: "Descombinar celdas seleccionadas", en: "Unmerge selected cells")
                : loc.text(es: "Combinar celdas seleccionadas", en: "Merge selected cells"),
            disabled: !effectiveEditingEnabled || (selectedRange.count < 2 && !isSelectionCurrentlyMerged)
        ) {
            toggleMergeSelectedCells()
        }
    }

    private var numberFormatMenuControl: some View {
        let label = officePrefs.ribbonVisualStyle == .googleDrive
            ? "123"
            : loc.text(es: "Número", en: "Number")
        return PreviewRibbonMenu(
            label,
            systemName: officePrefs.ribbonVisualStyle == .googleDrive ? nil : "number",
            active: activeCellStyle.numberFormat != nil && activeCellStyle.numberFormat != .general,
            accentColor: accentColor,
            help: loc.text(es: "Formato numérico (General, Moneda, Contabilidad, %, Fecha, Hora, Científica, Texto)", en: "Number format (General, Currency, Accounting, %, Date, Time, Scientific, Text)")
        ) {
            ForEach(SpreadsheetNumberFormat.allCases) { fmt in
                Button {
                    applyNumberFormat(fmt)
                } label: {
                    HStack {
                        Text(fmt.localizedTitle(using: loc))
                        if activeCellStyle.numberFormat == fmt {
                            Image(systemName: "checkmark")
                        }
                    }
                }
            }
        }
    }

    private var quickCurrencyPercentDecimalButtons: some View {
        HStack(spacing: PreviewRibbonPalette.groupSpacing) {
            PreviewRibbonToggleButton(
                character: "$",
                isOn: activeCellStyle.numberFormat == .currency || activeCellStyle.numberFormat == .accounting,
                accentColor: accentColor,
                help: loc.text(es: "Formato de moneda ($)", en: "Format as currency ($)")
            ) {
                applyNumberFormat(.currency)
            }
            PreviewRibbonToggleButton(
                character: "%",
                isOn: activeCellStyle.numberFormat == .percent,
                accentColor: accentColor,
                help: loc.text(es: "Formato de porcentaje (%)", en: "Format as percent (%)")
            ) {
                applyNumberFormat(.percent)
            }
            PreviewRibbonIconButton(
                "arrow.left.to.line.compact",
                accentColor: accentColor,
                help: loc.text(es: "Disminuir decimales (.00 → .0)", en: "Decrease decimal places (.00 → .0)")
            ) {
                adjustDecimalsOnSelection(delta: -1)
            }
            PreviewRibbonIconButton(
                "arrow.right.to.line.compact",
                accentColor: accentColor,
                help: loc.text(es: "Aumentar decimales (.0 → .00)", en: "Increase decimal places (.0 → .00)")
            ) {
                adjustDecimalsOnSelection(delta: 1)
            }
        }
    }

    private var conditionalFormattingMenuControl: some View {
        PreviewRibbonMenu(
            nil,
            systemName: "paintbrush.fill",
            active: !table.conditionalRules.isEmpty,
            accentColor: accentColor,
            help: loc.text(es: "Formato condicional (Positivo/Negativo, Duplicados, Top 10%, Escala de calor)", en: "Conditional Formatting (Pos/Neg, Duplicates, Top 10%, Heat Scale)")
        ) {
            Section(loc.text(es: "Aplicar regla a columna/selección", en: "Apply Rule to Column/Selection")) {
                ForEach(SpreadsheetConditionalRuleKind.allCases) { kind in
                    Button {
                        addConditionalFormattingRule(kind)
                    } label: {
                        Text(kind.localizedTitle(using: loc))
                    }
                }
            }
            if !table.conditionalRules.isEmpty {
                Divider()
                Button(role: .destructive) {
                    clearConditionalFormattingRules()
                } label: {
                    Label(loc.text(es: "Quitar todas las reglas (\(table.conditionalRules.count))", en: "Clear All Rules (\(table.conditionalRules.count))"), systemImage: "trash")
                }
            }
        }
    }

    private var highlightDuplicatesButton: some View {
        PreviewRibbonToggleButton(
            "square.on.square.dashed",
            isOn: !highlightedDuplicateCoords.isEmpty,
            accentColor: accentColor,
            help: loc.text(es: "Resaltar valores duplicados en columna o selección", en: "Highlight duplicate values in active column or selection")
        ) {
            toggleHighlightDuplicates()
        }
    }

    private var rowAndColumnButtons: some View {
        HStack(spacing: PreviewRibbonPalette.groupSpacing) {
            PreviewRibbonIconButton(
                "plus.rectangle.on.rectangle",
                accentColor: accentColor,
                help: loc.text(es: "Insertar fila debajo", en: "Insert Row Below")
            ) {
                insertRowAfterSelection()
            }
            PreviewRibbonIconButton(
                "doc.on.doc.fill",
                accentColor: accentColor,
                help: loc.text(es: "Duplicar fila seleccionada", en: "Duplicate Selected Row")
            ) {
                duplicateSelectedRow()
            }
            PreviewRibbonIconButton(
                "minus.rectangle",
                accentColor: accentColor,
                help: loc.text(es: "Eliminar fila seleccionada", en: "Delete Selected Row"),
                disabled: table.rows.count <= 1
            ) {
                deleteSelectedRow()
            }
            PreviewRibbonIconButton(
                "rectangle.split.2x1",
                accentColor: accentColor,
                help: loc.text(es: "Insertar columna a la derecha", en: "Insert Column Right")
            ) {
                insertColumnAfterSelection()
            }
            PreviewRibbonIconButton(
                "rectangle.badge.minus",
                accentColor: accentColor,
                help: loc.text(es: "Eliminar columna seleccionada", en: "Delete Selected Column"),
                disabled: table.columnCount <= 1
            ) {
                deleteSelectedColumn()
            }
            PreviewRibbonIconButton(
                "pencil.line",
                accentColor: accentColor,
                help: loc.text(es: "Renombrar encabezado de columna", en: "Rename Column Header")
            ) {
                openRenameHeaderPopover()
            }
        }
    }

    private var autoSumMenuControl: some View {
        PreviewRibbonMenu(
            "Σ",
            systemName: "sum",
            accentColor: accentColor,
            help: loc.text(es: "Fórmulas rápidas de columna y relleno de serie", en: "Quick column formulas & series fill")
        ) {
            if effectiveEditingEnabled {
                Section(loc.text(es: "Insertar fórmula al final de la columna", en: "Insert Formula Below Column")) {
                    Button(loc.text(es: "Suma (SUM)", en: "Sum (SUM)")) { insertColumnFormula("SUM") }
                    Button(loc.text(es: "Promedio (AVERAGE)", en: "Average (AVERAGE)")) { insertColumnFormula("AVERAGE") }
                    Button(loc.text(es: "Mínimo (MIN)", en: "Minimum (MIN)")) { insertColumnFormula("MIN") }
                    Button(loc.text(es: "Máximo (MAX)", en: "Maximum (MAX)")) { insertColumnFormula("MAX") }
                    Button(loc.text(es: "Conteo numérico (COUNT)", en: "Numeric Count (COUNT)")) { insertColumnFormula("COUNT") }
                }
                Divider()
                Button {
                    performSeriesFillDown()
                } label: {
                    Label(loc.text(es: "Rellenar serie / copiar hacia abajo (⌘D)", en: "Series Fill / Copy Down (⌘D)"), systemImage: "arrow.down.doc")
                }
                Divider()
            }
            Button {
                isStatsPopoverPresented = true
            } label: {
                Label(loc.text(es: "Ver estadísticas avanzadas…", en: "View Advanced Statistics…"), systemImage: "chart.bar.doc.horizontal")
            }
        }
    }

    private var sortAndFilterButtons: some View {
        HStack(spacing: PreviewRibbonPalette.groupSpacing) {
            PreviewRibbonIconButton(
                "arrow.up.arrow.down",
                active: sortColumn == (selectedCell?.col ?? 0) && sortDirection == .ascending,
                accentColor: accentColor,
                help: loc.text(es: "Ordenar columna activa A → Z", en: "Sort Active Column A → Z")
            ) {
                sortByColumn(selectedCell?.col ?? 0, direction: .ascending)
            }
            PreviewRibbonIconButton(
                "arrow.down.to.line",
                active: sortColumn == (selectedCell?.col ?? 0) && sortDirection == .descending,
                accentColor: accentColor,
                help: loc.text(es: "Ordenar columna activa Z → A", en: "Sort Active Column Z → A")
            ) {
                sortByColumn(selectedCell?.col ?? 0, direction: .descending)
            }
            PreviewRibbonIconButton(
                "line.3.horizontal.decrease.circle",
                active: !columnFilters.isEmpty,
                accentColor: accentColor,
                help: loc.text(es: "Auto-Filtro por valores únicos de columna", en: "Column Auto-Filter by unique values")
            ) {
                openAutoFilterForActiveColumn()
            }
            PreviewRibbonIconButton(
                "arrow.left.and.right.text.vertical",
                accentColor: accentColor,
                help: loc.text(es: "Auto-ajustar ancho de columnas", en: "Auto-Fit Column Widths")
            ) {
                autoFitColumns(initial: false)
                showLocalToast(loc.text(es: "Columnas auto-ajustadas", en: "Columns auto-fitted"))
            }
        }
    }

    private var freezePanesMenuControl: some View {
        let isFrozen = table.frozenRows > 0 || table.frozenColumns > 0 || firstRowIsHeader
        return PreviewRibbonMenu(
            loc.text(es: "Inmovilizar", en: "Freeze"),
            systemName: "pin.fill",
            active: isFrozen,
            accentColor: accentColor,
            help: loc.text(es: "Inmovilizar paneles (Fila superior, Primera columna, Celda activa)", en: "Freeze Panes (Top Row, First Column, At Active Cell)")
        ) {
            Button {
                setFreezePanes(rows: 1, cols: 0)
            } label: {
                Label(loc.text(es: "Inmovilizar fila superior", en: "Freeze Top Row"), systemImage: "rectangle.topthird.inset.filled")
            }
            Button {
                setFreezePanes(rows: 0, cols: 1)
            } label: {
                Label(loc.text(es: "Inmovilizar primera columna", en: "Freeze First Column"), systemImage: "rectangle.leadingthird.inset.filled")
            }
            Button {
                let r = max(0, (selectedCell?.row ?? 0) - dataStartRowIndex)
                let c = max(0, selectedCell?.col ?? 0)
                setFreezePanes(rows: max(1, r), cols: c)
            } label: {
                Label(loc.text(es: "Inmovilizar hasta celda activa (\(activeCellLabel))", en: "Freeze Panes at Active Cell (\(activeCellLabel))"), systemImage: "rectangle.split.2x2")
            }
            Divider()
            Button {
                firstRowIsHeader.toggle()
            } label: {
                HStack {
                    Text(loc.text(es: "Usar fila 1 como encabezado de columnas", en: "Use Row 1 as Column Headers"))
                    if firstRowIsHeader { Image(systemName: "checkmark") }
                }
            }
            if table.frozenRows > 0 || table.frozenColumns > 0 {
                Divider()
                Button {
                    setFreezePanes(rows: 0, cols: 0)
                } label: {
                    Label(loc.text(es: "Desinmovilizar paneles", en: "Unfreeze Panes"), systemImage: "pin.slash")
                }
            }
        }
    }

    private var hyperlinkButton: some View {
        let hasLink = selectedCell.flatMap { table.hyperlinks[$0] } != nil
        return PreviewRibbonIconButton(
            "link",
            active: hasLink,
            accentColor: accentColor,
            help: loc.text(es: "Insertar o editar hipervínculo en celda (⌘K)", en: "Insert or edit cell hyperlink (⌘K)")
        ) {
            openHyperlinkPopover()
        }
    }

    private var noteButton: some View {
        let hasNote = selectedCell.flatMap { table.notes[$0] } != nil
        return PreviewRibbonIconButton(
            "plus.bubble",
            active: hasNote,
            accentColor: accentColor,
            help: loc.text(es: "Agregar o editar nota/comentario de celda", en: "Add or edit cell note/comment")
        ) {
            openNotePopover()
        }
    }

    private var protectSheetButton: some View {
        PreviewRibbonToggleButton(
            table.isProtected ? "lock.fill" : "lock.open",
            isOn: table.isProtected,
            accentColor: accentColor,
            help: table.isProtected
                ? loc.text(es: "Desproteger hoja para volver a editar", en: "Unprotect sheet to allow editing")
                : loc.text(es: "Proteger / bloquear hoja contra edición accidental", en: "Protect / lock sheet against accidental edits"),
            disabled: !isEditingEnabled
        ) {
            toggleProtectSheet()
        }
    }

    private var showFormulasButton: some View {
        PreviewRibbonToggleButton(
            character: "fx",
            italic: true,
            isOn: showFormulasMode,
            accentColor: accentColor,
            help: loc.text(es: "Mostrar fórmulas en lugar de resultados (Ctrl+`)", en: "Show formulas instead of values (Ctrl+`)")
        ) {
            toggleShowFormulasMode()
        }
    }

    private var gridVisualToggleButtons: some View {
        HStack(spacing: PreviewRibbonPalette.groupSpacing) {
            PreviewRibbonToggleButton(
                "grid",
                isOn: $showGridlines,
                accentColor: accentColor,
                help: loc.text(es: "Mostrar u ocultar líneas de cuadrícula", en: "Toggle gridlines")
            )
            PreviewRibbonToggleButton(
                "line.3.horizontal",
                isOn: $showZebraStriping,
                accentColor: accentColor,
                help: loc.text(es: "Alternar color de filas (Zebra)", en: "Toggle zebra striping")
            )
            if !showFormattingControls {
                wrapTextToggleButton
            }
        }
    }

    @ViewBuilder
    private var csvSpecificControls: some View {
        PreviewRibbonMenu(
            "\(loc.text(es: "Sep:", en: "Sep:")) \(csvDelimiterOption == .auto ? (detectedDelimiterLabel ?? "Auto") : csvDelimiterOption.displaySymbol)",
            systemName: "line.3.horizontal.decrease",
            accentColor: accentColor,
            help: loc.text(es: "Cambiar separador / delimitador CSV", en: "Switch CSV delimiter")
        ) {
            ForEach(CSVDelimiterOption.allCases) { opt in
                Button {
                    csvDelimiterOption = opt
                    onReloadCSVDelimiter?(opt)
                } label: {
                    HStack {
                        Text(opt.localizedTitle(using: loc))
                        if csvDelimiterOption == opt {
                            Image(systemName: "checkmark")
                        }
                    }
                }
            }
        }

        PreviewRibbonToggleButton(
            "quote.closing",
            title: loc.text(es: "Comillas", en: "Quote"),
            isOn: $csvAlwaysQuote,
            accentColor: accentColor,
            help: loc.text(es: "Encerrar todos los campos entre comillas al guardar CSV", en: "Quote all fields when saving CSV")
        )
    }

    private var moreToolsMenu: some View {
        PreviewMoreToolsMenu(
            help: loc.text(es: "Más herramientas de hoja, análisis, limpieza y exportación", en: "More spreadsheet, analysis, cleanup & export tools")
        ) {
            if effectiveEditingEnabled {
                Section(loc.text(es: "Filas y Columnas", en: "Rows & Columns")) {
                    Button { insertRowAboveSelection() } label: {
                        Label(loc.text(es: "Insertar fila arriba", en: "Insert Row Above"), systemImage: "arrow.up.to.line")
                    }
                    Button { insertRowAfterSelection() } label: {
                        Label(loc.text(es: "Insertar fila debajo", en: "Insert Row Below"), systemImage: "arrow.down.to.line")
                    }
                    Button { duplicateSelectedRow() } label: {
                        Label(loc.text(es: "Duplicar fila seleccionada", en: "Duplicate Selected Row"), systemImage: "doc.on.doc")
                    }
                    Button { deleteSelectedRow() } label: {
                        Label(loc.text(es: "Eliminar fila seleccionada", en: "Delete Selected Row"), systemImage: "minus.rectangle")
                    }
                    .disabled(table.rows.count <= 1)

                    Divider()

                    Button { insertColumnBeforeSelection() } label: {
                        Label(loc.text(es: "Insertar columna a la izquierda", en: "Insert Column Left"), systemImage: "arrow.left.to.line")
                    }
                    Button { insertColumnAfterSelection() } label: {
                        Label(loc.text(es: "Insertar columna a la derecha", en: "Insert Column Right"), systemImage: "arrow.right.to.line")
                    }
                    Button { openRenameHeaderPopover() } label: {
                        Label(loc.text(es: "Renombrar encabezado de columna…", en: "Rename Column Header…"), systemImage: "pencil")
                    }
                    Button { deleteSelectedColumn() } label: {
                        Label(loc.text(es: "Eliminar columna seleccionada", en: "Delete Selected Column"), systemImage: "rectangle.badge.minus")
                    }
                    .disabled(table.columnCount <= 1)

                    Button { autoFitColumns(initial: false) } label: {
                        Label(loc.text(es: "Auto-ajustar anchos de columna", en: "Auto-Fit Column Widths"), systemImage: "arrow.left.and.right")
                    }
                }

                Section(loc.text(es: "Datos, Limpieza y Transformación", en: "Data, Cleanup & Transform")) {
                    Button { performSeriesFillDown() } label: {
                        Label(loc.text(es: "Rellenar serie / copiar hacia abajo (⌘D)", en: "Series Fill / Copy Down (⌘D)"), systemImage: "arrow.down.doc")
                    }
                    Button { isSplitColumnsPopoverPresented = true } label: {
                        Label(loc.text(es: "Texto en columnas…", en: "Split Text to Columns…"), systemImage: "rectangle.split.3x1")
                    }
                    Button { performTrimWhitespace() } label: {
                        Label(loc.text(es: "Recortar espacios sobrantes (Trim)", en: "Trim Whitespace (All Cells)"), systemImage: "scissors")
                    }
                    Button { performRemoveDuplicates() } label: {
                        Label(loc.text(es: "Eliminar filas duplicadas", en: "Remove Duplicate Rows"), systemImage: "line.3.horizontal.decrease.circle")
                    }
                    Button { isFillEmptyPresented = true } label: {
                        Label(loc.text(es: "Rellenar celdas vacías…", en: "Fill Empty Cells…"), systemImage: "square.grid.2x2")
                    }
                    Button { performTranspose() } label: {
                        Label(loc.text(es: "Transponer tabla (Filas ↔ Columnas)", en: "Transpose Table (Rows ↔ Cols)"), systemImage: "arrow.triangle.2.circlepath")
                    }
                    if showFormattingControls {
                        Divider()
                        Button { toggleFormatPainter() } label: {
                            Label(loc.text(es: "Copiar formato (Format Painter)", en: "Format Painter"), systemImage: "paintbrush.pointed")
                        }
                        Button { toggleMergeSelectedCells() } label: {
                            Label(
                                isSelectionCurrentlyMerged
                                    ? loc.text(es: "Descombinar celdas", en: "Unmerge Cells")
                                    : loc.text(es: "Combinar celdas seleccionadas", en: "Merge Selected Cells"),
                                systemImage: "rectangle.arrowtriangle.2.inward"
                            )
                        }
                        Button { clearFormattingOnSelection() } label: {
                            Label(loc.text(es: "Limpiar formato de selección", en: "Clear Selection Formatting"), systemImage: "eraser")
                        }
                    }
                }

                Section(loc.text(es: "Insertar y Anotar", en: "Insert & Annotate")) {
                    Button { openHyperlinkPopover() } label: {
                        Label(loc.text(es: "Hipervínculo en celda… (⌘K)", en: "Cell Hyperlink… (⌘K)"), systemImage: "link")
                    }
                    Button { openNotePopover() } label: {
                        Label(loc.text(es: "Nota / Comentario de celda…", en: "Cell Note / Comment…"), systemImage: "note.text")
                    }
                    Button("SUM") { insertColumnFormula("SUM") }
                    Button("AVERAGE") { insertColumnFormula("AVERAGE") }
                    Button("MIN") { insertColumnFormula("MIN") }
                    Button("MAX") { insertColumnFormula("MAX") }
                    Button("COUNT") { insertColumnFormula("COUNT") }
                }
            }

            Section(loc.text(es: "Análisis, Filtros y Vista", en: "Analysis, Filters & View")) {
                Button { isChartPopoverPresented = true } label: {
                    Label(loc.text(es: "Gráfico rápido (Barras / Línea / Circular)…", en: "Quick Chart (Bar / Line / Pie)…"), systemImage: "chart.bar.xaxis")
                }
                Button { isStatsPopoverPresented = true } label: {
                    Label(loc.text(es: "Estadísticas avanzadas (Mediana, Desv. Est.)…", en: "Advanced Statistics (Median, StdDev)…"), systemImage: "chart.bar.doc.horizontal")
                }
                Button { openAutoFilterForActiveColumn() } label: {
                    Label(loc.text(es: "Auto-Filtro por columna…", en: "Column Auto-Filter…"), systemImage: "line.3.horizontal.decrease.circle")
                }
                Button { toggleHighlightDuplicates() } label: {
                    Label(
                        highlightedDuplicateCoords.isEmpty
                            ? loc.text(es: "Resaltar valores duplicados", en: "Highlight Duplicate Values")
                            : loc.text(es: "Quitar resaltado de duplicados", en: "Clear Duplicate Highlights"),
                        systemImage: "square.on.square.dashed"
                    )
                }
                Divider()
                Button { sortByColumn(selectedCell?.col ?? 0, direction: .ascending) } label: {
                    Label(loc.text(es: "Ordenar columna A → Z", en: "Sort Column A → Z"), systemImage: "arrow.up")
                }
                Button { sortByColumn(selectedCell?.col ?? 0, direction: .descending) } label: {
                    Label(loc.text(es: "Ordenar columna Z → A", en: "Sort Column Z → A"), systemImage: "arrow.down")
                }
                Button { toggleShowFormulasMode() } label: {
                    Label(
                        showFormulasMode
                            ? loc.text(es: "Ver valores calculados", en: "Show Calculated Values")
                            : loc.text(es: "Mostrar fórmulas (Ctrl+`)", en: "Show Formulas (Ctrl+`)"),
                        systemImage: "function"
                    )
                }
                if isEditingEnabled {
                    Button { toggleProtectSheet() } label: {
                        Label(
                            table.isProtected
                                ? loc.text(es: "Desproteger hoja", en: "Unprotect Sheet")
                                : loc.text(es: "Proteger / bloquear hoja", en: "Protect / Lock Sheet"),
                            systemImage: table.isProtected ? "lock.open" : "lock.fill"
                        )
                    }
                }
                Button { showGridlines.toggle() } label: {
                    Label(
                        showGridlines
                            ? loc.text(es: "Ocultar cuadrícula", en: "Hide Gridlines")
                            : loc.text(es: "Mostrar cuadrícula", en: "Show Gridlines"),
                        systemImage: "grid"
                    )
                }
                Button { showZebraStriping.toggle() } label: {
                    Label(
                        showZebraStriping
                            ? loc.text(es: "Desactivar bandas Zebra", en: "Disable Zebra Striping")
                            : loc.text(es: "Activar bandas Zebra", en: "Enable Zebra Striping"),
                        systemImage: "line.3.horizontal"
                    )
                }
            }

            Section(loc.text(es: "Exportar e Imprimir", en: "Export & Print")) {
                Menu {
                    Button { exportSelectedRange(as: .csv) } label: {
                        Label(loc.text(es: "Rango seleccionado a CSV (.csv)…", en: "Selected Range as CSV (.csv)…"), systemImage: "tablecells")
                    }
                    Button { exportSelectedRange(as: .markdown) } label: {
                        Label(loc.text(es: "Rango seleccionado a Markdown (.md)…", en: "Selected Range as Markdown (.md)…"), systemImage: "doc.plaintext")
                    }
                    Button { exportSelectedRange(as: .json) } label: {
                        Label(loc.text(es: "Rango seleccionado a JSON (.json)…", en: "Selected Range as JSON (.json)…"), systemImage: "curlybraces")
                    }
                    Button { exportSelectedRangeAsPNGFile() } label: {
                        Label(loc.text(es: "Rango seleccionado a Imagen PNG (.png)…", en: "Selected Range as PNG Image (.png)…"), systemImage: "photo")
                    }
                } label: {
                    Label(loc.text(es: "Exportar rango seleccionado…", en: "Export Selected Range…"), systemImage: "rectangle.dashed")
                }

                Button {
                    if let onExportCSV {
                        commitPendingEdits()
                        onExportCSV()
                    } else {
                        exportTable(as: .csv)
                    }
                } label: {
                    Label(loc.text(es: "Exportar como CSV (.csv)…", en: "Export as CSV (.csv)…"), systemImage: "tablecells")
                }
                Button { exportTable(as: .tsv) } label: {
                    Label(loc.text(es: "Exportar como TSV (.tsv)…", en: "Export as TSV (.tsv)…"), systemImage: "list.bullet.rectangle")
                }
                Button { exportTable(as: .json) } label: {
                    Label(loc.text(es: "Exportar como JSON (.json)…", en: "Export as JSON (.json)…"), systemImage: "curlybraces")
                }
                Button { exportTable(as: .markdown) } label: {
                    Label(loc.text(es: "Exportar como Markdown (.md)…", en: "Export as Markdown (.md)…"), systemImage: "doc.plaintext")
                }
                Button { exportTable(as: .html) } label: {
                    Label(loc.text(es: "Exportar como HTML (.html)…", en: "Export as HTML (.html)…"), systemImage: "chevron.left.forwardslash.chevron.right")
                }
                Button { exportTable(as: .pdf) } label: {
                    Label(loc.text(es: "Exportar como PDF (.pdf)…", en: "Export as PDF (.pdf)…"), systemImage: "doc.richtext")
                }

                Divider()

                Button { printCurrentTable() } label: {
                    Label(loc.text(es: "Imprimir (⌘P)…", en: "Print (⌘P)…"), systemImage: "printer")
                }
            }
        }
    }

    // MARK: - Barra Inline de Buscar y Reemplazar (⌘F · Siempre Clara)

    private var findAndReplaceBar: some View {
        let style = officePrefs.ribbonVisualStyle
        let matchStatusText: String = {
            if findQuery.isEmpty { return "" }
            if findMatches.isEmpty { return "0/0" }
            return "\(currentFindMatchIndex + 1)/\(findMatches.count)"
        }()

        return ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                HStack(spacing: 5) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(PreviewRibbonPalette.secondaryInkColor(for: style))
                    TextField(loc.text(es: "Buscar en celdas…", en: "Find in cells…"), text: $findQuery)
                        .textFieldStyle(.plain)
                        .font(.system(size: 12))
                        .foregroundStyle(PreviewRibbonPalette.inkColor(for: style))
                        .frame(width: 150)
                        .focused($isFindFieldFocused)
                        .onSubmit {
                            navigateFindMatch(delta: 1)
                        }
                    if !matchStatusText.isEmpty {
                        Text(matchStatusText)
                            .font(.system(size: 10.5, weight: .medium).monospacedDigit())
                            .foregroundStyle(findMatches.isEmpty ? Color.orange : PreviewRibbonPalette.secondaryInkColor(for: style))
                    }
                    if !findQuery.isEmpty {
                        Button {
                            findQuery = ""
                            findMatches = []
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .font(.system(size: 11.5))
                                .foregroundStyle(PreviewRibbonPalette.secondaryInkColor(for: style))
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 8)
                .frame(height: PreviewRibbonPalette.controlHeight)
                .background(Color.white, in: RoundedRectangle(cornerRadius: PreviewRibbonPalette.inputCornerRadius(for: style), style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: PreviewRibbonPalette.inputCornerRadius(for: style), style: .continuous).strokeBorder(PreviewRibbonPalette.inputBorder(for: style, hovered: false), lineWidth: 0.75))

                PreviewRibbonIconButton(
                    "chevron.up",
                    accentColor: accentColor,
                    help: loc.text(es: "Coincidencia anterior", en: "Previous match"),
                    disabled: findMatches.isEmpty
                ) {
                    navigateFindMatch(delta: -1)
                }
                PreviewRibbonIconButton(
                    "chevron.down",
                    accentColor: accentColor,
                    help: loc.text(es: "Siguiente coincidencia", en: "Next match"),
                    disabled: findMatches.isEmpty
                ) {
                    navigateFindMatch(delta: 1)
                }

                PreviewRibbonToggleButton(
                    character: "Aa",
                    isOn: findCaseSensitive,
                    accentColor: accentColor,
                    help: loc.text(es: "Distinguir mayúsculas y minúsculas", en: "Match case")
                ) {
                    findCaseSensitive.toggle()
                }

                if effectiveEditingEnabled {
                    PreviewRibbonDivider(height: 14)

                    TextField(loc.text(es: "Reemplazar con…", en: "Replace with…"), text: $replaceQuery)
                        .textFieldStyle(.plain)
                        .font(.system(size: 12))
                        .foregroundStyle(PreviewRibbonPalette.inkColor(for: style))
                        .padding(.horizontal, 8)
                        .frame(width: 145, height: PreviewRibbonPalette.controlHeight)
                        .background(Color.white, in: RoundedRectangle(cornerRadius: PreviewRibbonPalette.inputCornerRadius(for: style), style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: PreviewRibbonPalette.inputCornerRadius(for: style), style: .continuous).strokeBorder(PreviewRibbonPalette.inputBorder(for: style, hovered: false), lineWidth: 0.75))

                    PreviewRibbonPillButton(
                        loc.text(es: "Reemplazar", en: "Replace"),
                        variant: .standard,
                        accentColor: accentColor,
                        disabled: findMatches.isEmpty
                    ) {
                        replaceCurrentMatch()
                    }

                    PreviewRibbonPillButton(
                        loc.text(es: "Reemplazar todo", en: "Replace All"),
                        variant: .standard,
                        accentColor: accentColor,
                        disabled: findMatches.isEmpty
                    ) {
                        replaceAllMatches()
                    }
                }

                PreviewRibbonIconButton(
                    "xmark",
                    accentColor: accentColor,
                    help: loc.text(es: "Cerrar buscar y reemplazar", en: "Close Find & Replace")
                ) {
                    isFindReplaceVisible = false
                }
            }
            .padding(.horizontal, PreviewRibbonPalette.rowHorizontalPadding)
            .padding(.vertical, 5)
        }
        .background(PreviewRibbonPalette.outerBackground(for: style))
        .environment(\.colorScheme, .light)
    }

    // MARK: - Barra de Fórmula (fx) + Filtro Rápido de Filas (Siempre Clara Estilo Office / Google Sheets)

    private var formulaAndFilterStripBar: some View {
        let style = officePrefs.ribbonVisualStyle
        let primaryBlue = PreviewRibbonPalette.primaryAccent(for: style)
        let barBg = style == .googleDrive
            ? Color.white
            : PreviewRibbonPalette.officePearlSurface

        return HStack(spacing: 8) {
            if effectiveEditingEnabled {
                SpreadsheetFormulaBarField(
                    cellLabel: activeCellLabel,
                    externalText: activeCellEditableText,
                    hasSelection: selectedCell != nil,
                    accentColor: primaryBlue,
                    placeholder: loc.text(es: "Valor o fórmula (ej. =SUM(B2:B20))…", en: "Cell value or formula (e.g. =SUM(B2:B20))…"),
                    applyTitle: loc.text(es: "Aplicar", en: "Apply"),
                    onCommit: { newValue in
                        applyFormulaBarEdit(newValue)
                    }
                )
            } else {
                Text(activeCellLabel)
                    .font(.system(size: 11.5, weight: .bold, design: .monospaced))
                    .foregroundStyle(primaryBlue)
                    .frame(minWidth: 52, minHeight: PreviewRibbonPalette.controlHeight, maxHeight: PreviewRibbonPalette.controlHeight)
                    .padding(.horizontal, 8)
                    .background(primaryBlue.opacity(0.11), in: RoundedRectangle(cornerRadius: PreviewRibbonPalette.inputCornerRadius(for: style), style: .continuous))

                if table.isProtected {
                    HStack(spacing: 4) {
                        Image(systemName: "lock.fill")
                            .font(.system(size: 10, weight: .semibold))
                        Text(loc.text(es: "Hoja protegida", en: "Sheet Protected"))
                            .font(.system(size: 10.5, weight: .semibold))
                    }
                    .foregroundStyle(Color(red: 0.72, green: 0.36, blue: 0.0))
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(Color.orange.opacity(0.15), in: Capsule())
                }

                Text(activeCellEditableText)
                    .font(.system(size: 12))
                    .foregroundStyle(PreviewRibbonPalette.inkColor(for: style))
                    .lineLimit(1)
                    .truncationMode(.tail)

                Spacer(minLength: 8)
            }

            // Chips de estado activos (Copiar formato / Fórmulas / Auto-Filtros)
            if formatPainterStyle != nil {
                Button {
                    formatPainterStyle = nil
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "paintbrush.pointed.fill")
                            .font(.system(size: 10))
                        Text(loc.text(es: "Pintar formato", en: "Format Painter"))
                            .font(.system(size: 10.5, weight: .semibold))
                        Image(systemName: "xmark")
                            .font(.system(size: 8.5, weight: .bold))
                    }
                    .foregroundStyle(primaryBlue)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(primaryBlue.opacity(0.13), in: Capsule())
                }
                .buttonStyle(.plain)
            }

            if showFormulasMode {
                Button {
                    toggleShowFormulasMode()
                } label: {
                    HStack(spacing: 3) {
                        Text("fx")
                            .font(.system(size: 10.5, weight: .bold, design: .serif)).italic()
                        Text(loc.text(es: "Fórmulas", en: "Formulas"))
                            .font(.system(size: 10.5, weight: .semibold))
                    }
                    .foregroundStyle(primaryBlue)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(primaryBlue.opacity(0.13), in: Capsule())
                }
                .buttonStyle(.plain)
            }

            if !columnFilters.isEmpty {
                Button {
                    columnFilters = [:]
                    rebuildFilteredRows(immediate: true)
                    showLocalToast(loc.text(es: "Filtros de columna limpiados", en: "Column filters cleared"))
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "line.3.horizontal.decrease.circle.fill")
                            .font(.system(size: 10.5))
                        Text(loc.text(es: "\(columnFilters.count) filtro(s)", en: "\(columnFilters.count) filter(s)"))
                            .font(.system(size: 10.5, weight: .semibold))
                        Image(systemName: "xmark")
                            .font(.system(size: 8.5, weight: .bold))
                    }
                    .foregroundStyle(Color(red: 0.06, green: 0.48, blue: 0.25))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(Color.green.opacity(0.14), in: Capsule())
                }
                .buttonStyle(.plain)
            }

            PreviewRibbonDivider(height: 16)

            // Filtro rápido en vivo siempre accesible sin saturar la Fila 1
            PreviewRibbonSearchField(
                text: $searchQuery,
                placeholder: loc.text(es: "Filtrar filas…", en: "Filter rows…"),
                matchStatus: (searchQuery.isEmpty && columnFilters.isEmpty) ? nil : "\(cachedVisibleRowIndices.count)",
                width: 140
            )
        }
        .padding(.horizontal, PreviewRibbonPalette.rowHorizontalPadding)
        .padding(.vertical, 5)
        .background(barBg)
        .environment(\.colorScheme, .light)
    }

    // MARK: - Grilla Nativa AppKit (`NSTableView`) de Alto Rendimiento (120 FPS)

    private var spreadsheetGrid: some View {
        ZStack {
            NativeSpreadsheetGridView(
                table: table,
                visibleRowIndices: cachedVisibleRowIndices,
                displayColumnCount: virtualColumnCount,
                firstRowIsHeader: firstRowIsHeader,
                isEditingEnabled: effectiveEditingEnabled,
                wrapText: wrapText,
                fontFamily: gridFontFamily,
                fontFamilyName: gridFontFamilyName,
                fontSize: gridFontSize,
                zoomPercent: zoomPercent,
                showGridlines: showGridlines,
                showZebraStriping: showZebraStriping,
                showFormulas: showFormulasMode,
                conditionalOverlays: cachedConditionalOverlays,
                highlightedDuplicates: highlightedDuplicateCoords,
                isFormatPainterActive: formatPainterStyle != nil,
                sortColumn: sortColumn,
                sortDirection: sortDirection,
                selectedCell: selectedCell,
                selectedRange: selectedRange,
                selectedDisplayRect: selectedDisplayRect,
                columnWidths: columnWidths,
                dataVersion: dataVersion,
                selectionVersion: selectionVersion,
                columnWidthVersion: columnWidthVersion,
                scrollToSelectionVersion: scrollToSelectionVersion,
                onSelectCell: { coord, mods in
                    handleCellClick(coord, modifiers: mods)
                },
                onSelectDisplayRange: { rect, anchor, isFinal in
                    handleDisplayRangeSelection(rect, anchor: anchor, isFinal: isFinal)
                },
                onSelectRow: { rowIdx in
                    selectEntireRow(rowIdx)
                },
                onSelectAll: {
                    selectAllDataCells()
                },
                onCommitCellEdit: { coord, newText in
                    commitCellEdit(at: coord, newValue: newText)
                },
                onClearSelectedCells: {
                    clearSelectedCells()
                },
                onSortColumn: { colIdx in
                    let nextDir: SpreadsheetSortDirection = (sortColumn == colIdx && sortDirection == .ascending) ? .descending : .ascending
                    sortByColumn(colIdx, direction: nextDir)
                },
                onColumnResized: { colIdx, newWidth in
                    columnWidths[colIdx] = newWidth
                },
                onOpenHyperlink: { rawURL in
                    openCellHyperlink(rawURL)
                },
                onContextAction: { action in
                    handleGridContextAction(action)
                }
            )

            if cachedVisibleRowIndices.isEmpty && (!searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || !columnFilters.isEmpty) {
                Text(loc.text(es: "No hay filas que coincidan con el filtro.", en: "No rows match the current filter."))
                    .font(.system(size: 12.5))
                    .foregroundStyle(Color(red: 0x37 / 255.0, green: 0x41 / 255.0, blue: 0x51 / 255.0))
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .background(Color(red: 0xF3 / 255.0, green: 0xF4 / 255.0, blue: 0xF6 / 255.0), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(Color(red: 0xD1 / 255.0, green: 0xD5 / 255.0, blue: 0xDB / 255.0), lineWidth: 0.75))
            }
        }
        .background(Color.white)
    }

    // MARK: - Barra Inferior de Estado Unificada (`PreviewStatusFooterBar`)

    private var unifiedFooterBar: some View {
        let stats = cachedSelectionStats
        let visibleCount = cachedVisibleRowIndices.count
        let totalDataRows = max(0, table.rows.count - dataStartRowIndex)

        var parts: [String] = []
        if !searchQuery.isEmpty || !columnFilters.isEmpty {
            parts.append(loc.text(
                es: "\(visibleCount)/\(totalDataRows) filas × \(table.columnCount) cols",
                en: "\(visibleCount)/\(totalDataRows) rows × \(table.columnCount) cols"
            ))
        } else {
            parts.append(loc.text(
                es: "\(totalDataRows) filas × \(table.columnCount) cols",
                en: "\(totalDataRows) rows × \(table.columnCount) cols"
            ))
        }

        parts.append(activeCellLabel)

        if stats.totalSelected > 1 || stats.numericCount > 0 {
            parts.append("\(loc.text(es: "Conteo", en: "Count")): \(stats.nonEmptyCount)")
            if stats.numericCount > 0 {
                parts.append("\(loc.text(es: "Suma", en: "Sum")): \(formatStatNumber(stats.sum))")
                parts.append("\(loc.text(es: "Prom", en: "Avg")): \(formatStatNumber(stats.average))")
                if stats.numericCount > 1 {
                    parts.append("\(loc.text(es: "Mín", en: "Min")): \(formatStatNumber(stats.min))")
                    parts.append("\(loc.text(es: "Máx", en: "Max")): \(formatStatNumber(stats.max))")
                }
            }
        }

        if isCSVMode, let detectedDelimiterLabel {
            parts.append("\(loc.text(es: "Sep", en: "Sep")): \(detectedDelimiterLabel)")
        }
        if let encodingLabel {
            parts.append(encodingLabel)
        }

        return PreviewStatusFooterBar(
            statsText: parts.joined(separator: "  ·  "),
            statusMessage: localToast ?? statusToast,
            isError: localToast != nil ? localToastIsError : false,
            badgeText: effectiveBadgeText,
            badgeColor: accentColor,
            zoomPercent: zoomPercent,
            onZoomOut: { adjustZoom(by: -25) },
            onZoomIn: { adjustZoom(by: 25) },
            onSelectZoom: { setZoom($0) },
            onZoomFit: { setZoom(100) }
        ) {
            if hasUnsavedChanges {
                HStack(spacing: 4) {
                    Circle()
                        .fill(PreviewRibbonPalette.dirtyIndicatorColor)
                        .frame(width: 6, height: 6)
                    Text(loc.text(es: "Sin guardar", en: "Unsaved"))
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(.orange)
                }
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(Color.orange.opacity(0.11), in: Capsule())
            }
        }
    }

    // MARK: - Popovers (Renombrar Encabezado, Rellenar Vacíos, Estadísticas)

    private var renameHeaderPopoverContent: some View {
        let colIdx = selectedCell?.col ?? 0
        let colLetter = SpreadsheetTableData.excelColumnName(for: colIdx)
        return VStack(alignment: .leading, spacing: 10) {
            Text(loc.text(es: "Renombrar columna \(colLetter)", en: "Rename Column \(colLetter)"))
                .font(.system(size: 12, weight: .semibold))

            TextField(loc.text(es: "Nombre del encabezado…", en: "Column header name…"), text: $renameHeaderDraft)
                .textFieldStyle(.roundedBorder)
                .frame(width: 220)
                .onSubmit { commitRenameHeader() }

            HStack {
                Spacer()
                Button(loc.text(es: "Cancelar", en: "Cancel")) {
                    isRenameHeaderPresented = false
                }
                .buttonStyle(.bordered)
                .controlSize(.small)

                Button(loc.text(es: "Aplicar", en: "Apply")) {
                    commitRenameHeader()
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
            }
        }
        .padding(12)
    }

    private var fillEmptyCellsPopoverContent: some View {
        let scopeText = selectedRange.count > 1
            ? loc.text(es: "En las \(selectedRange.count) celdas seleccionadas", en: "In the \(selectedRange.count) selected cells")
            : loc.text(es: "En todas las celdas vacías de la tabla", en: "In all empty cells of the table")

        return VStack(alignment: .leading, spacing: 10) {
            Text(loc.text(es: "Rellenar celdas vacías", en: "Fill Empty Cells"))
                .font(.system(size: 12, weight: .semibold))
            Text(scopeText)
                .font(.system(size: 11))
                .foregroundStyle(.secondary)

            TextField(loc.text(es: "Valor (ej. 0, N/A, -)", en: "Value (e.g. 0, N/A, -)"), text: $fillEmptyDraft)
                .textFieldStyle(.roundedBorder)
                .frame(width: 220)
                .onSubmit { performFillEmptyCells() }

            HStack {
                Spacer()
                Button(loc.text(es: "Cancelar", en: "Cancel")) {
                    isFillEmptyPresented = false
                }
                .buttonStyle(.bordered)
                .controlSize(.small)

                Button(loc.text(es: "Rellenar", en: "Fill")) {
                    performFillEmptyCells()
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
            }
        }
        .padding(12)
    }

    private var sheetStatsPopoverContent: some View {
        let activeCol = selectedCell?.col ?? 0
        let colLetter = SpreadsheetTableData.excelColumnName(for: activeCol)
        let colHeader = (firstRowIsHeader && !table.rows.isEmpty && activeCol < table.rows[0].count && !table.rows[0][activeCol].isEmpty)
            ? "\(colLetter) · \(table.rows[0][activeCol])"
            : colLetter
        let colValues: [String] = (dataStartRowIndex..<table.rows.count).map { table.value(at: $0, col: activeCol) }
        let colStats = SpreadsheetTableData.computeAdvancedStats(for: colValues)

        let selCoords = activeTargetCoords()
        let selValues = selCoords.prefix(20_000).map { table.value(at: $0.row, col: $0.col) }
        let selStats = SpreadsheetTableData.computeAdvancedStats(for: selValues)

        let totalCells = table.rows.count * table.columnCount
        var nonEmptyTotal = 0
        for row in table.rows {
            for cell in row where !cell.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                nonEmptyTotal += 1
            }
        }

        return ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                Label(
                    loc.text(es: "Estadísticas de «\(table.sheetName)»", en: "Statistics for \"\(table.sheetName)\""),
                    systemImage: "chart.bar.doc.horizontal"
                )
                .font(.system(size: 12.5, weight: .semibold))

                Divider()

                VStack(alignment: .leading, spacing: 4) {
                    statRow(loc.text(es: "Filas totales", en: "Total Rows"), "\(table.rows.count)")
                    statRow(loc.text(es: "Columnas", en: "Columns"), "\(table.columnCount)")
                    statRow(loc.text(es: "Celdas con datos", en: "Non-Empty Cells"), "\(nonEmptyTotal) / \(totalCells)")
                    statRow(loc.text(es: "Fórmulas", en: "Formulas"), "\(table.formulas.count)")
                    if !table.mergedRanges.isEmpty {
                        statRow(loc.text(es: "Rangos combinados", en: "Merged Ranges"), "\(table.mergedRanges.count)")
                    }
                    if showFormattingControls {
                        statRow(loc.text(es: "Celdas con estilo", en: "Styled Cells"), "\(table.styles.count)")
                    }
                    if let encodingLabel {
                        statRow(loc.text(es: "Codificación", en: "Encoding"), encodingLabel)
                    }
                    if isCSVMode, let detectedDelimiterLabel {
                        statRow(loc.text(es: "Delimitador", en: "Delimiter"), detectedDelimiterLabel)
                    }
                }

                if selCoords.count > 1 {
                    Divider()
                    Text(loc.text(es: "Selección (\(activeCellLabel))", en: "Selection (\(activeCellLabel))"))
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(.secondary)
                    VStack(alignment: .leading, spacing: 4) {
                        statRow(loc.text(es: "Celdas / No vacías", en: "Cells / Non-Empty"), "\(selStats.totalSelected) / \(selStats.nonEmptyCount)")
                        statRow(loc.text(es: "Valores únicos", en: "Unique Values"), "\(selStats.uniqueCount)")
                        statRow(loc.text(es: "Valores numéricos", en: "Numeric Values"), "\(selStats.numericCount)")
                        if selStats.numericCount > 0 {
                            statRow(loc.text(es: "Suma (SUM)", en: "Sum (SUM)"), formatStatNumber(selStats.sum))
                            statRow(loc.text(es: "Promedio (AVG)", en: "Average (AVG)"), formatStatNumber(selStats.average))
                            statRow(loc.text(es: "Mediana", en: "Median"), formatStatNumber(selStats.median))
                            statRow(loc.text(es: "Desv. Estándar", en: "Std. Dev."), formatStatNumber(selStats.stdDev))
                            statRow(loc.text(es: "Mín / Máx", en: "Min / Max"), "\(formatStatNumber(selStats.min)) / \(formatStatNumber(selStats.max))")
                        }
                    }
                }

                Divider()

                Text(loc.text(es: "Columna activa: \(colHeader)", en: "Active Column: \(colHeader)"))
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(.secondary)

                VStack(alignment: .leading, spacing: 4) {
                    statRow(loc.text(es: "Valores no vacíos", en: "Non-Empty"), "\(colStats.nonEmptyCount)")
                    statRow(loc.text(es: "Valores únicos", en: "Unique Values"), "\(colStats.uniqueCount)")
                    statRow(loc.text(es: "Valores numéricos", en: "Numeric Values"), "\(colStats.numericCount)")
                    if colStats.numericCount > 0 {
                        statRow(loc.text(es: "Suma (SUM)", en: "Sum (SUM)"), formatStatNumber(colStats.sum))
                        statRow(loc.text(es: "Promedio (AVG)", en: "Average (AVG)"), formatStatNumber(colStats.average))
                        statRow(loc.text(es: "Mediana", en: "Median"), formatStatNumber(colStats.median))
                        statRow(loc.text(es: "Desv. Estándar", en: "Std. Dev."), formatStatNumber(colStats.stdDev))
                        statRow(loc.text(es: "Mínimo (MIN)", en: "Minimum (MIN)"), formatStatNumber(colStats.min))
                        statRow(loc.text(es: "Máximo (MAX)", en: "Maximum (MAX)"), formatStatNumber(colStats.max))
                    }
                }
            }
            .padding(14)
        }
        .frame(width: 285, height: 390)
        .environment(\.colorScheme, .light)
    }

    // MARK: - Popover Gráfico Rápido (Feature #11: Barras / Línea / Circular + Copiar PNG)

    private var quickChartPopoverContent: some View {
        let data = extractQuickChartData()
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label(loc.text(es: "Gráfico rápido", en: "Quick Chart"), systemImage: "chart.bar.xaxis")
                    .font(.system(size: 12.5, weight: .semibold))
                Spacer()
                Picker("", selection: $selectedChartKind) {
                    ForEach(SpreadsheetQuickChartKind.allCases) { kind in
                        Text(kind.localizedTitle(using: loc)).tag(kind)
                    }
                }
                .pickerStyle(.segmented)
                .frame(width: 195)
            }

            if data.isEmpty {
                VStack(spacing: 6) {
                    Image(systemName: "chart.bar.xaxis")
                        .font(.system(size: 26))
                        .foregroundStyle(.secondary)
                    Text(loc.text(
                        es: "Seleccioná un rango con números o hacé clic en una columna numérica.",
                        en: "Select a numeric range or click a column with numbers."
                    ))
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                }
                .frame(width: 340, height: 180)
            } else {
                SpreadsheetQuickChartCanvasView(kind: selectedChartKind, data: data)
                    .frame(width: 340, height: 210)
                    .background(Color.white, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(Color.black.opacity(0.1), lineWidth: 0.75))

                HStack {
                    Text(loc.text(es: "\(data.count) puntos graficados", en: "\(data.count) data points"))
                        .font(.system(size: 10.5))
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button {
                        copyQuickChartImage(kind: selectedChartKind, data: data)
                    } label: {
                        Label(loc.text(es: "Copiar imagen PNG", en: "Copy Chart Image"), systemImage: "photo.on.rectangle")
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
                }
            }
        }
        .padding(14)
        .environment(\.colorScheme, .light)
    }

    // MARK: - Popover Auto-Filtro de Columna por Valores Únicos (Feature #9)

    private var autoFilterPopoverContent: some View {
        let col = autoFilterColumn
        let colLetter = SpreadsheetTableData.excelColumnName(for: col)
        let headerName = (firstRowIsHeader && !table.rows.isEmpty && col < table.rows[0].count && !table.rows[0][col].isEmpty)
            ? "\(colLetter) · \(table.rows[0][col])"
            : colLetter
        let allUnique = uniqueValuesInColumn(col)
        let q = autoFilterSearch.trimmingCharacters(in: .whitespacesAndNewlines)
        let filteredUnique = q.isEmpty
            ? allUnique
            : allUnique.filter { $0.range(of: q, options: [.caseInsensitive, .diacriticInsensitive]) != nil }
        let activeSet = columnFilters[col]

        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                Label(loc.text(es: "Filtrar columna \(headerName)", en: "Filter Column \(headerName)"), systemImage: "line.3.horizontal.decrease.circle")
                    .font(.system(size: 12, weight: .semibold))
                Spacer()
                if activeSet != nil {
                    Button(loc.text(es: "Limpiar", en: "Clear")) {
                        columnFilters.removeValue(forKey: col)
                        rebuildFilteredRows(immediate: true)
                    }
                    .buttonStyle(.borderless)
                    .font(.system(size: 11, weight: .medium))
                }
            }

            TextField(loc.text(es: "Buscar valor…", en: "Search value…"), text: $autoFilterSearch)
                .textFieldStyle(.roundedBorder)
                .font(.system(size: 11.5))

            HStack(spacing: 8) {
                Button(loc.text(es: "Seleccionar todo", en: "Select All")) {
                    columnFilters.removeValue(forKey: col)
                    rebuildFilteredRows(immediate: true)
                }
                .buttonStyle(.bordered)
                .controlSize(.mini)

                Button(loc.text(es: "Deseleccionar todo", en: "Clear All")) {
                    columnFilters[col] = []
                    rebuildFilteredRows(immediate: true)
                }
                .buttonStyle(.bordered)
                .controlSize(.mini)

                Spacer()
                Text("\(allUnique.count)")
                    .font(.system(size: 10.5).monospacedDigit())
                    .foregroundStyle(.secondary)
            }

            ScrollView {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(filteredUnique, id: \.self) { val in
                        let isChecked = activeSet == nil || activeSet?.contains(val) == true
                        Button {
                            toggleAutoFilterValue(val, inColumn: col, allUnique: allUnique)
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: isChecked ? "checkmark.square.fill" : "square")
                                    .foregroundStyle(isChecked ? accentColor : .secondary)
                                    .font(.system(size: 12))
                                Text(val.isEmpty ? loc.text(es: "(Vacías)", en: "(Blanks)") : val)
                                    .font(.system(size: 11.5))
                                    .foregroundStyle(.primary)
                                    .lineLimit(1)
                                Spacer()
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.vertical, 2)
            }
            .frame(height: 190)

            HStack {
                Spacer()
                Button(loc.text(es: "Listo", en: "Done")) {
                    isAutoFilterPopoverPresented = false
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
            }
        }
        .padding(12)
        .frame(width: 255)
        .environment(\.colorScheme, .light)
    }

    // MARK: - Popover Texto en Columnas (Feature #13)

    private var splitColumnsPopoverContent: some View {
        let col = max(0, selectedCell?.col ?? 0)
        let colLetter = SpreadsheetTableData.excelColumnName(for: col)
        let activeDelim = splitDelimiterPreset == "custom" ? splitCustomDelimiter : splitDelimiterPreset
        let sampleRow = (dataStartRowIndex..<min(table.rows.count, dataStartRowIndex + 3))
            .map { table.value(at: $0, col: col) }
            .filter { !$0.isEmpty }
        let previewParts = sampleRow.first.map {
            activeDelim.isEmpty ? [$0] : $0.components(separatedBy: activeDelim).map { $0.trimmingCharacters(in: .whitespaces) }
        } ?? []

        return VStack(alignment: .leading, spacing: 10) {
            Label(loc.text(es: "Texto en columnas (Columna \(colLetter))", en: "Split Text to Columns (Column \(colLetter))"), systemImage: "rectangle.split.3x1")
                .font(.system(size: 12, weight: .semibold))

            Picker(loc.text(es: "Separador", en: "Delimiter"), selection: $splitDelimiterPreset) {
                Text(loc.text(es: "Coma (,)", en: "Comma (,)")).tag(",")
                Text(loc.text(es: "Punto y coma (;)", en: "Semicolon (;)")).tag(";")
                Text(loc.text(es: "Tabulación", en: "Tab")).tag("\t")
                Text(loc.text(es: "Espacio", en: "Space")).tag(" ")
                Text(loc.text(es: "Otro…", en: "Custom…")).tag("custom")
            }
            .pickerStyle(.menu)

            if splitDelimiterPreset == "custom" {
                TextField(loc.text(es: "Separador personalizado (ej. | o -)", en: "Custom delimiter (e.g. | or -)"), text: $splitCustomDelimiter)
                    .textFieldStyle(.roundedBorder)
            }

            if !previewParts.isEmpty {
                VStack(alignment: .leading, spacing: 3) {
                    Text(loc.text(es: "Vista previa (\(previewParts.count) columnas):", en: "Preview (\(previewParts.count) columns):"))
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(.secondary)
                    HStack(spacing: 4) {
                        ForEach(Array(previewParts.prefix(5).enumerated()), id: \.offset) { _, p in
                            Text(p.isEmpty ? "∅" : p)
                                .font(.system(size: 11))
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(Color.black.opacity(0.06), in: RoundedRectangle(cornerRadius: 4))
                                .lineLimit(1)
                        }
                    }
                }
            }

            HStack {
                Spacer()
                Button(loc.text(es: "Cancelar", en: "Cancel")) {
                    isSplitColumnsPopoverPresented = false
                }
                .buttonStyle(.bordered)
                .controlSize(.small)

                Button(loc.text(es: "Dividir", en: "Split")) {
                    performSplitTextToColumns()
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
                .disabled(activeDelim.isEmpty)
            }
        }
        .padding(12)
        .frame(width: 280)
        .environment(\.colorScheme, .light)
    }

    // MARK: - Popover Hipervínculo de Celda (Feature #15)

    private var hyperlinkPopoverContent: some View {
        let hasExisting = selectedCell.flatMap { table.hyperlinks[$0] } != nil
        return VStack(alignment: .leading, spacing: 10) {
            Label(loc.text(es: "Hipervínculo en \(activeCellLabel)", en: "Hyperlink in \(activeCellLabel)"), systemImage: "link")
                .font(.system(size: 12, weight: .semibold))

            TextField("https://ejemplo.com", text: $hyperlinkDraftURL)
                .textFieldStyle(.roundedBorder)
                .frame(width: 250)
                .onSubmit { commitHyperlinkEdit() }

            TextField(loc.text(es: "Texto visible (opcional)", en: "Display text (optional)"), text: $hyperlinkDraftLabel)
                .textFieldStyle(.roundedBorder)
                .frame(width: 250)
                .onSubmit { commitHyperlinkEdit() }

            HStack(spacing: 6) {
                if hasExisting, let coord = selectedCell, let existingURL = table.hyperlinks[coord] {
                    Button(loc.text(es: "Abrir", en: "Open")) {
                        openCellHyperlink(existingURL)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)

                    Button(role: .destructive) {
                        removeHyperlinkOnActiveCell()
                    } label: {
                        Text(loc.text(es: "Quitar", en: "Remove"))
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }
                Spacer()
                Button(loc.text(es: "Guardar", en: "Save")) {
                    commitHyperlinkEdit()
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
            }
        }
        .padding(12)
        .environment(\.colorScheme, .light)
    }

    // MARK: - Popover Nota / Comentario de Celda (Feature #16)

    private var notePopoverContent: some View {
        let hasExisting = selectedCell.flatMap { table.notes[$0] } != nil
        return VStack(alignment: .leading, spacing: 10) {
            Label(loc.text(es: "Nota en \(activeCellLabel)", en: "Note on \(activeCellLabel)"), systemImage: "note.text")
                .font(.system(size: 12, weight: .semibold))

            TextEditor(text: $noteDraftText)
                .font(.system(size: 12))
                .frame(width: 250, height: 95)
                .padding(4)
                .background(Color.white, in: RoundedRectangle(cornerRadius: 6))
                .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(Color.black.opacity(0.15), lineWidth: 0.75))

            HStack(spacing: 6) {
                if hasExisting {
                    Button(role: .destructive) {
                        removeNoteOnActiveCell()
                    } label: {
                        Text(loc.text(es: "Eliminar nota", en: "Delete Note"))
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }
                Spacer()
                Button(loc.text(es: "Cancelar", en: "Cancel")) {
                    isNotePopoverPresented = false
                }
                .buttonStyle(.bordered)
                .controlSize(.small)

                Button(loc.text(es: "Guardar", en: "Save")) {
                    commitNoteEdit()
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
            }
        }
        .padding(12)
        .environment(\.colorScheme, .light)
    }

    private func statRow(_ label: String, _ value: String) -> some View {
        HStack {
            Text(label)
                .font(.system(size: 11.5))
                .foregroundStyle(.secondary)
            Spacer()
            Text(value)
                .font(.system(size: 11.5, weight: .semibold).monospacedDigit())
        }
    }

    // MARK: - Inicialización, Filtros y Estadísticas

    private func initializeGridState() {
        let initialCoord = SpreadsheetCellCoord(row: dataStartRowIndex, col: 0)
        selectedCell = initialCoord
        selectionAnchor = initialCoord
        selectedRange = [initialCoord]
        sortColumn = nil
        formatPainterStyle = nil
        highlightedDuplicateCoords = []
        columnFilters = [:]
        showGridlines = table.showGridlines
        autoFitColumns(initial: true)
        rebuildConditionalOverlays()
        rebuildFilteredRows(immediate: true)
        selectedDisplayRect = cachedVisibleRowIndices.isEmpty
            ? nil
            : SpreadsheetDisplayRect(anchorRow: 0, anchorCol: 0, endRow: 0, endCol: 0)
        recomputeSelectionStats()
        dataVersion &+= 1
        selectionVersion &+= 1
    }

    private func rebuildConditionalOverlays() {
        cachedConditionalOverlays = table.evaluateConditionalOverlays(startRow: dataStartRowIndex)
    }

    private func rebuildFilteredRows(immediate: Bool) {
        searchDebounceTask?.cancel()
        let startRow = dataStartRowIndex
        let query = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        let activeColumnFilters = columnFilters

        if query.isEmpty && activeColumnFilters.isEmpty {
            let totalVisible = max(startRow + 1, virtualRowCount)
            cachedVisibleRowIndices = Array(startRow..<totalVisible)
            syncDisplayRectAfterRowChange()
            dataVersion &+= 1
            return
        }

        guard table.rows.count > startRow else {
            cachedVisibleRowIndices = []
            selectedDisplayRect = nil
            dataVersion &+= 1
            return
        }

        if immediate {
            cachedVisibleRowIndices = SpreadsheetRowFilterHelper.filterRowIndices(
                rows: table.rows,
                startRow: startRow,
                query: query,
                columnFilters: activeColumnFilters
            )
            syncDisplayRectAfterRowChange()
            dataVersion &+= 1
            return
        }

        let rowsSnapshot = table.rows
        searchDebounceTask = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(90))
            guard !Task.isCancelled else { return }
            let matched = await Task.detached(priority: .userInitiated) {
                SpreadsheetRowFilterHelper.filterRowIndices(
                    rows: rowsSnapshot,
                    startRow: startRow,
                    query: query,
                    columnFilters: activeColumnFilters
                )
            }.value
            guard !Task.isCancelled else { return }
            cachedVisibleRowIndices = matched
            syncDisplayRectAfterRowChange()
            dataVersion &+= 1
        }
    }

    private func syncDisplayRectAfterRowChange() {
        guard !cachedVisibleRowIndices.isEmpty else {
            selectedDisplayRect = nil
            return
        }
        if let sel = selectedCell,
           selectedRange.count <= 1,
           let dRow = cachedVisibleRowIndices.firstIndex(of: sel.row) {
            selectedDisplayRect = SpreadsheetDisplayRect(anchorRow: dRow, anchorCol: sel.col, endRow: dRow, endCol: sel.col)
        } else {
            selectedDisplayRect = nil
        }
    }

    private func recomputeSelectionStats() {
        let coords = selectedRange.isEmpty ? (selectedCell.map { [$0] } ?? []) : Array(selectedRange)
        guard !coords.isEmpty else {
            cachedSelectionStats = .empty
            return
        }
        if coords.count > 20_000 {
            cachedSelectionStats = SpreadsheetSelectionStats(
                totalSelected: coords.count,
                nonEmptyCount: coords.count,
                numericCount: 0,
                sum: 0, average: 0, min: 0, max: 0
            )
            return
        }
        let values = coords.map { table.value(at: $0.row, col: $0.col) }
        cachedSelectionStats = SpreadsheetTableData.computeStats(for: values)
    }

    // MARK: - Selección, Edición y Undo/Redo Aislado por Hoja

    private func activeTargetCoords() -> [SpreadsheetCellCoord] {
        selectedRange.isEmpty ? (selectedCell.map { [$0] } ?? []) : Array(selectedRange)
    }

    private func handleDisplayRangeSelection(
        _ rect: SpreadsheetDisplayRect,
        anchor: SpreadsheetCellCoord,
        isFinal: Bool
    ) {
        selectedCell = anchor
        selectionAnchor = anchor
        selectedDisplayRect = rect
        selectedRange = rect.materializeCoords(visibleRowIndices: cachedVisibleRowIndices)

        if isFinal || rect.cellCount <= 4_000 {
            recomputeSelectionStats()
        } else {
            cachedSelectionStats = SpreadsheetSelectionStats(
                totalSelected: rect.cellCount,
                nonEmptyCount: rect.cellCount,
                numericCount: 0,
                sum: 0, average: 0, min: 0, max: 0
            )
        }
        if isFinal, formatPainterStyle != nil, effectiveEditingEnabled {
            applyFormatPainterToCurrentSelection()
        }
        selectionVersion &+= 1
    }

    private func handleCellClick(_ coord: SpreadsheetCellCoord, modifiers: NSEvent.ModifierFlags) {
        if modifiers.contains(.shift), let anchor = selectionAnchor {
            if let anchorDisplay = cachedVisibleRowIndices.firstIndex(of: anchor.row),
               let targetDisplay = cachedVisibleRowIndices.firstIndex(of: coord.row) {
                let rect = SpreadsheetDisplayRect(
                    anchorRow: anchorDisplay,
                    anchorCol: anchor.col,
                    endRow: targetDisplay,
                    endCol: coord.col
                )
                selectedDisplayRect = rect
                selectedRange = rect.materializeCoords(visibleRowIndices: cachedVisibleRowIndices)
            } else {
                let minR = min(anchor.row, coord.row)
                let maxR = max(anchor.row, coord.row)
                let minC = min(anchor.col, coord.col)
                let maxC = max(anchor.col, coord.col)
                let cellCount = (maxR - minR + 1) * (maxC - minC + 1)
                if cellCount <= 50_000 {
                    var next = Set<SpreadsheetCellCoord>()
                    next.reserveCapacity(cellCount)
                    for r in minR...maxR {
                        for c in minC...maxC {
                            next.insert(SpreadsheetCellCoord(row: r, col: c))
                        }
                    }
                    selectedRange = next
                } else {
                    selectedRange = [coord]
                }
                selectedDisplayRect = nil
            }
            selectedCell = coord
        } else if modifiers.contains(.command) {
            if selectedRange.contains(coord) {
                selectedRange.remove(coord)
            } else {
                selectedRange.insert(coord)
            }
            selectedCell = coord
            selectedDisplayRect = nil
        } else {
            selectedCell = coord
            selectionAnchor = coord
            selectedRange = [coord]
            if let dRow = cachedVisibleRowIndices.firstIndex(of: coord.row) {
                selectedDisplayRect = SpreadsheetDisplayRect(anchorRow: dRow, anchorCol: coord.col, endRow: dRow, endCol: coord.col)
            } else {
                selectedDisplayRect = nil
            }
        }
        if formatPainterStyle != nil, effectiveEditingEnabled {
            applyFormatPainterToCurrentSelection()
        }
        recomputeSelectionStats()
        selectionVersion &+= 1
    }

    private func selectEntireRow(_ rowIdx: Int) {
        commitPendingEdits()
        let cols = virtualColumnCount
        var next = Set<SpreadsheetCellCoord>()
        next.reserveCapacity(cols)
        for c in 0..<cols {
            next.insert(SpreadsheetCellCoord(row: rowIdx, col: c))
        }
        selectedCell = SpreadsheetCellCoord(row: rowIdx, col: 0)
        selectionAnchor = selectedCell
        selectedRange = next
        if let dRow = cachedVisibleRowIndices.firstIndex(of: rowIdx), cols > 0 {
            selectedDisplayRect = SpreadsheetDisplayRect(anchorRow: dRow, anchorCol: 0, endRow: dRow, endCol: cols - 1)
        } else {
            selectedDisplayRect = nil
        }
        recomputeSelectionStats()
        selectionVersion &+= 1
    }

    private func selectAllDataCells() {
        commitPendingEdits()
        guard !cachedVisibleRowIndices.isEmpty, table.columnCount > 0 else { return }
        let populatedEndDisplayRow: Int = {
            if let lastPopulated = cachedVisibleRowIndices.lastIndex(where: { $0 < table.rows.count }) {
                return lastPopulated
            }
            return cachedVisibleRowIndices.count - 1
        }()
        let rect = SpreadsheetDisplayRect(
            anchorRow: 0,
            anchorCol: 0,
            endRow: populatedEndDisplayRow,
            endCol: max(0, table.columnCount - 1)
        )
        selectedCell = SpreadsheetCellCoord(row: cachedVisibleRowIndices[0], col: 0)
        selectionAnchor = selectedCell
        selectedDisplayRect = rect
        selectedRange = rect.materializeCoords(visibleRowIndices: cachedVisibleRowIndices)
        recomputeSelectionStats()
        selectionVersion &+= 1
    }

    private func focusCell(_ coord: SpreadsheetCellCoord) {
        selectedCell = coord
        selectionAnchor = coord
        selectedRange = [coord]
        if let dRow = cachedVisibleRowIndices.firstIndex(of: coord.row) {
            selectedDisplayRect = SpreadsheetDisplayRect(anchorRow: dRow, anchorCol: coord.col, endRow: dRow, endCol: coord.col)
        } else {
            selectedDisplayRect = nil
        }
        recomputeSelectionStats()
        selectionVersion &+= 1
        scrollToSelectionVersion &+= 1
    }

    private func commitCellEdit(at coord: SpreadsheetCellCoord, newValue: String) {
        let currentRaw = table.formulas[coord] ?? table.value(at: coord.row, col: coord.col)
        guard newValue != currentRaw else { return }
        let prevRows = table.rows.count
        let prevCols = table.columnCount
        pushUndoSnapshot()
        table.setValue(newValue, at: coord.row, col: coord.col)
        SpreadsheetFormulaEngine.recalculateAllFormulas(in: &table)
        if table.rows.count != prevRows || table.columnCount != prevCols {
            rebuildFilteredRows(immediate: true)
        }
        if !table.conditionalRules.isEmpty {
            rebuildConditionalOverlays()
        }
        recomputeSelectionStats()
        dataVersion &+= 1
        onMarkDirty()
    }

    private func clearSelectedCells() {
        let coords = activeTargetCoords().filter { $0.row < table.rows.count && $0.col < table.columnCount }
        guard !coords.isEmpty else { return }
        pushUndoSnapshot()
        for coord in coords {
            table.setValue("", at: coord.row, col: coord.col)
        }
        SpreadsheetFormulaEngine.recalculateAllFormulas(in: &table)
        recomputeSelectionStats()
        dataVersion &+= 1
        onMarkDirty()
    }

    private func commitPendingEdits() {
        if let win = NSApp.keyWindow, win.firstResponder is NSTextView {
            win.makeFirstResponder(nil)
        }
    }

    private func applyFormulaBarEdit(_ newValue: String) {
        guard let coord = selectedCell else { return }
        commitCellEdit(at: coord, newValue: newValue)
    }

    private func pushUndoSnapshot() {
        var stack = undoStacksBySheet[sheetKey] ?? []
        stack.append(table)
        let maxSnapshots = table.rows.count > 5_000 ? 10 : 35
        if stack.count > maxSnapshots {
            stack.removeFirst()
        }
        undoStacksBySheet[sheetKey] = stack
        redoStacksBySheet[sheetKey] = []
    }

    private func performUndo() {
        commitPendingEdits()
        var undo = undoStacksBySheet[sheetKey] ?? []
        guard let prev = undo.popLast() else { return }
        var redo = redoStacksBySheet[sheetKey] ?? []
        redo.append(table)
        undoStacksBySheet[sheetKey] = undo
        redoStacksBySheet[sheetKey] = redo
        table = prev
        rebuildFilteredRows(immediate: true)
        recomputeSelectionStats()
        dataVersion &+= 1
        onMarkDirty()
    }

    private func performRedo() {
        commitPendingEdits()
        var redo = redoStacksBySheet[sheetKey] ?? []
        guard let next = redo.popLast() else { return }
        var undo = undoStacksBySheet[sheetKey] ?? []
        undo.append(table)
        undoStacksBySheet[sheetKey] = undo
        redoStacksBySheet[sheetKey] = redo
        table = next
        rebuildFilteredRows(immediate: true)
        recomputeSelectionStats()
        dataVersion &+= 1
        onMarkDirty()
    }

    // MARK: - Portapapeles (Copiar en múltiples formatos, Cortar, Pegar)

    private func copySelectedCellsToClipboard() {
        let coords = activeTargetCoords()
        guard !coords.isEmpty else { return }

        let selectedRowSet = Set(coords.map(\.row))
        let orderedRows: [Int] = {
            let visibleSelected = cachedVisibleRowIndices.filter { selectedRowSet.contains($0) }
            return visibleSelected.isEmpty ? selectedRowSet.sorted() : visibleSelected
        }()
        let minC = coords.map(\.col).min() ?? 0
        let maxC = coords.map(\.col).max() ?? minC

        var matrix: [[String]] = []
        matrix.reserveCapacity(orderedRows.count)
        for r in orderedRows {
            var rowSlice: [String] = []
            rowSlice.reserveCapacity(maxC - minC + 1)
            for c in minC...maxC {
                let coord = SpreadsheetCellCoord(row: r, col: c)
                rowSlice.append(selectedRange.isEmpty || selectedRange.contains(coord) ? table.value(at: r, col: c) : "")
            }
            matrix.append(rowSlice)
        }
        let tsv = CSVDocumentEngine.formatForClipboard(matrix: matrix)
        writeToClipboard(tsv, toast: loc.text(es: "Selección copiada", en: "Selection copied"))
    }

    private func copyActiveCellValue() {
        guard let c = selectedCell else { return }
        writeToClipboard(table.value(at: c.row, col: c.col), toast: loc.text(es: "Celda copiada", en: "Cell copied"))
    }

    private func copySelectedRow() {
        guard let rowIdx = selectedCell?.row, rowIdx >= 0, rowIdx < table.rows.count else { return }
        let tsv = CSVDocumentEngine.formatForClipboard(matrix: [table.rows[rowIdx]])
        writeToClipboard(tsv, toast: loc.text(es: "Fila copiada", en: "Row copied"))
    }

    private func copyTableAsTSV() {
        let tsv = CSVDocumentEngine.formatForClipboard(matrix: table.trimmedRowsForCSV())
        writeToClipboard(tsv, toast: loc.text(es: "Tabla copiada como TSV", en: "Table copied as TSV"))
    }

    private func copyTableAsMarkdown() {
        let md = CSVDocumentEngine.formatAsMarkdownTable(rows: table.trimmedRowsForCSV(), firstRowIsHeader: firstRowIsHeader)
        writeToClipboard(md, toast: loc.text(es: "Copiado como Markdown", en: "Copied as Markdown"))
    }

    private func copyTableAsJSON() {
        let json = CSVDocumentEngine.formatAsJSON(rows: table.trimmedRowsForCSV(), firstRowIsHeader: firstRowIsHeader)
        writeToClipboard(json, toast: loc.text(es: "Copiado como JSON", en: "Copied as JSON"))
    }

    private func copyFilePath(_ url: URL) {
        writeToClipboard(url.path(percentEncoded: false), toast: loc.text(es: "Ruta copiada", en: "File path copied"))
    }

    private func writeToClipboard(_ text: String, toast: String) {
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(text, forType: .string)
        showLocalToast(toast)
    }

    private func cutSelectedCellsToClipboard() {
        copySelectedCellsToClipboard()
        let coords = activeTargetCoords().filter { $0.row < table.rows.count && $0.col < table.columnCount }
        guard !coords.isEmpty else { return }
        pushUndoSnapshot()
        for coord in coords {
            table.setValue("", at: coord.row, col: coord.col)
        }
        SpreadsheetFormulaEngine.recalculateAllFormulas(in: &table)
        recomputeSelectionStats()
        dataVersion &+= 1
        onMarkDirty()
    }

    private func pasteClipboardIntoSelection() {
        guard let raw = NSPasteboard.general.string(forType: .string), !raw.isEmpty else { return }
        let matrix = CSVDocumentEngine.parseClipboardMatrix(raw)
        guard !matrix.isEmpty else { return }

        pushUndoSnapshot()
        if matrix.count == 1, matrix[0].count == 1, selectedRange.count > 1 {
            let fillVal = matrix[0][0]
            let prevRows = table.rows.count
            let prevCols = table.columnCount
            for coord in selectedRange {
                table.setValue(fillVal, at: coord.row, col: coord.col)
            }
            if table.rows.count != prevRows || table.columnCount != prevCols {
                rebuildFilteredRows(immediate: true)
            }
            recomputeSelectionStats()
            dataVersion &+= 1
            selectionVersion &+= 1
            onMarkDirty()
            return
        }

        let origin: SpreadsheetCellCoord = {
            if !selectedRange.isEmpty,
               let minR = selectedRange.map(\.row).min(),
               let minC = selectedRange.map(\.col).min() {
                return SpreadsheetCellCoord(row: minR, col: minC)
            }
            return selectedCell ?? SpreadsheetCellCoord(row: dataStartRowIndex, col: 0)
        }()

        var pastedCoords = Set<SpreadsheetCellCoord>()
        for (dr, rowVals) in matrix.enumerated() {
            for (dc, val) in rowVals.enumerated() {
                let target = SpreadsheetCellCoord(row: origin.row + dr, col: origin.col + dc)
                table.setValue(val, at: target.row, col: target.col)
                pastedCoords.insert(target)
            }
        }
        selectedCell = origin
        selectionAnchor = origin
        selectedRange = pastedCoords
        rebuildFilteredRows(immediate: true)
        if let startD = cachedVisibleRowIndices.firstIndex(of: origin.row) {
            let maxColDelta = (matrix.map(\.count).max() ?? 1) - 1
            let endRowIdx = origin.row + matrix.count - 1
            let endD = cachedVisibleRowIndices.firstIndex(of: endRowIdx) ?? min(cachedVisibleRowIndices.count - 1, startD + matrix.count - 1)
            selectedDisplayRect = SpreadsheetDisplayRect(
                anchorRow: startD,
                anchorCol: origin.col,
                endRow: endD,
                endCol: origin.col + max(0, maxColDelta)
            )
        }
        recomputeSelectionStats()
        dataVersion &+= 1
        selectionVersion &+= 1
        onMarkDirty()
    }

    // MARK: - Filas, Columnas y Ordenamiento (con Re-Indexación Segura de Estilos y Fórmulas)

    private func insertRowAboveSelection() {
        commitPendingEdits()
        pushUndoSnapshot()
        let insertIdx = max(dataStartRowIndex, selectedCell?.row ?? dataStartRowIndex)
        table.insertRow(at: insertIdx)
        rebuildFilteredRows(immediate: true)
        focusCell(SpreadsheetCellCoord(row: insertIdx, col: selectedCell?.col ?? 0))
        dataVersion &+= 1
        onMarkDirty()
    }

    private func insertRowAfterSelection() {
        commitPendingEdits()
        pushUndoSnapshot()
        let insertIdx = min(table.rows.count, (selectedCell?.row ?? (table.rows.count - 1)) + 1)
        table.insertRow(at: insertIdx)
        rebuildFilteredRows(immediate: true)
        focusCell(SpreadsheetCellCoord(row: insertIdx, col: selectedCell?.col ?? 0))
        dataVersion &+= 1
        onMarkDirty()
    }

    private func duplicateSelectedRow() {
        commitPendingEdits()
        guard let rowIdx = selectedCell?.row, rowIdx >= 0, rowIdx < table.rows.count else { return }
        pushUndoSnapshot()
        table.duplicateRow(at: rowIdx)
        rebuildFilteredRows(immediate: true)
        focusCell(SpreadsheetCellCoord(row: min(rowIdx + 1, table.rows.count - 1), col: selectedCell?.col ?? 0))
        dataVersion &+= 1
        onMarkDirty()
        showLocalToast(loc.text(es: "Fila duplicada", en: "Row duplicated"))
    }

    private func deleteSelectedRow() {
        commitPendingEdits()
        guard table.rows.count > 1, let rowIdx = selectedCell?.row, rowIdx >= 0, rowIdx < table.rows.count else { return }
        pushUndoSnapshot()
        table.deleteRow(at: rowIdx)
        let clamped = min(rowIdx, table.rows.count - 1)
        rebuildFilteredRows(immediate: true)
        focusCell(SpreadsheetCellCoord(row: clamped, col: selectedCell?.col ?? 0))
        dataVersion &+= 1
        onMarkDirty()
    }

    private func insertColumnBeforeSelection() {
        let targetCol = max(0, selectedCell?.col ?? 0)
        insertColumn(at: targetCol)
    }

    private func insertColumnAfterSelection() {
        let targetCol = min(table.columnCount, (selectedCell?.col ?? (table.columnCount - 1)) + 1)
        insertColumn(at: targetCol)
    }

    private func insertColumn(at index: Int) {
        commitPendingEdits()
        pushUndoSnapshot()
        let title = loc.text(es: "Columna \(index + 1)", en: "Column \(index + 1)")
        table.insertColumn(at: index, headerTitle: title, firstRowIsHeader: firstRowIsHeader)

        // Desplazar anchos de columna >= index
        var shiftedWidths: [Int: CGFloat] = [:]
        for (c, w) in columnWidths {
            shiftedWidths[c >= index ? c + 1 : c] = w
        }
        shiftedWidths[index] = 130
        columnWidths = shiftedWidths
        columnWidthVersion &+= 1

        focusCell(SpreadsheetCellCoord(row: selectedCell?.row ?? dataStartRowIndex, col: index))
        dataVersion &+= 1
        onMarkDirty()
    }

    private func deleteSelectedColumn() {
        commitPendingEdits()
        guard table.columnCount > 1,
              let colIdx = selectedCell?.col,
              colIdx >= 0, colIdx < table.columnCount else { return }
        pushUndoSnapshot()
        table.deleteColumn(at: colIdx)

        var shiftedWidths: [Int: CGFloat] = [:]
        for (c, w) in columnWidths {
            if c == colIdx { continue }
            shiftedWidths[c > colIdx ? c - 1 : c] = w
        }
        columnWidths = shiftedWidths
        columnWidthVersion &+= 1

        let nextCol = min(colIdx, table.columnCount - 1)
        focusCell(SpreadsheetCellCoord(row: selectedCell?.row ?? dataStartRowIndex, col: nextCol))
        dataVersion &+= 1
        onMarkDirty()
    }

    private func openRenameHeaderPopover() {
        let colIdx = max(0, selectedCell?.col ?? 0)
        if !table.rows.isEmpty, colIdx < table.rows[0].count, !table.rows[0][colIdx].isEmpty {
            renameHeaderDraft = table.rows[0][colIdx]
        } else {
            renameHeaderDraft = SpreadsheetTableData.excelColumnName(for: colIdx)
        }
        isRenameHeaderPresented = true
    }

    private func commitRenameHeader() {
        let colIdx = max(0, selectedCell?.col ?? 0)
        let newTitle = renameHeaderDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        isRenameHeaderPresented = false
        guard !newTitle.isEmpty else { return }
        commitPendingEdits()
        pushUndoSnapshot()
        if !firstRowIsHeader {
            firstRowIsHeader = true
        }
        if table.rows.isEmpty {
            table.rows = [Array(repeating: "", count: max(1, table.columnCount))]
        }
        table.setValue(newTitle, at: 0, col: colIdx)
        rebuildFilteredRows(immediate: true)
        dataVersion &+= 1
        onMarkDirty()
        showLocalToast(loc.text(es: "Encabezado actualizado", en: "Column header renamed"))
    }

    private func sortByColumn(_ colIdx: Int, direction: SpreadsheetSortDirection) {
        commitPendingEdits()
        guard table.rows.count > dataStartRowIndex + 1 else { return }
        pushUndoSnapshot()
        table.sortRows(byColumn: colIdx, direction: direction, startRow: dataStartRowIndex)
        sortColumn = colIdx
        sortDirection = direction
        rebuildFilteredRows(immediate: true)
        dataVersion &+= 1
        onMarkDirty()
    }

    // MARK: - Fórmulas Rápidas de Columna y Limpieza de Datos

    private func insertColumnFormula(_ funcName: String) {
        commitPendingEdits()
        let colIdx = min(max(0, selectedCell?.col ?? 0), max(0, table.columnCount - 1))
        let startRow = dataStartRowIndex
        let endRow = max(startRow, table.rows.count - 1)
        let colLetter = SpreadsheetTableData.excelColumnName(for: colIdx)
        let formula = "=\(funcName)(\(colLetter)\(startRow + 1):\(colLetter)\(endRow + 1))"

        pushUndoSnapshot()
        let targetRow = table.rows.count
        table.insertRow(at: targetRow)
        table.setValue(formula, at: targetRow, col: colIdx)

        if showFormattingControls {
            var style = SpreadsheetCellStyle(isBold: true)
            style.alignment = .trailing
            table.styles[SpreadsheetCellCoord(row: targetRow, col: colIdx)] = style
        }
        if colIdx > 0 {
            table.setValue(funcName, at: targetRow, col: colIdx - 1)
            if showFormattingControls {
                table.styles[SpreadsheetCellCoord(row: targetRow, col: colIdx - 1)] = SpreadsheetCellStyle(isBold: true)
            }
        }

        rebuildFilteredRows(immediate: true)
        focusCell(SpreadsheetCellCoord(row: targetRow, col: colIdx))
        dataVersion &+= 1
        onMarkDirty()
        showLocalToast(loc.text(es: "Fórmula \(funcName) insertada", en: "\(funcName) formula inserted"))
    }

    private func performTrimWhitespace() {
        commitPendingEdits()
        var copy = table
        let changed = copy.trimAllWhitespace()
        guard changed > 0 else {
            showLocalToast(loc.text(es: "No se encontraron espacios sobrantes", en: "No extra whitespace found"))
            return
        }
        pushUndoSnapshot()
        table = copy
        recomputeSelectionStats()
        dataVersion &+= 1
        onMarkDirty()
        showLocalToast(loc.text(es: "\(changed) celdas limpiadas", en: "\(changed) cells trimmed"))
    }

    private func performRemoveDuplicates() {
        commitPendingEdits()
        var copy = table
        let removed = copy.removeDuplicateRows(startRow: dataStartRowIndex)
        guard removed > 0 else {
            showLocalToast(loc.text(es: "No se encontraron filas duplicadas", en: "No duplicate rows found"))
            return
        }
        pushUndoSnapshot()
        table = copy
        rebuildFilteredRows(immediate: true)
        recomputeSelectionStats()
        dataVersion &+= 1
        onMarkDirty()
        showLocalToast(loc.text(es: "\(removed) filas duplicadas eliminadas", en: "Removed \(removed) duplicate rows"))
    }

    private func performFillEmptyCells() {
        isFillEmptyPresented = false
        commitPendingEdits()
        var copy = table
        let filled = copy.fillEmptyCells(
            with: fillEmptyDraft,
            in: selectedRange.count > 1 ? selectedRange : nil,
            startRow: dataStartRowIndex
        )
        guard filled > 0 else {
            showLocalToast(loc.text(es: "No había celdas vacías", en: "No empty cells found"))
            return
        }
        pushUndoSnapshot()
        table = copy
        recomputeSelectionStats()
        dataVersion &+= 1
        onMarkDirty()
        showLocalToast(loc.text(es: "\(filled) celdas rellenadas", en: "Filled \(filled) empty cells"))
    }

    private func performTranspose() {
        commitPendingEdits()
        pushUndoSnapshot()
        table.transpose()
        sortColumn = nil
        autoFitColumns(initial: true)
        rebuildFilteredRows(immediate: true)
        focusCell(SpreadsheetCellCoord(row: dataStartRowIndex, col: 0))
        dataVersion &+= 1
        onMarkDirty()
        showLocalToast(loc.text(es: "Tabla transpuesta", en: "Table transposed"))
    }

    // MARK: - Formato de Celdas, Tipografía, Números y Zoom

    private func applyFontFamily(_ familyName: String) {
        let trimmed = familyName.trimmingCharacters(in: .whitespacesAndNewlines)
        let isSystemChoice = trimmed.isEmpty || trimmed.lowercased() == "system" || trimmed.lowercased() == "sistema"
        let matched = PreviewFontFamily.matching(familyName: trimmed)

        if showFormattingControls && effectiveEditingEnabled {
            let coords = activeTargetCoords()
            if !coords.isEmpty {
                let prevRows = table.rows.count
                let prevCols = table.columnCount
                pushUndoSnapshot()
                for c in coords {
                    var style = table.styles[c] ?? SpreadsheetCellStyle()
                    // Conservar nombre exacto de familia (incluye Aptos, Calibri, Cambria y cualquier fuente Mac instalada)
                    style.fontFamily = isSystemChoice ? nil : trimmed
                    setOrCleanStyle(style, at: c)
                }
                if table.rows.count != prevRows || table.columnCount != prevCols {
                    rebuildFilteredRows(immediate: true)
                }
                dataVersion &+= 1
                onMarkDirty()
            }
        } else {
            gridFontFamily = matched
            gridFontFamilyName = isSystemChoice ? "" : trimmed
            dataVersion &+= 1
        }
    }

    private func applyFontSize(_ size: Double) {
        let clamped = min(36, max(8, size))
        if showFormattingControls && effectiveEditingEnabled {
            let coords = activeTargetCoords()
            if !coords.isEmpty {
                let prevRows = table.rows.count
                let prevCols = table.columnCount
                pushUndoSnapshot()
                for c in coords {
                    var style = table.styles[c] ?? SpreadsheetCellStyle()
                    style.fontSize = clamped
                    setOrCleanStyle(style, at: c)
                }
                if table.rows.count != prevRows || table.columnCount != prevCols {
                    rebuildFilteredRows(immediate: true)
                }
                dataVersion &+= 1
                onMarkDirty()
            }
        } else {
            gridFontSize = clamped
            dataVersion &+= 1
        }
    }

    private func toggleStrikethroughOnSelection() {
        guard effectiveEditingEnabled else { return }
        let coords = activeTargetCoords()
        guard !coords.isEmpty else { return }
        pushUndoSnapshot()
        let targetStrike = !activeCellStyle.isStrikethrough
        for c in coords {
            var style = table.styles[c] ?? SpreadsheetCellStyle()
            style.isStrikethrough = targetStrike
            setOrCleanStyle(style, at: c)
        }
        dataVersion &+= 1
        onMarkDirty()
    }

    private func setVerticalAlignmentOnSelection(_ vAlign: SpreadsheetVerticalAlignment) {
        guard effectiveEditingEnabled else { return }
        let coords = activeTargetCoords()
        guard !coords.isEmpty else { return }
        pushUndoSnapshot()
        for c in coords {
            var style = table.styles[c] ?? SpreadsheetCellStyle()
            style.verticalAlignment = vAlign
            setOrCleanStyle(style, at: c)
        }
        dataVersion &+= 1
        onMarkDirty()
    }

    // MARK: - 20 Nuevas Funcionalidades de Planilla (Excel & Google Sheets)

    // #1 Format Painter
    private func toggleFormatPainter() {
        guard effectiveEditingEnabled else { return }
        if formatPainterStyle != nil {
            formatPainterStyle = nil
            showLocalToast(loc.text(es: "Copiar formato desactivado", en: "Format painter off"))
            return
        }
        formatPainterStyle = activeCellStyle
        showLocalToast(loc.text(es: "Formato copiado — hacé clic en el destino", en: "Format copied — click destination cells"))
    }

    private func applyFormatPainterToCurrentSelection() {
        guard let sourceStyle = formatPainterStyle else { return }
        let coords = activeTargetCoords()
        guard !coords.isEmpty else { return }
        pushUndoSnapshot()
        for c in coords {
            setOrCleanStyle(sourceStyle, at: c)
        }
        formatPainterStyle = nil
        dataVersion &+= 1
        onMarkDirty()
        showLocalToast(loc.text(es: "Formato aplicado (\(coords.count))", en: "Format applied (\(coords.count))"))
    }

    // #2 Freeze Panes
    private func setFreezePanes(rows: Int, cols: Int) {
        pushUndoSnapshot()
        table.frozenRows = max(0, rows)
        table.frozenColumns = max(0, cols)
        dataVersion &+= 1
        onMarkDirty()
        if rows == 0 && cols == 0 {
            showLocalToast(loc.text(es: "Paneles desinmovilizados", en: "Panes unfrozen"))
        } else {
            showLocalToast(loc.text(es: "Inmovilizado: \(rows) fila(s), \(cols) col(s)", en: "Frozen: \(rows) row(s), \(cols) col(s)"))
        }
    }

    // #3 Merge & Unmerge Cells
    private func toggleMergeSelectedCells() {
        guard effectiveEditingEnabled, let range = selectedBoundingRange else { return }
        commitPendingEdits()
        if isSelectionCurrentlyMerged {
            pushUndoSnapshot()
            let count = table.unmergeCells(overlapping: range)
            dataVersion &+= 1
            onMarkDirty()
            if count > 0 {
                showLocalToast(loc.text(es: "Celdas descombinadas", en: "Cells unmerged"))
            }
        } else if range.rowSpan > 1 || range.colSpan > 1 {
            pushUndoSnapshot()
            if table.mergeCells(in: range) {
                dataVersion &+= 1
                onMarkDirty()
                showLocalToast(loc.text(es: "Celdas combinadas (\(range.excelRef))", en: "Merged cells (\(range.excelRef))"))
            }
        }
    }

    // #4 Cell Borders Menu
    private func applyBorderPresetToSelection(_ preset: SpreadsheetBorderPreset) {
        guard effectiveEditingEnabled else { return }
        let coords = Set(activeTargetCoords())
        guard !coords.isEmpty else { return }
        pushUndoSnapshot()
        table.applyBorderPreset(preset, to: coords)
        dataVersion &+= 1
        onMarkDirty()
        showLocalToast(preset.localizedTitle(using: loc))
    }

    // #6 Increase / Decrease Decimal Places
    private func adjustDecimalsOnSelection(delta: Int) {
        guard effectiveEditingEnabled else { return }
        commitPendingEdits()
        let coords = activeTargetCoords()
        guard !coords.isEmpty else { return }
        var changed = 0
        var copy = table
        for c in coords {
            let current = copy.value(at: c.row, col: c.col)
            let updated = SpreadsheetNumberFormat.adjustDecimals(raw: current, delta: delta)
            if updated != current {
                copy.setValue(updated, at: c.row, col: c.col)
                changed += 1
            }
        }
        guard changed > 0 else {
            showLocalToast(loc.text(es: "Seleccioná celdas numéricas", en: "Select numeric cells"))
            return
        }
        pushUndoSnapshot()
        table = copy
        recomputeSelectionStats()
        dataVersion &+= 1
        onMarkDirty()
    }

    // #8 Conditional Formatting Rules
    private func addConditionalFormattingRule(_ kind: SpreadsheetConditionalRuleKind) {
        let range = selectedRange.count > 1 ? selectedBoundingRange : nil
        let col = range == nil ? (selectedCell?.col ?? 0) : nil
        let rule = SpreadsheetConditionalRule(kind: kind, columnIndex: col, range: range)
        table.conditionalRules.removeAll { $0.kind == kind && $0.columnIndex == col && $0.range == range }
        table.conditionalRules.append(rule)
        rebuildConditionalOverlays()
        dataVersion &+= 1
        showLocalToast(kind.localizedTitle(using: loc))
    }

    private func clearConditionalFormattingRules() {
        table.conditionalRules.removeAll()
        cachedConditionalOverlays = [:]
        dataVersion &+= 1
        showLocalToast(loc.text(es: "Reglas de formato condicional borradas", en: "Conditional formatting cleared"))
    }

    // #9 Column Auto-Filter Unique Values
    private func openAutoFilterForActiveColumn() {
        autoFilterColumn = max(0, min(selectedCell?.col ?? 0, max(0, table.columnCount - 1)))
        autoFilterSearch = ""
        isAutoFilterPopoverPresented = true
    }

    private func uniqueValuesInColumn(_ col: Int) -> [String] {
        guard table.rows.count > dataStartRowIndex else { return [] }
        var seen = Set<String>()
        var ordered: [String] = []
        for r in dataStartRowIndex..<table.rows.count {
            let val = table.value(at: r, col: col).trimmingCharacters(in: .whitespacesAndNewlines)
            if seen.insert(val).inserted {
                ordered.append(val)
                if ordered.count >= 400 { break }
            }
        }
        return ordered.sorted { CSVDocumentEngine.compareCellValues($0, $1) == .orderedAscending }
    }

    private func toggleAutoFilterValue(_ val: String, inColumn col: Int, allUnique: [String]) {
        var current = columnFilters[col] ?? Set(allUnique)
        if current.contains(val) {
            current.remove(val)
        } else {
            current.insert(val)
        }
        if current.count >= allUnique.count {
            columnFilters.removeValue(forKey: col)
        } else {
            columnFilters[col] = current
        }
        rebuildFilteredRows(immediate: true)
    }

    // #11 Quick Chart Preview & PNG Copy
    private func extractQuickChartData() -> [SpreadsheetChartDatum] {
        var items: [SpreadsheetChartDatum] = []
        if let range = selectedBoundingRange, selectedRange.count > 1 {
            let maxRow = min(range.endRow, table.rows.count - 1)
            if range.colSpan >= 2 {
                // Primera columna = etiquetas, última columna numérica del rango = valores
                let labelCol = range.startCol
                let valCol = range.endCol
                for r in range.startRow...maxRow {
                    if let num = CSVDocumentEngine.parseFlexibleNumber(table.value(at: r, col: valCol)) {
                        let lbl = table.value(at: r, col: labelCol).trimmingCharacters(in: .whitespacesAndNewlines)
                        items.append(SpreadsheetChartDatum(id: items.count, label: lbl.isEmpty ? "R\(r + 1)" : lbl, value: num))
                    }
                    if items.count >= 24 { break }
                }
            }
            if items.isEmpty {
                for r in range.startRow...maxRow {
                    for c in range.startCol...min(range.endCol, table.columnCount - 1) {
                        if let num = CSVDocumentEngine.parseFlexibleNumber(table.value(at: r, col: c)) {
                            let lbl = "\(SpreadsheetTableData.excelColumnName(for: c))\(r + 1)"
                            items.append(SpreadsheetChartDatum(id: items.count, label: lbl, value: num))
                        }
                        if items.count >= 24 { break }
                    }
                    if items.count >= 24 { break }
                }
            }
        } else {
            let col = max(0, min(selectedCell?.col ?? 0, max(0, table.columnCount - 1)))
            let labelCol = col > 0 ? 0 : -1
            for r in dataStartRowIndex..<table.rows.count {
                if let num = CSVDocumentEngine.parseFlexibleNumber(table.value(at: r, col: col)) {
                    let lbl = (labelCol >= 0 ? table.value(at: r, col: labelCol) : "").trimmingCharacters(in: .whitespacesAndNewlines)
                    items.append(SpreadsheetChartDatum(id: items.count, label: lbl.isEmpty ? "R\(r + 1)" : lbl, value: num))
                }
                if items.count >= 24 { break }
            }
        }
        return items
    }

    private func copyQuickChartImage(kind: SpreadsheetQuickChartKind, data: [SpreadsheetChartDatum]) {
        let view = SpreadsheetQuickChartCanvasView(kind: kind, data: data)
            .frame(width: 640, height: 380)
            .padding(16)
            .background(Color.white)
        let renderer = ImageRenderer(content: view)
        renderer.scale = 2.0
        guard let cgImage = renderer.cgImage else { return }
        let nsImage = NSImage(cgImage: cgImage, size: NSSize(width: cgImage.width / 2, height: cgImage.height / 2))
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.writeObjects([nsImage])
        showLocalToast(loc.text(es: "Gráfico copiado como imagen PNG", en: "Chart copied as PNG image"))
    }

    // #13 Split Text to Columns
    private func performSplitTextToColumns() {
        guard effectiveEditingEnabled else { return }
        isSplitColumnsPopoverPresented = false
        let delim = splitDelimiterPreset == "custom" ? splitCustomDelimiter : splitDelimiterPreset
        guard !delim.isEmpty else { return }
        let col = max(0, selectedCell?.col ?? 0)
        commitPendingEdits()
        var copy = table
        let inserted = copy.splitColumnToColumns(colIdx: col, delimiter: delim, startRow: dataStartRowIndex)
        guard inserted > 0 else {
            showLocalToast(loc.text(es: "No se encontraron separadores en esta columna", en: "No delimiters found in this column"))
            return
        }
        pushUndoSnapshot()
        table = copy
        autoFitColumns(initial: false)
        rebuildFilteredRows(immediate: true)
        dataVersion &+= 1
        onMarkDirty()
        showLocalToast(loc.text(es: "Dividido en +\(inserted) columna(s)", en: "Split into +\(inserted) column(s)"))
    }

    // #14 Series Fill Down / Copy Down (⌘D)
    private func performSeriesFillDown() {
        guard effectiveEditingEnabled else { return }
        commitPendingEdits()
        let coords = selectedRange
        guard coords.count >= 2 else {
            showLocalToast(loc.text(es: "Seleccioná 2 o más filas para rellenar hacia abajo", en: "Select 2+ rows to fill down"))
            return
        }
        var copy = table
        let changed = copy.seriesFillDown(in: coords)
        guard changed > 0 else { return }
        pushUndoSnapshot()
        table = copy
        recomputeSelectionStats()
        if !table.conditionalRules.isEmpty { rebuildConditionalOverlays() }
        dataVersion &+= 1
        onMarkDirty()
        showLocalToast(loc.text(es: "Relleno hacia abajo aplicado (\(changed))", en: "Filled down (\(changed) cells)"))
    }

    // #15 Insert / Edit Cell Hyperlink (⌘K)
    private func openHyperlinkPopover() {
        guard let coord = selectedCell else { return }
        hyperlinkDraftURL = table.hyperlinks[coord] ?? ""
        hyperlinkDraftLabel = table.value(at: coord.row, col: coord.col)
        isHyperlinkPopoverPresented = true
    }

    private func commitHyperlinkEdit() {
        guard effectiveEditingEnabled, let coord = selectedCell else { return }
        isHyperlinkPopoverPresented = false
        var rawURL = hyperlinkDraftURL.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !rawURL.isEmpty else {
            removeHyperlinkOnActiveCell()
            return
        }
        if !rawURL.contains("://") && !rawURL.hasPrefix("mailto:") {
            rawURL = "https://\(rawURL)"
        }
        pushUndoSnapshot()
        table.ensureBounds(row: coord.row, col: coord.col)
        table.hyperlinks[coord] = rawURL
        let label = hyperlinkDraftLabel.trimmingCharacters(in: .whitespacesAndNewlines)
        if !label.isEmpty {
            table.setValue(label, at: coord.row, col: coord.col)
        } else if table.value(at: coord.row, col: coord.col).isEmpty {
            table.setValue(rawURL, at: coord.row, col: coord.col)
        }
        dataVersion &+= 1
        onMarkDirty()
        showLocalToast(loc.text(es: "Hipervínculo guardado (⌘+Clic para abrir)", en: "Hyperlink saved (⌘+Click to open)"))
    }

    private func removeHyperlinkOnActiveCell() {
        guard effectiveEditingEnabled, let coord = selectedCell else { return }
        isHyperlinkPopoverPresented = false
        guard table.hyperlinks[coord] != nil else { return }
        pushUndoSnapshot()
        table.hyperlinks.removeValue(forKey: coord)
        dataVersion &+= 1
        onMarkDirty()
        showLocalToast(loc.text(es: "Hipervínculo quitado", en: "Hyperlink removed"))
    }

    private func openCellHyperlink(_ raw: String) {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let normalized = trimmed.contains("://") || trimmed.hasPrefix("mailto:") ? trimmed : "https://\(trimmed)"
        if let url = URL(string: normalized) {
            NSWorkspace.shared.open(url)
        }
    }

    // #16 Cell Note / Comment
    private func openNotePopover() {
        guard let coord = selectedCell else { return }
        noteDraftText = table.notes[coord] ?? ""
        isNotePopoverPresented = true
    }

    private func commitNoteEdit() {
        guard effectiveEditingEnabled, let coord = selectedCell else { return }
        isNotePopoverPresented = false
        let trimmed = noteDraftText.trimmingCharacters(in: .whitespacesAndNewlines)
        pushUndoSnapshot()
        if trimmed.isEmpty {
            table.notes.removeValue(forKey: coord)
        } else {
            table.ensureBounds(row: coord.row, col: coord.col)
            table.notes[coord] = trimmed
        }
        dataVersion &+= 1
        onMarkDirty()
        showLocalToast(trimmed.isEmpty
            ? loc.text(es: "Nota eliminada", en: "Note removed")
            : loc.text(es: "Nota guardada en \(activeCellLabel)", en: "Note saved on \(activeCellLabel)"))
    }

    private func removeNoteOnActiveCell() {
        guard effectiveEditingEnabled, let coord = selectedCell else { return }
        isNotePopoverPresented = false
        guard table.notes[coord] != nil else { return }
        pushUndoSnapshot()
        table.notes.removeValue(forKey: coord)
        dataVersion &+= 1
        onMarkDirty()
        showLocalToast(loc.text(es: "Nota eliminada", en: "Note removed"))
    }

    // #17 Protect / Lock Sheet Toggle
    private func toggleProtectSheet() {
        commitPendingEdits()
        table.isProtected.toggle()
        if table.isProtected {
            formatPainterStyle = nil
        }
        dataVersion &+= 1
        onMarkDirty()
        showLocalToast(table.isProtected
            ? loc.text(es: "Hoja protegida (solo lectura)", en: "Sheet protected (locked)")
            : loc.text(es: "Hoja desprotegida (edición activa)", en: "Sheet unprotected (editing enabled)"))
    }

    // #18 Show Formulas Mode
    private func toggleShowFormulasMode() {
        showFormulasMode.toggle()
        dataVersion &+= 1
        showLocalToast(showFormulasMode
            ? loc.text(es: "Mostrando fórmulas", en: "Showing formulas")
            : loc.text(es: "Mostrando resultados", en: "Showing calculated values"))
    }

    // #19 Highlight Duplicate Values
    private func toggleHighlightDuplicates() {
        if !highlightedDuplicateCoords.isEmpty {
            highlightedDuplicateCoords = []
            dataVersion &+= 1
            showLocalToast(loc.text(es: "Resaltado de duplicados desactivado", en: "Duplicate highlights cleared"))
            return
        }
        let scopeCoords: [SpreadsheetCellCoord]
        if selectedRange.count > 1 {
            scopeCoords = Array(selectedRange)
        } else {
            let col = max(0, min(selectedCell?.col ?? 0, max(0, table.columnCount - 1)))
            scopeCoords = (dataStartRowIndex..<table.rows.count).map { SpreadsheetCellCoord(row: $0, col: col) }
        }
        let dupes = table.duplicateCoords(in: scopeCoords)
        highlightedDuplicateCoords = dupes
        dataVersion &+= 1
        if dupes.isEmpty {
            showLocalToast(loc.text(es: "No se encontraron valores duplicados", en: "No duplicate values found"))
        } else {
            showLocalToast(loc.text(es: "\(dupes.count) celdas duplicadas resaltadas", en: "Highlighted \(dupes.count) duplicate cells"))
        }
    }

    // #20 Export Selected Range (CSV / Markdown / JSON / PNG Image)
    private func selectedRangeMatrix() -> (rows: [[String]], styles: [SpreadsheetCellCoord: SpreadsheetCellStyle]) {
        let coords = activeTargetCoords()
        guard let minR = coords.map(\.row).min(),
              let maxR = coords.map(\.row).max(),
              let minC = coords.map(\.col).min(),
              let maxC = coords.map(\.col).max() else {
            return ([[""]], [:])
        }
        let cappedMaxR = min(maxR, minR + 5_000)
        let cappedMaxC = min(maxC, minC + 100)
        var matrix: [[String]] = []
        var relStyles: [SpreadsheetCellCoord: SpreadsheetCellStyle] = [:]
        for r in minR...cappedMaxR {
            var row: [String] = []
            for c in minC...cappedMaxC {
                row.append(table.value(at: r, col: c))
                if let st = table.styles[SpreadsheetCellCoord(row: r, col: c)] {
                    relStyles[SpreadsheetCellCoord(row: r - minR, col: c - minC)] = st
                }
            }
            matrix.append(row)
        }
        return (matrix, relStyles)
    }

    private func copySelectedRangeAsCSV() {
        let (matrix, _) = selectedRangeMatrix()
        let csv = CSVDocumentEngine.serialize(rows: matrix, delimiter: ",", alwaysQuote: csvAlwaysQuote)
        writeToClipboard(csv, toast: loc.text(es: "Rango copiado como CSV", en: "Range copied as CSV"))
    }

    private func copySelectedRangeAsMarkdown() {
        let (matrix, _) = selectedRangeMatrix()
        let md = CSVDocumentEngine.formatAsMarkdownTable(rows: matrix, firstRowIsHeader: matrix.count > 1)
        writeToClipboard(md, toast: loc.text(es: "Rango copiado como Markdown", en: "Range copied as Markdown"))
    }

    private func copySelectedRangeAsJSON() {
        let (matrix, _) = selectedRangeMatrix()
        let json = CSVDocumentEngine.formatAsJSON(rows: matrix, firstRowIsHeader: matrix.count > 1)
        writeToClipboard(json, toast: loc.text(es: "Rango copiado como JSON", en: "Range copied as JSON"))
    }

    private func renderSelectedRangePNGData() -> Data? {
        let (matrix, relStyles) = selectedRangeMatrix()
        let previewRows = Array(matrix.prefix(40).map { Array($0.prefix(14)) })
        let snapView = SpreadsheetRangeSnapshotView(rows: previewRows, styles: relStyles)
        let renderer = ImageRenderer(content: snapView)
        renderer.scale = 2.0
        guard let cgImage = renderer.cgImage else { return nil }
        let rep = NSBitmapImageRep(cgImage: cgImage)
        return rep.representation(using: .png, properties: [:])
    }

    private func copySelectedRangeAsPNGImage() {
        guard let pngData = renderSelectedRangePNGData(), let img = NSImage(data: pngData) else { return }
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.writeObjects([img])
        showLocalToast(loc.text(es: "Rango copiado como imagen PNG", en: "Range copied as PNG image"))
    }

    private func exportSelectedRange(as format: ExportFormat) {
        let (matrix, _) = selectedRangeMatrix()
        let baseURL = fileURL ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("\(table.sheetName)_range.\(format.ext)")
        guard let dest = OfficeSavePanelHelper.chooseCopyDestination(
            originalURL: baseURL.deletingPathExtension().appendingPathExtension(format.ext),
            preferredExtension: format.ext,
            title: loc.text(es: "Exportar rango (\(activeCellLabel)) a .\(format.ext)", en: "Export Range (\(activeCellLabel)) as .\(format.ext)")
        ) else { return }
        do {
            switch format {
            case .csv:
                try CSVDocumentEngine.save(rows: matrix, delimiter: ",", alwaysQuote: csvAlwaysQuote, to: dest)
            case .markdown:
                try CSVDocumentEngine.formatAsMarkdownTable(rows: matrix, firstRowIsHeader: matrix.count > 1)
                    .write(to: dest, atomically: true, encoding: .utf8)
            case .json:
                try CSVDocumentEngine.formatAsJSON(rows: matrix, firstRowIsHeader: matrix.count > 1)
                    .write(to: dest, atomically: true, encoding: .utf8)
            default:
                try CSVDocumentEngine.save(rows: matrix, delimiter: "\t", alwaysQuote: false, to: dest)
            }
            showLocalToast(loc.text(es: "Rango exportado a .\(format.ext)", en: "Range exported as .\(format.ext)"))
        } catch {
            showLocalToast(error.localizedDescription, isError: true)
        }
    }

    private func exportSelectedRangeAsPNGFile() {
        guard let pngData = renderSelectedRangePNGData() else { return }
        let baseURL = fileURL ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("\(table.sheetName)_range.png")
        guard let dest = OfficeSavePanelHelper.chooseCopyDestination(
            originalURL: baseURL.deletingPathExtension().appendingPathExtension("png"),
            preferredExtension: "png",
            title: loc.text(es: "Exportar rango como imagen PNG", en: "Export Selected Range as PNG")
        ) else { return }
        do {
            try pngData.write(to: dest, options: .atomic)
            showLocalToast(loc.text(es: "Rango exportado como PNG", en: "Range exported as PNG"))
        } catch {
            showLocalToast(error.localizedDescription, isError: true)
        }
    }

    private func toggleBoldOnSelection() {
        let coords = activeTargetCoords()
        guard !coords.isEmpty else { return }
        pushUndoSnapshot()
        let targetBold = !activeCellStyle.isBold
        for c in coords {
            var style = table.styles[c] ?? SpreadsheetCellStyle()
            style.isBold = targetBold
            setOrCleanStyle(style, at: c)
        }
        dataVersion &+= 1
        onMarkDirty()
    }

    private func toggleItalicOnSelection() {
        let coords = activeTargetCoords()
        guard !coords.isEmpty else { return }
        pushUndoSnapshot()
        let targetItalic = !activeCellStyle.isItalic
        for c in coords {
            var style = table.styles[c] ?? SpreadsheetCellStyle()
            style.isItalic = targetItalic
            setOrCleanStyle(style, at: c)
        }
        dataVersion &+= 1
        onMarkDirty()
    }

    private func toggleUnderlineOnSelection() {
        let coords = activeTargetCoords()
        guard !coords.isEmpty else { return }
        pushUndoSnapshot()
        let targetUnderline = !activeCellStyle.isUnderline
        for c in coords {
            var style = table.styles[c] ?? SpreadsheetCellStyle()
            style.isUnderline = targetUnderline
            setOrCleanStyle(style, at: c)
        }
        dataVersion &+= 1
        onMarkDirty()
    }

    private func setAlignmentOnSelection(_ align: SpreadsheetCellAlignment) {
        let coords = activeTargetCoords()
        guard !coords.isEmpty else { return }
        pushUndoSnapshot()
        for c in coords {
            var style = table.styles[c] ?? SpreadsheetCellStyle()
            style.alignment = align
            setOrCleanStyle(style, at: c)
        }
        dataVersion &+= 1
        onMarkDirty()
    }

    private func applyColorToSelection(hex: String?, isBackground: Bool) {
        let coords = activeTargetCoords()
        guard !coords.isEmpty else { return }
        pushUndoSnapshot()
        for c in coords {
            var style = table.styles[c] ?? SpreadsheetCellStyle()
            if isBackground {
                style.fillColorHex = hex
            } else {
                style.textColorHex = hex
            }
            setOrCleanStyle(style, at: c)
        }
        dataVersion &+= 1
        onMarkDirty()
    }

    private func clearFormattingOnSelection() {
        let coords = activeTargetCoords()
        guard !coords.isEmpty else { return }
        pushUndoSnapshot()
        for c in coords {
            table.styles.removeValue(forKey: c)
        }
        dataVersion &+= 1
        onMarkDirty()
        showLocalToast(loc.text(es: "Formato limpiado", en: "Formatting cleared"))
    }

    private func applyNumberFormat(_ format: SpreadsheetNumberFormat) {
        commitPendingEdits()
        let coords = activeTargetCoords()
        guard !coords.isEmpty else { return }
        pushUndoSnapshot()
        var formattedCount = 0
        for c in coords {
            let current = table.value(at: c.row, col: c.col)
            let formatted = format.formatValue(current)
            if formatted != current {
                table.setValue(formatted, at: c.row, col: c.col)
                formattedCount += 1
            }
            if showFormattingControls {
                var style = table.styles[c] ?? SpreadsheetCellStyle()
                style.numberFormat = (format == .general) ? nil : format
                setOrCleanStyle(style, at: c)
            }
        }
        recomputeSelectionStats()
        dataVersion &+= 1
        onMarkDirty()
        if formattedCount > 0 {
            showLocalToast(loc.text(es: "Formato aplicado (\(formattedCount))", en: "Format applied (\(formattedCount))"))
        }
    }

    private func setOrCleanStyle(_ style: SpreadsheetCellStyle, at coord: SpreadsheetCellCoord) {
        if style.isDefault {
            table.styles.removeValue(forKey: coord)
        } else {
            table.ensureBounds(row: coord.row, col: coord.col)
            table.styles[coord] = style
        }
    }

    private func adjustZoom(by delta: Int) {
        setZoom(zoomPercent + delta)
    }

    private func setZoom(_ target: Int) {
        let clamped = max(50, min(250, target))
        if let externalZoomPercent {
            externalZoomPercent.wrappedValue = clamped
        } else {
            internalZoomPercent = clamped
        }
    }

    // MARK: - Buscar y Reemplazar (⌘F)

    private func recomputeFindMatches(selectFirst: Bool) {
        let query = findQuery
        guard !query.isEmpty else {
            findMatches = []
            currentFindMatchIndex = 0
            return
        }
        let compareOpts: String.CompareOptions = findCaseSensitive ? [] : [.caseInsensitive, .diacriticInsensitive]
        var matches: [SpreadsheetCellCoord] = []
        for r in cachedVisibleRowIndices {
            guard r >= 0, r < table.rows.count else { continue }
            for c in 0..<min(table.columnCount, table.rows[r].count) {
                if table.rows[r][c].range(of: query, options: compareOpts) != nil {
                    matches.append(SpreadsheetCellCoord(row: r, col: c))
                }
            }
        }
        findMatches = matches
        if matches.isEmpty {
            currentFindMatchIndex = 0
        } else if selectFirst || currentFindMatchIndex >= matches.count {
            currentFindMatchIndex = 0
            focusCell(matches[0])
        }
    }

    private func navigateFindMatch(delta: Int) {
        guard !findMatches.isEmpty else { return }
        let count = findMatches.count
        currentFindMatchIndex = (currentFindMatchIndex + delta + count) % count
        focusCell(findMatches[currentFindMatchIndex])
    }

    private func replaceCurrentMatch() {
        guard !findQuery.isEmpty, !findMatches.isEmpty else { return }
        let idx = min(currentFindMatchIndex, findMatches.count - 1)
        let coord = findMatches[idx]
        let compareOpts: String.CompareOptions = findCaseSensitive ? [] : [.caseInsensitive, .diacriticInsensitive]
        let current = table.value(at: coord.row, col: coord.col)
        let updated = current.replacingOccurrences(of: findQuery, with: replaceQuery, options: compareOpts)
        guard updated != current else { return }
        pushUndoSnapshot()
        table.setValue(updated, at: coord.row, col: coord.col)
        recomputeSelectionStats()
        dataVersion &+= 1
        onMarkDirty()
        recomputeFindMatches(selectFirst: false)
        if !findMatches.isEmpty {
            let nextIdx = min(idx, findMatches.count - 1)
            currentFindMatchIndex = nextIdx
            focusCell(findMatches[nextIdx])
        }
        showLocalToast(loc.text(es: "Coincidencia reemplazada", en: "Match replaced"))
    }

    private func replaceAllMatches() {
        guard !findQuery.isEmpty, !findMatches.isEmpty else { return }
        let compareOpts: String.CompareOptions = findCaseSensitive ? [] : [.caseInsensitive, .diacriticInsensitive]
        pushUndoSnapshot()
        var replacedCount = 0
        for coord in findMatches {
            let current = table.value(at: coord.row, col: coord.col)
            let updated = current.replacingOccurrences(of: findQuery, with: replaceQuery, options: compareOpts)
            if updated != current {
                table.setValue(updated, at: coord.row, col: coord.col)
                replacedCount += 1
            }
        }
        recomputeSelectionStats()
        dataVersion &+= 1
        onMarkDirty()
        recomputeFindMatches(selectFirst: false)
        showLocalToast(loc.text(es: "\(replacedCount) celdas reemplazadas", en: "Replaced \(replacedCount) cells"))
    }

    // MARK: - Exportación (CSV / TSV / JSON / Markdown / HTML / PDF) e Impresión (⌘P)

    private enum ExportFormat {
        case csv, tsv, json, markdown, html, pdf

        var ext: String {
            switch self {
            case .csv: return "csv"
            case .tsv: return "tsv"
            case .json: return "json"
            case .markdown: return "md"
            case .html: return "html"
            case .pdf: return "pdf"
            }
        }
    }

    private func exportTable(as format: ExportFormat) {
        commitPendingEdits()
        let baseURL = fileURL ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("\(table.sheetName).\(format.ext)")
        guard let dest = OfficeSavePanelHelper.chooseCopyDestination(
            originalURL: baseURL.deletingPathExtension().appendingPathExtension(format.ext),
            preferredExtension: format.ext,
            title: loc.text(es: "Exportar «\(table.sheetName)» a .\(format.ext)", en: "Export \"\(table.sheetName)\" as .\(format.ext)")
        ) else { return }

        do {
            let exportRows = table.trimmedRowsForCSV()
            switch format {
            case .csv:
                try CSVDocumentEngine.save(rows: exportRows, delimiter: ",", alwaysQuote: csvAlwaysQuote, to: dest)
            case .tsv:
                try CSVDocumentEngine.save(rows: exportRows, delimiter: "\t", alwaysQuote: false, to: dest)
            case .json:
                let json = CSVDocumentEngine.formatAsJSON(rows: exportRows, firstRowIsHeader: firstRowIsHeader)
                try json.write(to: dest, atomically: true, encoding: .utf8)
            case .markdown:
                let md = CSVDocumentEngine.formatAsMarkdownTable(rows: exportRows, firstRowIsHeader: firstRowIsHeader)
                try md.write(to: dest, atomically: true, encoding: .utf8)
            case .html:
                let trimmedTable = table.trimmedForExport()
                let html = CSVDocumentEngine.formatAsHTMLTable(
                    rows: trimmedTable.rows,
                    title: trimmedTable.sheetName,
                    firstRowIsHeader: firstRowIsHeader,
                    styles: trimmedTable.styles
                )
                try html.write(to: dest, atomically: true, encoding: .utf8)
            case .pdf:
                let printable = buildPrintableTextView()
                let printInfo = NSPrintInfo.shared.copy() as? NSPrintInfo ?? NSPrintInfo.shared
                printInfo.orientation = table.columnCount > 6 ? .landscape : .portrait
                printInfo.topMargin = 36
                printInfo.bottomMargin = 36
                printInfo.leftMargin = 36
                printInfo.rightMargin = 36
                printInfo.horizontalPagination = .fit
                printInfo.verticalPagination = .automatic
                printInfo.isHorizontallyCentered = false
                printInfo.isVerticallyCentered = false

                let pdfData = NSMutableData()
                let op = NSPrintOperation.pdfOperation(
                    with: printable,
                    inside: printable.bounds,
                    to: pdfData,
                    printInfo: printInfo
                )
                op.showsPrintPanel = false
                op.showsProgressPanel = false
                op.run()
                try (pdfData as Data).write(to: dest, options: .atomic)
            }
            showLocalToast(loc.text(es: "Exportado a .\(format.ext)", en: "Exported as .\(format.ext)"))
        } catch {
            showLocalToast(error.localizedDescription, isError: true)
        }
    }

    private func printCurrentTable() {
        commitPendingEdits()
        let printable = buildPrintableTextView()
        let printInfo = NSPrintInfo.shared.copy() as? NSPrintInfo ?? NSPrintInfo.shared
        printInfo.orientation = table.columnCount > 6 ? .landscape : .portrait
        printInfo.isHorizontallyCentered = false
        printInfo.isVerticallyCentered = false
        printInfo.horizontalPagination = .fit
        printInfo.verticalPagination = .automatic

        let op = NSPrintOperation(view: printable, printInfo: printInfo)
        op.showsPrintPanel = true
        op.showsProgressPanel = true
        if let win = NSApp.keyWindow {
            op.runModal(for: win, delegate: nil, didRun: nil, contextInfo: nil)
        } else {
            op.run()
        }
    }

    private func buildPrintableTextView() -> NSTextView {
        let trimmed = table.trimmedForExport()
        let limitedRows = Array(trimmed.rows.prefix(1_500))
        let html = CSVDocumentEngine.formatAsHTMLTable(
            rows: limitedRows,
            title: trimmed.sheetName,
            firstRowIsHeader: firstRowIsHeader,
            styles: trimmed.styles
        )
        let pageWidth: CGFloat = trimmed.columnCount > 6 ? 760 : 560
        let textView = NSTextView(frame: NSRect(x: 0, y: 0, width: pageWidth, height: 800))
        textView.backgroundColor = .white
        textView.drawsBackground = true
        if let data = html.data(using: .utf8),
           let attr = try? NSAttributedString(
            data: data,
            options: [
                .documentType: NSAttributedString.DocumentType.html,
                .characterEncoding: String.Encoding.utf8.rawValue
            ],
            documentAttributes: nil
           ) {
            textView.textStorage?.setAttributedString(attr)
        } else {
            textView.string = CSVDocumentEngine.formatForClipboard(matrix: limitedRows)
        }
        textView.sizeToFit()
        if let layoutManager = textView.layoutManager, let textContainer = textView.textContainer {
            layoutManager.ensureLayout(for: textContainer)
            let used = layoutManager.usedRect(for: textContainer)
            textView.frame = NSRect(x: 0, y: 0, width: max(pageWidth, used.width + 24), height: max(200, used.height + 24))
        }
        return textView
    }

    // MARK: - Helpers

    private func autoFitColumns(initial: Bool) {
        let sampleRows = table.rows.prefix(80)
        var widths: [Int: CGFloat] = [:]
        let totalCols = virtualColumnCount
        for col in 0..<totalCols {
            if initial, let excelWidth = table.columnWidths[col], excelWidth > 0 {
                widths[col] = CGFloat(excelWidth)
                continue
            }
            if col < table.columnCount {
                var maxChars = 6
                for row in sampleRows where col < row.count {
                    maxChars = max(maxChars, min(42, row[col].count))
                }
                let estimated = CGFloat(maxChars) * 7.4 + 26
                widths[col] = min(initial ? 230 : 320, max(78, estimated))
            } else {
                widths[col] = 110
            }
        }
        columnWidths = widths
        columnWidthVersion &+= 1
    }

    private func formatStatNumber(_ value: Double) -> String {
        SpreadsheetEditorFormatters.statNumberFormatter.string(from: NSNumber(value: value)) ?? String(format: "%.2f", value)
    }

    private func showLocalToast(_ message: String, isError: Bool = false) {
        localToast = message
        localToastIsError = isError
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(2.6))
            if localToast == message {
                localToast = nil
                localToastIsError = false
            }
        }
    }
}

public extension SpreadsheetEditorView where ModeRibbon == EmptyView, BottomAccessory == EmptyView {
    init(
        table: Binding<SpreadsheetTableData>,
        fileURL: URL? = nil,
        sheetKey: String = "default",
        isCSVMode: Bool,
        isEditingEnabled: Bool = true,
        isSaveDisabled: Bool = false,
        showFormattingControls: Bool,
        firstRowIsHeader: Binding<Bool>,
        csvDelimiterOption: Binding<CSVDelimiterOption> = .constant(.auto),
        csvAlwaysQuote: Binding<Bool> = .constant(false),
        externalZoomPercent: Binding<Int>? = nil,
        openFindTrigger: UInt64 = 0,
        detectedDelimiterLabel: String? = nil,
        encodingLabel: String? = nil,
        hasUnsavedChanges: Bool,
        statusToast: String?,
        onMarkDirty: @escaping () -> Void,
        onReloadCSVDelimiter: ((CSVDelimiterOption) -> Void)? = nil,
        onSave: @escaping () -> Void,
        onSaveCopy: @escaping () -> Void,
        onExportCSV: (() -> Void)? = nil
    ) {
        self.init(
            table: table,
            fileURL: fileURL,
            sheetKey: sheetKey,
            isCSVMode: isCSVMode,
            isEditingEnabled: isEditingEnabled,
            isSaveDisabled: isSaveDisabled,
            showFormattingControls: showFormattingControls,
            firstRowIsHeader: firstRowIsHeader,
            csvDelimiterOption: csvDelimiterOption,
            csvAlwaysQuote: csvAlwaysQuote,
            externalZoomPercent: externalZoomPercent,
            openFindTrigger: openFindTrigger,
            detectedDelimiterLabel: detectedDelimiterLabel,
            encodingLabel: encodingLabel,
            hasUnsavedChanges: hasUnsavedChanges,
            statusToast: statusToast,
            onMarkDirty: onMarkDirty,
            onReloadCSVDelimiter: onReloadCSVDelimiter,
            onSave: onSave,
            onSaveCopy: onSaveCopy,
            onExportCSV: onExportCSV,
            modeRibbon: { EmptyView() },
            bottomAccessory: { EmptyView() }
        )
    }
}

/// Subvista aislada para la barra de fórmula (`fx`): mantiene su borrador localmente para que
/// tipear en la barra `fx` nunca invalide ni re-evalúe la grilla de celdas ni la barra de herramientas.
private struct SpreadsheetFormulaBarField: View {
    let cellLabel: String
    let externalText: String
    let hasSelection: Bool
    let accentColor: Color
    let placeholder: String
    let applyTitle: String
    let onCommit: (String) -> Void

    @ViewState private var draft: String = ""

    var body: some View {
        HStack(spacing: 8) {
            Text(cellLabel)
                .font(.system(size: 11.5, weight: .bold, design: .monospaced))
                .foregroundStyle(accentColor)
                .frame(minWidth: 52, minHeight: PreviewRibbonPalette.controlHeight, maxHeight: PreviewRibbonPalette.controlHeight)
                .fixedSize(horizontal: true, vertical: false)
                .padding(.horizontal, 8)
                .background(accentColor.opacity(0.11), in: RoundedRectangle(cornerRadius: PreviewRibbonPalette.cornerRadius, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: PreviewRibbonPalette.cornerRadius, style: .continuous).strokeBorder(accentColor.opacity(0.28), lineWidth: 0.75))

            Text("fx")
                .font(.system(size: 12.5, weight: .bold, design: .serif))
                .italic()
                .foregroundStyle(.secondary)

            TextField(placeholder, text: $draft)
                .textFieldStyle(.plain)
                .font(.system(size: 12))
                .foregroundStyle(Color(red: 0x11 / 255.0, green: 0x18 / 255.0, blue: 0x27 / 255.0))
                .padding(.horizontal, 8)
                .frame(height: PreviewRibbonPalette.controlHeight)
                .background(Color.white, in: RoundedRectangle(cornerRadius: PreviewRibbonPalette.cornerRadius, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: PreviewRibbonPalette.cornerRadius, style: .continuous).stroke(Color(red: 0xD1 / 255.0, green: 0xD5 / 255.0, blue: 0xDB / 255.0), lineWidth: 0.9))
                .environment(\.colorScheme, .light)
                .onSubmit {
                    onCommit(draft)
                }

            if hasSelection {
                PreviewRibbonPillButton(applyTitle, variant: .standard, accentColor: accentColor) {
                    onCommit(draft)
                }
            }
        }
        .onAppear {
            draft = externalText
        }
        .onChange(of: externalText) { _, newValue in
            if draft != newValue {
                draft = newValue
            }
        }
    }
}

// MARK: - Helpers Fuera del Tipo Genérico (Filtrado, Gráficos Canvas y Captura PNG de Rango)

private enum SpreadsheetRowFilterHelper {
    nonisolated static func filterRowIndices(
        rows: [[String]],
        startRow: Int,
        query: String,
        columnFilters: [Int: Set<String>]
    ) -> [Int] {
        guard rows.count > startRow else { return [] }
        var matched: [Int] = []
        matched.reserveCapacity(min(rows.count - startRow, 512))

        for rIdx in startRow..<rows.count {
            let row = rows[rIdx]
            var passesColumnFilters = true
            for (col, allowed) in columnFilters {
                let cellVal = (col < row.count ? row[col] : "").trimmingCharacters(in: .whitespacesAndNewlines)
                if !allowed.contains(cellVal) {
                    passesColumnFilters = false
                    break
                }
            }
            guard passesColumnFilters else { continue }

            if !query.isEmpty {
                var found = false
                for cell in row {
                    if cell.range(of: query, options: [.caseInsensitive, .diacriticInsensitive]) != nil {
                        found = true
                        break
                    }
                }
                guard found else { continue }
            }
            matched.append(rIdx)
        }
        return matched
    }
}

private struct SpreadsheetQuickChartCanvasView: View {
    let kind: SpreadsheetQuickChartKind
    let data: [SpreadsheetChartDatum]

    private let palette: [Color] = [
        Color(red: 0.094, green: 0.353, blue: 0.741), // Office Blue
        Color(red: 0.063, green: 0.486, blue: 0.255), // Excel Green
        Color(red: 0.929, green: 0.490, blue: 0.192), // Orange
        Color(red: 0.439, green: 0.282, blue: 0.690), // Purple
        Color(red: 0.859, green: 0.267, blue: 0.216), // Red
        Color(red: 0.063, green: 0.635, blue: 0.686), // Teal
        Color(red: 0.945, green: 0.706, blue: 0.133)  // Amber
    ]

    var body: some View {
        Canvas { context, size in
            guard !data.isEmpty else { return }
            let padLeft: CGFloat = 34
            let padRight: CGFloat = 14
            let padTop: CGFloat = 14
            let padBottom: CGFloat = 28
            let plotRect = CGRect(
                x: padLeft,
                y: padTop,
                width: max(20, size.width - padLeft - padRight),
                height: max(20, size.height - padTop - padBottom)
            )

            switch kind {
            case .bar:
                drawBarChart(context: &context, plotRect: plotRect)
            case .line:
                drawLineChart(context: &context, plotRect: plotRect)
            case .pie:
                drawPieChart(context: &context, size: size)
            }
        }
    }

    private func drawAxes(context: inout GraphicsContext, plotRect: CGRect, minVal: Double, maxVal: Double) {
        let gridSteps = 4
        for i in 0...gridSteps {
            let t = CGFloat(i) / CGFloat(gridSteps)
            let y = plotRect.maxY - t * plotRect.height
            var line = Path()
            line.move(to: CGPoint(x: plotRect.minX, y: y))
            line.addLine(to: CGPoint(x: plotRect.maxX, y: y))
            context.stroke(line, with: .color(Color.black.opacity(i == 0 ? 0.22 : 0.08)), lineWidth: i == 0 ? 1 : 0.6)

            let tickVal = minVal + (maxVal - minVal) * Double(t)
            let txt = Text(shortNumber(tickVal))
                .font(.system(size: 8.5).monospacedDigit())
                .foregroundStyle(Color(red: 0.35, green: 0.38, blue: 0.42))
            context.draw(txt, at: CGPoint(x: plotRect.minX - 4, y: y), anchor: .trailing)
        }
    }

    private func drawBarChart(context: inout GraphicsContext, plotRect: CGRect) {
        let minVal = min(0, data.map(\.value).min() ?? 0)
        let maxVal = max(0.0001, data.map(\.value).max() ?? 1)
        let span = max(0.0001, maxVal - minVal)
        drawAxes(context: &context, plotRect: plotRect, minVal: minVal, maxVal: maxVal)

        let zeroY = plotRect.maxY - CGFloat((0 - minVal) / span) * plotRect.height
        let stepW = plotRect.width / CGFloat(max(1, data.count))
        let barW = max(6, min(32, stepW * 0.65))

        for (idx, item) in data.enumerated() {
            let cx = plotRect.minX + stepW * (CGFloat(idx) + 0.5)
            let valY = plotRect.maxY - CGFloat((item.value - minVal) / span) * plotRect.height
            let rect = CGRect(
                x: cx - barW * 0.5,
                y: min(valY, zeroY),
                width: barW,
                height: max(1.5, abs(valY - zeroY))
            )
            let color = palette[idx % palette.count]
            context.fill(Path(roundedRect: rect, cornerRadius: 3), with: .color(color))

            if data.count <= 10 || idx % max(1, data.count / 6) == 0 {
                let lbl = Text(String(item.label.prefix(8)))
                    .font(.system(size: 8.5))
                    .foregroundStyle(Color(red: 0.30, green: 0.33, blue: 0.38))
                context.draw(lbl, at: CGPoint(x: cx, y: plotRect.maxY + 12), anchor: .center)
            }
        }
    }

    private func drawLineChart(context: inout GraphicsContext, plotRect: CGRect) {
        let minVal = data.map(\.value).min() ?? 0
        let maxVal = data.map(\.value).max() ?? 1
        let span = max(0.0001, maxVal - minVal)
        let paddedMin = minVal - span * 0.08
        let paddedMax = maxVal + span * 0.08
        let totalSpan = max(0.0001, paddedMax - paddedMin)
        drawAxes(context: &context, plotRect: plotRect, minVal: paddedMin, maxVal: paddedMax)

        var linePath = Path()
        var points: [CGPoint] = []
        for (idx, item) in data.enumerated() {
            let x: CGFloat = data.count == 1
                ? plotRect.midX
                : plotRect.minX + (CGFloat(idx) / CGFloat(data.count - 1)) * plotRect.width
            let y = plotRect.maxY - CGFloat((item.value - paddedMin) / totalSpan) * plotRect.height
            let pt = CGPoint(x: x, y: y)
            points.append(pt)
            if idx == 0 { linePath.move(to: pt) } else { linePath.addLine(to: pt) }
        }
        context.stroke(linePath, with: .color(palette[0]), style: StrokeStyle(lineWidth: 2.2, lineCap: .round, lineJoin: .round))

        for (idx, pt) in points.enumerated() {
            let dot = CGRect(x: pt.x - 3.2, y: pt.y - 3.2, width: 6.4, height: 6.4)
            context.fill(Path(ellipseIn: dot), with: .color(Color.white))
            context.stroke(Path(ellipseIn: dot), with: .color(palette[0]), lineWidth: 2)
            if data.count <= 8 || idx % max(1, data.count / 5) == 0 {
                let lbl = Text(String(data[idx].label.prefix(8)))
                    .font(.system(size: 8.5))
                    .foregroundStyle(Color(red: 0.30, green: 0.33, blue: 0.38))
                context.draw(lbl, at: CGPoint(x: pt.x, y: plotRect.maxY + 12), anchor: .center)
            }
        }
    }

    private func drawPieChart(context: inout GraphicsContext, size: CGSize) {
        let positives = data.map { (label: $0.label, value: abs($0.value)) }.filter { $0.value > 0 }
        let total = positives.reduce(0.0) { $0 + $1.value }
        guard total > 0 else { return }

        let radius = min(size.width * 0.32, size.height * 0.40)
        let center = CGPoint(x: size.width * 0.34, y: size.height * 0.5)
        var startAngle = -Double.pi / 2

        for (idx, item) in positives.prefix(8).enumerated() {
            let sweep = (item.value / total) * 2.0 * Double.pi
            var path = Path()
            path.move(to: center)
            path.addArc(center: center, radius: radius, startAngle: .radians(startAngle), endAngle: .radians(startAngle + sweep), clockwise: false)
            path.closeSubpath()
            let color = palette[idx % palette.count]
            context.fill(path, with: .color(color))
            context.stroke(path, with: .color(Color.white), lineWidth: 1.5)
            startAngle += sweep

            // Leyenda a la derecha
            let legendX = size.width * 0.65
            let legendY = 24 + CGFloat(idx) * 20
            if legendY < size.height - 12 {
                let swatch = CGRect(x: legendX, y: legendY - 4, width: 9, height: 9)
                context.fill(Path(roundedRect: swatch, cornerRadius: 2), with: .color(color))
                let pct = Int(((item.value / total) * 100.0).rounded())
                let txt = Text("\(String(item.label.prefix(12))) (\(pct)%)")
                    .font(.system(size: 9.5))
                    .foregroundStyle(Color(red: 0.15, green: 0.18, blue: 0.22))
                context.draw(txt, at: CGPoint(x: legendX + 14, y: legendY), anchor: .leading)
            }
        }
    }

    private func shortNumber(_ v: Double) -> String {
        if abs(v) >= 1_000_000 { return String(format: "%.1fM", v / 1_000_000) }
        if abs(v) >= 1_000 { return String(format: "%.1fk", v / 1_000) }
        if v.rounded() == v { return String(format: "%.0f", v) }
        return String(format: "%.1f", v)
    }
}

private struct SpreadsheetRangeSnapshotView: View {
    let rows: [[String]]
    let styles: [SpreadsheetCellCoord: SpreadsheetCellStyle]

    var body: some View {
        let colCount = max(1, rows.map(\.count).max() ?? 1)
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(rows.enumerated()), id: \.offset) { rIdx, row in
                HStack(spacing: 0) {
                    ForEach(0..<colCount, id: \.self) { cIdx in
                        let val = cIdx < row.count ? row[cIdx] : ""
                        let st = styles[SpreadsheetCellCoord(row: rIdx, col: cIdx)]
                        let bg: Color = {
                            if let hex = st?.fillColorHex, let ns = OfficeColorCodec.nsColor(fromHex: hex) {
                                return Color(nsColor: ns)
                            }
                            return rIdx == 0 ? Color(red: 0.95, green: 0.96, blue: 0.97) : Color.white
                        }()
                        let fg: Color = {
                            if let hex = st?.textColorHex, let ns = OfficeColorCodec.nsColor(fromHex: hex) {
                                return Color(nsColor: ns)
                            }
                            return Color(red: 0.10, green: 0.12, blue: 0.16)
                        }()
                        Text(val)
                            .font(.system(size: 11.5, weight: (st?.isBold == true || rIdx == 0) ? .semibold : .regular))
                            .foregroundStyle(fg)
                            .lineLimit(1)
                            .frame(minWidth: 72, maxWidth: 160, alignment: st?.alignment == .trailing ? .trailing : (st?.alignment == .center ? .center : .leading))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 5)
                            .background(bg)
                            .overlay(Rectangle().stroke(Color(red: 0.82, green: 0.84, blue: 0.87), lineWidth: 0.5))
                    }
                }
            }
        }
        .padding(8)
        .background(Color.white)
        .environment(\.colorScheme, .light)
    }
}
