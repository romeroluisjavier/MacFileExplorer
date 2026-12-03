import CoreGraphics
import Foundation

// MARK: - Modelo de Presentación PowerPoint (.pptx)

public enum PPTXTextAlignment: String, Codable, Sendable, Equatable {
    case leading
    case center
    case trailing

    public var ooxmlValue: String {
        switch self {
        case .leading: return "l"
        case .center: return "ctr"
        case .trailing: return "r"
        }
    }
}

public struct PPTXTextBox: Identifiable, Sendable, Equatable {
    public let id: String
    /// Índice de forma `<p:sp>` dentro de `<p:spTree>` (o `nil` si fue agregado por el usuario).
    public var shapeIndex: Int?
    public var isTitle: Bool
    /// Coordenadas normalizadas `0...1` dentro del lienzo de la diapositiva.
    public var normRect: CGRect
    public var text: String
    public var fontFamily: String?
    public var fontSizePt: Double
    public var isBold: Bool
    public var isItalic: Bool
    public var isUnderline: Bool
    public var isStrikethrough: Bool
    public var textColorHex: String?
    public var fillColorHex: String?
    public var didModifyFill: Bool
    public var alignment: PPTXTextAlignment
    public var isBulleted: Bool

    public init(
        id: String = UUID().uuidString,
        shapeIndex: Int? = nil,
        isTitle: Bool = false,
        normRect: CGRect = CGRect(x: 0.08, y: 0.25, width: 0.84, height: 0.28),
        text: String = "",
        fontFamily: String? = nil,
        fontSizePt: Double = 20,
        isBold: Bool = false,
        isItalic: Bool = false,
        isUnderline: Bool = false,
        isStrikethrough: Bool = false,
        textColorHex: String? = nil,
        fillColorHex: String? = nil,
        didModifyFill: Bool = false,
        alignment: PPTXTextAlignment = .leading,
        isBulleted: Bool = false
    ) {
        self.id = id
        self.shapeIndex = shapeIndex
        self.isTitle = isTitle
        self.normRect = normRect
        self.text = text
        self.fontFamily = fontFamily
        self.fontSizePt = fontSizePt
        self.isBold = isBold
        self.isItalic = isItalic
        self.isUnderline = isUnderline
        self.isStrikethrough = isStrikethrough
        self.textColorHex = textColorHex
        self.fillColorHex = fillColorHex
        self.didModifyFill = didModifyFill
        self.alignment = alignment
        self.isBulleted = isBulleted
    }
}

public struct PPTXEmbeddedImage: Identifiable, Sendable, Equatable {
    public let id: String
    public var normRect: CGRect
    public var imageData: Data
    public var isNewlyAdded: Bool

    public init(
        id: String = UUID().uuidString,
        normRect: CGRect,
        imageData: Data,
        isNewlyAdded: Bool = false
    ) {
        self.id = id
        self.normRect = normRect
        self.imageData = imageData
        self.isNewlyAdded = isNewlyAdded
    }
}

public struct PPTXSlideModel: Identifiable, Sendable, Equatable {
    public let id: String
    /// Ruta original en el ZIP (ej. `"ppt/slides/slide1.xml"`), o `nil` para una diapositiva nueva.
    public var archivePath: String?
    /// Ruta de notas del orador si existían en el ZIP.
    public var notesArchivePath: String?
    public var textBoxes: [PPTXTextBox]
    public var images: [PPTXEmbeddedImage]
    public var speakerNotes: String
    public var backgroundColorHex: String?
    public var didModifyBackground: Bool
    public var deletedShapeIndices: Set<Int>
    public var isModified: Bool

    public init(
        id: String = UUID().uuidString,
        archivePath: String? = nil,
        notesArchivePath: String? = nil,
        textBoxes: [PPTXTextBox] = [],
        images: [PPTXEmbeddedImage] = [],
        speakerNotes: String = "",
        backgroundColorHex: String? = nil,
        didModifyBackground: Bool = false,
        deletedShapeIndices: Set<Int> = [],
        isModified: Bool = false
    ) {
        self.id = id
        self.archivePath = archivePath
        self.notesArchivePath = notesArchivePath
        self.textBoxes = textBoxes
        self.images = images
        self.speakerNotes = speakerNotes
        self.backgroundColorHex = backgroundColorHex
        self.didModifyBackground = didModifyBackground
        self.deletedShapeIndices = deletedShapeIndices
        self.isModified = isModified
    }

    public var summaryTitle: String {
        if let titleBox = textBoxes.first(where: { $0.isTitle && !$0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }) {
            return titleBox.text.components(separatedBy: .newlines).first ?? ""
        }
        if let firstNonEmpty = textBoxes.first(where: { !$0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }) {
            return firstNonEmpty.text.components(separatedBy: .newlines).first ?? ""
        }
        return ""
    }

    public var plainTextSummary: String {
        textBoxes
            .map(\.text)
            .filter { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
            .joined(separator: "\n\n")
    }

    public var wordCount: Int {
        Self.countWords(in: plainTextSummary)
    }

    public var notesWordCount: Int {
        Self.countWords(in: speakerNotes)
    }

    public var hasSpeakerNotes: Bool {
        !speakerNotes.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    public static func countWords(in text: String) -> Int {
        text.split { $0.isWhitespace || $0.isNewline }.count
    }
}

public struct PPTXPresentationModel: Sendable, Equatable {
    public var sourceURL: URL
    /// Relación de aspecto del lienzo (por defecto 16:9).
    public var aspectRatio: CGFloat
    public var slides: [PPTXSlideModel]
    public var deletedSlideArchivePaths: Set<String>
    /// Orden original de `archivePath` leído al abrir el archivo (para detectar reordenamientos).
    public var originalSlideOrder: [String]
    public var didModifyAspectRatio: Bool

    public init(
        sourceURL: URL,
        aspectRatio: CGFloat = 16.0 / 9.0,
        slides: [PPTXSlideModel] = [],
        deletedSlideArchivePaths: Set<String> = [],
        originalSlideOrder: [String] = [],
        didModifyAspectRatio: Bool = false
    ) {
        self.sourceURL = sourceURL
        self.aspectRatio = aspectRatio
        self.slides = slides
        self.deletedSlideArchivePaths = deletedSlideArchivePaths
        self.originalSlideOrder = originalSlideOrder
        self.didModifyAspectRatio = didModifyAspectRatio
    }

    public var totalWordCount: Int {
        slides.reduce(0) { $0 + $1.wordCount }
    }

    public var slidesWithNotesCount: Int {
        slides.filter(\.hasSpeakerNotes).count
    }

    public var totalNotesWordCount: Int {
        slides.reduce(0) { $0 + $1.notesWordCount }
    }

    public var totalTextBoxCount: Int {
        slides.reduce(0) { $0 + $1.textBoxes.count }
    }

    public var totalImageCount: Int {
        slides.reduce(0) { $0 + $1.images.count }
    }

    public var isFourByThreeAspect: Bool {
        abs(aspectRatio - (4.0 / 3.0)) < 0.08
    }

    public var aspectRatioLabel: String {
        isFourByThreeAspect ? "4:3" : "16:9"
    }

    public var estimatedSpeakingMinutes: Int {
        let total = totalWordCount + totalNotesWordCount
        guard total > 0 else { return 0 }
        return max(1, Int(ceil(Double(total) / 130.0)))
    }

    public func markdownOutline(slideLabelPrefix: String = "Slide", notesLabel: String = "Speaker Notes") -> String {
        var sections: [String] = []
        for (idx, slide) in slides.enumerated() {
            var lines: [String] = []
            let title = slide.summaryTitle.trimmingCharacters(in: .whitespacesAndNewlines)
            if title.isEmpty {
                lines.append("## \(slideLabelPrefix) \(idx + 1)")
            } else {
                lines.append("## \(slideLabelPrefix) \(idx + 1): \(title)")
            }

            var skippedFirstTitleLine = false
            for box in slide.textBoxes {
                let raw = box.text.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !raw.isEmpty else { continue }
                let boxLines = box.text.components(separatedBy: .newlines)
                for rawLine in boxLines {
                    let trimmed = rawLine.trimmingCharacters(in: .whitespaces)
                    guard !trimmed.isEmpty else { continue }
                    if !skippedFirstTitleLine && trimmed == title {
                        skippedFirstTitleLine = true
                        continue
                    }
                    if box.isBulleted && !trimmed.hasPrefix("•") && !trimmed.hasPrefix("-") && !trimmed.hasPrefix("*") {
                        lines.append("- \(trimmed)")
                    } else if trimmed.hasPrefix("•") {
                        lines.append("- \(trimmed.dropFirst().trimmingCharacters(in: .whitespaces))")
                    } else {
                        lines.append(trimmed)
                    }
                }
            }

            let notes = slide.speakerNotes.trimmingCharacters(in: .whitespacesAndNewlines)
            if !notes.isEmpty {
                lines.append("")
                lines.append("> **\(notesLabel):** \(notes.replacingOccurrences(of: "\n", with: "\n> "))")
            }

            sections.append(lines.joined(separator: "\n"))
        }
        return sections.joined(separator: "\n\n---\n\n")
    }
}

// MARK: - Motor OOXML Nativo para Microsoft PowerPoint (.pptx)

public enum PPTXDocumentEngine {

    private static let defaultSlideWidthEMU: Double = 9_144_000   // 10 in
    private static let defaultSlideHeightEMU: Double = 5_143_500  // 5.625 in (16:9)
    private static let fourByThreeHeightEMU: Double = 6_858_000   // 7.5 in (4:3)

    /// Parsea diapositivas, cuadros de texto, fuentes, fondos, imágenes incrustadas y notas del orador desde un `.pptx`.
    public static func load(from url: URL) throws -> PPTXPresentationModel {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("mfe_pptx_read_\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        try OOXMLArchiveUtility.unzip(archiveURL: url, to: tempDir)

        let (slideWidth, slideHeight, slidePaths) = parsePresentationStructure(in: tempDir)
        let aspect = slideHeight > 0 ? CGFloat(slideWidth / slideHeight) : (16.0 / 9.0)

        var slides: [PPTXSlideModel] = []
        for path in slidePaths {
            let slideURL = tempDir.appendingPathComponent(path)
            guard FileManager.default.fileExists(atPath: slideURL.path(percentEncoded: false)) else { continue }
            let slide = parseSlide(
                at: slideURL,
                archivePath: path,
                rootDir: tempDir,
                slideWidthEMU: slideWidth,
                slideHeightEMU: slideHeight
            )
            slides.append(slide)
        }

        return PPTXPresentationModel(
            sourceURL: url,
            aspectRatio: min(max(aspect, 1.15), 2.2),
            slides: slides,
            originalSlideOrder: slidePaths
        )
    }

    /// Re-escribe los cuadros de texto modificados, tipografías, estilos, fondos, imágenes, notas y orden/estructura de diapositivas en el `.pptx`.
    public static func save(presentation: PPTXPresentationModel, to destinationURL: URL) throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("mfe_pptx_write_\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        try OOXMLArchiveUtility.unzip(archiveURL: presentation.sourceURL, to: tempDir)
        let (origWidthEMU, origHeightEMU, _) = parsePresentationStructure(in: tempDir)

        let slideWidthEMU: Double
        let slideHeightEMU: Double
        if presentation.didModifyAspectRatio {
            slideWidthEMU = defaultSlideWidthEMU
            slideHeightEMU = presentation.isFourByThreeAspect ? fourByThreeHeightEMU : defaultSlideHeightEMU
        } else {
            slideWidthEMU = origWidthEMU
            slideHeightEMU = origHeightEMU
        }

        let contentTypesURL = tempDir.appendingPathComponent("[Content_Types].xml")
        let ctDoc = try? XMLDocument(contentsOf: contentTypesURL, options: [.nodePreserveAll])
        var nextNotesNum = highestNumberedFile(in: tempDir.appendingPathComponent("ppt/notesSlides"), prefix: "notesSlide", suffix: ".xml")
        var nextMediaNum = highestNumberedFile(in: tempDir.appendingPathComponent("ppt/media"), prefix: "image_mfe_", suffix: "") + 1

        // 1. Aplicar ediciones a diapositivas existentes
        for slide in presentation.slides where slide.isModified {
            if let archivePath = slide.archivePath {
                let slideURL = tempDir.appendingPathComponent(archivePath)
                if FileManager.default.fileExists(atPath: slideURL.path(percentEncoded: false)) {
                    try rewriteSlideXML(
                        at: slideURL,
                        archivePath: archivePath,
                        with: slide,
                        rootDir: tempDir,
                        contentTypesDoc: ctDoc,
                        nextMediaNum: &nextMediaNum,
                        slideWidthEMU: slideWidthEMU,
                        slideHeightEMU: slideHeightEMU
                    )
                }

                if let notesPath = slide.notesArchivePath {
                    let notesURL = tempDir.appendingPathComponent(notesPath)
                    if FileManager.default.fileExists(atPath: notesURL.path(percentEncoded: false)) {
                        try rewriteNotesXML(at: notesURL, notesText: slide.speakerNotes)
                    }
                } else if slide.hasSpeakerNotes {
                    nextNotesNum += 1
                    try createNotesSlide(
                        notesIndex: nextNotesNum,
                        notesText: slide.speakerNotes,
                        forSlideArchivePath: archivePath,
                        rootDir: tempDir,
                        contentTypesDoc: ctDoc
                    )
                }
            }
        }

        // 2. Manejar diapositivas agregadas, eliminadas, reordenadas o cambios de relación de aspecto
        let currentArchiveOrder = presentation.slides.compactMap(\.archivePath)
        let hasOrderChange = !presentation.originalSlideOrder.isEmpty
            && currentArchiveOrder != presentation.originalSlideOrder
        let hasStructuralChanges = !presentation.deletedSlideArchivePaths.isEmpty
            || presentation.slides.contains(where: { $0.archivePath == nil })
            || hasOrderChange
            || presentation.didModifyAspectRatio

        if hasStructuralChanges {
            try applySlideStructuralChanges(
                presentation: presentation,
                rootDir: tempDir,
                contentTypesDoc: ctDoc,
                nextNotesNum: &nextNotesNum,
                nextMediaNum: &nextMediaNum,
                slideWidthEMU: slideWidthEMU,
                slideHeightEMU: slideHeightEMU
            )
        }

        if let ctDoc {
            try ctDoc.xmlData(options: [.nodePreserveAll]).write(to: contentTypesURL, options: .atomic)
        }

        try OOXMLArchiveUtility.zip(directory: tempDir, to: destinationURL)
    }

    // MARK: - Parseo de Estructura de Presentación

    private static func parsePresentationStructure(in rootDir: URL) -> (Double, Double, [String]) {
        let presURL = rootDir.appendingPathComponent("ppt/presentation.xml")
        let relsURL = rootDir.appendingPathComponent("ppt/_rels/presentation.xml.rels")

        var targetByRelID: [String: String] = [:]
        if let relsDoc = try? XMLDocument(contentsOf: relsURL, options: []),
           let root = relsDoc.rootElement() {
            for rel in OOXMLArchiveUtility.childElements(of: root, localName: "Relationship") {
                if let id = OOXMLArchiveUtility.attributeValue(of: rel, localName: "Id"),
                   let target = OOXMLArchiveUtility.attributeValue(of: rel, localName: "Target") {
                    let clean = target.hasPrefix("/")
                        ? String(target.dropFirst())
                        : (target.hasPrefix("ppt/") ? target : "ppt/\(target)")
                    targetByRelID[id] = clean
                }
            }
        }

        var widthEMU = defaultSlideWidthEMU
        var heightEMU = defaultSlideHeightEMU
        var slidePaths: [String] = []

        if let doc = try? XMLDocument(contentsOf: presURL, options: []),
           let root = doc.rootElement() {
            if let sldSz = OOXMLArchiveUtility.firstChild(of: root, localName: "sldSz") {
                if let cx = OOXMLArchiveUtility.attributeValue(of: sldSz, localName: "cx").flatMap(Double.init), cx > 0 {
                    widthEMU = cx
                }
                if let cy = OOXMLArchiveUtility.attributeValue(of: sldSz, localName: "cy").flatMap(Double.init), cy > 0 {
                    heightEMU = cy
                }
            }
            if let sldIdLst = OOXMLArchiveUtility.firstChild(of: root, localName: "sldIdLst") {
                for sldId in OOXMLArchiveUtility.childElements(of: sldIdLst, localName: "sldId") {
                    if let rid = OOXMLArchiveUtility.relationshipID(of: sldId),
                       let path = targetByRelID[rid] {
                        slidePaths.append(path)
                    }
                }
            }
        }

        // Fallback si el orden no vino en `sldIdLst`
        if slidePaths.isEmpty {
            let slidesDir = rootDir.appendingPathComponent("ppt/slides")
            if let entries = try? FileManager.default.contentsOfDirectory(atPath: slidesDir.path(percentEncoded: false)) {
                slidePaths = entries
                    .filter { $0.hasPrefix("slide") && $0.hasSuffix(".xml") }
                    .sorted { $0.localizedStandardCompare($1) == .orderedAscending }
                    .map { "ppt/slides/\($0)" }
            }
        }

        return (widthEMU, heightEMU, slidePaths)
    }

    private static func parseSlide(
        at slideURL: URL,
        archivePath: String,
        rootDir: URL,
        slideWidthEMU: Double,
        slideHeightEMU: Double
    ) -> PPTXSlideModel {
        // Leer relaciones de la diapositiva para imágenes incrustadas y notas del orador
        let slideFileName = slideURL.lastPathComponent
        let relsURL = slideURL
            .deletingLastPathComponent()
            .appendingPathComponent("_rels/\(slideFileName).rels")

        var relTargetByID: [String: String] = [:]
        var notesArchivePath: String? = nil
        if let relsDoc = try? XMLDocument(contentsOf: relsURL, options: []),
           let root = relsDoc.rootElement() {
            for rel in OOXMLArchiveUtility.childElements(of: root, localName: "Relationship") {
                if let id = OOXMLArchiveUtility.attributeValue(of: rel, localName: "Id"),
                   let target = OOXMLArchiveUtility.attributeValue(of: rel, localName: "Target") {
                    let resolved = resolveRelativeOOXMLPath(from: archivePath, target: target)
                    relTargetByID[id] = resolved
                    let type = OOXMLArchiveUtility.attributeValue(of: rel, localName: "Type") ?? ""
                    if type.lowercased().contains("notesslide") {
                        notesArchivePath = resolved
                    }
                }
            }
        }

        var textBoxes: [PPTXTextBox] = []
        var images: [PPTXEmbeddedImage] = []
        var backgroundColorHex: String? = nil

        if let doc = try? XMLDocument(contentsOf: slideURL, options: []),
           let root = doc.rootElement(),
           let cSld = OOXMLArchiveUtility.firstChild(of: root, localName: "cSld") {

            // Detectar color sólido de fondo `<p:bg><p:bgPr><a:solidFill><a:srgbClr val="..."/>`
            if let bg = OOXMLArchiveUtility.firstChild(of: cSld, localName: "bg"),
               let bgPr = OOXMLArchiveUtility.firstChild(of: bg, localName: "bgPr"),
               let solidFill = OOXMLArchiveUtility.firstChild(of: bgPr, localName: "solidFill"),
               let srgb = OOXMLArchiveUtility.firstChild(of: solidFill, localName: "srgbClr"),
               let hex = OOXMLArchiveUtility.attributeValue(of: srgb, localName: "val"),
               hex.count == 6 {
                backgroundColorHex = hex.uppercased()
            }

            if let spTree = OOXMLArchiveUtility.firstChild(of: cSld, localName: "spTree") {
                let spElements = OOXMLArchiveUtility.childElements(of: spTree, localName: "sp")
                for (shapeIdx, sp) in spElements.enumerated() {
                    guard let txBody = OOXMLArchiveUtility.firstChild(of: sp, localName: "txBody") else { continue }
                    let paragraphs = OOXMLArchiveUtility.childElements(of: txBody, localName: "p")

                    var lines: [String] = []
                    var detectedFontFamily: String? = nil
                    var detectedSize: Double? = nil
                    var detectedBold = false
                    var detectedItalic = false
                    var detectedUnderline = false
                    var detectedStrike = false
                    var detectedColor: String? = nil
                    var detectedAlign: PPTXTextAlignment = .leading
                    var detectedBullet = false

                    // Detectar relleno sólido de caja `<p:spPr><a:solidFill><a:srgbClr val="..."/>`
                    var detectedFill: String? = nil
                    if let spPr = OOXMLArchiveUtility.firstChild(of: sp, localName: "spPr"),
                       let solidFill = OOXMLArchiveUtility.firstChild(of: spPr, localName: "solidFill"),
                       let srgb = OOXMLArchiveUtility.firstChild(of: solidFill, localName: "srgbClr"),
                       let hex = OOXMLArchiveUtility.attributeValue(of: srgb, localName: "val"),
                       hex.count == 6 {
                        detectedFill = hex.uppercased()
                    }

                    for pEl in paragraphs {
                        if let pPr = OOXMLArchiveUtility.firstChild(of: pEl, localName: "pPr") {
                            if let algn = OOXMLArchiveUtility.attributeValue(of: pPr, localName: "algn") {
                                switch algn {
                                case "ctr": detectedAlign = .center
                                case "r": detectedAlign = .trailing
                                default: detectedAlign = .leading
                                }
                            }
                            if OOXMLArchiveUtility.firstChild(of: pPr, localName: "buChar") != nil
                                || OOXMLArchiveUtility.firstChild(of: pPr, localName: "buAutoNum") != nil {
                                detectedBullet = true
                            }
                        }

                        var lineText = ""
                        for child in pEl.children ?? [] {
                            guard let el = child as? XMLElement else { continue }
                            let local = el.localName ?? el.name ?? ""
                            if local == "r" || local == "fld" {
                                if let rPr = OOXMLArchiveUtility.firstChild(of: el, localName: "rPr") {
                                    if detectedSize == nil,
                                       let szStr = OOXMLArchiveUtility.attributeValue(of: rPr, localName: "sz"),
                                       let szHundredths = Double(szStr), szHundredths > 0 {
                                        detectedSize = szHundredths / 100.0
                                    }
                                    if OOXMLArchiveUtility.attributeValue(of: rPr, localName: "b") == "1" {
                                        detectedBold = true
                                    }
                                    if OOXMLArchiveUtility.attributeValue(of: rPr, localName: "i") == "1" {
                                        detectedItalic = true
                                    }
                                    if let u = OOXMLArchiveUtility.attributeValue(of: rPr, localName: "u"), u != "none" {
                                        detectedUnderline = true
                                    }
                                    if let strike = OOXMLArchiveUtility.attributeValue(of: rPr, localName: "strike"),
                                       !strike.isEmpty, strike != "noStrike" {
                                        detectedStrike = true
                                    }
                                    if detectedColor == nil,
                                       let solidFill = OOXMLArchiveUtility.firstChild(of: rPr, localName: "solidFill"),
                                       let srgb = OOXMLArchiveUtility.firstChild(of: solidFill, localName: "srgbClr"),
                                       let hex = OOXMLArchiveUtility.attributeValue(of: srgb, localName: "val") {
                                        detectedColor = hex.uppercased()
                                    }
                                    if detectedFontFamily == nil,
                                       let latin = OOXMLArchiveUtility.firstChild(of: rPr, localName: "latin"),
                                       let typeface = OOXMLArchiveUtility.attributeValue(of: latin, localName: "typeface") {
                                        let trimmed = typeface.trimmingCharacters(in: .whitespacesAndNewlines)
                                        if !trimmed.isEmpty && !trimmed.hasPrefix("+") {
                                            detectedFontFamily = trimmed
                                        }
                                    }
                                }
                                if let t = OOXMLArchiveUtility.firstChild(of: el, localName: "t")?.stringValue {
                                    lineText += t
                                }
                            } else if local == "br" {
                                lineText += "\n"
                            }
                        }
                        lines.append(lineText)
                    }

                    let fullText = lines.joined(separator: "\n")
                    let isTitle = detectIsTitlePlaceholder(sp)
                    let rect = parseNormalizedFrame(sp, slideWidthEMU: slideWidthEMU, slideHeightEMU: slideHeightEMU)
                        ?? (isTitle
                            ? CGRect(x: 0.07, y: 0.08, width: 0.86, height: 0.18)
                            : CGRect(x: 0.07, y: min(0.72, 0.28 + Double(textBoxes.count) * 0.20), width: 0.86, height: 0.24))

                    if !fullText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || isTitle {
                        textBoxes.append(PPTXTextBox(
                            id: "\(archivePath)-sp-\(shapeIdx)",
                            shapeIndex: shapeIdx,
                            isTitle: isTitle,
                            normRect: rect,
                            text: fullText,
                            fontFamily: detectedFontFamily,
                            fontSizePt: detectedSize ?? (isTitle ? 32 : 18),
                            isBold: detectedBold || isTitle,
                            isItalic: detectedItalic,
                            isUnderline: detectedUnderline,
                            isStrikethrough: detectedStrike,
                            textColorHex: detectedColor,
                            fillColorHex: detectedFill,
                            didModifyFill: false,
                            alignment: detectedAlign,
                            isBulleted: detectedBullet
                        ))
                    }
                }

                // Imágenes incrustadas `<p:pic>`
                let picElements = OOXMLArchiveUtility.childElements(of: spTree, localName: "pic")
                for (picIdx, pic) in picElements.enumerated() {
                    guard let blipFill = OOXMLArchiveUtility.firstChild(of: pic, localName: "blipFill"),
                          let blip = OOXMLArchiveUtility.firstChild(of: blipFill, localName: "blip"),
                          let embedID = OOXMLArchiveUtility.attributeValue(of: blip, localName: "embed"),
                          let mediaRelPath = relTargetByID[embedID] else { continue }
                    let mediaURL = rootDir.appendingPathComponent(mediaRelPath)
                    if let imgData = try? Data(contentsOf: mediaURL) {
                        let rect = parseNormalizedFrame(pic, slideWidthEMU: slideWidthEMU, slideHeightEMU: slideHeightEMU)
                            ?? CGRect(x: 0.55, y: 0.24, width: 0.36, height: 0.50)
                        images.append(PPTXEmbeddedImage(
                            id: "\(archivePath)-pic-\(picIdx)",
                            normRect: rect,
                            imageData: imgData,
                            isNewlyAdded: false
                        ))
                    }
                }
            }
        }

        let speakerNotes: String
        if let notesArchivePath {
            speakerNotes = parseNotesText(at: rootDir.appendingPathComponent(notesArchivePath))
        } else {
            speakerNotes = ""
        }

        return PPTXSlideModel(
            id: archivePath,
            archivePath: archivePath,
            notesArchivePath: notesArchivePath,
            textBoxes: textBoxes,
            images: images,
            speakerNotes: speakerNotes,
            backgroundColorHex: backgroundColorHex,
            didModifyBackground: false,
            deletedShapeIndices: [],
            isModified: false
        )
    }

    private static func detectIsTitlePlaceholder(_ sp: XMLElement) -> Bool {
        guard let nvSpPr = OOXMLArchiveUtility.firstChild(of: sp, localName: "nvSpPr"),
              let nvPr = OOXMLArchiveUtility.firstChild(of: nvSpPr, localName: "nvPr"),
              let ph = OOXMLArchiveUtility.firstChild(of: nvPr, localName: "ph") else {
            return false
        }
        let type = (OOXMLArchiveUtility.attributeValue(of: ph, localName: "type") ?? "").lowercased()
        return type == "title" || type == "ctrtitle" || type == "subtitle"
    }

    private static func parseNormalizedFrame(_ shape: XMLElement, slideWidthEMU: Double, slideHeightEMU: Double) -> CGRect? {
        guard let spPr = OOXMLArchiveUtility.firstChild(of: shape, localName: "spPr"),
              let xfrm = OOXMLArchiveUtility.firstChild(of: spPr, localName: "xfrm"),
              let off = OOXMLArchiveUtility.firstChild(of: xfrm, localName: "off"),
              let ext = OOXMLArchiveUtility.firstChild(of: xfrm, localName: "ext"),
              let x = OOXMLArchiveUtility.attributeValue(of: off, localName: "x").flatMap(Double.init),
              let y = OOXMLArchiveUtility.attributeValue(of: off, localName: "y").flatMap(Double.init),
              let cx = OOXMLArchiveUtility.attributeValue(of: ext, localName: "cx").flatMap(Double.init),
              let cy = OOXMLArchiveUtility.attributeValue(of: ext, localName: "cy").flatMap(Double.init),
              cx > 0, cy > 0 else {
            return nil
        }
        return CGRect(
            x: max(0.0, min(0.92, x / slideWidthEMU)),
            y: max(0.0, min(0.92, y / slideHeightEMU)),
            width: max(0.08, min(1.0, cx / slideWidthEMU)),
            height: max(0.06, min(1.0, cy / slideHeightEMU))
        )
    }

    private static func resolveRelativeOOXMLPath(from basePath: String, target: String) -> String {
        if target.hasPrefix("/") {
            return String(target.dropFirst())
        }
        let baseURL = URL(fileURLWithPath: "/\(basePath)").deletingLastPathComponent()
        let resolved = baseURL.appendingPathComponent(target).standardized.path
        return resolved.hasPrefix("/") ? String(resolved.dropFirst()) : resolved
    }

    private static func parseNotesText(at notesURL: URL) -> String {
        guard let doc = try? XMLDocument(contentsOf: notesURL, options: []),
              let root = doc.rootElement(),
              let cSld = OOXMLArchiveUtility.firstChild(of: root, localName: "cSld"),
              let spTree = OOXMLArchiveUtility.firstChild(of: cSld, localName: "spTree") else {
            return ""
        }
        var chunks: [String] = []
        for sp in OOXMLArchiveUtility.childElements(of: spTree, localName: "sp") {
            // Saltar el marcador de número de diapositiva
            if let nvSpPr = OOXMLArchiveUtility.firstChild(of: sp, localName: "nvSpPr"),
               let nvPr = OOXMLArchiveUtility.firstChild(of: nvSpPr, localName: "nvPr"),
               let ph = OOXMLArchiveUtility.firstChild(of: nvPr, localName: "ph"),
               OOXMLArchiveUtility.attributeValue(of: ph, localName: "type")?.lowercased() == "sldnum" {
                continue
            }
            guard let txBody = OOXMLArchiveUtility.firstChild(of: sp, localName: "txBody") else { continue }
            for p in OOXMLArchiveUtility.childElements(of: txBody, localName: "p") {
                let line = OOXMLArchiveUtility.childElements(of: p, localName: "r")
                    .compactMap { OOXMLArchiveUtility.firstChild(of: $0, localName: "t")?.stringValue }
                    .joined()
                if !line.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    chunks.append(line)
                }
            }
        }
        return chunks.joined(separator: "\n")
    }

    // MARK: - Re-escritura Segura de Diapositivas, Fondos, Imágenes y Notas (.pptx)

    private static func normalizeHex(_ raw: String?) -> String? {
        guard var hex = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !hex.isEmpty else { return nil }
        if hex.hasPrefix("#") { hex.removeFirst() }
        if hex.count == 8 { hex = String(hex.suffix(6)) }
        guard hex.count == 6, UInt32(hex, radix: 16) != nil else { return nil }
        return hex.uppercased()
    }

    private static func buildBackgroundXML(hex: String) -> String {
        """
        <p:bg xmlns:p="http://schemas.openxmlformats.org/presentationml/2006/main" xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main">
          <p:bgPr>
            <a:solidFill><a:srgbClr val="\(hex)"/></a:solidFill>
            <a:effectLst/>
          </p:bgPr>
        </p:bg>
        """
    }

    private static func buildTxBodyXML(for box: PPTXTextBox) -> String {
        let lines = box.text.components(separatedBy: .newlines)
        let szHundredths = Int(round(max(8, min(96, box.fontSizePt)) * 100.0))
        let bAttr = box.isBold ? " b=\"1\"" : " b=\"0\""
        let iAttr = box.isItalic ? " i=\"1\"" : " i=\"0\""
        let uAttr = box.isUnderline ? " u=\"sng\"" : ""
        let strikeAttr = box.isStrikethrough ? " strike=\"sngStrike\"" : ""
        let colorXML: String
        if let hex = normalizeHex(box.textColorHex) {
            colorXML = "<a:solidFill><a:srgbClr val=\"\(hex)\"/></a:solidFill>"
        } else {
            colorXML = ""
        }
        let fontXML: String
        if let family = box.fontFamily?.trimmingCharacters(in: .whitespacesAndNewlines),
           !family.isEmpty,
           family.lowercased() != "system",
           family.lowercased() != "sistema" {
            let escapedFont = OOXMLArchiveUtility.xmlEscape(family)
            fontXML = "<a:latin typeface=\"\(escapedFont)\"/><a:cs typeface=\"\(escapedFont)\"/>"
        } else {
            fontXML = ""
        }
        let bulletXML = box.isBulleted ? "<a:buChar char=\"•\"/>" : "<a:buNone/>"

        let pXML = lines.map { line in
            let escaped = OOXMLArchiveUtility.xmlEscape(line)
            return """
            <a:p>
              <a:pPr algn="\(box.alignment.ooxmlValue)">\(bulletXML)</a:pPr>
              <a:r>
                <a:rPr lang="en-US" sz="\(szHundredths)"\(bAttr)\(iAttr)\(uAttr)\(strikeAttr) dirty="0">\(colorXML)\(fontXML)</a:rPr>
                <a:t>\(escaped)</a:t>
              </a:r>
            </a:p>
            """
        }.joined(separator: "\n")

        return """
        <p:txBody xmlns:p="http://schemas.openxmlformats.org/presentationml/2006/main" xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main">
          <a:bodyPr wrap="square"/>
          <a:lstStyle/>
          \(pXML)
        </p:txBody>
        """
    }

    private static func buildNewShapeXML(
        for box: PPTXTextBox,
        shapeID: Int,
        slideWidthEMU: Double,
        slideHeightEMU: Double
    ) -> String {
        let x = Int(round(box.normRect.origin.x * slideWidthEMU))
        let y = Int(round(box.normRect.origin.y * slideHeightEMU))
        let cx = Int(round(box.normRect.size.width * slideWidthEMU))
        let cy = Int(round(box.normRect.size.height * slideHeightEMU))
        let txBody = buildTxBodyXML(for: box)
        let fillXML: String
        if let hex = normalizeHex(box.fillColorHex) {
            fillXML = "<a:solidFill><a:srgbClr val=\"\(hex)\"/></a:solidFill>"
        } else {
            fillXML = "<a:noFill/>"
        }
        return """
        <p:sp xmlns:p="http://schemas.openxmlformats.org/presentationml/2006/main" xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main">
          <p:nvSpPr>
            <p:cNvPr id="\(shapeID)" name="TextBox \(shapeID)"/>
            <p:cNvSpPr txBox="1"/>
            <p:nvPr/>
          </p:nvSpPr>
          <p:spPr>
            <a:xfrm><a:off x="\(x)" y="\(y)"/><a:ext cx="\(cx)" cy="\(cy)"/></a:xfrm>
            <a:prstGeom prst="rect"><a:avLst/></a:prstGeom>
            \(fillXML)
          </p:spPr>
          \(txBody)
        </p:sp>
        """
    }

    private static func buildPictureXML(
        for img: PPTXEmbeddedImage,
        shapeID: Int,
        relID: String,
        slideWidthEMU: Double,
        slideHeightEMU: Double
    ) -> String {
        let x = Int(round(img.normRect.origin.x * slideWidthEMU))
        let y = Int(round(img.normRect.origin.y * slideHeightEMU))
        let cx = Int(round(img.normRect.size.width * slideWidthEMU))
        let cy = Int(round(img.normRect.size.height * slideHeightEMU))
        return """
        <p:pic xmlns:p="http://schemas.openxmlformats.org/presentationml/2006/main" xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">
          <p:nvPicPr>
            <p:cNvPr id="\(shapeID)" name="Picture \(shapeID)"/>
            <p:cNvPicPr><a:picLocks noChangeAspect="1"/></p:cNvPicPr>
            <p:nvPr/>
          </p:nvPicPr>
          <p:blipFill>
            <a:blip r:embed="\(relID)"/>
            <a:stretch><a:fillRect/></a:stretch>
          </p:blipFill>
          <p:spPr>
            <a:xfrm><a:off x="\(x)" y="\(y)"/><a:ext cx="\(cx)" cy="\(cy)"/></a:xfrm>
            <a:prstGeom prst="rect"><a:avLst/></a:prstGeom>
          </p:spPr>
        </p:pic>
        """
    }

    private static func rewriteSlideXML(
        at slideURL: URL,
        archivePath: String,
        with slide: PPTXSlideModel,
        rootDir: URL,
        contentTypesDoc: XMLDocument?,
        nextMediaNum: inout Int,
        slideWidthEMU: Double,
        slideHeightEMU: Double
    ) throws {
        let doc = try XMLDocument(contentsOf: slideURL, options: [.nodePreserveAll])
        guard let root = doc.rootElement(),
              let cSld = OOXMLArchiveUtility.firstChild(of: root, localName: "cSld"),
              let spTree = OOXMLArchiveUtility.firstChild(of: cSld, localName: "spTree") else {
            return
        }

        // 1. Fondo de diapositiva si el usuario lo modificó
        if slide.didModifyBackground {
            if let existingBg = OOXMLArchiveUtility.firstChild(of: cSld, localName: "bg") {
                existingBg.detach()
            }
            if let bgHex = normalizeHex(slide.backgroundColorHex),
               let bgDoc = try? XMLDocument(xmlString: buildBackgroundXML(hex: bgHex), options: []),
               let bgEl = bgDoc.rootElement()?.copy() as? XMLElement {
                cSld.insertChild(bgEl, at: 0)
            }
        }

        let spElements = OOXMLArchiveUtility.childElements(of: spTree, localName: "sp")

        // 2. Actualizar cuadros de texto existentes y agregar nuevos
        for box in slide.textBoxes {
            if let shapeIdx = box.shapeIndex, shapeIdx >= 0, shapeIdx < spElements.count {
                let targetSp = spElements[shapeIdx]
                let txDoc = try XMLDocument(xmlString: buildTxBodyXML(for: box), options: [])
                guard let newTxBody = txDoc.rootElement()?.copy() as? XMLElement else { continue }
                if let oldTxBody = OOXMLArchiveUtility.firstChild(of: targetSp, localName: "txBody"),
                   let childIndex = targetSp.children?.firstIndex(of: oldTxBody) {
                    targetSp.replaceChild(at: childIndex, with: newTxBody)
                } else {
                    targetSp.addChild(newTxBody)
                }

                if box.didModifyFill, let spPr = OOXMLArchiveUtility.firstChild(of: targetSp, localName: "spPr") {
                    for fillName in ["solidFill", "noFill", "gradFill"] {
                        if let existing = OOXMLArchiveUtility.firstChild(of: spPr, localName: fillName) {
                            existing.detach()
                        }
                    }
                    let fillXML = normalizeHex(box.fillColorHex).map {
                        "<a:solidFill xmlns:a=\"http://schemas.openxmlformats.org/drawingml/2006/main\"><a:srgbClr val=\"\($0)\"/></a:solidFill>"
                    } ?? "<a:noFill xmlns:a=\"http://schemas.openxmlformats.org/drawingml/2006/main\"/>"
                    if let fillDoc = try? XMLDocument(xmlString: fillXML, options: []),
                       let fillEl = fillDoc.rootElement()?.copy() as? XMLElement {
                        spPr.addChild(fillEl)
                    }
                }
            } else {
                // Cuadro de texto nuevo agregado por el usuario
                let nextID = 500 + (spTree.children?.count ?? 1)
                let spDoc = try XMLDocument(
                    xmlString: buildNewShapeXML(for: box, shapeID: nextID, slideWidthEMU: slideWidthEMU, slideHeightEMU: slideHeightEMU),
                    options: []
                )
                if let newSp = spDoc.rootElement()?.copy() as? XMLElement {
                    spTree.addChild(newSp)
                }
            }
        }

        // 3. Eliminar formas borradas por el usuario
        if !slide.deletedShapeIndices.isEmpty {
            for idx in slide.deletedShapeIndices.sorted(by: >) {
                if idx >= 0, idx < spElements.count {
                    spElements[idx].detach()
                }
            }
        }

        // 4. Incrustar imágenes nuevas agregadas por el usuario en esta diapositiva
        let newImages = slide.images.filter(\.isNewlyAdded)
        if !newImages.isEmpty {
            for img in newImages {
                let relID = try embedImageForSlide(
                    imageData: img.imageData,
                    slideArchivePath: archivePath,
                    rootDir: rootDir,
                    contentTypesDoc: contentTypesDoc,
                    nextMediaNum: &nextMediaNum
                )
                let nextID = 800 + (spTree.children?.count ?? 1)
                let picXML = buildPictureXML(
                    for: img,
                    shapeID: nextID,
                    relID: relID,
                    slideWidthEMU: slideWidthEMU,
                    slideHeightEMU: slideHeightEMU
                )
                if let picDoc = try? XMLDocument(xmlString: picXML, options: []),
                   let picEl = picDoc.rootElement()?.copy() as? XMLElement {
                    spTree.addChild(picEl)
                }
            }
        }

        try doc.xmlData(options: [.nodePreserveAll]).write(to: slideURL, options: .atomic)
    }

    private static func rewriteNotesXML(at notesURL: URL, notesText: String) throws {
        let doc = try XMLDocument(contentsOf: notesURL, options: [.nodePreserveAll])
        guard let root = doc.rootElement(),
              let cSld = OOXMLArchiveUtility.firstChild(of: root, localName: "cSld"),
              let spTree = OOXMLArchiveUtility.firstChild(of: cSld, localName: "spTree") else {
            return
        }
        for sp in OOXMLArchiveUtility.childElements(of: spTree, localName: "sp") {
            if let nvSpPr = OOXMLArchiveUtility.firstChild(of: sp, localName: "nvSpPr"),
               let nvPr = OOXMLArchiveUtility.firstChild(of: nvSpPr, localName: "nvPr"),
               let ph = OOXMLArchiveUtility.firstChild(of: nvPr, localName: "ph"),
               OOXMLArchiveUtility.attributeValue(of: ph, localName: "type")?.lowercased() == "body" {
                let box = PPTXTextBox(text: notesText, fontSizePt: 14)
                let txDoc = try XMLDocument(xmlString: buildTxBodyXML(for: box), options: [])
                if let newTx = txDoc.rootElement()?.copy() as? XMLElement,
                   let oldTx = OOXMLArchiveUtility.firstChild(of: sp, localName: "txBody"),
                   let idx = sp.children?.firstIndex(of: oldTx) {
                    sp.replaceChild(at: idx, with: newTx)
                }
                break
            }
        }
        try doc.xmlData(options: [.nodePreserveAll]).write(to: notesURL, options: .atomic)
    }

    /// Crea un archivo `ppt/notesSlides/notesSlideN.xml` nuevo y lo vincula desde el `.rels` de la diapositiva.
    private static func createNotesSlide(
        notesIndex: Int,
        notesText: String,
        forSlideArchivePath slideArchivePath: String,
        rootDir: URL,
        contentTypesDoc: XMLDocument?
    ) throws {
        let notesDir = rootDir.appendingPathComponent("ppt/notesSlides", isDirectory: true)
        let notesRelsDir = notesDir.appendingPathComponent("_rels", isDirectory: true)
        try FileManager.default.createDirectory(at: notesRelsDir, withIntermediateDirectories: true)

        let notesFileName = "notesSlide\(notesIndex).xml"
        let notesURL = notesDir.appendingPathComponent(notesFileName)
        let notesBox = PPTXTextBox(text: notesText, fontSizePt: 14)
        let txBody = buildTxBodyXML(for: notesBox)

        let notesXML = """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <p:notes xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships" xmlns:p="http://schemas.openxmlformats.org/presentationml/2006/main">
          <p:cSld>
            <p:spTree>
              <p:nvGrpSpPr><p:cNvPr id="1" name=""/><p:cNvGrpSpPr/><p:nvPr/></p:nvGrpSpPr>
              <p:grpSpPr><a:xfrm><a:off x="0" y="0"/><a:ext cx="0" cy="0"/><a:chOff x="0" y="0"/><a:chExt cx="0" cy="0"/></a:xfrm></p:grpSpPr>
              <p:sp>
                <p:nvSpPr>
                  <p:cNvPr id="2" name="Notes Placeholder"/>
                  <p:cNvSpPr><a:spLocks noGrp="1"/></p:cNvSpPr>
                  <p:nvPr><p:ph type="body" idx="1"/></p:nvPr>
                </p:nvSpPr>
                <p:spPr/>
                \(txBody)
              </p:sp>
            </p:spTree>
          </p:cSld>
        </p:notes>
        """
        try notesXML.write(to: notesURL, atomically: true, encoding: .utf8)

        let slideFileName = URL(fileURLWithPath: slideArchivePath).lastPathComponent
        let notesRelsXML = """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
          <Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/slide" Target="../slides/\(slideFileName)"/>
        </Relationships>
        """
        let notesRelsURL = notesRelsDir.appendingPathComponent("\(notesFileName).rels")
        try notesRelsXML.write(to: notesRelsURL, atomically: true, encoding: .utf8)

        _ = try appendRelationshipToSlideRels(
            slideArchivePath: slideArchivePath,
            rootDir: rootDir,
            type: "http://schemas.openxmlformats.org/officeDocument/2006/relationships/notesSlide",
            target: "../notesSlides/\(notesFileName)"
        )

        ensureContentTypeOverride(
            in: contentTypesDoc,
            partName: "/ppt/notesSlides/\(notesFileName)",
            contentType: "application/vnd.openxmlformats-officedocument.presentationml.notesSlide+xml"
        )
    }

    private static func embedImageForSlide(
        imageData: Data,
        slideArchivePath: String,
        rootDir: URL,
        contentTypesDoc: XMLDocument?,
        nextMediaNum: inout Int
    ) throws -> String {
        let mediaDir = rootDir.appendingPathComponent("ppt/media", isDirectory: true)
        try FileManager.default.createDirectory(at: mediaDir, withIntermediateDirectories: true)

        let (ext, contentType) = detectImageFormat(data: imageData)
        let fileName = "image_mfe_\(nextMediaNum).\(ext)"
        nextMediaNum += 1
        let mediaURL = mediaDir.appendingPathComponent(fileName)
        try imageData.write(to: mediaURL, options: .atomic)

        ensureContentTypeDefault(in: contentTypesDoc, extensionName: ext, contentType: contentType)

        return try appendRelationshipToSlideRels(
            slideArchivePath: slideArchivePath,
            rootDir: rootDir,
            type: "http://schemas.openxmlformats.org/officeDocument/2006/relationships/image",
            target: "../media/\(fileName)"
        )
    }

    private static func appendRelationshipToSlideRels(
        slideArchivePath: String,
        rootDir: URL,
        type: String,
        target: String
    ) throws -> String {
        let slideURL = rootDir.appendingPathComponent(slideArchivePath)
        let relsDir = slideURL.deletingLastPathComponent().appendingPathComponent("_rels", isDirectory: true)
        try FileManager.default.createDirectory(at: relsDir, withIntermediateDirectories: true)
        let relsURL = relsDir.appendingPathComponent("\(slideURL.lastPathComponent).rels")

        let relsDoc: XMLDocument
        if FileManager.default.fileExists(atPath: relsURL.path(percentEncoded: false)),
           let existing = try? XMLDocument(contentsOf: relsURL, options: [.nodePreserveAll]) {
            relsDoc = existing
        } else {
            let emptyXML = """
            <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
            <Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"/>
            """
            relsDoc = try XMLDocument(xmlString: emptyXML, options: [.nodePreserveAll])
        }

        guard let relsRoot = relsDoc.rootElement() else { return "rId1" }
        var maxRel = 0
        for rel in OOXMLArchiveUtility.childElements(of: relsRoot, localName: "Relationship") {
            if let id = OOXMLArchiveUtility.attributeValue(of: rel, localName: "Id"),
               id.hasPrefix("rId"),
               let num = Int(id.dropFirst(3)) {
                maxRel = max(maxRel, num)
            }
        }
        let newRelID = "rId\(maxRel + 1)"
        let relEl = XMLElement(name: "Relationship")
        relEl.setAttributesWith([
            "Id": newRelID,
            "Type": type,
            "Target": target
        ])
        relsRoot.addChild(relEl)
        try relsDoc.xmlData(options: [.nodePreserveAll]).write(to: relsURL, options: .atomic)
        return newRelID
    }

    /// Crea archivos XML para diapositivas nuevas/duplicadas y actualiza el orden exacto, bajas y relación de aspecto en `presentation.xml`.
    private static func applySlideStructuralChanges(
        presentation: PPTXPresentationModel,
        rootDir: URL,
        contentTypesDoc: XMLDocument?,
        nextNotesNum: inout Int,
        nextMediaNum: inout Int,
        slideWidthEMU: Double,
        slideHeightEMU: Double
    ) throws {
        let presURL = rootDir.appendingPathComponent("ppt/presentation.xml")
        let relsURL = rootDir.appendingPathComponent("ppt/_rels/presentation.xml.rels")

        guard let presDoc = try? XMLDocument(contentsOf: presURL, options: [.nodePreserveAll]),
              let presRoot = presDoc.rootElement(),
              let sldIdLst = OOXMLArchiveUtility.firstChild(of: presRoot, localName: "sldIdLst"),
              let relsDoc = try? XMLDocument(contentsOf: relsURL, options: [.nodePreserveAll]),
              let relsRoot = relsDoc.rootElement() else {
            return
        }

        // Actualizar `<p:sldSz>` si el usuario cambió la relación de aspecto (16:9 / 4:3)
        if presentation.didModifyAspectRatio,
           let sldSz = OOXMLArchiveUtility.firstChild(of: presRoot, localName: "sldSz") {
            sldSz.removeAttribute(forName: "cx")
            sldSz.removeAttribute(forName: "cy")
            if let cxAttr = XMLNode.attribute(withName: "cx", stringValue: "\(Int(round(slideWidthEMU)))") as? XMLNode {
                sldSz.addAttribute(cxAttr)
            }
            if let cyAttr = XMLNode.attribute(withName: "cy", stringValue: "\(Int(round(slideHeightEMU)))") as? XMLNode {
                sldSz.addAttribute(cyAttr)
            }
        }

        // Mapear `rId -> archivePath` existente y máximo `rId`
        var pathByRelID: [String: String] = [:]
        var maxRelNum = 100
        for rel in OOXMLArchiveUtility.childElements(of: relsRoot, localName: "Relationship") {
            if let id = OOXMLArchiveUtility.attributeValue(of: rel, localName: "Id"),
               let target = OOXMLArchiveUtility.attributeValue(of: rel, localName: "Target") {
                let clean = target.hasPrefix("/") ? String(target.dropFirst()) : (target.hasPrefix("ppt/") ? target : "ppt/\(target)")
                pathByRelID[id] = clean
                if id.hasPrefix("rId"), let num = Int(id.dropFirst(3)) {
                    maxRelNum = max(maxRelNum, num)
                }
            }
        }

        // Determinar el mayor número de `slideN.xml` y `sldId`
        let slidesDir = rootDir.appendingPathComponent("ppt/slides", isDirectory: true)
        try FileManager.default.createDirectory(at: slidesDir, withIntermediateDirectories: true)
        var maxSlideFileNum = highestNumberedFile(in: slidesDir, prefix: "slide", suffix: ".xml")

        var maxSlideID: UInt32 = 256
        var existingSldIdByPath: [String: XMLElement] = [:]
        let originalSldIdNodes = OOXMLArchiveUtility.childElements(of: sldIdLst, localName: "sldId")
        for sldId in originalSldIdNodes {
            if let idStr = OOXMLArchiveUtility.attributeValue(of: sldId, localName: "id"),
               let n = UInt32(idStr) {
                maxSlideID = max(maxSlideID, n)
            }
            if let rid = OOXMLArchiveUtility.relationshipID(of: sldId),
               let archivePath = pathByRelID[rid] {
                existingSldIdByPath[archivePath] = sldId
            }
            sldId.detach()
        }

        // Reconstruir `<p:sldIdLst>` en el orden exacto de `presentation.slides`
        for slide in presentation.slides {
            if let existingPath = slide.archivePath,
               let existingNode = existingSldIdByPath[existingPath] {
                sldIdLst.addChild(existingNode)
                continue
            }

            // Crear diapositiva nueva o duplicada
            maxSlideFileNum += 1
            maxRelNum += 1
            maxSlideID += 1

            let fileName = "slide\(maxSlideFileNum).xml"
            let archivePath = "ppt/slides/\(fileName)"
            let newRelID = "rId\(maxRelNum)"
            let newSlideURL = slidesDir.appendingPathComponent(fileName)

            let shapesXML = slide.textBoxes.enumerated().map { idx, box in
                buildNewShapeXML(for: box, shapeID: 10 + idx, slideWidthEMU: slideWidthEMU, slideHeightEMU: slideHeightEMU)
            }.joined(separator: "\n")

            var picturesXMLChunks: [String] = []
            for (imgIdx, img) in slide.images.enumerated() {
                let imgRelID = try embedImageForSlide(
                    imageData: img.imageData,
                    slideArchivePath: archivePath,
                    rootDir: rootDir,
                    contentTypesDoc: contentTypesDoc,
                    nextMediaNum: &nextMediaNum
                )
                picturesXMLChunks.append(
                    buildPictureXML(
                        for: img,
                        shapeID: 200 + imgIdx,
                        relID: imgRelID,
                        slideWidthEMU: slideWidthEMU,
                        slideHeightEMU: slideHeightEMU
                    )
                )
            }
            let picturesXML = picturesXMLChunks.joined(separator: "\n")

            let bgXML: String
            if let bgHex = normalizeHex(slide.backgroundColorHex) {
                bgXML = """
                <p:bg>
                  <p:bgPr>
                    <a:solidFill><a:srgbClr val="\(bgHex)"/></a:solidFill>
                    <a:effectLst/>
                  </p:bgPr>
                </p:bg>
                """
            } else {
                bgXML = ""
            }

            let minimalSlideXML = """
            <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
            <p:sld xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships" xmlns:p="http://schemas.openxmlformats.org/presentationml/2006/main">
              <p:cSld>
                \(bgXML)
                <p:spTree>
                  <p:nvGrpSpPr><p:cNvPr id="1" name=""/><p:cNvGrpSpPr/><p:nvPr/></p:nvGrpSpPr>
                  <p:grpSpPr><a:xfrm><a:off x="0" y="0"/><a:ext cx="0" cy="0"/><a:chOff x="0" y="0"/><a:chExt cx="0" cy="0"/></a:xfrm></p:grpSpPr>
                  \(shapesXML)
                  \(picturesXML)
                </p:spTree>
              </p:cSld>
            </p:sld>
            """
            try minimalSlideXML.write(to: newSlideURL, atomically: true, encoding: .utf8)

            // Persistir notas del orador si la diapositiva nueva/duplicada tiene notas
            if slide.hasSpeakerNotes {
                nextNotesNum += 1
                try createNotesSlide(
                    notesIndex: nextNotesNum,
                    notesText: slide.speakerNotes,
                    forSlideArchivePath: archivePath,
                    rootDir: rootDir,
                    contentTypesDoc: contentTypesDoc
                )
            }

            // Registrar relación en `ppt/_rels/presentation.xml.rels`
            let relEl = XMLElement(name: "Relationship")
            relEl.setAttributesWith([
                "Id": newRelID,
                "Type": "http://schemas.openxmlformats.org/officeDocument/2006/relationships/slide",
                "Target": "slides/\(fileName)"
            ])
            relsRoot.addChild(relEl)

            // Registrar en `<p:sldIdLst>` en la posición exacta
            let sldIdEl = XMLElement(name: "p:sldId")
            sldIdEl.setAttributesWith(["id": "\(maxSlideID)", "r:id": newRelID])
            sldIdLst.addChild(sldIdEl)

            // Registrar en `[Content_Types].xml`
            ensureContentTypeOverride(
                in: contentTypesDoc,
                partName: "/ppt/slides/\(fileName)",
                contentType: "application/vnd.openxmlformats-officedocument.presentationml.slide+xml"
            )
        }

        try presDoc.xmlData(options: [.nodePreserveAll]).write(to: presURL, options: .atomic)
        try relsDoc.xmlData(options: [.nodePreserveAll]).write(to: relsURL, options: .atomic)
    }

    // MARK: - Helpers de Content Types y Archivos Numerados

    private static func highestNumberedFile(in dir: URL, prefix: String, suffix: String) -> Int {
        var maxNum = 0
        guard let files = try? FileManager.default.contentsOfDirectory(atPath: dir.path(percentEncoded: false)) else {
            return maxNum
        }
        for file in files where file.hasPrefix(prefix) && (suffix.isEmpty || file.hasSuffix(suffix)) {
            let trimmedPrefix = file.dropFirst(prefix.count)
            let digitsPart: Substring
            if suffix.isEmpty {
                digitsPart = trimmedPrefix.prefix(while: \.isNumber)
            } else {
                digitsPart = trimmedPrefix.dropLast(suffix.count)
            }
            if let num = Int(digitsPart) {
                maxNum = max(maxNum, num)
            }
        }
        return maxNum
    }

    private static func ensureContentTypeOverride(in ctDoc: XMLDocument?, partName: String, contentType: String) {
        guard let ctRoot = ctDoc?.rootElement() else { return }
        for ov in OOXMLArchiveUtility.childElements(of: ctRoot, localName: "Override") {
            if OOXMLArchiveUtility.attributeValue(of: ov, localName: "PartName") == partName {
                return
            }
        }
        let ov = XMLElement(name: "Override")
        ov.setAttributesWith([
            "PartName": partName,
            "ContentType": contentType
        ])
        ctRoot.addChild(ov)
    }

    private static func ensureContentTypeDefault(in ctDoc: XMLDocument?, extensionName: String, contentType: String) {
        guard let ctRoot = ctDoc?.rootElement() else { return }
        let lowerExt = extensionName.lowercased()
        for def in OOXMLArchiveUtility.childElements(of: ctRoot, localName: "Default") {
            if OOXMLArchiveUtility.attributeValue(of: def, localName: "Extension")?.lowercased() == lowerExt {
                return
            }
        }
        let defEl = XMLElement(name: "Default")
        defEl.setAttributesWith([
            "Extension": lowerExt,
            "ContentType": contentType
        ])
        ctRoot.addChild(defEl)
    }

    private static func detectImageFormat(data: Data) -> (extensionName: String, contentType: String) {
        let bytes = [UInt8](data.prefix(4))
        if bytes.count >= 2 && bytes[0] == 0xFF && bytes[1] == 0xD8 {
            return ("jpg", "image/jpeg")
        }
        if bytes.count >= 3 && bytes[0] == 0x47 && bytes[1] == 0x49 && bytes[2] == 0x46 {
            return ("gif", "image/gif")
        }
        return ("png", "image/png")
    }
}
