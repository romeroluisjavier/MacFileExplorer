import AppKit
import SwiftUI

// MARK: - Paleta Fija de Hoja Blanca Estilo Microsoft Excel (siempre legible en Modo Claro y Modo Oscuro)

@MainActor
private enum SpreadsheetPaperTheme {
    static let aquaAppearance: NSAppearance? = NSAppearance(named: .aqua)
    static let paperBackground = NSColor.white
    static let headerBackground = NSColor(srgbRed: 0xF3 / 255.0, green: 0xF4 / 255.0, blue: 0xF6 / 255.0, alpha: 1.0) // #F3F4F6
    static let gridlineColor = NSColor(srgbRed: 0xD1 / 255.0, green: 0xD5 / 255.0, blue: 0xDB / 255.0, alpha: 1.0)    // #D1D5DB
    static let zebraTint = NSColor(srgbRed: 0xF8 / 255.0, green: 0xFA / 255.0, blue: 0xFC / 255.0, alpha: 1.0)        // #F8FAFC
    static let defaultInk = NSColor(srgbRed: 0x11 / 255.0, green: 0x18 / 255.0, blue: 0x27 / 255.0, alpha: 1.0)       // #111827
    static let rowNumberInk = NSColor(srgbRed: 0x4B / 255.0, green: 0x55 / 255.0, blue: 0x63 / 255.0, alpha: 1.0)     // #4B5563
    static let editAccent = NSColor(srgbRed: 0.12, green: 0.45, blue: 0.92, alpha: 1.0)
}

// MARK: - Grilla Nativa AppKit (`NSTableView`) de Alto Rendimiento (120 FPS) para CSV y Excel

/// Reemplaza la grilla SwiftUI 2D por un `NSTableView` nativo con reciclado real de celdas,
/// encabezados fijos redimensionables/ordenables, selección rectangular arrastrando con el mouse
/// (celdas, filas desde `#` y columnas desde encabezados) con auto-scroll suave,
/// navegación por teclado (flechas/Tab/Enter) y edición en línea a 120 FPS.
enum SpreadsheetContextMenuAction {
    case cut
    case copy
    case paste
    case copyAsCSV
    case copyAsMarkdown
    case copyAsJSON
    case insertRowAbove
    case insertRowBelow
    case insertColumnLeft
    case insertColumnRight
    case deleteRow
    case deleteColumn
    case clearCells
    case sortAscending
    case sortDescending
    case toggleFilter
    case toggleMerge
    case freezeTopRow
    case insertLink
    case insertNote
    case insertChart
    case toggleBold
    case toggleItalic
    case clearFormatting
}

struct NativeSpreadsheetGridView: NSViewRepresentable {
    let table: SpreadsheetTableData
    let visibleRowIndices: [Int]
    let displayColumnCount: Int
    let firstRowIsHeader: Bool
    let isEditingEnabled: Bool
    let wrapText: Bool
    let fontFamily: PreviewFontFamily
    let fontFamilyName: String
    let fontSize: Double
    let zoomPercent: Int
    let showGridlines: Bool
    let showZebraStriping: Bool
    let showFormulas: Bool
    let conditionalOverlays: [SpreadsheetCellCoord: SpreadsheetConditionalOverlay]
    let highlightedDuplicates: Set<SpreadsheetCellCoord>
    let isFormatPainterActive: Bool
    let sortColumn: Int?
    let sortDirection: SpreadsheetSortDirection
    let selectedCell: SpreadsheetCellCoord?
    let selectedRange: Set<SpreadsheetCellCoord>
    let selectedDisplayRect: SpreadsheetDisplayRect?
    let columnWidths: [Int: CGFloat]

    let dataVersion: UInt64
    let selectionVersion: UInt64
    let columnWidthVersion: UInt64
    let scrollToSelectionVersion: UInt64

    let onSelectCell: (SpreadsheetCellCoord, NSEvent.ModifierFlags) -> Void
    let onSelectDisplayRange: (SpreadsheetDisplayRect, SpreadsheetCellCoord, Bool) -> Void
    let onSelectRow: (Int) -> Void
    let onSelectAll: () -> Void
    let onCommitCellEdit: (SpreadsheetCellCoord, String) -> Void
    let onClearSelectedCells: () -> Void
    let onSortColumn: (Int) -> Void
    let onColumnResized: (Int, CGFloat) -> Void
    let onOpenHyperlink: (String) -> Void
    var onContextAction: ((SpreadsheetContextMenuAction) -> Void)? = nil

    func makeCoordinator() -> Coordinator {
        Coordinator(parent: self)
    }

    func makeNSView(context: Context) -> NSScrollView {
        let scrollView = NSScrollView()
        scrollView.appearance = SpreadsheetPaperTheme.aquaAppearance
        scrollView.hasVerticalScroller = true
        scrollView.hasHorizontalScroller = true
        scrollView.autohidesScrollers = true
        scrollView.borderType = .noBorder
        scrollView.drawsBackground = true
        scrollView.backgroundColor = SpreadsheetPaperTheme.paperBackground
        scrollView.contentView.drawsBackground = true
        scrollView.contentView.backgroundColor = SpreadsheetPaperTheme.paperBackground

        let tableView = SpreadsheetNSTableView()
        tableView.appearance = SpreadsheetPaperTheme.aquaAppearance
        tableView.coordinator = context.coordinator
        tableView.style = .plain
        tableView.usesAlternatingRowBackgroundColors = false
        tableView.selectionHighlightStyle = .none
        tableView.allowsColumnReordering = false
        tableView.allowsColumnResizing = true
        tableView.allowsColumnSelection = false
        tableView.allowsMultipleSelection = false
        tableView.allowsEmptySelection = true
        tableView.columnAutoresizingStyle = .noColumnAutoresizing
        tableView.intercellSpacing = NSSize(width: 0, height: 0)
        tableView.gridStyleMask = [.solidHorizontalGridLineMask, .solidVerticalGridLineMask]
        tableView.gridColor = SpreadsheetPaperTheme.gridlineColor
        tableView.backgroundColor = SpreadsheetPaperTheme.paperBackground
        tableView.rowHeight = wrapText ? 44 : 26
        tableView.focusRingType = .none

        let headerView = SpreadsheetNSTableHeaderView()
        headerView.appearance = SpreadsheetPaperTheme.aquaAppearance
        headerView.wantsLayer = true
        headerView.layer?.backgroundColor = SpreadsheetPaperTheme.headerBackground.cgColor
        headerView.coordinator = context.coordinator
        tableView.headerView = headerView

        tableView.dataSource = context.coordinator
        tableView.delegate = context.coordinator

        scrollView.documentView = tableView
        scrollView.contentView.postsBoundsChangedNotifications = true
        context.coordinator.tableView = tableView
        context.coordinator.attachScrollObserver(to: scrollView)
        context.coordinator.sync(from: self, isInitial: true)
        return scrollView
    }

    func updateNSView(_ nsView: NSScrollView, context: Context) {
        context.coordinator.sync(from: self, isInitial: false)
    }

    // MARK: - Coordinator (`NSTableViewDataSource` + `NSTableViewDelegate` + Selección por Arrastre)

    @MainActor
    final class Coordinator: NSObject, NSTableViewDataSource, NSTableViewDelegate, NSTextFieldDelegate {
        private static let rowNumberColID = NSUserInterfaceItemIdentifier("__row_number__")
        private static let rowNumberCellID = NSUserInterfaceItemIdentifier("__row_number_cell__")
        private static let dataCellID = NSUserInterfaceItemIdentifier("__data_cell__")

        var parent: NativeSpreadsheetGridView
        weak var tableView: SpreadsheetNSTableView?

        // Caché O(1) de estado y versiones para evitar recargas innecesarias
        private var lastDataVersion: UInt64 = .max
        private var lastSelectionVersion: UInt64 = .max
        private var lastColumnWidthVersion: UInt64 = .max
        private var lastScrollToSelectionVersion: UInt64 = 0
        private var lastColCount: Int = -1
        private var lastFirstRowIsHeader: Bool = false
        private var lastWrapText: Bool = false
        private var lastFontFamily: PreviewFontFamily = .system
        private var lastFontFamilyName: String = ""
        private var lastFontSize: Double = 12
        private var lastZoomPercent: Int = 100
        private var lastShowGridlines: Bool = true
        private var lastShowZebraStriping: Bool = true
        private var lastShowFormulas: Bool = false
        private var lastConditionalCount: Int = 0
        private var lastDuplicateCount: Int = 0
        private var lastFrozenRows: Int = 0
        private var lastFrozenCols: Int = 0
        private var lastSortColumn: Int? = nil
        private var lastSortDirection: SpreadsheetSortDirection = .ascending
        private var displayRowByDataRow: [Int: Int] = [:]
        private var maxFontSizeByDataRow: [Int: CGFloat] = [:]
        private var hasWrappedCellByDataRow: [Int: Bool] = [:]
        private var mergedRangeByCoord: [SpreadsheetCellCoord: SpreadsheetCellRange] = [:]
        nonisolated(unsafe) private var scrollObserver: NSObjectProtocol?

        deinit {
            if let obs = scrollObserver {
                NotificationCenter.default.removeObserver(obs)
            }
        }

        func attachScrollObserver(to scrollView: NSScrollView) {
            if let obs = scrollObserver {
                NotificationCenter.default.removeObserver(obs)
            }
            scrollObserver = NotificationCenter.default.addObserver(
                forName: NSView.boundsDidChangeNotification,
                object: scrollView.contentView,
                queue: .main
            ) { [weak self] _ in
                MainActor.assumeIsolated {
                    self?.tableView?.refreshOverlaysForScroll()
                }
            }
        }

        var zoomScale: CGFloat {
            max(0.5, min(2.5, CGFloat(parent.zoomPercent) / 100.0))
        }

        private func computedRowHeight(fontSize: Double, wrapText: Bool, zoomScale: CGFloat) -> CGFloat {
            let base: CGFloat = wrapText
                ? (CGFloat(fontSize) * 3.0 + 8.0)
                : (CGFloat(fontSize) * 1.6 + 6.8)
            return max(18, round(base * zoomScale))
        }

        // Estado instantáneo durante arrastre activo (O(celdas visibles), cero `reloadData`)
        private var liveDragRect: SpreadsheetDisplayRect? = nil
        private var liveDragAnchorCoord: SpreadsheetCellCoord? = nil

        // Estado de edición en línea activa dentro de AppKit (0% diff SwiftUI mientras escribe)
        private var editingCoord: SpreadsheetCellCoord? = nil
        private var editingDisplayRow: Int? = nil
        private var editingDataCol: Int? = nil
        private var editingOriginalText: String = ""
        private var cancelPendingEdit: Bool = false
        private var isSyncingColumns: Bool = false

        init(parent: NativeSpreadsheetGridView) {
            self.parent = parent
        }

        var visibleRowCount: Int {
            parent.visibleRowIndices.count
        }

        var dataColumnCount: Int {
            max(1, parent.displayColumnCount, parent.table.columnCount)
        }

        var currentAnchorDisplayCell: (displayRow: Int, dataCol: Int)? {
            if let anchor = liveDragAnchorCoord, let dRow = displayRowByDataRow[anchor.row] {
                return (dRow, anchor.col)
            }
            if let sel = parent.selectedCell, let dRow = displayRowByDataRow[sel.row] {
                return (dRow, sel.col)
            }
            return nil
        }

        func sync(from newParent: NativeSpreadsheetGridView, isInitial: Bool) {
            self.parent = newParent
            guard let tableView else { return }

            let dataChanged = isInitial || (newParent.dataVersion != lastDataVersion)
            let headerModeChanged = isInitial || (newParent.firstRowIsHeader != lastFirstRowIsHeader)
            let wrapChanged = isInitial || (newParent.wrapText != lastWrapText)
            let fontChanged = isInitial
                || (newParent.fontFamily != lastFontFamily)
                || (newParent.fontFamilyName != lastFontFamilyName)
                || abs(newParent.fontSize - lastFontSize) > 0.05
            let zoomChanged = isInitial || (newParent.zoomPercent != lastZoomPercent)
            let gridlinesChanged = isInitial || (newParent.showGridlines != lastShowGridlines)
            let zebraChanged = isInitial || (newParent.showZebraStriping != lastShowZebraStriping)
            let showFormulasChanged = isInitial || (newParent.showFormulas != lastShowFormulas)
            let overlaysChanged = isInitial
                || (newParent.conditionalOverlays.count != lastConditionalCount)
                || (newParent.highlightedDuplicates.count != lastDuplicateCount)
            let freezeChanged = isInitial
                || (newParent.table.frozenRows != lastFrozenRows)
                || (newParent.table.frozenColumns != lastFrozenCols)
            let sortChanged = isInitial
                || (newParent.sortColumn != lastSortColumn)
                || (newParent.sortDirection != lastSortDirection)
            let colWidthsChanged = isInitial || (newParent.columnWidthVersion != lastColumnWidthVersion)
            let selectionChanged = isInitial || (newParent.selectionVersion != lastSelectionVersion)
            let shouldScrollToSelection = !isInitial && (newParent.scrollToSelectionVersion != lastScrollToSelectionVersion)

            let targetColCount = max(1, newParent.displayColumnCount, newParent.table.columnCount)
            let columnCountChanged = isInitial || (targetColCount != lastColCount)

            if gridlinesChanged {
                lastShowGridlines = newParent.showGridlines
                tableView.gridStyleMask = newParent.showGridlines
                    ? [.solidHorizontalGridLineMask, .solidVerticalGridLineMask]
                    : []
            }

            if wrapChanged || fontChanged || zoomChanged {
                lastWrapText = newParent.wrapText
                lastFontFamily = newParent.fontFamily
                lastFontFamilyName = newParent.fontFamilyName
                lastFontSize = newParent.fontSize
                lastZoomPercent = newParent.zoomPercent
                tableView.rowHeight = computedRowHeight(
                    fontSize: newParent.fontSize,
                    wrapText: newParent.wrapText,
                    zoomScale: zoomScale
                )
            }

            if zebraChanged {
                lastShowZebraStriping = newParent.showZebraStriping
            }
            if showFormulasChanged {
                lastShowFormulas = newParent.showFormulas
            }
            if overlaysChanged {
                lastConditionalCount = newParent.conditionalOverlays.count
                lastDuplicateCount = newParent.highlightedDuplicates.count
            }
            if freezeChanged {
                lastFrozenRows = newParent.table.frozenRows
                lastFrozenCols = newParent.table.frozenColumns
            }

            if columnCountChanged {
                rebuildColumns(tableView: tableView, colCount: targetColCount)
                lastColCount = targetColCount
            }

            if columnCountChanged || headerModeChanged || dataChanged || sortChanged {
                updateColumnHeaders(tableView: tableView, colCount: targetColCount)
                lastFirstRowIsHeader = newParent.firstRowIsHeader
                lastSortColumn = newParent.sortColumn
                lastSortDirection = newParent.sortDirection
            }

            if colWidthsChanged || columnCountChanged || zoomChanged {
                applyColumnWidths(tableView: tableView, colCount: targetColCount)
                lastColumnWidthVersion = newParent.columnWidthVersion
            }

            if dataChanged || wrapChanged || columnCountChanged || fontChanged || zoomChanged || zebraChanged || showFormulasChanged || overlaysChanged || freezeChanged {
                rebuildDisplayRowIndexMap()
                lastDataVersion = newParent.dataVersion
                lastSelectionVersion = newParent.selectionVersion
                tableView.reloadData()
                if shouldScrollToSelection {
                    lastScrollToSelectionVersion = newParent.scrollToSelectionVersion
                    scrollSelectedCellIntoView(tableView: tableView)
                }
                updateSelectionBorderLayer()
                tableView.refreshSpecialOverlays()
                return
            }

            if selectionChanged {
                lastSelectionVersion = newParent.selectionVersion
                refreshVisibleSelectionAppearance()
                updateSelectionBorderLayer()
            }

            if shouldScrollToSelection {
                lastScrollToSelectionVersion = newParent.scrollToSelectionVersion
                scrollSelectedCellIntoView(tableView: tableView)
                updateSelectionBorderLayer()
            }
        }

        private func scrollSelectedCellIntoView(tableView: NSTableView) {
            guard let sel = parent.selectedCell,
                  let dRow = displayRowByDataRow[sel.row],
                  dRow >= 0, dRow < tableView.numberOfRows else { return }
            tableView.scrollRowToVisible(dRow)
            let tvCol = sel.col + 1
            if tvCol >= 1 && tvCol < tableView.numberOfColumns {
                tableView.scrollColumnToVisible(tvCol)
            }
        }

        private func rebuildDisplayRowIndexMap() {
            displayRowByDataRow.removeAll(keepingCapacity: true)
            displayRowByDataRow.reserveCapacity(parent.visibleRowIndices.count)
            for (displayIdx, dataRow) in parent.visibleRowIndices.enumerated() {
                displayRowByDataRow[dataRow] = displayIdx
            }

            // Precomputar tamaño máximo de fuente y wrapText por fila para `heightOfRow` en O(1)
            maxFontSizeByDataRow.removeAll(keepingCapacity: true)
            hasWrappedCellByDataRow.removeAll(keepingCapacity: true)
            for (coord, style) in parent.table.styles {
                if let sz = style.fontSize, sz > 0 {
                    let cgSz = CGFloat(sz)
                    if cgSz > (maxFontSizeByDataRow[coord.row] ?? 0) {
                        maxFontSizeByDataRow[coord.row] = cgSz
                    }
                }
                if style.wrapText {
                    hasWrappedCellByDataRow[coord.row] = true
                }
            }

            // Precomputar lookup rápido de rangos combinados
            mergedRangeByCoord.removeAll(keepingCapacity: true)
            for range in parent.table.mergedRanges {
                let maxR = min(range.endRow, range.startRow + 200)
                let maxC = min(range.endCol, range.startCol + 50)
                for r in range.startRow...maxR {
                    for c in range.startCol...maxC {
                        mergedRangeByCoord[SpreadsheetCellCoord(row: r, col: c)] = range
                    }
                }
            }
        }

        func displayRow(forDataRow dataRow: Int) -> Int? {
            displayRowByDataRow[dataRow]
        }

        func mergedRange(at coord: SpreadsheetCellCoord) -> SpreadsheetCellRange? {
            mergedRangeByCoord[coord]
        }

        private var activeVisualDisplayRect: SpreadsheetDisplayRect? {
            liveDragRect ?? parent.selectedDisplayRect
        }

        private var activePrimaryCoord: SpreadsheetCellCoord? {
            liveDragAnchorCoord ?? parent.selectedCell
        }

        private func isCellSelected(displayRow: Int, dataCol: Int, coord: SpreadsheetCellCoord) -> Bool {
            if let dragRect = liveDragRect {
                return dragRect.contains(displayRow: displayRow, col: dataCol)
            }
            if let rect = parent.selectedDisplayRect {
                return rect.contains(displayRow: displayRow, col: dataCol)
            }
            return parent.selectedRange.contains(coord)
        }

        private func isRowIncludedInSelection(displayRow: Int, dataRow: Int) -> Bool {
            if let rect = activeVisualDisplayRect {
                return displayRow >= rect.minDisplayRow && displayRow <= rect.maxDisplayRow
            }
            if parent.selectedCell?.row == dataRow {
                return true
            }
            if parent.selectedRange.count <= 2_000 {
                return parent.selectedRange.contains(where: { $0.row == dataRow })
            }
            return false
        }

        /// Actualiza en vivo únicamente las celdas actualmente visibles en pantalla (O(visibles), < 0.2 ms a 120 FPS).
        func refreshVisibleSelectionAppearance() {
            guard let tableView else { return }
            let visibleRows = tableView.rows(in: tableView.visibleRect)
            guard visibleRows.length > 0 else { return }
            let visibleColIndices = tableView.columnIndexes(in: tableView.visibleRect)
            let primaryCoord = activePrimaryCoord
            let hasRectBorder = (activeVisualDisplayRect != nil)

            let rowEnd = min(visibleRows.location + visibleRows.length, parent.visibleRowIndices.count)

            for dRow in visibleRows.location..<rowEnd {
                let dataRow = parent.visibleRowIndices[dRow]

                if let rowNumView = tableView.view(atColumn: 0, row: dRow, makeIfNecessary: false) as? SpreadsheetRowNumberCellView {
                    rowNumView.updateSelected(isRowIncludedInSelection(displayRow: dRow, dataRow: dataRow))
                }

                for tvCol in visibleColIndices where tvCol >= 1 && tvCol < tableView.numberOfColumns {
                    guard let cellView = tableView.view(atColumn: tvCol, row: dRow, makeIfNecessary: false) as? SpreadsheetDataCellView else {
                        continue
                    }
                    let dataCol = tvCol - 1
                    let coord = SpreadsheetCellCoord(row: dataRow, col: dataCol)
                    let isPrimary = (primaryCoord == coord)
                    let isSelected = isCellSelected(displayRow: dRow, dataCol: dataCol, coord: coord)
                    cellView.updateSelection(
                        isPrimary: isPrimary,
                        isSelected: isSelected,
                        showPrimaryOutline: !hasRectBorder || (activeVisualDisplayRect?.cellCount ?? 0) > 1
                    )
                }
            }
        }

        func updateSelectionBorderLayer() {
            guard let tableView else { return }
            if editingCoord != nil {
                tableView.updateSelectionBorderRect(nil)
                return
            }
            tableView.updateSelectionBorderRect(activeVisualDisplayRect)
        }

        private func rebuildColumns(tableView: NSTableView, colCount: Int) {
            isSyncingColumns = true
            defer { isSyncingColumns = false }

            for existing in tableView.tableColumns.reversed() {
                tableView.removeTableColumn(existing)
            }

            let scale = zoomScale

            // Columna 0: Número de fila (#)
            let rowCol = NSTableColumn(identifier: Self.rowNumberColID)
            rowCol.title = "#"
            rowCol.width = max(36, round(48 * scale))
            rowCol.minWidth = max(32, round(40 * scale))
            rowCol.maxWidth = max(72, round(120 * scale))
            rowCol.resizingMask = []
            rowCol.headerCell.alignment = .center
            tableView.addTableColumn(rowCol)

            // Columnas de datos 1...colCount
            for c in 0..<colCount {
                let col = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("col_\(c)"))
                let logicalW = parent.columnWidths[c] ?? 135
                col.minWidth = max(8, round(10 * scale))
                col.maxWidth = max(1200, round(1200 * scale))
                col.width = max(10, round(logicalW * scale))
                col.resizingMask = [.userResizingMask]
                tableView.addTableColumn(col)
            }
        }

        private func updateColumnHeaders(tableView: NSTableView, colCount: Int) {
            let symbolConfig = NSImage.SymbolConfiguration(pointSize: 9, weight: .bold)
            let ascImg = NSImage(systemSymbolName: "chevron.up", accessibilityDescription: nil)?.withSymbolConfiguration(symbolConfig)
            let descImg = NSImage(systemSymbolName: "chevron.down", accessibilityDescription: nil)?.withSymbolConfiguration(symbolConfig)
            let firstRow = parent.firstRowIsHeader ? parent.table.rows.first : nil
            let headerFont = NSFont.systemFont(ofSize: 11.5, weight: .semibold)

            if let rowCol = tableView.tableColumns.first {
                rowCol.headerCell.font = headerFont
                rowCol.headerCell.alignment = .center
            }

            for c in 0..<colCount {
                let colIndex = c + 1
                guard colIndex < tableView.tableColumns.count else { break }
                let col = tableView.tableColumns[colIndex]
                let letter = SpreadsheetTableData.excelColumnName(for: c)
                col.headerCell.font = headerFont

                if let firstRow, c < firstRow.count {
                    let raw = firstRow[c].trimmingCharacters(in: .whitespacesAndNewlines)
                    col.title = raw.isEmpty ? letter : "\(letter) · \(raw)"
                    col.headerCell.alignment = raw.isEmpty ? .center : .left
                } else {
                    col.title = letter
                    col.headerCell.alignment = .center
                }

                if parent.sortColumn == c {
                    tableView.setIndicatorImage(parent.sortDirection == .ascending ? ascImg : descImg, in: col)
                } else {
                    tableView.setIndicatorImage(nil, in: col)
                }
            }
            tableView.headerView?.needsDisplay = true
        }

        private func applyColumnWidths(tableView: NSTableView, colCount: Int) {
            isSyncingColumns = true
            defer { isSyncingColumns = false }

            let scale = zoomScale
            if !tableView.tableColumns.isEmpty {
                let rowW = max(36, round(48 * scale))
                if abs(tableView.tableColumns[0].width - rowW) > 0.5 {
                    tableView.tableColumns[0].minWidth = max(32, round(40 * scale))
                    tableView.tableColumns[0].maxWidth = max(72, round(120 * scale))
                    tableView.tableColumns[0].width = rowW
                }
            }

            for c in 0..<colCount {
                let colIndex = c + 1
                guard colIndex < tableView.tableColumns.count else { break }
                let logicalW = parent.columnWidths[c] ?? 135
                let targetW = max(10, round(logicalW * scale))
                if abs(tableView.tableColumns[colIndex].width - targetW) > 0.5 {
                    tableView.tableColumns[colIndex].width = targetW
                }
            }
        }

        // MARK: - NSTableViewDataSource

        func numberOfRows(in tableView: NSTableView) -> Int {
            parent.visibleRowIndices.count
        }

        // MARK: - NSTableViewDelegate

        func tableView(_ tableView: NSTableView, heightOfRow row: Int) -> CGFloat {
            let scale = zoomScale
            let defaultH = computedRowHeight(fontSize: parent.fontSize, wrapText: parent.wrapText, zoomScale: scale)
            guard row >= 0, row < parent.visibleRowIndices.count else { return defaultH }
            let dataRow = parent.visibleRowIndices[row]
            let isRowWrapped = parent.wrapText || (hasWrappedCellByDataRow[dataRow] ?? false)
            let rowMaxFont = max(CGFloat(parent.fontSize), maxFontSizeByDataRow[dataRow] ?? CGFloat(parent.fontSize))
            if let explicitExcelHeight = parent.table.rowHeights[dataRow], explicitExcelHeight > 0 {
                // Respetar fielmente la altura explícita `ht` del archivo Excel (incluyendo filas angostas dentro de rangos combinados y filas altas de imágenes)
                return max(10, round(CGFloat(explicitExcelHeight) * scale))
            }
            let baseDefaultH: CGFloat = {
                if let excelDefault = parent.table.defaultRowHeight, excelDefault > 0 {
                    return max(14, round(CGFloat(excelDefault) * scale))
                }
                return computedRowHeight(fontSize: Double(rowMaxFont), wrapText: parent.wrapText, zoomScale: scale)
            }()
            // Si la fila no tiene `ht` explícito en Excel pero contiene texto envuelto o saltos de línea,
            // calcular la altura real del párrafo usando el ancho combinado (y sin inflar filas que pertenecen a un merge vertical).
            if dataRow < parent.table.rows.count {
                let rowValues = parent.table.rows[dataRow]
                var measuredH = baseDefaultH
                for (cIdx, raw) in rowValues.enumerated() where !raw.isEmpty {
                    let coord = SpreadsheetCellCoord(row: dataRow, col: cIdx)
                    let merged = mergedRangeByCoord[coord]
                    if let m = merged, m.endRow > m.startRow {
                        // El texto de un rango combinado verticalmente se reparte entre varias filas; no inflar una sola fila
                        continue
                    }
                    let cellStyle = parent.table.styles[coord]
                    let cellWraps = isRowWrapped || (cellStyle?.wrapText == true) || raw.contains("\n")
                    guard cellWraps, raw.count > 24 || raw.contains("\n") else { continue }
                    let spanStart = merged?.startCol ?? cIdx
                    let spanEnd = merged?.endCol ?? cIdx
                    var combinedLogicalW: CGFloat = 0
                    for sc in spanStart...spanEnd {
                        combinedLogicalW += parent.columnWidths[sc]
                            ?? parent.table.columnWidths[sc].map { CGFloat($0) }
                            ?? 120.0
                    }
                    let availW = max(36.0, combinedLogicalW * scale - 12.0)
                    let fontPt = max(8.0, CGFloat(cellStyle?.fontSize ?? parent.fontSize)) * scale
                    let font = PreviewFontResolver.resolveNSFont(
                        familyName: cellStyle?.fontFamily ?? parent.fontFamilyName,
                        size: fontPt,
                        weight: (cellStyle?.isBold == true) ? .semibold : .regular
                    )
                    let rect = (raw as NSString).boundingRect(
                        with: NSSize(width: availW, height: 600.0 * scale),
                        options: [.usesLineFragmentOrigin, .usesFontLeading],
                        attributes: [.font: font]
                    )
                    let needed = ceil(rect.height) + round(8.0 * scale)
                    if needed > measuredH {
                        measuredH = min(ceil(520.0 * scale), needed)
                    }
                }
                return measuredH
            }
            return baseDefaultH
        }

        func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
            guard let tableColumn, row >= 0, row < parent.visibleRowIndices.count else { return nil }
            let dataRow = parent.visibleRowIndices[row]
            let scale = zoomScale

            if tableColumn.identifier == Self.rowNumberColID {
                let view = (tableView.makeView(withIdentifier: Self.rowNumberCellID, owner: self) as? SpreadsheetRowNumberCellView)
                    ?? SpreadsheetRowNumberCellView(identifier: Self.rowNumberCellID)
                view.configure(
                    rowNumber: dataRow + 1,
                    isSelected: isRowIncludedInSelection(displayRow: row, dataRow: dataRow),
                    zoomScale: scale
                )
                return view
            }

            guard let colIdx = dataColumnIndex(from: tableColumn.identifier) else { return nil }
            let coord = SpreadsheetCellCoord(row: dataRow, col: colIdx)
            let merged = mergedRangeByCoord[coord]
            let isCoveredByMerge = merged.map { !$0.isOrigin(row: dataRow, col: colIdx) } ?? false
            let isMergeOrigin = merged.map { $0.isOrigin(row: dataRow, col: colIdx) } ?? false

            let rawValue = parent.table.value(at: dataRow, col: colIdx)
            let displayText: String
            if isCoveredByMerge || isMergeOrigin {
                // La celda combinada completa se renderiza nítidamente en el overlay de celdas combinadas
                displayText = ""
            } else if parent.showFormulas, let formula = parent.table.formulas[coord], !formula.isEmpty {
                displayText = formula
            } else {
                displayText = rawValue
            }

            let style = parent.table.styles[coord]
            let isPrimary = (activePrimaryCoord == coord)
            let isSelected = isCellSelected(displayRow: row, dataCol: colIdx, coord: coord)
            let isZebra = parent.showZebraStriping && (row % 2 == 1)
            let hasRectBorder = (activeVisualDisplayRect != nil)

            let effectiveOverlay: SpreadsheetConditionalOverlay? = {
                if parent.highlightedDuplicates.contains(coord) {
                    return SpreadsheetConditionalOverlay(fillHex: "FEF3C7", textHex: "92400E")
                }
                return parent.conditionalOverlays[coord]
            }()
            let hyperlink = parent.table.hyperlinks[coord]
            let noteText = parent.table.notes[coord]

            let cellView = (tableView.makeView(withIdentifier: Self.dataCellID, owner: self) as? SpreadsheetDataCellView)
                ?? SpreadsheetDataCellView(identifier: Self.dataCellID)
            cellView.configure(
                text: displayText,
                style: style,
                defaultFontFamily: parent.fontFamily,
                defaultFontFamilyName: parent.fontFamilyName,
                defaultFontSize: parent.fontSize,
                zoomScale: scale,
                wrapText: parent.wrapText,
                isPrimary: isPrimary,
                isSelected: isSelected,
                isZebra: isZebra,
                showPrimaryOutline: !hasRectBorder || (activeVisualDisplayRect?.cellCount ?? 0) > 1,
                conditionalOverlay: effectiveOverlay,
                hyperlink: hyperlink,
                noteText: noteText
            )
            return cellView
        }

        func tableView(_ tableView: NSTableView, didClick tableColumn: NSTableColumn) {
            if tableColumn.identifier == Self.rowNumberColID {
                finishActiveEditIfNeeded()
                parent.onSelectAll()
                return
            }
            if let colIdx = dataColumnIndex(from: tableColumn.identifier) {
                finishActiveEditIfNeeded()
                parent.onSortColumn(colIdx)
            }
        }

        func tableViewColumnDidResize(_ notification: Notification) {
            updateSelectionBorderLayer()
            tableView?.refreshSpecialOverlays()
            guard !isSyncingColumns,
                  let col = notification.userInfo?["NSTableColumn"] as? NSTableColumn,
                  let colIdx = dataColumnIndex(from: col.identifier) else {
                return
            }
            let logicalWidth = max(12, col.width / max(0.5, zoomScale))
            parent.onColumnResized(colIdx, logicalWidth)
        }

        /// Ajusta automáticamente el ancho de una columna al contenido más ancho (doble clic en divisor, estilo Google Sheets).
        func autoFitColumnWidth(dataCol: Int) {
            guard dataCol >= 0,
                  let tableView,
                  let col = tableView.tableColumns.first(where: { dataColumnIndex(from: $0.identifier) == dataCol }) else {
                return
            }
            finishActiveEditIfNeeded()

            let baseFontSize = max(9.0, parent.fontSize)
            let regularFont = PreviewFontResolver.resolveNSFont(
                familyName: parent.fontFamilyName,
                size: baseFontSize,
                weight: .regular
            )
            let boldFont = PreviewFontResolver.resolveNSFont(
                familyName: parent.fontFamilyName,
                size: baseFontSize,
                weight: .semibold
            )
            let headerFont = NSFont.systemFont(ofSize: 11.5, weight: .semibold)

            var maxTextWidth = ceil((col.headerCell.stringValue as NSString).size(withAttributes: [.font: headerFont]).width) + 28

            let maxRowsToScan = min(parent.table.rows.count, 5_000)
            for r in 0..<maxRowsToScan {
                let row = parent.table.rows[r]
                guard dataCol < row.count else { continue }
                let raw = row[dataCol]
                guard !raw.isEmpty else { continue }
                let coord = SpreadsheetCellCoord(row: r, col: dataCol)
                let style = parent.table.styles[coord]
                let isBold = (style?.isBold == true) || (parent.firstRowIsHeader && r == 0)
                let cellFont: NSFont = {
                    if let customSize = style?.fontSize, customSize > 0 {
                        return PreviewFontResolver.resolveNSFont(
                            familyName: style?.fontFamily ?? parent.fontFamilyName,
                            size: customSize,
                            weight: isBold ? .semibold : .regular
                        )
                    }
                    return isBold ? boldFont : regularFont
                }()
                let lines = raw.split(separator: "\n", omittingEmptySubsequences: false)
                for line in lines {
                    let lineW = ceil((String(line) as NSString).size(withAttributes: [.font: cellFont]).width) + 24
                    if lineW > maxTextWidth {
                        maxTextWidth = lineW
                    }
                }
            }

            let logicalWidth = min(680, max(56, maxTextWidth))
            let z = max(0.5, zoomScale)
            isSyncingColumns = true
            col.width = logicalWidth * z
            isSyncingColumns = false
            updateSelectionBorderLayer()
            tableView.refreshSpecialOverlays()
            parent.onColumnResized(dataCol, logicalWidth)
        }

        // MARK: - Interacción (Clic, Arrastre Rectangular, Filas/Columnas, Doble Clic y Teclado)

        func handleRowNumberClick(displayRow: Int) {
            guard displayRow >= 0, displayRow < parent.visibleRowIndices.count else { return }
            finishActiveEditIfNeeded()
            let dataRow = parent.visibleRowIndices[displayRow]
            parent.onSelectRow(dataRow)
        }

        func handleCellClick(displayRow: Int, dataCol: Int, modifiers: NSEvent.ModifierFlags) {
            guard displayRow >= 0, displayRow < parent.visibleRowIndices.count,
                  dataCol >= 0, dataCol < dataColumnCount else { return }
            finishActiveEditIfNeeded()
            let dataRow = parent.visibleRowIndices[displayRow]
            let coord = SpreadsheetCellCoord(row: dataRow, col: dataCol)
            if modifiers.contains(.command),
               let link = parent.table.hyperlinks[coord],
               !link.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                parent.onOpenHyperlink(link)
                return
            }
            parent.onSelectCell(coord, modifiers)
        }

        func handleColumnHeaderSortClick(dataCol: Int) {
            guard dataCol >= 0, dataCol < dataColumnCount else { return }
            finishActiveEditIfNeeded()
            parent.onSortColumn(dataCol)
        }

        /// Actualiza la selección rectangular en vivo al arrastrar celdas, filas (`#`) o encabezados de columnas.
        func updateLiveDragSelection(
            rect: SpreadsheetDisplayRect,
            anchorDisplayRow: Int,
            anchorDataCol: Int,
            isFinal: Bool
        ) {
            guard !parent.visibleRowIndices.isEmpty, dataColumnCount > 0 else { return }
            let clampedAnchorRow = max(0, min(anchorDisplayRow, parent.visibleRowIndices.count - 1))
            let clampedAnchorCol = max(0, min(anchorDataCol, dataColumnCount - 1))
            let anchorCoord = SpreadsheetCellCoord(
                row: parent.visibleRowIndices[clampedAnchorRow],
                col: clampedAnchorCol
            )
            let clampedRect = SpreadsheetDisplayRect(
                anchorRow: max(0, min(rect.minDisplayRow, parent.visibleRowIndices.count - 1)),
                anchorCol: max(0, min(rect.minCol, dataColumnCount - 1)),
                endRow: max(0, min(rect.maxDisplayRow, parent.visibleRowIndices.count - 1)),
                endCol: max(0, min(rect.maxCol, dataColumnCount - 1))
            )

            finishActiveEditIfNeeded()
            liveDragRect = isFinal ? nil : clampedRect
            liveDragAnchorCoord = isFinal ? nil : anchorCoord
            refreshVisibleSelectionAppearance()
            updateSelectionBorderLayer()
            parent.onSelectDisplayRange(clampedRect, anchorCoord, isFinal)
        }

        func finishLiveDragSelection() {
            guard let rect = liveDragRect, let anchor = liveDragAnchorCoord else {
                liveDragRect = nil
                liveDragAnchorCoord = nil
                return
            }
            liveDragRect = nil
            liveDragAnchorCoord = nil
            parent.onSelectDisplayRange(rect, anchor, true)
            refreshVisibleSelectionAppearance()
            updateSelectionBorderLayer()
        }

        func beginInlineEditing(displayRow: Int, dataCol: Int, initialTypedText: String? = nil) {
            guard parent.isEditingEnabled,
                  !parent.table.isProtected,
                  let tableView,
                  displayRow >= 0, displayRow < parent.visibleRowIndices.count,
                  dataCol >= 0, dataCol < dataColumnCount else { return }

            let dataRow = parent.visibleRowIndices[displayRow]
            let coord = SpreadsheetCellCoord(row: dataRow, col: dataCol)

            if parent.selectedCell != coord {
                parent.onSelectCell(coord, [])
            }

            tableView.scrollRowToVisible(displayRow)
            tableView.scrollColumnToVisible(dataCol + 1)

            guard let cellView = tableView.view(atColumn: dataCol + 1, row: displayRow, makeIfNecessary: true) as? SpreadsheetDataCellView else {
                return
            }

            let rawEditable = parent.table.formulas[coord] ?? parent.table.value(at: dataRow, col: dataCol)
            editingCoord = coord
            editingDisplayRow = displayRow
            editingDataCol = dataCol
            editingOriginalText = rawEditable
            cancelPendingEdit = false
            updateSelectionBorderLayer()

            let textField = cellView.textField
            textField.appearance = SpreadsheetPaperTheme.aquaAppearance
            textField.delegate = self
            textField.isEditable = true
            textField.isSelectable = true
            textField.stringValue = initialTypedText ?? rawEditable
            cellView.setEditingAppearance(true)

            tableView.window?.makeFirstResponder(textField)
            if let editor = tableView.window?.fieldEditor(false, for: textField) as? NSTextView {
                editor.appearance = SpreadsheetPaperTheme.aquaAppearance
                editor.backgroundColor = SpreadsheetPaperTheme.paperBackground
                editor.insertionPointColor = SpreadsheetPaperTheme.defaultInk
                if initialTypedText != nil {
                    let end = (textField.stringValue as NSString).length
                    editor.selectedRange = NSRange(location: end, length: 0)
                } else {
                    editor.selectAll(nil)
                }
            }
        }

        func finishActiveEditIfNeeded() {
            guard editingCoord != nil, let tableView else { return }
            tableView.window?.makeFirstResponder(tableView)
        }

        func handleArrowNavigation(rowDelta: Int, colDelta: Int, extendSelection: Bool) {
            guard !parent.visibleRowIndices.isEmpty, dataColumnCount > 0 else { return }

            let currentDisplayRow: Int
            let currentCol: Int
            if let sel = parent.selectedCell {
                currentDisplayRow = displayRowByDataRow[sel.row] ?? 0
                currentCol = sel.col
            } else {
                currentDisplayRow = 0
                currentCol = 0
            }

            let nextDisplayRow = min(max(0, currentDisplayRow + rowDelta), parent.visibleRowIndices.count - 1)
            let nextCol = min(max(0, currentCol + colDelta), dataColumnCount - 1)
            let nextDataRow = parent.visibleRowIndices[nextDisplayRow]
            let nextCoord = SpreadsheetCellCoord(row: nextDataRow, col: nextCol)

            parent.onSelectCell(nextCoord, extendSelection ? .shift : [])
            tableView?.scrollRowToVisible(nextDisplayRow)
            tableView?.scrollColumnToVisible(nextCol + 1)
        }

        func beginEditOnSelectedCell(initialTypedText: String? = nil) {
            guard let sel = parent.selectedCell,
                  let dRow = displayRowByDataRow[sel.row] else { return }
            beginInlineEditing(displayRow: dRow, dataCol: sel.col, initialTypedText: initialTypedText)
        }

        func clearSelectedCells() {
            guard parent.isEditingEnabled, !parent.table.isProtected else { return }
            parent.onClearSelectedCells()
        }

        // MARK: - NSTextFieldDelegate (Commit / Cancel / Enter / Tab)

        func control(_ control: NSControl, textView: NSTextView, doCommandBy commandSelector: Selector) -> Bool {
            if commandSelector == #selector(NSResponder.cancelOperation(_:)) {
                cancelPendingEdit = true
                if let tf = control as? NSTextField {
                    tf.stringValue = editingOriginalText
                }
                if let tableView {
                    tableView.window?.makeFirstResponder(tableView)
                }
                return true
            }
            if commandSelector == #selector(NSResponder.insertNewline(_:)) {
                if let tableView {
                    tableView.window?.makeFirstResponder(tableView)
                }
                handleArrowNavigation(rowDelta: 1, colDelta: 0, extendSelection: false)
                return true
            }
            if commandSelector == #selector(NSResponder.insertTab(_:)) {
                if let tableView {
                    tableView.window?.makeFirstResponder(tableView)
                }
                handleArrowNavigation(rowDelta: 0, colDelta: 1, extendSelection: false)
                return true
            }
            if commandSelector == #selector(NSResponder.insertBacktab(_:)) {
                if let tableView {
                    tableView.window?.makeFirstResponder(tableView)
                }
                handleArrowNavigation(rowDelta: 0, colDelta: -1, extendSelection: false)
                return true
            }
            return false
        }

        func controlTextDidEndEditing(_ obj: Notification) {
            guard let tf = obj.object as? NSTextField else { return }
            tf.isEditable = false
            tf.isSelectable = false
            tf.delegate = nil
            (tf.superview as? SpreadsheetDataCellView)?.setEditingAppearance(false)

            let committedCoord = editingCoord
            let wasCancelled = cancelPendingEdit
            let newText = tf.stringValue
            let originalText = editingOriginalText

            editingCoord = nil
            editingDisplayRow = nil
            editingDataCol = nil
            cancelPendingEdit = false
            updateSelectionBorderLayer()

            if !wasCancelled, let coord = committedCoord, newText != originalText {
                parent.onCommitCellEdit(coord, newText)
            } else if wasCancelled, let coord = committedCoord {
                tf.stringValue = parent.table.value(at: coord.row, col: coord.col)
            }
        }

        private func dataColumnIndex(from id: NSUserInterfaceItemIdentifier) -> Int? {
            let raw = id.rawValue
            guard raw.hasPrefix("col_") else { return nil }
            return Int(raw.dropFirst(4))
        }
    }
}

// MARK: - Subclase `NSTableView` con Selección Rectangular por Arrastre, Auto-Scroll y Teclado Estilo Excel

@MainActor
final class SpreadsheetNSTableView: NSTableView {
    private enum DragMode {
        case none
        case cells(anchorDisplayRow: Int, anchorDataCol: Int)
        case rows(anchorDisplayRow: Int)
    }

    weak var coordinator: NativeSpreadsheetGridView.Coordinator?

    private var dragMode: DragMode = .none
    private var lastDragEndpoint: (displayRow: Int, dataCol: Int)? = nil
    private var didMoveDuringDrag = false
    nonisolated(unsafe) private var autoScrollTimer: Timer?

    private let selectionBorderLayer: CALayer = {
        let layer = CALayer()
        layer.backgroundColor = nil
        layer.borderWidth = 2.0
        layer.cornerRadius = 1.5
        layer.zPosition = 50
        layer.isHidden = true
        return layer
    }()
    private let selectionHandleLayer: CALayer = {
        let layer = CALayer()
        layer.cornerRadius = 1.0
        layer.borderWidth = 1.0
        layer.zPosition = 51
        layer.isHidden = true
        return layer
    }()
    private var currentBorderRect: SpreadsheetDisplayRect? = nil

    // Overlays ligeros para Celdas Combinadas, Imágenes Embebidas y Paneles Inmovilizados (Freeze Panes)
    private let mergedCellsOverlayView = SpreadsheetMergedCellsOverlayView()
    private let imagesOverlayView = SpreadsheetImagesOverlayView()
    private let frozenRowsOverlayView = SpreadsheetFrozenPaneOverlayView()
    private let frozenColsOverlayView = SpreadsheetFrozenPaneOverlayView()
    private let frozenCornerOverlayView = SpreadsheetFrozenPaneOverlayView()
    private let freezeHorizLineLayer: CALayer = {
        let l = CALayer()
        l.backgroundColor = NSColor(srgbRed: 0.12, green: 0.45, blue: 0.92, alpha: 0.65).cgColor
        l.zPosition = 46
        l.isHidden = true
        return l
    }()
    private let freezeVertLineLayer: CALayer = {
        let l = CALayer()
        l.backgroundColor = NSColor(srgbRed: 0.12, green: 0.45, blue: 0.92, alpha: 0.65).cgColor
        l.zPosition = 46
        l.isHidden = true
        return l
    }()

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        setupSelectionLayer()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setupSelectionLayer()
    }

    deinit {
        autoScrollTimer?.invalidate()
    }

    private func setupSelectionLayer() {
        wantsLayer = true
        layer?.addSublayer(selectionBorderLayer)
        layer?.addSublayer(selectionHandleLayer)
        layer?.addSublayer(freezeHorizLineLayer)
        layer?.addSublayer(freezeVertLineLayer)

        mergedCellsOverlayView.appearance = SpreadsheetPaperTheme.aquaAppearance
        mergedCellsOverlayView.wantsLayer = true
        mergedCellsOverlayView.layer?.zPosition = 40
        addSubview(mergedCellsOverlayView)

        imagesOverlayView.appearance = SpreadsheetPaperTheme.aquaAppearance
        imagesOverlayView.wantsLayer = true
        imagesOverlayView.layer?.zPosition = 42
        imagesOverlayView.isHidden = true
        addSubview(imagesOverlayView)

        for overlay in [frozenRowsOverlayView, frozenColsOverlayView, frozenCornerOverlayView] {
            overlay.appearance = SpreadsheetPaperTheme.aquaAppearance
            overlay.wantsLayer = true
            overlay.layer?.zPosition = 45
            overlay.isHidden = true
            addSubview(overlay)
        }
    }

    override var acceptsFirstResponder: Bool { true }

    override func selectAll(_ sender: Any?) {
        coordinator?.finishActiveEditIfNeeded()
        coordinator?.parent.onSelectAll()
    }

    override func viewWillMove(toWindow newWindow: NSWindow?) {
        if newWindow == nil {
            stopAutoScrollTimer()
            dragMode = .none
            lastDragEndpoint = nil
        }
        super.viewWillMove(toWindow: newWindow)
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        gridColor = SpreadsheetPaperTheme.gridlineColor
        backgroundColor = SpreadsheetPaperTheme.paperBackground
        applySelectionBorderColor()
    }

    override func layout() {
        super.layout()
        repositionSelectionBorderLayer()
        refreshSpecialOverlays()
    }

    func updateSelectionBorderRect(_ rect: SpreadsheetDisplayRect?) {
        currentBorderRect = rect
        repositionSelectionBorderLayer()
    }

    func refreshSpecialOverlays() {
        refreshMergedCellsOverlay()
        refreshImagesOverlay()
        refreshOverlaysForScroll()
    }

    func refreshImagesOverlay() {
        guard let coordinator else {
            imagesOverlayView.isHidden = true
            return
        }
        let imgs = coordinator.parent.table.embeddedImages
        guard !imgs.isEmpty, numberOfRows > 0, numberOfColumns > 1 else {
            imagesOverlayView.isHidden = true
            return
        }
        imagesOverlayView.frame = bounds
        imagesOverlayView.isHidden = false
        imagesOverlayView.layer?.zPosition = 42
        if subviews.last !== imagesOverlayView {
            addSubview(imagesOverlayView, positioned: .above, relativeTo: mergedCellsOverlayView)
        }
        imagesOverlayView.rebuild(tableView: self, coordinator: coordinator)
    }

    func refreshMergedCellsOverlay() {
        guard let coordinator else {
            mergedCellsOverlayView.isHidden = true
            return
        }
        let merges = coordinator.parent.table.mergedRanges
        guard !merges.isEmpty, numberOfRows > 0, numberOfColumns > 1 else {
            mergedCellsOverlayView.isHidden = true
            return
        }
        mergedCellsOverlayView.frame = bounds
        mergedCellsOverlayView.isHidden = false
        mergedCellsOverlayView.layer?.zPosition = 40
        // Garantizar que el overlay de celdas combinadas permanezca SIEMPRE por encima de los NSTableRowView
        if subviews.last !== mergedCellsOverlayView {
            addSubview(mergedCellsOverlayView, positioned: .above, relativeTo: nil)
        }
        mergedCellsOverlayView.rebuild(tableView: self, coordinator: coordinator)
    }

    func refreshOverlaysForScroll() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }

        guard let coordinator, numberOfRows > 0, numberOfColumns > 1 else {
            freezeHorizLineLayer.isHidden = true
            freezeVertLineLayer.isHidden = true
            frozenRowsOverlayView.isHidden = true
            frozenColsOverlayView.isHidden = true
            frozenCornerOverlayView.isHidden = true
            return
        }

        let frozenRows = min(coordinator.parent.table.frozenRows, numberOfRows)
        let frozenCols = min(coordinator.parent.table.frozenColumns, max(0, numberOfColumns - 1))

        if frozenRows == 0 && frozenCols == 0 {
            freezeHorizLineLayer.isHidden = true
            freezeVertLineLayer.isHidden = true
            frozenRowsOverlayView.isHidden = true
            frozenColsOverlayView.isHidden = true
            frozenCornerOverlayView.isHidden = true
            return
        }

        let vis = visibleRect
        var frozenHeight: CGFloat = 0
        if frozenRows > 0 {
            let lastRowRect = rect(ofRow: frozenRows - 1)
            frozenHeight = lastRowRect.maxY
        }
        var frozenWidth: CGFloat = 0
        if frozenCols > 0 {
            let lastColRect = rect(ofColumn: frozenCols)
            frozenWidth = lastColRect.maxX
        }

        // Mostrar fila(s) congeladas fijadas arriba cuando el usuario hizo scroll vertical
        if frozenRows > 0 {
            let lineY = max(frozenHeight, vis.minY + frozenHeight)
            freezeHorizLineLayer.frame = CGRect(x: vis.minX, y: lineY - 1, width: vis.width, height: 2)
            freezeHorizLineLayer.isHidden = false

            if vis.minY > 1 {
                frozenRowsOverlayView.frame = CGRect(x: 0, y: vis.minY, width: bounds.width, height: frozenHeight)
                frozenRowsOverlayView.isHidden = false
                frozenRowsOverlayView.renderPane(
                    tableView: self,
                    coordinator: coordinator,
                    rowRange: 0..<frozenRows,
                    colRange: 0..<numberOfColumns
                )
            } else {
                frozenRowsOverlayView.isHidden = true
            }
        } else {
            freezeHorizLineLayer.isHidden = true
            frozenRowsOverlayView.isHidden = true
        }

        // Mostrar columna(s) congeladas fijadas a la izquierda cuando el usuario hizo scroll horizontal
        if frozenCols > 0 {
            let lineX = max(frozenWidth, vis.minX + frozenWidth)
            freezeVertLineLayer.frame = CGRect(x: lineX - 1, y: vis.minY, width: 2, height: vis.height)
            freezeVertLineLayer.isHidden = false

            if vis.minX > 1 {
                let visibleRows = rows(in: vis)
                let rStart = max(0, visibleRows.location)
                let rEnd = min(numberOfRows, visibleRows.location + visibleRows.length)
                if rStart < rEnd {
                    let topY = rect(ofRow: rStart).minY
                    let botY = rect(ofRow: rEnd - 1).maxY
                    frozenColsOverlayView.frame = CGRect(x: vis.minX, y: topY, width: frozenWidth, height: max(1, botY - topY))
                    frozenColsOverlayView.isHidden = false
                    frozenColsOverlayView.renderPane(
                        tableView: self,
                        coordinator: coordinator,
                        rowRange: rStart..<rEnd,
                        colRange: 0..<(frozenCols + 1),
                        yOffset: topY
                    )
                } else {
                    frozenColsOverlayView.isHidden = true
                }
            } else {
                frozenColsOverlayView.isHidden = true
            }
        } else {
            freezeVertLineLayer.isHidden = true
            frozenColsOverlayView.isHidden = true
        }

        // Esquina superior izquierda cuando tanto filas como columnas están congeladas y hay scroll en ambos ejes
        if frozenRows > 0 && frozenCols > 0 && (vis.minY > 1 || vis.minX > 1) {
            frozenCornerOverlayView.frame = CGRect(x: vis.minX, y: vis.minY, width: frozenWidth, height: frozenHeight)
            frozenCornerOverlayView.isHidden = false
            frozenCornerOverlayView.renderPane(
                tableView: self,
                coordinator: coordinator,
                rowRange: 0..<frozenRows,
                colRange: 0..<(frozenCols + 1)
            )
        } else {
            frozenCornerOverlayView.isHidden = true
        }
    }

    private func applySelectionBorderColor() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        let accentCG = SpreadsheetPaperTheme.editAccent.cgColor
        selectionBorderLayer.borderColor = accentCG
        selectionHandleLayer.backgroundColor = accentCG
        selectionHandleLayer.borderColor = SpreadsheetPaperTheme.paperBackground.cgColor
        CATransaction.commit()
    }

    private func repositionSelectionBorderLayer() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }

        guard let rect = currentBorderRect,
              numberOfRows > 0,
              numberOfColumns > 1 else {
            selectionBorderLayer.isHidden = true
            selectionHandleLayer.isHidden = true
            return
        }

        let r1 = max(0, min(rect.minDisplayRow, numberOfRows - 1))
        let r2 = max(r1, min(rect.maxDisplayRow, numberOfRows - 1))
        let c1 = max(1, min(rect.minCol + 1, numberOfColumns - 1))
        let c2 = max(c1, min(rect.maxCol + 1, numberOfColumns - 1))

        let topLeft = frameOfCell(atColumn: c1, row: r1)
        let bottomRight = frameOfCell(atColumn: c2, row: r2)
        let unionRect = topLeft.union(bottomRight)

        guard !unionRect.isNull, !unionRect.isEmpty else {
            selectionBorderLayer.isHidden = true
            selectionHandleLayer.isHidden = true
            return
        }

        if selectionBorderLayer.superlayer == nil {
            wantsLayer = true
            layer?.addSublayer(selectionBorderLayer)
        }
        if selectionHandleLayer.superlayer == nil {
            wantsLayer = true
            layer?.addSublayer(selectionHandleLayer)
        }
        applySelectionBorderColor()
        let borderFrame = unionRect.insetBy(dx: -0.5, dy: -0.5)
        selectionBorderLayer.frame = borderFrame
        selectionBorderLayer.isHidden = false

        // Punto de arrastre estilo Excel en la esquina inferior derecha de la selección
        let handleSize: CGFloat = 6.0
        selectionHandleLayer.frame = CGRect(
            x: borderFrame.maxX - handleSize * 0.5,
            y: borderFrame.maxY - handleSize * 0.5,
            width: handleSize,
            height: handleSize
        )
        selectionHandleLayer.isHidden = false
    }

    override func mouseDown(with event: NSEvent) {
        stopAutoScrollTimer()
        dragMode = .none
        lastDragEndpoint = nil
        didMoveDuringDrag = false

        let localPoint = convert(event.locationInWindow, from: nil)
        let clickedRow = row(at: localPoint)
        let clickedCol = column(at: localPoint)

        guard clickedRow >= 0, clickedCol >= 0 else {
            super.mouseDown(with: event)
            return
        }

        // Columna `#`: clic selecciona la fila completa; arrastrar verticalmente selecciona múltiples filas
        if clickedCol == 0 {
            window?.makeFirstResponder(self)
            let maxCol = max(0, numberOfColumns - 2)
            if event.modifierFlags.contains(.shift),
               let anchor = coordinator?.currentAnchorDisplayCell {
                let rect = SpreadsheetDisplayRect(
                    anchorRow: anchor.displayRow,
                    anchorCol: 0,
                    endRow: clickedRow,
                    endCol: maxCol
                )
                dragMode = .rows(anchorDisplayRow: anchor.displayRow)
                lastDragEndpoint = (clickedRow, maxCol)
                didMoveDuringDrag = true
                coordinator?.updateLiveDragSelection(rect: rect, anchorDisplayRow: anchor.displayRow, anchorDataCol: 0, isFinal: false)
            } else {
                dragMode = .rows(anchorDisplayRow: clickedRow)
                lastDragEndpoint = (clickedRow, maxCol)
                let rect = SpreadsheetDisplayRect(
                    anchorRow: clickedRow,
                    anchorCol: 0,
                    endRow: clickedRow,
                    endCol: maxCol
                )
                coordinator?.updateLiveDragSelection(rect: rect, anchorDisplayRow: clickedRow, anchorDataCol: 0, isFinal: false)
            }
            startAutoScrollTimer()
            return
        }

        let dataCol = clickedCol - 1
        if event.clickCount >= 2 {
            coordinator?.beginInlineEditing(displayRow: clickedRow, dataCol: dataCol)
            return
        }

        window?.makeFirstResponder(self)

        // ⌘+Clic: alternar celda individual (selección discontinua) sin iniciar arrastre rectangular
        if event.modifierFlags.contains(.command) {
            coordinator?.handleCellClick(displayRow: clickedRow, dataCol: dataCol, modifiers: event.modifierFlags)
            return
        }

        // ⇧+Clic: extender rango desde ancla actual y permitir continuar arrastrando
        if event.modifierFlags.contains(.shift),
           let anchor = coordinator?.currentAnchorDisplayCell {
            let rect = SpreadsheetDisplayRect(
                anchorRow: anchor.displayRow,
                anchorCol: anchor.dataCol,
                endRow: clickedRow,
                endCol: dataCol
            )
            dragMode = .cells(anchorDisplayRow: anchor.displayRow, anchorDataCol: anchor.dataCol)
            lastDragEndpoint = (clickedRow, dataCol)
            didMoveDuringDrag = true
            coordinator?.updateLiveDragSelection(rect: rect, anchorDisplayRow: anchor.displayRow, anchorDataCol: anchor.dataCol, isFinal: false)
            startAutoScrollTimer()
            return
        }

        // Clic normal: fija el ancla e inicia arrastre rectangular de filas × columnas
        coordinator?.handleCellClick(displayRow: clickedRow, dataCol: dataCol, modifiers: [])
        dragMode = .cells(anchorDisplayRow: clickedRow, anchorDataCol: dataCol)
        lastDragEndpoint = (clickedRow, dataCol)
        startAutoScrollTimer()
    }

    override func mouseDragged(with event: NSEvent) {
        guard case .none = dragMode else {
            autoscroll(with: event)
            let localPoint = convert(event.locationInWindow, from: nil)
            extendDragSelection(to: localPoint)
            return
        }
        super.mouseDragged(with: event)
    }

    override func mouseUp(with event: NSEvent) {
        stopAutoScrollTimer()
        defer {
            dragMode = .none
            lastDragEndpoint = nil
            didMoveDuringDrag = false
        }
        guard case .none = dragMode else {
            if didMoveDuringDrag {
                coordinator?.finishLiveDragSelection()
            } else if case .rows = dragMode {
                coordinator?.finishLiveDragSelection()
            }
            return
        }
        super.mouseUp(with: event)
    }

    private func extendDragSelection(to localPoint: NSPoint) {
        guard let targetRow = clampedDisplayRow(for: localPoint) else { return }

        switch dragMode {
        case .none:
            return
        case .cells(let anchorRow, let anchorCol):
            guard let targetCol = clampedDataCol(for: localPoint) else { return }
            if let last = lastDragEndpoint, last.displayRow == targetRow && last.dataCol == targetCol {
                return
            }
            lastDragEndpoint = (targetRow, targetCol)
            didMoveDuringDrag = true
            let rect = SpreadsheetDisplayRect(
                anchorRow: anchorRow,
                anchorCol: anchorCol,
                endRow: targetRow,
                endCol: targetCol
            )
            coordinator?.updateLiveDragSelection(
                rect: rect,
                anchorDisplayRow: anchorRow,
                anchorDataCol: anchorCol,
                isFinal: false
            )
        case .rows(let anchorRow):
            let maxCol = max(0, numberOfColumns - 2)
            if let last = lastDragEndpoint, last.displayRow == targetRow {
                return
            }
            lastDragEndpoint = (targetRow, maxCol)
            didMoveDuringDrag = true
            let rect = SpreadsheetDisplayRect(
                anchorRow: anchorRow,
                anchorCol: 0,
                endRow: targetRow,
                endCol: maxCol
            )
            coordinator?.updateLiveDragSelection(
                rect: rect,
                anchorDisplayRow: anchorRow,
                anchorDataCol: 0,
                isFinal: false
            )
        }
    }

    private func clampedDisplayRow(for localPoint: NSPoint) -> Int? {
        guard numberOfRows > 0 else { return nil }
        let r = row(at: localPoint)
        if r >= 0 { return r }
        return localPoint.y < 0 ? 0 : (numberOfRows - 1)
    }

    private func clampedDataCol(for localPoint: NSPoint) -> Int? {
        guard numberOfColumns > 1 else { return nil }
        let c = column(at: localPoint)
        if c >= 1 { return c - 1 }
        if c == 0 || localPoint.x < rect(ofColumn: 1).minX {
            return 0
        }
        return numberOfColumns - 2
    }

    private func startAutoScrollTimer() {
        stopAutoScrollTimer()
        let timer = Timer(timeInterval: 0.045, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.performEdgeAutoScrollTick()
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        RunLoop.main.add(timer, forMode: .eventTracking)
        autoScrollTimer = timer
    }

    private func stopAutoScrollTimer() {
        autoScrollTimer?.invalidate()
        autoScrollTimer = nil
    }

    private func performEdgeAutoScrollTick() {
        guard case .none = dragMode else {
            guard let window, let scrollView = enclosingScrollView else {
                stopAutoScrollTimer()
                return
            }
            let mouseInWindow = window.mouseLocationOutsideOfEventStream
            let localPoint = convert(mouseInWindow, from: nil)
            let vis = visibleRect

            var dx: CGFloat = 0
            var dy: CGFloat = 0
            if localPoint.y < vis.minY {
                dy = -min(36, max(10, (vis.minY - localPoint.y) * 0.45))
            } else if localPoint.y > vis.maxY {
                dy = min(36, max(10, (localPoint.y - vis.maxY) * 0.45))
            }
            if case .cells = dragMode {
                if localPoint.x < vis.minX + 48 {
                    dx = -min(42, max(10, (vis.minX + 48 - localPoint.x) * 0.45))
                } else if localPoint.x > vis.maxX {
                    dx = min(42, max(10, (localPoint.x - vis.maxX) * 0.45))
                }
            }

            if dx != 0 || dy != 0 {
                let clipView = scrollView.contentView
                let maxOriginX = max(0, bounds.width - clipView.bounds.width)
                let maxOriginY = max(0, bounds.height - clipView.bounds.height)
                let nextOrigin = NSPoint(
                    x: min(max(0, clipView.bounds.origin.x + dx), maxOriginX),
                    y: min(max(0, clipView.bounds.origin.y + dy), maxOriginY)
                )
                clipView.scroll(to: nextOrigin)
                scrollView.reflectScrolledClipView(clipView)
                let updatedLocal = convert(window.mouseLocationOutsideOfEventStream, from: nil)
                extendDragSelection(to: updatedLocal)
            }
            return
        }
        stopAutoScrollTimer()
    }

    override func keyDown(with event: NSEvent) {
        let mods = event.modifierFlags.intersection([.command, .control, .option, .shift])

        // Dejar pasar atajos con Command o Control al responder chain (⌘C, ⌘V, ⌘X, ⌘Z, ⌘S, ⌘F, ⌘B, ⌘I)
        if mods.contains(.command) || mods.contains(.control) {
            super.keyDown(with: event)
            return
        }

        let shift = mods.contains(.shift)
        switch event.keyCode {
        case 126: // Up
            coordinator?.handleArrowNavigation(rowDelta: -1, colDelta: 0, extendSelection: shift)
            return
        case 125: // Down
            coordinator?.handleArrowNavigation(rowDelta: 1, colDelta: 0, extendSelection: shift)
            return
        case 123: // Left
            coordinator?.handleArrowNavigation(rowDelta: 0, colDelta: -1, extendSelection: shift)
            return
        case 124: // Right
            coordinator?.handleArrowNavigation(rowDelta: 0, colDelta: 1, extendSelection: shift)
            return
        case 48: // Tab
            coordinator?.handleArrowNavigation(rowDelta: 0, colDelta: shift ? -1 : 1, extendSelection: false)
            return
        case 36, 76, 120: // Return / Enter / F2
            coordinator?.beginEditOnSelectedCell()
            return
        case 51, 117: // Delete / Forward Delete
            coordinator?.clearSelectedCells()
            return
        case 53, 49: // Escape / Space (dejar que Quick Look los maneje)
            super.keyDown(with: event)
            return
        default:
            break
        }

        // Escribir un carácter imprimible directamente sobre la celda seleccionada inicia la edición al instante (como Excel)
        if !mods.contains(.option),
           let chars = event.characters,
           !chars.isEmpty,
           chars.unicodeScalars.allSatisfy({ $0.value >= 0x20 && $0.value != 0x7F }) {
            coordinator?.beginEditOnSelectedCell(initialTypedText: chars)
            return
        }

        super.keyDown(with: event)
    }

    override func menu(for event: NSEvent) -> NSMenu? {
        guard let coordinator else { return nil }
        let localPoint = convert(event.locationInWindow, from: nil)
        let clickedRow = row(at: localPoint)
        let clickedCol = column(at: localPoint)

        if clickedRow >= 0, clickedRow < coordinator.parent.visibleRowIndices.count, clickedCol >= 1 {
            let dataCol = clickedCol - 1
            let dataRow = coordinator.parent.visibleRowIndices[clickedRow]
            let coord = SpreadsheetCellCoord(row: dataRow, col: dataCol)
            let alreadySelected = coordinator.parent.selectedRange.contains(coord) || coordinator.parent.selectedCell == coord
            if !alreadySelected {
                coordinator.parent.onSelectCell(coord, [])
            }
        }

        let loc = LocalizationManager.shared
        let editable = coordinator.parent.isEditingEnabled
        let hasMergeRange = coordinator.parent.selectedRange.count > 1
        let menu = NSMenu(title: "MacSheets")

        func makeItem(_ title: String, action: Selector, tag: SpreadsheetContextMenuAction? = nil, keyEquivalent: String = "", modifiers: NSEvent.ModifierFlags = [.command], systemImage: String? = nil, enabled: Bool = true) -> NSMenuItem {
            let item = NSMenuItem(title: title, action: enabled ? action : nil, keyEquivalent: keyEquivalent)
            item.target = self
            if !keyEquivalent.isEmpty { item.keyEquivalentModifierMask = modifiers }
            if let tag { item.representedObject = tag }
            if let systemImage {
                item.image = NSImage(systemSymbolName: systemImage, accessibilityDescription: title)
            }
            return item
        }

        // 1. Portapapeles (igual a Google Sheets)
        menu.addItem(makeItem(loc.text(es: "Cortar", en: "Cut"), action: #selector(ctxDispatch(_:)), tag: .cut, keyEquivalent: "x", systemImage: "scissors", enabled: editable))
        menu.addItem(makeItem(loc.text(es: "Copiar", en: "Copy"), action: #selector(ctxDispatch(_:)), tag: .copy, keyEquivalent: "c", systemImage: "doc.on.doc"))
        menu.addItem(makeItem(loc.text(es: "Pegar", en: "Paste"), action: #selector(ctxDispatch(_:)), tag: .paste, keyEquivalent: "v", systemImage: "doc.on.clipboard", enabled: editable))

        let copySpecialItem = NSMenuItem(title: loc.text(es: "Copiar como…", en: "Copy as…"), action: nil, keyEquivalent: "")
        copySpecialItem.image = NSImage(systemSymbolName: "square.and.arrow.up", accessibilityDescription: nil)
        let copySpecialMenu = NSMenu()
        copySpecialMenu.addItem(makeItem("CSV", action: #selector(ctxDispatch(_:)), tag: .copyAsCSV, systemImage: "tablecells"))
        copySpecialMenu.addItem(makeItem("Markdown", action: #selector(ctxDispatch(_:)), tag: .copyAsMarkdown, systemImage: "doc.plaintext"))
        copySpecialMenu.addItem(makeItem("JSON", action: #selector(ctxDispatch(_:)), tag: .copyAsJSON, systemImage: "curlybraces"))
        copySpecialItem.submenu = copySpecialMenu
        menu.addItem(copySpecialItem)

        menu.addItem(.separator())

        // 2. Filas y Columnas (igual a Google Sheets)
        menu.addItem(makeItem(loc.text(es: "Insertar 1 fila arriba", en: "Insert 1 row above"), action: #selector(ctxDispatch(_:)), tag: .insertRowAbove, systemImage: "plus.rectangle.on.rectangle", enabled: editable))
        menu.addItem(makeItem(loc.text(es: "Insertar 1 fila abajo", en: "Insert 1 row below"), action: #selector(ctxDispatch(_:)), tag: .insertRowBelow, systemImage: "plus.rectangle", enabled: editable))
        menu.addItem(makeItem(loc.text(es: "Insertar 1 columna a la izquierda", en: "Insert 1 column left"), action: #selector(ctxDispatch(_:)), tag: .insertColumnLeft, systemImage: "arrow.left.to.line", enabled: editable))
        menu.addItem(makeItem(loc.text(es: "Insertar 1 columna a la derecha", en: "Insert 1 column right"), action: #selector(ctxDispatch(_:)), tag: .insertColumnRight, systemImage: "arrow.right.to.line", enabled: editable))
        menu.addItem(.separator())
        menu.addItem(makeItem(loc.text(es: "Eliminar fila", en: "Delete row"), action: #selector(ctxDispatch(_:)), tag: .deleteRow, systemImage: "minus.rectangle", enabled: editable))
        menu.addItem(makeItem(loc.text(es: "Eliminar columna", en: "Delete column"), action: #selector(ctxDispatch(_:)), tag: .deleteColumn, systemImage: "rectangle.badge.minus", enabled: editable))
        menu.addItem(makeItem(loc.text(es: "Vaciar celda(s)", en: "Clear cell(s)"), action: #selector(ctxDispatch(_:)), tag: .clearCells, systemImage: "eraser", enabled: editable))

        menu.addItem(.separator())

        // 3. Datos, Orden, Filtros, Combinar e Inmovilizar
        menu.addItem(makeItem(loc.text(es: "Ordenar hoja A → Z", en: "Sort sheet A → Z"), action: #selector(ctxDispatch(_:)), tag: .sortAscending, systemImage: "arrow.up.arrow.down", enabled: editable))
        menu.addItem(makeItem(loc.text(es: "Ordenar hoja Z → A", en: "Sort sheet Z → A"), action: #selector(ctxDispatch(_:)), tag: .sortDescending, systemImage: "arrow.up.arrow.down", enabled: editable))
        menu.addItem(makeItem(loc.text(es: "Crear / quitar filtro", en: "Create a filter"), action: #selector(ctxDispatch(_:)), tag: .toggleFilter, systemImage: "line.3.horizontal.decrease.circle"))
        if hasMergeRange {
            menu.addItem(makeItem(loc.text(es: "Combinar / separar celdas", en: "Merge / Unmerge cells"), action: #selector(ctxDispatch(_:)), tag: .toggleMerge, systemImage: "rectangle.arrowtriangle.2.inward", enabled: editable))
        }
        menu.addItem(makeItem(loc.text(es: "Inmovilizar / liberar fila 1", en: "Freeze / unfreeze row 1"), action: #selector(ctxDispatch(_:)), tag: .freezeTopRow, systemImage: "pin"))

        menu.addItem(.separator())

        // 4. Insertar y Formato rápido
        menu.addItem(makeItem(loc.text(es: "Insertar enlace…", en: "Insert link…"), action: #selector(ctxDispatch(_:)), tag: .insertLink, keyEquivalent: "k", systemImage: "link", enabled: editable))
        menu.addItem(makeItem(loc.text(es: "Insertar nota…", en: "Insert note…"), action: #selector(ctxDispatch(_:)), tag: .insertNote, systemImage: "note.text", enabled: editable))
        menu.addItem(makeItem(loc.text(es: "Insertar gráfico…", en: "Insert chart…"), action: #selector(ctxDispatch(_:)), tag: .insertChart, systemImage: "chart.bar.xaxis"))

        let fmtItem = NSMenuItem(title: loc.text(es: "Formato rápido", en: "Quick format"), action: nil, keyEquivalent: "")
        fmtItem.image = NSImage(systemSymbolName: "textformat", accessibilityDescription: nil)
        let fmtMenu = NSMenu()
        fmtMenu.addItem(makeItem(loc.text(es: "Negrita", en: "Bold"), action: #selector(ctxDispatch(_:)), tag: .toggleBold, keyEquivalent: "b", systemImage: "bold", enabled: editable))
        fmtMenu.addItem(makeItem(loc.text(es: "Cursiva", en: "Italic"), action: #selector(ctxDispatch(_:)), tag: .toggleItalic, keyEquivalent: "i", systemImage: "italic", enabled: editable))
        fmtMenu.addItem(.separator())
        fmtMenu.addItem(makeItem(loc.text(es: "Borrar formato", en: "Clear formatting"), action: #selector(ctxDispatch(_:)), tag: .clearFormatting, systemImage: "eraser", enabled: editable))
        fmtItem.submenu = fmtMenu
        menu.addItem(fmtItem)

        return menu
    }

    @objc private func ctxDispatch(_ sender: NSMenuItem) {
        guard let action = sender.representedObject as? SpreadsheetContextMenuAction else { return }
        coordinator?.parent.onContextAction?(action)
    }
}

// MARK: - Encabezado de Columnas con Selección de Columnas por Arrastre (preservando Redimensionado y Ordenamiento)

@MainActor
private final class SpreadsheetNSTableHeaderView: NSTableHeaderView {
    weak var coordinator: NativeSpreadsheetGridView.Coordinator?

    private var dragAnchorDataCol: Int? = nil
    private var dragStartPoint: NSPoint = .zero
    private var lastDraggedDataCol: Int? = nil
    private var didDragColumnRange = false

    override func mouseDown(with event: NSEvent) {
        dragAnchorDataCol = nil
        lastDraggedDataCol = nil
        didDragColumnRange = false

        let localPoint = convert(event.locationInWindow, from: nil)
        let col = column(at: localPoint)

        // Preservar 100% el redimensionado nativo de columnas al arrastrar cerca de cualquier divisor,
        // y autoajustar al ancho del ítem más ancho con doble clic (estilo Google Sheets)
        if col >= 0 {
            let rect = headerRect(ofColumn: col)
            let nearRightDivider = col >= 1 && abs(localPoint.x - rect.maxX) <= 5.5
            let nearLeftDivider = col >= 2 && abs(localPoint.x - rect.minX) <= 5.5
            if nearRightDivider || nearLeftDivider {
                let targetCol = nearRightDivider ? col : (col - 1)
                if event.clickCount == 2, targetCol >= 1 {
                    coordinator?.autoFitColumnWidth(dataCol: targetCol - 1)
                    return
                }
                super.mouseDown(with: event)
                return
            }
        }

        // Columna 0 (`#`): clic selecciona toda la tabla
        guard col >= 1, let coordinator, coordinator.visibleRowCount > 0 else {
            super.mouseDown(with: event)
            return
        }

        let dataCol = col - 1
        tableView?.window?.makeFirstResponder(tableView)
        dragStartPoint = localPoint

        // ⇧+Clic en encabezado: seleccionar columnas desde el ancla actual hasta esta columna
        if event.modifierFlags.contains(.shift),
           let anchor = coordinator.currentAnchorDisplayCell {
            dragAnchorDataCol = anchor.dataCol
            lastDraggedDataCol = dataCol
            didDragColumnRange = true
            let rect = SpreadsheetDisplayRect(
                anchorRow: 0,
                anchorCol: anchor.dataCol,
                endRow: coordinator.visibleRowCount - 1,
                endCol: dataCol
            )
            coordinator.updateLiveDragSelection(rect: rect, anchorDisplayRow: 0, anchorDataCol: anchor.dataCol, isFinal: false)
            return
        }

        dragAnchorDataCol = dataCol
        lastDraggedDataCol = dataCol
    }

    override func mouseDragged(with event: NSEvent) {
        guard let anchorCol = dragAnchorDataCol, let coordinator, coordinator.visibleRowCount > 0 else {
            super.mouseDragged(with: event)
            return
        }

        let localPoint = convert(event.locationInWindow, from: nil)
        let targetCol = clampedHeaderDataCol(for: localPoint)
        let dx = abs(localPoint.x - dragStartPoint.x)
        let dy = abs(localPoint.y - dragStartPoint.y)

        if !didDragColumnRange && targetCol == anchorCol && hypot(dx, dy) < 6 {
            return
        }

        if let tv = tableView {
            tv.scrollColumnToVisible(targetCol + 1)
        }

        if didDragColumnRange && lastDraggedDataCol == targetCol {
            return
        }

        didDragColumnRange = true
        lastDraggedDataCol = targetCol

        let rect = SpreadsheetDisplayRect(
            anchorRow: 0,
            anchorCol: anchorCol,
            endRow: coordinator.visibleRowCount - 1,
            endCol: targetCol
        )
        coordinator.updateLiveDragSelection(
            rect: rect,
            anchorDisplayRow: 0,
            anchorDataCol: anchorCol,
            isFinal: false
        )
    }

    override func mouseUp(with event: NSEvent) {
        defer {
            dragAnchorDataCol = nil
            lastDraggedDataCol = nil
            didDragColumnRange = false
        }

        guard let anchorCol = dragAnchorDataCol, let coordinator else {
            super.mouseUp(with: event)
            return
        }

        if didDragColumnRange {
            coordinator.finishLiveDragSelection()
        } else if event.modifierFlags.contains(.option), coordinator.visibleRowCount > 0 {
            let rect = SpreadsheetDisplayRect(
                anchorRow: 0,
                anchorCol: anchorCol,
                endRow: coordinator.visibleRowCount - 1,
                endCol: anchorCol
            )
            coordinator.updateLiveDragSelection(
                rect: rect,
                anchorDisplayRow: 0,
                anchorDataCol: anchorCol,
                isFinal: true
            )
        } else {
            // Clic simple sobre el encabezado conserva ordenamiento A→Z / Z→A
            coordinator.handleColumnHeaderSortClick(dataCol: anchorCol)
        }
    }

    private func clampedHeaderDataCol(for localPoint: NSPoint) -> Int {
        guard let tv = tableView, tv.numberOfColumns > 1 else { return 0 }
        let c = column(at: localPoint)
        if c >= 1 { return c - 1 }
        if c == 0 || localPoint.x < headerRect(ofColumn: 1).minX {
            return 0
        }
        return tv.numberOfColumns - 2
    }
}

// MARK: - Celdas Reciclables Ultraligeras (Zero Subview Churn)

@MainActor
private final class SpreadsheetRowNumberCellView: NSView {
    private let label = NSTextField(labelWithString: "")
    private var isCurrentlySelected: Bool = false
    private var currentZoomScale: CGFloat = 1.0

    init(identifier: NSUserInterfaceItemIdentifier) {
        super.init(frame: .zero)
        self.identifier = identifier
        wantsLayer = true
        updateLayerBackground()

        label.font = NSFont.monospacedDigitSystemFont(ofSize: 10.5, weight: .regular)
        label.textColor = .secondaryLabelColor
        label.alignment = .center
        label.lineBreakMode = .byTruncatingTail
        label.translatesAutoresizingMaskIntoConstraints = false
        addSubview(label)

        NSLayoutConstraint.activate([
            label.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 4),
            label.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -4),
            label.centerYAnchor.constraint(equalTo: centerYAnchor)
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        updateLayerBackground()
    }

    private func updateLayerBackground() {
        let pt = max(8.0, min(24.0, 10.5 * currentZoomScale))
        if isCurrentlySelected {
            layer?.backgroundColor = SpreadsheetPaperTheme.editAccent.withAlphaComponent(0.18).cgColor
            label.textColor = SpreadsheetPaperTheme.editAccent
            label.font = NSFont.monospacedDigitSystemFont(ofSize: pt, weight: .semibold)
        } else {
            layer?.backgroundColor = SpreadsheetPaperTheme.headerBackground.cgColor
            label.textColor = SpreadsheetPaperTheme.rowNumberInk
            label.font = NSFont.monospacedDigitSystemFont(ofSize: pt, weight: .regular)
        }
    }

    func configure(rowNumber: Int, isSelected: Bool, zoomScale: CGFloat) {
        let text = "\(rowNumber)"
        if label.stringValue != text {
            label.stringValue = text
        }
        let scaleChanged = abs(currentZoomScale - zoomScale) > 0.01
        if isCurrentlySelected != isSelected || scaleChanged {
            isCurrentlySelected = isSelected
            currentZoomScale = zoomScale
            updateLayerBackground()
        }
    }

    func updateSelected(_ isSelected: Bool) {
        guard isCurrentlySelected != isSelected else { return }
        isCurrentlySelected = isSelected
        updateLayerBackground()
    }
}

@MainActor
private final class SpreadsheetDataCellView: NSView {
    private struct FontCacheKey: Hashable {
        let family: String
        let sizeTenths: Int
        let isBold: Bool
        let isItalic: Bool
    }

    private static var fontCache: [FontCacheKey: NSFont] = [:]

    static func resolvedFont(
        familyName: String?,
        defaultFamily: PreviewFontFamily,
        defaultFamilyName: String = "",
        pointSize: CGFloat,
        isBold: Bool,
        isItalic: Bool
    ) -> NSFont {
        let clampedSize = max(7.0, min(96.0, pointSize))
        let trimmedCustom = familyName?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let trimmedDefault = defaultFamilyName.trimmingCharacters(in: .whitespacesAndNewlines)
        let effectiveFamilyName: String
        if !trimmedCustom.isEmpty {
            effectiveFamilyName = trimmedCustom
        } else if !trimmedDefault.isEmpty {
            effectiveFamilyName = trimmedDefault
        } else {
            effectiveFamilyName = defaultFamily.rawValue
        }

        let key = FontCacheKey(
            family: effectiveFamilyName,
            sizeTenths: Int((clampedSize * 10).rounded()),
            isBold: isBold,
            isItalic: isItalic
        )
        if let cached = fontCache[key] {
            return cached
        }

        let weight: NSFont.Weight = isBold ? .semibold : .regular
        let font = PreviewFontResolver.resolveNSFont(
            familyName: effectiveFamilyName,
            size: clampedSize,
            weight: weight,
            italic: isItalic
        )

        if fontCache.count > 512 {
            fontCache.removeAll(keepingCapacity: true)
        }
        fontCache[key] = font
        return font
    }

    let textField = NSTextField(string: "")
    private var topConstraint: NSLayoutConstraint!
    private var centerYConstraint: NSLayoutConstraint!
    private var bottomConstraint: NSLayoutConstraint!

    private let topBorderLayer = CAShapeLayer()
    private let bottomBorderLayer = CAShapeLayer()
    private let bottomDoubleInnerLayer = CALayer()
    private let leftBorderLayer = CAShapeLayer()
    private let rightBorderLayer = CAShapeLayer()
    private let noteTriangleLayer = CAShapeLayer()

    private var baseCustomFill: NSColor? = nil
    private var conditionalFill: NSColor? = nil
    private var hasCustomBorders: Bool = false
    private var explicitBorders: SpreadsheetCellBorders? = nil
    private var isCurrentlyZebra: Bool = false
    private var isCurrentlySelected: Bool = false
    private var isCurrentlyPrimary: Bool = false
    private var showPrimaryOutline: Bool = true
    private var isCurrentlyEditing: Bool = false
    private var hadAttributedText: Bool = false
    private var hasNoteIndicator: Bool = false
    private var currentVerticalAlignment: SpreadsheetVerticalAlignment = .middle

    init(identifier: NSUserInterfaceItemIdentifier) {
        super.init(frame: .zero)
        self.identifier = identifier
        wantsLayer = true

        textField.appearance = SpreadsheetPaperTheme.aquaAppearance
        textField.isBordered = false
        textField.drawsBackground = false
        textField.isEditable = false
        textField.isSelectable = false
        textField.focusRingType = .none
        textField.font = NSFont.systemFont(ofSize: 12, weight: .regular)
        textField.textColor = SpreadsheetPaperTheme.defaultInk
        textField.lineBreakMode = .byTruncatingTail
        textField.usesSingleLineMode = true
        textField.cell?.truncatesLastVisibleLine = true
        textField.translatesAutoresizingMaskIntoConstraints = false
        addSubview(textField)

        topConstraint = textField.topAnchor.constraint(equalTo: topAnchor, constant: 2)
        centerYConstraint = textField.centerYAnchor.constraint(equalTo: centerYAnchor)
        centerYConstraint.priority = .defaultHigh
        bottomConstraint = textField.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -2)
        let minTopConstraint = textField.topAnchor.constraint(greaterThanOrEqualTo: topAnchor, constant: 1)
        let maxBottomConstraint = textField.bottomAnchor.constraint(lessThanOrEqualTo: bottomAnchor, constant: -1)
        textField.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        textField.setContentCompressionResistancePriority(.defaultLow, for: .vertical)

        NSLayoutConstraint.activate([
            textField.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 5),
            textField.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -5),
            minTopConstraint,
            maxBottomConstraint,
            centerYConstraint
        ])

        for edge in [topBorderLayer, bottomBorderLayer, bottomDoubleInnerLayer, leftBorderLayer, rightBorderLayer] {
            edge.isHidden = true
            edge.zPosition = 5
            layer?.addSublayer(edge)
        }
        noteTriangleLayer.fillColor = NSColor(srgbRed: 0.95, green: 0.55, blue: 0.05, alpha: 1.0).cgColor
        noteTriangleLayer.isHidden = true
        noteTriangleLayer.zPosition = 6
        layer?.addSublayer(noteTriangleLayer)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func layout() {
        super.layout()
        let availW = max(10, bounds.width - 10)
        if abs(textField.preferredMaxLayoutWidth - availW) > 0.5 {
            textField.preferredMaxLayoutWidth = availW
        }
        layoutBorderAndNoteLayers()
    }

    func configure(
        text: String,
        style: SpreadsheetCellStyle?,
        defaultFontFamily: PreviewFontFamily,
        defaultFontFamilyName: String = "",
        defaultFontSize: Double,
        zoomScale: CGFloat,
        wrapText: Bool,
        isPrimary: Bool,
        isSelected: Bool,
        isZebra: Bool,
        showPrimaryOutline: Bool,
        conditionalOverlay: SpreadsheetConditionalOverlay? = nil,
        hyperlink: String? = nil,
        noteText: String? = nil
    ) {
        isCurrentlyPrimary = isPrimary
        isCurrentlySelected = isSelected
        isCurrentlyZebra = isZebra
        self.showPrimaryOutline = showPrimaryOutline

        let isBold = style?.isBold ?? false
        let isItalic = style?.isItalic ?? false
        let hasLink = (hyperlink?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false)
        let isUnderline = (style?.isUnderline ?? false) || hasLink
        let isStrikethrough = style?.isStrikethrough ?? false
        let basePt = style?.fontSize ?? defaultFontSize
        let targetFont = Self.resolvedFont(
            familyName: style?.fontFamily,
            defaultFamily: defaultFontFamily,
            defaultFamilyName: defaultFontFamilyName,
            pointSize: CGFloat(basePt) * zoomScale,
            isBold: isBold,
            isItalic: isItalic
        )

        if textField.font != targetFont {
            textField.font = targetFont
        }

        let targetAlign: NSTextAlignment = {
            switch style?.alignment ?? .leading {
            case .leading: return .left
            case .center: return .center
            case .trailing: return .right
            }
        }()
        if textField.alignment != targetAlign {
            textField.alignment = targetAlign
        }

        let targetVAlign = style?.verticalAlignment ?? .middle
        if targetVAlign != currentVerticalAlignment {
            currentVerticalAlignment = targetVAlign
            topConstraint.isActive = (targetVAlign == .top)
            centerYConstraint.isActive = (targetVAlign == .middle)
            bottomConstraint.isActive = (targetVAlign == .bottom)
        }

        let effectiveWrap = wrapText || (style?.wrapText ?? false)
        textField.usesSingleLineMode = !effectiveWrap
        textField.maximumNumberOfLines = effectiveWrap ? 0 : 1
        textField.lineBreakMode = effectiveWrap ? .byWordWrapping : .byTruncatingTail

        let targetColor: NSColor
        if hasLink {
            targetColor = NSColor(srgbRed: 0x0B / 255.0, green: 0x57 / 255.0, blue: 0xD0 / 255.0, alpha: 1.0)
        } else if let overlayTextHex = conditionalOverlay?.textHex,
                  let ovColor = OfficeColorCodec.nsColor(fromHex: overlayTextHex) {
            targetColor = ovColor
        } else if let hex = style?.textColorHex, let customColor = OfficeColorCodec.nsColor(fromHex: hex) {
            targetColor = customColor
        } else {
            targetColor = SpreadsheetPaperTheme.defaultInk
        }
        textField.textColor = targetColor

        if isUnderline || isStrikethrough {
            var attrs: [NSAttributedString.Key: Any] = [
                .font: targetFont,
                .foregroundColor: targetColor
            ]
            if isUnderline {
                attrs[.underlineStyle] = NSUnderlineStyle.single.rawValue
            }
            if isStrikethrough {
                attrs[.strikethroughStyle] = NSUnderlineStyle.single.rawValue
            }
            textField.attributedStringValue = NSAttributedString(string: text, attributes: attrs)
            hadAttributedText = true
        } else if hadAttributedText || textField.stringValue != text {
            textField.stringValue = text
            hadAttributedText = false
        }

        if let fillHex = style?.fillColorHex, let fill = OfficeColorCodec.nsColor(fromHex: fillHex) {
            baseCustomFill = fill
        } else {
            baseCustomFill = nil
        }
        if let ovFillHex = conditionalOverlay?.fillHex, let ovFill = OfficeColorCodec.nsColor(fromHex: ovFillHex) {
            conditionalFill = ovFill
        } else {
            conditionalFill = nil
        }

        explicitBorders = (style?.borders?.isEmpty == false) ? style?.borders : nil
        hasCustomBorders = (style?.hasBorders ?? false) && (explicitBorders == nil)

        let trimmedNote = noteText?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        hasNoteIndicator = !trimmedNote.isEmpty
        if hasNoteIndicator {
            self.toolTip = trimmedNote
        } else if hasLink, let link = hyperlink {
            self.toolTip = "⌘+Click: \(link)"
        } else {
            self.toolTip = nil
        }

        applyResolvedLayerAppearance()
        layoutBorderAndNoteLayers()
    }

    func updateSelection(isPrimary: Bool, isSelected: Bool, showPrimaryOutline: Bool) {
        guard isCurrentlyPrimary != isPrimary
            || isCurrentlySelected != isSelected
            || self.showPrimaryOutline != showPrimaryOutline else {
            return
        }
        isCurrentlyPrimary = isPrimary
        isCurrentlySelected = isSelected
        self.showPrimaryOutline = showPrimaryOutline
        applyResolvedLayerAppearance()
    }

    func setEditingAppearance(_ isEditing: Bool) {
        isCurrentlyEditing = isEditing
        applyResolvedLayerAppearance()
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        applyResolvedLayerAppearance()
    }

    private func resolvedBackgroundColor() -> NSColor {
        if let effectiveFill = conditionalFill ?? baseCustomFill {
            if isCurrentlySelected {
                return effectiveFill.blended(withFraction: isCurrentlyPrimary ? 0.28 : 0.18, of: SpreadsheetPaperTheme.editAccent) ?? effectiveFill
            }
            return effectiveFill
        }
        if isCurrentlySelected {
            return SpreadsheetPaperTheme.editAccent.withAlphaComponent(isCurrentlyPrimary ? 0.16 : 0.11)
        }
        if isCurrentlyZebra {
            return SpreadsheetPaperTheme.zebraTint
        }
        return SpreadsheetPaperTheme.paperBackground
    }

    private func applyResolvedLayerAppearance() {
        if isCurrentlyEditing {
            layer?.backgroundColor = SpreadsheetPaperTheme.paperBackground.cgColor
            layer?.borderColor = SpreadsheetPaperTheme.editAccent.cgColor
            layer?.borderWidth = 1.8
        } else {
            layer?.backgroundColor = resolvedBackgroundColor().cgColor
            if isCurrentlyPrimary && showPrimaryOutline {
                layer?.borderColor = SpreadsheetPaperTheme.editAccent.withAlphaComponent(0.90).cgColor
                layer?.borderWidth = 1.2
            } else if hasCustomBorders {
                layer?.borderColor = NSColor(srgbRed: 0x94 / 255.0, green: 0xA3 / 255.0, blue: 0xB8 / 255.0, alpha: 0.72).cgColor
                layer?.borderWidth = 0.65
            } else {
                layer?.borderColor = nil
                layer?.borderWidth = 0
            }
        }
    }

    private func layoutBorderAndNoteLayers() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }

        let b = bounds
        if let borders = explicitBorders, !borders.isEmpty, b.width > 1, b.height > 1 {
            let colorCG = (borders.colorHex.flatMap { OfficeColorCodec.nsColor(fromHex: $0) } ?? SpreadsheetPaperTheme.defaultInk).cgColor
            func thickness(for st: SpreadsheetBorderStyle) -> CGFloat {
                switch st {
                case .none: return 0
                case .thin, .dotted, .dashed: return 0.75
                case .double: return 1.0
                case .medium: return 1.5
                }
            }
            func dashPattern(for st: SpreadsheetBorderStyle) -> [NSNumber]? {
                switch st {
                case .dotted: return [1.5, 2.0]
                case .dashed: return [4.0, 2.5]
                default: return nil
                }
            }
            func configureEdge(_ layer: CAShapeLayer, style: SpreadsheetBorderStyle, start: CGPoint, end: CGPoint) {
                guard style != .none else {
                    layer.isHidden = true
                    return
                }
                let path = CGMutablePath()
                path.move(to: start)
                path.addLine(to: end)
                layer.path = path
                layer.strokeColor = colorCG
                layer.fillColor = nil
                layer.lineWidth = thickness(for: style)
                layer.lineDashPattern = dashPattern(for: style)
                layer.frame = b
                layer.isHidden = false
            }

            let topT = thickness(for: borders.top)
            configureEdge(topBorderLayer, style: borders.top, start: CGPoint(x: 0, y: topT / 2), end: CGPoint(x: b.width, y: topT / 2))

            let botT = thickness(for: borders.bottom)
            configureEdge(bottomBorderLayer, style: borders.bottom, start: CGPoint(x: 0, y: b.height - botT / 2), end: CGPoint(x: b.width, y: b.height - botT / 2))
            if borders.bottom == .double {
                bottomDoubleInnerLayer.backgroundColor = colorCG
                bottomDoubleInnerLayer.frame = CGRect(x: 0, y: max(0, b.height - 3.5), width: b.width, height: 1.0)
                bottomDoubleInnerLayer.isHidden = false
            } else {
                bottomDoubleInnerLayer.isHidden = true
            }

            let leftT = thickness(for: borders.left)
            configureEdge(leftBorderLayer, style: borders.left, start: CGPoint(x: leftT / 2, y: 0), end: CGPoint(x: leftT / 2, y: b.height))

            let rightT = thickness(for: borders.right)
            configureEdge(rightBorderLayer, style: borders.right, start: CGPoint(x: b.width - rightT / 2, y: 0), end: CGPoint(x: b.width - rightT / 2, y: b.height))
        } else {
            topBorderLayer.isHidden = true
            bottomBorderLayer.isHidden = true
            bottomDoubleInnerLayer.isHidden = true
            leftBorderLayer.isHidden = true
            rightBorderLayer.isHidden = true
        }

        if hasNoteIndicator && b.width > 8 && b.height > 8 {
            let triSize: CGFloat = 6.5
            let path = CGMutablePath()
            path.move(to: CGPoint(x: b.width - triSize, y: 0))
            path.addLine(to: CGPoint(x: b.width, y: 0))
            path.addLine(to: CGPoint(x: b.width, y: triSize))
            path.closeSubpath()
            noteTriangleLayer.path = path
            noteTriangleLayer.isHidden = false
        } else {
            noteTriangleLayer.isHidden = true
        }
    }
}

// MARK: - Overlay de Celdas Combinadas (Merged Cells)

@MainActor
private final class SpreadsheetMergedCellsOverlayView: NSView {
    override var isFlipped: Bool { true }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    func rebuild(tableView: SpreadsheetNSTableView, coordinator: NativeSpreadsheetGridView.Coordinator) {
        subviews.forEach { $0.removeFromSuperview() }
        let table = coordinator.parent.table
        let scale = coordinator.zoomScale
        let maxR = tableView.numberOfRows - 1
        let maxC = tableView.numberOfColumns - 1
        guard maxR >= 0, maxC >= 1 else { return }

        for range in table.mergedRanges {
            guard let dStart = coordinator.displayRow(forDataRow: range.startRow),
                  let dEnd = coordinator.displayRow(forDataRow: range.endRow) else { continue }
            let r1 = max(0, min(min(dStart, dEnd), maxR))
            let r2 = max(r1, min(max(dStart, dEnd), maxR))
            let c1 = max(1, min(range.startCol + 1, maxC))
            let c2 = max(c1, min(range.endCol + 1, maxC))
            let topLeft = tableView.frameOfCell(atColumn: c1, row: r1)
            let bottomRight = tableView.frameOfCell(atColumn: c2, row: r2)
            let rect = topLeft.union(bottomRight)
            guard !rect.isNull, !rect.isEmpty else { continue }

            let origin = range.origin
            let rawText = coordinator.parent.showFormulas
                ? (table.formulas[origin] ?? table.value(at: origin.row, col: origin.col))
                : table.value(at: origin.row, col: origin.col)

            // Fusionar estilo del origen con los bordes exteriores del rango combinado (en Excel,
            // el borde derecho vive en `(startRow, endCol)` y el inferior en `(endRow, startCol)`).
            var mergedStyle = table.styles[origin] ?? SpreadsheetCellStyle()
            let rightCoord = SpreadsheetCellCoord(row: range.startRow, col: range.endCol)
            let bottomCoord = SpreadsheetCellCoord(row: range.endRow, col: range.startCol)
            let originBorders = mergedStyle.borders
            let rightBorders = table.styles[rightCoord]?.borders
            let bottomBorders = table.styles[bottomCoord]?.borders
            let combinedBorders = SpreadsheetCellBorders(
                top: originBorders?.top ?? .none,
                bottom: {
                    if let b = bottomBorders?.bottom, b != .none { return b }
                    return originBorders?.bottom ?? .none
                }(),
                left: originBorders?.left ?? .none,
                right: {
                    if let r = rightBorders?.right, r != .none { return r }
                    return originBorders?.right ?? .none
                }(),
                colorHex: originBorders?.colorHex ?? rightBorders?.colorHex ?? bottomBorders?.colorHex
            )
            if !combinedBorders.isEmpty {
                mergedStyle.borders = combinedBorders
            }
            if mergedStyle.fillColorHex == nil {
                mergedStyle.fillColorHex = "FFFFFF"
            }

            let cell = SpreadsheetDataCellView(identifier: NSUserInterfaceItemIdentifier("__merge_cell__"))
            cell.frame = rect
            let shouldWrap = coordinator.parent.wrapText || mergedStyle.wrapText || (r2 > r1) || rawText.contains("\n")
            cell.configure(
                text: rawText,
                style: mergedStyle,
                defaultFontFamily: coordinator.parent.fontFamily,
                defaultFontFamilyName: coordinator.parent.fontFamilyName,
                defaultFontSize: coordinator.parent.fontSize,
                zoomScale: scale,
                wrapText: shouldWrap,
                isPrimary: false,
                isSelected: false,
                isZebra: false,
                showPrimaryOutline: false,
                conditionalOverlay: coordinator.parent.conditionalOverlays[origin],
                hyperlink: table.hyperlinks[origin],
                noteText: table.notes[origin]
            )
            addSubview(cell)
        }
    }
}

// MARK: - Overlay de Imágenes Embebidas (`xl/drawings/drawing*.xml`)

@MainActor
private final class SpreadsheetImagesOverlayView: NSView {
    override var isFlipped: Bool { true }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    private var cachedImages: [String: NSImage] = [:]

    func rebuild(tableView: SpreadsheetNSTableView, coordinator: NativeSpreadsheetGridView.Coordinator) {
        subviews.forEach { $0.removeFromSuperview() }
        let images = coordinator.parent.table.embeddedImages
        let scale = coordinator.zoomScale
        let maxR = tableView.numberOfRows - 1
        let maxC = tableView.numberOfColumns - 1
        guard !images.isEmpty, maxR >= 0, maxC >= 1 else { return }

        for img in images {
            guard let fromDisplayRow = coordinator.displayRow(forDataRow: img.fromRow) else { continue }
            let r1 = max(0, min(fromDisplayRow, maxR))
            let c1 = max(1, min(img.fromCol + 1, maxC))
            let fromRect = tableView.frameOfCell(atColumn: c1, row: r1)
            guard !fromRect.isNull, !fromRect.isEmpty else { continue }

            let originX = fromRect.minX + CGFloat(img.fromColOffsetPx) * scale
            let originY = fromRect.minY + CGFloat(img.fromRowOffsetPx) * scale

            let width: CGFloat
            let height: CGFloat
            if let tc = img.toCol, let tr = img.toRow,
               let toDisplayRow = coordinator.displayRow(forDataRow: tr) {
                let r2 = max(0, min(toDisplayRow, maxR))
                let c2 = max(1, min(tc + 1, maxC))
                let toRect = tableView.frameOfCell(atColumn: c2, row: r2)
                let endX = toRect.minX + CGFloat(img.toColOffsetPx ?? 0) * scale
                let endY = toRect.minY + CGFloat(img.toRowOffsetPx ?? 0) * scale
                width = max(12, endX - originX)
                height = max(12, endY - originY)
            } else if let ew = img.extentWidthPx, let eh = img.extentHeightPx, ew > 0, eh > 0 {
                width = max(12, CGFloat(ew) * scale)
                height = max(12, CGFloat(eh) * scale)
            } else {
                width = max(24, fromRect.width - 8)
                height = max(24, fromRect.height - 8)
            }

            let nsImage: NSImage
            if let cached = cachedImages[img.id] {
                nsImage = cached
            } else if let decoded = NSImage(data: img.imageData) {
                if cachedImages.count > 128 { cachedImages.removeAll(keepingCapacity: true) }
                cachedImages[img.id] = decoded
                nsImage = decoded
            } else {
                continue
            }

            let imageView = NSImageView(frame: CGRect(x: originX, y: originY, width: width, height: height))
            imageView.image = nsImage
            imageView.imageScaling = .scaleAxesIndependently
            imageView.wantsLayer = true
            addSubview(imageView)
        }
    }
}

// MARK: - Overlay de Paneles Inmovilizados (Freeze Panes)

@MainActor
private final class SpreadsheetFrozenPaneOverlayView: NSView {
    override var isFlipped: Bool { true }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.backgroundColor = SpreadsheetPaperTheme.paperBackground.cgColor
        layer?.zPosition = 44
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func renderPane(
        tableView: SpreadsheetNSTableView,
        coordinator: NativeSpreadsheetGridView.Coordinator,
        rowRange: Range<Int>,
        colRange: Range<Int>,
        yOffset: CGFloat = 0
    ) {
        subviews.forEach { $0.removeFromSuperview() }
        let table = coordinator.parent.table
        let scale = coordinator.zoomScale
        let visibleRows = coordinator.parent.visibleRowIndices
        let maxCol = min(colRange.upperBound, tableView.numberOfColumns)
        let maxRow = min(rowRange.upperBound, visibleRows.count)

        for dRow in rowRange.lowerBound..<maxRow {
            let dataRow = visibleRows[dRow]
            for tvCol in colRange.lowerBound..<maxCol {
                var cellRect = tableView.frameOfCell(atColumn: tvCol, row: dRow)
                cellRect.origin.y -= yOffset
                if tvCol == 0 {
                    let rowNum = SpreadsheetRowNumberCellView(identifier: NSUserInterfaceItemIdentifier("__frozen_rn__"))
                    rowNum.frame = cellRect
                    rowNum.configure(rowNumber: dataRow + 1, isSelected: false, zoomScale: scale)
                    rowNum.layer?.borderColor = SpreadsheetPaperTheme.gridlineColor.cgColor
                    rowNum.layer?.borderWidth = 0.5
                    addSubview(rowNum)
                } else {
                    let dataCol = tvCol - 1
                    let coord = SpreadsheetCellCoord(row: dataRow, col: dataCol)
                    let text = coordinator.parent.showFormulas
                        ? (table.formulas[coord] ?? table.value(at: dataRow, col: dataCol))
                        : table.value(at: dataRow, col: dataCol)
                    let cell = SpreadsheetDataCellView(identifier: NSUserInterfaceItemIdentifier("__frozen_cell__"))
                    cell.frame = cellRect
                    cell.configure(
                        text: text,
                        style: table.styles[coord],
                        defaultFontFamily: coordinator.parent.fontFamily,
                        defaultFontFamilyName: coordinator.parent.fontFamilyName,
                        defaultFontSize: coordinator.parent.fontSize,
                        zoomScale: scale,
                        wrapText: coordinator.parent.wrapText,
                        isPrimary: false,
                        isSelected: false,
                        isZebra: coordinator.parent.showZebraStriping && (dRow % 2 == 1),
                        showPrimaryOutline: false,
                        conditionalOverlay: coordinator.parent.conditionalOverlays[coord],
                        hyperlink: table.hyperlinks[coord],
                        noteText: table.notes[coord]
                    )
                    if coordinator.parent.showGridlines && table.styles[coord]?.borders == nil {
                        cell.layer?.borderColor = SpreadsheetPaperTheme.gridlineColor.cgColor
                        cell.layer?.borderWidth = 0.5
                    }
                    addSubview(cell)
                }
            }
        }
    }
}
