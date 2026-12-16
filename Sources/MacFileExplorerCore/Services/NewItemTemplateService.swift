import Foundation

/// Plantillas disponibles en el menú «+ Nuevo» (#7).
public enum NewItemTemplateKind: String, CaseIterable, Identifiable, Sendable {
    case textDocument
    case markdownDocument
    case wordDocument
    case excelWorkbook
    case powerpointPresentation
    case projectStructure

    public var id: String { rawValue }

    @MainActor
    public func localizedTitle(using loc: LocalizationManager = .shared) -> String {
        switch self {
        case .textDocument: return loc.text(es: "Documento de texto (.txt)", en: "Text Document (.txt)")
        case .markdownDocument: return loc.text(es: "Nota Markdown (.md)", en: "Markdown Note (.md)")
        case .wordDocument: return loc.text(es: "Documento Word (.docx)", en: "Word Document (.docx)")
        case .excelWorkbook: return loc.text(es: "Planilla Excel (.xlsx)", en: "Excel Workbook (.xlsx)")
        case .powerpointPresentation: return loc.text(es: "Presentación PowerPoint (.pptx)", en: "PowerPoint Deck (.pptx)")
        case .projectStructure: return loc.text(es: "Carpeta de Proyecto (Docs / Assets / Exports)", en: "Project Folder (Docs / Assets / Exports)")
        }
    }

    public var systemImage: String {
        switch self {
        case .textDocument: return "doc.text"
        case .markdownDocument: return "text.document"
        case .wordDocument: return "doc.richtext"
        case .excelWorkbook: return "tablecells"
        case .powerpointPresentation: return "play.rectangle"
        case .projectStructure: return "folder.badge.gearshape"
        }
    }
}

/// Crea plantillas reales (`.docx`, `.xlsx`, `.pptx`, `.md`, `.txt` y carpetas de proyecto) en 1 clic.
public enum NewItemTemplateService {

    @MainActor
    public static func createTemplate(
        _ kind: NewItemTemplateKind,
        in directory: URL
    ) throws -> URL {
        let loc = LocalizationManager.shared
        switch kind {
        case .textDocument:
            let url = uniqueURL(in: directory, baseName: loc.text(es: "Nuevo documento", en: "New Document"), ext: "txt")
            try Data().write(to: url, options: .atomic)
            return url

        case .markdownDocument:
            let url = uniqueURL(in: directory, baseName: loc.text(es: "Nueva nota", en: "New Note"), ext: "md")
            let content = loc.text(
                es: "# Nueva nota\n\n- [ ] Pendiente 1\n- [ ] Pendiente 2\n",
                en: "# New Note\n\n- [ ] Task 1\n- [ ] Task 2\n"
            )
            try Data(content.utf8).write(to: url, options: .atomic)
            return url

        case .wordDocument:
            let url = uniqueURL(in: directory, baseName: loc.text(es: "Nuevo documento", en: "New Document"), ext: "docx")
            try createMinimalDOCX(at: url)
            return url

        case .excelWorkbook:
            let url = uniqueURL(in: directory, baseName: loc.text(es: "Nueva planilla", en: "New Spreadsheet"), ext: "xlsx")
            try createMinimalXLSX(at: url, sheetName: loc.text(es: "Hoja1", en: "Sheet1"))
            return url

        case .powerpointPresentation:
            let url = uniqueURL(in: directory, baseName: loc.text(es: "Nueva presentación", en: "New Presentation"), ext: "pptx")
            try createMinimalPPTX(at: url, title: loc.text(es: "Título de la presentación", en: "Presentation Title"))
            return url

        case .projectStructure:
            let folderURL = uniqueURL(in: directory, baseName: loc.text(es: "Nuevo Proyecto", en: "New Project"), ext: nil)
            let fm = FileManager.default
            try fm.createDirectory(at: folderURL, withIntermediateDirectories: true)
            for sub in ["Docs", "Assets", "Exports"] {
                try fm.createDirectory(at: folderURL.appendingPathComponent(sub), withIntermediateDirectories: true)
            }
            let readme = "# \(folderURL.lastPathComponent)\n\n" + loc.text(
                es: "Estructura creada con MacFileExplorer.\n\n- `Docs/` — Documentos y contratos\n- `Assets/` — Imágenes y recursos\n- `Exports/` — Entregables finales\n",
                en: "Project structure created with MacFileExplorer.\n\n- `Docs/` — Documents & contracts\n- `Assets/` — Images & media assets\n- `Exports/` — Final deliverables\n"
            )
            try Data(readme.utf8).write(to: folderURL.appendingPathComponent("README.md"), options: .atomic)
            return folderURL
        }
    }

    private static func uniqueURL(in dir: URL, baseName: String, ext: String?) -> URL {
        let fm = FileManager.default
        var candidateName = baseName
        var idx = 2
        while true {
            let fileName = ext.map { "\(candidateName).\($0)" } ?? candidateName
            let candidate = dir.appendingPathComponent(fileName)
            if !fm.fileExists(atPath: candidate.path(percentEncoded: false)) {
                return candidate
            }
            candidateName = "\(baseName) (\(idx))"
            idx += 1
        }
    }

    private static func createMinimalDOCX(at destination: URL) throws {
        let fm = FileManager.default
        let tempDir = fm.temporaryDirectory.appendingPathComponent("mfe_tpl_docx_\(UUID().uuidString)", isDirectory: true)
        defer { try? fm.removeItem(at: tempDir) }

        try fm.createDirectory(at: tempDir.appendingPathComponent("_rels"), withIntermediateDirectories: true)
        try fm.createDirectory(at: tempDir.appendingPathComponent("word"), withIntermediateDirectories: true)

        let contentTypes = """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">
          <Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>
          <Default Extension="xml" ContentType="application/xml"/>
          <Override PartName="/word/document.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml"/>
        </Types>
        """
        let rels = """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
          <Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="word/document.xml"/>
        </Relationships>
        """
        let documentXML = """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <w:document xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main">
          <w:body>
            <w:p><w:r><w:t></w:t></w:r></w:p>
            <w:sectPr/>
          </w:body>
        </w:document>
        """

        try Data(contentTypes.utf8).write(to: tempDir.appendingPathComponent("[Content_Types].xml"))
        try Data(rels.utf8).write(to: tempDir.appendingPathComponent("_rels/.rels"))
        try Data(documentXML.utf8).write(to: tempDir.appendingPathComponent("word/document.xml"))
        try OOXMLArchiveUtility.zip(directory: tempDir, to: destination)
    }

    private static func createMinimalXLSX(at destination: URL, sheetName: String) throws {
        let fm = FileManager.default
        let tempDir = fm.temporaryDirectory.appendingPathComponent("mfe_tpl_xlsx_\(UUID().uuidString)", isDirectory: true)
        defer { try? fm.removeItem(at: tempDir) }

        try fm.createDirectory(at: tempDir.appendingPathComponent("_rels"), withIntermediateDirectories: true)
        try fm.createDirectory(at: tempDir.appendingPathComponent("xl/_rels"), withIntermediateDirectories: true)
        try fm.createDirectory(at: tempDir.appendingPathComponent("xl/worksheets"), withIntermediateDirectories: true)

        let escapedSheet = OOXMLArchiveUtility.xmlEscape(sheetName)
        let contentTypes = """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">
          <Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>
          <Default Extension="xml" ContentType="application/xml"/>
          <Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/>
          <Override PartName="/xl/worksheets/sheet1.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/>
          <Override PartName="/xl/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.styles+xml"/>
        </Types>
        """
        let rels = """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
          <Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="xl/workbook.xml"/>
        </Relationships>
        """
        let workbookXML = """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">
          <sheets>
            <sheet name="\(escapedSheet)" sheetId="1" r:id="rId1"/>
          </sheets>
        </workbook>
        """
        let wbRels = """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
          <Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet1.xml"/>
          <Relationship Id="rId2" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles" Target="styles.xml"/>
        </Relationships>
        """
        let stylesXML = """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <styleSheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">
          <fonts count="1"><font><sz val="11"/><name val="Calibri"/></font></fonts>
          <fills count="2"><fill><patternFill patternType="none"/></fill><fill><patternFill patternType="gray125"/></fill></fills>
          <borders count="1"><border><left/><right/><top/><bottom/><diagonal/></border></borders>
          <cellStyleXfs count="1"><xf numFmtId="0" fontId="0" fillId="0" borderId="0"/></cellStyleXfs>
          <cellXfs count="1"><xf numFmtId="0" fontId="0" fillId="0" borderId="0" xfId="0"/></cellXfs>
        </styleSheet>
        """
        let sheet1XML = """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">
          <sheetData/>
        </worksheet>
        """

        try Data(contentTypes.utf8).write(to: tempDir.appendingPathComponent("[Content_Types].xml"))
        try Data(rels.utf8).write(to: tempDir.appendingPathComponent("_rels/.rels"))
        try Data(workbookXML.utf8).write(to: tempDir.appendingPathComponent("xl/workbook.xml"))
        try Data(wbRels.utf8).write(to: tempDir.appendingPathComponent("xl/_rels/workbook.xml.rels"))
        try Data(stylesXML.utf8).write(to: tempDir.appendingPathComponent("xl/styles.xml"))
        try Data(sheet1XML.utf8).write(to: tempDir.appendingPathComponent("xl/worksheets/sheet1.xml"))
        try OOXMLArchiveUtility.zip(directory: tempDir, to: destination)
    }

    private static func createMinimalPPTX(at destination: URL, title: String) throws {
        let fm = FileManager.default
        let tempDir = fm.temporaryDirectory.appendingPathComponent("mfe_tpl_pptx_\(UUID().uuidString)", isDirectory: true)
        defer { try? fm.removeItem(at: tempDir) }

        try fm.createDirectory(at: tempDir.appendingPathComponent("_rels"), withIntermediateDirectories: true)
        try fm.createDirectory(at: tempDir.appendingPathComponent("ppt/_rels"), withIntermediateDirectories: true)
        try fm.createDirectory(at: tempDir.appendingPathComponent("ppt/slides/_rels"), withIntermediateDirectories: true)
        try fm.createDirectory(at: tempDir.appendingPathComponent("ppt/slideLayouts/_rels"), withIntermediateDirectories: true)
        try fm.createDirectory(at: tempDir.appendingPathComponent("ppt/slideMasters/_rels"), withIntermediateDirectories: true)

        let escapedTitle = OOXMLArchiveUtility.xmlEscape(title)
        let contentTypes = """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">
          <Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>
          <Default Extension="xml" ContentType="application/xml"/>
          <Override PartName="/ppt/presentation.xml" ContentType="application/vnd.openxmlformats-officedocument.presentationml.presentation.main+xml"/>
          <Override PartName="/ppt/slides/slide1.xml" ContentType="application/vnd.openxmlformats-officedocument.presentationml.slide+xml"/>
          <Override PartName="/ppt/slideLayouts/slideLayout1.xml" ContentType="application/vnd.openxmlformats-officedocument.presentationml.slideLayout+xml"/>
          <Override PartName="/ppt/slideMasters/slideMaster1.xml" ContentType="application/vnd.openxmlformats-officedocument.presentationml.slideMaster+xml"/>
        </Types>
        """
        let rels = """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
          <Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="ppt/presentation.xml"/>
        </Relationships>
        """
        let presentationXML = """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <p:presentation xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships" xmlns:p="http://schemas.openxmlformats.org/presentationml/2006/main">
          <p:sldMasterIdLst><p:sldMasterId id="2147483648" r:id="rId1"/></p:sldMasterIdLst>
          <p:sldIdLst><p:sldId id="256" r:id="rId2"/></p:sldIdLst>
          <p:sldSz cx="12192000" cy="6858000"/>
          <p:notesSz cx="6858000" cy="9144000"/>
        </p:presentation>
        """
        let presRels = """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
          <Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/slideMaster" Target="slideMasters/slideMaster1.xml"/>
          <Relationship Id="rId2" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/slide" Target="slides/slide1.xml"/>
        </Relationships>
        """
        let slide1XML = """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <p:sld xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" xmlns:p="http://schemas.openxmlformats.org/presentationml/2006/main">
          <p:cSld><p:spTree>
            <p:nvGrpSpPr><p:cNvPr id="1" name=""/><p:cNvGrpSpPr/><p:nvPr/></p:nvGrpSpPr>
            <p:grpSpPr/>
            <p:sp>
              <p:nvSpPr><p:cNvPr id="2" name="Title 1"/><p:cNvSpPr/><p:nvPr/></p:nvSpPr>
              <p:spPr><a:xfrm><a:off x="914400" y="2286000"/><a:ext cx="10363200" cy="1828800"/></a:xfrm><a:prstGeom prst="rect"><a:avLst/></a:prstGeom></p:spPr>
              <p:txBody><a:bodyPr/><a:lstStyle/><a:p><a:r><a:rPr lang="en-US" sz="4400" b="1"/><a:t>\(escapedTitle)</a:t></a:r></a:p></p:txBody>
            </p:sp>
          </p:spTree></p:cSld>
        </p:sld>
        """
        let slide1Rels = """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
          <Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/slideLayout" Target="../slideLayouts/slideLayout1.xml"/>
        </Relationships>
        """
        let layoutXML = """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <p:sldLayout xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" xmlns:p="http://schemas.openxmlformats.org/presentationml/2006/main" type="title">
          <p:cSld><p:spTree><p:nvGrpSpPr><p:cNvPr id="1" name=""/><p:cNvGrpSpPr/><p:nvPr/></p:nvGrpSpPr><p:grpSpPr/></p:spTree></p:cSld>
        </p:sldLayout>
        """
        let layoutRels = """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
          <Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/slideMaster" Target="../slideMasters/slideMaster1.xml"/>
        </Relationships>
        """
        let masterXML = """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <p:sldMaster xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships" xmlns:p="http://schemas.openxmlformats.org/presentationml/2006/main">
          <p:cSld><p:spTree><p:nvGrpSpPr><p:cNvPr id="1" name=""/><p:cNvGrpSpPr/><p:nvPr/></p:nvGrpSpPr><p:grpSpPr/></p:spTree></p:cSld>
          <p:sldLayoutIdLst><p:sldLayoutId id="2147483649" r:id="rId1"/></p:sldLayoutIdLst>
        </p:sldMaster>
        """
        let masterRels = """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
          <Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/slideLayout" Target="../slideLayouts/slideLayout1.xml"/>
        </Relationships>
        """

        try Data(contentTypes.utf8).write(to: tempDir.appendingPathComponent("[Content_Types].xml"))
        try Data(rels.utf8).write(to: tempDir.appendingPathComponent("_rels/.rels"))
        try Data(presentationXML.utf8).write(to: tempDir.appendingPathComponent("ppt/presentation.xml"))
        try Data(presRels.utf8).write(to: tempDir.appendingPathComponent("ppt/_rels/presentation.xml.rels"))
        try Data(slide1XML.utf8).write(to: tempDir.appendingPathComponent("ppt/slides/slide1.xml"))
        try Data(slide1Rels.utf8).write(to: tempDir.appendingPathComponent("ppt/slides/_rels/slide1.xml.rels"))
        try Data(layoutXML.utf8).write(to: tempDir.appendingPathComponent("ppt/slideLayouts/slideLayout1.xml"))
        try Data(layoutRels.utf8).write(to: tempDir.appendingPathComponent("ppt/slideLayouts/_rels/slideLayout1.xml.rels"))
        try Data(masterXML.utf8).write(to: tempDir.appendingPathComponent("ppt/slideMasters/slideMaster1.xml"))
        try Data(masterRels.utf8).write(to: tempDir.appendingPathComponent("ppt/slideMasters/_rels/slideMaster1.xml.rels"))
        try OOXMLArchiveUtility.zip(directory: tempDir, to: destination)
    }
}
