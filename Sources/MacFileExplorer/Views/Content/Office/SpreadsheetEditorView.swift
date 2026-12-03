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
    @ViewState private var gridFontSize: Double = 12
    @ViewState private var internalZoomPercent: Int = 100
    @ViewState private var showGridlines: Bool = true
    @ViewState private var showZebraStriping: Bool = true
    @ViewState private var isFormatBarExpanded: Bool = true

    // Buscar y reemplazar en línea
    @ViewState private var isFindReplaceVisible: Bool = false
    @ViewState private var findQuery: String = ""
    @ViewState private var replaceQuery: String = ""
    @ViewState private var findCaseSensitive: Bool = false
    @ViewState private var findMatches: [SpreadsheetCellCoord] = []
    @ViewState private var currentFindMatchIndex: Int = 0

    // Popovers interactivos (Renombrar encabezado, Rellenar vacíos, Estadísticas/Resumen)
    @ViewState private var isRenameHeaderPresented: Bool = false
    @ViewState private var renameHeaderDraft: String = ""
    @ViewState private var isFillEmptyPresented: Bool = false
    @ViewState private var fillEmptyDraft: String = "0"
    @ViewState private var isStatsPopoverPresented: Bool = false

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

    private var displayedFontFamilyName: String {
        if showFormattingControls, let cellFam = activeCellStyle.fontFamily, !cellFam.isEmpty {
            return cellFam
        }
        return gridFontFamily.familyName
    }

    private var displayedFontSize: Double {
        if showFormattingControls, let cellSize = activeCellStyle.fontSize, cellSize > 0 {
            return cellSize
        }
        return gridFontSize
    }

    private var effectiveBadgeText: String {
        if !isEditingEnabled {
            return loc.text(es: "Solo lectura", en: "Read-Only")
        }
        if isCSVMode {
            return fileURL?.pathExtension.lowercased() == "tsv" ? "TSV" : "CSV"
        }
        return "Excel"
    }

    public var body: some View {
        VStack(spacing: 0) {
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
        .background {
            hiddenEditorShortcuts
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

            if isEditingEnabled {
                Button("") { performUndo() }.keyboardShortcut("z", modifiers: [.command])
                Button("") { performRedo() }.keyboardShortcut("z", modifiers: [.command, .shift])
                Button("") { cutSelectedCellsToClipboard() }.keyboardShortcut("x", modifiers: [.command])
                Button("") { pasteClipboardIntoSelection() }.keyboardShortcut("v", modifiers: [.command])
            }

            Button("") { copySelectedCellsToClipboard() }.keyboardShortcut("c", modifiers: [.command])
            Button("") {
                isFindReplaceVisible = true
                isFindFieldFocused = true
            }.keyboardShortcut("f", modifiers: [.command])
            Button("") { printCurrentTable() }.keyboardShortcut("p", modifiers: [.command])

            // Zoom rápido (⌘+ / ⌘- / ⌘0)
            Button("") { adjustZoom(by: 25) }.keyboardShortcut("=", modifiers: [.command])
            Button("") { adjustZoom(by: 25) }.keyboardShortcut("+", modifiers: [.command])
            Button("") { adjustZoom(by: -25) }.keyboardShortcut("-", modifiers: [.command])
            Button("") { setZoom(100) }.keyboardShortcut("0", modifiers: [.command])

            if isEditingEnabled && showFormattingControls {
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

    private var unifiedRibbon: some View {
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
            disabled: !isEditingEnabled || currentUndoStack.isEmpty
        ) {
            performUndo()
        }
        PreviewRibbonIconButton(
            "arrow.uturn.forward",
            accentColor: accentColor,
            help: loc.text(es: "Rehacer (⇧⌘Z)", en: "Redo (⇧⌘Z)"),
            disabled: !isEditingEnabled || currentRedoStack.isEmpty
        ) {
            performRedo()
        }

        PreviewRibbonDivider()

        // 3. Menú unificado de Copiar (incluye Cortar/Pegar y múltiples formatos)
        PreviewCopyActionMenu(
            help: loc.text(es: "Copiar celdas, fila, tabla o formato (⌘C)", en: "Copy cells, row, table, or format (⌘C)")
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

            if isEditingEnabled {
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

        // 5. Buscar y Reemplazar (⌘F) + Estadísticas rápidas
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
            help: loc.text(es: "Estadísticas de la hoja y columna activa", en: "Sheet & active column statistics")
        ) {
            isStatsPopoverPresented.toggle()
        }
        .popover(isPresented: $isStatsPopoverPresented, arrowEdge: .bottom) {
            sheetStatsPopoverContent
        }

        // 6. Selector compacto Editor / Original (en Excel, idéntico a Word y PowerPoint)
        if hasModeRibbon {
            PreviewRibbonDivider()
            modeRibbon
        }

        PreviewRibbonDivider()

        // 7. Menú categorizado «Herramientas» (20+ herramientas reales de Excel y CSV)
        moreToolsMenu
    }

    @ViewBuilder
    private var secondaryRibbonRow: some View {
        // 1. Tipografía estilo Office (Familia + Tamaño + A- / A+, idéntico a Word)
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

        PreviewRibbonDivider(height: 14)

        // 2. Bloque de formato de celda (Excel)
        if showFormattingControls && isEditingEnabled {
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
            }

            PreviewRibbonDivider(height: 14)

            // Color de texto y relleno con PreviewRibbonColorPicker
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

            PreviewRibbonDivider(height: 14)

            // Alineación horizontal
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

            PreviewRibbonDivider(height: 14)
        }

        // Formato numérico (General, Moneda $, Porcentaje %, Entero, 2 Decimales, Miles)
        if isEditingEnabled {
            PreviewRibbonMenu(
                loc.text(es: "Número", en: "Number"),
                systemName: "number",
                accentColor: accentColor,
                help: loc.text(es: "Aplicar formato numérico a las celdas seleccionadas", en: "Apply number format to selected cells")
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

            PreviewRibbonDivider(height: 14)

            // Filas y Columnas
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
                .popover(isPresented: $isRenameHeaderPresented, arrowEdge: .bottom) {
                    renameHeaderPopoverContent
                }
            }

            PreviewRibbonDivider(height: 14)
        }

        // Ordenar y Auto-ajustar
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
                "arrow.left.and.right.text.vertical",
                accentColor: accentColor,
                help: loc.text(es: "Auto-ajustar ancho de columnas", en: "Auto-Fit Column Widths")
            ) {
                autoFitColumns(initial: false)
                showLocalToast(loc.text(es: "Columnas auto-ajustadas", en: "Columns auto-fitted"))
            }
        }

        PreviewRibbonDivider(height: 14)

        // Fórmulas rápidas de columna (Σ)
        PreviewRibbonMenu(
            "Σ",
            systemName: "sum",
            accentColor: accentColor,
            help: loc.text(es: "Fórmulas rápidas de columna y resumen", en: "Quick column formulas & summary")
        ) {
            if isEditingEnabled {
                Section(loc.text(es: "Insertar fórmula al final de la columna", en: "Insert Formula Below Column")) {
                    Button(loc.text(es: "Suma (SUM)", en: "Sum (SUM)")) { insertColumnFormula("SUM") }
                    Button(loc.text(es: "Promedio (AVERAGE)", en: "Average (AVERAGE)")) { insertColumnFormula("AVERAGE") }
                    Button(loc.text(es: "Mínimo (MIN)", en: "Minimum (MIN)")) { insertColumnFormula("MIN") }
                    Button(loc.text(es: "Máximo (MAX)", en: "Maximum (MAX)")) { insertColumnFormula("MAX") }
                    Button(loc.text(es: "Conteo numérico (COUNT)", en: "Numeric Count (COUNT)")) { insertColumnFormula("COUNT") }
                }
                Divider()
            }
            Button {
                isStatsPopoverPresented = true
            } label: {
                Label(loc.text(es: "Ver resumen de columna y hoja…", en: "View Column & Sheet Summary…"), systemImage: "chart.bar.xaxis")
            }
        }

        PreviewRibbonDivider(height: 14)

        // Opciones visuales de la grilla (Encabezado fijo, Cuadrícula, Zebra, Ajustar texto)
        HStack(spacing: PreviewRibbonPalette.groupSpacing) {
            PreviewRibbonToggleButton(
                "pin.fill",
                title: loc.text(es: "Inmovilizar", en: "Freeze"),
                isOn: $firstRowIsHeader,
                accentColor: accentColor,
                help: loc.text(es: "Inmovilizar la primera fila como encabezado fijo", en: "Freeze top row as sticky column headers")
            )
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
            PreviewRibbonToggleButton(
                "text.justify.left",
                isOn: $wrapText,
                accentColor: accentColor,
                help: loc.text(es: "Ajustar texto en varias líneas (Wrap)", en: "Wrap text in cells")
            )
        }

        // Controles específicos de CSV (Delimitador + Comillas)
        if isCSVMode {
            PreviewRibbonDivider(height: 14)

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

        // Botón oculto/ancla para el popover de "Rellenar celdas vacías"
        Color.clear
            .frame(width: 1, height: 1)
            .popover(isPresented: $isFillEmptyPresented, arrowEdge: .bottom) {
                fillEmptyCellsPopoverContent
            }
    }

    private var moreToolsMenu: some View {
        PreviewMoreToolsMenu(
            help: loc.text(es: "Más herramientas de hoja, limpieza y exportación", en: "More spreadsheet, cleanup & export tools")
        ) {
            if isEditingEnabled {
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

                Section(loc.text(es: "Limpieza y Transformación de Datos", en: "Data Cleanup & Transform")) {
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
                        Button { clearFormattingOnSelection() } label: {
                            Label(loc.text(es: "Limpiar formato de selección", en: "Clear Selection Formatting"), systemImage: "eraser")
                        }
                    }
                }

                Section(loc.text(es: "Fórmulas Rápidas de Columna", en: "Quick Column Formulas")) {
                    Button("SUM") { insertColumnFormula("SUM") }
                    Button("AVERAGE") { insertColumnFormula("AVERAGE") }
                    Button("MIN") { insertColumnFormula("MIN") }
                    Button("MAX") { insertColumnFormula("MAX") }
                    Button("COUNT") { insertColumnFormula("COUNT") }
                }
            }

            Section(loc.text(es: "Vista y Ordenamiento", en: "View & Sort")) {
                Button { sortByColumn(selectedCell?.col ?? 0, direction: .ascending) } label: {
                    Label(loc.text(es: "Ordenar columna A → Z", en: "Sort Column A → Z"), systemImage: "arrow.up")
                }
                Button { sortByColumn(selectedCell?.col ?? 0, direction: .descending) } label: {
                    Label(loc.text(es: "Ordenar columna Z → A", en: "Sort Column Z → A"), systemImage: "arrow.down")
                }
                Button { firstRowIsHeader.toggle() } label: {
                    Label(
                        firstRowIsHeader
                            ? loc.text(es: "Desinmovilizar fila superior", en: "Unfreeze Header Row")
                            : loc.text(es: "Inmovilizar fila superior", en: "Freeze Header Row"),
                        systemImage: "pin"
                    )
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
                Button { isStatsPopoverPresented = true } label: {
                    Label(loc.text(es: "Estadísticas de hoja y columna…", en: "Sheet & Column Statistics…"), systemImage: "chart.bar.xaxis")
                }
            }

            Section(loc.text(es: "Exportar e Imprimir", en: "Export & Print")) {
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

    // MARK: - Barra Inline de Buscar y Reemplazar (⌘F)

    private var findAndReplaceBar: some View {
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
                        .foregroundStyle(.secondary)
                    TextField(loc.text(es: "Buscar en celdas…", en: "Find in cells…"), text: $findQuery)
                        .textFieldStyle(.plain)
                        .font(.system(size: 12))
                        .frame(width: 150)
                        .focused($isFindFieldFocused)
                        .onSubmit {
                            navigateFindMatch(delta: 1)
                        }
                    if !matchStatusText.isEmpty {
                        Text(matchStatusText)
                            .font(.system(size: 10.5, weight: .medium).monospacedDigit())
                            .foregroundStyle(findMatches.isEmpty ? Color.orange : Color.secondary)
                    }
                    if !findQuery.isEmpty {
                        Button {
                            findQuery = ""
                            findMatches = []
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .font(.system(size: 11.5))
                                .foregroundStyle(.secondary)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 8)
                .frame(height: PreviewRibbonPalette.controlHeight)
                .background(PreviewRibbonPalette.controlFill, in: RoundedRectangle(cornerRadius: PreviewRibbonPalette.cornerRadius, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: PreviewRibbonPalette.cornerRadius, style: .continuous).strokeBorder(PreviewRibbonPalette.controlStroke, lineWidth: 0.75))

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

                if isEditingEnabled {
                    PreviewRibbonDivider(height: 14)

                    TextField(loc.text(es: "Reemplazar con…", en: "Replace with…"), text: $replaceQuery)
                        .textFieldStyle(.plain)
                        .font(.system(size: 12))
                        .padding(.horizontal, 8)
                        .frame(width: 145, height: PreviewRibbonPalette.controlHeight)
                        .background(PreviewRibbonPalette.controlFill, in: RoundedRectangle(cornerRadius: PreviewRibbonPalette.cornerRadius, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: PreviewRibbonPalette.cornerRadius, style: .continuous).strokeBorder(PreviewRibbonPalette.controlStroke, lineWidth: 0.75))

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
        .background(PreviewRibbonPalette.secondaryRowBackground)
    }

    // MARK: - Barra de Fórmula (fx) + Filtro Rápido de Filas

    private var formulaAndFilterStripBar: some View {
        HStack(spacing: 8) {
            if isEditingEnabled {
                SpreadsheetFormulaBarField(
                    cellLabel: activeCellLabel,
                    externalText: activeCellEditableText,
                    hasSelection: selectedCell != nil,
                    accentColor: accentColor,
                    placeholder: loc.text(es: "Valor o fórmula (ej. =SUM(B2:B20))…", en: "Cell value or formula (e.g. =SUM(B2:B20))…"),
                    applyTitle: loc.text(es: "Aplicar", en: "Apply"),
                    onCommit: { newValue in
                        applyFormulaBarEdit(newValue)
                    }
                )
            } else {
                Text(activeCellLabel)
                    .font(.system(size: 11.5, weight: .bold, design: .monospaced))
                    .foregroundStyle(accentColor)
                    .frame(minWidth: 52, minHeight: PreviewRibbonPalette.controlHeight, maxHeight: PreviewRibbonPalette.controlHeight)
                    .padding(.horizontal, 8)
                    .background(accentColor.opacity(0.11), in: RoundedRectangle(cornerRadius: PreviewRibbonPalette.cornerRadius, style: .continuous))

                Text(activeCellEditableText)
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.tail)

                Spacer(minLength: 8)
            }

            PreviewRibbonDivider(height: 16)

            // Filtro rápido en vivo siempre accesible sin saturar la Fila 1
            PreviewRibbonSearchField(
                text: $searchQuery,
                placeholder: loc.text(es: "Filtrar filas…", en: "Filter rows…"),
                matchStatus: searchQuery.isEmpty ? nil : "\(cachedVisibleRowIndices.count)",
                width: 140
            )
        }
        .padding(.horizontal, PreviewRibbonPalette.rowHorizontalPadding)
        .padding(.vertical, 5)
        .background(Color(nsColor: .controlBackgroundColor).opacity(0.55))
    }

    // MARK: - Grilla Nativa AppKit (`NSTableView`) de Alto Rendimiento (120 FPS)

    private var spreadsheetGrid: some View {
        ZStack {
            NativeSpreadsheetGridView(
                table: table,
                visibleRowIndices: cachedVisibleRowIndices,
                displayColumnCount: virtualColumnCount,
                firstRowIsHeader: firstRowIsHeader,
                isEditingEnabled: isEditingEnabled,
                wrapText: wrapText,
                fontFamily: gridFontFamily,
                fontSize: gridFontSize,
                zoomPercent: zoomPercent,
                showGridlines: showGridlines,
                showZebraStriping: showZebraStriping,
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
                }
            )

            if cachedVisibleRowIndices.isEmpty && !searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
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
        if !searchQuery.isEmpty {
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
        let colStats = SpreadsheetTableData.computeStats(for: colValues)

        let totalCells = table.rows.count * table.columnCount
        var nonEmptyTotal = 0
        for row in table.rows {
            for cell in row where !cell.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                nonEmptyTotal += 1
            }
        }

        return VStack(alignment: .leading, spacing: 10) {
            Label(
                loc.text(es: "Estadísticas de «\(table.sheetName)»", en: "Statistics for \"\(table.sheetName)\""),
                systemImage: "chart.bar.xaxis"
            )
            .font(.system(size: 12.5, weight: .semibold))

            Divider()

            VStack(alignment: .leading, spacing: 4) {
                statRow(loc.text(es: "Filas totales", en: "Total Rows"), "\(table.rows.count)")
                statRow(loc.text(es: "Columnas", en: "Columns"), "\(table.columnCount)")
                statRow(loc.text(es: "Celdas con datos", en: "Non-Empty Cells"), "\(nonEmptyTotal) / \(totalCells)")
                statRow(loc.text(es: "Fórmulas", en: "Formulas"), "\(table.formulas.count)")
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

            Divider()

            Text(loc.text(es: "Columna activa: \(colHeader)", en: "Active Column: \(colHeader)"))
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(.secondary)

            VStack(alignment: .leading, spacing: 4) {
                statRow(loc.text(es: "Valores no vacíos", en: "Non-Empty"), "\(colStats.nonEmptyCount)")
                statRow(loc.text(es: "Valores numéricos", en: "Numeric Values"), "\(colStats.numericCount)")
                if colStats.numericCount > 0 {
                    statRow(loc.text(es: "Suma (SUM)", en: "Sum (SUM)"), formatStatNumber(colStats.sum))
                    statRow(loc.text(es: "Promedio (AVG)", en: "Average (AVG)"), formatStatNumber(colStats.average))
                    statRow(loc.text(es: "Mínimo (MIN)", en: "Minimum (MIN)"), formatStatNumber(colStats.min))
                    statRow(loc.text(es: "Máximo (MAX)", en: "Maximum (MAX)"), formatStatNumber(colStats.max))
                }
            }
        }
        .padding(14)
        .frame(width: 260)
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
        autoFitColumns(initial: true)
        rebuildFilteredRows(immediate: true)
        selectedDisplayRect = cachedVisibleRowIndices.isEmpty
            ? nil
            : SpreadsheetDisplayRect(anchorRow: 0, anchorCol: 0, endRow: 0, endCol: 0)
        recomputeSelectionStats()
        dataVersion &+= 1
        selectionVersion &+= 1
    }

    private func rebuildFilteredRows(immediate: Bool) {
        searchDebounceTask?.cancel()
        let startRow = dataStartRowIndex
        let query = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)

        if query.isEmpty {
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
            cachedVisibleRowIndices = Self.filterRowIndices(rows: table.rows, startRow: startRow, query: query)
            syncDisplayRectAfterRowChange()
            dataVersion &+= 1
            return
        }

        let rowsSnapshot = table.rows
        searchDebounceTask = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(90))
            guard !Task.isCancelled else { return }
            let matched = await Task.detached(priority: .userInitiated) {
                Self.filterRowIndices(rows: rowsSnapshot, startRow: startRow, query: query)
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

    private nonisolated static func filterRowIndices(rows: [[String]], startRow: Int, query: String) -> [Int] {
        guard rows.count > startRow else { return [] }
        var matched: [Int] = []
        matched.reserveCapacity(min(rows.count - startRow, 512))
        for rIdx in startRow..<rows.count {
            let row = rows[rIdx]
            var found = false
            for cell in row {
                if cell.range(of: query, options: [.caseInsensitive, .diacriticInsensitive]) != nil {
                    found = true
                    break
                }
            }
            if found {
                matched.append(rIdx)
            }
        }
        return matched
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
        if table.rows.count != prevRows || table.columnCount != prevCols {
            rebuildFilteredRows(immediate: true)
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
        let matched = PreviewFontFamily.matching(familyName: familyName)
        if showFormattingControls && isEditingEnabled {
            let coords = activeTargetCoords()
            if !coords.isEmpty {
                let prevRows = table.rows.count
                let prevCols = table.columnCount
                pushUndoSnapshot()
                for c in coords {
                    var style = table.styles[c] ?? SpreadsheetCellStyle()
                    style.fontFamily = (matched == .system) ? nil : matched.familyName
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
        }
    }

    private func applyFontSize(_ size: Double) {
        let clamped = min(36, max(8, size))
        if showFormattingControls && isEditingEnabled {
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
                let pdfData = printable.dataWithPDF(inside: printable.bounds)
                try pdfData.write(to: dest, options: .atomic)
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
