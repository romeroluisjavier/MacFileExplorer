import Foundation

// MARK: - Utilidad Compartida para Archivos OOXML (.xlsx / .pptx)

public enum OOXMLArchiveUtility {
    public static func unzip(archiveURL: URL, to destinationDir: URL) throws {
        try FileManager.default.createDirectory(at: destinationDir, withIntermediateDirectories: true)
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/usr/bin/unzip")
        proc.arguments = ["-qq", "-o", archiveURL.path(percentEncoded: false), "-d", destinationDir.path(percentEncoded: false)]
        let errPipe = Pipe()
        proc.standardError = errPipe
        try proc.run()
        proc.waitUntilExit()
        if proc.terminationStatus != 0 && proc.terminationStatus != 1 {
            let errText = String(data: errPipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
            let isES = LocalizationManager.currentLanguageIsSpanish()
            throw NSError(
                domain: "MacFileExplorer.OOXML",
                code: Int(proc.terminationStatus),
                userInfo: [
                    NSLocalizedDescriptionKey: isES
                        ? "No se pudo descomprimir el archivo OOXML: \(errText)"
                        : "Failed to unpack OOXML archive: \(errText)"
                ]
            )
        }
    }

    public static func zip(directory: URL, to destinationArchiveURL: URL) throws {
        let tempZipURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("mfe_ooxml_\(UUID().uuidString).zip")
        defer { try? FileManager.default.removeItem(at: tempZipURL) }

        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/usr/bin/zip")
        proc.currentDirectoryURL = directory
        proc.arguments = ["-qq", "-r", tempZipURL.path(percentEncoded: false), "."]
        let errPipe = Pipe()
        proc.standardError = errPipe
        try proc.run()
        proc.waitUntilExit()
        guard proc.terminationStatus == 0 else {
            let errText = String(data: errPipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
            let isES = LocalizationManager.currentLanguageIsSpanish()
            throw NSError(
                domain: "MacFileExplorer.OOXML",
                code: Int(proc.terminationStatus),
                userInfo: [
                    NSLocalizedDescriptionKey: isES
                        ? "No se pudo volver a empaquetar el archivo OOXML: \(errText)"
                        : "Failed to repack OOXML archive: \(errText)"
                ]
            )
        }

        let fm = FileManager.default
        if fm.fileExists(atPath: destinationArchiveURL.path(percentEncoded: false)) {
            _ = try fm.replaceItemAt(destinationArchiveURL, withItemAt: tempZipURL)
        } else {
            try fm.copyItem(at: tempZipURL, to: destinationArchiveURL)
        }
    }

    /// Helpers de navegación XML tolerantes a prefijos de namespaces.
    public static func childElements(of element: XMLElement, localName: String) -> [XMLElement] {
        (element.children ?? []).compactMap { node in
            guard let el = node as? XMLElement else { return nil }
            let name = el.localName ?? el.name ?? ""
            return name == localName ? el : nil
        }
    }

    public static func firstChild(of element: XMLElement, localName: String) -> XMLElement? {
        childElements(of: element, localName: localName).first
    }

    public static func attributeValue(of element: XMLElement, localName: String) -> String? {
        for attr in element.attributes ?? [] {
            if attr.name == localName {
                return attr.stringValue
            }
        }
        for attr in element.attributes ?? [] {
            let name = attr.localName ?? attr.name ?? ""
            if name == localName {
                return attr.stringValue
            }
        }
        return nil
    }

    public static func relationshipID(of element: XMLElement) -> String? {
        for attr in element.attributes ?? [] {
            if attr.name == "r:id" || (attr.name?.hasSuffix(":id") == true) {
                return attr.stringValue
            }
        }
        return nil
    }

    public static func xmlEscape(_ text: String) -> String {
        text
            .replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
            .replacingOccurrences(of: "\"", with: "&quot;")
            .replacingOccurrences(of: "'", with: "&apos;")
    }
}

// MARK: - Modelo de Libro Excel (.xlsx)

public struct XLSXSheetModel: Identifiable, Sendable, Equatable {
    public let id: String
    public var name: String
    /// Ruta relativa dentro del ZIP (ej. `"xl/worksheets/sheet1.xml"`).
    public var archivePath: String
    public var table: SpreadsheetTableData
    public var isModified: Bool
    /// Indica si la hoja está marcada como oculta (`state="hidden"` o `state="veryHidden"`) en `xl/workbook.xml`.
    public var isHidden: Bool

    public init(
        id: String = UUID().uuidString,
        name: String,
        archivePath: String,
        table: SpreadsheetTableData,
        isModified: Bool = false,
        isHidden: Bool = false
    ) {
        self.id = id
        self.name = name
        self.archivePath = archivePath
        self.table = table
        self.isModified = isModified
        self.isHidden = isHidden
    }
}

public struct XLSXWorkbookModel: Sendable, Equatable {
    public var sourceURL: URL
    public var sheets: [XLSXSheetModel]
    /// Marca cambios estructurales en pestañas (agregar, renombrar, duplicar, reordenar o eliminar hojas).
    public var hasStructuralSheetChanges: Bool

    public init(
        sourceURL: URL,
        sheets: [XLSXSheetModel],
        hasStructuralSheetChanges: Bool = false
    ) {
        self.sourceURL = sourceURL
        self.sheets = sheets
        self.hasStructuralSheetChanges = hasStructuralSheetChanges
    }
}

// MARK: - Motor OOXML Nativo para Microsoft Excel (.xlsx)

public enum XLSXDocumentEngine {

    /// Carga todas las hojas, fórmulas, valores, colores de tema, anchos/alturas y estilos de un libro `.xlsx`.
    public static func load(from url: URL) throws -> XLSXWorkbookModel {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("mfe_xlsx_read_\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        try OOXMLArchiveUtility.unzip(archiveURL: url, to: tempDir)

        let use1904DateSystem = parseWorkbookDateSystem(in: tempDir)
        let themeColors = parseThemeColors(in: tempDir)
        let sharedStrings = parseSharedStrings(in: tempDir)
        let cellStyleMap = parseCellStyles(in: tempDir, themeColors: themeColors)
        let sheetSpecs = parseSheetDirectory(in: tempDir)

        var sheets: [XLSXSheetModel] = []
        for spec in sheetSpecs {
            let sheetURL = tempDir.appendingPathComponent(spec.archivePath)
            guard FileManager.default.fileExists(atPath: sheetURL.path(percentEncoded: false)) else { continue }
            let table = parseWorksheet(
                at: sheetURL,
                archivePath: spec.archivePath,
                rootDir: tempDir,
                sheetName: spec.name,
                sharedStrings: sharedStrings,
                cellStyleMap: cellStyleMap,
                themeColors: themeColors,
                use1904DateSystem: use1904DateSystem
            )
            sheets.append(XLSXSheetModel(
                id: spec.archivePath,
                name: spec.name,
                archivePath: spec.archivePath,
                table: table,
                isModified: false,
                isHidden: spec.isHidden
            ))
        }

        if sheets.isEmpty {
            sheets.append(XLSXSheetModel(
                name: "Sheet1",
                archivePath: "xl/worksheets/sheet1.xml",
                table: SpreadsheetTableData(sheetName: "Sheet1", rows: [[""]])
            ))
        }

        return XLSXWorkbookModel(sourceURL: url, sheets: sheets)
    }

    /// Guarda los cambios de las hojas editadas dentro del paquete `.xlsx` preservando el resto del libro
    /// y anexando únicamente estilos modificados/nuevos en `xl/styles.xml` sin sobrescribir los originales.
    public static func save(workbook: XLSXWorkbookModel, to destinationURL: URL) throws {
        let fm = FileManager.default
        let tempDir = fm.temporaryDirectory
            .appendingPathComponent("mfe_xlsx_write_\(UUID().uuidString)", isDirectory: true)
        defer { try? fm.removeItem(at: tempDir) }

        try OOXMLArchiveUtility.unzip(archiveURL: workbook.sourceURL, to: tempDir)

        let styleRegistry = XLSXStyleRegistry.load(from: tempDir)

        // Resolver rutas definitivas para hojas nuevas/duplicadas que aún no existen en el archivo
        var resolvedSheets = workbook.sheets
        var existingPaths = Set<String>()
        if let wsDir = try? fm.contentsOfDirectory(atPath: tempDir.appendingPathComponent("xl/worksheets").path(percentEncoded: false)) {
            for file in wsDir where file.hasSuffix(".xml") {
                existingPaths.insert("xl/worksheets/\(file)")
            }
        }
        var needsStructuralUpdate = workbook.hasStructuralSheetChanges
        var nextSheetNum = 1
        func allocateNewArchivePath() -> String {
            while existingPaths.contains("xl/worksheets/sheet\(nextSheetNum).xml") {
                nextSheetNum += 1
            }
            let path = "xl/worksheets/sheet\(nextSheetNum).xml"
            existingPaths.insert(path)
            nextSheetNum += 1
            return path
        }

        var usedPathsInWorkbook = Set<String>()
        for idx in resolvedSheets.indices {
            var path = resolvedSheets[idx].archivePath
            let sheetURL = tempDir.appendingPathComponent(path)
            let existsOnDisk = fm.fileExists(atPath: sheetURL.path(percentEncoded: false))
            if path.isEmpty || !existsOnDisk || usedPathsInWorkbook.contains(path) {
                path = allocateNewArchivePath()
                resolvedSheets[idx].archivePath = path
                resolvedSheets[idx].isModified = true
                needsStructuralUpdate = true
            }
            usedPathsInWorkbook.insert(path)
        }

        for sheet in resolvedSheets {
            let sheetURL = tempDir.appendingPathComponent(sheet.archivePath)
            let existsOnDisk = fm.fileExists(atPath: sheetURL.path(percentEncoded: false))
            if existsOnDisk {
                if sheet.isModified {
                    let trimmedTable = sheet.table.trimmedForExport()
                    try rewriteWorksheetXML(
                        at: sheetURL,
                        archivePath: sheet.archivePath,
                        rootDir: tempDir,
                        with: trimmedTable,
                        styleRegistry: styleRegistry
                    )
                }
            } else {
                let trimmedTable = sheet.table.trimmedForExport()
                let xml = buildFreshWorksheetXML(
                    with: trimmedTable,
                    archivePath: sheet.archivePath,
                    rootDir: tempDir,
                    styleRegistry: styleRegistry
                )
                try fm.createDirectory(at: sheetURL.deletingLastPathComponent(), withIntermediateDirectories: true)
                try Data(xml.utf8).write(to: sheetURL, options: .atomic)
            }
        }

        if needsStructuralUpdate {
            try updateWorkbookStructureXML(sheets: resolvedSheets, in: tempDir)
        }

        try styleRegistry.writeIfNeeded(to: tempDir)

        try OOXMLArchiveUtility.zip(directory: tempDir, to: destinationURL)
    }

    /// Actualiza `xl/workbook.xml`, `xl/_rels/workbook.xml.rels` y `[Content_Types].xml` cuando se agregan, duplican,
    /// renombran, reordenan o eliminan pestañas de hojas, preservando el resto de relaciones del libro (`styles`, `theme`, `sharedStrings`, etc.).
    private static func updateWorkbookStructureXML(sheets: [XLSXSheetModel], in rootDir: URL) throws {
        let workbookURL = rootDir.appendingPathComponent("xl/workbook.xml")
        let relsURL = rootDir.appendingPathComponent("xl/_rels/workbook.xml.rels")
        let contentTypesURL = rootDir.appendingPathComponent("[Content_Types].xml")

        // 1. Actualizar xl/_rels/workbook.xml.rels preservando relaciones no-worksheet
        var nonWorksheetRels: [XMLElement] = []
        var usedRelIDs = Set<String>()
        if let relsDoc = try? XMLDocument(contentsOf: relsURL, options: [.nodePreserveAll]),
           let relsRoot = relsDoc.rootElement() {
            for rel in OOXMLArchiveUtility.childElements(of: relsRoot, localName: "Relationship") {
                let typeAttr = OOXMLArchiveUtility.attributeValue(of: rel, localName: "Type") ?? ""
                if !typeAttr.hasSuffix("/worksheet") {
                    if let copy = rel.copy() as? XMLElement {
                        nonWorksheetRels.append(copy)
                        if let rid = OOXMLArchiveUtility.attributeValue(of: copy, localName: "Id") {
                            usedRelIDs.insert(rid)
                        }
                    }
                }
            }
        }

        var nextRelCounter = 1
        func allocateRelID() -> String {
            while usedRelIDs.contains("rId\(nextRelCounter)") {
                nextRelCounter += 1
            }
            let rid = "rId\(nextRelCounter)"
            usedRelIDs.insert(rid)
            nextRelCounter += 1
            return rid
        }

        var sheetRelMappings: [(sheet: XLSXSheetModel, rId: String, target: String)] = []
        for sheet in sheets {
            let rid = allocateRelID()
            let target = sheet.archivePath.hasPrefix("xl/")
                ? String(sheet.archivePath.dropFirst(3))
                : sheet.archivePath
            sheetRelMappings.append((sheet, rid, target))
        }

        var relsXML = """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
        """
        for item in sheetRelMappings {
            relsXML += "\n  <Relationship Id=\"\(item.rId)\" Type=\"http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet\" Target=\"\(OOXMLArchiveUtility.xmlEscape(item.target))\"/>"
        }
        for existing in nonWorksheetRels {
            relsXML += "\n  \(existing.xmlString)"
        }
        relsXML += "\n</Relationships>\n"
        try FileManager.default.createDirectory(at: relsURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(relsXML.utf8).write(to: relsURL, options: .atomic)

        // 2. Actualizar `<sheets>` en xl/workbook.xml preservando atributos y otros nodos (ej. workbookPr, definedNames)
        let invalidChars = CharacterSet(charactersIn: ":\\/?*[]")
        var newSheetsInner = "<sheets>"
        for (idx, item) in sheetRelMappings.enumerated() {
            let cleaned = item.sheet.name
                .components(separatedBy: invalidChars)
                .joined(separator: " ")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            let safeName = OOXMLArchiveUtility.xmlEscape(String((cleaned.isEmpty ? "Sheet\(idx + 1)" : cleaned).prefix(31)))
            newSheetsInner += "<sheet name=\"\(safeName)\" sheetId=\"\(idx + 1)\" r:id=\"\(item.rId)\"/>"
        }
        newSheetsInner += "</sheets>"

        if let wbDoc = try? XMLDocument(contentsOf: workbookURL, options: [.nodePreserveAll]),
           let wbRoot = wbDoc.rootElement(),
           let parsedSheets = try? XMLDocument(
            xmlString: "<workbook xmlns=\"http://schemas.openxmlformats.org/spreadsheetml/2006/main\" xmlns:r=\"http://schemas.openxmlformats.org/officeDocument/2006/relationships\">\(newSheetsInner)</workbook>",
            options: []
           ),
           let newSheetsEl = parsedSheets.rootElement().flatMap({ OOXMLArchiveUtility.firstChild(of: $0, localName: "sheets") })?.copy() as? XMLElement {
            if let oldSheetsEl = OOXMLArchiveUtility.firstChild(of: wbRoot, localName: "sheets"),
               let oldIdx = wbRoot.children?.firstIndex(of: oldSheetsEl) {
                wbRoot.replaceChild(at: oldIdx, with: newSheetsEl)
            } else {
                wbRoot.addChild(newSheetsEl)
            }
            try wbDoc.xmlData(options: [.nodePreserveAll]).write(to: workbookURL, options: .atomic)
        }

        // 3. Asegurar `<Override>` para cada hoja en [Content_Types].xml
        if let ctDoc = try? XMLDocument(contentsOf: contentTypesURL, options: [.nodePreserveAll]),
           let ctRoot = ctDoc.rootElement() {
            let existingOverrides = Set(
                OOXMLArchiveUtility.childElements(of: ctRoot, localName: "Override")
                    .compactMap { OOXMLArchiveUtility.attributeValue(of: $0, localName: "PartName") }
            )
            var changedCT = false
            for sheet in sheets {
                let partName = sheet.archivePath.hasPrefix("/") ? sheet.archivePath : "/\(sheet.archivePath)"
                if !existingOverrides.contains(partName),
                   let parsed = try? XMLDocument(
                    xmlString: "<Override PartName=\"\(OOXMLArchiveUtility.xmlEscape(partName))\" ContentType=\"application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml\"/>",
                    options: []
                   ),
                   let el = parsed.rootElement()?.copy() as? XMLElement {
                    ctRoot.addChild(el)
                    changedCT = true
                }
            }
            if changedCT {
                try ctDoc.xmlData(options: [.nodePreserveAll]).write(to: contentTypesURL, options: .atomic)
            }
        }
    }

    /// Genera desde cero un libro `.xlsx` OOXML completo con `xl/styles.xml` (útil para exportar/convertir libros `.xls` a `.xlsx`).
    public static func createNew(workbook: XLSXWorkbookModel, to destinationURL: URL) throws {
        let fm = FileManager.default
        let tempDir = fm.temporaryDirectory
            .appendingPathComponent("mfe_xlsx_new_\(UUID().uuidString)", isDirectory: true)
        defer { try? fm.removeItem(at: tempDir) }

        let sheets = workbook.sheets.isEmpty
            ? [XLSXSheetModel(name: "Sheet1", archivePath: "xl/worksheets/sheet1.xml", table: SpreadsheetTableData(rows: [[""]]))]
            : workbook.sheets

        func writeXML(_ xml: String, relativePath: String) throws {
            let fileURL = tempDir.appendingPathComponent(relativePath)
            try fm.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data(xml.utf8).write(to: fileURL, options: .atomic)
        }

        let styleRegistry = XLSXStyleRegistry.createEmpty()

        // [Content_Types].xml
        var sheetOverrides = ""
        for idx in sheets.indices {
            sheetOverrides += "  <Override PartName=\"/xl/worksheets/sheet\(idx + 1).xml\" ContentType=\"application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml\"/>\n"
        }
        try writeXML("""
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">
          <Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>
          <Default Extension="xml" ContentType="application/xml"/>
          <Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/>
          <Override PartName="/xl/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.styles+xml"/>
        \(sheetOverrides)</Types>
        """, relativePath: "[Content_Types].xml")

        // _rels/.rels
        try writeXML("""
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
          <Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="xl/workbook.xml"/>
        </Relationships>
        """, relativePath: "_rels/.rels")

        // xl/workbook.xml & xl/_rels/workbook.xml.rels
        var workbookSheetsXML = ""
        var workbookRelsXML = ""
        let invalidChars = CharacterSet(charactersIn: ":\\/?*[]")
        for (idx, sheet) in sheets.enumerated() {
            let cleaned = sheet.name
                .components(separatedBy: invalidChars)
                .joined(separator: " ")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            let safeName = OOXMLArchiveUtility.xmlEscape(String((cleaned.isEmpty ? "Sheet\(idx + 1)" : cleaned).prefix(31)))
            let n = idx + 1
            workbookSheetsXML += "    <sheet name=\"\(safeName)\" sheetId=\"\(n)\" r:id=\"rId\(n)\"/>\n"
            workbookRelsXML += "  <Relationship Id=\"rId\(n)\" Type=\"http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet\" Target=\"worksheets/sheet\(n).xml\"/>\n"
        }
        workbookRelsXML += "  <Relationship Id=\"rId\(sheets.count + 1)\" Type=\"http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles\" Target=\"styles.xml\"/>\n"

        try writeXML("""
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">
          <sheets>
        \(workbookSheetsXML)  </sheets>
        </workbook>
        """, relativePath: "xl/workbook.xml")

        try writeXML("""
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
        \(workbookRelsXML)</Relationships>
        """, relativePath: "xl/_rels/workbook.xml.rels")

        // xl/worksheets/sheetN.xml
        for (idx, sheet) in sheets.enumerated() {
            let relPath = "xl/worksheets/sheet\(idx + 1).xml"
            let table = sheet.table.trimmedForExport()
            let sheetXML = buildFreshWorksheetXML(
                with: table,
                archivePath: relPath,
                rootDir: tempDir,
                styleRegistry: styleRegistry
            )
            try writeXML(sheetXML, relativePath: relPath)
        }

        // xl/styles.xml (persistiendo todos los estilos registrados)
        try styleRegistry.write(to: tempDir)

        try OOXMLArchiveUtility.zip(directory: tempDir, to: destinationURL)
    }

    private static func buildFreshWorksheetXML(
        with table: SpreadsheetTableData,
        archivePath: String,
        rootDir: URL,
        styleRegistry: XLSXStyleRegistry
    ) -> String {
        let lastCol = SpreadsheetTableData.excelColumnName(for: max(0, table.columnCount - 1))
        let lastRow = max(1, table.rows.count)

        var sheetPrXML = ""
        if let tabHex = normalizeHexRGB(table.tabColorHex) {
            sheetPrXML = "  <sheetPr><tabColor rgb=\"FF\(tabHex)\"/></sheetPr>\n"
        }

        var sheetViewsXML = ""
        if table.frozenRows > 0 || table.frozenColumns > 0 {
            let xAttr = table.frozenColumns > 0 ? " xSplit=\"\(table.frozenColumns)\"" : ""
            let yAttr = table.frozenRows > 0 ? " ySplit=\"\(table.frozenRows)\"" : ""
            let topLeft = "\(SpreadsheetTableData.excelColumnName(for: table.frozenColumns))\(table.frozenRows + 1)"
            let activePane: String
            if table.frozenRows > 0 && table.frozenColumns > 0 {
                activePane = "bottomRight"
            } else if table.frozenRows > 0 {
                activePane = "bottomLeft"
            } else {
                activePane = "topRight"
            }
            sheetViewsXML = """
              <sheetViews>
                <sheetView workbookViewId="0">
                  <pane\(xAttr)\(yAttr) topLeftCell="\(topLeft)" activePane="\(activePane)" state="frozen"/>
                </sheetView>
              </sheetViews>\n
            """
        }

        var sheetDataXML = ""
        for (rIdx, row) in table.rows.enumerated() {
            let excelRow = rIdx + 1
            var cellsXML = ""
            for (cIdx, val) in row.enumerated() {
                let coord = SpreadsheetCellCoord(row: rIdx, col: cIdx)
                let formula = table.formulas[coord]
                let cellStyle = table.styles[coord]
                let styleIdx = cellStyle.flatMap { styleRegistry.styleIndex(for: $0, existingIndex: nil) }
                if val.isEmpty && formula == nil && styleIdx == nil { continue }
                let ref = "\(SpreadsheetTableData.excelColumnName(for: cIdx))\(excelRow)"
                let styleFragment = styleIdx.map { " s=\"\($0)\"" } ?? ""
                cellsXML += serializeCellXML(
                    ref: ref,
                    value: val,
                    formula: formula,
                    style: cellStyle,
                    styleFragment: styleFragment,
                    originalRawValue: table.originalRawValues[coord],
                    use1904DateSystem: table.use1904DateSystem
                )
            }
            if !cellsXML.isEmpty {
                sheetDataXML += "    <row r=\"\(excelRow)\">\(cellsXML)</row>\n"
            }
        }

        let protectionXML = table.isProtected
            ? "  <sheetProtection sheet=\"1\" objects=\"1\" scenarios=\"1\"/>\n"
            : ""

        var mergeXML = ""
        if !table.mergedRanges.isEmpty {
            let items = table.mergedRanges.map { "    <mergeCell ref=\"\($0.excelRef)\"/>" }.joined(separator: "\n")
            mergeXML = "  <mergeCells count=\"\(table.mergedRanges.count)\">\n\(items)\n  </mergeCells>\n"
        }

        var hyperlinksXML = ""
        let relLinks = writeWorksheetHyperlinkRels(
            hyperlinks: table.hyperlinks,
            archivePath: archivePath,
            rootDir: rootDir
        )
        if !relLinks.isEmpty {
            let items = relLinks.map { "    <hyperlink ref=\"\($0.ref)\" r:id=\"\($0.rId)\"/>" }.joined(separator: "\n")
            hyperlinksXML = "  <hyperlinks>\n\(items)\n  </hyperlinks>\n"
        }

        writeWorksheetComments(
            notes: table.notes,
            archivePath: archivePath,
            rootDir: rootDir
        )

        return """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">
        \(sheetPrXML)  <dimension ref="A1:\(lastCol)\(lastRow)"/>
        \(sheetViewsXML)  <sheetData>
        \(sheetDataXML)  </sheetData>
        \(protectionXML)\(mergeXML)\(hyperlinksXML)</worksheet>
        """
    }

    // MARK: - Parseo de Relaciones, Cadenas Compartidas y Estilos

    private struct SheetSpec {
        let name: String
        let archivePath: String
        let isHidden: Bool
    }

    private static func parseSheetDirectory(in rootDir: URL) -> [SheetSpec] {
        let workbookURL = rootDir.appendingPathComponent("xl/workbook.xml")
        let relsURL = rootDir.appendingPathComponent("xl/_rels/workbook.xml.rels")

        var targetByRelID: [String: String] = [:]
        if let relsDoc = try? XMLDocument(contentsOf: relsURL, options: []),
           let root = relsDoc.rootElement() {
            for rel in OOXMLArchiveUtility.childElements(of: root, localName: "Relationship") {
                if let id = OOXMLArchiveUtility.attributeValue(of: rel, localName: "Id"),
                   let target = OOXMLArchiveUtility.attributeValue(of: rel, localName: "Target") {
                    let cleanTarget = target.hasPrefix("/")
                        ? String(target.dropFirst())
                        : (target.hasPrefix("xl/") ? target : "xl/\(target)")
                    targetByRelID[id] = cleanTarget
                }
            }
        }

        var specs: [SheetSpec] = []
        if let wbDoc = try? XMLDocument(contentsOf: workbookURL, options: []),
           let root = wbDoc.rootElement(),
           let sheetsNode = OOXMLArchiveUtility.firstChild(of: root, localName: "sheets") {
            let sheetEls = OOXMLArchiveUtility.childElements(of: sheetsNode, localName: "sheet")
            for (idx, el) in sheetEls.enumerated() {
                let name = OOXMLArchiveUtility.attributeValue(of: el, localName: "name") ?? "Sheet\(idx + 1)"
                let relID = OOXMLArchiveUtility.relationshipID(of: el)
                let path = relID.flatMap { targetByRelID[$0] } ?? "xl/worksheets/sheet\(idx + 1).xml"
                let state = (OOXMLArchiveUtility.attributeValue(of: el, localName: "state") ?? "").lowercased()
                let isHidden = (state == "hidden" || state == "veryhidden")
                specs.append(SheetSpec(name: name, archivePath: path, isHidden: isHidden))
            }
        }

        return specs
    }

    private static func parseSharedStrings(in rootDir: URL) -> [String] {
        let sstURL = rootDir.appendingPathComponent("xl/sharedStrings.xml")
        guard let doc = try? XMLDocument(contentsOf: sstURL, options: []),
              let root = doc.rootElement() else {
            return []
        }

        var result: [String] = []
        let items = OOXMLArchiveUtility.childElements(of: root, localName: "si")
        result.reserveCapacity(items.count)

        for si in items {
            if let t = OOXMLArchiveUtility.firstChild(of: si, localName: "t") {
                result.append(t.stringValue ?? "")
            } else {
                // Rich text runs (<r><t>...</t></r>)
                let runs = OOXMLArchiveUtility.childElements(of: si, localName: "r")
                let joined = runs.compactMap { OOXMLArchiveUtility.firstChild(of: $0, localName: "t")?.stringValue }.joined()
                result.append(joined)
            }
        }
        return result
    }

    private struct FontStyleInfo {
        var isBold = false
        var isItalic = false
        var isUnderline = false
        var isStrikethrough = false
        var colorHex: String? = nil
        var fontFamily: String? = nil
        var fontSize: Double? = nil
    }

    private struct OriginalXFMetadata {
        let numFmtId: Int
        let borderId: Int
        let fontId: Int
        let fillId: Int
        let wrapText: Bool
    }

    /// Paleta estándar de 12 colores de tema OOXML Office 2013+ (en el orden de índices `theme="0..11"` de Excel).
    private static let defaultOfficeThemeColors: [String] = [
        "FFFFFF", // 0: lt1
        "000000", // 1: dk1
        "E7E6E6", // 2: lt2
        "44546A", // 3: dk2
        "4472C4", // 4: accent1
        "ED7D31", // 5: accent2
        "A5A5A5", // 6: accent3
        "FFC000", // 7: accent4
        "5B9BD5", // 8: accent5
        "70AD47", // 9: accent6
        "0563C1", // 10: hlink
        "954F72"  // 11: folHlink
    ]

    /// Tabla estándar OOXML de 64 colores indexados (`indexed="0..63"`).
    private static let standardIndexedColors: [String] = [
        "000000", "FFFFFF", "FF0000", "00FF00", "0000FF", "FFFF00", "FF00FF", "00FFFF",
        "000000", "FFFFFF", "FF0000", "00FF00", "0000FF", "FFFF00", "FF00FF", "00FFFF",
        "800000", "008000", "000080", "808000", "800080", "008080", "C0C0C0", "808080",
        "9999FF", "993366", "FFFFCC", "CCFFFF", "660066", "FF8080", "0066CC", "CCCCFF",
        "000080", "FF00FF", "FFFF00", "00FFFF", "800080", "800000", "008080", "0000FF",
        "00CCFF", "CCFFFF", "CCFFCC", "FFFF99", "99CCFF", "FF99CC", "CC99FF", "FFCC99",
        "3366FF", "33CCCC", "99CC00", "FFCC00", "FF9900", "FF6600", "666699", "969696",
        "003366", "339966", "003300", "333300", "993300", "993366", "333399", "333333"
    ]

    private static func parseWorkbookDateSystem(in rootDir: URL) -> Bool {
        let workbookURL = rootDir.appendingPathComponent("xl/workbook.xml")
        guard let doc = try? XMLDocument(contentsOf: workbookURL, options: []),
              let root = doc.rootElement(),
              let wbPr = OOXMLArchiveUtility.firstChild(of: root, localName: "workbookPr"),
              let val = OOXMLArchiveUtility.attributeValue(of: wbPr, localName: "date1904")?.lowercased() else {
            return false
        }
        return val == "1" || val == "true"
    }

    private static func parseThemeColors(in rootDir: URL) -> [String] {
        var palette = defaultOfficeThemeColors
        let themeURL = rootDir.appendingPathComponent("xl/theme/theme1.xml")
        guard let doc = try? XMLDocument(contentsOf: themeURL, options: []),
              let root = doc.rootElement(),
              let themeElements = OOXMLArchiveUtility.firstChild(of: root, localName: "themeElements"),
              let clrScheme = OOXMLArchiveUtility.firstChild(of: themeElements, localName: "clrScheme") else {
            return palette
        }

        // Orden exacto de índices `theme="0..11"` en Excel OOXML (lt1/dk1 y lt2/dk2 invertidos respecto a DrawingML)
        let slotNames = [
            "lt1", "dk1", "lt2", "dk2",
            "accent1", "accent2", "accent3", "accent4", "accent5", "accent6",
            "hlink", "folHlink"
        ]
        for (idx, name) in slotNames.enumerated() {
            guard let slotEl = OOXMLArchiveUtility.firstChild(of: clrScheme, localName: name) else { continue }
            if let srgb = OOXMLArchiveUtility.firstChild(of: slotEl, localName: "srgbClr"),
               let val = OOXMLArchiveUtility.attributeValue(of: srgb, localName: "val"),
               let hex = normalizeHexRGB(val) {
                palette[idx] = hex
            } else if let sysClr = OOXMLArchiveUtility.firstChild(of: slotEl, localName: "sysClr"),
                      let lastClr = OOXMLArchiveUtility.attributeValue(of: sysClr, localName: "lastClr"),
                      let hex = normalizeHexRGB(lastClr) {
                palette[idx] = hex
            }
        }
        return palette
    }

    /// Aplica matemática oficial de tinte HSL OOXML (`tint` en `-1.0...1.0`) a un color hexadecimal RGB de 6 dígitos.
    private static func applyOOXMLTint(hex: String, tint: Double) -> String {
        guard abs(tint) > 0.0001, hex.count == 6, let val = UInt32(hex, radix: 16) else { return hex }
        let r = Double((val >> 16) & 0xFF) / 255.0
        let g = Double((val >> 8) & 0xFF) / 255.0
        let b = Double(val & 0xFF) / 255.0

        let maxC = max(r, g, b)
        let minC = min(r, g, b)
        let delta = maxC - minC
        var l = (maxC + minC) / 2.0
        var h = 0.0
        var s = 0.0

        if delta > 0.00001 {
            s = l < 0.5 ? delta / (maxC + minC) : delta / (2.0 - maxC - minC)
            if maxC == r {
                h = ((g - b) / delta) + (g < b ? 6.0 : 0.0)
            } else if maxC == g {
                h = ((b - r) / delta) + 2.0
            } else {
                h = ((r - g) / delta) + 4.0
            }
            h /= 6.0
        }

        if tint < 0 {
            l = l * (1.0 + tint)
        } else {
            l = l * (1.0 - tint) + tint
        }
        l = max(0.0, min(1.0, l))

        func hueToRGB(_ p: Double, _ q: Double, _ tRaw: Double) -> Double {
            var t = tRaw
            if t < 0 { t += 1 }
            if t > 1 { t -= 1 }
            if t < 1.0 / 6.0 { return p + (q - p) * 6.0 * t }
            if t < 0.5 { return q }
            if t < 2.0 / 3.0 { return p + (q - p) * (2.0 / 3.0 - t) * 6.0 }
            return p
        }

        let nr: Double
        let ng: Double
        let nb: Double
        if s < 0.00001 {
            nr = l; ng = l; nb = l
        } else {
            let q = l < 0.5 ? l * (1.0 + s) : l + s - l * s
            let p = 2.0 * l - q
            nr = hueToRGB(p, q, h + 1.0 / 3.0)
            ng = hueToRGB(p, q, h)
            nb = hueToRGB(p, q, h - 1.0 / 3.0)
        }

        let ri = max(0, min(255, Int((nr * 255.0).rounded())))
        let gi = max(0, min(255, Int((ng * 255.0).rounded())))
        let bi = max(0, min(255, Int((nb * 255.0).rounded())))
        return String(format: "%02X%02X%02X", ri, gi, bi)
    }

    private static func resolveOOXMLColor(
        _ colorEl: XMLElement?,
        themeColors: [String],
        indexedColors: [String]
    ) -> String? {
        guard let colorEl else { return nil }
        if OOXMLArchiveUtility.attributeValue(of: colorEl, localName: "auto") == "1" {
            return nil
        }

        var baseHex: String? = nil
        if let rgb = OOXMLArchiveUtility.attributeValue(of: colorEl, localName: "rgb") {
            baseHex = normalizeHexRGB(rgb)
        } else if let themeStr = OOXMLArchiveUtility.attributeValue(of: colorEl, localName: "theme"),
                  let themeIdx = Int(themeStr),
                  themeIdx >= 0, themeIdx < themeColors.count {
            baseHex = themeColors[themeIdx]
        } else if let indexedStr = OOXMLArchiveUtility.attributeValue(of: colorEl, localName: "indexed"),
                  let idx = Int(indexedStr),
                  idx >= 0, idx < indexedColors.count {
            baseHex = indexedColors[idx]
        }

        guard let hex = baseHex else { return nil }
        if let tintStr = OOXMLArchiveUtility.attributeValue(of: colorEl, localName: "tint"),
           let tint = Double(tintStr), tint.isFinite {
            return applyOOXMLTint(hex: hex, tint: tint)
        }
        return hex
    }

    private static func normalizeHexRGB(_ raw: String?) -> String? {
        guard var hex = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !hex.isEmpty else {
            return nil
        }
        if hex.hasPrefix("#") { hex.removeFirst() }
        hex = hex.uppercased()
        if hex == "00000000" { return nil }
        if hex.count == 8 {
            hex = String(hex.suffix(6))
        }
        guard hex.count == 6, UInt32(hex, radix: 16) != nil else { return nil }
        return hex
    }

    private static func isTruthyStyleTag(_ el: XMLElement?) -> Bool {
        guard let el else { return false }
        if let val = OOXMLArchiveUtility.attributeValue(of: el, localName: "val")?.lowercased() {
            return val != "0" && val != "false" && val != "none"
        }
        return true
    }

    private static func parseCellStylesAndMetadata(
        from doc: XMLDocument,
        themeColors: [String]
    ) -> (styles: [Int: SpreadsheetCellStyle], xfMeta: [Int: OriginalXFMetadata]) {
        guard let root = doc.rootElement() else { return ([:], [:]) }

        // 1. Paleta indexada personalizada si existe en `<colors><indexedColors>`
        var indexedColors = standardIndexedColors
        if let colorsEl = OOXMLArchiveUtility.firstChild(of: root, localName: "colors"),
           let indexedEl = OOXMLArchiveUtility.firstChild(of: colorsEl, localName: "indexedColors") {
            let rgbNodes = OOXMLArchiveUtility.childElements(of: indexedEl, localName: "rgbColor")
            if !rgbNodes.isEmpty {
                var custom: [String] = []
                custom.reserveCapacity(rgbNodes.count)
                for node in rgbNodes {
                    let hex = normalizeHexRGB(OOXMLArchiveUtility.attributeValue(of: node, localName: "rgb")) ?? "000000"
                    custom.append(hex)
                }
                indexedColors = custom
            }
        }

        // 2. Formatos numéricos personalizados (`<numFmts>`)
        var customNumFmtCodes: [Int: String] = [:]
        if let numFmtsEl = OOXMLArchiveUtility.firstChild(of: root, localName: "numFmts") {
            for nf in OOXMLArchiveUtility.childElements(of: numFmtsEl, localName: "numFmt") {
                if let idStr = OOXMLArchiveUtility.attributeValue(of: nf, localName: "numFmtId"),
                   let id = Int(idStr),
                   let code = OOXMLArchiveUtility.attributeValue(of: nf, localName: "formatCode") {
                    customNumFmtCodes[id] = code
                }
            }
        }

        // 3. Fuentes (`<fonts>`) con soporte completo para `rgb`, `theme`+`tint` e `indexed`
        var fonts: [FontStyleInfo] = []
        if let fontsEl = OOXMLArchiveUtility.firstChild(of: root, localName: "fonts") {
            for f in OOXMLArchiveUtility.childElements(of: fontsEl, localName: "font") {
                var info = FontStyleInfo()
                info.isBold = isTruthyStyleTag(OOXMLArchiveUtility.firstChild(of: f, localName: "b"))
                info.isItalic = isTruthyStyleTag(OOXMLArchiveUtility.firstChild(of: f, localName: "i"))
                info.isUnderline = isTruthyStyleTag(OOXMLArchiveUtility.firstChild(of: f, localName: "u"))
                info.isStrikethrough = isTruthyStyleTag(OOXMLArchiveUtility.firstChild(of: f, localName: "strike"))
                info.colorHex = resolveOOXMLColor(
                    OOXMLArchiveUtility.firstChild(of: f, localName: "color"),
                    themeColors: themeColors,
                    indexedColors: indexedColors
                )
                if let nameEl = OOXMLArchiveUtility.firstChild(of: f, localName: "name"),
                   let nameVal = OOXMLArchiveUtility.attributeValue(of: nameEl, localName: "val"),
                   !nameVal.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    info.fontFamily = nameVal
                }
                if let szEl = OOXMLArchiveUtility.firstChild(of: f, localName: "sz"),
                   let szStr = OOXMLArchiveUtility.attributeValue(of: szEl, localName: "val"),
                   let szVal = Double(szStr), szVal > 0 {
                    info.fontSize = szVal
                }
                fonts.append(info)
            }
        }

        let defaultFont = fonts.first

        // 4. Rellenos (`<fills>`) con soporte completo para `rgb`, `theme`+`tint` e `indexed`
        var fills: [String?] = []
        if let fillsEl = OOXMLArchiveUtility.firstChild(of: root, localName: "fills") {
            for fill in OOXMLArchiveUtility.childElements(of: fillsEl, localName: "fill") {
                var hex: String? = nil
                if let pattern = OOXMLArchiveUtility.firstChild(of: fill, localName: "patternFill") {
                    let patternType = (OOXMLArchiveUtility.attributeValue(of: pattern, localName: "patternType") ?? "").lowercased()
                    if patternType == "solid" {
                        hex = resolveOOXMLColor(
                            OOXMLArchiveUtility.firstChild(of: pattern, localName: "fgColor"),
                            themeColors: themeColors,
                            indexedColors: indexedColors
                        ) ?? resolveOOXMLColor(
                            OOXMLArchiveUtility.firstChild(of: pattern, localName: "bgColor"),
                            themeColors: themeColors,
                            indexedColors: indexedColors
                        )
                    }
                }
                fills.append(hex)
            }
        }

        // 5. Bordes (`<borders>`) — parsear estilos por lado + color preservando `hasBorders`
        var parsedBorders: [SpreadsheetCellBorders?] = []
        if let bordersEl = OOXMLArchiveUtility.firstChild(of: root, localName: "borders") {
            for border in OOXMLArchiveUtility.childElements(of: bordersEl, localName: "border") {
                var spec = SpreadsheetCellBorders()
                var resolvedColor: String? = nil
                func sideStyle(_ name: String) -> SpreadsheetBorderStyle {
                    guard let sideEl = OOXMLArchiveUtility.firstChild(of: border, localName: name) else { return .none }
                    let st = SpreadsheetBorderStyle.fromOOXML(OOXMLArchiveUtility.attributeValue(of: sideEl, localName: "style"))
                    if st != .none && resolvedColor == nil {
                        resolvedColor = resolveOOXMLColor(
                            OOXMLArchiveUtility.firstChild(of: sideEl, localName: "color"),
                            themeColors: themeColors,
                            indexedColors: indexedColors
                        )
                    }
                    return st
                }
                spec.left = sideStyle("left")
                spec.right = sideStyle("right")
                spec.top = sideStyle("top")
                spec.bottom = sideStyle("bottom")
                spec.colorHex = resolvedColor
                parsedBorders.append(spec.isEmpty ? nil : spec)
            }
        }

        // 6. Cell XFs (`<cellXfs>`)
        var styleMap: [Int: SpreadsheetCellStyle] = [:]
        var xfMetaMap: [Int: OriginalXFMetadata] = [:]
        if let xfsEl = OOXMLArchiveUtility.firstChild(of: root, localName: "cellXfs") {
            let xfs = OOXMLArchiveUtility.childElements(of: xfsEl, localName: "xf")
            for (idx, xf) in xfs.enumerated() {
                var style = SpreadsheetCellStyle()
                let fontId = OOXMLArchiveUtility.attributeValue(of: xf, localName: "fontId").flatMap(Int.init) ?? 0
                let fillId = OOXMLArchiveUtility.attributeValue(of: xf, localName: "fillId").flatMap(Int.init) ?? 0
                let borderId = OOXMLArchiveUtility.attributeValue(of: xf, localName: "borderId").flatMap(Int.init) ?? 0
                let numFmtId = OOXMLArchiveUtility.attributeValue(of: xf, localName: "numFmtId").flatMap(Int.init) ?? 0

                if fontId >= 0, fontId < fonts.count {
                    let f = fonts[fontId]
                    style.isBold = f.isBold
                    style.isItalic = f.isItalic
                    style.isUnderline = f.isUnderline
                    style.isStrikethrough = f.isStrikethrough
                    // Evitar marcar negro puro de fuente por defecto como color forzado salvo si es otro color
                    if let col = f.colorHex, !(fontId == 0 && col == "000000") {
                        style.textColorHex = col
                    }
                    if fontId > 0 {
                        if let fam = f.fontFamily, fam != defaultFont?.fontFamily {
                            style.fontFamily = fam
                        }
                        if let sz = f.fontSize, sz != defaultFont?.fontSize {
                            style.fontSize = sz
                        }
                    }
                }
                if fillId >= 0, fillId < fills.count {
                    style.fillColorHex = fills[fillId]
                }
                if borderId > 0, borderId < parsedBorders.count, let b = parsedBorders[borderId] {
                    style.borders = b
                    style.hasBorders = true
                }

                var isWrapped = false
                if let alignEl = OOXMLArchiveUtility.firstChild(of: xf, localName: "alignment") {
                    if let horiz = OOXMLArchiveUtility.attributeValue(of: alignEl, localName: "horizontal") {
                        switch horiz.lowercased() {
                        case "center", "centercontinuous": style.alignment = .center
                        case "right": style.alignment = .trailing
                        default: style.alignment = .leading
                        }
                    }
                    if let vert = OOXMLArchiveUtility.attributeValue(of: alignEl, localName: "vertical") {
                        switch vert.lowercased() {
                        case "top": style.verticalAlignment = .top
                        case "bottom": style.verticalAlignment = .bottom
                        default: style.verticalAlignment = .middle
                        }
                    }
                    if let wrapAttr = OOXMLArchiveUtility.attributeValue(of: alignEl, localName: "wrapText")?.lowercased(),
                       wrapAttr == "1" || wrapAttr == "true" {
                        isWrapped = true
                        style.wrapText = true
                    }
                }

                if let mappedFmt = SpreadsheetNumberFormat.fromOOXMLNumFmtId(numFmtId) {
                    style.numberFormat = mappedFmt
                } else if let customCode = customNumFmtCodes[numFmtId],
                          let parsedFmt = SpreadsheetNumberFormat.fromOOXMLFormatCode(customCode) {
                    style.numberFormat = parsedFmt
                }

                xfMetaMap[idx] = OriginalXFMetadata(
                    numFmtId: numFmtId,
                    borderId: borderId,
                    fontId: fontId,
                    fillId: fillId,
                    wrapText: isWrapped
                )

                if !style.isDefault {
                    styleMap[idx] = style
                }
            }
        }

        return (styleMap, xfMetaMap)
    }

    private static func parseCellStyles(in rootDir: URL, themeColors: [String]) -> [Int: SpreadsheetCellStyle] {
        let stylesURL = rootDir.appendingPathComponent("xl/styles.xml")
        guard let doc = try? XMLDocument(contentsOf: stylesURL, options: []) else {
            return [:]
        }
        return parseCellStylesAndMetadata(from: doc, themeColors: themeColors).styles
    }

    private static func parseWorksheetRels(archivePath: String, in rootDir: URL) -> [String: (type: String, target: String)] {
        let sheetURL = rootDir.appendingPathComponent(archivePath)
        let relsURL = sheetURL.deletingLastPathComponent()
            .appendingPathComponent("_rels")
            .appendingPathComponent("\(sheetURL.lastPathComponent).rels")
        guard let doc = try? XMLDocument(contentsOf: relsURL, options: []),
              let root = doc.rootElement() else {
            return [:]
        }
        var map: [String: (type: String, target: String)] = [:]
        for rel in OOXMLArchiveUtility.childElements(of: root, localName: "Relationship") {
            if let id = OOXMLArchiveUtility.attributeValue(of: rel, localName: "Id"),
               let target = OOXMLArchiveUtility.attributeValue(of: rel, localName: "Target") {
                let type = OOXMLArchiveUtility.attributeValue(of: rel, localName: "Type") ?? ""
                map[id] = (type, target)
            }
        }
        return map
    }

    private static func parseWorksheetComments(
        rels: [String: (type: String, target: String)],
        archivePath: String,
        in rootDir: URL
    ) -> [SpreadsheetCellCoord: String] {
        guard let commentsEntry = rels.values.first(where: { $0.type.hasSuffix("/comments") }) else {
            return [:]
        }
        let sheetDir = rootDir.appendingPathComponent(archivePath).deletingLastPathComponent()
        let commentsURL: URL
        if commentsEntry.target.hasPrefix("/") {
            commentsURL = rootDir.appendingPathComponent(String(commentsEntry.target.dropFirst()))
        } else {
            commentsURL = sheetDir.appendingPathComponent(commentsEntry.target).standardizedFileURL
        }
        guard let doc = try? XMLDocument(contentsOf: commentsURL, options: []),
              let root = doc.rootElement(),
              let commentList = OOXMLArchiveUtility.firstChild(of: root, localName: "commentList") else {
            return [:]
        }
        var notes: [SpreadsheetCellCoord: String] = [:]
        for cEl in OOXMLArchiveUtility.childElements(of: commentList, localName: "comment") {
            guard let ref = OOXMLArchiveUtility.attributeValue(of: cEl, localName: "ref"),
                  let coord = parseCellReference(ref),
                  let textEl = OOXMLArchiveUtility.firstChild(of: cEl, localName: "text") else { continue }
            var body = ""
            if let t = OOXMLArchiveUtility.firstChild(of: textEl, localName: "t") {
                body = t.stringValue ?? ""
            } else {
                let runs = OOXMLArchiveUtility.childElements(of: textEl, localName: "r")
                body = runs.compactMap { OOXMLArchiveUtility.firstChild(of: $0, localName: "t")?.stringValue }.joined()
            }
            let trimmed = body.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty {
                notes[coord] = trimmed
            }
        }
        return notes
    }

    /// Lee imágenes embebidas de `xl/drawings/drawing*.xml` (`oneCellAnchor` y `twoCellAnchor`) enlazadas por `<drawing r:id="..."/>`.
    private static func parseWorksheetDrawings(
        sheetRoot: XMLElement,
        rels: [String: (type: String, target: String)],
        archivePath: String,
        in rootDir: URL
    ) -> [SpreadsheetEmbeddedImage] {
        var drawingTargets: [String] = []
        for drawingEl in OOXMLArchiveUtility.childElements(of: sheetRoot, localName: "drawing") {
            if let rid = OOXMLArchiveUtility.relationshipID(of: drawingEl),
               let target = rels[rid]?.target, !target.isEmpty {
                drawingTargets.append(target)
            }
        }
        if drawingTargets.isEmpty {
            for (_, rel) in rels where rel.type.hasSuffix("/drawing") {
                drawingTargets.append(rel.target)
            }
        }
        guard !drawingTargets.isEmpty else { return [] }

        let sheetDir = rootDir.appendingPathComponent(archivePath).deletingLastPathComponent()
        var results: [SpreadsheetEmbeddedImage] = []
        let emuPerPx = 9525.0 // 914400 EMU/inch ÷ 96 px/inch

        func resolveRelative(_ target: String, baseDir: URL) -> URL {
            if target.hasPrefix("/") {
                return rootDir.appendingPathComponent(String(target.dropFirst())).standardizedFileURL
            }
            return baseDir.appendingPathComponent(target).standardizedFileURL
        }

        func intChild(_ parent: XMLElement, _ name: String) -> Int? {
            guard let raw = OOXMLArchiveUtility.firstChild(of: parent, localName: name)?
                .stringValue?
                .trimmingCharacters(in: .whitespacesAndNewlines) else { return nil }
            return Int(raw)
        }

        func doubleChild(_ parent: XMLElement, _ name: String) -> Double {
            guard let raw = OOXMLArchiveUtility.firstChild(of: parent, localName: name)?
                .stringValue?
                .trimmingCharacters(in: .whitespacesAndNewlines) else { return 0.0 }
            return Double(raw) ?? 0.0
        }

        func findBlipEmbedID(in element: XMLElement) -> String? {
            if (element.localName ?? element.name ?? "") == "blip" {
                for attr in element.attributes ?? [] {
                    let attrName = attr.localName ?? attr.name ?? ""
                    if attrName == "embed" || attr.name == "r:embed" {
                        return attr.stringValue
                    }
                }
            }
            for child in element.children ?? [] {
                if let el = child as? XMLElement, let found = findBlipEmbedID(in: el) {
                    return found
                }
            }
            return nil
        }

        for target in drawingTargets {
            let drawingURL = resolveRelative(target, baseDir: sheetDir)
            guard let drawingDoc = try? XMLDocument(contentsOf: drawingURL, options: []),
                  let drawingRoot = drawingDoc.rootElement() else { continue }

            // Cargar relaciones del drawing (`xl/drawings/_rels/drawingN.xml.rels`)
            let drawingDir = drawingURL.deletingLastPathComponent()
            let drawingRelsURL = drawingDir
                .appendingPathComponent("_rels")
                .appendingPathComponent("\(drawingURL.lastPathComponent).rels")
            var mediaByRelID: [String: URL] = [:]
            if let rDoc = try? XMLDocument(contentsOf: drawingRelsURL, options: []),
               let rRoot = rDoc.rootElement() {
                for rel in OOXMLArchiveUtility.childElements(of: rRoot, localName: "Relationship") {
                    if let id = OOXMLArchiveUtility.attributeValue(of: rel, localName: "Id"),
                       let mTarget = OOXMLArchiveUtility.attributeValue(of: rel, localName: "Target") {
                        mediaByRelID[id] = resolveRelative(mTarget, baseDir: drawingDir)
                    }
                }
            }

            let anchors = OOXMLArchiveUtility.childElements(of: drawingRoot, localName: "oneCellAnchor")
                + OOXMLArchiveUtility.childElements(of: drawingRoot, localName: "twoCellAnchor")

            for (idx, anchor) in anchors.enumerated() {
                guard let fromEl = OOXMLArchiveUtility.firstChild(of: anchor, localName: "from"),
                      let fromCol = intChild(fromEl, "col"),
                      let fromRow = intChild(fromEl, "row"),
                      let embedID = findBlipEmbedID(in: anchor),
                      let mediaURL = mediaByRelID[embedID],
                      let imgData = try? Data(contentsOf: mediaURL),
                      !imgData.isEmpty else { continue }

                let fromColOffPx = doubleChild(fromEl, "colOff") / emuPerPx
                let fromRowOffPx = doubleChild(fromEl, "rowOff") / emuPerPx

                var toCol: Int? = nil
                var toRow: Int? = nil
                var toColOffPx: Double? = nil
                var toRowOffPx: Double? = nil
                var extWPx: Double? = nil
                var extHPx: Double? = nil

                if let toEl = OOXMLArchiveUtility.firstChild(of: anchor, localName: "to"),
                   let tc = intChild(toEl, "col"),
                   let tr = intChild(toEl, "row") {
                    toCol = tc
                    toRow = tr
                    toColOffPx = doubleChild(toEl, "colOff") / emuPerPx
                    toRowOffPx = doubleChild(toEl, "rowOff") / emuPerPx
                } else if let extEl = OOXMLArchiveUtility.firstChild(of: anchor, localName: "ext") {
                    if let cxStr = OOXMLArchiveUtility.attributeValue(of: extEl, localName: "cx"),
                       let cx = Double(cxStr), cx > 0 {
                        extWPx = cx / emuPerPx
                    }
                    if let cyStr = OOXMLArchiveUtility.attributeValue(of: extEl, localName: "cy"),
                       let cy = Double(cyStr), cy > 0 {
                        extHPx = cy / emuPerPx
                    }
                }

                results.append(SpreadsheetEmbeddedImage(
                    id: "\(drawingURL.lastPathComponent)_\(idx)_\(embedID)",
                    imageData: imgData,
                    fromCol: max(0, fromCol),
                    fromRow: max(0, fromRow),
                    fromColOffsetPx: max(0, fromColOffPx),
                    fromRowOffsetPx: max(0, fromRowOffPx),
                    toCol: toCol.map { max(0, $0) },
                    toRow: toRow.map { max(0, $0) },
                    toColOffsetPx: toColOffPx.map { max(0, $0) },
                    toRowOffsetPx: toRowOffPx.map { max(0, $0) },
                    extentWidthPx: extWPx,
                    extentHeightPx: extHPx
                ))
            }
        }

        return results
    }

    private static func writeWorksheetHyperlinkRels(
        hyperlinks: [SpreadsheetCellCoord: String],
        archivePath: String,
        rootDir: URL
    ) -> [(ref: String, rId: String)] {
        let sortedLinks = hyperlinks
            .filter { !$0.value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
            .sorted { a, b in
                a.key.row != b.key.row ? a.key.row < b.key.row : a.key.col < b.key.col
            }

        let sheetURL = rootDir.appendingPathComponent(archivePath)
        let relsURL = sheetURL.deletingLastPathComponent()
            .appendingPathComponent("_rels")
            .appendingPathComponent("\(sheetURL.lastPathComponent).rels")

        // Preservar relaciones existentes no-hyperlink (ej. comments, drawings)
        var nonLinkRels: [XMLElement] = []
        var usedIds = Set<String>()
        if let doc = try? XMLDocument(contentsOf: relsURL, options: [.nodePreserveAll]),
           let root = doc.rootElement() {
            for rel in OOXMLArchiveUtility.childElements(of: root, localName: "Relationship") {
                let type = OOXMLArchiveUtility.attributeValue(of: rel, localName: "Type") ?? ""
                if !type.hasSuffix("/hyperlink") {
                    if let copy = rel.copy() as? XMLElement {
                        nonLinkRels.append(copy)
                        if let id = OOXMLArchiveUtility.attributeValue(of: copy, localName: "Id") {
                            usedIds.insert(id)
                        }
                    }
                }
            }
        }

        guard !sortedLinks.isEmpty else {
            if !nonLinkRels.isEmpty {
                var xml = """
                <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
                <Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
                """
                for rel in nonLinkRels { xml += "\n  \(rel.xmlString)" }
                xml += "\n</Relationships>\n"
                try? Data(xml.utf8).write(to: relsURL, options: .atomic)
            }
            return []
        }

        var nextId = 1
        func allocId() -> String {
            while usedIds.contains("rId\(nextId)") { nextId += 1 }
            let rid = "rId\(nextId)"
            usedIds.insert(rid)
            nextId += 1
            return rid
        }

        var result: [(ref: String, rId: String)] = []
        var xml = """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
        """
        for rel in nonLinkRels {
            xml += "\n  \(rel.xmlString)"
        }
        for (coord, rawTarget) in sortedLinks {
            let rid = allocId()
            let ref = "\(SpreadsheetTableData.excelColumnName(for: coord.col))\(coord.row + 1)"
            let escapedTarget = OOXMLArchiveUtility.xmlEscape(rawTarget.trimmingCharacters(in: .whitespacesAndNewlines))
            xml += "\n  <Relationship Id=\"\(rid)\" Type=\"http://schemas.openxmlformats.org/officeDocument/2006/relationships/hyperlink\" Target=\"\(escapedTarget)\" TargetMode=\"External\"/>"
            result.append((ref: ref, rId: rid))
        }
        xml += "\n</Relationships>\n"
        try? FileManager.default.createDirectory(at: relsURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? Data(xml.utf8).write(to: relsURL, options: .atomic)
        return result
    }

    private static func writeWorksheetComments(
        notes: [SpreadsheetCellCoord: String],
        archivePath: String,
        rootDir: URL
    ) {
        let fm = FileManager.default
        let sortedNotes = notes
            .mapValues { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.value.isEmpty }
            .sorted { a, b in
                a.key.row != b.key.row ? a.key.row < b.key.row : a.key.col < b.key.col
            }

        let sheetURL = rootDir.appendingPathComponent(archivePath)
        let sheetDir = sheetURL.deletingLastPathComponent()
        let relsURL = sheetDir
            .appendingPathComponent("_rels")
            .appendingPathComponent("\(sheetURL.lastPathComponent).rels")

        var nonCommentRels: [XMLElement] = []
        var usedIds = Set<String>()
        var existingCommentTarget: String? = nil

        if let doc = try? XMLDocument(contentsOf: relsURL, options: [.nodePreserveAll]),
           let root = doc.rootElement() {
            for rel in OOXMLArchiveUtility.childElements(of: root, localName: "Relationship") {
                let type = OOXMLArchiveUtility.attributeValue(of: rel, localName: "Type") ?? ""
                if type.hasSuffix("/comments") {
                    if existingCommentTarget == nil {
                        existingCommentTarget = OOXMLArchiveUtility.attributeValue(of: rel, localName: "Target")
                    }
                    continue
                }
                if let copy = rel.copy() as? XMLElement {
                    nonCommentRels.append(copy)
                    if let id = OOXMLArchiveUtility.attributeValue(of: copy, localName: "Id") {
                        usedIds.insert(id)
                    }
                }
            }
        }

        let commentsRelativeTarget: String
        let commentsURL: URL
        if let existingTarget = existingCommentTarget, !existingTarget.isEmpty {
            commentsRelativeTarget = existingTarget
            if existingTarget.hasPrefix("/") {
                commentsURL = rootDir.appendingPathComponent(String(existingTarget.dropFirst()))
            } else {
                commentsURL = sheetDir.appendingPathComponent(existingTarget).standardizedFileURL
            }
        } else {
            guard !sortedNotes.isEmpty else { return }
            let stem = sheetURL.deletingPathExtension().lastPathComponent
            let fileName: String
            if stem.lowercased().hasPrefix("sheet") {
                let suffix = String(stem.dropFirst(5))
                fileName = suffix.isEmpty ? "comments_\(stem).xml" : "comments\(suffix).xml"
            } else {
                fileName = "comments_\(stem).xml"
            }
            let commentsArchivePath = "xl/\(fileName)"
            commentsURL = rootDir.appendingPathComponent(commentsArchivePath)
            commentsRelativeTarget = archivePath.hasPrefix("xl/worksheets/")
                ? "../\(fileName)"
                : "/\(commentsArchivePath)"
        }

        guard !sortedNotes.isEmpty else {
            try? fm.removeItem(at: commentsURL)
            if nonCommentRels.isEmpty {
                try? fm.removeItem(at: relsURL)
            } else {
                var relsXML = """
                <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
                <Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
                """
                for rel in nonCommentRels {
                    relsXML += "\n  \(rel.xmlString)"
                }
                relsXML += "\n</Relationships>\n"
                try? Data(relsXML.utf8).write(to: relsURL, options: .atomic)
            }
            return
        }

        // 1. Escribir xl/commentsN.xml
        var commentsXML = """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <comments xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">
          <authors>
            <author>MacFileExplorer</author>
          </authors>
          <commentList>
        """
        for (coord, body) in sortedNotes {
            let ref = "\(SpreadsheetTableData.excelColumnName(for: coord.col))\(coord.row + 1)"
            let escaped = OOXMLArchiveUtility.xmlEscape(body)
            commentsXML += "\n    <comment ref=\"\(ref)\" authorId=\"0\"><text><t xml:space=\"preserve\">\(escaped)</t></text></comment>"
        }
        commentsXML += "\n  </commentList>\n</comments>\n"

        try? fm.createDirectory(at: commentsURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? Data(commentsXML.utf8).write(to: commentsURL, options: .atomic)

        // 2. Registrar relación /comments en xl/worksheets/_rels/sheetN.xml.rels (preservando hyperlinks y demás)
        var nextId = 1
        while usedIds.contains("rId\(nextId)") { nextId += 1 }
        let rid = "rId\(nextId)"

        var relsXML = """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
        """
        for rel in nonCommentRels {
            relsXML += "\n  \(rel.xmlString)"
        }
        let escapedRelTarget = OOXMLArchiveUtility.xmlEscape(commentsRelativeTarget)
        relsXML += "\n  <Relationship Id=\"\(rid)\" Type=\"http://schemas.openxmlformats.org/officeDocument/2006/relationships/comments\" Target=\"\(escapedRelTarget)\"/>"
        relsXML += "\n</Relationships>\n"
        try? fm.createDirectory(at: relsURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? Data(relsXML.utf8).write(to: relsURL, options: .atomic)

        // 3. Registrar Content-Type override en [Content_Types].xml
        let rootPath = rootDir.standardizedFileURL.path(percentEncoded: false)
        let fullCommentsPath = commentsURL.standardizedFileURL.path(percentEncoded: false)
        let partName: String
        if fullCommentsPath.hasPrefix(rootPath) {
            let rel = String(fullCommentsPath.dropFirst(rootPath.count))
            partName = rel.hasPrefix("/") ? rel : "/\(rel)"
        } else {
            partName = "/xl/\(commentsURL.lastPathComponent)"
        }
        ensureContentTypeOverride(
            partName: partName,
            contentType: "application/vnd.openxmlformats-officedocument.spreadsheetml.comments+xml",
            in: rootDir
        )
    }

    private static func ensureContentTypeOverride(
        partName: String,
        contentType: String,
        in rootDir: URL
    ) {
        let contentTypesURL = rootDir.appendingPathComponent("[Content_Types].xml")
        guard let ctDoc = try? XMLDocument(contentsOf: contentTypesURL, options: [.nodePreserveAll]),
              let ctRoot = ctDoc.rootElement() else {
            return
        }
        let alreadyExists = OOXMLArchiveUtility.childElements(of: ctRoot, localName: "Override")
            .contains { OOXMLArchiveUtility.attributeValue(of: $0, localName: "PartName") == partName }
        guard !alreadyExists else { return }

        let xml = "<Override PartName=\"\(OOXMLArchiveUtility.xmlEscape(partName))\" ContentType=\"\(OOXMLArchiveUtility.xmlEscape(contentType))\"/>"
        if let parsed = try? XMLDocument(xmlString: xml, options: []),
           let el = parsed.rootElement()?.copy() as? XMLElement {
            ctRoot.addChild(el)
            try? ctDoc.xmlData(options: [.nodePreserveAll]).write(to: contentTypesURL, options: .atomic)
        }
    }

    private static func parseWorksheet(
        at url: URL,
        archivePath: String,
        rootDir: URL,
        sheetName: String,
        sharedStrings: [String],
        cellStyleMap: [Int: SpreadsheetCellStyle],
        themeColors: [String],
        use1904DateSystem: Bool
    ) -> SpreadsheetTableData {
        guard let doc = try? XMLDocument(contentsOf: url, options: []),
              let root = doc.rootElement(),
              let sheetData = OOXMLArchiveUtility.firstChild(of: root, localName: "sheetData") else {
            return SpreadsheetTableData(sheetName: sheetName, rows: [[""]])
        }

        // 0. Metadatos de hoja: tabColor, Freeze Panes, Protección, MergeCells, Hyperlinks y Comentarios
        var tabColorHex: String? = nil
        if let sheetPr = OOXMLArchiveUtility.firstChild(of: root, localName: "sheetPr"),
           let tabColorEl = OOXMLArchiveUtility.firstChild(of: sheetPr, localName: "tabColor") {
            tabColorHex = resolveOOXMLColor(tabColorEl, themeColors: themeColors, indexedColors: standardIndexedColors)
        }

        var frozenRows = 0
        var frozenColumns = 0
        if let sheetViews = OOXMLArchiveUtility.firstChild(of: root, localName: "sheetViews"),
           let sheetView = OOXMLArchiveUtility.firstChild(of: sheetViews, localName: "sheetView"),
           let pane = OOXMLArchiveUtility.firstChild(of: sheetView, localName: "pane") {
            let stateAttr = (OOXMLArchiveUtility.attributeValue(of: pane, localName: "state") ?? "").lowercased()
            if stateAttr == "frozen" || stateAttr == "frozensplit" {
                if let yStr = OOXMLArchiveUtility.attributeValue(of: pane, localName: "ySplit"),
                   let yVal = Double(yStr), yVal > 0 {
                    frozenRows = max(0, Int(yVal.rounded()))
                }
                if let xStr = OOXMLArchiveUtility.attributeValue(of: pane, localName: "xSplit"),
                   let xVal = Double(xStr), xVal > 0 {
                    frozenColumns = max(0, Int(xVal.rounded()))
                }
            }
        }

        let isProtected: Bool = {
            guard let protEl = OOXMLArchiveUtility.firstChild(of: root, localName: "sheetProtection") else { return false }
            let sheetAttr = OOXMLArchiveUtility.attributeValue(of: protEl, localName: "sheet")
            return sheetAttr == nil || sheetAttr == "1" || sheetAttr?.lowercased() == "true"
        }()

        var mergedRanges: [SpreadsheetCellRange] = []
        if let mergesEl = OOXMLArchiveUtility.firstChild(of: root, localName: "mergeCells") {
            for mEl in OOXMLArchiveUtility.childElements(of: mergesEl, localName: "mergeCell") {
                if let ref = OOXMLArchiveUtility.attributeValue(of: mEl, localName: "ref"),
                   let range = SpreadsheetCellRange(excelRef: ref) {
                    mergedRanges.append(range)
                }
            }
        }

        let wsRels = parseWorksheetRels(archivePath: archivePath, in: rootDir)
        var hyperlinks: [SpreadsheetCellCoord: String] = [:]
        if let linksEl = OOXMLArchiveUtility.firstChild(of: root, localName: "hyperlinks") {
            for hEl in OOXMLArchiveUtility.childElements(of: linksEl, localName: "hyperlink") {
                guard let ref = OOXMLArchiveUtility.attributeValue(of: hEl, localName: "ref"),
                      let coord = parseCellReference(ref.split(separator: ":").first.map(String.init) ?? ref) else { continue }
                if let rid = OOXMLArchiveUtility.relationshipID(of: hEl),
                   let target = wsRels[rid]?.target, !target.isEmpty {
                    hyperlinks[coord] = target
                } else if let loc = OOXMLArchiveUtility.attributeValue(of: hEl, localName: "location"), !loc.isEmpty {
                    hyperlinks[coord] = loc
                }
            }
        }
        let notes = parseWorksheetComments(rels: wsRels, archivePath: archivePath, in: rootDir)
        let embeddedImages = parseWorksheetDrawings(
            sheetRoot: root,
            rels: wsRels,
            archivePath: archivePath,
            in: rootDir
        )

        // 0b. Dimensiones por defecto de hoja (`<sheetFormatPr defaultColWidth="..." defaultRowHeight="..."/>`)
        var defaultColWidthPx: Double? = nil
        var defaultRowHeightPx: Double? = nil
        if let formatPr = OOXMLArchiveUtility.firstChild(of: root, localName: "sheetFormatPr") {
            if let dcwStr = OOXMLArchiveUtility.attributeValue(of: formatPr, localName: "defaultColWidth"),
               let dcw = Double(dcwStr), dcw > 0 {
                defaultColWidthPx = max(14.0, min(600.0, dcw * 7.0 + 5.0))
            }
            if let drhStr = OOXMLArchiveUtility.attributeValue(of: formatPr, localName: "defaultRowHeight"),
               let drh = Double(drhStr), drh > 0 {
                defaultRowHeightPx = max(12.0, min(200.0, drh * (4.0 / 3.0)))
            }
        }

        // 1. Anchos de columna originales (`<cols><col min="..." max="..." width="..."/>`)
        var columnWidths: [Int: Double] = [:]
        if let colsEl = OOXMLArchiveUtility.firstChild(of: root, localName: "cols") {
            for colEl in OOXMLArchiveUtility.childElements(of: colsEl, localName: "col") {
                guard let minStr = OOXMLArchiveUtility.attributeValue(of: colEl, localName: "min"),
                      let maxStr = OOXMLArchiveUtility.attributeValue(of: colEl, localName: "max"),
                      let widthStr = OOXMLArchiveUtility.attributeValue(of: colEl, localName: "width"),
                      let minCol = Int(minStr), let maxCol = Int(maxStr),
                      let excelWidth = Double(widthStr), excelWidth > 0 else { continue }
                let clampedMin = max(1, minCol)
                let clampedMax = min(256, maxCol)
                guard clampedMin <= clampedMax else { continue }
                let isHiddenCol = OOXMLArchiveUtility.attributeValue(of: colEl, localName: "hidden") == "1"
                // Fórmula estándar OOXML (ECMA-376 / Excel 96dpi): chars * 7 + 5 px, permitiendo columnas angostas reales
                let pts = isHiddenCol ? 0.0 : max(12.0, min(1100.0, excelWidth * 7.0 + 5.0))
                for c in clampedMin...clampedMax {
                    columnWidths[c - 1] = pts
                }
            }
        }

        var cellsByCoord: [SpreadsheetCellCoord: String] = [:]
        var formulas: [SpreadsheetCellCoord: String] = [:]
        var styles: [SpreadsheetCellCoord: SpreadsheetCellStyle] = [:]
        var originalStyleIndices: [SpreadsheetCellCoord: Int] = [:]
        var originalStylesSnapshot: [SpreadsheetCellCoord: SpreadsheetCellStyle] = [:]
        var originalRawValues: [SpreadsheetCellCoord: String] = [:]
        var rowHeights: [Int: Double] = [:]
        var maxRow = 0
        var maxCol = 0

        let rowEls = OOXMLArchiveUtility.childElements(of: sheetData, localName: "row")
        let maxParsedRows = 15_000

        for (seqRowIdx, rowEl) in rowEls.enumerated() {
            if seqRowIdx >= maxParsedRows { break }
            let explicitRowNum = OOXMLArchiveUtility.attributeValue(of: rowEl, localName: "r").flatMap(Int.init)
            let rowIdx = max(0, (explicitRowNum ?? (seqRowIdx + 1)) - 1)
            if rowIdx >= maxParsedRows { continue }

            // Altura de fila original (`<row ht="..."/>`) en píxeles a 96 dpi (1 pt = 4/3 px), sin recortar filas altas de imágenes ni inflar filas compactas
            if let htStr = OOXMLArchiveUtility.attributeValue(of: rowEl, localName: "ht"),
               let htVal = Double(htStr), htVal > 0 {
                rowHeights[rowIdx] = max(10.0, min(1200.0, htVal * (4.0 / 3.0)))
            }

            let cellEls = OOXMLArchiveUtility.childElements(of: rowEl, localName: "c")
            for (seqColIdx, cEl) in cellEls.enumerated() {
                let ref = OOXMLArchiveUtility.attributeValue(of: cEl, localName: "r") ?? ""
                let coord = parseCellReference(ref) ?? SpreadsheetCellCoord(row: rowIdx, col: seqColIdx)
                if coord.row >= maxParsedRows || coord.col >= 256 { continue }

                let typeAttr = OOXMLArchiveUtility.attributeValue(of: cEl, localName: "t") ?? ""
                let styleAttr = OOXMLArchiveUtility.attributeValue(of: cEl, localName: "s").flatMap(Int.init)

                if let styleIdx = styleAttr {
                    originalStyleIndices[coord] = styleIdx
                    if let style = cellStyleMap[styleIdx] {
                        styles[coord] = style
                        originalStylesSnapshot[coord] = style
                    }
                }

                if let fEl = OOXMLArchiveUtility.firstChild(of: cEl, localName: "f"),
                   let formulaBody = fEl.stringValue, !formulaBody.isEmpty {
                    formulas[coord] = formulaBody.hasPrefix("=") ? formulaBody : "=\(formulaBody)"
                }

                var valueText = ""
                var isNumericCell = false
                if typeAttr == "s" {
                    if let vStr = OOXMLArchiveUtility.firstChild(of: cEl, localName: "v")?.stringValue,
                       let idx = Int(vStr), idx >= 0, idx < sharedStrings.count {
                        valueText = sharedStrings[idx]
                    }
                } else if typeAttr == "inlineStr" {
                    if let isEl = OOXMLArchiveUtility.firstChild(of: cEl, localName: "is") {
                        if let t = OOXMLArchiveUtility.firstChild(of: isEl, localName: "t") {
                            valueText = t.stringValue ?? ""
                        } else {
                            let runs = OOXMLArchiveUtility.childElements(of: isEl, localName: "r")
                            valueText = runs.compactMap { OOXMLArchiveUtility.firstChild(of: $0, localName: "t")?.stringValue }.joined()
                        }
                    }
                } else if typeAttr == "b" {
                    let vStr = OOXMLArchiveUtility.firstChild(of: cEl, localName: "v")?.stringValue ?? "0"
                    valueText = (vStr == "1") ? "TRUE" : "FALSE"
                } else if typeAttr == "str" || typeAttr == "e" {
                    valueText = OOXMLArchiveUtility.firstChild(of: cEl, localName: "v")?.stringValue ?? ""
                } else {
                    valueText = OOXMLArchiveUtility.firstChild(of: cEl, localName: "v")?.stringValue ?? ""
                    isNumericCell = !valueText.isEmpty
                }

                // Formatear fechas/horas seriales de Excel preservando el serial original para round-trip
                if isNumericCell, formulas[coord] == nil, let serial = Double(valueText) {
                    if styles[coord]?.numberFormat == .date || styles[coord]?.numberFormat == .longDate {
                        if let formattedDate = SpreadsheetNumberFormat.dateString(fromExcelSerial: serial, use1904DateSystem: use1904DateSystem) {
                            originalRawValues[coord] = valueText
                            valueText = formattedDate
                        }
                    } else if styles[coord]?.numberFormat == .time {
                        if let formattedTime = SpreadsheetNumberFormat.timeString(fromExcelSerial: serial) {
                            originalRawValues[coord] = valueText
                            valueText = formattedTime
                        }
                    }
                }

                if valueText.isEmpty, let formula = formulas[coord] {
                    valueText = formula
                }

                if !valueText.isEmpty || formulas[coord] != nil {
                    cellsByCoord[coord] = valueText
                    maxRow = max(maxRow, coord.row)
                    maxCol = max(maxCol, coord.col)
                } else if let st = styles[coord], st.fillColorHex != nil, coord.row < 500, coord.col < 100 {
                    // Preservar bandas de color / celdas vacías con relleno dentro de rangos razonables
                    maxRow = max(maxRow, coord.row)
                    maxCol = max(maxCol, coord.col)
                }
            }
        }

        for img in embeddedImages {
            maxRow = max(maxRow, img.fromRow, img.toRow ?? img.fromRow)
            maxCol = max(maxCol, img.fromCol, img.toCol ?? img.fromCol)
        }

        let rowCount = max(1, maxRow + 1)
        let colCount = max(1, maxCol + 1)
        if let defaultColW = defaultColWidthPx {
            for c in 0..<colCount where columnWidths[c] == nil {
                columnWidths[c] = defaultColW
            }
        }
        var matrix = Array(repeating: Array(repeating: "", count: colCount), count: rowCount)
        for (coord, val) in cellsByCoord where coord.row < rowCount && coord.col < colCount {
            matrix[coord.row][coord.col] = val
        }

        let showGridlines: Bool = {
            if let svs = OOXMLArchiveUtility.firstChild(of: root, localName: "sheetViews"),
               let sv = OOXMLArchiveUtility.firstChild(of: svs, localName: "sheetView"),
               let raw = OOXMLArchiveUtility.attributeValue(of: sv, localName: "showGridLines")?.lowercased(),
               raw == "0" || raw == "false" {
                return false
            }
            return true
        }()

        return SpreadsheetTableData(
            sheetName: sheetName,
            rows: matrix,
            formulas: formulas,
            styles: styles,
            columnWidths: columnWidths,
            rowHeights: rowHeights,
            originalStyleIndices: originalStyleIndices,
            originalStylesSnapshot: originalStylesSnapshot,
            originalRawValues: originalRawValues,
            use1904DateSystem: use1904DateSystem,
            mergedRanges: mergedRanges,
            frozenRows: frozenRows,
            frozenColumns: frozenColumns,
            hyperlinks: hyperlinks,
            notes: notes,
            isProtected: isProtected,
            tabColorHex: tabColorHex,
            showGridlines: showGridlines,
            defaultRowHeight: defaultRowHeightPx,
            embeddedImages: embeddedImages
        )
    }

    public static func parseCellReference(_ ref: String) -> SpreadsheetCellCoord? {
        guard !ref.isEmpty else { return nil }
        var letters = ""
        var digits = ""
        for ch in ref {
            if ch.isLetter {
                letters.append(ch)
            } else if ch.isNumber {
                digits.append(ch)
            }
        }
        guard let col = SpreadsheetTableData.excelColumnIndex(from: letters),
              let rowOneBased = Int(digits), rowOneBased >= 1 else {
            return nil
        }
        return SpreadsheetCellCoord(row: rowOneBased - 1, col: col)
    }

    private static func serializeCellXML(
        ref: String,
        value: String,
        formula: String?,
        style: SpreadsheetCellStyle?,
        styleFragment: String,
        originalRawValue: String?,
        use1904DateSystem: Bool
    ) -> String {
        if let formula, !formula.isEmpty {
            let cleanFormula = formula.hasPrefix("=") ? String(formula.dropFirst()) : formula
            let escapedFormula = OOXMLArchiveUtility.xmlEscape(cleanFormula)
            if let numVal = Double(value), numVal.isFinite {
                return "<c r=\"\(ref)\"\(styleFragment)><f>\(escapedFormula)</f><v>\(value)</v></c>"
            } else {
                return "<c r=\"\(ref)\"\(styleFragment)><f>\(escapedFormula)</f></c>"
            }
        }
        if value.isEmpty {
            return "<c r=\"\(ref)\"\(styleFragment)/>"
        }
        // Round-trip de fechas seriales de Excel
        if style?.numberFormat == .date || style?.numberFormat == .longDate {
            if let origRaw = originalRawValue,
               let origNum = Double(origRaw),
               SpreadsheetNumberFormat.dateString(fromExcelSerial: origNum, use1904DateSystem: use1904DateSystem) == value {
                return "<c r=\"\(ref)\"\(styleFragment)><v>\(origRaw)</v></c>"
            }
            if let serial = SpreadsheetNumberFormat.excelSerial(fromDateString: value, use1904DateSystem: use1904DateSystem) {
                let serialText = (serial.rounded() == serial) ? String(Int(serial.rounded())) : String(serial)
                return "<c r=\"\(ref)\"\(styleFragment)><v>\(serialText)</v></c>"
            }
        }
        if style?.numberFormat == .time, let origRaw = originalRawValue,
           let origNum = Double(origRaw),
           SpreadsheetNumberFormat.timeString(fromExcelSerial: origNum) == value {
            return "<c r=\"\(ref)\"\(styleFragment)><v>\(origRaw)</v></c>"
        }
        if style?.numberFormat == .text {
            let escaped = OOXMLArchiveUtility.xmlEscape(value)
            return "<c r=\"\(ref)\"\(styleFragment) t=\"inlineStr\"><is><t xml:space=\"preserve\">\(escaped)</t></is></c>"
        }
        if value == "TRUE" || value == "FALSE" {
            return "<c r=\"\(ref)\"\(styleFragment) t=\"b\"><v>\(value == "TRUE" ? "1" : "0")</v></c>"
        }
        let trimmed = value.trimmingCharacters(in: .whitespaces)
        if let numVal = Double(trimmed),
           numVal.isFinite,
           !trimmed.hasPrefix("0") || trimmed == "0" || trimmed.hasPrefix("0.") || trimmed.hasPrefix("-0.") {
            return "<c r=\"\(ref)\"\(styleFragment)><v>\(trimmed)</v></c>"
        }
        let escaped = OOXMLArchiveUtility.xmlEscape(value)
        return "<c r=\"\(ref)\"\(styleFragment) t=\"inlineStr\"><is><t xml:space=\"preserve\">\(escaped)</t></is></c>"
    }

    // MARK: - Re-escritura Segura y No Destructiva de Hoja XML al Guardar (.xlsx)

    private static func rewriteWorksheetXML(
        at sheetURL: URL,
        archivePath: String,
        rootDir: URL,
        with table: SpreadsheetTableData,
        styleRegistry: XLSXStyleRegistry
    ) throws {
        let doc = try XMLDocument(contentsOf: sheetURL, options: [.nodePreserveAll])
        guard let root = doc.rootElement() else { return }

        // Preservar mapa de atributos `s="..."` y atributos `<row>` originales (como `ht`, `customHeight`)
        var existingStyleIndexByRef: [String: Int] = [:]
        var existingRowAttrsByNum: [Int: String] = [:]
        if let oldSheetData = OOXMLArchiveUtility.firstChild(of: root, localName: "sheetData") {
            for rowEl in OOXMLArchiveUtility.childElements(of: oldSheetData, localName: "row") {
                if let rStr = OOXMLArchiveUtility.attributeValue(of: rowEl, localName: "r"),
                   let rNum = Int(rStr) {
                    var extraAttrs = ""
                    for attr in rowEl.attributes ?? [] {
                        guard let name = attr.name, name != "r", let val = attr.stringValue else { continue }
                        extraAttrs += " \(name)=\"\(OOXMLArchiveUtility.xmlEscape(val))\""
                    }
                    if !extraAttrs.isEmpty {
                        existingRowAttrsByNum[rNum] = extraAttrs
                    }
                }
                for cEl in OOXMLArchiveUtility.childElements(of: rowEl, localName: "c") {
                    if let ref = OOXMLArchiveUtility.attributeValue(of: cEl, localName: "r"),
                       let sStr = OOXMLArchiveUtility.attributeValue(of: cEl, localName: "s"),
                       let sIdx = Int(sStr) {
                        existingStyleIndexByRef[ref] = sIdx
                    }
                }
            }
        }

        // Construir nuevo `<sheetData>` preservando XFs intactos y anexando solo estilos modificados en `xl/styles.xml`
        var xmlRows = "<sheetData>"
        for (rIdx, row) in table.rows.enumerated() {
            var cellsXML = ""
            let excelRow = rIdx + 1
            for (cIdx, val) in row.enumerated() {
                let coord = SpreadsheetCellCoord(row: rIdx, col: cIdx)
                let formula = table.formulas[coord]
                let ref = "\(SpreadsheetTableData.excelColumnName(for: cIdx))\(excelRow)"

                let origIdx = table.originalStyleIndices[coord] ?? existingStyleIndexByRef[ref]
                let cellStyle = table.styles[coord]

                let resolvedStyleIdx: Int?
                if let cellStyle, !cellStyle.isDefault {
                    if let origIdx, table.originalStylesSnapshot[coord] == cellStyle {
                        // Celda con estilo 100% intacto desde el archivo original: reutilizar exacto `s="origIdx"`
                        resolvedStyleIdx = origIdx
                    } else {
                        resolvedStyleIdx = styleRegistry.styleIndex(for: cellStyle, existingIndex: origIdx)
                    }
                } else if let origIdx,
                          table.originalStylesSnapshot[coord] == nil,
                          styleRegistry.isUnmodeledOriginalStyle(index: origIdx) {
                    // Estilo original puro no modelado ni borrado por el usuario (ej. formato especial)
                    resolvedStyleIdx = origIdx
                } else {
                    resolvedStyleIdx = nil
                }

                if val.isEmpty && formula == nil && resolvedStyleIdx == nil { continue }

                let styleFragment = resolvedStyleIdx.map { " s=\"\($0)\"" } ?? ""
                cellsXML += serializeCellXML(
                    ref: ref,
                    value: val,
                    formula: formula,
                    style: cellStyle,
                    styleFragment: styleFragment,
                    originalRawValue: table.originalRawValues[coord],
                    use1904DateSystem: table.use1904DateSystem
                )
            }
            if !cellsXML.isEmpty {
                let rowExtra = existingRowAttrsByNum[excelRow] ?? ""
                xmlRows += "<row r=\"\(excelRow)\"\(rowExtra)>\(cellsXML)</row>"
            }
        }
        xmlRows += "</sheetData>"

        let newSheetDataDoc = try XMLDocument(xmlString: xmlRows, options: [])
        guard let newSheetDataEl = newSheetDataDoc.rootElement()?.copy() as? XMLElement else { return }

        if let oldSheetData = OOXMLArchiveUtility.firstChild(of: root, localName: "sheetData"),
           let oldIndex = root.children?.firstIndex(of: oldSheetData) {
            root.replaceChild(at: oldIndex, with: newSheetDataEl)
        } else {
            root.addChild(newSheetDataEl)
        }

        // Actualizar `<dimension ref="A1:..."/>` si existe
        if let dimEl = OOXMLArchiveUtility.firstChild(of: root, localName: "dimension") {
            let lastCol = SpreadsheetTableData.excelColumnName(for: max(0, table.columnCount - 1))
            let lastRow = max(1, table.rows.count)
            dimEl.removeAttribute(forName: "ref")
            if let attr = XMLNode.attribute(withName: "ref", stringValue: "A1:\(lastCol)\(lastRow)") as? XMLNode {
                dimEl.addAttribute(attr)
            }
        }

        // Actualizar `<sheetPr><tabColor .../></sheetPr>` si el usuario asignó/cambió color de pestaña
        if let tabHex = normalizeHexRGB(table.tabColorHex) {
            let tabNode = (try? XMLDocument(xmlString: "<tabColor rgb=\"FF\(tabHex)\"/>", options: []))?.rootElement()?.copy() as? XMLElement
            if let sheetPr = OOXMLArchiveUtility.firstChild(of: root, localName: "sheetPr") {
                if let oldTab = OOXMLArchiveUtility.firstChild(of: sheetPr, localName: "tabColor"),
                   let idx = sheetPr.children?.firstIndex(of: oldTab) {
                    if let tabNode { sheetPr.replaceChild(at: idx, with: tabNode) }
                } else if let tabNode {
                    sheetPr.insertChild(tabNode, at: 0)
                }
            } else if let tabNode {
                let pr = XMLElement(name: "sheetPr")
                pr.addChild(tabNode)
                root.insertChild(pr, at: 0)
            }
        } else if let sheetPr = OOXMLArchiveUtility.firstChild(of: root, localName: "sheetPr"),
                  let oldTab = OOXMLArchiveUtility.firstChild(of: sheetPr, localName: "tabColor"),
                  let idx = sheetPr.children?.firstIndex(of: oldTab) {
            sheetPr.removeChild(at: idx)
        }

        // Actualizar Freeze Panes en `<sheetViews><sheetView><pane .../>`
        updateWorksheetFreezePanes(in: root, frozenRows: table.frozenRows, frozenColumns: table.frozenColumns)

        // Actualizar `<sheetProtection>`
        if table.isProtected {
            if OOXMLArchiveUtility.firstChild(of: root, localName: "sheetProtection") == nil,
               let parsed = try? XMLDocument(xmlString: "<sheetProtection sheet=\"1\" objects=\"1\" scenarios=\"1\"/>", options: []),
               let protEl = parsed.rootElement()?.copy() as? XMLElement {
                insertWorksheetChild(protEl, into: root, afterLocalNames: ["sheetData", "sheetCalcPr"])
            }
        } else if let oldProt = OOXMLArchiveUtility.firstChild(of: root, localName: "sheetProtection"),
                  let idx = root.children?.firstIndex(of: oldProt) {
            root.removeChild(at: idx)
        }

        // Actualizar `<mergeCells>`
        if let oldMerges = OOXMLArchiveUtility.firstChild(of: root, localName: "mergeCells"),
           let idx = root.children?.firstIndex(of: oldMerges) {
            root.removeChild(at: idx)
        }
        if !table.mergedRanges.isEmpty {
            let items = table.mergedRanges.map { "<mergeCell ref=\"\($0.excelRef)\"/>" }.joined()
            if let parsed = try? XMLDocument(xmlString: "<mergeCells count=\"\(table.mergedRanges.count)\">\(items)</mergeCells>", options: []),
               let mergesEl = parsed.rootElement()?.copy() as? XMLElement {
                insertWorksheetChild(mergesEl, into: root, afterLocalNames: ["autoFilter", "sortState", "sheetProtection", "sheetData"])
            }
        }

        // Actualizar `<hyperlinks>` y `_rels/sheetN.xml.rels`
        if let oldLinks = OOXMLArchiveUtility.firstChild(of: root, localName: "hyperlinks"),
           let idx = root.children?.firstIndex(of: oldLinks) {
            root.removeChild(at: idx)
        }
        let relLinks = writeWorksheetHyperlinkRels(hyperlinks: table.hyperlinks, archivePath: archivePath, rootDir: rootDir)
        if !relLinks.isEmpty {
            // Asegurar declaración xmlns:r en `<worksheet>`
            let hasRNamespace = (root.namespaces ?? []).contains { $0.name == "r" }
            if !hasRNamespace,
               let rNS = XMLNode.namespace(withName: "r", stringValue: "http://schemas.openxmlformats.org/officeDocument/2006/relationships") as? XMLNode {
                root.addNamespace(rNS)
            }
            let items = relLinks.map { "<hyperlink ref=\"\($0.ref)\" r:id=\"\($0.rId)\"/>" }.joined()
            if let parsed = try? XMLDocument(
                xmlString: "<hyperlinks xmlns:r=\"http://schemas.openxmlformats.org/officeDocument/2006/relationships\">\(items)</hyperlinks>",
                options: []
            ),
               let linksEl = parsed.rootElement()?.copy() as? XMLElement {
                insertWorksheetChild(linksEl, into: root, afterLocalNames: ["dataValidations", "conditionalFormatting", "mergeCells", "autoFilter", "sheetProtection", "sheetData"])
            }
        }

        // Actualizar comentarios/notas (`xl/commentsN.xml`, `.rels` y `[Content_Types].xml`)
        writeWorksheetComments(notes: table.notes, archivePath: archivePath, rootDir: rootDir)

        let xmlData = doc.xmlData(options: [.nodePreserveAll])
        try xmlData.write(to: sheetURL, options: .atomic)
    }

    private static func insertWorksheetChild(_ child: XMLElement, into root: XMLElement, afterLocalNames: [String]) {
        guard let children = root.children else {
            root.addChild(child)
            return
        }
        for name in afterLocalNames {
            if let anchor = OOXMLArchiveUtility.firstChild(of: root, localName: name),
               let idx = children.firstIndex(of: anchor) {
                root.insertChild(child, at: idx + 1)
                return
            }
        }
        root.addChild(child)
    }

    private static func updateWorksheetFreezePanes(in root: XMLElement, frozenRows: Int, frozenColumns: Int) {
        let hasFreeze = frozenRows > 0 || frozenColumns > 0
        if !hasFreeze {
            if let sheetViews = OOXMLArchiveUtility.firstChild(of: root, localName: "sheetViews"),
               let sheetView = OOXMLArchiveUtility.firstChild(of: sheetViews, localName: "sheetView"),
               let oldPane = OOXMLArchiveUtility.firstChild(of: sheetView, localName: "pane"),
               let idx = sheetView.children?.firstIndex(of: oldPane) {
                sheetView.removeChild(at: idx)
            }
            return
        }

        let xAttr = frozenColumns > 0 ? " xSplit=\"\(frozenColumns)\"" : ""
        let yAttr = frozenRows > 0 ? " ySplit=\"\(frozenRows)\"" : ""
        let topLeft = "\(SpreadsheetTableData.excelColumnName(for: frozenColumns))\(frozenRows + 1)"
        let activePane = (frozenRows > 0 && frozenColumns > 0) ? "bottomRight" : (frozenRows > 0 ? "bottomLeft" : "topRight")
        guard let paneEl = (try? XMLDocument(xmlString: "<pane\(xAttr)\(yAttr) topLeftCell=\"\(topLeft)\" activePane=\"\(activePane)\" state=\"frozen\"/>", options: []))?.rootElement()?.copy() as? XMLElement else {
            return
        }

        if let sheetViews = OOXMLArchiveUtility.firstChild(of: root, localName: "sheetViews"),
           let sheetView = OOXMLArchiveUtility.firstChild(of: sheetViews, localName: "sheetView") {
            if let oldPane = OOXMLArchiveUtility.firstChild(of: sheetView, localName: "pane"),
               let idx = sheetView.children?.firstIndex(of: oldPane) {
                sheetView.replaceChild(at: idx, with: paneEl)
            } else {
                sheetView.insertChild(paneEl, at: 0)
            }
        } else {
            let sv = XMLElement(name: "sheetView")
            if let attr = XMLNode.attribute(withName: "workbookViewId", stringValue: "0") as? XMLNode {
                sv.addAttribute(attr)
            }
            sv.addChild(paneEl)
            let svs = XMLElement(name: "sheetViews")
            svs.addChild(sv)
            insertWorksheetChild(svs, into: root, afterLocalNames: ["dimension", "sheetPr"])
        }
    }

    // MARK: - Registro y Persistencia No Destructiva de Estilos (`xl/styles.xml`)

    private final class XLSXStyleRegistry {
        private struct FontKey: Hashable {
            let isBold: Bool
            let isItalic: Bool
            let isUnderline: Bool
            let isStrikethrough: Bool
            let colorHex: String?
            let fontFamily: String?
            let fontSizeTenths: Int?
        }

        private struct XFKey: Hashable {
            let style: SpreadsheetCellStyle
            let resolvedBorderId: Int
            let inheritedNumFmtId: Int
        }

        private let doc: XMLDocument
        private let root: XMLElement
        private let fontsEl: XMLElement
        private let fillsEl: XMLElement
        private let bordersEl: XMLElement
        private let cellXfsEl: XMLElement

        private var fontCount: Int
        private var fillCount: Int
        private var borderCount: Int
        private var xfCount: Int

        private let defaultFontFamily: String
        private let defaultFontSize: Double

        private let originalStylesByIndex: [Int: SpreadsheetCellStyle]
        private let originalXFMetaByIndex: [Int: OriginalXFMetadata]
        private var fontIndexByKey: [FontKey: Int] = [:]
        private var fillIndexByHex: [String: Int] = [:]
        private var borderIndexBySpec: [SpreadsheetCellBorders: Int] = [:]
        private var xfIndexByKey: [XFKey: Int] = [:]
        private var didMutate: Bool = false
        private let existedOnDisk: Bool

        private init(
            doc: XMLDocument,
            root: XMLElement,
            fontsEl: XMLElement,
            fillsEl: XMLElement,
            bordersEl: XMLElement,
            cellXfsEl: XMLElement,
            originalStylesByIndex: [Int: SpreadsheetCellStyle],
            originalXFMetaByIndex: [Int: OriginalXFMetadata],
            existedOnDisk: Bool
        ) {
            self.doc = doc
            self.root = root
            self.fontsEl = fontsEl
            self.fillsEl = fillsEl
            self.bordersEl = bordersEl
            self.cellXfsEl = cellXfsEl
            self.originalStylesByIndex = originalStylesByIndex
            self.originalXFMetaByIndex = originalXFMetaByIndex
            self.existedOnDisk = existedOnDisk

            let fontChildren = OOXMLArchiveUtility.childElements(of: fontsEl, localName: "font")
            self.fontCount = fontChildren.count
            if let firstFont = fontChildren.first {
                self.defaultFontFamily = OOXMLArchiveUtility.firstChild(of: firstFont, localName: "name")
                    .flatMap { OOXMLArchiveUtility.attributeValue(of: $0, localName: "val") } ?? "Calibri"
                self.defaultFontSize = OOXMLArchiveUtility.firstChild(of: firstFont, localName: "sz")
                    .flatMap { OOXMLArchiveUtility.attributeValue(of: $0, localName: "val") }
                    .flatMap(Double.init) ?? 11.0
            } else {
                self.defaultFontFamily = "Calibri"
                self.defaultFontSize = 11.0
            }

            self.fillCount = OOXMLArchiveUtility.childElements(of: fillsEl, localName: "fill").count
            self.borderCount = OOXMLArchiveUtility.childElements(of: bordersEl, localName: "border").count
            self.xfCount = OOXMLArchiveUtility.childElements(of: cellXfsEl, localName: "xf").count
        }

        static func createEmpty() -> XLSXStyleRegistry {
            let xml = """
            <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
            <styleSheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">
              <fonts count="1">
                <font><sz val="11"/><name val="Calibri"/></font>
              </fonts>
              <fills count="2">
                <fill><patternFill patternType="none"/></fill>
                <fill><patternFill patternType="gray125"/></fill>
              </fills>
              <borders count="1">
                <border><left/><right/><top/><bottom/><diagonal/></border>
              </borders>
              <cellStyleXfs count="1">
                <xf numFmtId="0" fontId="0" fillId="0" borderId="0"/>
              </cellStyleXfs>
              <cellXfs count="1">
                <xf numFmtId="0" fontId="0" fillId="0" borderId="0" xfId="0"/>
              </cellXfs>
            </styleSheet>
            """
            let doc = (try? XMLDocument(xmlString: xml, options: [.nodePreserveAll])) ?? XMLDocument()
            return buildRegistry(from: doc, themeColors: XLSXDocumentEngine.defaultOfficeThemeColors, existedOnDisk: false)
        }

        static func load(from rootDir: URL) -> XLSXStyleRegistry {
            let themeColors = XLSXDocumentEngine.parseThemeColors(in: rootDir)
            let stylesURL = rootDir.appendingPathComponent("xl/styles.xml")
            if let doc = try? XMLDocument(contentsOf: stylesURL, options: [.nodePreserveAll]),
               doc.rootElement() != nil {
                return buildRegistry(from: doc, themeColors: themeColors, existedOnDisk: true)
            }
            return createEmpty()
        }

        private static func buildRegistry(
            from doc: XMLDocument,
            themeColors: [String],
            existedOnDisk: Bool
        ) -> XLSXStyleRegistry {
            let root: XMLElement
            if let existingRoot = doc.rootElement() {
                root = existingRoot
            } else {
                root = XMLElement(name: "styleSheet")
                if let ns = XMLNode.namespace(withName: "", stringValue: "http://schemas.openxmlformats.org/spreadsheetml/2006/main") as? XMLNode {
                    root.addNamespace(ns)
                }
                doc.setRootElement(root)
            }

            let parsed = XLSXDocumentEngine.parseCellStylesAndMetadata(from: doc, themeColors: themeColors)

            let fontsEl = ensureChild(in: root, name: "fonts", defaultXML: "<fonts count=\"1\"><font><sz val=\"11\"/><name val=\"Calibri\"/></font></fonts>")
            let fillsEl = ensureChild(in: root, name: "fills", defaultXML: "<fills count=\"2\"><fill><patternFill patternType=\"none\"/></fill><fill><patternFill patternType=\"gray125\"/></fill></fills>")
            let bordersEl = ensureChild(in: root, name: "borders", defaultXML: "<borders count=\"1\"><border><left/><right/><top/><bottom/><diagonal/></border></borders>")
            _ = ensureChild(in: root, name: "cellStyleXfs", defaultXML: "<cellStyleXfs count=\"1\"><xf numFmtId=\"0\" fontId=\"0\" fillId=\"0\" borderId=\"0\"/></cellStyleXfs>")
            let cellXfsEl = ensureChild(in: root, name: "cellXfs", defaultXML: "<cellXfs count=\"1\"><xf numFmtId=\"0\" fontId=\"0\" fillId=\"0\" borderId=\"0\" xfId=\"0\"/></cellXfs>")

            return XLSXStyleRegistry(
                doc: doc,
                root: root,
                fontsEl: fontsEl,
                fillsEl: fillsEl,
                bordersEl: bordersEl,
                cellXfsEl: cellXfsEl,
                originalStylesByIndex: parsed.styles,
                originalXFMetaByIndex: parsed.xfMeta,
                existedOnDisk: existedOnDisk
            )
        }

        private static func ensureChild(in root: XMLElement, name: String, defaultXML: String) -> XMLElement {
            if let existing = OOXMLArchiveUtility.firstChild(of: root, localName: name) {
                return existing
            }
            if let parsed = try? XMLDocument(xmlString: defaultXML, options: []),
               let el = parsed.rootElement()?.copy() as? XMLElement {
                root.addChild(el)
                return el
            }
            let fallback = XMLElement(name: name)
            root.addChild(fallback)
            return fallback
        }

        /// Devuelve `true` si el índice `s` original de la hoja representaba un estilo no modelado por `SpreadsheetCellStyle`.
        func isUnmodeledOriginalStyle(index: Int) -> Bool {
            index > 0 && originalStylesByIndex[index] == nil
        }

        func styleIndex(for rawStyle: SpreadsheetCellStyle, existingIndex: Int?) -> Int? {
            var style = rawStyle
            style.textColorHex = XLSXDocumentEngine.normalizeHexRGB(style.textColorHex)
            style.fillColorHex = XLSXDocumentEngine.normalizeHexRGB(style.fillColorHex)
            if style.numberFormat == .general {
                style.numberFormat = nil
            }
            if style.borders?.isEmpty == true {
                style.borders = nil
            }
            guard !style.isDefault else { return nil }

            // Si la celda conservó exactamente su estilo original, reutilizamos su índice XF sin duplicar nodos
            if let existingIndex, originalStylesByIndex[existingIndex] == style {
                return existingIndex
            }

            // Heredar `borderId` y `numFmtId` del XF original si el usuario modificó otra propiedad
            let origMeta = existingIndex.flatMap { originalXFMetaByIndex[$0] }
            let origStyle = existingIndex.flatMap { originalStylesByIndex[$0] }

            let resolvedBorderId: Int = {
                if let explicitBorders = style.borders, !explicitBorders.isEmpty {
                    if let origBorders = origStyle?.borders, origBorders == explicitBorders,
                       let origBId = origMeta?.borderId, origBId > 0 {
                        return origBId
                    }
                    return resolveBorderId(for: explicitBorders)
                }
                if style.hasBorders, let origBId = origMeta?.borderId, origBId > 0 {
                    return origBId
                }
                return 0
            }()

            let resolvedNumFmtId: Int = {
                if let explicitFmt = style.numberFormat {
                    if origStyle?.numberFormat == explicitFmt,
                       let origNumFmt = origMeta?.numFmtId, origNumFmt != 0 {
                        return origNumFmt
                    }
                    return explicitFmt.ooxmlNumFmtId
                }
                return 0
            }()

            let key = XFKey(style: style, resolvedBorderId: resolvedBorderId, inheritedNumFmtId: resolvedNumFmtId)
            if let cached = xfIndexByKey[key] {
                return cached
            }

            let fontId = resolveFontId(for: style)
            let fillId = resolveFillId(for: style)
            let hasAlignment = (style.alignment != .leading) || (style.verticalAlignment != .middle) || style.wrapText

            var attrs = "numFmtId=\"\(resolvedNumFmtId)\" fontId=\"\(fontId)\" fillId=\"\(fillId)\" borderId=\"\(resolvedBorderId)\" xfId=\"0\""
            if resolvedNumFmtId != 0 { attrs += " applyNumberFormat=\"1\"" }
            if fontId != 0 { attrs += " applyFont=\"1\"" }
            if fillId != 0 { attrs += " applyFill=\"1\"" }
            if resolvedBorderId != 0 { attrs += " applyBorder=\"1\"" }
            if hasAlignment { attrs += " applyAlignment=\"1\"" }

            let xfXML: String
            if hasAlignment {
                var alignAttrs = ""
                if style.alignment != .leading {
                    let horiz = (style.alignment == .center) ? "center" : "right"
                    alignAttrs += " horizontal=\"\(horiz)\""
                }
                if style.verticalAlignment != .middle {
                    let vert = (style.verticalAlignment == .top) ? "top" : "bottom"
                    alignAttrs += " vertical=\"\(vert)\""
                }
                if style.wrapText {
                    alignAttrs += " wrapText=\"1\""
                }
                xfXML = "<xf \(attrs)><alignment\(alignAttrs)/></xf>"
            } else {
                xfXML = "<xf \(attrs)/>"
            }

            if let parsed = try? XMLDocument(xmlString: xfXML, options: []),
               let xfEl = parsed.rootElement()?.copy() as? XMLElement {
                let newIndex = xfCount
                cellXfsEl.addChild(xfEl)
                xfCount += 1
                setCountAttribute(on: cellXfsEl, count: xfCount)
                xfIndexByKey[key] = newIndex
                didMutate = true
                return newIndex
            }
            return nil
        }

        private func resolveFontId(for style: SpreadsheetCellStyle) -> Int {
            let needsCustomFont = style.isBold
                || style.isItalic
                || style.isUnderline
                || style.isStrikethrough
                || style.textColorHex != nil
                || style.fontFamily != nil
                || style.fontSize != nil
            guard needsCustomFont else { return 0 }

            let key = FontKey(
                isBold: style.isBold,
                isItalic: style.isItalic,
                isUnderline: style.isUnderline,
                isStrikethrough: style.isStrikethrough,
                colorHex: style.textColorHex,
                fontFamily: style.fontFamily,
                fontSizeTenths: style.fontSize.map { Int(($0 * 10).rounded()) }
            )
            if let existing = fontIndexByKey[key] {
                return existing
            }

            var inner = ""
            if style.isBold { inner += "<b/>" }
            if style.isItalic { inner += "<i/>" }
            if style.isUnderline { inner += "<u/>" }
            if style.isStrikethrough { inner += "<strike/>" }
            let sz = style.fontSize ?? defaultFontSize
            let szStr = (sz.rounded() == sz) ? String(Int(sz)) : String(format: "%.1f", sz)
            inner += "<sz val=\"\(szStr)\"/>"
            if let hex = style.textColorHex {
                inner += "<color rgb=\"FF\(hex)\"/>"
            }
            // Preservar nombre exacto de familia en XML (nunca sustituir por fallback de pantalla)
            let fam = OOXMLArchiveUtility.xmlEscape(style.fontFamily ?? defaultFontFamily)
            inner += "<name val=\"\(fam)\"/>"

            let fontXML = "<font>\(inner)</font>"
            if let parsed = try? XMLDocument(xmlString: fontXML, options: []),
               let fontEl = parsed.rootElement()?.copy() as? XMLElement {
                let newId = fontCount
                fontsEl.addChild(fontEl)
                fontCount += 1
                setCountAttribute(on: fontsEl, count: fontCount)
                fontIndexByKey[key] = newId
                didMutate = true
                return newId
            }
            return 0
        }

        private func resolveFillId(for style: SpreadsheetCellStyle) -> Int {
            guard let hex = style.fillColorHex else { return 0 }
            if let existing = fillIndexByHex[hex] {
                return existing
            }

            let fillXML = "<fill><patternFill patternType=\"solid\"><fgColor rgb=\"FF\(hex)\"/><bgColor indexed=\"64\"/></patternFill></fill>"
            if let parsed = try? XMLDocument(xmlString: fillXML, options: []),
               let fillEl = parsed.rootElement()?.copy() as? XMLElement {
                let newId = fillCount
                fillsEl.addChild(fillEl)
                fillCount += 1
                setCountAttribute(on: fillsEl, count: fillCount)
                fillIndexByHex[hex] = newId
                didMutate = true
                return newId
            }
            return 0
        }

        private func resolveBorderId(for rawBorders: SpreadsheetCellBorders) -> Int {
            var spec = rawBorders
            spec.colorHex = XLSXDocumentEngine.normalizeHexRGB(spec.colorHex) ?? "1F2937"
            if let existing = borderIndexBySpec[spec] {
                return existing
            }
            let hex = spec.colorHex ?? "1F2937"
            func sideTag(_ name: String, _ st: SpreadsheetBorderStyle) -> String {
                guard let val = st.ooxmlValue else { return "<\(name)/>" }
                return "<\(name) style=\"\(val)\"><color rgb=\"FF\(hex)\"/></\(name)>"
            }
            let borderXML = "<border>\(sideTag("left", spec.left))\(sideTag("right", spec.right))\(sideTag("top", spec.top))\(sideTag("bottom", spec.bottom))<diagonal/></border>"
            if let parsed = try? XMLDocument(xmlString: borderXML, options: []),
               let borderEl = parsed.rootElement()?.copy() as? XMLElement {
                let newId = borderCount
                bordersEl.addChild(borderEl)
                borderCount += 1
                setCountAttribute(on: bordersEl, count: borderCount)
                borderIndexBySpec[spec] = newId
                didMutate = true
                return newId
            }
            return 0
        }

        private func setCountAttribute(on element: XMLElement, count: Int) {
            element.removeAttribute(forName: "count")
            if let attr = XMLNode.attribute(withName: "count", stringValue: "\(count)") as? XMLNode {
                element.addAttribute(attr)
            }
        }

        func writeIfNeeded(to rootDir: URL) throws {
            guard didMutate else { return }
            try write(to: rootDir)
            if !existedOnDisk {
                ensureStylesReferences(in: rootDir)
            }
        }

        func write(to rootDir: URL) throws {
            let stylesURL = rootDir.appendingPathComponent("xl/styles.xml")
            try FileManager.default.createDirectory(at: stylesURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            let data = doc.xmlData(options: [.nodePreserveAll])
            try data.write(to: stylesURL, options: .atomic)
        }

        private func ensureStylesReferences(in rootDir: URL) {
            let contentTypesURL = rootDir.appendingPathComponent("[Content_Types].xml")
            if let ctDoc = try? XMLDocument(contentsOf: contentTypesURL, options: [.nodePreserveAll]),
               let ctRoot = ctDoc.rootElement() {
                let hasStylesOverride = OOXMLArchiveUtility.childElements(of: ctRoot, localName: "Override")
                    .contains { OOXMLArchiveUtility.attributeValue(of: $0, localName: "PartName") == "/xl/styles.xml" }
                if !hasStylesOverride,
                   let parsed = try? XMLDocument(
                    xmlString: "<Override PartName=\"/xl/styles.xml\" ContentType=\"application/vnd.openxmlformats-officedocument.spreadsheetml.styles+xml\"/>",
                    options: []
                   ),
                   let overrideEl = parsed.rootElement()?.copy() as? XMLElement {
                    ctRoot.addChild(overrideEl)
                    try? ctDoc.xmlData(options: [.nodePreserveAll]).write(to: contentTypesURL, options: .atomic)
                }
            }

            let relsURL = rootDir.appendingPathComponent("xl/_rels/workbook.xml.rels")
            if let relsDoc = try? XMLDocument(contentsOf: relsURL, options: [.nodePreserveAll]),
               let relsRoot = relsDoc.rootElement() {
                let rels = OOXMLArchiveUtility.childElements(of: relsRoot, localName: "Relationship")
                let hasStylesRel = rels.contains {
                    (OOXMLArchiveUtility.attributeValue(of: $0, localName: "Type") ?? "").hasSuffix("/styles")
                }
                if !hasStylesRel {
                    let usedIds = Set(rels.compactMap { OOXMLArchiveUtility.attributeValue(of: $0, localName: "Id") })
                    var nextNum = rels.count + 1
                    while usedIds.contains("rId\(nextNum)") { nextNum += 1 }
                    if let parsed = try? XMLDocument(
                        xmlString: "<Relationship Id=\"rId\(nextNum)\" Type=\"http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles\" Target=\"styles.xml\"/>",
                        options: []
                    ),
                       let relEl = parsed.rootElement()?.copy() as? XMLElement {
                        relsRoot.addChild(relEl)
                        try? relsDoc.xmlData(options: [.nodePreserveAll]).write(to: relsURL, options: .atomic)
                    }
                }
            }
        }
    }
}
