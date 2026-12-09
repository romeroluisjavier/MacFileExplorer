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

public enum PPTXShapeKind: String, CaseIterable, Identifiable, Codable, Sendable, Equatable {
    case textBox
    case rectangle
    case roundedRectangle
    case ellipse
    case rightArrow
    case callout
    case horizontalLine

    public var id: String { rawValue }

    public var ooxmlPreset: String {
        switch self {
        case .textBox, .rectangle: return "rect"
        case .roundedRectangle: return "roundRect"
        case .ellipse: return "ellipse"
        case .rightArrow: return "rightArrow"
        case .callout: return "wedgeRoundRectCallout"
        case .horizontalLine: return "line"
        }
    }

    public var isGeometricShape: Bool {
        self != .textBox
    }

    public static func from(ooxmlPreset raw: String?, isTextBoxFlag: Bool) -> PPTXShapeKind {
        guard let preset = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !preset.isEmpty else {
            return .textBox
        }
        switch preset {
        case "roundRect", "snip1Rect", "snip2SameRect", "round1Rect", "round2SameRect":
            return .roundedRectangle
        case "ellipse", "oval":
            return .ellipse
        case "rightArrow", "leftArrow", "upArrow", "downArrow", "chevron", "homePlate":
            return .rightArrow
        case "wedgeRoundRectCallout", "wedgeRectCallout", "wedgeEllipseCallout", "cloudCallout":
            return .callout
        case "line", "straightConnector1":
            return .horizontalLine
        case "rect":
            return isTextBoxFlag ? .textBox : .rectangle
        default:
            return isTextBoxFlag ? .textBox : .rectangle
        }
    }
}

public enum PPTXSlideTransition: String, CaseIterable, Identifiable, Codable, Sendable, Equatable {
    case none
    case fade
    case push
    case zoom

    public var id: String { rawValue }

    public var ooxmlElementName: String? {
        switch self {
        case .none: return nil
        case .fade: return "fade"
        case .push: return "push"
        case .zoom: return "zoom"
        }
    }
}

public struct PPTXGradientBackground: Codable, Sendable, Equatable {
    public var startHex: String
    public var endHex: String
    public var angleDegrees: Double

    public init(startHex: String, endHex: String, angleDegrees: Double = 135) {
        self.startHex = startHex.replacingOccurrences(of: "#", with: "").uppercased()
        self.endHex = endHex.replacingOccurrences(of: "#", with: "").uppercased()
        self.angleDegrees = angleDegrees
    }

    public struct Preset: Identifiable, Sendable, Equatable {
        public let id: String
        public let nameES: String
        public let nameEN: String
        public let gradient: PPTXGradientBackground

        public init(id: String, nameES: String, nameEN: String, gradient: PPTXGradientBackground) {
            self.id = id
            self.nameES = nameES
            self.nameEN = nameEN
            self.gradient = gradient
        }
    }

    public static let curatedPresets: [Preset] = [
        Preset(id: "midnight", nameES: "Azul Ejecutivo", nameEN: "Midnight Executive", gradient: PPTXGradientBackground(startHex: "0F172A", endHex: "1E3A8A", angleDegrees: 135)),
        Preset(id: "royal", nameES: "Índigo Real", nameEN: "Royal Indigo", gradient: PPTXGradientBackground(startHex: "1E1B4B", endHex: "4338CA", angleDegrees: 135)),
        Preset(id: "ocean", nameES: "Océano Profundo", nameEN: "Deep Ocean", gradient: PPTXGradientBackground(startHex: "0F766E", endHex: "0284C7", angleDegrees: 135)),
        Preset(id: "sunset", nameES: "Atardecer Coral", nameEN: "Sunset Coral", gradient: PPTXGradientBackground(startHex: "9A3412", endHex: "EA580C", angleDegrees: 135)),
        Preset(id: "emerald", nameES: "Esmeralda Pizarra", nameEN: "Emerald Slate", gradient: PPTXGradientBackground(startHex: "064E3B", endHex: "0F766E", angleDegrees: 135)),
        Preset(id: "charcoal", nameES: "Grafito Moderno", nameEN: "Modern Charcoal", gradient: PPTXGradientBackground(startHex: "18181B", endHex: "3F3F46", angleDegrees: 135)),
        Preset(id: "pearl", nameES: "Perla Suave", nameEN: "Soft Pearl", gradient: PPTXGradientBackground(startHex: "FFFFFF", endHex: "E2E8F0", angleDegrees: 180)),
        Preset(id: "warm-sand", nameES: "Arena Cálida", nameEN: "Warm Ivory", gradient: PPTXGradientBackground(startHex: "FFFBEB", endHex: "FDE68A", angleDegrees: 135))
    ]
}

public struct PPTXSlideTable: Identifiable, Codable, Sendable, Equatable {
    public let id: String
    public var normRect: CGRect
    public var rows: [[String]]
    public var headerFillHex: String
    public var headerTextHex: String
    public var cellTextHex: String
    public var borderColorHex: String
    public var fontSizePt: Double
    public var fontFamily: String?
    public var opacity: Double
    public var rotationDegrees: Double
    public var isNewlyAdded: Bool

    public init(
        id: String = UUID().uuidString,
        normRect: CGRect = CGRect(x: 0.08, y: 0.28, width: 0.84, height: 0.42),
        rows: [[String]] = [["Header 1", "Header 2", "Header 3"], ["Item A", "120", "45%"], ["Item B", "240", "55%"]],
        headerFillHex: String = "1D4ED8",
        headerTextHex: String = "FFFFFF",
        cellTextHex: String = "18181B",
        borderColorHex: String = "CBD5E1",
        fontSizePt: Double = 13,
        fontFamily: String? = nil,
        opacity: Double = 1.0,
        rotationDegrees: Double = 0,
        isNewlyAdded: Bool = true
    ) {
        self.id = id
        self.normRect = normRect
        self.rows = rows
        self.headerFillHex = headerFillHex
        self.headerTextHex = headerTextHex
        self.cellTextHex = cellTextHex
        self.borderColorHex = borderColorHex
        self.fontSizePt = fontSizePt
        self.fontFamily = fontFamily
        self.opacity = opacity
        self.rotationDegrees = rotationDegrees
        self.isNewlyAdded = isNewlyAdded
    }

    public var rowCount: Int { rows.count }
    public var columnCount: Int { rows.map(\.count).max() ?? 0 }

    public var wordCount: Int {
        rows.flatMap { $0 }.reduce(0) { $0 + PPTXSlideModel.countWords(in: $1) }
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
    public var shapeKind: PPTXShapeKind
    public var borderColorHex: String?
    public var borderWidthPt: Double
    public var cornerRadiusPt: Double
    public var opacity: Double
    public var hasDropShadow: Bool
    public var rotationDegrees: Double
    public var lineSpacingMultiplier: Double
    public var didModifyStyleOrGeometry: Bool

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
        isBulleted: Bool = false,
        shapeKind: PPTXShapeKind = .textBox,
        borderColorHex: String? = nil,
        borderWidthPt: Double = 0,
        cornerRadiusPt: Double = 4,
        opacity: Double = 1.0,
        hasDropShadow: Bool = false,
        rotationDegrees: Double = 0,
        lineSpacingMultiplier: Double = 1.15,
        didModifyStyleOrGeometry: Bool = false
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
        self.shapeKind = shapeKind
        self.borderColorHex = borderColorHex
        self.borderWidthPt = borderWidthPt
        self.cornerRadiusPt = cornerRadiusPt
        self.opacity = opacity
        self.hasDropShadow = hasDropShadow
        self.rotationDegrees = rotationDegrees
        self.lineSpacingMultiplier = lineSpacingMultiplier
        self.didModifyStyleOrGeometry = didModifyStyleOrGeometry
    }
}

public struct PPTXEmbeddedImage: Identifiable, Sendable, Equatable {
    public let id: String
    public var normRect: CGRect
    public var imageData: Data
    public var isNewlyAdded: Bool
    public var rotationDegrees: Double
    public var opacity: Double
    public var cornerRadiusPt: Double
    public var hasDropShadow: Bool
    public var borderColorHex: String?
    public var borderWidthPt: Double

    public init(
        id: String = UUID().uuidString,
        normRect: CGRect,
        imageData: Data,
        isNewlyAdded: Bool = false,
        rotationDegrees: Double = 0,
        opacity: Double = 1.0,
        cornerRadiusPt: Double = 0,
        hasDropShadow: Bool = false,
        borderColorHex: String? = nil,
        borderWidthPt: Double = 0
    ) {
        self.id = id
        self.normRect = normRect
        self.imageData = imageData
        self.isNewlyAdded = isNewlyAdded
        self.rotationDegrees = rotationDegrees
        self.opacity = opacity
        self.cornerRadiusPt = cornerRadiusPt
        self.hasDropShadow = hasDropShadow
        self.borderColorHex = borderColorHex
        self.borderWidthPt = borderWidthPt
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
    public var tables: [PPTXSlideTable]
    public var speakerNotes: String
    public var backgroundColorHex: String?
    public var gradientBackground: PPTXGradientBackground?
    public var didModifyBackground: Bool
    public var transition: PPTXSlideTransition
    public var isHidden: Bool
    public var sectionTitle: String?
    public var deletedShapeIndices: Set<Int>
    public var didModifyZOrder: Bool
    public var isModified: Bool

    public init(
        id: String = UUID().uuidString,
        archivePath: String? = nil,
        notesArchivePath: String? = nil,
        textBoxes: [PPTXTextBox] = [],
        images: [PPTXEmbeddedImage] = [],
        tables: [PPTXSlideTable] = [],
        speakerNotes: String = "",
        backgroundColorHex: String? = nil,
        gradientBackground: PPTXGradientBackground? = nil,
        didModifyBackground: Bool = false,
        transition: PPTXSlideTransition = .none,
        isHidden: Bool = false,
        sectionTitle: String? = nil,
        deletedShapeIndices: Set<Int> = [],
        didModifyZOrder: Bool = false,
        isModified: Bool = false
    ) {
        self.id = id
        self.archivePath = archivePath
        self.notesArchivePath = notesArchivePath
        self.textBoxes = textBoxes
        self.images = images
        self.tables = tables
        self.speakerNotes = speakerNotes
        self.backgroundColorHex = backgroundColorHex
        self.gradientBackground = gradientBackground
        self.didModifyBackground = didModifyBackground
        self.transition = transition
        self.isHidden = isHidden
        self.sectionTitle = sectionTitle
        self.deletedShapeIndices = deletedShapeIndices
        self.didModifyZOrder = didModifyZOrder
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
        var chunks = textBoxes
            .map(\.text)
            .filter { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        for table in tables {
            let tableText = table.rows
                .map { $0.joined(separator: " | ") }
                .joined(separator: "\n")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            if !tableText.isEmpty {
                chunks.append(tableText)
            }
        }
        return chunks.joined(separator: "\n\n")
    }

    public var wordCount: Int {
        textBoxes.reduce(0) { $0 + Self.countWords(in: $1.text) }
            + tables.reduce(0) { $0 + $1.wordCount }
    }

    public var notesWordCount: Int {
        Self.countWords(in: speakerNotes)
    }

    public var hasSpeakerNotes: Bool {
        !speakerNotes.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    public var estimatedSpeakingSeconds: Int {
        let words = wordCount + notesWordCount
        guard words > 0 else { return 0 }
        return max(5, Int(round(Double(words) / 130.0 * 60.0)))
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
    public var showSlideNumbers: Bool
    public var footerText: String
    public var themeMajorFont: String?
    public var themeMinorFont: String?
    public var slideWidthPt: Double

    public init(
        sourceURL: URL,
        aspectRatio: CGFloat = 16.0 / 9.0,
        slides: [PPTXSlideModel] = [],
        deletedSlideArchivePaths: Set<String> = [],
        originalSlideOrder: [String] = [],
        didModifyAspectRatio: Bool = false,
        showSlideNumbers: Bool = false,
        footerText: String = "",
        themeMajorFont: String? = nil,
        themeMinorFont: String? = nil,
        slideWidthPt: Double = 720.0
    ) {
        self.sourceURL = sourceURL
        self.aspectRatio = aspectRatio
        self.slides = slides
        self.deletedSlideArchivePaths = deletedSlideArchivePaths
        self.originalSlideOrder = originalSlideOrder
        self.didModifyAspectRatio = didModifyAspectRatio
        self.showSlideNumbers = showSlideNumbers
        self.footerText = footerText
        self.themeMajorFont = themeMajorFont
        self.themeMinorFont = themeMinorFont
        self.slideWidthPt = slideWidthPt
    }

    public var totalWordCount: Int {
        slides.reduce(0) { $0 + $1.wordCount }
    }

    public var activeSlideCount: Int {
        slides.filter { !$0.isHidden }.count
    }

    public var hiddenSlideCount: Int {
        slides.filter(\.isHidden).count
    }

    public var slidesWithNotesCount: Int {
        slides.filter(\.hasSpeakerNotes).count
    }

    public var totalNotesWordCount: Int {
        slides.reduce(0) { $0 + $1.notesWordCount }
    }

    public var totalTextBoxCount: Int {
        slides.reduce(0) { $0 + $1.textBoxes.filter { !$0.shapeKind.isGeometricShape }.count }
    }

    public var totalShapeCount: Int {
        slides.reduce(0) { $0 + $1.textBoxes.filter { $0.shapeKind.isGeometricShape }.count }
    }

    public var totalTableCount: Int {
        slides.reduce(0) { $0 + $1.tables.count }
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

    public var estimatedSpeakingSeconds: Int {
        let total = totalWordCount + totalNotesWordCount
        guard total > 0 else { return 0 }
        return max(5, Int(round(Double(total) / 130.0 * 60.0)))
    }

    /// Familias tipográficas únicas empleadas en toda la presentación.
    public var usedFontFamilies: [String] {
        var set = Set<String>()
        for slide in slides {
            for box in slide.textBoxes {
                if let f = box.fontFamily?.trimmingCharacters(in: .whitespacesAndNewlines), !f.isEmpty {
                    set.insert(f)
                } else if let themeFont = box.isTitle ? themeMajorFont : themeMinorFont, !themeFont.isEmpty {
                    set.insert(themeFont)
                } else {
                    set.insert("System")
                }
            }
            for table in slide.tables {
                if let f = table.fontFamily?.trimmingCharacters(in: .whitespacesAndNewlines), !f.isEmpty {
                    set.insert(f)
                }
            }
        }
        return set.sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }
    }

    /// Reemplaza una familia de fuente (o todas si `sourceFamily == nil`) en toda la presentación.
    @discardableResult
    public mutating func replaceFont(from sourceFamily: String?, to targetFamily: String) -> Int {
        let normalizedTarget = targetFamily.trimmingCharacters(in: .whitespacesAndNewlines)
        let storedTarget: String? = (normalizedTarget.isEmpty || normalizedTarget.lowercased() == "system" || normalizedTarget.lowercased() == "sistema")
            ? nil
            : normalizedTarget
        let normalizedSource = sourceFamily?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()

        var replacedCount = 0
        for sIdx in slides.indices {
            var slideChanged = false
            for bIdx in slides[sIdx].textBoxes.indices {
                let effective = (slides[sIdx].textBoxes[bIdx].fontFamily
                    ?? (slides[sIdx].textBoxes[bIdx].isTitle ? themeMajorFont : themeMinorFont)
                    ?? "System")
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                    .lowercased()
                if normalizedSource == nil || effective == normalizedSource {
                    if slides[sIdx].textBoxes[bIdx].fontFamily != storedTarget {
                        slides[sIdx].textBoxes[bIdx].fontFamily = storedTarget
                        replacedCount += 1
                        slideChanged = true
                    }
                }
            }
            for tIdx in slides[sIdx].tables.indices {
                let effective = (slides[sIdx].tables[tIdx].fontFamily ?? "System")
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                    .lowercased()
                if normalizedSource == nil || effective == normalizedSource {
                    if slides[sIdx].tables[tIdx].fontFamily != storedTarget {
                        slides[sIdx].tables[tIdx].fontFamily = storedTarget
                        replacedCount += 1
                        slideChanged = true
                    }
                }
            }
            if slideChanged {
                slides[sIdx].isModified = true
            }
        }
        return replacedCount
    }

    public func markdownOutline(slideLabelPrefix: String = "Slide", notesLabel: String = "Speaker Notes") -> String {
        var sections: [String] = []
        for (idx, slide) in slides.enumerated() {
            var lines: [String] = []
            if let section = slide.sectionTitle?.trimmingCharacters(in: .whitespacesAndNewlines), !section.isEmpty {
                lines.append("<!-- Section: \(section) -->")
            }
            let title = slide.summaryTitle.trimmingCharacters(in: .whitespacesAndNewlines)
            let hiddenBadge = slide.isHidden ? " _(Hidden)_" : ""
            if title.isEmpty {
                lines.append("## \(slideLabelPrefix) \(idx + 1)\(hiddenBadge)")
            } else {
                lines.append("## \(slideLabelPrefix) \(idx + 1): \(title)\(hiddenBadge)")
            }

            var skippedFirstTitleLine = false
            for box in slide.textBoxes where box.shapeKind != .horizontalLine {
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

            for table in slide.tables where !table.rows.isEmpty {
                lines.append("")
                let colCount = max(1, table.columnCount)
                let header = table.rows[0]
                lines.append("| " + (0..<colCount).map { $0 < header.count ? header[$0] : "" }.joined(separator: " | ") + " |")
                lines.append("| " + Array(repeating: "---", count: colCount).joined(separator: " | ") + " |")
                for row in table.rows.dropFirst() {
                    lines.append("| " + (0..<colCount).map { $0 < row.count ? row[$0] : "" }.joined(separator: " | ") + " |")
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
    private static let emusPerPoint: Double = 12_700.0

    /// Parsea diapositivas, cuadros de texto, formas, tablas, fuentes de tema, degradados, transiciones, imágenes incrustadas y notas del orador desde un `.pptx`.
    public static func load(from url: URL) throws -> PPTXPresentationModel {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("mfe_pptx_read_\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        try OOXMLArchiveUtility.unzip(archiveURL: url, to: tempDir)

        let (slideWidth, slideHeight, slidePaths) = parsePresentationStructure(in: tempDir)
        let themeInfo = parseThemeInfo(in: tempDir)
        let aspect = slideHeight > 0 ? CGFloat(slideWidth / slideHeight) : (16.0 / 9.0)
        let slideWidthPt = slideWidth > 0 ? (slideWidth / emusPerPoint) : 720.0

        var slides: [PPTXSlideModel] = []
        for path in slidePaths {
            let slideURL = tempDir.appendingPathComponent(path)
            guard FileManager.default.fileExists(atPath: slideURL.path(percentEncoded: false)) else { continue }
            let slide = parseSlide(
                at: slideURL,
                archivePath: path,
                rootDir: tempDir,
                slideWidthEMU: slideWidth,
                slideHeightEMU: slideHeight,
                themeInfo: themeInfo
            )
            slides.append(slide)
        }

        return PPTXPresentationModel(
            sourceURL: url,
            aspectRatio: min(max(aspect, 1.15), 2.2),
            slides: slides,
            originalSlideOrder: slidePaths,
            themeMajorFont: themeInfo.majorFont,
            themeMinorFont: themeInfo.minorFont,
            slideWidthPt: slideWidthPt
        )
    }

    /// Re-escribe los cuadros de texto modificados, formas, tablas, tipografías originales exactas, degradados/fondos, transiciones, estado oculto, imágenes, notas y orden/estructura de diapositivas en el `.pptx`.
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

    // MARK: - Parseo de Tema y Estructura de Presentación

    private struct PPTXThemeInfo {
        var majorFont: String?
        var minorFont: String?
        var colorScheme: [String: String]
        var bgFillStyleColors: [String]
    }

    private struct PPTXPlaceholderStyle {
        var normRect: CGRect?
        var fontFamily: String?
        var fontSizePt: Double?
        var isBold: Bool?
        var isItalic: Bool?
        var textColorHex: String?
        var fillColorHex: String?
        var borderColorHex: String?
        var borderWidthPt: Double?
        var alignment: PPTXTextAlignment?
    }

    private struct PPTXLayoutOrMasterContext {
        var backgroundColorHex: String?
        var gradientBackground: PPTXGradientBackground?
        var placeholdersByKey: [String: PPTXPlaceholderStyle]
        var titleStyle: PPTXPlaceholderStyle?
        var bodyStyle: PPTXPlaceholderStyle?
        var otherStyle: PPTXPlaceholderStyle?
        var colorMap: [String: String]
    }

    private struct PPTXGroupTransform {
        var offX: Double
        var offY: Double
        var scaleX: Double
        var scaleY: Double
        var chOffX: Double
        var chOffY: Double

        func mapRect(x: Double, y: Double, cx: Double, cy: Double) -> (Double, Double, Double, Double) {
            let mappedX = offX + (x - chOffX) * scaleX
            let mappedY = offY + (y - chOffY) * scaleY
            return (mappedX, mappedY, cx * scaleX, cy * scaleY)
        }
    }

    private static func parseThemeInfo(in rootDir: URL) -> PPTXThemeInfo {
        let themeDir = rootDir.appendingPathComponent("ppt/theme")
        let candidateURL = themeDir.appendingPathComponent("theme1.xml")
        let themeURL: URL
        if FileManager.default.fileExists(atPath: candidateURL.path(percentEncoded: false)) {
            themeURL = candidateURL
        } else if let first = (try? FileManager.default.contentsOfDirectory(atPath: themeDir.path(percentEncoded: false)))?
            .filter({ $0.hasSuffix(".xml") })
            .sorted()
            .first {
            themeURL = themeDir.appendingPathComponent(first)
        } else {
            return PPTXThemeInfo(majorFont: nil, minorFont: nil, colorScheme: defaultColorScheme(), bgFillStyleColors: [])
        }

        guard let doc = try? XMLDocument(contentsOf: themeURL, options: []),
              let root = doc.rootElement(),
              let themeElements = OOXMLArchiveUtility.firstChild(of: root, localName: "themeElements") else {
            return PPTXThemeInfo(majorFont: nil, minorFont: nil, colorScheme: defaultColorScheme(), bgFillStyleColors: [])
        }

        var major: String? = nil
        var minor: String? = nil
        if let fontScheme = OOXMLArchiveUtility.firstChild(of: themeElements, localName: "fontScheme") {
            major = OOXMLArchiveUtility.firstChild(of: fontScheme, localName: "majorFont")
                .flatMap { OOXMLArchiveUtility.firstChild(of: $0, localName: "latin") }
                .flatMap { OOXMLArchiveUtility.attributeValue(of: $0, localName: "typeface") }
                .flatMap { trimmedNonThemeFont($0) }

            minor = OOXMLArchiveUtility.firstChild(of: fontScheme, localName: "minorFont")
                .flatMap { OOXMLArchiveUtility.firstChild(of: $0, localName: "latin") }
                .flatMap { OOXMLArchiveUtility.attributeValue(of: $0, localName: "typeface") }
                .flatMap { trimmedNonThemeFont($0) }
        }

        var scheme = defaultColorScheme()
        if let clrScheme = OOXMLArchiveUtility.firstChild(of: themeElements, localName: "clrScheme") {
            let slotNames = ["dk1", "lt1", "dk2", "lt2", "accent1", "accent2", "accent3", "accent4", "accent5", "accent6", "hlink", "folHlink"]
            for slot in slotNames {
                if let el = OOXMLArchiveUtility.firstChild(of: clrScheme, localName: slot),
                   let hex = extractRawRGBHex(from: el) {
                    scheme[slot] = hex
                }
            }
        }
        // Mapear tx1/bg1/tx2/bg2 por defecto si no fueron redefinidos en clrMap
        if scheme["tx1"] == nil { scheme["tx1"] = scheme["dk1"] }
        if scheme["bg1"] == nil { scheme["bg1"] = scheme["lt1"] }
        if scheme["tx2"] == nil { scheme["tx2"] = scheme["dk2"] }
        if scheme["bg2"] == nil { scheme["bg2"] = scheme["lt2"] }

        var bgFillStyleColors: [String] = []
        if let fmtScheme = OOXMLArchiveUtility.firstChild(of: themeElements, localName: "fmtScheme"),
           let bgFillLst = OOXMLArchiveUtility.firstChild(of: fmtScheme, localName: "bgFillStyleLst") {
            for child in (bgFillLst.children ?? []).compactMap({ $0 as? XMLElement }) {
                if let hex = resolveFillColorHex(in: child, colorScheme: scheme) {
                    bgFillStyleColors.append(hex)
                } else {
                    bgFillStyleColors.append(scheme["lt1"] ?? "FFFFFF")
                }
            }
        }

        return PPTXThemeInfo(majorFont: major, minorFont: minor, colorScheme: scheme, bgFillStyleColors: bgFillStyleColors)
    }

    private static func defaultColorScheme() -> [String: String] {
        [
            "dk1": "000000", "lt1": "FFFFFF",
            "dk2": "1F497D", "lt2": "EEECE1",
            "accent1": "4F81BD", "accent2": "C0504D", "accent3": "9BBB59",
            "accent4": "8064A2", "accent5": "4BACC6", "accent6": "F79646",
            "hlink": "0000FF", "folHlink": "800080",
            "tx1": "000000", "bg1": "FFFFFF", "tx2": "1F497D", "bg2": "EEECE1"
        ]
    }

    private static func extractRawRGBHex(from container: XMLElement) -> String? {
        if let srgb = OOXMLArchiveUtility.firstChild(of: container, localName: "srgbClr"),
           let val = OOXMLArchiveUtility.attributeValue(of: srgb, localName: "val"),
           val.count == 6 {
            return val.uppercased()
        }
        if let sys = OOXMLArchiveUtility.firstChild(of: container, localName: "sysClr"),
           let last = OOXMLArchiveUtility.attributeValue(of: sys, localName: "lastClr"),
           last.count == 6 {
            return last.uppercased()
        }
        return nil
    }

    private static func resolveFillColorHex(in element: XMLElement, colorScheme: [String: String]) -> String? {
        let local = element.localName ?? element.name ?? ""
        if local == "solidFill" {
            return resolveColorChildHex(in: element, colorScheme: colorScheme)
        }
        if let solid = OOXMLArchiveUtility.firstChild(of: element, localName: "solidFill") {
            return resolveColorChildHex(in: solid, colorScheme: colorScheme)
        }
        if let grad = (local == "gradFill" ? element : OOXMLArchiveUtility.firstChild(of: element, localName: "gradFill")),
           let gsLst = OOXMLArchiveUtility.firstChild(of: grad, localName: "gsLst"),
           let firstGs = OOXMLArchiveUtility.childElements(of: gsLst, localName: "gs").first {
            return resolveColorChildHex(in: firstGs, colorScheme: colorScheme)
        }
        return nil
    }

    private static func resolveColorChildHex(in parent: XMLElement, colorScheme: [String: String]) -> String? {
        if let srgb = OOXMLArchiveUtility.firstChild(of: parent, localName: "srgbClr"),
           let val = OOXMLArchiveUtility.attributeValue(of: srgb, localName: "val"),
           val.count == 6 {
            return applyColorModifiers(baseHex: val.uppercased(), colorElement: srgb)
        }
        if let schemeClr = OOXMLArchiveUtility.firstChild(of: parent, localName: "schemeClr"),
           let val = OOXMLArchiveUtility.attributeValue(of: schemeClr, localName: "val"),
           let mappedHex = colorScheme[val] ?? colorScheme[val.lowercased()] {
            return applyColorModifiers(baseHex: mappedHex, colorElement: schemeClr)
        }
        if let sysClr = OOXMLArchiveUtility.firstChild(of: parent, localName: "sysClr"),
           let last = OOXMLArchiveUtility.attributeValue(of: sysClr, localName: "lastClr"),
           last.count == 6 {
            return applyColorModifiers(baseHex: last.uppercased(), colorElement: sysClr)
        }
        return nil
    }

    private static func applyColorModifiers(baseHex: String, colorElement: XMLElement) -> String {
        guard let rgb = UInt32(baseHex, radix: 16) else { return baseHex }
        var r = Double((rgb >> 16) & 0xFF) / 255.0
        var g = Double((rgb >> 8) & 0xFF) / 255.0
        var b = Double(rgb & 0xFF) / 255.0

        let lumMod = OOXMLArchiveUtility.firstChild(of: colorElement, localName: "lumMod")
            .flatMap { OOXMLArchiveUtility.attributeValue(of: $0, localName: "val") }
            .flatMap(Double.init).map { $0 / 100_000.0 }
        let lumOff = OOXMLArchiveUtility.firstChild(of: colorElement, localName: "lumOff")
            .flatMap { OOXMLArchiveUtility.attributeValue(of: $0, localName: "val") }
            .flatMap(Double.init).map { $0 / 100_000.0 }
        let tint = OOXMLArchiveUtility.firstChild(of: colorElement, localName: "tint")
            .flatMap { OOXMLArchiveUtility.attributeValue(of: $0, localName: "val") }
            .flatMap(Double.init).map { $0 / 100_000.0 }
        let shade = OOXMLArchiveUtility.firstChild(of: colorElement, localName: "shade")
            .flatMap { OOXMLArchiveUtility.attributeValue(of: $0, localName: "val") }
            .flatMap(Double.init).map { $0 / 100_000.0 }

        if let tint {
            r = r * tint + (1.0 - tint)
            g = g * tint + (1.0 - tint)
            b = b * tint + (1.0 - tint)
        }
        if let shade {
            r *= shade
            g *= shade
            b *= shade
        }
        if lumMod != nil || lumOff != nil {
            let (h, s, l) = rgbToHSL(r: r, g: g, b: b)
            let newL = max(0.0, min(1.0, l * (lumMod ?? 1.0) + (lumOff ?? 0.0)))
            (r, g, b) = hslToRGB(h: h, s: s, l: newL)
        }

        let ri = max(0, min(255, Int((r * 255.0).rounded())))
        let gi = max(0, min(255, Int((g * 255.0).rounded())))
        let bi = max(0, min(255, Int((b * 255.0).rounded())))
        return String(format: "%02X%02X%02X", ri, gi, bi)
    }

    private static func rgbToHSL(r: Double, g: Double, b: Double) -> (Double, Double, Double) {
        let maxC = max(r, g, b)
        let minC = min(r, g, b)
        let l = (maxC + minC) / 2.0
        guard maxC != minC else { return (0, 0, l) }
        let d = maxC - minC
        let s = l > 0.5 ? d / (2.0 - maxC - minC) : d / (maxC + minC)
        let h: Double
        switch maxC {
        case r: h = (g - b) / d + (g < b ? 6 : 0)
        case g: h = (b - r) / d + 2
        default: h = (r - g) / d + 4
        }
        return (h / 6.0, s, l)
    }

    private static func hslToRGB(h: Double, s: Double, l: Double) -> (Double, Double, Double) {
        guard s > 0 else { return (l, l, l) }
        func hue2rgb(_ p: Double, _ q: Double, _ tRaw: Double) -> Double {
            var t = tRaw
            if t < 0 { t += 1 }
            if t > 1 { t -= 1 }
            if t < 1.0 / 6.0 { return p + (q - p) * 6.0 * t }
            if t < 0.5 { return q }
            if t < 2.0 / 3.0 { return p + (q - p) * (2.0 / 3.0 - t) * 6.0 }
            return p
        }
        let q = l < 0.5 ? l * (1.0 + s) : l + s - l * s
        let p = 2.0 * l - q
        return (hue2rgb(p, q, h + 1.0 / 3.0), hue2rgb(p, q, h), hue2rgb(p, q, h - 1.0 / 3.0))
    }

    private static func trimmedNonThemeFont(_ raw: String) -> String? {
        let t = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty, !t.hasPrefix("+") else { return nil }
        return t
    }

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
        slideHeightEMU: Double,
        themeInfo: PPTXThemeInfo
    ) -> PPTXSlideModel {
        let slideFileName = slideURL.lastPathComponent
        let relsURL = slideURL
            .deletingLastPathComponent()
            .appendingPathComponent("_rels/\(slideFileName).rels")

        var relTargetByID: [String: String] = [:]
        var notesArchivePath: String? = nil
        var layoutArchivePath: String? = nil
        if let relsDoc = try? XMLDocument(contentsOf: relsURL, options: []),
           let root = relsDoc.rootElement() {
            for rel in OOXMLArchiveUtility.childElements(of: root, localName: "Relationship") {
                if let id = OOXMLArchiveUtility.attributeValue(of: rel, localName: "Id"),
                   let target = OOXMLArchiveUtility.attributeValue(of: rel, localName: "Target") {
                    let resolved = resolveRelativeOOXMLPath(from: archivePath, target: target)
                    relTargetByID[id] = resolved
                    let type = (OOXMLArchiveUtility.attributeValue(of: rel, localName: "Type") ?? "").lowercased()
                    if type.contains("notesslide") {
                        notesArchivePath = resolved
                    } else if type.contains("slidelayout") {
                        layoutArchivePath = resolved
                    }
                }
            }
        }

        // Cargar herencia de slideLayout -> slideMaster (fondos, mapa de colores y placeholders)
        let layoutCtx = layoutArchivePath.map {
            parseLayoutOrMaster(atArchivePath: $0, rootDir: rootDir, slideWidthEMU: slideWidthEMU, slideHeightEMU: slideHeightEMU, themeInfo: themeInfo)
        }
        var masterArchivePath: String? = nil
        if let layoutPath = layoutArchivePath {
            let layoutURL = rootDir.appendingPathComponent(layoutPath)
            let layoutRelsURL = layoutURL.deletingLastPathComponent().appendingPathComponent("_rels/\(layoutURL.lastPathComponent).rels")
            if let lRelsDoc = try? XMLDocument(contentsOf: layoutRelsURL, options: []),
               let lRoot = lRelsDoc.rootElement() {
                for rel in OOXMLArchiveUtility.childElements(of: lRoot, localName: "Relationship") {
                    let type = (OOXMLArchiveUtility.attributeValue(of: rel, localName: "Type") ?? "").lowercased()
                    if type.contains("slidemaster"),
                       let target = OOXMLArchiveUtility.attributeValue(of: rel, localName: "Target") {
                        masterArchivePath = resolveRelativeOOXMLPath(from: layoutPath, target: target)
                        break
                    }
                }
            }
        }
        let masterCtx = masterArchivePath.map {
            parseLayoutOrMaster(atArchivePath: $0, rootDir: rootDir, slideWidthEMU: slideWidthEMU, slideHeightEMU: slideHeightEMU, themeInfo: themeInfo)
        }

        var effectiveColorScheme = themeInfo.colorScheme
        let activeColorMap = layoutCtx?.colorMap.isEmpty == false ? layoutCtx?.colorMap : masterCtx?.colorMap
        if let activeColorMap {
            for (alias, targetSlot) in activeColorMap {
                if let hex = themeInfo.colorScheme[targetSlot] {
                    effectiveColorScheme[alias] = hex
                }
            }
        }

        var textBoxes: [PPTXTextBox] = []
        var images: [PPTXEmbeddedImage] = []
        var tables: [PPTXSlideTable] = []
        var backgroundColorHex: String? = nil
        var gradientBackground: PPTXGradientBackground? = nil
        var transition: PPTXSlideTransition = .none
        var isHidden = false
        var sectionTitle: String? = nil

        if let doc = try? XMLDocument(contentsOf: slideURL, options: []),
           let root = doc.rootElement() {

            // Estado oculto `<p:sld show="0">`
            if OOXMLArchiveUtility.attributeValue(of: root, localName: "show") == "0" {
                isHidden = true
            }

            // Transición `<p:transition>`
            if let transEl = OOXMLArchiveUtility.firstChild(of: root, localName: "transition") {
                if OOXMLArchiveUtility.firstChild(of: transEl, localName: "fade") != nil {
                    transition = .fade
                } else if OOXMLArchiveUtility.firstChild(of: transEl, localName: "push") != nil {
                    transition = .push
                } else if OOXMLArchiveUtility.firstChild(of: transEl, localName: "zoom") != nil {
                    transition = .zoom
                }
            }

            if let cSld = OOXMLArchiveUtility.firstChild(of: root, localName: "cSld") {
                if let nameAttr = OOXMLArchiveUtility.attributeValue(of: cSld, localName: "name")?
                    .trimmingCharacters(in: .whitespacesAndNewlines),
                   !nameAttr.isEmpty {
                    sectionTitle = nameAttr
                }

                // Fondo sólido o degradado `<p:bg>` (con fallback a slideLayout y slideMaster)
                let slideBg = extractBackground(from: cSld, colorScheme: effectiveColorScheme, bgFillStyleColors: themeInfo.bgFillStyleColors)
                backgroundColorHex = slideBg.solidHex ?? layoutCtx?.backgroundColorHex ?? masterCtx?.backgroundColorHex
                gradientBackground = slideBg.gradient ?? layoutCtx?.gradientBackground ?? masterCtx?.gradientBackground

                if let spTree = OOXMLArchiveUtility.firstChild(of: cSld, localName: "spTree") {
                    var shapeCounter = 0
                    var picCounter = 0
                    var tblCounter = 0

                    func walkShapeTree(_ container: XMLElement, groupTransform: PPTXGroupTransform?) {
                        for child in (container.children ?? []).compactMap({ $0 as? XMLElement }) {
                            let local = child.localName ?? child.name ?? ""
                            switch local {
                            case "sp":
                                let spIdx = shapeCounter
                                shapeCounter += 1
                                if let box = parseShapeElement(
                                    child,
                                    shapeIndex: spIdx,
                                    archivePath: archivePath,
                                    slideWidthEMU: slideWidthEMU,
                                    slideHeightEMU: slideHeightEMU,
                                    themeInfo: themeInfo,
                                    colorScheme: effectiveColorScheme,
                                    layoutCtx: layoutCtx,
                                    masterCtx: masterCtx,
                                    groupTransform: groupTransform
                                ) {
                                    textBoxes.append(box)
                                }

                            case "pic":
                                let pIdx = picCounter
                                picCounter += 1
                                if let img = parsePictureElement(
                                    child,
                                    picIndex: pIdx,
                                    archivePath: archivePath,
                                    rootDir: rootDir,
                                    relTargetByID: relTargetByID,
                                    slideWidthEMU: slideWidthEMU,
                                    slideHeightEMU: slideHeightEMU,
                                    groupTransform: groupTransform
                                ) {
                                    images.append(img)
                                }

                            case "graphicFrame":
                                let tIdx = tblCounter
                                tblCounter += 1
                                if let table = parseGraphicFrameTable(
                                    child,
                                    id: "\(archivePath)-tbl-\(tIdx)",
                                    slideWidthEMU: slideWidthEMU,
                                    slideHeightEMU: slideHeightEMU
                                ) {
                                    tables.append(table)
                                }

                            case "grpSp":
                                let childTransform = composeGroupTransform(groupEl: child, parent: groupTransform)
                                walkShapeTree(child, groupTransform: childTransform)

                            default:
                                break
                            }
                        }
                    }

                    walkShapeTree(spTree, groupTransform: nil)
                }
            }
        } else {
            backgroundColorHex = layoutCtx?.backgroundColorHex ?? masterCtx?.backgroundColorHex
            gradientBackground = layoutCtx?.gradientBackground ?? masterCtx?.gradientBackground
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
            tables: tables,
            speakerNotes: speakerNotes,
            backgroundColorHex: backgroundColorHex,
            gradientBackground: gradientBackground,
            didModifyBackground: false,
            transition: transition,
            isHidden: isHidden,
            sectionTitle: sectionTitle,
            deletedShapeIndices: [],
            didModifyZOrder: false,
            isModified: false
        )
    }

    private static func parseGraphicFrameTable(
        _ gf: XMLElement,
        id: String,
        slideWidthEMU: Double,
        slideHeightEMU: Double
    ) -> PPTXSlideTable? {
        guard let graphic = OOXMLArchiveUtility.firstChild(of: gf, localName: "graphic"),
              let graphicData = OOXMLArchiveUtility.firstChild(of: graphic, localName: "graphicData"),
              let tbl = OOXMLArchiveUtility.firstChild(of: graphicData, localName: "tbl") else {
            return nil
        }

        let trElements = OOXMLArchiveUtility.childElements(of: tbl, localName: "tr")
        guard !trElements.isEmpty else { return nil }

        var rows: [[String]] = []
        var headerFillHex = "1D4ED8"
        var headerTextHex = "FFFFFF"
        var cellTextHex = "18181B"

        for (rIdx, tr) in trElements.enumerated() {
            var rowCells: [String] = []
            for tc in OOXMLArchiveUtility.childElements(of: tr, localName: "tc") {
                if rIdx == 0,
                   let tcPr = OOXMLArchiveUtility.firstChild(of: tc, localName: "tcPr"),
                   let solidFill = OOXMLArchiveUtility.firstChild(of: tcPr, localName: "solidFill"),
                   let srgb = OOXMLArchiveUtility.firstChild(of: solidFill, localName: "srgbClr"),
                   let hex = OOXMLArchiveUtility.attributeValue(of: srgb, localName: "val"),
                   hex.count == 6 {
                    headerFillHex = hex.uppercased()
                }
                var cellTextParts: [String] = []
                if let txBody = OOXMLArchiveUtility.firstChild(of: tc, localName: "txBody") {
                    for p in OOXMLArchiveUtility.childElements(of: txBody, localName: "p") {
                        var line = ""
                        for r in OOXMLArchiveUtility.childElements(of: p, localName: "r") {
                            if let rPr = OOXMLArchiveUtility.firstChild(of: r, localName: "rPr"),
                               let solidFill = OOXMLArchiveUtility.firstChild(of: rPr, localName: "solidFill"),
                               let srgb = OOXMLArchiveUtility.firstChild(of: solidFill, localName: "srgbClr"),
                               let hex = OOXMLArchiveUtility.attributeValue(of: srgb, localName: "val"),
                               hex.count == 6 {
                                if rIdx == 0 {
                                    headerTextHex = hex.uppercased()
                                } else {
                                    cellTextHex = hex.uppercased()
                                }
                            }
                            if let t = OOXMLArchiveUtility.firstChild(of: r, localName: "t")?.stringValue {
                                line += t
                            }
                        }
                        cellTextParts.append(line)
                    }
                }
                rowCells.append(cellTextParts.joined(separator: "\n"))
            }
            if !rowCells.isEmpty {
                rows.append(rowCells)
            }
        }
        guard !rows.isEmpty else { return nil }

        var rect = CGRect(x: 0.08, y: 0.28, width: 0.84, height: 0.42)
        if let xfrm = OOXMLArchiveUtility.firstChild(of: gf, localName: "xfrm"),
           let off = OOXMLArchiveUtility.firstChild(of: xfrm, localName: "off"),
           let ext = OOXMLArchiveUtility.firstChild(of: xfrm, localName: "ext"),
           let x = OOXMLArchiveUtility.attributeValue(of: off, localName: "x").flatMap(Double.init),
           let y = OOXMLArchiveUtility.attributeValue(of: off, localName: "y").flatMap(Double.init),
           let cx = OOXMLArchiveUtility.attributeValue(of: ext, localName: "cx").flatMap(Double.init),
           let cy = OOXMLArchiveUtility.attributeValue(of: ext, localName: "cy").flatMap(Double.init),
           cx > 0, cy > 0 {
            rect = CGRect(
                x: max(0.0, min(0.90, x / slideWidthEMU)),
                y: max(0.0, min(0.90, y / slideHeightEMU)),
                width: max(0.15, min(1.0, cx / slideWidthEMU)),
                height: max(0.12, min(1.0, cy / slideHeightEMU))
            )
        }

        return PPTXSlideTable(
            id: id,
            normRect: rect,
            rows: rows,
            headerFillHex: headerFillHex,
            headerTextHex: headerTextHex,
            cellTextHex: cellTextHex,
            isNewlyAdded: false
        )
    }

    private static func detectIsTextBoxFlag(_ sp: XMLElement) -> Bool {
        guard let nvSpPr = OOXMLArchiveUtility.firstChild(of: sp, localName: "nvSpPr"),
              let cNvSpPr = OOXMLArchiveUtility.firstChild(of: nvSpPr, localName: "cNvSpPr") else {
            return true
        }
        if let txBox = OOXMLArchiveUtility.attributeValue(of: cNvSpPr, localName: "txBox") {
            return txBox == "1" || txBox.lowercased() == "true"
        }
        return OOXMLArchiveUtility.firstChild(of: nvSpPr, localName: "nvPr")
            .flatMap { OOXMLArchiveUtility.firstChild(of: $0, localName: "ph") } != nil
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

    private static func parseNormalizedFrame(
        _ shape: XMLElement,
        slideWidthEMU: Double,
        slideHeightEMU: Double,
        groupTransform: PPTXGroupTransform? = nil
    ) -> CGRect? {
        guard let spPr = OOXMLArchiveUtility.firstChild(of: shape, localName: "spPr"),
              let xfrm = OOXMLArchiveUtility.firstChild(of: spPr, localName: "xfrm"),
              let off = OOXMLArchiveUtility.firstChild(of: xfrm, localName: "off"),
              let ext = OOXMLArchiveUtility.firstChild(of: xfrm, localName: "ext"),
              let rawX = OOXMLArchiveUtility.attributeValue(of: off, localName: "x").flatMap(Double.init),
              let rawY = OOXMLArchiveUtility.attributeValue(of: off, localName: "y").flatMap(Double.init),
              let rawCX = OOXMLArchiveUtility.attributeValue(of: ext, localName: "cx").flatMap(Double.init),
              let rawCY = OOXMLArchiveUtility.attributeValue(of: ext, localName: "cy").flatMap(Double.init),
              rawCX > 0, rawCY > 0 else {
            return nil
        }
        let (x, y, cx, cy) = groupTransform?.mapRect(x: rawX, y: rawY, cx: rawCX, cy: rawCY) ?? (rawX, rawY, rawCX, rawCY)
        return CGRect(
            x: max(0.0, min(0.995, x / slideWidthEMU)),
            y: max(0.0, min(0.995, y / slideHeightEMU)),
            width: max(0.002, min(1.0, cx / slideWidthEMU)),
            height: max(0.002, min(1.0, cy / slideHeightEMU))
        )
    }

    private static func composeGroupTransform(groupEl: XMLElement, parent: PPTXGroupTransform?) -> PPTXGroupTransform? {
        guard let grpSpPr = OOXMLArchiveUtility.firstChild(of: groupEl, localName: "grpSpPr"),
              let xfrm = OOXMLArchiveUtility.firstChild(of: grpSpPr, localName: "xfrm"),
              let off = OOXMLArchiveUtility.firstChild(of: xfrm, localName: "off"),
              let ext = OOXMLArchiveUtility.firstChild(of: xfrm, localName: "ext"),
              let rawOffX = OOXMLArchiveUtility.attributeValue(of: off, localName: "x").flatMap(Double.init),
              let rawOffY = OOXMLArchiveUtility.attributeValue(of: off, localName: "y").flatMap(Double.init),
              let rawExtX = OOXMLArchiveUtility.attributeValue(of: ext, localName: "cx").flatMap(Double.init),
              let rawExtY = OOXMLArchiveUtility.attributeValue(of: ext, localName: "cy").flatMap(Double.init),
              rawExtX > 0, rawExtY > 0 else {
            return parent
        }
        let chOff = OOXMLArchiveUtility.firstChild(of: xfrm, localName: "chOff")
        let chExt = OOXMLArchiveUtility.firstChild(of: xfrm, localName: "chExt")
        let chOffX = chOff.flatMap { OOXMLArchiveUtility.attributeValue(of: $0, localName: "x") }.flatMap(Double.init) ?? rawOffX
        let chOffY = chOff.flatMap { OOXMLArchiveUtility.attributeValue(of: $0, localName: "y") }.flatMap(Double.init) ?? rawOffY
        let chExtX = chExt.flatMap { OOXMLArchiveUtility.attributeValue(of: $0, localName: "cx") }.flatMap(Double.init) ?? rawExtX
        let chExtY = chExt.flatMap { OOXMLArchiveUtility.attributeValue(of: $0, localName: "cy") }.flatMap(Double.init) ?? rawExtY

        let (mappedOffX, mappedOffY, mappedExtX, mappedExtY) = parent?.mapRect(x: rawOffX, y: rawOffY, cx: rawExtX, cy: rawExtY)
            ?? (rawOffX, rawOffY, rawExtX, rawExtY)
        return PPTXGroupTransform(
            offX: mappedOffX,
            offY: mappedOffY,
            scaleX: chExtX > 0 ? (mappedExtX / chExtX) : 1.0,
            scaleY: chExtY > 0 ? (mappedExtY / chExtY) : 1.0,
            chOffX: chOffX,
            chOffY: chOffY
        )
    }

    private static func placeholderKey(for shape: XMLElement) -> (type: String, idx: String?)? {
        guard let nvSpPr = OOXMLArchiveUtility.firstChild(of: shape, localName: "nvSpPr"),
              let nvPr = OOXMLArchiveUtility.firstChild(of: nvSpPr, localName: "nvPr"),
              let ph = OOXMLArchiveUtility.firstChild(of: nvPr, localName: "ph") else {
            return nil
        }
        let type = (OOXMLArchiveUtility.attributeValue(of: ph, localName: "type") ?? "body").lowercased()
        let idx = OOXMLArchiveUtility.attributeValue(of: ph, localName: "idx")
        return (type, idx)
    }

    private static func extractBackground(
        from cSld: XMLElement,
        colorScheme: [String: String],
        bgFillStyleColors: [String]
    ) -> (solidHex: String?, gradient: PPTXGradientBackground?) {
        guard let bg = OOXMLArchiveUtility.firstChild(of: cSld, localName: "bg") else {
            return (nil, nil)
        }
        if let bgPr = OOXMLArchiveUtility.firstChild(of: bg, localName: "bgPr") {
            if let solidFill = OOXMLArchiveUtility.firstChild(of: bgPr, localName: "solidFill"),
               let hex = resolveColorChildHex(in: solidFill, colorScheme: colorScheme) {
                return (hex, nil)
            }
            if let gradFill = OOXMLArchiveUtility.firstChild(of: bgPr, localName: "gradFill"),
               let gsLst = OOXMLArchiveUtility.firstChild(of: gradFill, localName: "gsLst") {
                let stops = OOXMLArchiveUtility.childElements(of: gsLst, localName: "gs")
                let stopHexes: [String] = stops.compactMap { resolveColorChildHex(in: $0, colorScheme: colorScheme) }
                if let first = stopHexes.first, let last = stopHexes.last {
                    var angle = 135.0
                    if let lin = OOXMLArchiveUtility.firstChild(of: gradFill, localName: "lin"),
                       let angStr = OOXMLArchiveUtility.attributeValue(of: lin, localName: "ang"),
                       let angVal = Double(angStr) {
                        angle = angVal / 60_000.0
                    }
                    return (nil, PPTXGradientBackground(startHex: first, endHex: last, angleDegrees: angle))
                }
            }
        }
        if let bgRef = OOXMLArchiveUtility.firstChild(of: bg, localName: "bgRef") {
            if let directHex = resolveColorChildHex(in: bgRef, colorScheme: colorScheme) {
                return (directHex, nil)
            }
            if let idxStr = OOXMLArchiveUtility.attributeValue(of: bgRef, localName: "idx"),
               let idx = Int(idxStr), idx >= 1001 {
                let styleIdx = idx - 1001
                if bgFillStyleColors.indices.contains(styleIdx) {
                    return (bgFillStyleColors[styleIdx], nil)
                }
            }
        }
        return (nil, nil)
    }

    private static func parseLayoutOrMaster(
        atArchivePath path: String,
        rootDir: URL,
        slideWidthEMU: Double,
        slideHeightEMU: Double,
        themeInfo: PPTXThemeInfo
    ) -> PPTXLayoutOrMasterContext {
        let url = rootDir.appendingPathComponent(path)
        var ctx = PPTXLayoutOrMasterContext(
            backgroundColorHex: nil,
            gradientBackground: nil,
            placeholdersByKey: [:],
            titleStyle: nil,
            bodyStyle: nil,
            otherStyle: nil,
            colorMap: [:]
        )
        guard let doc = try? XMLDocument(contentsOf: url, options: []),
              let root = doc.rootElement() else {
            return ctx
        }

        if let clrMap = OOXMLArchiveUtility.firstChild(of: root, localName: "clrMap")
            ?? OOXMLArchiveUtility.firstChild(of: root, localName: "clrMapOvr")
            .flatMap({ OOXMLArchiveUtility.firstChild(of: $0, localName: "overrideClrMapping") }) {
            for attrName in ["bg1", "tx1", "bg2", "tx2", "accent1", "accent2", "accent3", "accent4", "accent5", "accent6", "hlink", "folHlink"] {
                if let val = OOXMLArchiveUtility.attributeValue(of: clrMap, localName: attrName) {
                    ctx.colorMap[attrName] = val
                }
            }
        }

        var localScheme = themeInfo.colorScheme
        for (alias, target) in ctx.colorMap {
            if let hex = themeInfo.colorScheme[target] {
                localScheme[alias] = hex
            }
        }

        if let cSld = OOXMLArchiveUtility.firstChild(of: root, localName: "cSld") {
            let bg = extractBackground(from: cSld, colorScheme: localScheme, bgFillStyleColors: themeInfo.bgFillStyleColors)
            ctx.backgroundColorHex = bg.solidHex
            ctx.gradientBackground = bg.gradient

            if let spTree = OOXMLArchiveUtility.firstChild(of: cSld, localName: "spTree") {
                for sp in OOXMLArchiveUtility.childElements(of: spTree, localName: "sp") {
                    guard let ph = placeholderKey(for: sp) else { continue }
                    let phStyle = extractPlaceholderStyle(from: sp, slideWidthEMU: slideWidthEMU, slideHeightEMU: slideHeightEMU, themeInfo: themeInfo, colorScheme: localScheme)
                    if let idx = ph.idx {
                        ctx.placeholdersByKey["\(ph.type)#\(idx)"] = phStyle
                    }
                    if ctx.placeholdersByKey[ph.type] == nil {
                        ctx.placeholdersByKey[ph.type] = phStyle
                    }
                }
            }
        }

        if let txStyles = OOXMLArchiveUtility.firstChild(of: root, localName: "txStyles") {
            if let titleEl = OOXMLArchiveUtility.firstChild(of: txStyles, localName: "titleStyle") {
                ctx.titleStyle = extractListStyle(from: titleEl, themeInfo: themeInfo, colorScheme: localScheme)
            }
            if let bodyEl = OOXMLArchiveUtility.firstChild(of: txStyles, localName: "bodyStyle") {
                ctx.bodyStyle = extractListStyle(from: bodyEl, themeInfo: themeInfo, colorScheme: localScheme)
            }
            if let otherEl = OOXMLArchiveUtility.firstChild(of: txStyles, localName: "otherStyle") {
                ctx.otherStyle = extractListStyle(from: otherEl, themeInfo: themeInfo, colorScheme: localScheme)
            }
        }

        return ctx
    }

    private static func extractListStyle(
        from listStyleEl: XMLElement,
        themeInfo: PPTXThemeInfo,
        colorScheme: [String: String]
    ) -> PPTXPlaceholderStyle {
        var style = PPTXPlaceholderStyle()
        let lvl1 = OOXMLArchiveUtility.firstChild(of: listStyleEl, localName: "lvl1pPr")
        if let lvl1 {
            if let algn = OOXMLArchiveUtility.attributeValue(of: lvl1, localName: "algn") {
                style.alignment = (algn == "ctr") ? .center : (algn == "r" ? .trailing : .leading)
            }
            if let defRPr = OOXMLArchiveUtility.firstChild(of: lvl1, localName: "defRPr") {
                applyRunProperties(defRPr, to: &style, themeInfo: themeInfo, colorScheme: colorScheme)
            }
        }
        return style
    }

    private static func applyRunProperties(
        _ rPr: XMLElement,
        to style: inout PPTXPlaceholderStyle,
        themeInfo: PPTXThemeInfo,
        colorScheme: [String: String]
    ) {
        if style.fontSizePt == nil,
           let szStr = OOXMLArchiveUtility.attributeValue(of: rPr, localName: "sz"),
           let sz = Double(szStr), sz > 0 {
            style.fontSizePt = sz / 100.0
        }
        if style.isBold == nil, let bAttr = OOXMLArchiveUtility.attributeValue(of: rPr, localName: "b") {
            style.isBold = (bAttr == "1" || bAttr.lowercased() == "true")
        }
        if style.isItalic == nil, let iAttr = OOXMLArchiveUtility.attributeValue(of: rPr, localName: "i") {
            style.isItalic = (iAttr == "1" || iAttr.lowercased() == "true")
        }
        if style.textColorHex == nil,
           let solid = OOXMLArchiveUtility.firstChild(of: rPr, localName: "solidFill"),
           let hex = resolveColorChildHex(in: solid, colorScheme: colorScheme) {
            style.textColorHex = hex
        }
        if style.fontFamily == nil,
           let latin = OOXMLArchiveUtility.firstChild(of: rPr, localName: "latin"),
           let tf = OOXMLArchiveUtility.attributeValue(of: latin, localName: "typeface") {
            let trimmed = tf.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed == "+mj-lt" {
                style.fontFamily = themeInfo.majorFont
            } else if trimmed == "+mn-lt" {
                style.fontFamily = themeInfo.minorFont
            } else if !trimmed.isEmpty && !trimmed.hasPrefix("+") {
                style.fontFamily = trimmed
            }
        }
    }

    private static func extractPlaceholderStyle(
        from sp: XMLElement,
        slideWidthEMU: Double,
        slideHeightEMU: Double,
        themeInfo: PPTXThemeInfo,
        colorScheme: [String: String]
    ) -> PPTXPlaceholderStyle {
        var style = PPTXPlaceholderStyle()
        style.normRect = parseNormalizedFrame(sp, slideWidthEMU: slideWidthEMU, slideHeightEMU: slideHeightEMU)
        if let spPr = OOXMLArchiveUtility.firstChild(of: sp, localName: "spPr") {
            if let solid = OOXMLArchiveUtility.firstChild(of: spPr, localName: "solidFill") {
                style.fillColorHex = resolveColorChildHex(in: solid, colorScheme: colorScheme)
            }
            if let ln = OOXMLArchiveUtility.firstChild(of: spPr, localName: "ln") {
                if let wStr = OOXMLArchiveUtility.attributeValue(of: ln, localName: "w"),
                   let wEMU = Double(wStr), wEMU > 0 {
                    style.borderWidthPt = max(0.5, min(12.0, wEMU / emusPerPoint))
                }
                if let lnFill = OOXMLArchiveUtility.firstChild(of: ln, localName: "solidFill") {
                    style.borderColorHex = resolveColorChildHex(in: lnFill, colorScheme: colorScheme)
                }
            }
        }
        if let txBody = OOXMLArchiveUtility.firstChild(of: sp, localName: "txBody") {
            if let lstStyle = OOXMLArchiveUtility.firstChild(of: txBody, localName: "lstStyle") {
                let ls = extractListStyle(from: lstStyle, themeInfo: themeInfo, colorScheme: colorScheme)
                style.fontFamily = ls.fontFamily
                style.fontSizePt = ls.fontSizePt
                style.isBold = ls.isBold
                style.isItalic = ls.isItalic
                style.textColorHex = ls.textColorHex
                style.alignment = ls.alignment
            }
            if let firstP = OOXMLArchiveUtility.firstChild(of: txBody, localName: "p"),
               let pPr = OOXMLArchiveUtility.firstChild(of: firstP, localName: "pPr") {
                if style.alignment == nil, let algn = OOXMLArchiveUtility.attributeValue(of: pPr, localName: "algn") {
                    style.alignment = (algn == "ctr") ? .center : (algn == "r" ? .trailing : .leading)
                }
                if let defRPr = OOXMLArchiveUtility.firstChild(of: pPr, localName: "defRPr") {
                    applyRunProperties(defRPr, to: &style, themeInfo: themeInfo, colorScheme: colorScheme)
                }
            }
        }
        return style
    }

    private static func parseShapeElement(
        _ sp: XMLElement,
        shapeIndex: Int,
        archivePath: String,
        slideWidthEMU: Double,
        slideHeightEMU: Double,
        themeInfo: PPTXThemeInfo,
        colorScheme: [String: String],
        layoutCtx: PPTXLayoutOrMasterContext?,
        masterCtx: PPTXLayoutOrMasterContext?,
        groupTransform: PPTXGroupTransform?
    ) -> PPTXTextBox? {
        let isTxBoxFlag = detectIsTextBoxFlag(sp)
        let spPr = OOXMLArchiveUtility.firstChild(of: sp, localName: "spPr")
        let prstName = spPr
            .flatMap { OOXMLArchiveUtility.firstChild(of: $0, localName: "prstGeom") }
            .flatMap { OOXMLArchiveUtility.attributeValue(of: $0, localName: "prst") }
        let detectedShapeKind = PPTXShapeKind.from(ooxmlPreset: prstName, isTextBoxFlag: isTxBoxFlag)

        let txBody = OOXMLArchiveUtility.firstChild(of: sp, localName: "txBody")
        if txBody == nil && !detectedShapeKind.isGeometricShape { return nil }

        let ph = placeholderKey(for: sp)
        let isTitle = detectIsTitlePlaceholder(sp)

        func lookupInheritedPlaceholder() -> PPTXPlaceholderStyle {
            var merged = PPTXPlaceholderStyle()
            let keyWithIdx = ph.flatMap { p in p.idx.map { "\(p.type)#\($0)" } }
            let keyType = ph?.type
            let candidates: [PPTXPlaceholderStyle?] = [
                keyWithIdx.flatMap { layoutCtx?.placeholdersByKey[$0] },
                keyType.flatMap { layoutCtx?.placeholdersByKey[$0] },
                keyWithIdx.flatMap { masterCtx?.placeholdersByKey[$0] },
                keyType.flatMap { masterCtx?.placeholdersByKey[$0] },
                isTitle ? masterCtx?.titleStyle : (ph != nil ? masterCtx?.bodyStyle : masterCtx?.otherStyle)
            ]
            for cand in candidates.compactMap({ $0 }) {
                if merged.normRect == nil { merged.normRect = cand.normRect }
                if merged.fontFamily == nil { merged.fontFamily = cand.fontFamily }
                if merged.fontSizePt == nil { merged.fontSizePt = cand.fontSizePt }
                if merged.isBold == nil { merged.isBold = cand.isBold }
                if merged.isItalic == nil { merged.isItalic = cand.isItalic }
                if merged.textColorHex == nil { merged.textColorHex = cand.textColorHex }
                if merged.fillColorHex == nil { merged.fillColorHex = cand.fillColorHex }
                if merged.borderColorHex == nil { merged.borderColorHex = cand.borderColorHex }
                if merged.borderWidthPt == nil { merged.borderWidthPt = cand.borderWidthPt }
                if merged.alignment == nil { merged.alignment = cand.alignment }
            }
            return merged
        }
        let inherited = lookupInheritedPlaceholder()

        var lines: [String] = []
        var detectedFontFamily: String? = nil
        var detectedSize: Double? = nil
        var explicitBold: Bool? = nil
        var detectedItalic = false
        var detectedUnderline = false
        var detectedStrike = false
        var detectedColor: String? = nil
        var detectedAlign: PPTXTextAlignment? = nil
        var detectedBullet = false

        var detectedFill: String? = nil
        var explicitNoFill = false
        var detectedOpacity: Double = 1.0
        var detectedBorderColor: String? = nil
        var detectedBorderWidthPt: Double = 0
        var detectedShadow = false
        var detectedRotation: Double = 0

        if let spPr {
            if let xfrm = OOXMLArchiveUtility.firstChild(of: spPr, localName: "xfrm"),
               let rotStr = OOXMLArchiveUtility.attributeValue(of: xfrm, localName: "rot"),
               let rotVal = Double(rotStr) {
                detectedRotation = rotVal / 60_000.0
            }
            if OOXMLArchiveUtility.firstChild(of: spPr, localName: "noFill") != nil {
                explicitNoFill = true
            } else if let solidFill = OOXMLArchiveUtility.firstChild(of: spPr, localName: "solidFill") {
                detectedFill = resolveColorChildHex(in: solidFill, colorScheme: colorScheme)
                if let colorNode = OOXMLArchiveUtility.firstChild(of: solidFill, localName: "srgbClr")
                    ?? OOXMLArchiveUtility.firstChild(of: solidFill, localName: "schemeClr"),
                   let alphaEl = OOXMLArchiveUtility.firstChild(of: colorNode, localName: "alpha"),
                   let alphaStr = OOXMLArchiveUtility.attributeValue(of: alphaEl, localName: "val"),
                   let alphaVal = Double(alphaStr) {
                    detectedOpacity = max(0.1, min(1.0, alphaVal / 100_000.0))
                }
            }
            if let ln = OOXMLArchiveUtility.firstChild(of: spPr, localName: "ln"),
               OOXMLArchiveUtility.firstChild(of: ln, localName: "noFill") == nil {
                if let wStr = OOXMLArchiveUtility.attributeValue(of: ln, localName: "w"),
                   let wEMU = Double(wStr), wEMU > 0 {
                    detectedBorderWidthPt = max(0.5, min(12.0, wEMU / emusPerPoint))
                }
                if let lnFill = OOXMLArchiveUtility.firstChild(of: ln, localName: "solidFill"),
                   let hex = resolveColorChildHex(in: lnFill, colorScheme: colorScheme) {
                    detectedBorderColor = hex
                    if detectedBorderWidthPt == 0 {
                        detectedBorderWidthPt = 1.5
                    }
                }
            }
            if let effectLst = OOXMLArchiveUtility.firstChild(of: spPr, localName: "effectLst"),
               OOXMLArchiveUtility.firstChild(of: effectLst, localName: "outerShdw") != nil {
                detectedShadow = true
            }
        }

        if let txBody {
            var lstStyleProps = PPTXPlaceholderStyle()
            if let lstStyle = OOXMLArchiveUtility.firstChild(of: txBody, localName: "lstStyle") {
                lstStyleProps = extractListStyle(from: lstStyle, themeInfo: themeInfo, colorScheme: colorScheme)
            }

            let paragraphs = OOXMLArchiveUtility.childElements(of: txBody, localName: "p")
            for pEl in paragraphs {
                var pDefStyle = PPTXPlaceholderStyle()
                if let pPr = OOXMLArchiveUtility.firstChild(of: pEl, localName: "pPr") {
                    if detectedAlign == nil, let algn = OOXMLArchiveUtility.attributeValue(of: pPr, localName: "algn") {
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
                    if let defRPr = OOXMLArchiveUtility.firstChild(of: pPr, localName: "defRPr") {
                        applyRunProperties(defRPr, to: &pDefStyle, themeInfo: themeInfo, colorScheme: colorScheme)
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
                            if explicitBold == nil, let bAttr = OOXMLArchiveUtility.attributeValue(of: rPr, localName: "b") {
                                explicitBold = (bAttr == "1" || bAttr.lowercased() == "true")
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
                               let hex = resolveColorChildHex(in: solidFill, colorScheme: colorScheme) {
                                detectedColor = hex
                            }
                            if detectedFontFamily == nil,
                               let latin = OOXMLArchiveUtility.firstChild(of: rPr, localName: "latin"),
                               let typeface = OOXMLArchiveUtility.attributeValue(of: latin, localName: "typeface") {
                                let trimmed = typeface.trimmingCharacters(in: .whitespacesAndNewlines)
                                if trimmed == "+mj-lt" {
                                    detectedFontFamily = themeInfo.majorFont
                                } else if trimmed == "+mn-lt" {
                                    detectedFontFamily = themeInfo.minorFont
                                } else if !trimmed.isEmpty && !trimmed.hasPrefix("+") {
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
                // Aplicar defRPr / lstStyle del párrafo si el run no especificó propiedades
                if detectedSize == nil { detectedSize = pDefStyle.fontSizePt ?? lstStyleProps.fontSizePt }
                if explicitBold == nil { explicitBold = pDefStyle.isBold ?? lstStyleProps.isBold }
                if !detectedItalic, let pIt = pDefStyle.isItalic ?? lstStyleProps.isItalic { detectedItalic = pIt }
                if detectedColor == nil { detectedColor = pDefStyle.textColorHex ?? lstStyleProps.textColorHex }
                if detectedFontFamily == nil { detectedFontFamily = pDefStyle.fontFamily ?? lstStyleProps.fontFamily }
                if detectedAlign == nil { detectedAlign = lstStyleProps.alignment }
                lines.append(lineText)
            }
        }

        let fullText = lines.joined(separator: "\n")
        let rect = parseNormalizedFrame(sp, slideWidthEMU: slideWidthEMU, slideHeightEMU: slideHeightEMU, groupTransform: groupTransform)
            ?? inherited.normRect
            ?? (isTitle
                ? CGRect(x: 0.07, y: 0.08, width: 0.86, height: 0.18)
                : CGRect(x: 0.07, y: 0.28, width: 0.86, height: 0.24))

        let effectiveFill = explicitNoFill ? nil : (detectedFill ?? inherited.fillColorHex)
        let effectiveBorderColor = detectedBorderColor ?? inherited.borderColorHex
        let effectiveBorderWidth = detectedBorderWidthPt > 0 ? detectedBorderWidthPt : (inherited.borderWidthPt ?? 0)

        let hasContent = !fullText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            || isTitle
            || (detectedShapeKind.isGeometricShape && (effectiveFill != nil || effectiveBorderColor != nil || detectedShapeKind == .horizontalLine))

        guard hasContent else { return nil }

        let resolvedShapeKind: PPTXShapeKind = (detectedShapeKind == .rectangle && effectiveFill == nil && effectiveBorderColor == nil)
            ? .textBox
            : detectedShapeKind
        let cornerRadius: Double = resolvedShapeKind == .roundedRectangle ? 14 : 4

        let finalBold = explicitBold ?? inherited.isBold ?? isTitle
        let finalItalic = detectedItalic || (inherited.isItalic ?? false)
        let finalFontFamily = detectedFontFamily ?? inherited.fontFamily ?? (isTitle ? themeInfo.majorFont : themeInfo.minorFont)
        let finalSize = detectedSize ?? inherited.fontSizePt ?? (isTitle ? 32 : 18)
        let finalTextColor = detectedColor ?? inherited.textColorHex
        let finalAlign = detectedAlign ?? inherited.alignment ?? .leading

        return PPTXTextBox(
            id: "\(archivePath)-sp-\(shapeIndex)",
            shapeIndex: shapeIndex,
            isTitle: isTitle,
            normRect: rect,
            text: fullText,
            fontFamily: finalFontFamily,
            fontSizePt: finalSize,
            isBold: finalBold,
            isItalic: finalItalic,
            isUnderline: detectedUnderline,
            isStrikethrough: detectedStrike,
            textColorHex: finalTextColor,
            fillColorHex: effectiveFill,
            didModifyFill: false,
            alignment: finalAlign,
            isBulleted: detectedBullet,
            shapeKind: resolvedShapeKind,
            borderColorHex: effectiveBorderColor,
            borderWidthPt: effectiveBorderWidth,
            cornerRadiusPt: cornerRadius,
            opacity: detectedOpacity,
            hasDropShadow: detectedShadow,
            rotationDegrees: detectedRotation,
            didModifyStyleOrGeometry: false
        )
    }

    private static func parsePictureElement(
        _ pic: XMLElement,
        picIndex: Int,
        archivePath: String,
        rootDir: URL,
        relTargetByID: [String: String],
        slideWidthEMU: Double,
        slideHeightEMU: Double,
        groupTransform: PPTXGroupTransform?
    ) -> PPTXEmbeddedImage? {
        guard let blipFill = OOXMLArchiveUtility.firstChild(of: pic, localName: "blipFill"),
              let blip = OOXMLArchiveUtility.firstChild(of: blipFill, localName: "blip"),
              let embedID = OOXMLArchiveUtility.attributeValue(of: blip, localName: "embed"),
              let mediaRelPath = relTargetByID[embedID] else { return nil }
        let mediaURL = rootDir.appendingPathComponent(mediaRelPath)
        guard let imgData = try? Data(contentsOf: mediaURL) else { return nil }
        let rect = parseNormalizedFrame(pic, slideWidthEMU: slideWidthEMU, slideHeightEMU: slideHeightEMU, groupTransform: groupTransform)
            ?? CGRect(x: 0.55, y: 0.24, width: 0.36, height: 0.50)
        var rot: Double = 0
        if let spPr = OOXMLArchiveUtility.firstChild(of: pic, localName: "spPr"),
           let xfrm = OOXMLArchiveUtility.firstChild(of: spPr, localName: "xfrm"),
           let rotStr = OOXMLArchiveUtility.attributeValue(of: xfrm, localName: "rot"),
           let rotVal = Double(rotStr) {
            rot = rotVal / 60_000.0
        }
        return PPTXEmbeddedImage(
            id: "\(archivePath)-pic-\(picIndex)",
            normRect: rect,
            imageData: imgData,
            isNewlyAdded: false,
            rotationDegrees: rot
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

    // MARK: - Re-escritura Segura de Diapositivas, Formas, Tablas, Fondos, Imágenes y Notas (.pptx)

    private static func normalizeHex(_ raw: String?) -> String? {
        guard var hex = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !hex.isEmpty else { return nil }
        if hex.hasPrefix("#") { hex.removeFirst() }
        if hex.count == 8 { hex = String(hex.suffix(6)) }
        guard hex.count == 6, UInt32(hex, radix: 16) != nil else { return nil }
        return hex.uppercased()
    }

    private static func buildBackgroundXML(solidHex: String?, gradient: PPTXGradientBackground?) -> String? {
        if let grad = gradient,
           let start = normalizeHex(grad.startHex),
           let end = normalizeHex(grad.endHex) {
            let ang = Int(round(grad.angleDegrees * 60_000.0))
            return """
            <p:bg xmlns:p="http://schemas.openxmlformats.org/presentationml/2006/main" xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main">
              <p:bgPr>
                <a:gradFill>
                  <a:gsLst>
                    <a:gs pos="0"><a:srgbClr val="\(start)"/></a:gs>
                    <a:gs pos="100000"><a:srgbClr val="\(end)"/></a:gs>
                  </a:gsLst>
                  <a:lin ang="\(ang)" scaled="1"/>
                </a:gradFill>
                <a:effectLst/>
              </p:bgPr>
            </p:bg>
            """
        }
        if let hex = normalizeHex(solidHex) {
            return """
            <p:bg xmlns:p="http://schemas.openxmlformats.org/presentationml/2006/main" xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main">
              <p:bgPr>
                <a:solidFill><a:srgbClr val="\(hex)"/></a:solidFill>
                <a:effectLst/>
              </p:bgPr>
            </p:bg>
            """
        }
        return nil
    }

    private static func buildTransitionXML(for transition: PPTXSlideTransition) -> String? {
        guard let tag = transition.ooxmlElementName else { return nil }
        return """
        <p:transition xmlns:p="http://schemas.openxmlformats.org/presentationml/2006/main" spd="med">
          <p:\(tag)/>
        </p:transition>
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
        // Preservar SIEMPRE el nombre exacto de familia tipográfica original en `<a:latin typeface="..."/>`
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

    private static func buildShapeFillAndLineXML(for box: PPTXTextBox) -> String {
        let fillXML: String
        if let hex = normalizeHex(box.fillColorHex) {
            let alphaVal = Int(round(max(0.05, min(1.0, box.opacity)) * 100_000.0))
            let alphaTag = box.opacity < 0.995 ? "<a:alpha val=\"\(alphaVal)\"/>" : ""
            fillXML = "<a:solidFill><a:srgbClr val=\"\(hex)\">\(alphaTag)</a:srgbClr></a:solidFill>"
        } else {
            fillXML = "<a:noFill/>"
        }

        let lineXML: String
        if let borderHex = normalizeHex(box.borderColorHex), box.borderWidthPt > 0 {
            let wEMU = Int(round(max(0.5, box.borderWidthPt) * emusPerPoint))
            lineXML = "<a:ln w=\"\(wEMU)\"><a:solidFill><a:srgbClr val=\"\(borderHex)\"/></a:solidFill></a:ln>"
        } else if box.shapeKind == .horizontalLine {
            let lineHex = normalizeHex(box.borderColorHex) ?? normalizeHex(box.fillColorHex) ?? "64748B"
            let wEMU = Int(round(max(2.0, box.borderWidthPt) * emusPerPoint))
            lineXML = "<a:ln w=\"\(wEMU)\"><a:solidFill><a:srgbClr val=\"\(lineHex)\"/></a:solidFill></a:ln>"
        } else {
            lineXML = ""
        }

        let shadowXML: String
        if box.hasDropShadow {
            shadowXML = """
            <a:effectLst>
              <a:outerShdw blurRad="50800" dist="38100" dir="2700000"><a:srgbClr val="000000"><a:alpha val="35000"/></a:srgbClr></a:outerShdw>
            </a:effectLst>
            """
        } else {
            shadowXML = ""
        }

        return "\(fillXML)\n\(lineXML)\n\(shadowXML)"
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
        let rotAttr = abs(box.rotationDegrees) > 0.05
            ? " rot=\"\(Int(round(box.rotationDegrees * 60_000.0)))\""
            : ""
        let txBoxAttr = box.shapeKind == .textBox ? " txBox=\"1\"" : ""
        let preset = box.shapeKind.ooxmlPreset
        let styleXML = buildShapeFillAndLineXML(for: box)
        let txBody = buildTxBodyXML(for: box)
        return """
        <p:sp xmlns:p="http://schemas.openxmlformats.org/presentationml/2006/main" xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main">
          <p:nvSpPr>
            <p:cNvPr id="\(shapeID)" name="Shape \(shapeID)"/>
            <p:cNvSpPr\(txBoxAttr)/>
            <p:nvPr/>
          </p:nvSpPr>
          <p:spPr>
            <a:xfrm\(rotAttr)><a:off x="\(x)" y="\(y)"/><a:ext cx="\(cx)" cy="\(cy)"/></a:xfrm>
            <a:prstGeom prst="\(preset)"><a:avLst/></a:prstGeom>
            \(styleXML)
          </p:spPr>
          \(txBody)
        </p:sp>
        """
    }

    private static func buildTableGraphicFrameXML(
        for table: PPTXSlideTable,
        shapeID: Int,
        slideWidthEMU: Double,
        slideHeightEMU: Double
    ) -> String {
        let x = Int(round(table.normRect.origin.x * slideWidthEMU))
        let y = Int(round(table.normRect.origin.y * slideHeightEMU))
        let cx = max(600_000, Int(round(table.normRect.size.width * slideWidthEMU)))
        let cy = max(400_000, Int(round(table.normRect.size.height * slideHeightEMU)))

        let colCount = max(1, table.columnCount)
        let rowCount = max(1, table.rowCount)
        let colW = max(200_000, cx / colCount)
        let rowH = max(180_000, cy / rowCount)

        let gridCols = (0..<colCount).map { _ in "<a:gridCol w=\"\(colW)\"/>" }.joined()
        let headerFill = normalizeHex(table.headerFillHex) ?? "1D4ED8"
        let headerText = normalizeHex(table.headerTextHex) ?? "FFFFFF"
        let cellText = normalizeHex(table.cellTextHex) ?? "18181B"
        let szHundredths = Int(round(max(8, min(48, table.fontSizePt)) * 100.0))
        let fontXML: String
        if let fam = table.fontFamily?.trimmingCharacters(in: .whitespacesAndNewlines),
           !fam.isEmpty, fam.lowercased() != "system", fam.lowercased() != "sistema" {
            let esc = OOXMLArchiveUtility.xmlEscape(fam)
            fontXML = "<a:latin typeface=\"\(esc)\"/><a:cs typeface=\"\(esc)\"/>"
        } else {
            fontXML = ""
        }

        let rowsXML = table.rows.enumerated().map { rIdx, row in
            let isHeader = (rIdx == 0)
            let fillHex = isHeader ? headerFill : (rIdx % 2 == 0 ? "F8FAFC" : "FFFFFF")
            let textHex = isHeader ? headerText : cellText
            let bAttr = isHeader ? " b=\"1\"" : " b=\"0\""
            let cellsXML = (0..<colCount).map { cIdx in
                let raw = cIdx < row.count ? row[cIdx] : ""
                let escaped = OOXMLArchiveUtility.xmlEscape(raw)
                return """
                <a:tc>
                  <a:txBody>
                    <a:bodyPr/>
                    <a:lstStyle/>
                    <a:p>
                      <a:r>
                        <a:rPr lang="en-US" sz="\(szHundredths)"\(bAttr) dirty="0"><a:solidFill><a:srgbClr val="\(textHex)"/></a:solidFill>\(fontXML)</a:rPr>
                        <a:t>\(escaped)</a:t>
                      </a:r>
                    </a:p>
                  </a:txBody>
                  <a:tcPr><a:solidFill><a:srgbClr val="\(fillHex)"/></a:solidFill></a:tcPr>
                </a:tc>
                """
            }.joined(separator: "\n")
            return "<a:tr h=\"\(rowH)\">\(cellsXML)</a:tr>"
        }.joined(separator: "\n")

        return """
        <p:graphicFrame xmlns:p="http://schemas.openxmlformats.org/presentationml/2006/main" xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main">
          <p:nvGraphicFramePr>
            <p:cNvPr id="\(shapeID)" name="Table \(shapeID)"/>
            <p:cNvGraphicFramePr><a:graphicFrameLocks noGrp="1"/></p:cNvGraphicFramePr>
            <p:nvPr/>
          </p:nvGraphicFramePr>
          <p:xfrm><a:off x="\(x)" y="\(y)"/><a:ext cx="\(cx)" cy="\(cy)"/></p:xfrm>
          <a:graphic>
            <a:graphicData uri="http://schemas.openxmlformats.org/drawingml/2006/table">
              <a:tbl>
                <a:tblPr firstRow="1" bandRow="1"/>
                <a:tblGrid>\(gridCols)</a:tblGrid>
                \(rowsXML)
              </a:tbl>
            </a:graphicData>
          </a:graphic>
        </p:graphicFrame>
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
        let rotAttr = abs(img.rotationDegrees) > 0.05
            ? " rot=\"\(Int(round(img.rotationDegrees * 60_000.0)))\""
            : ""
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
            <a:xfrm\(rotAttr)><a:off x="\(x)" y="\(y)"/><a:ext cx="\(cx)" cy="\(cy)"/></a:xfrm>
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

        // 0. Atributo `show="0"` (diapositiva oculta) y transición `<p:transition>`
        root.removeAttribute(forName: "show")
        if slide.isHidden, let showAttr = XMLNode.attribute(withName: "show", stringValue: "0") as? XMLNode {
            root.addAttribute(showAttr)
        }

        if let existingTrans = OOXMLArchiveUtility.firstChild(of: root, localName: "transition") {
            existingTrans.detach()
        }
        if let transXML = buildTransitionXML(for: slide.transition),
           let transDoc = try? XMLDocument(xmlString: transXML, options: []),
           let transEl = transDoc.rootElement()?.copy() as? XMLElement {
            root.addChild(transEl)
        }

        // Nombre de sección en `<p:cSld name="...">`
        cSld.removeAttribute(forName: "name")
        if let sec = slide.sectionTitle?.trimmingCharacters(in: .whitespacesAndNewlines),
           !sec.isEmpty,
           let nameAttr = XMLNode.attribute(withName: "name", stringValue: sec) as? XMLNode {
            cSld.addAttribute(nameAttr)
        }

        // 1. Fondo sólido o degradado si el usuario lo modificó
        if slide.didModifyBackground {
            if let existingBg = OOXMLArchiveUtility.firstChild(of: cSld, localName: "bg") {
                existingBg.detach()
            }
            if let bgXML = buildBackgroundXML(solidHex: slide.backgroundColorHex, gradient: slide.gradientBackground),
               let bgDoc = try? XMLDocument(xmlString: bgXML, options: []),
               let bgEl = bgDoc.rootElement()?.copy() as? XMLElement {
                cSld.insertChild(bgEl, at: 0)
            }
        }

        let spElements = OOXMLArchiveUtility.childElements(of: spTree, localName: "sp")

        // 2. Actualizar cuadros de texto/formas existentes y agregar nuevos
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

                if box.didModifyFill || box.didModifyStyleOrGeometry {
                    if let spPr = OOXMLArchiveUtility.firstChild(of: targetSp, localName: "spPr") {
                        if box.didModifyStyleOrGeometry {
                            if let oldXfrm = OOXMLArchiveUtility.firstChild(of: spPr, localName: "xfrm") {
                                oldXfrm.detach()
                            }
                            let x = Int(round(box.normRect.origin.x * slideWidthEMU))
                            let y = Int(round(box.normRect.origin.y * slideHeightEMU))
                            let cx = Int(round(box.normRect.size.width * slideWidthEMU))
                            let cy = Int(round(box.normRect.size.height * slideHeightEMU))
                            let rotAttr = abs(box.rotationDegrees) > 0.05
                                ? " rot=\"\(Int(round(box.rotationDegrees * 60_000.0)))\""
                                : ""
                            let xfrmXML = "<a:xfrm xmlns:a=\"http://schemas.openxmlformats.org/drawingml/2006/main\"\(rotAttr)><a:off x=\"\(x)\" y=\"\(y)\"/><a:ext cx=\"\(cx)\" cy=\"\(cy)\"/></a:xfrm>"
                            if let xfrmDoc = try? XMLDocument(xmlString: xfrmXML, options: []),
                               let xfrmEl = xfrmDoc.rootElement()?.copy() as? XMLElement {
                                spPr.insertChild(xfrmEl, at: 0)
                            }
                        }

                        for tag in ["solidFill", "noFill", "gradFill", "ln", "effectLst"] {
                            if let existing = OOXMLArchiveUtility.firstChild(of: spPr, localName: tag) {
                                existing.detach()
                            }
                        }
                        let wrapXML = "<root xmlns:a=\"http://schemas.openxmlformats.org/drawingml/2006/main\">\(buildShapeFillAndLineXML(for: box))</root>"
                        if let wrapDoc = try? XMLDocument(xmlString: wrapXML, options: []),
                           let wrapRoot = wrapDoc.rootElement() {
                            for child in wrapRoot.children ?? [] {
                                if let el = child.copy() as? XMLElement {
                                    spPr.addChild(el)
                                }
                            }
                        }
                    }
                }
            } else {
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

        // 4. Reemplazar/agregar tablas `<p:graphicFrame>`
        if !slide.tables.isEmpty {
            for gf in OOXMLArchiveUtility.childElements(of: spTree, localName: "graphicFrame") {
                if let graphic = OOXMLArchiveUtility.firstChild(of: gf, localName: "graphic"),
                   let data = OOXMLArchiveUtility.firstChild(of: graphic, localName: "graphicData"),
                   OOXMLArchiveUtility.firstChild(of: data, localName: "tbl") != nil {
                    gf.detach()
                }
            }
            for (tIdx, table) in slide.tables.enumerated() {
                let tblXML = buildTableGraphicFrameXML(
                    for: table,
                    shapeID: 700 + tIdx,
                    slideWidthEMU: slideWidthEMU,
                    slideHeightEMU: slideHeightEMU
                )
                if let tblDoc = try? XMLDocument(xmlString: tblXML, options: []),
                   let tblEl = tblDoc.rootElement()?.copy() as? XMLElement {
                    spTree.addChild(tblEl)
                }
            }
        }

        // 5. Incrustar imágenes nuevas agregadas por el usuario en esta diapositiva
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

        for slide in presentation.slides {
            if let existingPath = slide.archivePath,
               let existingNode = existingSldIdByPath[existingPath] {
                sldIdLst.addChild(existingNode)
                continue
            }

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

            let tablesXML = slide.tables.enumerated().map { idx, table in
                buildTableGraphicFrameXML(for: table, shapeID: 700 + idx, slideWidthEMU: slideWidthEMU, slideHeightEMU: slideHeightEMU)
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

            let bgXML = buildBackgroundXML(solidHex: slide.backgroundColorHex, gradient: slide.gradientBackground) ?? ""
            let transXML = buildTransitionXML(for: slide.transition) ?? ""
            let showAttr = slide.isHidden ? " show=\"0\"" : ""
            let nameAttr: String
            if let sec = slide.sectionTitle?.trimmingCharacters(in: .whitespacesAndNewlines), !sec.isEmpty {
                nameAttr = " name=\"\(OOXMLArchiveUtility.xmlEscape(sec))\""
            } else {
                nameAttr = ""
            }

            let minimalSlideXML = """
            <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
            <p:sld xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships" xmlns:p="http://schemas.openxmlformats.org/presentationml/2006/main"\(showAttr)>
              <p:cSld\(nameAttr)>
                \(bgXML)
                <p:spTree>
                  <p:nvGrpSpPr><p:cNvPr id="1" name=""/><p:cNvGrpSpPr/><p:nvPr/></p:nvGrpSpPr>
                  <p:grpSpPr><a:xfrm><a:off x="0" y="0"/><a:ext cx="0" cy="0"/><a:chOff x="0" y="0"/><a:chExt cx="0" cy="0"/></a:xfrm></p:grpSpPr>
                  \(shapesXML)
                  \(tablesXML)
                  \(picturesXML)
                </p:spTree>
              </p:cSld>
              \(transXML)
            </p:sld>
            """
            try minimalSlideXML.write(to: newSlideURL, atomically: true, encoding: .utf8)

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

            let relEl = XMLElement(name: "Relationship")
            relEl.setAttributesWith([
                "Id": newRelID,
                "Type": "http://schemas.openxmlformats.org/officeDocument/2006/relationships/slide",
                "Target": "slides/\(fileName)"
            ])
            relsRoot.addChild(relEl)

            let sldIdEl = XMLElement(name: "p:sldId")
            sldIdEl.setAttributesWith(["id": "\(maxSlideID)", "r:id": newRelID])
            sldIdLst.addChild(sldIdEl)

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
