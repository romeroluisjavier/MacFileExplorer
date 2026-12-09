import AppKit
import PDFKit
import SwiftUI
import UniformTypeIdentifiers

// MARK: - Plantillas de Diseño (7 Layouts), Temas y Estado de Selección

private enum PPTXSlideLayoutKind: String, CaseIterable, Identifiable, Sendable {
    case blank
    case titleSlide
    case titleAndContent
    case twoContent
    case comparison
    case pictureWithCaption
    case bigNumberKPI

    var id: String { rawValue }

    @MainActor
    var localizedName: String {
        let loc = LocalizationManager.shared
        switch self {
        case .blank: return loc.text(es: "En blanco", en: "Blank")
        case .titleSlide: return loc.text(es: "Diapositiva de título", en: "Title Slide")
        case .titleAndContent: return loc.text(es: "Título y contenido", en: "Title & Content")
        case .twoContent: return loc.text(es: "Dos contenidos", en: "Two Content")
        case .comparison: return loc.text(es: "Comparativa", en: "Comparison")
        case .pictureWithCaption: return loc.text(es: "Imagen con leyenda", en: "Picture with Caption")
        case .bigNumberKPI: return loc.text(es: "Número clave (KPI)", en: "Big Number KPI")
        }
    }
}

private enum PPTXThemePreset: String, CaseIterable, Identifiable, Sendable {
    case lightOffice
    case darkExecutive
    case warmPaper
    case slateBlue

    var id: String { rawValue }

    var backgroundHex: String {
        switch self {
        case .lightOffice: return "FFFFFF"
        case .darkExecutive: return "0F172A"
        case .warmPaper: return "FDF8F0"
        case .slateBlue: return "1E293B"
        }
    }

    var titleColorHex: String {
        switch self {
        case .lightOffice: return "18181B"
        case .darkExecutive: return "F8FAFC"
        case .warmPaper: return "431407"
        case .slateBlue: return "F1F5F9"
        }
    }

    var bodyColorHex: String {
        switch self {
        case .lightOffice: return "334155"
        case .darkExecutive: return "CBD5E1"
        case .warmPaper: return "57534E"
        case .slateBlue: return "E2E8F0"
        }
    }

    var fontFamily: String {
        switch self {
        case .lightOffice: return PreviewFontFamily.calibri.familyName
        case .darkExecutive: return PreviewFontFamily.avenirNext.familyName
        case .warmPaper: return PreviewFontFamily.georgia.familyName
        case .slateBlue: return PreviewFontFamily.aptos.familyName
        }
    }

    @MainActor
    var localizedName: String {
        let loc = LocalizationManager.shared
        switch self {
        case .lightOffice: return loc.text(es: "Oficina Claro", en: "Light Office")
        case .darkExecutive: return loc.text(es: "Ejecutivo Oscuro", en: "Dark Executive")
        case .warmPaper: return loc.text(es: "Papel Cálido", en: "Warm Paper")
        case .slateBlue: return loc.text(es: "Azul Pizarra", en: "Slate Blue")
        }
    }
}

private struct PPTXCapturedBoxStyle: Sendable, Equatable {
    let fontFamily: String?
    let fontSizePt: Double
    let isBold: Bool
    let isItalic: Bool
    let isUnderline: Bool
    let isStrikethrough: Bool
    let textColorHex: String?
    let fillColorHex: String?
    let borderColorHex: String?
    let borderWidthPt: Double
    let cornerRadiusPt: Double
    let opacity: Double
    let hasDropShadow: Bool
    let alignment: PPTXTextAlignment
    let isBulleted: Bool
    let lineSpacingMultiplier: Double

    init(from box: PPTXTextBox) {
        self.fontFamily = box.fontFamily
        self.fontSizePt = box.fontSizePt
        self.isBold = box.isBold
        self.isItalic = box.isItalic
        self.isUnderline = box.isUnderline
        self.isStrikethrough = box.isStrikethrough
        self.textColorHex = box.textColorHex
        self.fillColorHex = box.fillColorHex
        self.borderColorHex = box.borderColorHex
        self.borderWidthPt = box.borderWidthPt
        self.cornerRadiusPt = box.cornerRadiusPt
        self.opacity = box.opacity
        self.hasDropShadow = box.hasDropShadow
        self.alignment = box.alignment
        self.isBulleted = box.isBulleted
        self.lineSpacingMultiplier = box.lineSpacingMultiplier
    }

    func apply(to box: inout PPTXTextBox) {
        box.fontFamily = fontFamily
        box.fontSizePt = fontSizePt
        box.isBold = isBold
        box.isItalic = isItalic
        box.isUnderline = isUnderline
        box.isStrikethrough = isStrikethrough
        box.textColorHex = textColorHex
        box.fillColorHex = fillColorHex
        box.didModifyFill = true
        box.borderColorHex = borderColorHex
        box.borderWidthPt = borderWidthPt
        box.cornerRadiusPt = cornerRadiusPt
        box.opacity = opacity
        box.hasDropShadow = hasDropShadow
        box.alignment = alignment
        box.isBulleted = isBulleted
        box.lineSpacingMultiplier = lineSpacingMultiplier
        box.didModifyStyleOrGeometry = true
    }
}

private enum PPTXSelectionTarget: Equatable, Sendable {
    case box(String)
    case image(String)
    case table(String)
}

private enum PPTXObjectAlignmentAction: Sendable {
    case left, center, right, top, middle, bottom
}

private enum PPTXZOrderAction: Sendable {
    case bringToFront, bringForward, sendBackward, sendToBack
}

private struct PPTXSearchMatch: Identifiable, Equatable, Sendable {
    let slideIndex: Int
    let boxIndex: Int
    let boxID: String

    var id: String { "\(slideIndex)-\(boxID)" }
}

// MARK: - Visor / Editor Unificado para Microsoft PowerPoint / Google Slides (.pptx / .ppt)

public struct OfficePowerPointPreviewView: View {
    public let fileURL: URL

    @Bindable private var loc = LocalizationManager.shared
    @Bindable private var officePrefs = OfficePreferences.shared

    @ViewState private var presentation: PPTXPresentationModel? = nil
    @ViewState private var savedBaseline: PPTXPresentationModel? = nil
    @ViewState private var activeSlideIndex: Int = 0
    @ViewState private var selectedBoxID: String? = nil
    @ViewState private var selectedImageID: String? = nil
    @ViewState private var selectedTableID: String? = nil

    @ViewState private var showOriginalQuickLook: Bool = true
    @ViewState private var isSecondaryRibbonExpanded: Bool = true
    @ViewState private var showThumbnailsSidebar: Bool = true
    @ViewState private var showSlideSorterGrid: Bool = false
    @ViewState private var showSpeakerNotes: Bool = false
    @ViewState private var showFindReplaceBar: Bool = false
    @ViewState private var showAlignmentGuides: Bool = false
    @ViewState private var isPresentingSlideshow: Bool = false

    // Popovers de herramientas avanzadas
    @ViewState private var showLayoutGalleryPopover: Bool = false
    @ViewState private var layoutGalleryApplyToCurrent: Bool = false
    @ViewState private var showBackgroundPopover: Bool = false
    @ViewState private var backgroundPopoverTab: Int = 0 // 0 = Sólido, 1 = Degradado
    @ViewState private var customGradientStartColor: Color = Color(red: 0.06, green: 0.09, blue: 0.16)
    @ViewState private var customGradientEndColor: Color = Color(red: 0.12, green: 0.23, blue: 0.54)
    @ViewState private var customGradientAngle: Double = 135
    @ViewState private var showBoxStylePopover: Bool = false
    @ViewState private var showInsertTablePopover: Bool = false
    @ViewState private var newTableRows: Int = 3
    @ViewState private var newTableCols: Int = 3
    @ViewState private var newTableHeaderHex: String = "1D4ED8"
    @ViewState private var showHeaderFooterPopover: Bool = false
    @ViewState private var showReplaceFontPopover: Bool = false
    @ViewState private var replaceFontSource: String = "__ALL__"
    @ViewState private var replaceFontTarget: String = PreviewFontFamily.calibri.familyName
    @ViewState private var showSectionPopover: Bool = false
    @ViewState private var sectionInputText: String = ""
    @ViewState private var showStatsPopover: Bool = false
    @ViewState private var showJumpToSlidePopover: Bool = false
    @ViewState private var jumpToSlideInput: String = ""

    // Format Painter, notas, zoom, búsqueda y guías de arrastre
    @ViewState private var copiedFormatStyle: PPTXCapturedBoxStyle? = nil
    @ViewState private var speakerNotesFontSize: Double = 12.5
    @ViewState private var zoomPercent: Int = 100
    @ViewState private var searchQuery: String = ""
    @ViewState private var replaceQuery: String = ""
    @ViewState private var searchCaseSensitive: Bool = false
    @ViewState private var activeMatchCursor: Int = 0
    @ViewState private var dragStartRect: CGRect? = nil
    @ViewState private var resizeStartRect: CGRect? = nil
    @ViewState private var snapGuideVerticalCenter: Bool = false
    @ViewState private var snapGuideHorizontalCenter: Bool = false

    // Carga, estado y deshacer/rehacer
    @ViewState private var isLoading: Bool = true
    @ViewState private var loadError: String? = nil
    @ViewState private var hasUnsavedChanges: Bool = false
    @ViewState private var statusToast: String? = nil
    @ViewState private var statusToastIsError: Bool = false

    @ViewState private var undoStack: [PPTXPresentationModel] = []
    @ViewState private var redoStack: [PPTXPresentationModel] = []
    @ViewState private var lastTextUndoCoalesceKey: String? = nil
    @ViewState private var lastTextUndoTimestamp: Date = .distantPast

    @FocusState private var isSearchFocused: Bool

    private static let zoomPresets: [Int] = [50, 75, 100, 125, 150, 200, 250]
    private static let fontSizes: [Double] = [10, 12, 14, 16, 18, 20, 24, 28, 32, 36, 44, 54, 64, 72]
    private static let lineSpacingPresets: [Double] = [1.0, 1.15, 1.5, 2.0]
    private static let undoCoalesceWindowSeconds: TimeInterval = 1.25
    private static let maxUndoDepth: Int = 50

    private static let slideBackgroundSwatches: [PreviewColorSwatch] = [
        PreviewColorSwatch(nameES: "Blanco", nameEN: "White", hex: "FFFFFF"),
        PreviewColorSwatch(nameES: "Gris suave", nameEN: "Soft Gray", hex: "F1F5F9"),
        PreviewColorSwatch(nameES: "Papel cálido", nameEN: "Warm Paper", hex: "FDF8F0"),
        PreviewColorSwatch(nameES: "Arena", nameEN: "Warm Sand", hex: "FEF3C7"),
        PreviewColorSwatch(nameES: "Celeste pastel", nameEN: "Pastel Sky", hex: "E0F2FE"),
        PreviewColorSwatch(nameES: "Verde pastel", nameEN: "Pastel Green", hex: "DCFCE7"),
        PreviewColorSwatch(nameES: "Lavanda pastel", nameEN: "Pastel Lavender", hex: "F3E8FF"),
        PreviewColorSwatch(nameES: "Coral pastel", nameEN: "Pastel Coral", hex: "FEE2E2"),
        PreviewColorSwatch(nameES: "Azul nocturno", nameEN: "Midnight Navy", hex: "0F172A"),
        PreviewColorSwatch(nameES: "Azul pizarra", nameEN: "Slate Blue", hex: "1E293B"),
        PreviewColorSwatch(nameES: "Grafito oscuro", nameEN: "Dark Charcoal", hex: "18181B"),
        PreviewColorSwatch(nameES: "Verde bosque", nameEN: "Forest Green", hex: "14532D"),
        PreviewColorSwatch(nameES: "Borgoña", nameEN: "Burgundy", hex: "4C0519"),
        PreviewColorSwatch(nameES: "Índigo oscuro", nameEN: "Deep Indigo", hex: "1E1B4B"),
        PreviewColorSwatch(nameES: "Azul corporativo", nameEN: "Corporate Blue", hex: "1D4ED8"),
        PreviewColorSwatch(nameES: "Terracota", nameEN: "Terracotta", hex: "9A3412")
    ]

    public init(fileURL: URL) {
        self.fileURL = fileURL
        _showOriginalQuickLook = ViewState(initialValue: OfficePreferences.shared.shouldOpenInOriginalView)
    }

    // MARK: - Propiedades Calculadas

    private var ribbonStyle: OfficeRibbonVisualStyle {
        officePrefs.ribbonVisualStyle
    }

    private var accentColor: Color {
        PreviewRibbonPalette.powerPointAccent
    }

    private var lightStageBackground: Color {
        ribbonStyle == .googleDrive
            ? Color(red: 0.969, green: 0.973, blue: 0.980) // #F7F8FA Google Slides light stage
            : Color(red: 0.941, green: 0.941, blue: 0.945) // #F0F0F1 Office pearl stage
    }

    private var lightSidebarBackground: Color {
        ribbonStyle == .googleDrive
            ? Color.white
            : Color(red: 0.969, green: 0.965, blue: 0.961) // #F7F6F5 Office pearl rail
    }

    private var isLegacyBinaryFormat: Bool {
        !OfficePreviewSupport.editablePowerPointExtensions.contains(fileURL.pathExtension.lowercased())
    }

    private var isEditorActive: Bool {
        !isLegacyBinaryFormat
            && officePrefs.isOfficeEditingEnabled
            && !showOriginalQuickLook
            && presentation != nil
            && !isLoading
            && loadError == nil
    }

    /// Evita el bug de "falso guardado" en Vista Original o archivos `.ppt` de solo lectura.
    private var canSaveInPlace: Bool {
        isEditorActive
    }

    private var safeSlideIndex: Int {
        guard let pres = presentation, !pres.slides.isEmpty else { return 0 }
        return min(max(0, activeSlideIndex), pres.slides.count - 1)
    }

    private var activeSlide: PPTXSlideModel? {
        guard let pres = presentation, !pres.slides.isEmpty else { return nil }
        return pres.slides[safeSlideIndex]
    }

    private var selectedBoxIndex: Int? {
        guard let slide = activeSlide, let selectedBoxID else { return nil }
        return slide.textBoxes.firstIndex(where: { $0.id == selectedBoxID })
    }

    private var selectedBox: PPTXTextBox? {
        guard let slide = activeSlide, let idx = selectedBoxIndex else { return nil }
        return slide.textBoxes[idx]
    }

    private var selectedImageIndex: Int? {
        guard let slide = activeSlide, let selectedImageID else { return nil }
        return slide.images.firstIndex(where: { $0.id == selectedImageID })
    }

    private var selectedTableIndex: Int? {
        guard let slide = activeSlide, let selectedTableID else { return nil }
        return slide.tables.firstIndex(where: { $0.id == selectedTableID })
    }

    private var activeSelectionTarget: PPTXSelectionTarget? {
        if let id = selectedBoxID, selectedBoxIndex != nil { return .box(id) }
        if let id = selectedTableID, selectedTableIndex != nil { return .table(id) }
        if let id = selectedImageID, selectedImageIndex != nil { return .image(id) }
        return nil
    }

    private var activeBoxFontFamilyName: String {
        if let fam = selectedBox?.fontFamily, !fam.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return fam
        }
        if let box = selectedBox {
            if box.isTitle, let major = presentation?.themeMajorFont { return major }
            if !box.isTitle, let minor = presentation?.themeMinorFont { return minor }
        }
        return PreviewFontFamily.system.familyName
    }

    private var searchMatches: [PPTXSearchMatch] {
        guard let pres = presentation else { return [] }
        let query = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return [] }
        let options: String.CompareOptions = searchCaseSensitive ? [] : [.caseInsensitive, .diacriticInsensitive]
        var matches: [PPTXSearchMatch] = []
        for (sIdx, slide) in pres.slides.enumerated() {
            for (bIdx, box) in slide.textBoxes.enumerated() {
                if box.text.range(of: query, options: options) != nil {
                    matches.append(PPTXSearchMatch(slideIndex: sIdx, boxIndex: bIdx, boxID: box.id))
                }
            }
        }
        return matches
    }

    private var searchMatchStatus: String? {
        let trimmed = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let total = searchMatches.count
        if total == 0 { return "0" }
        let current = min(max(0, activeMatchCursor), total - 1) + 1
        return "\(current)/\(total)"
    }

    // MARK: - Vista Principal

    public var body: some View {
        ZStack {
            VStack(spacing: 0) {
                if officePrefs.ribbonVisualStyle == .googleDrive && !GoogleWorkspaceMenuBar.isInsideStandaloneApp {
                    GoogleWorkspaceMenuBar(
                        kind: .macSlides,
                        fileURL: fileURL,
                        showAppTitleAndHeader: false,
                        showOpenInAppButton: false,
                        onOpenInDrive: { GoogleDriveUploadService.shared.sendFileToDriveAndOpen(fileURL) }
                    )
                }
                if isEditorActive {
                    editorRibbon
                } else {
                    viewerRibbon
                }

                if isEditorActive && showFindReplaceBar {
                    findAndReplaceBar
                }

                mainContentArea

                unifiedFooterBar
            }
            .background(lightStageBackground)
            .environment(\.colorScheme, .light)

            if isPresentingSlideshow, let pres = presentation {
                SlideshowPresentationOverlay(
                    presentation: pres,
                    activeSlideIndex: $activeSlideIndex,
                    accentColor: accentColor,
                    onExit: { exitSlideshow() }
                )
                .transition(.opacity)
                .zIndex(20)
            }
        }
        .task(id: fileURL) {
            if isLegacyBinaryFormat {
                isLoading = false
                presentation = nil
                savedBaseline = nil
                return
            }
            await loadPresentation()
        }
        .onReceive(NotificationCenter.default.publisher(for: .standaloneOfficeAction)) { note in
            guard let raw = note.object as? String,
                  let action = StandaloneOfficeMenuAction(rawValue: raw) else { return }
            switch action {
            case .save:
                savePresentationIfAllowed()
            case .saveAs:
                savePresentationCopy()
            case .undo:
                performUndo()
            case .redo:
                performRedo()
            case .find:
                showFindReplaceBar = true
            case .printDoc:
                exportDeckAsPDF()
            case .zoomIn:
                zoomPercent = min(250, zoomPercent + 15)
            case .zoomOut:
                zoomPercent = max(50, zoomPercent - 15)
            case .zoomReset:
                zoomPercent = 100
            default:
                break
            }
        }
        .onChange(of: searchQuery) { _, _ in
            activeMatchCursor = 0
        }
        .background {
            Group {
                Button("") { savePresentationIfAllowed() }
                    .keyboardShortcut("s", modifiers: [.command])
                Button("") { savePresentationCopy() }
                    .keyboardShortcut("s", modifiers: [.command, .shift])
                Button("") { openFindAndReplace() }
                    .keyboardShortcut("f", modifiers: [.command])
                Button("") { printPresentation() }
                    .keyboardShortcut("p", modifiers: [.command])
                Button("") { zoomIn() }
                    .keyboardShortcut("+", modifiers: [.command])
                Button("") { zoomIn() }
                    .keyboardShortcut("=", modifiers: [.command])
                Button("") { zoomOut() }
                    .keyboardShortcut("-", modifiers: [.command])
                Button("") { zoomToFit() }
                    .keyboardShortcut("0", modifiers: [.command])
            }
            .opacity(0)
            .frame(width: 0, height: 0)
            .allowsHitTesting(false)
        }
    }

    // MARK: - Cinta Blanca Adaptativa (Microsoft PowerPoint ↔ Google Slides)

    @ViewBuilder
    private var editorRibbon: some View {
        if GoogleWorkspaceMenuBar.isInsideStandaloneApp && ribbonStyle == .googleDrive {
            googleSlidesSinglePillToolbar
        } else {
            PreviewRibbonContainer(
                accentColor: accentColor,
                isSecondaryExpanded: $isSecondaryRibbonExpanded,
                secondaryToggleTitle: loc.text(es: "Formato", en: "Format")
            ) {
                if ribbonStyle == .googleDrive {
                    googleSlidesPrimaryRow
                } else {
                    officePowerPointPrimaryRow
                }
            } secondary: {
                if ribbonStyle == .googleDrive {
                    googleSlidesSecondaryRow
                } else {
                    officePowerPointSecondaryRow
                }
            }
        }
    }

    private var googleSlidesSinglePillToolbar: some View {
        let box = selectedBox
        let boxDisabled = (box == nil || showSlideSorterGrid)
        return VStack(spacing: 0) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 3) {
                    layoutGalleryButton
                    PreviewRibbonIconButton("arrow.uturn.backward", accentColor: accentColor, help: loc.text(es: "Deshacer", en: "Undo"), disabled: undoStack.isEmpty) { performUndo() }
                    PreviewRibbonIconButton("arrow.uturn.forward", accentColor: accentColor, help: loc.text(es: "Rehacer", en: "Redo"), disabled: redoStack.isEmpty) { performRedo() }
                    PreviewRibbonIconButton("printer", accentColor: accentColor, help: loc.text(es: "Imprimir (⌘P)", en: "Print (⌘P)")) { printPresentation() }
                    formatPainterButton

                    PreviewRibbonDivider(height: 16)

                    PreviewZoomControls(
                        zoomPercent: zoomPercent,
                        presets: Self.zoomPresets,
                        minZoom: 50,
                        maxZoom: 250,
                        onZoomOut: { zoomOut() },
                        onZoomIn: { zoomIn() },
                        onSelectZoom: { setZoom($0) },
                        onFit: { zoomToFit() }
                    )
                    .disabled(showSlideSorterGrid)
                    .opacity(showSlideSorterGrid ? 0.45 : 1.0)

                    PreviewRibbonDivider(height: 16)
                    drawingInsertControls
                    PreviewRibbonDivider(height: 16)
                    fontControlsControl(box: box, disabled: boxDisabled)
                    PreviewRibbonDivider(height: 16)
                    textFormatButtons(box: box, disabled: boxDisabled)
                    textColorPickerControl(box: box, disabled: boxDisabled)
                    boxVisualStyleButton
                    PreviewRibbonDivider(height: 16)
                    paragraphControls(box: box, disabled: boxDisabled)
                    PreviewRibbonIconButton("text.viewfinder", accentColor: accentColor, help: loc.text(es: "Autoajustar texto", en: "Auto-Fit Text"), disabled: boxDisabled) { autoFitSelectedBoxText() }

                    PreviewRibbonDivider(height: 16)
                    compactModeSwitcher
                    PreviewRibbonPillButton(
                        loc.text(es: "Presentación", en: "Slideshow"),
                        systemName: "play.fill",
                        variant: isPresentingSlideshow ? .active : .prominent,
                        accentColor: accentColor,
                        help: loc.text(es: "Iniciar presentación", en: "Start Slideshow")
                    ) { startSlideshow() }

                    PreviewMoreToolsMenu(help: loc.text(es: "Más herramientas", en: "More Tools")) {
                        moreToolsMenuContent
                    }
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
            }
            .background(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(Color(red: 0.929, green: 0.949, blue: 0.980))
            )
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(Color.white)

            Rectangle().fill(Color(red: 0.89, green: 0.89, blue: 0.89)).frame(height: 0.75)
        }
        .environment(\.colorScheme, .light)
    }

    private var viewerRibbon: some View {
        PreviewRibbonContainer(accentColor: accentColor) {
            PreviewSaveActionGroup(
                isDirty: hasUnsavedChanges,
                isSaveDisabled: true,
                isSaveAsDisabled: isLoading && !isLegacyBinaryFormat,
                accentColor: accentColor,
                onSave: { savePresentationIfAllowed() },
                onSaveAs: { savePresentationCopy() }
            )

            PreviewRibbonDivider()

            copyActionMenuControl

            PreviewRibbonDivider()

            compactModeSwitcher

            if presentation != nil {
                PreviewRibbonDivider()

                PreviewRibbonPillButton(
                    loc.text(es: "Presentar", en: "Present"),
                    systemName: "play.fill",
                    variant: .standard,
                    accentColor: accentColor,
                    help: loc.text(es: "Iniciar presentación a pantalla completa", en: "Start Full-Canvas Slideshow")
                ) {
                    startSlideshow()
                }
            }

            PreviewMoreToolsMenu(
                help: loc.text(es: "Más herramientas", en: "More Tools"),
                disabled: presentation == nil && !isLegacyBinaryFormat
            ) {
                moreToolsMenuContent
            }
        }
    }

    // MARK: - Cinta Microsoft PowerPoint (Grupos Etiquetados Estilo Office 365)

    @ViewBuilder
    private var officePowerPointPrimaryRow: some View {
        PreviewRibbonGroup(loc.text(es: "Archivo", en: "File")) {
            PreviewSaveActionGroup(
                isDirty: hasUnsavedChanges,
                isSaveDisabled: !canSaveInPlace,
                isSaveAsDisabled: false,
                accentColor: accentColor,
                onSave: { savePresentationIfAllowed() },
                onSaveAs: { savePresentationCopy() }
            )
        }

        PreviewRibbonDivider()

        PreviewRibbonGroup(loc.text(es: "Portapapeles", en: "Clipboard")) {
            PreviewRibbonIconButton(
                "arrow.uturn.backward",
                accentColor: accentColor,
                help: loc.text(es: "Deshacer", en: "Undo"),
                disabled: undoStack.isEmpty
            ) { performUndo() }

            PreviewRibbonIconButton(
                "arrow.uturn.forward",
                accentColor: accentColor,
                help: loc.text(es: "Rehacer", en: "Redo"),
                disabled: redoStack.isEmpty
            ) { performRedo() }

            copyActionMenuControl

            formatPainterButton
        }

        PreviewRibbonDivider()

        PreviewRibbonGroup(loc.text(es: "Diapositivas", en: "Slides")) {
            layoutGalleryButton

            PreviewRibbonIconButton(
                "square.on.square",
                accentColor: accentColor,
                help: loc.text(es: "Duplicar diapositiva actual", en: "Duplicate Current Slide"),
                disabled: activeSlide == nil
            ) { duplicateCurrentSlide() }

            PreviewRibbonIconButton(
                "arrow.up.square",
                accentColor: accentColor,
                help: loc.text(es: "Mover diapositiva arriba", en: "Move Slide Up"),
                disabled: safeSlideIndex <= 0
            ) { moveSlide(at: safeSlideIndex, direction: -1) }

            PreviewRibbonIconButton(
                "arrow.down.square",
                accentColor: accentColor,
                help: loc.text(es: "Mover diapositiva abajo", en: "Move Slide Down"),
                disabled: safeSlideIndex >= ((presentation?.slides.count ?? 1) - 1)
            ) { moveSlide(at: safeSlideIndex, direction: 1) }

            PreviewRibbonToggleButton(
                "eye.slash",
                isOn: activeSlide?.isHidden ?? false,
                accentColor: accentColor,
                help: loc.text(es: "Ocultar / omitir diapositiva en presentación", en: "Hide / Skip Slide in Slideshow"),
                disabled: activeSlide == nil
            ) { toggleHideCurrentSlide() }

            PreviewRibbonIconButton(
                "trash",
                accentColor: accentColor,
                help: loc.text(es: "Eliminar diapositiva actual", en: "Delete Current Slide"),
                disabled: (presentation?.slides.count ?? 0) <= 1
            ) { deleteCurrentSlide() }
        }

        PreviewRibbonDivider()

        PreviewRibbonGroup(loc.text(es: "Vista", en: "View")) {
            PreviewZoomControls(
                zoomPercent: zoomPercent,
                presets: Self.zoomPresets,
                minZoom: 50,
                maxZoom: 250,
                onZoomOut: { zoomOut() },
                onZoomIn: { zoomIn() },
                onSelectZoom: { setZoom($0) },
                onFit: { zoomToFit() }
            )
            .disabled(showSlideSorterGrid)
            .opacity(showSlideSorterGrid ? 0.45 : 1.0)

            compactModeSwitcher

            PreviewRibbonToggleButton(
                "sidebar.left",
                isOn: $showThumbnailsSidebar,
                accentColor: accentColor,
                help: loc.text(es: "Panel de miniaturas", en: "Thumbnails Sidebar"),
                disabled: showSlideSorterGrid
            )

            PreviewRibbonToggleButton(
                "square.grid.2x2",
                isOn: $showSlideSorterGrid,
                accentColor: accentColor,
                help: loc.text(es: "Clasificador de diapositivas (cuadrícula)", en: "Grid / Slide Sorter")
            )

            PreviewRibbonToggleButton(
                "note.text",
                isOn: $showSpeakerNotes,
                accentColor: accentColor,
                help: loc.text(es: "Notas del orador", en: "Speaker Notes"),
                disabled: showSlideSorterGrid
            )

            PreviewRibbonToggleButton(
                "magnifyingglass",
                isOn: showFindReplaceBar,
                accentColor: accentColor,
                help: loc.text(es: "Buscar y reemplazar (⌘F)", en: "Find & Replace (⌘F)")
            ) { toggleFindAndReplace() }
        }

        PreviewRibbonDivider()

        PreviewRibbonGroup(loc.text(es: "Presentación", en: "Slide Show")) {
            PreviewRibbonPillButton(
                loc.text(es: "Presentar", en: "Present"),
                systemName: "play.fill",
                variant: isPresentingSlideshow ? .active : .prominent,
                accentColor: accentColor,
                help: loc.text(es: "Iniciar presentación con puntero láser y cronómetro", en: "Start Slideshow with Laser Pointer & Timer")
            ) { startSlideshow() }

            transitionMenuControl

            PreviewMoreToolsMenu(
                help: loc.text(es: "Más herramientas de PowerPoint", en: "More PowerPoint tools")
            ) {
                moreToolsMenuContent
            }
        }
    }

    @ViewBuilder
    private var officePowerPointSecondaryRow: some View {
        let box = selectedBox
        let boxDisabled = (box == nil || showSlideSorterGrid)

        PreviewRibbonGroup(loc.text(es: "Fuente", en: "Font")) {
            fontControlsControl(box: box, disabled: boxDisabled)
            textFormatButtons(box: box, disabled: boxDisabled)
            textColorPickerControl(box: box, disabled: boxDisabled)

            PreviewRibbonIconButton(
                "text.viewfinder",
                accentColor: accentColor,
                help: loc.text(es: "Autoajustar tamaño del texto al cuadro", en: "Auto-Fit Text to Box"),
                disabled: boxDisabled
            ) { autoFitSelectedBoxText() }

            replaceFontButton
        }

        PreviewRibbonDivider()

        PreviewRibbonGroup(loc.text(es: "Párrafo", en: "Paragraph")) {
            paragraphControls(box: box, disabled: boxDisabled)
        }

        PreviewRibbonDivider()

        PreviewRibbonGroup(loc.text(es: "Dibujo", en: "Drawing")) {
            drawingInsertControls
            boxVisualStyleButton
            rotateElementMenuControl
        }

        PreviewRibbonDivider()

        PreviewRibbonGroup(loc.text(es: "Organizar", en: "Arrange")) {
            arrangeZOrderMenuControl
            alignObjectsMenuControl
            PreviewRibbonToggleButton(
                "ruler",
                isOn: $showAlignmentGuides,
                accentColor: accentColor,
                help: loc.text(es: "Guías de alineación y márgenes seguros", en: "Alignment Guides & Safe Margins")
            )
        }

        PreviewRibbonDivider()

        PreviewRibbonGroup(loc.text(es: "Diseño", en: "Design")) {
            backgroundPopoverButton
            themePresetMenuControl
            aspectRatioMenuControl
            headerFooterPopoverButton
            deckStatsPopoverButton
        }
    }

    // MARK: - Cinta Google Slides (Orden e Iconografía Auténtica de Google Workspace)

    @ViewBuilder
    private var googleSlidesPrimaryRow: some View {
        layoutGalleryButton

        PreviewRibbonIconButton(
            "arrow.uturn.backward",
            accentColor: accentColor,
            help: loc.text(es: "Deshacer", en: "Undo"),
            disabled: undoStack.isEmpty
        ) { performUndo() }

        PreviewRibbonIconButton(
            "arrow.uturn.forward",
            accentColor: accentColor,
            help: loc.text(es: "Rehacer", en: "Redo"),
            disabled: redoStack.isEmpty
        ) { performRedo() }

        PreviewRibbonIconButton(
            "printer",
            accentColor: accentColor,
            help: loc.text(es: "Imprimir presentación (⌘P)", en: "Print Presentation (⌘P)")
        ) { printPresentation() }

        formatPainterButton

        PreviewRibbonDivider()

        PreviewZoomControls(
            zoomPercent: zoomPercent,
            presets: Self.zoomPresets,
            minZoom: 50,
            maxZoom: 250,
            onZoomOut: { zoomOut() },
            onZoomIn: { zoomIn() },
            onSelectZoom: { setZoom($0) },
            onFit: { zoomToFit() }
        )
        .disabled(showSlideSorterGrid)
        .opacity(showSlideSorterGrid ? 0.45 : 1.0)

        PreviewRibbonDivider()

        drawingInsertControls

        PreviewRibbonDivider()

        PreviewSaveActionGroup(
            isDirty: hasUnsavedChanges,
            isSaveDisabled: !canSaveInPlace,
            isSaveAsDisabled: false,
            accentColor: accentColor,
            onSave: { savePresentationIfAllowed() },
            onSaveAs: { savePresentationCopy() }
        )

        copyActionMenuControl

        PreviewRibbonDivider()

        compactModeSwitcher

        PreviewRibbonPillButton(
            loc.text(es: "Presentación", en: "Slideshow"),
            systemName: "play.fill",
            variant: isPresentingSlideshow ? .active : .prominent,
            accentColor: accentColor,
            help: loc.text(es: "Iniciar presentación", en: "Start Slideshow")
        ) { startSlideshow() }

        PreviewMoreToolsMenu(
            help: loc.text(es: "Más herramientas", en: "More Tools")
        ) {
            moreToolsMenuContent
        }
    }

    @ViewBuilder
    private var googleSlidesSecondaryRow: some View {
        let box = selectedBox
        let boxDisabled = (box == nil || showSlideSorterGrid)

        fontControlsControl(box: box, disabled: boxDisabled)

        PreviewRibbonDivider()

        textFormatButtons(box: box, disabled: boxDisabled)
        textColorPickerControl(box: box, disabled: boxDisabled)
        boxVisualStyleButton

        PreviewRibbonDivider()

        paragraphControls(box: box, disabled: boxDisabled)

        PreviewRibbonIconButton(
            "text.viewfinder",
            accentColor: accentColor,
            help: loc.text(es: "Autoajustar texto", en: "Auto-Fit Text"),
            disabled: boxDisabled
        ) { autoFitSelectedBoxText() }

        replaceFontButton

        PreviewRibbonDivider()

        backgroundPopoverButton
        themePresetMenuControl
        transitionMenuControl
        headerFooterPopoverButton

        PreviewRibbonDivider()

        arrangeZOrderMenuControl
        alignObjectsMenuControl
        rotateElementMenuControl

        PreviewRibbonDivider()

        PreviewRibbonToggleButton(
            "sidebar.left",
            isOn: $showThumbnailsSidebar,
            accentColor: accentColor,
            help: loc.text(es: "Panel de miniaturas", en: "Thumbnails Sidebar"),
            disabled: showSlideSorterGrid
        )

        PreviewRibbonToggleButton(
            "square.grid.2x2",
            isOn: $showSlideSorterGrid,
            accentColor: accentColor,
            help: loc.text(es: "Vista de cuadrícula", en: "Grid Overview")
        )

        PreviewRibbonToggleButton(
            "note.text",
            isOn: $showSpeakerNotes,
            accentColor: accentColor,
            help: loc.text(es: "Notas del orador", en: "Speaker Notes"),
            disabled: showSlideSorterGrid
        )

        PreviewRibbonToggleButton(
            "magnifyingglass",
            isOn: showFindReplaceBar,
            accentColor: accentColor,
            help: loc.text(es: "Buscar y reemplazar (⌘F)", en: "Find & Replace (⌘F)")
        ) { toggleFindAndReplace() }

        deckStatsPopoverButton
    }

    // MARK: - Controles Reutilizables de la Cinta

    private var formatPainterButton: some View {
        PreviewRibbonToggleButton(
            "paintbrush.pointed",
            isOn: copiedFormatStyle != nil,
            accentColor: accentColor,
            help: copiedFormatStyle != nil
                ? loc.text(es: "Copiar formato activo — hacé clic en otro cuadro para aplicar (clic de nuevo para cancelar)", en: "Format Painter active — click another box/shape to apply (click again to cancel)")
                : loc.text(es: "Copiar formato del cuadro seleccionado", en: "Format Painter: copy style from selected box"),
            disabled: copiedFormatStyle == nil && selectedBox == nil
        ) {
            toggleFormatPainter()
        }
    }

    private var layoutGalleryButton: some View {
        PreviewRibbonPillButton(
            loc.text(es: "Diseño", en: "Layout"),
            systemName: "plus.rectangle.on.rectangle",
            variant: showLayoutGalleryPopover ? .active : .standard,
            accentColor: accentColor,
            help: loc.text(es: "Galería de 7 diseños de diapositiva (agregar o aplicar)", en: "Slide Layout Gallery (7 visual layouts)")
        ) {
            showLayoutGalleryPopover.toggle()
        }
        .popover(isPresented: $showLayoutGalleryPopover, arrowEdge: .bottom) {
            layoutGalleryPopover
        }
    }

    private func fontControlsControl(box: PPTXTextBox?, disabled: Bool) -> some View {
        PreviewFontControls(
            selectedFamilyName: activeBoxFontFamilyName,
            fontSize: box?.fontSizePt ?? 18,
            availableFamilies: PreviewFontFamily.allCases,
            availableSizes: Self.fontSizes,
            minSize: 8,
            maxSize: 72,
            disabled: disabled,
            accentColor: accentColor,
            onSelectFamilyName: { newFamily in
                mutateSelectedBox {
                    $0.fontFamily = (newFamily == PreviewFontFamily.system.familyName) ? nil : newFamily
                }
            },
            onSelectSize: { newSize in
                mutateSelectedBox { $0.fontSizePt = min(72, max(8, newSize)) }
            },
            onDecreaseSize: {
                mutateSelectedBox {
                    $0.fontSizePt = PreviewFontControls.previousSize(from: $0.fontSizePt, in: Self.fontSizes, minSize: 8)
                }
            },
            onIncreaseSize: {
                mutateSelectedBox {
                    $0.fontSizePt = PreviewFontControls.nextSize(from: $0.fontSizePt, in: Self.fontSizes, maxSize: 72)
                }
            }
        )
    }

    @ViewBuilder
    private func textFormatButtons(box: PPTXTextBox?, disabled: Bool) -> some View {
        PreviewRibbonToggleButton(
            character: "B",
            bold: true,
            isOn: box?.isBold ?? false,
            accentColor: accentColor,
            help: loc.text(es: "Negrita", en: "Bold"),
            disabled: disabled
        ) { mutateSelectedBox { $0.isBold.toggle() } }

        PreviewRibbonToggleButton(
            character: "I",
            italic: true,
            isOn: box?.isItalic ?? false,
            accentColor: accentColor,
            help: loc.text(es: "Cursiva", en: "Italic"),
            disabled: disabled
        ) { mutateSelectedBox { $0.isItalic.toggle() } }

        PreviewRibbonToggleButton(
            character: "U",
            underline: true,
            isOn: box?.isUnderline ?? false,
            accentColor: accentColor,
            help: loc.text(es: "Subrayado", en: "Underline"),
            disabled: disabled
        ) { mutateSelectedBox { $0.isUnderline.toggle() } }

        PreviewRibbonToggleButton(
            character: "S",
            strikethrough: true,
            isOn: box?.isStrikethrough ?? false,
            accentColor: accentColor,
            help: loc.text(es: "Tachado", en: "Strikethrough"),
            disabled: disabled
        ) { mutateSelectedBox { $0.isStrikethrough.toggle() } }
    }

    private func textColorPickerControl(box: PPTXTextBox?, disabled: Bool) -> some View {
        PreviewRibbonColorPicker(
            systemName: "textformat",
            selectedHex: box?.textColorHex,
            swatches: PreviewColorSwatch.textPalette,
            allowNone: true,
            noneTitle: loc.text(es: "Color automático", en: "Automatic Color"),
            allowCustomColor: true,
            help: loc.text(es: "Color de texto", en: "Text Color"),
            disabled: disabled,
            onSelect: { swatch in
                mutateSelectedBox { $0.textColorHex = swatch.hex }
            },
            onSelectCustomColor: { _, hex in
                mutateSelectedBox { $0.textColorHex = hex }
            },
            onClear: {
                mutateSelectedBox { $0.textColorHex = nil }
            }
        )
    }

    @ViewBuilder
    private func paragraphControls(box: PPTXTextBox?, disabled: Bool) -> some View {
        PreviewRibbonIconButton(
            "text.alignleft",
            active: box?.alignment == .leading,
            accentColor: accentColor,
            help: loc.text(es: "Alinear a la izquierda", en: "Align Left"),
            disabled: disabled
        ) { mutateSelectedBox { $0.alignment = .leading } }

        PreviewRibbonIconButton(
            "text.aligncenter",
            active: box?.alignment == .center,
            accentColor: accentColor,
            help: loc.text(es: "Centrar", en: "Align Center"),
            disabled: disabled
        ) { mutateSelectedBox { $0.alignment = .center } }

        PreviewRibbonIconButton(
            "text.alignright",
            active: box?.alignment == .trailing,
            accentColor: accentColor,
            help: loc.text(es: "Alinear a la derecha", en: "Align Right"),
            disabled: disabled
        ) { mutateSelectedBox { $0.alignment = .trailing } }

        PreviewRibbonIconButton(
            "list.bullet",
            active: box?.isBulleted ?? false,
            accentColor: accentColor,
            help: loc.text(es: "Lista con viñetas", en: "Toggle Bullet List"),
            disabled: disabled
        ) { mutateSelectedBox { $0.isBulleted.toggle() } }

        PreviewRibbonIconButton(
            "text.badge.plus",
            accentColor: accentColor,
            help: loc.text(es: "Agregar elemento con viñeta", en: "Add Bullet Item"),
            disabled: activeSlide == nil || showSlideSorterGrid
        ) { addBulletItemToCurrentSlide() }

        PreviewRibbonMenu(
            nil,
            systemName: "arrow.up.and.down.text.horizontal",
            accentColor: accentColor,
            help: loc.text(es: "Interlineado", en: "Line Spacing"),
            disabled: disabled
        ) {
            ForEach(Self.lineSpacingPresets, id: \.self) { mult in
                Button {
                    mutateSelectedBox { $0.lineSpacingMultiplier = mult }
                } label: {
                    HStack {
                        Text(String(format: "%.2g×", mult))
                        if abs((box?.lineSpacingMultiplier ?? 1.15) - mult) < 0.04 {
                            Image(systemName: "checkmark")
                        }
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var drawingInsertControls: some View {
        let disabled = (activeSlide == nil || showSlideSorterGrid)

        PreviewRibbonIconButton(
            "textbox",
            accentColor: accentColor,
            help: loc.text(es: "Insertar cuadro de texto", en: "Insert Text Box"),
            disabled: disabled
        ) { addTextBoxToCurrentSlide() }

        PreviewRibbonIconButton(
            "photo.badge.plus",
            accentColor: accentColor,
            help: loc.text(es: "Insertar imagen…", en: "Insert Image…"),
            disabled: disabled
        ) { insertImageIntoCurrentSlide() }

        PreviewRibbonMenu(
            nil,
            systemName: "square.on.circle",
            accentColor: accentColor,
            help: loc.text(es: "Insertar forma", en: "Insert Shape"),
            disabled: disabled
        ) {
            Button { insertShape(.rectangle) } label: {
                Label(loc.text(es: "Rectángulo", en: "Rectangle"), systemImage: "rectangle")
            }
            Button { insertShape(.roundedRectangle) } label: {
                Label(loc.text(es: "Rectángulo redondeado", en: "Rounded Box"), systemImage: "rectangle.roundedtop")
            }
            Button { insertShape(.ellipse) } label: {
                Label(loc.text(es: "Círculo / Óvalo", en: "Circle / Oval"), systemImage: "circle")
            }
            Button { insertShape(.rightArrow) } label: {
                Label(loc.text(es: "Flecha derecha", en: "Right Arrow"), systemImage: "arrow.right")
            }
            Button { insertShape(.callout) } label: {
                Label(loc.text(es: "Bocadillo / Llamada", en: "Speech Callout"), systemImage: "bubble.left")
            }
            Divider()
            Button { insertShape(.horizontalLine) } label: {
                Label(loc.text(es: "Línea divisoria horizontal", en: "Horizontal Line / Divider"), systemImage: "minus")
            }
        }

        PreviewRibbonIconButton(
            "tablecells.badge.ellipsis",
            active: showInsertTablePopover,
            accentColor: accentColor,
            help: loc.text(es: "Insertar tabla editable en la diapositiva", en: "Insert Editable Mini Table"),
            disabled: disabled
        ) {
            showInsertTablePopover.toggle()
        }
        .popover(isPresented: $showInsertTablePopover, arrowEdge: .bottom) {
            insertTablePopover
        }
    }

    private var boxVisualStyleButton: some View {
        PreviewRibbonIconButton(
            "slider.horizontal.below.square.and.square.filled",
            active: showBoxStylePopover,
            accentColor: accentColor,
            help: loc.text(es: "Estilo de forma/cuadro (relleno, borde, radio, opacidad, sombra)", en: "Shape & Box Visual Styling (Fill, Border, Radius, Opacity, Shadow)"),
            disabled: (selectedBox == nil && selectedImageID == nil) || showSlideSorterGrid
        ) {
            showBoxStylePopover.toggle()
        }
        .popover(isPresented: $showBoxStylePopover, arrowEdge: .bottom) {
            boxVisualStylePopover
        }
    }

    private var rotateElementMenuControl: some View {
        PreviewRibbonMenu(
            nil,
            systemName: "rotate.right",
            accentColor: accentColor,
            help: loc.text(es: "Rotar elemento seleccionado", en: "Rotate Selected Element"),
            disabled: activeSelectionTarget == nil || showSlideSorterGrid
        ) {
            Button { rotateSelectedElement(delta: -15) } label: {
                Label(loc.text(es: "Rotar -15°", en: "Rotate -15°"), systemImage: "rotate.left")
            }
            Button { rotateSelectedElement(delta: 15) } label: {
                Label(loc.text(es: "Rotar +15°", en: "Rotate +15°"), systemImage: "rotate.right")
            }
            Button { rotateSelectedElement(delta: 90) } label: {
                Label(loc.text(es: "Rotar 90°", en: "Rotate 90°"), systemImage: "arrow.clockwise")
            }
            Divider()
            Button { resetSelectedElementRotation() } label: {
                Label(loc.text(es: "Restablecer ángulo (0°)", en: "Reset Angle (0°)"), systemImage: "arrow.uturn.backward")
            }
        }
    }

    private var arrangeZOrderMenuControl: some View {
        PreviewRibbonMenu(
            nil,
            systemName: "square.3.layers.3d",
            accentColor: accentColor,
            help: loc.text(es: "Organizar orden Z (capas)", en: "Arrange Z-Order (Layers)"),
            disabled: selectedBox == nil || showSlideSorterGrid
        ) {
            Button { reorderSelectedBoxZOrder(.bringToFront) } label: {
                Label(loc.text(es: "Traer al frente", en: "Bring to Front"), systemImage: "square.3.layers.3d.top.filled")
            }
            Button { reorderSelectedBoxZOrder(.bringForward) } label: {
                Label(loc.text(es: "Traer adelante", en: "Bring Forward"), systemImage: "arrow.up.to.line")
            }
            Button { reorderSelectedBoxZOrder(.sendBackward) } label: {
                Label(loc.text(es: "Enviar atrás", en: "Send Backward"), systemImage: "arrow.down.to.line")
            }
            Button { reorderSelectedBoxZOrder(.sendToBack) } label: {
                Label(loc.text(es: "Enviar al fondo", en: "Send to Back"), systemImage: "square.3.layers.3d.bottom.filled")
            }
        }
    }

    private var alignObjectsMenuControl: some View {
        PreviewRibbonMenu(
            nil,
            systemName: "align.horizontal.center",
            accentColor: accentColor,
            help: loc.text(es: "Alinear objeto en la diapositiva", en: "Align Object on Slide"),
            disabled: activeSelectionTarget == nil || showSlideSorterGrid
        ) {
            Button { alignSelectedElement(.left) } label: {
                Label(loc.text(es: "Alinear a la izquierda", en: "Align Left"), systemImage: "align.horizontal.left")
            }
            Button { alignSelectedElement(.center) } label: {
                Label(loc.text(es: "Centrar horizontalmente", en: "Align Center"), systemImage: "align.horizontal.center")
            }
            Button { alignSelectedElement(.right) } label: {
                Label(loc.text(es: "Alinear a la derecha", en: "Align Right"), systemImage: "align.horizontal.right")
            }
            Divider()
            Button { alignSelectedElement(.top) } label: {
                Label(loc.text(es: "Alinear arriba", en: "Align Top"), systemImage: "align.vertical.top")
            }
            Button { alignSelectedElement(.middle) } label: {
                Label(loc.text(es: "Centrar verticalmente", en: "Align Middle"), systemImage: "align.vertical.center")
            }
            Button { alignSelectedElement(.bottom) } label: {
                Label(loc.text(es: "Alinear abajo", en: "Align Bottom"), systemImage: "align.vertical.bottom")
            }
        }
    }

    private var backgroundPopoverButton: some View {
        PreviewRibbonPillButton(
            loc.text(es: "Fondo", en: "Background"),
            systemName: "rectangle.fill",
            variant: showBackgroundPopover ? .active : .standard,
            accentColor: accentColor,
            help: loc.text(es: "Color sólido o fondo degradado de diapositiva", en: "Solid or Gradient Slide Background"),
            disabled: activeSlide == nil
        ) {
            if let grad = activeSlide?.gradientBackground {
                backgroundPopoverTab = 1
                if let c1 = OfficeColorCodec.swiftUIColor(fromHex: grad.startHex) { customGradientStartColor = c1 }
                if let c2 = OfficeColorCodec.swiftUIColor(fromHex: grad.endHex) { customGradientEndColor = c2 }
                customGradientAngle = grad.angleDegrees
            } else {
                backgroundPopoverTab = 0
            }
            showBackgroundPopover.toggle()
        }
        .popover(isPresented: $showBackgroundPopover, arrowEdge: .bottom) {
            backgroundPopover
        }
    }

    private var themePresetMenuControl: some View {
        PreviewRibbonMenu(
            loc.text(es: "Tema", en: "Theme"),
            systemName: "paintpalette",
            accentColor: accentColor,
            help: loc.text(es: "Aplicar tema visual", en: "Apply Theme Preset"),
            disabled: activeSlide == nil
        ) {
            Section(loc.text(es: "Diapositiva actual", en: "Current Slide")) {
                ForEach(PPTXThemePreset.allCases) { preset in
                    Button(preset.localizedName) { applyThemePreset(preset, allSlides: false) }
                }
            }
            Divider()
            Section(loc.text(es: "Todas las diapositivas", en: "All Slides")) {
                ForEach(PPTXThemePreset.allCases) { preset in
                    Button(preset.localizedName) { applyThemePreset(preset, allSlides: true) }
                }
            }
        }
    }

    private var transitionMenuControl: some View {
        let current = activeSlide?.transition ?? .none
        return PreviewRibbonMenu(
            loc.text(es: "Transición", en: "Transition"),
            systemName: "sparkles.rectangle.stack",
            active: current != .none,
            accentColor: accentColor,
            help: loc.text(es: "Transición de diapositiva en modo presentación", en: "Slide Transition for Slideshow"),
            disabled: activeSlide == nil
        ) {
            Section(loc.text(es: "Esta diapositiva", en: "Current Slide")) {
                ForEach(PPTXSlideTransition.allCases) { trans in
                    Button {
                        setSlideTransition(trans, allSlides: false)
                    } label: {
                        HStack {
                            Text(localizedTransitionName(trans))
                            if current == trans { Image(systemName: "checkmark") }
                        }
                    }
                }
            }
            Divider()
            Section(loc.text(es: "Aplicar a todas", en: "Apply to All Slides")) {
                ForEach(PPTXSlideTransition.allCases) { trans in
                    Button(localizedTransitionName(trans)) {
                        setSlideTransition(trans, allSlides: true)
                    }
                }
            }
        }
    }

    private var aspectRatioMenuControl: some View {
        PreviewRibbonMenu(
            presentation?.aspectRatioLabel ?? "16:9",
            systemName: "aspectratio",
            accentColor: accentColor,
            help: loc.text(es: "Relación de aspecto (16:9 / 4:3)", en: "Slide Aspect Ratio (16:9 / 4:3)")
        ) {
            Button { setAspectRatio(fourByThree: false) } label: {
                HStack {
                    Text(loc.text(es: "Panorámica 16:9", en: "Widescreen 16:9"))
                    if presentation?.isFourByThreeAspect == false { Image(systemName: "checkmark") }
                }
            }
            Button { setAspectRatio(fourByThree: true) } label: {
                HStack {
                    Text(loc.text(es: "Estándar 4:3", en: "Standard 4:3"))
                    if presentation?.isFourByThreeAspect == true { Image(systemName: "checkmark") }
                }
            }
        }
    }

    private var headerFooterPopoverButton: some View {
        PreviewRibbonIconButton(
            "number.square",
            active: (presentation?.showSlideNumbers ?? false) || !(presentation?.footerText.isEmpty ?? true),
            accentColor: accentColor,
            help: loc.text(es: "Números de diapositiva y pie de página en toda la presentación", en: "Slide Numbers & Footer Across Deck")
        ) {
            showHeaderFooterPopover.toggle()
        }
        .popover(isPresented: $showHeaderFooterPopover, arrowEdge: .bottom) {
            headerFooterPopover
        }
    }

    private var replaceFontButton: some View {
        PreviewRibbonIconButton(
            "character.cursor.ibeam",
            active: showReplaceFontPopover,
            accentColor: accentColor,
            help: loc.text(es: "Reemplazar fuente en toda la presentación", en: "Replace Font Across Entire Deck")
        ) {
            replaceFontSource = "__ALL__"
            showReplaceFontPopover.toggle()
        }
        .popover(isPresented: $showReplaceFontPopover, arrowEdge: .bottom) {
            replaceFontPopover
        }
    }

    private var deckStatsPopoverButton: some View {
        PreviewRibbonIconButton(
            "chart.bar.doc.horizontal",
            active: showStatsPopover,
            accentColor: accentColor,
            help: loc.text(es: "Estadísticas y legibilidad de la presentación", en: "Deck & Slide Readability Stats")
        ) {
            showStatsPopover.toggle()
        }
        .popover(isPresented: $showStatsPopover, arrowEdge: .bottom) {
            deckStatisticsPopover
        }
    }

    private var copyActionMenuControl: some View {
        PreviewCopyActionMenu(
            help: loc.text(es: "Opciones para copiar", en: "Copy options")
        ) {
            if isEditorActive {
                Button { copySelectedBoxText() } label: {
                    Label(loc.text(es: "Copiar texto del cuadro seleccionado", en: "Copy Selected Box Text"), systemImage: "text.cursor")
                }
                .disabled(selectedBox == nil)

                Button { cutSelectedBoxText() } label: {
                    Label(loc.text(es: "Cortar texto del cuadro seleccionado", en: "Cut Selected Box Text"), systemImage: "scissors")
                }
                .disabled(selectedBox == nil)

                Button { pasteTextIntoSlide() } label: {
                    Label(loc.text(es: "Pegar texto en la diapositiva", en: "Paste Text into Slide"), systemImage: "doc.on.clipboard")
                }

                Divider()
            }

            Button { copyCurrentSlideText() } label: {
                Label(loc.text(es: "Copiar texto de la diapositiva", en: "Copy Slide Text"), systemImage: "text.document")
            }
            .disabled(activeSlide == nil)

            Button { copyAllSlidesOutline() } label: {
                Label(loc.text(es: "Copiar esquema de todas las diapositivas", en: "Copy All Slides Outline"), systemImage: "list.bullet.rectangle.portrait")
            }
            .disabled(presentation == nil)

            if let slide = activeSlide, slide.hasSpeakerNotes {
                Button { copySpeakerNotes() } label: {
                    Label(loc.text(es: "Copiar notas del orador", en: "Copy Speaker Notes"), systemImage: "note.text")
                }
            }

            Divider()

            Button { copyCurrentSlideAsPNG() } label: {
                Label(loc.text(es: "Copiar diapositiva como PNG", en: "Copy Slide as PNG"), systemImage: "photo.on.rectangle")
            }
            .disabled(activeSlide == nil)

            Button { copyFilePath() } label: {
                Label(loc.text(es: "Copiar ruta del archivo", en: "Copy File Path"), systemImage: "link")
            }
        }
    }

    @ViewBuilder
    private var compactModeSwitcher: some View {
        if !isLegacyBinaryFormat && officePrefs.isOfficeEditingEnabled {
            HStack(spacing: 2) {
                PreviewRibbonPillButton(
                    loc.text(es: "Original", en: "Original"),
                    systemName: "eye",
                    variant: showOriginalQuickLook ? .active : .subtle,
                    accentColor: accentColor,
                    help: loc.text(es: "Ver diseño original (Quick Look)", en: "Original View (Quick Look)")
                ) {
                    showOriginalQuickLook = true
                }

                PreviewRibbonPillButton(
                    loc.text(es: "Editor", en: "Editor"),
                    systemName: "pencil.and.outline",
                    variant: !showOriginalQuickLook ? .active : .subtle,
                    accentColor: accentColor,
                    badgeDot: (showOriginalQuickLook && hasUnsavedChanges) ? PreviewRibbonPalette.dirtyIndicatorColor : nil,
                    help: loc.text(es: "Editar presentación en vivo", en: "Edit presentation live")
                ) {
                    showOriginalQuickLook = false
                }
            }
            .padding(2)
            .background(
                RoundedRectangle(cornerRadius: PreviewRibbonPalette.controlCornerRadius(for: ribbonStyle) + 1, style: .continuous)
                    .fill(PreviewRibbonPalette.controlFill(for: ribbonStyle, hovered: false, pressed: false))
            )
            .overlay(
                RoundedRectangle(cornerRadius: PreviewRibbonPalette.controlCornerRadius(for: ribbonStyle) + 1, style: .continuous)
                    .strokeBorder(PreviewRibbonPalette.cardBorder(for: ribbonStyle), lineWidth: 0.75)
            )
        } else {
            HStack(spacing: 4) {
                Image(systemName: "lock.fill")
                    .font(.system(size: 10, weight: .semibold))
                Text(loc.text(es: "Solo lectura", en: "Read-Only"))
                    .font(.system(size: 11, weight: .medium))
            }
            .foregroundStyle(PreviewRibbonPalette.secondaryInkColor(for: ribbonStyle))
            .padding(.horizontal, 8)
            .frame(height: PreviewRibbonPalette.controlHeight)
            .background(
                RoundedRectangle(cornerRadius: PreviewRibbonPalette.controlCornerRadius(for: ribbonStyle), style: .continuous)
                    .fill(PreviewRibbonPalette.controlFill(for: ribbonStyle, hovered: false, pressed: false))
            )
        }
    }

    // MARK: - Menú Categorizado «Herramientas»

    @ViewBuilder
    private var moreToolsMenuContent: some View {
        if isEditorActive {
            Section(loc.text(es: "Diapositivas y secciones", en: "Slides & Sections")) {
                Button {
                    layoutGalleryApplyToCurrent = false
                    showLayoutGalleryPopover = true
                } label: {
                    Label(loc.text(es: "Galería de diseños (7 layouts)…", en: "Slide Layout Gallery (7 Layouts)…"), systemImage: "rectangle.3.group")
                }

                Button { duplicateCurrentSlide() } label: {
                    Label(loc.text(es: "Duplicar diapositiva actual", en: "Duplicate Current Slide"), systemImage: "square.on.square")
                }
                .disabled(activeSlide == nil)

                Button { toggleHideCurrentSlide() } label: {
                    Label(
                        (activeSlide?.isHidden ?? false)
                            ? loc.text(es: "Mostrar diapositiva en presentación", en: "Unhide Slide in Slideshow")
                            : loc.text(es: "Ocultar / omitir diapositiva", en: "Hide / Skip Slide"),
                        systemImage: (activeSlide?.isHidden ?? false) ? "eye" : "eye.slash"
                    )
                }
                .disabled(activeSlide == nil)

                Button {
                    sectionInputText = activeSlide?.sectionTitle ?? ""
                    showSectionPopover = true
                } label: {
                    Label(loc.text(es: "Definir encabezado de sección…", en: "Set Slide Section Header…"), systemImage: "bookmark")
                }
                .disabled(activeSlide == nil)

                Button { moveSlide(at: safeSlideIndex, direction: -1) } label: {
                    Label(loc.text(es: "Mover diapositiva arriba", en: "Move Slide Up"), systemImage: "arrow.up.square")
                }
                .disabled(safeSlideIndex <= 0)

                Button { moveSlide(at: safeSlideIndex, direction: 1) } label: {
                    Label(loc.text(es: "Mover diapositiva abajo", en: "Move Slide Down"), systemImage: "arrow.down.square")
                }
                .disabled(safeSlideIndex >= ((presentation?.slides.count ?? 1) - 1))

                Button(role: .destructive) { deleteCurrentSlide() } label: {
                    Label(loc.text(es: "Eliminar diapositiva actual", en: "Delete Current Slide"), systemImage: "trash")
                }
                .disabled((presentation?.slides.count ?? 0) <= 1)
            }

            Divider()

            Section(loc.text(es: "Elementos, tablas y estilo", en: "Elements, Tables & Styling")) {
                Button { duplicateSelectedTextBox() } label: {
                    Label(loc.text(es: "Duplicar cuadro / forma seleccionada", en: "Duplicate Selected Box / Shape"), systemImage: "plus.square.on.square")
                }
                .disabled(selectedBox == nil)

                Button { deleteSelectedElement() } label: {
                    Label(loc.text(es: "Eliminar elemento seleccionado", en: "Delete Selected Element"), systemImage: "xmark.rectangle")
                }
                .disabled(activeSelectionTarget == nil)

                Button { autoFitSelectedBoxText() } label: {
                    Label(loc.text(es: "Autoajustar texto al cuadro", en: "Auto-Fit Text to Box"), systemImage: "text.viewfinder")
                }
                .disabled(selectedBox == nil)

                Button {
                    replaceFontSource = "__ALL__"
                    showReplaceFontPopover = true
                } label: {
                    Label(loc.text(es: "Reemplazar fuente en toda la presentación…", en: "Replace Font Across Entire Deck…"), systemImage: "character.cursor.ibeam")
                }

                Button { showHeaderFooterPopover = true } label: {
                    Label(loc.text(es: "Números de diapositiva y pie de página…", en: "Slide Numbers & Deck Footer…"), systemImage: "number.square")
                }

                Menu(loc.text(es: "Transformar mayúsculas/minúsculas", en: "Transform Text Case")) {
                    Button(loc.text(es: "MAYÚSCULAS", en: "UPPERCASE")) { mutateSelectedBox { $0.text = $0.text.uppercased() } }
                    Button(loc.text(es: "minúsculas", en: "lowercase")) { mutateSelectedBox { $0.text = $0.text.lowercased() } }
                    Button(loc.text(es: "Tipo Título", en: "Title Case")) { mutateSelectedBox { $0.text = $0.text.localizedCapitalized } }
                }
                .disabled(selectedBox == nil)
            }

            Divider()
        }

        if presentation != nil {
            Section(loc.text(es: "Navegación y presentación", en: "Navigation & Slideshow")) {
                Button { goToSlide(index: 0) } label: {
                    Label(loc.text(es: "Primera diapositiva", en: "First Slide"), systemImage: "backward.end")
                }
                .disabled(safeSlideIndex <= 0)

                Button { goToSlide(index: (presentation?.slides.count ?? 1) - 1) } label: {
                    Label(loc.text(es: "Última diapositiva", en: "Last Slide"), systemImage: "forward.end")
                }
                .disabled(safeSlideIndex >= ((presentation?.slides.count ?? 1) - 1))

                Button {
                    jumpToSlideInput = "\(safeSlideIndex + 1)"
                    showJumpToSlidePopover = true
                } label: {
                    Label(loc.text(es: "Ir a diapositiva…", en: "Jump to Slide…"), systemImage: "arrow.right.to.line")
                }

                Button { startSlideshow() } label: {
                    Label(loc.text(es: "Iniciar presentación (puntero láser + cronómetro)", en: "Start Slideshow (Laser + Timer)"), systemImage: "play.rectangle.fill")
                }
            }

            Divider()

            Section(loc.text(es: "Exportar e imprimir", en: "Export & Print")) {
                Button { exportCurrentSlideAsPNG() } label: {
                    Label(loc.text(es: "Exportar diapositiva actual como PNG…", en: "Export Current Slide as PNG…"), systemImage: "photo")
                }
                .disabled(activeSlide == nil)

                Button { exportAllSlidesAsPNGFolder() } label: {
                    Label(loc.text(es: "Exportar todas las diapositivas como carpeta PNG (1920×1080)…", en: "Export All Slides as PNG Folder (1920×1080)…"), systemImage: "folder.badge.plus")
                }

                Button { exportDeckAsPDF() } label: {
                    Label(loc.text(es: "Exportar presentación como PDF…", en: "Export Deck as PDF…"), systemImage: "doc.richtext")
                }

                Button { exportHandoutPDF(slidesPerPage: 2) } label: {
                    Label(loc.text(es: "Exportar PDF de folleto (2 diapositivas/pág. con notas)…", en: "Export Handout PDF (2 Slides/Page + Notes)…"), systemImage: "rectangle.grid.1x2")
                }

                Button { exportHandoutPDF(slidesPerPage: 4) } label: {
                    Label(loc.text(es: "Exportar PDF de folleto (4 diapositivas/pág.)…", en: "Export Handout PDF (4 Slides/Page)…"), systemImage: "rectangle.grid.2x2")
                }

                Button { exportDeckOutlineAsMarkdown() } label: {
                    Label(loc.text(es: "Exportar esquema como Markdown (.md)…", en: "Export Deck Outline as Markdown (.md)…"), systemImage: "doc.plaintext")
                }

                Divider()

                Button { printPresentation() } label: {
                    Label(loc.text(es: "Imprimir presentación… (⌘P)", en: "Print Presentation… (⌘P)"), systemImage: "printer")
                }

                Button { showStatsPopover = true } label: {
                    Label(loc.text(es: "Estadísticas y legibilidad", en: "Deck & Readability Stats"), systemImage: "chart.bar.doc.horizontal")
                }
            }
        }
    }

    // MARK: - Barra Inline de Buscar y Reemplazar (⌘F)

    private var findAndReplaceBar: some View {
        VStack(spacing: 0) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    PreviewRibbonSearchField(
                        text: $searchQuery,
                        placeholder: loc.text(es: "Buscar en diapositivas…", en: "Find across slides…"),
                        matchStatus: searchMatchStatus,
                        width: 170,
                        onSubmit: { jumpToSearchMatch(step: 1) },
                        onPrevious: { jumpToSearchMatch(step: -1) },
                        onNext: { jumpToSearchMatch(step: 1) },
                        onClear: { activeMatchCursor = 0 }
                    )
                    .focused($isSearchFocused)

                    HStack(spacing: 5) {
                        Image(systemName: "arrow.triangle.2.circlepath")
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundStyle(.secondary)
                        TextField(
                            loc.text(es: "Reemplazar con…", en: "Replace with…"),
                            text: $replaceQuery
                        )
                        .textFieldStyle(.plain)
                        .font(.system(size: PreviewRibbonPalette.labelFontSize))
                        .frame(width: 150)
                        .onSubmit { replaceCurrentMatch() }
                    }
                    .padding(.horizontal, 8)
                    .frame(height: PreviewRibbonPalette.controlHeight)
                    .background(
                        RoundedRectangle(cornerRadius: PreviewRibbonPalette.inputCornerRadius(for: ribbonStyle), style: .continuous)
                            .fill(Color.white)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: PreviewRibbonPalette.inputCornerRadius(for: ribbonStyle), style: .continuous)
                            .strokeBorder(PreviewRibbonPalette.inputBorder(for: ribbonStyle, hovered: false), lineWidth: 0.75)
                    )

                    PreviewRibbonToggleButton(
                        character: "Aa",
                        isOn: searchCaseSensitive,
                        accentColor: accentColor,
                        help: loc.text(es: "Distinguir mayúsculas y minúsculas", en: "Match Case")
                    ) { searchCaseSensitive.toggle() }

                    PreviewRibbonPillButton(
                        loc.text(es: "Reemplazar", en: "Replace"),
                        variant: .standard,
                        accentColor: accentColor,
                        help: loc.text(es: "Reemplazar coincidencia actual", en: "Replace current match"),
                        disabled: searchMatches.isEmpty
                    ) { replaceCurrentMatch() }

                    PreviewRibbonPillButton(
                        loc.text(es: "Reemplazar todo", en: "Replace All"),
                        variant: .standard,
                        accentColor: accentColor,
                        help: loc.text(es: "Reemplazar en todas las diapositivas", en: "Replace across all slides"),
                        disabled: searchMatches.isEmpty
                    ) { replaceAllMatches() }

                    PreviewRibbonIconButton(
                        "xmark",
                        accentColor: accentColor,
                        help: loc.text(es: "Cerrar búsqueda", en: "Close Find & Replace")
                    ) { showFindReplaceBar = false }
                }
                .padding(.horizontal, PreviewRibbonPalette.rowHorizontalPadding)
                .padding(.vertical, 6)
            }
            .background(Color.white)

            Divider()
        }
    }

    // MARK: - Área de Contenido Principal (Siempre Light Chrome)

    @ViewBuilder
    private var mainContentArea: some View {
        if isLegacyBinaryFormat || !officePrefs.isOfficeEditingEnabled || showOriginalQuickLook {
            VStack(spacing: 0) {
                if isLegacyBinaryFormat {
                    HStack(spacing: 6) {
                        Image(systemName: "info.circle.fill")
                            .foregroundStyle(.orange)
                        Text(loc.text(
                            es: "Formato antiguo (.\(fileURL.pathExtension.lowercased())) en solo lectura. Usá «Enviar a Drive» arriba para editarlo en Google Slides.",
                            en: "Legacy format (.\(fileURL.pathExtension.lowercased())) shown read-only. Click \"Send to Drive\" above to edit it live in Google Slides."
                        ))
                        .font(.system(size: 11.5))
                        .foregroundStyle(Color(white: 0.16))
                        Spacer()
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(Color.orange.opacity(0.12))
                    Divider()
                }
                NativeQLPreviewRepresentable(fileURL: fileURL)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        } else if isLoading {
            VStack(spacing: 10) {
                ProgressView()
                    .controlSize(.small)
                Text(loc.text(es: "Cargando presentación…", en: "Loading presentation…"))
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(lightStageBackground)
        } else if let loadError {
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
            .background(lightStageBackground)
        } else if let pres = presentation {
            if showSlideSorterGrid {
                slideSorterGridView(presentation: pres)
            } else {
                HStack(spacing: 0) {
                    if showThumbnailsSidebar {
                        slideThumbnailsSidebar(presentation: pres)
                        Divider()
                    }

                    VStack(spacing: 0) {
                        if copiedFormatStyle != nil {
                            formatPainterBanner
                        }
                        slideCanvasStage(presentation: pres)
                        if showSpeakerNotes {
                            Divider()
                            speakerNotesDrawer
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
        }
    }

    private var formatPainterBanner: some View {
        HStack(spacing: 8) {
            Image(systemName: "paintbrush.pointed.fill")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(accentColor)
            Text(loc.text(
                es: "Copiar formato activo — hacé clic en otro cuadro o forma para aplicar el estilo.",
                en: "Format Painter active — click any other text box or shape to apply style."
            ))
            .font(.system(size: 11.5, weight: .medium))
            .foregroundStyle(Color(white: 0.16))
            Spacer()
            Button(loc.text(es: "Cancelar", en: "Cancel")) {
                copiedFormatStyle = nil
            }
            .buttonStyle(.bordered)
            .controlSize(.mini)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 5)
        .background(accentColor.opacity(0.10))
        .overlay(alignment: .bottom) { Divider() }
    }

    // MARK: - Panel Lateral de Miniaturas (Filmstrip con Secciones e Indicador Oculto)

    private func slideThumbnailsSidebar(presentation: PPTXPresentationModel) -> some View {
        VStack(spacing: 0) {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 8) {
                    ForEach(Array(presentation.slides.enumerated()), id: \.element.id) { idx, slide in
                        let isSelected = (idx == safeSlideIndex)
                        let matchesSearch = !searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                            && slide.plainTextSummary.localizedCaseInsensitiveContains(searchQuery)
                        let thumbAspect = presentation.aspectRatio
                        let thumbW: CGFloat = 128
                        let thumbH: CGFloat = max(68, (thumbW / max(1.1, thumbAspect)).rounded())

                        if let section = slide.sectionTitle?.trimmingCharacters(in: .whitespacesAndNewlines), !section.isEmpty {
                            Button {
                                activeSlideIndex = idx
                                sectionInputText = section
                                showSectionPopover = true
                            } label: {
                                HStack(spacing: 4) {
                                    Image(systemName: "bookmark.fill")
                                        .font(.system(size: 8.5))
                                        .foregroundStyle(accentColor)
                                    Text(section.uppercased())
                                        .font(.system(size: 9.5, weight: .bold))
                                        .foregroundStyle(Color(white: 0.32))
                                        .lineLimit(1)
                                    Spacer()
                                }
                                .padding(.horizontal, 6)
                                .padding(.vertical, 3)
                                .background(Color.black.opacity(0.045), in: RoundedRectangle(cornerRadius: 4, style: .continuous))
                            }
                            .buttonStyle(.plain)
                            .padding(.top, idx == 0 ? 0 : 4)
                        }

                        Button {
                            goToSlide(index: idx)
                        } label: {
                            HStack(alignment: .top, spacing: 6) {
                                VStack(spacing: 3) {
                                    Text("\(idx + 1)")
                                        .font(.system(size: 10, weight: isSelected ? .bold : .medium, design: .monospaced))
                                        .foregroundStyle(isSelected ? accentColor : Color(white: 0.42))
                                    if slide.isHidden {
                                        Image(systemName: "eye.slash.fill")
                                            .font(.system(size: 8.5))
                                            .foregroundStyle(.orange)
                                    }
                                    if slide.transition != .none {
                                        Image(systemName: "sparkles")
                                            .font(.system(size: 8))
                                            .foregroundStyle(accentColor.opacity(0.8))
                                    }
                                    if slide.hasSpeakerNotes {
                                        Image(systemName: "note.text")
                                            .font(.system(size: 8.5))
                                            .foregroundStyle(Color(white: 0.48))
                                    }
                                }
                                .frame(width: 18, alignment: .trailing)

                                ZStack {
                                    SlideStaticRenderView(
                                        slide: slide,
                                        slideNumber: idx + 1,
                                        totalSlides: presentation.slides.count,
                                        showSlideNumbers: presentation.showSlideNumbers,
                                        footerText: presentation.footerText,
                                        themeMajorFont: presentation.themeMajorFont,
                                        themeMinorFont: presentation.themeMinorFont,
                                        width: thumbW,
                                        height: thumbH,
                                        isThumbnail: true
                                    )
                                    .opacity(slide.isHidden ? 0.48 : 1.0)

                                    if slide.isHidden {
                                        VStack {
                                            Spacer()
                                            HStack {
                                                Spacer()
                                                Label(loc.text(es: "Oculta", en: "Hidden"), systemImage: "eye.slash")
                                                    .font(.system(size: 8, weight: .bold))
                                                    .foregroundStyle(.white)
                                                    .padding(.horizontal, 5)
                                                    .padding(.vertical, 2)
                                                    .background(Color.black.opacity(0.68), in: Capsule())
                                                    .padding(4)
                                            }
                                        }
                                    }
                                }
                                .frame(width: thumbW, height: thumbH)
                                .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                                        .stroke(
                                            isSelected
                                                ? accentColor
                                                : (matchesSearch ? Color.orange : Color.black.opacity(0.15)),
                                            lineWidth: isSelected ? 2.2 : (matchesSearch ? 1.5 : 0.75)
                                        )
                                )
                                .shadow(color: .black.opacity(0.08), radius: 2, y: 1)
                            }
                        }
                        .buttonStyle(.plain)
                        .contextMenu {
                            Button {
                                activeSlideIndex = idx
                                duplicateCurrentSlide()
                            } label: {
                                Label(loc.text(es: "Duplicar diapositiva", en: "Duplicate Slide"), systemImage: "square.on.square")
                            }
                            Button {
                                activeSlideIndex = idx
                                toggleHideCurrentSlide()
                            } label: {
                                Label(
                                    slide.isHidden
                                        ? loc.text(es: "Mostrar en presentación", en: "Unhide Slide")
                                        : loc.text(es: "Ocultar / omitir diapositiva", en: "Hide / Skip Slide"),
                                    systemImage: slide.isHidden ? "eye" : "eye.slash"
                                )
                            }
                            Button {
                                activeSlideIndex = idx
                                sectionInputText = slide.sectionTitle ?? ""
                                showSectionPopover = true
                            } label: {
                                Label(loc.text(es: "Encabezado de sección…", en: "Set Section Header…"), systemImage: "bookmark")
                            }
                            Divider()
                            Button { moveSlide(at: idx, direction: -1) } label: {
                                Label(loc.text(es: "Mover arriba", en: "Move Up"), systemImage: "arrow.up")
                            }
                            .disabled(idx <= 0)
                            Button { moveSlide(at: idx, direction: 1) } label: {
                                Label(loc.text(es: "Mover abajo", en: "Move Down"), systemImage: "arrow.down")
                            }
                            .disabled(idx >= presentation.slides.count - 1)
                            Divider()
                            Button(role: .destructive) {
                                activeSlideIndex = idx
                                deleteCurrentSlide()
                            } label: {
                                Label(loc.text(es: "Eliminar diapositiva", en: "Delete Slide"), systemImage: "trash")
                            }
                            .disabled(presentation.slides.count <= 1)
                        }
                    }
                }
                .padding(10)
            }

            Divider()

            HStack(spacing: 4) {
                Button {
                    addNewSlide(layout: .titleAndContent)
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "plus")
                            .font(.system(size: 11, weight: .semibold))
                        Text(loc.text(es: "Nueva diapositiva", en: "New Slide"))
                            .font(.system(size: 11, weight: .medium))
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 7)
                }
                .buttonStyle(.plain)
                .foregroundStyle(accentColor)

                Button {
                    sectionInputText = activeSlide?.sectionTitle ?? ""
                    showSectionPopover = true
                } label: {
                    Image(systemName: "bookmark.fill")
                        .font(.system(size: 10.5))
                        .foregroundStyle(Color(white: 0.4))
                        .frame(width: 26, height: 26)
                }
                .buttonStyle(.plain)
                .help(loc.text(es: "Definir sección en diapositiva actual", en: "Set Section Header on Current Slide"))
                .popover(isPresented: $showSectionPopover, arrowEdge: .trailing) {
                    sectionHeaderPopover
                }
            }
            .padding(.horizontal, 6)
            .background(Color.white.opacity(0.9))
        }
        .frame(width: 174)
        .background(lightSidebarBackground)
    }

    // MARK: - Vista Cuadrícula / Clasificador de Diapositivas (Slide Sorter)

    private func slideSorterGridView(presentation: PPTXPresentationModel) -> some View {
        let columns = [GridItem(.adaptive(minimum: 220, maximum: 280), spacing: 18)]
        let aspect = presentation.aspectRatio

        return ScrollView {
            LazyVGrid(columns: columns, spacing: 18) {
                ForEach(Array(presentation.slides.enumerated()), id: \.element.id) { idx, slide in
                    let isSelected = (idx == safeSlideIndex)
                    let cardW: CGFloat = 224
                    let cardH: CGFloat = max(120, (cardW / max(1.1, aspect)).rounded())

                    VStack(alignment: .leading, spacing: 8) {
                        if let sec = slide.sectionTitle?.trimmingCharacters(in: .whitespacesAndNewlines), !sec.isEmpty {
                            Label(sec, systemImage: "bookmark.fill")
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(accentColor)
                                .lineLimit(1)
                        }

                        SlideStaticRenderView(
                            slide: slide,
                            slideNumber: idx + 1,
                            totalSlides: presentation.slides.count,
                            showSlideNumbers: presentation.showSlideNumbers,
                            footerText: presentation.footerText,
                            themeMajorFont: presentation.themeMajorFont,
                            themeMinorFont: presentation.themeMinorFont,
                            width: cardW,
                            height: cardH,
                            isThumbnail: true
                        )
                        .opacity(slide.isHidden ? 0.5 : 1.0)
                        .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 7, style: .continuous)
                                .stroke(isSelected ? accentColor : Color.black.opacity(0.14), lineWidth: isSelected ? 2.5 : 1)
                        )
                        .shadow(color: .black.opacity(0.10), radius: 5, y: 2)
                        .contentShape(Rectangle())
                        .onTapGesture(count: 2) {
                            goToSlide(index: idx)
                            showSlideSorterGrid = false
                        }
                        .onTapGesture(count: 1) {
                            goToSlide(index: idx)
                        }

                        HStack(spacing: 6) {
                            Text("#\(idx + 1)")
                                .font(.system(size: 11, weight: .bold, design: .monospaced))
                                .foregroundStyle(isSelected ? accentColor : .secondary)

                            Text(slide.summaryTitle.isEmpty
                                ? loc.text(es: "Sin título", en: "Untitled")
                                : slide.summaryTitle)
                                .font(.system(size: 11.5, weight: .medium))
                                .foregroundStyle(Color(white: 0.14))
                                .lineLimit(1)

                            Spacer()

                            HStack(spacing: 3) {
                                Button {
                                    activeSlideIndex = idx
                                    toggleHideCurrentSlide()
                                } label: {
                                    Image(systemName: slide.isHidden ? "eye.slash.fill" : "eye")
                                        .font(.system(size: 10, weight: .semibold))
                                        .foregroundStyle(slide.isHidden ? Color.orange : Color.secondary)
                                        .frame(width: 20, height: 20)
                                }
                                .buttonStyle(.plain)
                                .help(loc.text(es: "Ocultar / mostrar", en: "Hide / Unhide"))

                                Button { moveSlide(at: idx, direction: -1) } label: {
                                    Image(systemName: "arrow.left")
                                        .font(.system(size: 10, weight: .semibold))
                                        .frame(width: 20, height: 20)
                                }
                                .buttonStyle(.plain)
                                .disabled(idx <= 0)
                                .opacity(idx <= 0 ? 0.35 : 0.85)

                                Button { moveSlide(at: idx, direction: 1) } label: {
                                    Image(systemName: "arrow.right")
                                        .font(.system(size: 10, weight: .semibold))
                                        .frame(width: 20, height: 20)
                                }
                                .buttonStyle(.plain)
                                .disabled(idx >= presentation.slides.count - 1)
                                .opacity(idx >= presentation.slides.count - 1 ? 0.35 : 0.85)

                                Button {
                                    activeSlideIndex = idx
                                    duplicateCurrentSlide()
                                } label: {
                                    Image(systemName: "square.on.square")
                                        .font(.system(size: 10, weight: .semibold))
                                        .frame(width: 20, height: 20)
                                }
                                .buttonStyle(.plain)

                                Button {
                                    activeSlideIndex = idx
                                    deleteCurrentSlide()
                                } label: {
                                    Image(systemName: "trash")
                                        .font(.system(size: 10, weight: .semibold))
                                        .foregroundStyle(.red.opacity(0.85))
                                        .frame(width: 20, height: 20)
                                }
                                .buttonStyle(.plain)
                                .disabled(presentation.slides.count <= 1)
                                .opacity(presentation.slides.count <= 1 ? 0.3 : 1.0)
                            }
                        }
                    }
                    .padding(10)
                    .background(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(isSelected ? accentColor.opacity(0.08) : Color.white)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .strokeBorder(isSelected ? accentColor.opacity(0.45) : Color.black.opacity(0.08), lineWidth: 1)
                    )
                }
            }
            .padding(20)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(lightStageBackground)
    }

    // MARK: - Lienzo Central Interactivo (Zoom, Formas, Tablas, Arrastrar/Redimensionar, Guías Snap)

    private func slideCanvasStage(presentation: PPTXPresentationModel) -> some View {
        GeometryReader { geo in
            let pad: CGFloat = 24
            let availW = max(240, geo.size.width - pad * 2)
            let availH = max(160, geo.size.height - pad * 2)
            let aspect = presentation.aspectRatio
            let baseW = min(availW, availH * aspect)
            let scale = CGFloat(zoomPercent) / 100.0
            let slideW = max(180, baseW * scale)
            let slideH = slideW / aspect

            ScrollView([.horizontal, .vertical], showsIndicators: zoomPercent > 100) {
                ZStack {
                    if let slide = activeSlide {
                        editableSlideCanvas(
                            slide: slide,
                            presentation: presentation,
                            slideW: slideW,
                            slideH: slideH
                        )
                        .contextMenu {
                            slideCanvasContextMenu(slide: slide)
                        }
                    }
                }
                .frame(
                    minWidth: max(geo.size.width, slideW + pad * 2),
                    minHeight: max(geo.size.height, slideH + pad * 2)
                )
            }
            .background(lightStageBackground)
        }
    }

    @ViewBuilder
    private func slideCanvasContextMenu(slide: PPTXSlideModel) -> some View {
        let hasSelectedElement = (selectedBoxID != nil || selectedImageID != nil)
        if hasSelectedElement {
            if selectedBoxID != nil {
                Button { duplicateSelectedTextBox() } label: {
                    Label(loc.text(es: "Duplicar elemento", en: "Duplicate"), systemImage: "plus.square.on.square")
                }
                Button { autoFitSelectedBoxText() } label: {
                    Label(loc.text(es: "Autoajustar texto", en: "Auto-fit text"), systemImage: "text.viewfinder")
                }
                Button { showBoxStylePopover = true } label: {
                    Label(loc.text(es: "Estilo de relleno y borde…", en: "Fill & border style…"), systemImage: "paintbrush")
                }
            }
            Button(role: .destructive) { deleteSelectedElement() } label: {
                Label(loc.text(es: "Eliminar elemento", en: "Delete element"), systemImage: "trash")
            }
            Divider()
        }

        Menu {
            Button { addTextBoxToCurrentSlide() } label: {
                Label(loc.text(es: "Cuadro de texto", en: "Text box"), systemImage: "textbox")
            }
            Button { insertImageIntoCurrentSlide() } label: {
                Label(loc.text(es: "Imagen…", en: "Image…"), systemImage: "photo")
            }
            Button { showInsertTablePopover = true } label: {
                Label(loc.text(es: "Tabla…", en: "Table…"), systemImage: "tablecells")
            }
        } label: {
            Label(loc.text(es: "Insertar", en: "Insert"), systemImage: "plus.circle")
        }

        Divider()

        Button { showBackgroundPopover = true } label: {
            Label(loc.text(es: "Cambiar fondo…", en: "Change background…"), systemImage: "paintpalette")
        }
        Button { showLayoutGalleryPopover = true } label: {
            Label(loc.text(es: "Aplicar diseño…", en: "Apply layout…"), systemImage: "rectangle.3.group")
        }

        Divider()

        Button { addNewSlide(layout: .titleAndContent) } label: {
            Label(loc.text(es: "Nueva diapositiva", en: "New slide"), systemImage: "plus.rectangle")
        }
        Button { duplicateCurrentSlide() } label: {
            Label(loc.text(es: "Duplicar diapositiva", en: "Duplicate slide"), systemImage: "square.on.square")
        }
        Button { toggleHideCurrentSlide() } label: {
            Label(
                slide.isHidden
                    ? loc.text(es: "Mostrar diapositiva", en: "Unhide slide")
                    : loc.text(es: "Omitir / ocultar diapositiva", en: "Skip / hide slide"),
                systemImage: slide.isHidden ? "eye" : "eye.slash"
            )
        }

        Divider()

        Button { startSlideshow() } label: {
            Label(loc.text(es: "Iniciar presentación", en: "Slideshow"), systemImage: "play.fill")
        }
        Button { showStatsPopover = true } label: {
            Label(loc.text(es: "Estadísticas", en: "Statistics"), systemImage: "chart.bar.doc.horizontal")
        }
    }

    private func editableSlideCanvas(
        slide: PPTXSlideModel,
        presentation: PPTXPresentationModel,
        slideW: CGFloat,
        slideH: CGFloat
    ) -> some View {
        let darkCanvas = Self.isDarkSlideBackground(slide)
        let defaultTextColor = darkCanvas ? Color(white: 0.94) : Color(white: 0.12)
        let subtleStroke = darkCanvas ? Color.white.opacity(0.20) : Color.black.opacity(0.11)

        return ZStack(alignment: .topLeading) {
            PPTXSlideBackgroundView(
                backgroundColorHex: slide.backgroundColorHex,
                gradientBackground: slide.gradientBackground
            )
            .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
            .shadow(color: .black.opacity(0.16), radius: 14, y: 6)

            // Guías de alineación estáticas + guías dinámicas de ajuste al centro
            if showAlignmentGuides || snapGuideVerticalCenter || snapGuideHorizontalCenter {
                ZStack {
                    if showAlignmentGuides {
                        Rectangle()
                            .strokeBorder(accentColor.opacity(0.32), style: StrokeStyle(lineWidth: 1, dash: [6, 4]))
                            .padding(min(slideW, slideH) * 0.05)
                    }
                    if showAlignmentGuides || snapGuideVerticalCenter {
                        Rectangle()
                            .fill(snapGuideVerticalCenter ? Color.pink.opacity(0.85) : accentColor.opacity(0.25))
                            .frame(width: snapGuideVerticalCenter ? 1.5 : 1, height: slideH)
                    }
                    if showAlignmentGuides || snapGuideHorizontalCenter {
                        Rectangle()
                            .fill(snapGuideHorizontalCenter ? Color.pink.opacity(0.85) : accentColor.opacity(0.25))
                            .frame(width: slideW, height: snapGuideHorizontalCenter ? 1.5 : 1)
                    }
                }
                .allowsHitTesting(false)
            }

            // Imágenes incrustadas (seleccionables, arrastrables, redimensionables y rotables)
            ForEach(Array(slide.images.enumerated()), id: \.element.id) { imgIdx, img in
                editableImageView(img: img, imgIdx: imgIdx, slideW: slideW, slideH: slideH)
            }

            // Cuadros de texto y formas vectoriales editables
            ForEach(Array(slide.textBoxes.enumerated()), id: \.element.id) { boxIdx, box in
                editableBoxOrShapeView(
                    slide: slide,
                    presentation: presentation,
                    box: box,
                    boxIdx: boxIdx,
                    defaultTextColor: defaultTextColor,
                    subtleStroke: subtleStroke,
                    slideW: slideW,
                    slideH: slideH
                )
            }

            // Tablas editables en la diapositiva
            ForEach(Array(slide.tables.enumerated()), id: \.element.id) { tblIdx, table in
                editableTableView(table: table, tblIdx: tblIdx, slideW: slideW, slideH: slideH)
            }

            // Pie de página y número de diapositiva
            if presentation.showSlideNumbers || !presentation.footerText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                VStack {
                    Spacer()
                    HStack {
                        Text(presentation.footerText)
                            .font(.system(size: max(8.5, 11 * (slideW / 760.0)), weight: .regular))
                            .foregroundStyle(defaultTextColor.opacity(0.58))
                            .lineLimit(1)
                        Spacer()
                        if presentation.showSlideNumbers {
                            Text("\(safeSlideIndex + 1) / \(presentation.slides.count)")
                                .font(.system(size: max(8.5, 11 * (slideW / 760.0)), weight: .semibold).monospacedDigit())
                                .foregroundStyle(defaultTextColor.opacity(0.65))
                        }
                    }
                    .padding(.horizontal, max(12, slideW * 0.04))
                    .padding(.bottom, max(6, slideH * 0.025))
                }
                .allowsHitTesting(false)
            }
        }
        .frame(width: slideW, height: slideH)
        .clipped()
    }

    private func editableImageView(
        img: PPTXEmbeddedImage,
        imgIdx: Int,
        slideW: CGFloat,
        slideH: CGFloat
    ) -> some View {
        let isSelected = (selectedImageID == img.id)
        let w = max(40, img.normRect.width * slideW)
        let h = max(40, img.normRect.height * slideH)

        return ZStack(alignment: .bottomTrailing) {
            if let nsImg = NSImage(data: img.imageData) {
                Image(nsImage: nsImg)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .frame(width: w, height: h)
                    .clipShape(RoundedRectangle(cornerRadius: img.cornerRadiusPt, style: .continuous))
                    .opacity(img.opacity)
                    .overlay {
                        if let bHex = img.borderColorHex, img.borderWidthPt > 0,
                           let bCol = OfficeColorCodec.swiftUIColor(fromHex: bHex) {
                            RoundedRectangle(cornerRadius: img.cornerRadiusPt, style: .continuous)
                                .strokeBorder(bCol, lineWidth: img.borderWidthPt)
                        }
                    }
                    .shadow(color: img.hasDropShadow ? .black.opacity(0.28) : .clear, radius: img.hasDropShadow ? 8 : 0, y: img.hasDropShadow ? 4 : 0)
            }

            if isSelected {
                resizeHandleGrip(
                    currentRect: img.normRect,
                    slideW: slideW,
                    slideH: slideH,
                    onUpdateRect: { updated in
                        guard presentation != nil,
                              safeSlideIndex < (presentation?.slides.count ?? 0),
                              imgIdx < (presentation?.slides[safeSlideIndex].images.count ?? 0) else { return }
                        presentation?.slides[safeSlideIndex].images[imgIdx].normRect = updated
                        presentation?.slides[safeSlideIndex].isModified = true
                        hasUnsavedChanges = true
                    }
                )
            }
        }
        .overlay(
            RoundedRectangle(cornerRadius: max(2, img.cornerRadiusPt), style: .continuous)
                .stroke(isSelected ? accentColor : Color.clear, lineWidth: 1.8)
        )
        .rotationEffect(.degrees(img.rotationDegrees))
        .offset(x: img.normRect.minX * slideW, y: img.normRect.minY * slideH)
        .onTapGesture {
            selectImage(id: img.id)
        }
        .gesture(
            DragGesture(minimumDistance: 3)
                .onChanged { value in
                    selectImage(id: img.id)
                    if dragStartRect == nil {
                        pushDiscreteUndoSnapshot()
                        dragStartRect = img.normRect
                    }
                    guard let start = dragStartRect else { return }
                    let moved = snappedMovedRect(start: start, translation: value.translation, slideW: slideW, slideH: slideH)
                    guard presentation != nil,
                          safeSlideIndex < (presentation?.slides.count ?? 0),
                          imgIdx < (presentation?.slides[safeSlideIndex].images.count ?? 0) else { return }
                    presentation?.slides[safeSlideIndex].images[imgIdx].normRect = moved
                    presentation?.slides[safeSlideIndex].isModified = true
                    hasUnsavedChanges = true
                }
                .onEnded { _ in
                    dragStartRect = nil
                    snapGuideVerticalCenter = false
                    snapGuideHorizontalCenter = false
                }
        )
    }

    private func editableBoxOrShapeView(
        slide: PPTXSlideModel,
        presentation: PPTXPresentationModel,
        box: PPTXTextBox,
        boxIdx: Int,
        defaultTextColor: Color,
        subtleStroke: Color,
        slideW: CGFloat,
        slideH: CGFloat
    ) -> some View {
        let isSelected = (selectedBoxID == box.id)
        let refWidth = CGFloat(max(320, presentation.slideWidthPt))
        let scaledFontSize = max(9, min(96, CGFloat(box.fontSizePt) * (slideW / refWidth)))
        let effectiveFamily = box.fontFamily
            ?? (box.isTitle ? presentation.themeMajorFont : presentation.themeMinorFont)
            ?? PreviewFontFamily.system.familyName
        let boxFont = PreviewFontResolver.resolveSwiftUIFont(
            familyName: effectiveFamily,
            size: scaledFontSize,
            weight: box.isBold ? .bold : .regular,
            italic: box.isItalic
        )
        let boxColor = OfficeColorCodec.swiftUIColor(fromHex: box.textColorHex) ?? defaultTextColor
        let boxFill = OfficeColorCodec.swiftUIColor(fromHex: box.fillColorHex)
        let borderColor = OfficeColorCodec.swiftUIColor(fromHex: box.borderColorHex)
        let w = max(box.shapeKind.isGeometricShape ? 4 : 24, box.normRect.width * slideW)
        let h = max(box.shapeKind == .horizontalLine ? 10 : (box.shapeKind.isGeometricShape ? 4 : 18), box.normRect.height * slideH)

        let isSearchMatch = !searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && box.text.range(
                of: searchQuery.trimmingCharacters(in: .whitespacesAndNewlines),
                options: searchCaseSensitive ? [] : [.caseInsensitive, .diacriticInsensitive]
            ) != nil

        let boxBinding = Binding<String>(
            get: {
                guard let pres = self.presentation,
                      self.safeSlideIndex < pres.slides.count,
                      boxIdx < pres.slides[self.safeSlideIndex].textBoxes.count else {
                    return ""
                }
                return pres.slides[self.safeSlideIndex].textBoxes[boxIdx].text
            },
            set: { newText in
                guard self.presentation != nil,
                      self.safeSlideIndex < (self.presentation?.slides.count ?? 0),
                      boxIdx < (self.presentation?.slides[self.safeSlideIndex].textBoxes.count ?? 0) else {
                    return
                }
                let currentText = self.presentation?.slides[self.safeSlideIndex].textBoxes[boxIdx].text ?? ""
                guard newText != currentText else { return }
                self.pushCoalescedTextUndoSnapshot(key: "box:\(slide.id):\(box.id)")
                self.presentation?.slides[self.safeSlideIndex].textBoxes[boxIdx].text = newText
                self.presentation?.slides[self.safeSlideIndex].isModified = true
                self.hasUnsavedChanges = true
            }
        )

        return ZStack(alignment: .topLeading) {
            // Fondo de la forma geométrica o cuadro de texto
            shapeBackdrop(
                kind: box.shapeKind,
                fill: boxFill ?? (isSearchMatch ? Color.yellow.opacity(0.24) : (isSelected && !box.shapeKind.isGeometricShape ? accentColor.opacity(0.05) : Color.clear)),
                borderColor: borderColor,
                borderWidth: box.borderWidthPt,
                cornerRadius: box.cornerRadiusPt
            )
            .opacity(box.opacity)
            .shadow(
                color: box.hasDropShadow ? .black.opacity(0.24) : .clear,
                radius: box.hasDropShadow ? 8 : 0,
                y: box.hasDropShadow ? 4 : 0
            )

            // Contenido de texto editable (excepto línea horizontal)
            if box.shapeKind != .horizontalLine {
                HStack(alignment: .top, spacing: 4) {
                    if box.isBulleted {
                        VStack(alignment: .center, spacing: max(2, scaledFontSize * 0.28)) {
                            let lineCount = max(1, min(14, box.text.components(separatedBy: .newlines).count))
                            ForEach(0..<lineCount, id: \.self) { _ in
                                Text("•")
                                    .font(.system(size: scaledFontSize, weight: .bold))
                                    .foregroundStyle(boxColor.opacity(0.85))
                            }
                        }
                        .padding(.top, 5)
                        .padding(.leading, 5)
                    }

                    TextEditor(text: boxBinding)
                        .font(boxFont)
                        .underline(box.isUnderline)
                        .strikethrough(box.isStrikethrough)
                        .lineSpacing(max(0, (box.lineSpacingMultiplier - 1.0) * scaledFontSize * 0.55))
                        .multilineTextAlignment(Self.swiftUIAlignment(box.alignment))
                        .foregroundStyle(boxColor)
                        .scrollContentBackground(.hidden)
                        .padding(box.shapeKind == .callout ? EdgeInsets(top: 6, leading: 8, bottom: 16, trailing: 8) : EdgeInsets(top: 4, leading: 5, bottom: 4, trailing: 5))
                }
                .opacity(box.opacity)
            }

            // Contorno de selección + asas de arrastrar y redimensionar
            RoundedRectangle(cornerRadius: max(3, box.cornerRadiusPt), style: .continuous)
                .stroke(
                    isSelected ? accentColor : (isSearchMatch ? Color.orange : subtleStroke),
                    style: StrokeStyle(
                        lineWidth: isSelected ? 1.6 : (isSearchMatch ? 1.4 : 0.7),
                        dash: (isSelected || isSearchMatch) ? [] : [4, 3]
                    )
                )
                .allowsHitTesting(false)

            if isSelected {
                // Asa superior para mover el cuadro/forma con ajuste inteligente al centro
                HStack {
                    Spacer()
                    Image(systemName: "arrow.up.and.down.and.arrow.left.and.right")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(accentColor, in: Capsule())
                        .offset(y: -10)
                        .gesture(
                            DragGesture(minimumDistance: 2)
                                .onChanged { value in
                                    if dragStartRect == nil {
                                        pushDiscreteUndoSnapshot()
                                        dragStartRect = box.normRect
                                    }
                                    guard let start = dragStartRect else { return }
                                    let moved = snappedMovedRect(start: start, translation: value.translation, slideW: slideW, slideH: slideH)
                                    updateBoxRect(boxIdx: boxIdx, rect: moved)
                                }
                                .onEnded { _ in
                                    dragStartRect = nil
                                    snapGuideVerticalCenter = false
                                    snapGuideHorizontalCenter = false
                                }
                        )
                    Spacer()
                }

                // Asa inferior derecha para redimensionar
                VStack {
                    Spacer()
                    HStack {
                        Spacer()
                        resizeHandleGrip(
                            currentRect: box.normRect,
                            slideW: slideW,
                            slideH: slideH,
                            onUpdateRect: { updated in
                                updateBoxRect(boxIdx: boxIdx, rect: updated)
                            }
                        )
                    }
                }
            }
        }
        .frame(width: w, height: h)
        .rotationEffect(.degrees(box.rotationDegrees))
        .offset(x: box.normRect.minX * slideW, y: box.normRect.minY * slideH)
        .contentShape(Rectangle())
        .onTapGesture {
            handleBoxTap(boxID: box.id, boxIdx: boxIdx)
        }
    }

    private func editableTableView(
        table: PPTXSlideTable,
        tblIdx: Int,
        slideW: CGFloat,
        slideH: CGFloat
    ) -> some View {
        let isSelected = (selectedTableID == table.id)
        let w = max(140, table.normRect.width * slideW)
        let h = max(72, table.normRect.height * slideH)
        let headerBg = OfficeColorCodec.swiftUIColor(fromHex: table.headerFillHex) ?? Color.blue
        let headerFg = OfficeColorCodec.swiftUIColor(fromHex: table.headerTextHex) ?? Color.white
        let cellFg = OfficeColorCodec.swiftUIColor(fromHex: table.cellTextHex) ?? Color(white: 0.12)
        let borderCol = OfficeColorCodec.swiftUIColor(fromHex: table.borderColorHex) ?? Color(white: 0.8)
        let scaledFont = max(8.5, min(28, CGFloat(table.fontSizePt) * (slideW / 760.0)))
        let colCount = max(1, table.columnCount)

        return ZStack(alignment: .topLeading) {
            VStack(spacing: 0) {
                ForEach(Array(table.rows.enumerated()), id: \.offset) { rIdx, row in
                    let isHeader = (rIdx == 0)
                    HStack(spacing: 0) {
                        ForEach(0..<colCount, id: \.self) { cIdx in
                            let cellBinding = Binding<String>(
                                get: {
                                    guard let pres = self.presentation,
                                          self.safeSlideIndex < pres.slides.count,
                                          tblIdx < pres.slides[self.safeSlideIndex].tables.count,
                                          rIdx < pres.slides[self.safeSlideIndex].tables[tblIdx].rows.count,
                                          cIdx < pres.slides[self.safeSlideIndex].tables[tblIdx].rows[rIdx].count else {
                                        return ""
                                    }
                                    return pres.slides[self.safeSlideIndex].tables[tblIdx].rows[rIdx][cIdx]
                                },
                                set: { newVal in
                                    guard self.presentation != nil,
                                          self.safeSlideIndex < (self.presentation?.slides.count ?? 0),
                                          tblIdx < (self.presentation?.slides[self.safeSlideIndex].tables.count ?? 0),
                                          rIdx < (self.presentation?.slides[self.safeSlideIndex].tables[tblIdx].rows.count ?? 0),
                                          cIdx < (self.presentation?.slides[self.safeSlideIndex].tables[tblIdx].rows[rIdx].count ?? 0) else {
                                        return
                                    }
                                    self.pushCoalescedTextUndoSnapshot(key: "tbl:\(table.id):\(rIdx):\(cIdx)")
                                    self.presentation?.slides[self.safeSlideIndex].tables[tblIdx].rows[rIdx][cIdx] = newVal
                                    self.presentation?.slides[self.safeSlideIndex].isModified = true
                                    self.hasUnsavedChanges = true
                                }
                            )

                            TextField("", text: cellBinding)
                                .textFieldStyle(.plain)
                                .font(PreviewFontResolver.resolveSwiftUIFont(
                                    familyName: table.fontFamily ?? PreviewFontFamily.system.familyName,
                                    size: scaledFont,
                                    weight: isHeader ? .bold : .regular
                                ))
                                .foregroundStyle(isHeader ? headerFg : cellFg)
                                .padding(.horizontal, 5)
                                .padding(.vertical, 3)
                                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                                .background(isHeader ? headerBg : (rIdx % 2 == 0 ? Color(white: 0.97) : Color.white))
                                .overlay(Rectangle().strokeBorder(borderCol, lineWidth: 0.6))
                        }
                    }
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
            .opacity(table.opacity)
            .overlay(
                RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .stroke(isSelected ? accentColor : borderCol, lineWidth: isSelected ? 1.8 : 0.8)
            )

            if isSelected {
                // Mini barra de acciones rápidas de tabla + asa de arrastre
                HStack(spacing: 4) {
                    Spacer()
                    HStack(spacing: 4) {
                        Image(systemName: "arrow.up.and.down.and.arrow.left.and.right")
                            .font(.system(size: 8.5, weight: .bold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(accentColor, in: Capsule())
                            .gesture(
                                DragGesture(minimumDistance: 2)
                                    .onChanged { value in
                                        if dragStartRect == nil {
                                            pushDiscreteUndoSnapshot()
                                            dragStartRect = table.normRect
                                        }
                                        guard let start = dragStartRect else { return }
                                        let moved = snappedMovedRect(start: start, translation: value.translation, slideW: slideW, slideH: slideH)
                                        updateTableRect(tblIdx: tblIdx, rect: moved)
                                    }
                                    .onEnded { _ in
                                        dragStartRect = nil
                                        snapGuideVerticalCenter = false
                                        snapGuideHorizontalCenter = false
                                    }
                            )

                        Button { addRowToSelectedTable() } label: {
                            Text("+R").font(.system(size: 9, weight: .bold))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 5).padding(.vertical, 2)
                                .background(Color(white: 0.25), in: Capsule())
                        }
                        .buttonStyle(.plain)
                        .help(loc.text(es: "Agregar fila", en: "Add Row"))

                        Button { addColumnToSelectedTable() } label: {
                            Text("+C").font(.system(size: 9, weight: .bold))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 5).padding(.vertical, 2)
                                .background(Color(white: 0.25), in: Capsule())
                        }
                        .buttonStyle(.plain)
                        .help(loc.text(es: "Agregar columna", en: "Add Column"))

                        Button { deleteSelectedElement() } label: {
                            Image(systemName: "trash")
                                .font(.system(size: 8.5, weight: .bold))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 5).padding(.vertical, 2)
                                .background(Color.red.opacity(0.85), in: Capsule())
                        }
                        .buttonStyle(.plain)
                        .help(loc.text(es: "Eliminar tabla", en: "Delete Table"))
                    }
                    .offset(y: -14)
                    Spacer()
                }

                VStack {
                    Spacer()
                    HStack {
                        Spacer()
                        resizeHandleGrip(
                            currentRect: table.normRect,
                            slideW: slideW,
                            slideH: slideH,
                            onUpdateRect: { updated in
                                updateTableRect(tblIdx: tblIdx, rect: updated)
                            }
                        )
                    }
                }
            }
        }
        .frame(width: w, height: h)
        .rotationEffect(.degrees(table.rotationDegrees))
        .offset(x: table.normRect.minX * slideW, y: table.normRect.minY * slideH)
        .onTapGesture {
            selectTable(id: table.id)
        }
    }

    private func resizeHandleGrip(
        currentRect: CGRect,
        slideW: CGFloat,
        slideH: CGFloat,
        onUpdateRect: @escaping (CGRect) -> Void
    ) -> some View {
        Circle()
            .fill(Color.white)
            .frame(width: 11, height: 11)
            .overlay(Circle().stroke(accentColor, lineWidth: 2))
            .offset(x: 4, y: 4)
            .gesture(
                DragGesture(minimumDistance: 2)
                    .onChanged { value in
                        if resizeStartRect == nil {
                            pushDiscreteUndoSnapshot()
                            resizeStartRect = currentRect
                        }
                        guard let start = resizeStartRect else { return }
                        let newW = max(0.08, min(1.0 - start.origin.x, start.width + value.translation.width / max(1, slideW)))
                        let newH = max(0.04, min(1.0 - start.origin.y, start.height + value.translation.height / max(1, slideH)))
                        onUpdateRect(CGRect(x: start.origin.x, y: start.origin.y, width: newW, height: newH))
                    }
                    .onEnded { _ in
                        resizeStartRect = nil
                    }
            )
    }

    @ViewBuilder
    private func shapeBackdrop(
        kind: PPTXShapeKind,
        fill: Color,
        borderColor: Color?,
        borderWidth: Double,
        cornerRadius: Double
    ) -> some View {
        switch kind {
        case .textBox, .rectangle:
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .fill(fill)
                .overlay {
                    if let borderColor, borderWidth > 0 {
                        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                            .strokeBorder(borderColor, lineWidth: borderWidth)
                    }
                }
        case .roundedRectangle:
            let radius = max(10, cornerRadius)
            RoundedRectangle(cornerRadius: radius, style: .continuous)
                .fill(fill)
                .overlay {
                    if let borderColor, borderWidth > 0 {
                        RoundedRectangle(cornerRadius: radius, style: .continuous)
                            .strokeBorder(borderColor, lineWidth: borderWidth)
                    }
                }
        case .ellipse:
            Ellipse()
                .fill(fill)
                .overlay {
                    if let borderColor, borderWidth > 0 {
                        Ellipse().strokeBorder(borderColor, lineWidth: borderWidth)
                    }
                }
        case .rightArrow:
            PPTXRightArrowShape()
                .fill(fill)
                .overlay {
                    if let borderColor, borderWidth > 0 {
                        PPTXRightArrowShape().stroke(borderColor, lineWidth: borderWidth)
                    }
                }
        case .callout:
            PPTXSpeechCalloutShape()
                .fill(fill)
                .overlay {
                    if let borderColor, borderWidth > 0 {
                        PPTXSpeechCalloutShape().stroke(borderColor, lineWidth: borderWidth)
                    }
                }
        case .horizontalLine:
            let lineCol = borderColor ?? (fill == .clear ? Color(white: 0.4) : fill)
            VStack {
                Spacer()
                Rectangle()
                    .fill(lineCol)
                    .frame(height: max(2, borderWidth > 0 ? borderWidth : 3))
                Spacer()
            }
        }
    }

    // MARK: - Panel de Notas del Orador (Con Tamaño de Fuente y Tiempo Estimado de Lectura)

    private var speakerNotesDrawer: some View {
        let slideID = activeSlide?.id ?? "none"
        let notesWords = activeSlide?.notesWordCount ?? 0
        let slideSec = activeSlide?.estimatedSpeakingSeconds ?? 0
        let slideTimeLabel = Self.formatDuration(seconds: slideSec)

        let notesBinding = Binding<String>(
            get: { presentation?.slides[safeSlideIndex].speakerNotes ?? "" },
            set: { newNotes in
                guard presentation != nil, safeSlideIndex < (presentation?.slides.count ?? 0) else { return }
                let current = presentation?.slides[safeSlideIndex].speakerNotes ?? ""
                guard newNotes != current else { return }
                pushCoalescedTextUndoSnapshot(key: "notes:\(slideID)")
                presentation?.slides[safeSlideIndex].speakerNotes = newNotes
                presentation?.slides[safeSlideIndex].isModified = true
                hasUnsavedChanges = true
            }
        )

        return VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 10) {
                Label(loc.text(es: "Notas del orador", en: "Speaker Notes"), systemImage: "note.text")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(Color(white: 0.25))

                Text(loc.text(es: "\(notesWords) palabras", en: "\(notesWords) words"))
                    .font(.system(size: 10.5).monospacedDigit())
                    .foregroundStyle(.secondary)

                HStack(spacing: 3) {
                    Image(systemName: "clock")
                        .font(.system(size: 9.5))
                    Text(loc.text(es: "Habla est.: ~\(slideTimeLabel)", en: "Est. speaking: ~\(slideTimeLabel)"))
                        .font(.system(size: 10.5).monospacedDigit())
                }
                .foregroundStyle(accentColor)

                Spacer()

                // Control de tamaño de fuente de notas del orador
                HStack(spacing: 3) {
                    Button {
                        speakerNotesFontSize = max(10, speakerNotesFontSize - 1.5)
                    } label: {
                        Text("A-").font(.system(size: 10, weight: .semibold))
                            .frame(width: 22, height: 20)
                            .background(Color.black.opacity(0.05), in: RoundedRectangle(cornerRadius: 4, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .disabled(speakerNotesFontSize <= 10)

                    Text("\(Int(speakerNotesFontSize.rounded())) pt")
                        .font(.system(size: 10, weight: .medium).monospacedDigit())
                        .foregroundStyle(.secondary)
                        .frame(width: 30)

                    Button {
                        speakerNotesFontSize = min(22, speakerNotesFontSize + 1.5)
                    } label: {
                        Text("A+").font(.system(size: 10, weight: .semibold))
                            .frame(width: 22, height: 20)
                            .background(Color.black.opacity(0.05), in: RoundedRectangle(cornerRadius: 4, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .disabled(speakerNotesFontSize >= 22)
                }

                if notesWords > 0 {
                    Button {
                        copySpeakerNotes()
                    } label: {
                        Label(loc.text(es: "Copiar", en: "Copy"), systemImage: "doc.on.doc")
                            .font(.system(size: 10.5, weight: .medium))
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(accentColor)
                }
            }

            TextEditor(text: notesBinding)
                .font(.system(size: speakerNotesFontSize))
                .foregroundStyle(Color(white: 0.12))
                .frame(height: 76)
                .scrollContentBackground(.hidden)
                .padding(6)
                .background(Color.white, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous).stroke(Color.black.opacity(0.12), lineWidth: 0.75))
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(lightSidebarBackground)
    }

    // MARK: - Popovers de las 20 Herramientas

    private var layoutGalleryPopover: some View {
        let columns = [GridItem(.fixed(116), spacing: 10), GridItem(.fixed(116), spacing: 10)]

        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(loc.text(es: "Galería de diseños", en: "Slide Layout Gallery"))
                    .font(.system(size: 12.5, weight: .semibold))
                Spacer()
            }

            Picker("", selection: $layoutGalleryApplyToCurrent) {
                Text(loc.text(es: "Agregar nueva", en: "Add New Slide")).tag(false)
                Text(loc.text(es: "Aplicar a actual", en: "Apply to Current")).tag(true)
            }
            .pickerStyle(.segmented)
            .controlSize(.small)

            LazyVGrid(columns: columns, spacing: 10) {
                ForEach(PPTXSlideLayoutKind.allCases) { layout in
                    Button {
                        if layoutGalleryApplyToCurrent {
                            applyLayoutToCurrentSlide(layout)
                        } else {
                            addNewSlide(layout: layout)
                        }
                        showLayoutGalleryPopover = false
                    } label: {
                        VStack(spacing: 4) {
                            layoutWireframePreview(layout)
                                .frame(width: 104, height: 60)
                                .background(Color.white, in: RoundedRectangle(cornerRadius: 5, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                                        .strokeBorder(Color.black.opacity(0.16), lineWidth: 0.8)
                                )
                            Text(layout.localizedName)
                                .font(.system(size: 10.5, weight: .medium))
                                .foregroundStyle(Color(white: 0.16))
                                .lineLimit(1)
                        }
                        .padding(5)
                        .background(Color.black.opacity(0.03), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(12)
        .frame(width: 266)
    }

    @ViewBuilder
    private func layoutWireframePreview(_ layout: PPTXSlideLayoutKind) -> some View {
        let bar = Color(white: 0.78)
        let accent = accentColor.opacity(0.75)

        switch layout {
        case .blank:
            Color.clear
        case .titleSlide:
            VStack(spacing: 5) {
                RoundedRectangle(cornerRadius: 2).fill(accent).frame(width: 72, height: 8)
                RoundedRectangle(cornerRadius: 2).fill(bar).frame(width: 48, height: 4)
            }
        case .titleAndContent:
            VStack(alignment: .leading, spacing: 5) {
                RoundedRectangle(cornerRadius: 2).fill(accent).frame(height: 7)
                RoundedRectangle(cornerRadius: 2).fill(bar.opacity(0.7)).frame(maxHeight: .infinity)
            }
            .padding(7)
        case .twoContent:
            VStack(spacing: 5) {
                RoundedRectangle(cornerRadius: 2).fill(accent).frame(height: 6)
                HStack(spacing: 5) {
                    RoundedRectangle(cornerRadius: 2).fill(bar.opacity(0.7))
                    RoundedRectangle(cornerRadius: 2).fill(bar.opacity(0.7))
                }
            }
            .padding(7)
        case .comparison:
            VStack(spacing: 4) {
                RoundedRectangle(cornerRadius: 2).fill(accent).frame(height: 6)
                HStack(spacing: 5) {
                    VStack(spacing: 3) {
                        RoundedRectangle(cornerRadius: 1.5).fill(accent.opacity(0.5)).frame(height: 4)
                        RoundedRectangle(cornerRadius: 2).fill(bar.opacity(0.65))
                    }
                    VStack(spacing: 3) {
                        RoundedRectangle(cornerRadius: 1.5).fill(accent.opacity(0.5)).frame(height: 4)
                        RoundedRectangle(cornerRadius: 2).fill(bar.opacity(0.65))
                    }
                }
            }
            .padding(7)
        case .pictureWithCaption:
            HStack(spacing: 6) {
                VStack(alignment: .leading, spacing: 4) {
                    RoundedRectangle(cornerRadius: 2).fill(accent).frame(height: 6)
                    RoundedRectangle(cornerRadius: 2).fill(bar.opacity(0.7))
                }
                RoundedRectangle(cornerRadius: 3)
                    .fill(accent.opacity(0.18))
                    .overlay(Image(systemName: "photo").font(.system(size: 11)).foregroundStyle(accent))
                    .frame(width: 46)
            }
            .padding(7)
        case .bigNumberKPI:
            VStack(spacing: 3) {
                Text("94%")
                    .font(.system(size: 16, weight: .heavy))
                    .foregroundStyle(accent)
                RoundedRectangle(cornerRadius: 2).fill(bar).frame(width: 58, height: 4)
            }
        }
    }

    private var backgroundPopover: some View {
        let swatchCols = Array(repeating: GridItem(.fixed(24), spacing: 6), count: 4)
        let gradCols = Array(repeating: GridItem(.fixed(102), spacing: 8), count: 2)

        return VStack(alignment: .leading, spacing: 10) {
            Text(loc.text(es: "Fondo de diapositiva", en: "Slide Background"))
                .font(.system(size: 12.5, weight: .semibold))

            Picker("", selection: $backgroundPopoverTab) {
                Text(loc.text(es: "Color sólido", en: "Solid Color")).tag(0)
                Text(loc.text(es: "Degradado", en: "Gradient")).tag(1)
            }
            .pickerStyle(.segmented)
            .controlSize(.small)

            if backgroundPopoverTab == 0 {
                LazyVGrid(columns: swatchCols, spacing: 6) {
                    ForEach(Self.slideBackgroundSwatches) { swatch in
                        Button {
                            setActiveSlideBackground(hex: swatch.hex, allSlides: false)
                            showBackgroundPopover = false
                        } label: {
                            RoundedRectangle(cornerRadius: 5, style: .continuous)
                                .fill(swatch.color)
                                .frame(width: 24, height: 24)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                                        .strokeBorder(Color.black.opacity(0.22), lineWidth: 0.75)
                                )
                        }
                        .buttonStyle(.plain)
                        .help(swatch.localizedName)
                    }
                }

                HStack {
                    Button(loc.text(es: "Blanco por defecto", en: "Default White")) {
                        setActiveSlideBackground(hex: nil, allSlides: false)
                        showBackgroundPopover = false
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)

                    Spacer()

                    if let hex = activeSlide?.backgroundColorHex {
                        Button(loc.text(es: "Aplicar a todas", en: "Apply to All")) {
                            setActiveSlideBackground(hex: hex, allSlides: true)
                            showBackgroundPopover = false
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.small)
                    }
                }
            } else {
                LazyVGrid(columns: gradCols, spacing: 8) {
                    ForEach(PPTXGradientBackground.curatedPresets) { preset in
                        Button {
                            setActiveSlideGradient(preset.gradient, allSlides: false)
                            showBackgroundPopover = false
                        } label: {
                            VStack(spacing: 3) {
                                PPTXSlideBackgroundView(backgroundColorHex: nil, gradientBackground: preset.gradient)
                                    .frame(width: 98, height: 36)
                                    .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 5, style: .continuous)
                                            .strokeBorder(Color.black.opacity(0.18), lineWidth: 0.75)
                                    )
                                Text(loc.text(es: preset.nameES, en: preset.nameEN))
                                    .font(.system(size: 10, weight: .medium))
                                    .lineLimit(1)
                            }
                        }
                        .buttonStyle(.plain)
                    }
                }

                Divider()

                Text(loc.text(es: "Degradado personalizado", en: "Custom 2-Color Gradient"))
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.secondary)

                HStack(spacing: 10) {
                    ColorPicker(loc.text(es: "Inicio", en: "Start"), selection: $customGradientStartColor, supportsOpacity: false)
                        .font(.system(size: 11))
                    ColorPicker(loc.text(es: "Fin", en: "End"), selection: $customGradientEndColor, supportsOpacity: false)
                        .font(.system(size: 11))
                }

                HStack(spacing: 4) {
                    Text(loc.text(es: "Ángulo:", en: "Angle:"))
                        .font(.system(size: 10.5))
                        .foregroundStyle(.secondary)
                    ForEach([0.0, 45.0, 90.0, 135.0, 180.0], id: \.self) { ang in
                        Button("\(Int(ang))°") {
                            customGradientAngle = ang
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.mini)
                        .tint(abs(customGradientAngle - ang) < 1 ? accentColor : .secondary)
                    }
                }

                HStack {
                    Button(loc.text(es: "Aplicar aquí", en: "Apply Slide")) {
                        applyCustomGradient(allSlides: false)
                        showBackgroundPopover = false
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)

                    Spacer()

                    Button(loc.text(es: "Aplicar a todas", en: "Apply All")) {
                        applyCustomGradient(allSlides: true)
                        showBackgroundPopover = false
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
                }
            }
        }
        .padding(12)
        .frame(width: 244)
    }

    private var boxVisualStylePopover: some View {
        let box = selectedBox
        let img = selectedImageIndex.flatMap { activeSlide?.images[$0] }
        let isImageMode = (box == nil && img != nil)
        let currentOpacity = box?.opacity ?? img?.opacity ?? 1.0
        let currentCorner = box?.cornerRadiusPt ?? img?.cornerRadiusPt ?? 4.0
        let currentBorderW = box?.borderWidthPt ?? img?.borderWidthPt ?? 0.0
        let currentShadow = box?.hasDropShadow ?? img?.hasDropShadow ?? false
        let fillCols = Array(repeating: GridItem(.fixed(20), spacing: 5), count: 6)

        return VStack(alignment: .leading, spacing: 10) {
            Text(loc.text(es: "Estilo visual del elemento", en: "Element Visual Style"))
                .font(.system(size: 12.5, weight: .semibold))

            if !isImageMode {
                Text(loc.text(es: "Color de relleno", en: "Fill Color"))
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.secondary)

                LazyVGrid(columns: fillCols, spacing: 5) {
                    Button {
                        mutateSelectedBox {
                            $0.fillColorHex = nil
                            $0.didModifyFill = true
                            $0.didModifyStyleOrGeometry = true
                        }
                    } label: {
                        Image(systemName: "nosign")
                            .font(.system(size: 10))
                            .frame(width: 20, height: 20)
                            .background(Color.black.opacity(0.06), in: RoundedRectangle(cornerRadius: 4, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .help(loc.text(es: "Sin relleno", en: "No Fill"))

                    ForEach(PreviewColorSwatch.fillPalette.prefix(11)) { swatch in
                        Button {
                            mutateSelectedBox {
                                $0.fillColorHex = swatch.hex
                                $0.didModifyFill = true
                                $0.didModifyStyleOrGeometry = true
                            }
                        } label: {
                            RoundedRectangle(cornerRadius: 4, style: .continuous)
                                .fill(swatch.color)
                                .frame(width: 20, height: 20)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                                        .strokeBorder(Color.black.opacity(0.22), lineWidth: 0.7)
                                )
                        }
                        .buttonStyle(.plain)
                        .help(swatch.localizedName)
                    }
                }
            }

            Text(loc.text(es: "Color de borde", en: "Border Color"))
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(.secondary)

            LazyVGrid(columns: fillCols, spacing: 5) {
                Button {
                    mutateSelectedVisualStyle(borderHex: .some(nil), borderWidth: 0)
                } label: {
                    Image(systemName: "nosign")
                        .font(.system(size: 10))
                        .frame(width: 20, height: 20)
                        .background(Color.black.opacity(0.06), in: RoundedRectangle(cornerRadius: 4, style: .continuous))
                }
                .buttonStyle(.plain)
                .help(loc.text(es: "Sin borde", en: "No Border"))

                ForEach(PreviewColorSwatch.textPalette.prefix(11)) { swatch in
                    Button {
                        mutateSelectedVisualStyle(
                            borderHex: .some(swatch.hex),
                            borderWidth: max(1.5, currentBorderW)
                        )
                    } label: {
                        RoundedRectangle(cornerRadius: 4, style: .continuous)
                            .fill(swatch.color)
                            .frame(width: 20, height: 20)
                            .overlay(
                                RoundedRectangle(cornerRadius: 4, style: .continuous)
                                    .strokeBorder(Color.black.opacity(0.22), lineWidth: 0.7)
                            )
                    }
                    .buttonStyle(.plain)
                }
            }

            VStack(alignment: .leading, spacing: 3) {
                HStack {
                    Text(loc.text(es: "Grosor de borde", en: "Border Width"))
                        .font(.system(size: 11))
                    Spacer()
                    Text(String(format: "%.1f pt", currentBorderW))
                        .font(.system(size: 10.5, weight: .semibold).monospacedDigit())
                }
                Slider(
                    value: Binding(
                        get: { currentBorderW },
                        set: { newW in
                            mutateSelectedVisualStyle(
                                borderHex: (box?.borderColorHex == nil && img?.borderColorHex == nil && newW > 0) ? .some("334155") : nil,
                                borderWidth: newW
                            )
                        }
                    ),
                    in: 0...8,
                    step: 0.5
                )
            }

            VStack(alignment: .leading, spacing: 3) {
                HStack {
                    Text(loc.text(es: "Radio de esquinas", en: "Corner Radius"))
                        .font(.system(size: 11))
                    Spacer()
                    Text("\(Int(currentCorner.rounded())) pt")
                        .font(.system(size: 10.5, weight: .semibold).monospacedDigit())
                }
                Slider(
                    value: Binding(
                        get: { currentCorner },
                        set: { mutateSelectedVisualStyle(cornerRadius: $0) }
                    ),
                    in: 0...36,
                    step: 2
                )
            }

            VStack(alignment: .leading, spacing: 3) {
                HStack {
                    Text(loc.text(es: "Opacidad", en: "Opacity"))
                        .font(.system(size: 11))
                    Spacer()
                    Text("\(Int((currentOpacity * 100).rounded()))%")
                        .font(.system(size: 10.5, weight: .semibold).monospacedDigit())
                }
                Slider(
                    value: Binding(
                        get: { currentOpacity },
                        set: { mutateSelectedVisualStyle(opacity: $0) }
                    ),
                    in: 0.15...1.0,
                    step: 0.05
                )
            }

            Toggle(isOn: Binding(
                get: { currentShadow },
                set: { mutateSelectedVisualStyle(hasDropShadow: $0) }
            )) {
                Text(loc.text(es: "Sombra proyectada", en: "Drop Shadow"))
                    .font(.system(size: 11.5, weight: .medium))
            }
            .toggleStyle(.switch)
            .controlSize(.small)
        }
        .padding(12)
        .frame(width: 236)
    }

    private var insertTablePopover: some View {
        let headerSwatches = ["1D4ED8", "0F766E", "B45309", "7E22CE", "1E293B", "DC2626"]
        return VStack(alignment: .leading, spacing: 10) {
            Text(loc.text(es: "Insertar tabla editable", en: "Insert Editable Mini Table"))
                .font(.system(size: 12.5, weight: .semibold))

            Stepper(value: $newTableRows, in: 2...6) {
                HStack {
                    Text(loc.text(es: "Filas:", en: "Rows:"))
                        .font(.system(size: 11.5))
                    Spacer()
                    Text("\(newTableRows)")
                        .font(.system(size: 11.5, weight: .semibold).monospacedDigit())
                }
            }

            Stepper(value: $newTableCols, in: 2...5) {
                HStack {
                    Text(loc.text(es: "Columnas:", en: "Columns:"))
                        .font(.system(size: 11.5))
                    Spacer()
                    Text("\(newTableCols)")
                        .font(.system(size: 11.5, weight: .semibold).monospacedDigit())
                }
            }

            VStack(alignment: .leading, spacing: 4) {
                Text(loc.text(es: "Color de encabezado", en: "Header Shading"))
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                HStack(spacing: 6) {
                    ForEach(headerSwatches, id: \.self) { hex in
                        Button {
                            newTableHeaderHex = hex
                        } label: {
                            Circle()
                                .fill(OfficeColorCodec.swiftUIColor(fromHex: hex) ?? .blue)
                                .frame(width: 20, height: 20)
                                .overlay(
                                    Circle().strokeBorder(newTableHeaderHex == hex ? Color.black : Color.clear, lineWidth: 2)
                                )
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            HStack {
                Spacer()
                Button(loc.text(es: "Insertar tabla", en: "Insert Table")) {
                    insertMiniTable(rows: newTableRows, cols: newTableCols, headerFillHex: newTableHeaderHex)
                    showInsertTablePopover = false
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
            }
        }
        .padding(12)
        .frame(width: 224)
    }

    private var headerFooterPopover: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(loc.text(es: "Números de diapositiva y pie", en: "Slide Numbers & Deck Footer"))
                .font(.system(size: 12.5, weight: .semibold))

            Toggle(isOn: Binding(
                get: { presentation?.showSlideNumbers ?? false },
                set: { newVal in
                    guard presentation != nil else { return }
                    pushDiscreteUndoSnapshot()
                    presentation?.showSlideNumbers = newVal
                    hasUnsavedChanges = true
                }
            )) {
                Text(loc.text(es: "Mostrar números de diapositiva (1 / N)", en: "Show Slide Numbers (1 / N)"))
                    .font(.system(size: 11.5))
            }
            .toggleStyle(.switch)
            .controlSize(.small)

            VStack(alignment: .leading, spacing: 4) {
                Text(loc.text(es: "Texto de pie de página", en: "Footer Text"))
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                TextField(
                    loc.text(es: "Ej. Confidencial · Mi Empresa", en: "e.g. Confidential · Acme Corp"),
                    text: Binding(
                        get: { presentation?.footerText ?? "" },
                        set: { newVal in
                            guard presentation != nil else { return }
                            pushCoalescedTextUndoSnapshot(key: "deck:footer")
                            presentation?.footerText = newVal
                            hasUnsavedChanges = true
                        }
                    )
                )
                .textFieldStyle(.roundedBorder)
                .font(.system(size: 11.5))
            }
        }
        .padding(12)
        .frame(width: 256)
    }

    private var replaceFontPopover: some View {
        let usedFonts = presentation?.usedFontFamilies ?? ["System"]

        return VStack(alignment: .leading, spacing: 10) {
            Text(loc.text(es: "Reemplazar fuente en toda la presentación", en: "Replace Font Across Entire Deck"))
                .font(.system(size: 12.5, weight: .semibold))

            VStack(alignment: .leading, spacing: 4) {
                Text(loc.text(es: "Fuente actual:", en: "Replace:"))
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                Picker("", selection: $replaceFontSource) {
                    Text(loc.text(es: "Todas las fuentes del archivo", en: "All Fonts in Deck")).tag("__ALL__")
                    ForEach(usedFonts, id: \.self) { fam in
                        Text(fam).tag(fam)
                    }
                }
                .labelsHidden()
            }

            VStack(alignment: .leading, spacing: 4) {
                Text(loc.text(es: "Nueva fuente:", en: "With:"))
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                Picker("", selection: $replaceFontTarget) {
                    ForEach(PreviewFontFamily.allCases) { fam in
                        Text(fam.displayName).tag(fam.familyName)
                    }
                }
                .labelsHidden()
            }

            HStack {
                Spacer()
                Button(loc.text(es: "Reemplazar", en: "Replace All")) {
                    performGlobalFontReplacement()
                    showReplaceFontPopover = false
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
            }
        }
        .padding(12)
        .frame(width: 262)
    }

    private var sectionHeaderPopover: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(loc.text(es: "Encabezado de sección", en: "Slide Section Header"))
                .font(.system(size: 12.5, weight: .semibold))

            TextField(
                loc.text(es: "Ej. Introducción, Resultados Q4…", en: "e.g. Introduction, Q4 Metrics…"),
                text: $sectionInputText
            )
            .textFieldStyle(.roundedBorder)
            .onSubmit {
                applySectionTitle(sectionInputText)
                showSectionPopover = false
            }

            HStack {
                Button(loc.text(es: "Quitar", en: "Clear")) {
                    applySectionTitle(nil)
                    showSectionPopover = false
                }
                .buttonStyle(.bordered)
                .controlSize(.small)

                Spacer()

                Button(loc.text(es: "Guardar", en: "Set Section")) {
                    applySectionTitle(sectionInputText)
                    showSectionPopover = false
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
            }
        }
        .padding(12)
        .frame(width: 240)
    }

    private var deckStatisticsPopover: some View {
        let pres = presentation
        let slideCount = pres?.slides.count ?? 0
        let activeCount = pres?.activeSlideCount ?? 0
        let hiddenCount = pres?.hiddenSlideCount ?? 0
        let curSlideWords = activeSlide?.wordCount ?? 0
        let totalWords = pres?.totalWordCount ?? 0
        let notesSlides = pres?.slidesWithNotesCount ?? 0
        let notesWords = pres?.totalNotesWordCount ?? 0
        let textBoxes = pres?.totalTextBoxCount ?? 0
        let shapes = pres?.totalShapeCount ?? 0
        let tables = pres?.totalTableCount ?? 0
        let images = pres?.totalImageCount ?? 0
        let totalSec = pres?.estimatedSpeakingSeconds ?? 0
        let aspect = pres?.aspectRatioLabel ?? "16:9"
        let fontsUsed = pres?.usedFontFamilies ?? []

        return VStack(alignment: .leading, spacing: 9) {
            HStack(spacing: 6) {
                Image(systemName: "chart.bar.doc.horizontal")
                    .foregroundStyle(accentColor)
                Text(loc.text(es: "Estadísticas y legibilidad", en: "Deck & Readability Stats"))
                    .font(.system(size: 12.5, weight: .semibold))
            }

            Divider()

            statRow(
                loc.text(es: "Diapositivas (activas / ocultas)", en: "Slides (Active / Hidden)"),
                value: "\(slideCount) (\(activeCount) / \(hiddenCount))"
            )
            statRow(
                loc.text(es: "Palabras (actual / total)", en: "Words (Current / Total)"),
                value: "\(curSlideWords) / \(totalWords)"
            )
            statRow(
                loc.text(es: "Notas del orador", en: "Speaker Notes"),
                value: "\(notesSlides) (\(notesWords) \(loc.text(es: "pal.", en: "w")))"
            )
            statRow(
                loc.text(es: "Duración estimada (~130 ppm)", en: "Est. Duration (~130 WPM)"),
                value: totalSec > 0 ? "~\(Self.formatDuration(seconds: totalSec))" : "< 10s"
            )
            statRow(
                loc.text(es: "Cajas / Formas / Tablas / Img", en: "Boxes / Shapes / Tables / Img"),
                value: "\(textBoxes) · \(shapes) · \(tables) · \(images)"
            )
            statRow(loc.text(es: "Relación de aspecto", en: "Aspect Ratio"), value: aspect)

            if !fontsUsed.isEmpty {
                Divider()
                Text(loc.text(es: "Fuentes usadas (\(fontsUsed.count)):", en: "Fonts Used (\(fontsUsed.count)):"))
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.secondary)
                Text(fontsUsed.joined(separator: ", "))
                    .font(.system(size: 11))
                    .foregroundStyle(Color(white: 0.2))
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(14)
        .frame(width: 274)
    }

    private func statRow(_ label: String, value: String) -> some View {
        HStack {
            Text(label)
                .font(.system(size: 11.5))
                .foregroundStyle(.secondary)
            Spacer()
            Text(value)
                .font(.system(size: 11.5, weight: .semibold).monospacedDigit())
        }
    }

    private var jumpToSlidePopover: some View {
        let total = presentation?.slides.count ?? 1
        return VStack(alignment: .leading, spacing: 10) {
            Text(loc.text(es: "Ir a diapositiva (1–\(total))", en: "Jump to Slide (1–\(total))"))
                .font(.system(size: 12, weight: .semibold))

            HStack(spacing: 6) {
                TextField("1", text: $jumpToSlideInput)
                    .textFieldStyle(.roundedBorder)
                    .frame(width: 72)
                    .onSubmit { performJumpToSlide() }

                Button(loc.text(es: "Ir", en: "Go")) { performJumpToSlide() }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
            }

            if let pres = presentation, !pres.slides.isEmpty {
                Divider()
                ScrollView {
                    VStack(alignment: .leading, spacing: 3) {
                        ForEach(Array(pres.slides.enumerated()), id: \.element.id) { idx, slide in
                            Button {
                                goToSlide(index: idx)
                                showJumpToSlidePopover = false
                            } label: {
                                HStack(spacing: 6) {
                                    Text("\(idx + 1).")
                                        .font(.system(size: 11, weight: .semibold, design: .monospaced))
                                        .foregroundStyle(idx == safeSlideIndex ? accentColor : .secondary)
                                        .frame(width: 24, alignment: .trailing)
                                    Text(slide.summaryTitle.isEmpty
                                        ? loc.text(es: "Diapositiva \(idx + 1)", en: "Slide \(idx + 1)")
                                        : slide.summaryTitle)
                                        .font(.system(size: 11.5))
                                        .lineLimit(1)
                                    Spacer()
                                    if slide.isHidden {
                                        Image(systemName: "eye.slash")
                                            .font(.system(size: 9.5))
                                            .foregroundStyle(.orange)
                                    }
                                }
                                .padding(.horizontal, 6)
                                .padding(.vertical, 3)
                                .background(
                                    idx == safeSlideIndex ? accentColor.opacity(0.12) : Color.clear,
                                    in: RoundedRectangle(cornerRadius: 4, style: .continuous)
                                )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .frame(maxHeight: 160)
            }
        }
        .padding(12)
        .frame(width: 236)
    }

    // MARK: - Barra Inferior Unificada (`PreviewStatusFooterBar`)

    private var unifiedFooterBar: some View {
        let statsString: String = {
            if let pres = presentation, !pres.slides.isEmpty {
                let slidePart = loc.text(
                    es: "Diapositiva \(safeSlideIndex + 1) / \(pres.slides.count)",
                    en: "Slide \(safeSlideIndex + 1) / \(pres.slides.count)"
                )
                let wordsPart = loc.text(
                    es: "\(pres.totalWordCount) palabras",
                    en: "\(pres.totalWordCount) words"
                )
                let hiddenPart = pres.hiddenSlideCount > 0
                    ? loc.text(es: " · \(pres.hiddenSlideCount) oculta(s)", en: " · \(pres.hiddenSlideCount) hidden")
                    : ""
                return "\(slidePart) · \(wordsPart) · \(pres.aspectRatioLabel)\(hiddenPart)"
            }
            if isLegacyBinaryFormat {
                return loc.text(es: "Presentación heredada (solo lectura)", en: "Legacy presentation (read-only)")
            }
            return loc.text(es: "Presentación PowerPoint", en: "PowerPoint Presentation")
        }()

        let badge = fileURL.pathExtension.isEmpty ? "PPTX" : fileURL.pathExtension.uppercased()

        return PreviewStatusFooterBar(
            statsText: statsString,
            statusMessage: statusToast,
            isError: statusToastIsError,
            badgeText: badge,
            badgeColor: accentColor,
            zoomPercent: isEditorActive ? zoomPercent : nil,
            onZoomOut: isEditorActive ? { zoomOut() } : nil,
            onZoomIn: isEditorActive ? { zoomIn() } : nil,
            onSelectZoom: isEditorActive ? { setZoom($0) } : nil,
            onZoomFit: isEditorActive ? { zoomToFit() } : nil
        ) {
            HStack(spacing: 6) {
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

                if let pres = presentation, !pres.slides.isEmpty {
                    HStack(spacing: 2) {
                        Button { goToSlide(index: safeSlideIndex - 1) } label: {
                            Image(systemName: "chevron.left")
                                .font(.system(size: 10, weight: .semibold))
                                .frame(width: 20, height: 20)
                        }
                        .buttonStyle(.plain)
                        .disabled(safeSlideIndex <= 0)
                        .opacity(safeSlideIndex <= 0 ? 0.35 : 0.9)

                        Button {
                            jumpToSlideInput = "\(safeSlideIndex + 1)"
                            showJumpToSlidePopover.toggle()
                        } label: {
                            Text("\(safeSlideIndex + 1)/\(pres.slides.count)")
                                .font(.system(size: 10.5, weight: .medium).monospacedDigit())
                                .padding(.horizontal, 5)
                                .frame(height: 20)
                        }
                        .buttonStyle(.plain)
                        .popover(isPresented: $showJumpToSlidePopover, arrowEdge: .top) {
                            jumpToSlidePopover
                        }

                        Button { goToSlide(index: safeSlideIndex + 1) } label: {
                            Image(systemName: "chevron.right")
                                .font(.system(size: 10, weight: .semibold))
                                .frame(width: 20, height: 20)
                        }
                        .buttonStyle(.plain)
                        .disabled(safeSlideIndex >= pres.slides.count - 1)
                        .opacity(safeSlideIndex >= pres.slides.count - 1 ? 0.35 : 0.9)
                    }
                    .padding(.horizontal, 4)
                    .background(
                        RoundedRectangle(cornerRadius: 5, style: .continuous)
                            .fill(Color.black.opacity(0.05))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 5, style: .continuous)
                            .strokeBorder(Color.black.opacity(0.10), lineWidth: 0.75)
                    )
                }
            }
        }
    }

    // MARK: - Carga de Presentación

    private func loadPresentation() async {
        isLoading = true
        loadError = nil
        let targetURL = fileURL
        let result = await Task.detached(priority: .userInitiated) {
            Result { try PPTXDocumentEngine.load(from: targetURL) }
        }.value

        switch result {
        case .success(let model):
            presentation = model
            savedBaseline = model
            activeSlideIndex = 0
            selectBox(id: model.slides.first?.textBoxes.first?.id)
            undoStack.removeAll()
            redoStack.removeAll()
            lastTextUndoCoalesceKey = nil
            copiedFormatStyle = nil
            hasUnsavedChanges = false
        case .failure(let err):
            InternalErrorLogger.shared.logNonFatalError(
                category: "OFFICE_PPTX_LOAD",
                error: err,
                context: ["ext": fileURL.pathExtension.lowercased()]
            )
            loadError = err.localizedDescription
        }
        isLoading = false
    }

    // MARK: - Selección y Helpers de Arrastrar / Snap

    private func selectBox(id: String?) {
        selectedBoxID = id
        selectedImageID = nil
        selectedTableID = nil
    }

    private func selectImage(id: String?) {
        selectedImageID = id
        selectedBoxID = nil
        selectedTableID = nil
    }

    private func selectTable(id: String?) {
        selectedTableID = id
        selectedBoxID = nil
        selectedImageID = nil
    }

    private func handleBoxTap(boxID: String, boxIdx: Int) {
        if let style = copiedFormatStyle {
            guard isEditorActive,
                  presentation != nil,
                  safeSlideIndex < (presentation?.slides.count ?? 0),
                  boxIdx < (presentation?.slides[safeSlideIndex].textBoxes.count ?? 0) else { return }
            pushDiscreteUndoSnapshot()
            style.apply(to: &presentation!.slides[safeSlideIndex].textBoxes[boxIdx])
            presentation!.slides[safeSlideIndex].isModified = true
            hasUnsavedChanges = true
            selectBox(id: boxID)
            copiedFormatStyle = nil
            showToast(loc.text(es: "Formato aplicado", en: "Format applied"))
        } else {
            selectBox(id: boxID)
        }
    }

    private func toggleFormatPainter() {
        if copiedFormatStyle != nil {
            copiedFormatStyle = nil
            return
        }
        guard let box = selectedBox else { return }
        copiedFormatStyle = PPTXCapturedBoxStyle(from: box)
        showToast(loc.text(es: "Formato copiado — hacé clic en otro cuadro", en: "Style copied — click target box"))
    }

    private func snappedMovedRect(start: CGRect, translation: CGSize, slideW: CGFloat, slideH: CGFloat) -> CGRect {
        var newX = max(0.0, min(1.0 - start.width, start.origin.x + translation.width / max(1, slideW)))
        var newY = max(0.0, min(1.0 - start.height, start.origin.y + translation.height / max(1, slideH)))

        let centerX = newX + start.width / 2.0
        let centerY = newY + start.height / 2.0
        let snapThreshold: CGFloat = 0.015

        if abs(centerX - 0.5) < snapThreshold {
            newX = 0.5 - start.width / 2.0
            snapGuideVerticalCenter = true
        } else {
            snapGuideVerticalCenter = false
        }

        if abs(centerY - 0.5) < snapThreshold {
            newY = 0.5 - start.height / 2.0
            snapGuideHorizontalCenter = true
        } else {
            snapGuideHorizontalCenter = false
        }

        return CGRect(x: newX, y: newY, width: start.width, height: start.height)
    }

    private func updateBoxRect(boxIdx: Int, rect: CGRect) {
        guard presentation != nil,
              safeSlideIndex < (presentation?.slides.count ?? 0),
              boxIdx < (presentation?.slides[safeSlideIndex].textBoxes.count ?? 0) else { return }
        presentation?.slides[safeSlideIndex].textBoxes[boxIdx].normRect = rect
        presentation?.slides[safeSlideIndex].textBoxes[boxIdx].didModifyStyleOrGeometry = true
        presentation?.slides[safeSlideIndex].isModified = true
        hasUnsavedChanges = true
    }

    private func updateTableRect(tblIdx: Int, rect: CGRect) {
        guard presentation != nil,
              safeSlideIndex < (presentation?.slides.count ?? 0),
              tblIdx < (presentation?.slides[safeSlideIndex].tables.count ?? 0) else { return }
        presentation?.slides[safeSlideIndex].tables[tblIdx].normRect = rect
        presentation?.slides[safeSlideIndex].isModified = true
        hasUnsavedChanges = true
    }

    // MARK: - Undo / Redo Coalesced

    private func pushDiscreteUndoSnapshot() {
        guard let pres = presentation else { return }
        lastTextUndoCoalesceKey = nil
        if undoStack.last != pres {
            undoStack.append(pres)
            if undoStack.count > Self.maxUndoDepth { undoStack.removeFirst() }
            redoStack.removeAll()
        }
    }

    private func pushCoalescedTextUndoSnapshot(key: String) {
        guard let pres = presentation else { return }
        let now = Date()
        let shouldStartNewGroup = (lastTextUndoCoalesceKey != key)
            || (now.timeIntervalSince(lastTextUndoTimestamp) > Self.undoCoalesceWindowSeconds)

        if shouldStartNewGroup {
            if undoStack.last != pres {
                undoStack.append(pres)
                if undoStack.count > Self.maxUndoDepth { undoStack.removeFirst() }
            }
            redoStack.removeAll()
        }
        lastTextUndoCoalesceKey = key
        lastTextUndoTimestamp = now
    }

    private func performUndo() {
        guard isEditorActive, let prev = undoStack.popLast(), let cur = presentation else { return }
        lastTextUndoCoalesceKey = nil
        redoStack.append(cur)
        presentation = prev
        activeSlideIndex = min(safeSlideIndex, max(0, prev.slides.count - 1))
        if let slide = activeSlide,
           let currentID = selectedBoxID,
           !slide.textBoxes.contains(where: { $0.id == currentID }) {
            selectBox(id: slide.textBoxes.first?.id)
        }
        hasUnsavedChanges = (prev != savedBaseline)
    }

    private func performRedo() {
        guard isEditorActive, let next = redoStack.popLast(), let cur = presentation else { return }
        lastTextUndoCoalesceKey = nil
        undoStack.append(cur)
        presentation = next
        activeSlideIndex = min(safeSlideIndex, max(0, next.slides.count - 1))
        if let slide = activeSlide,
           let currentID = selectedBoxID,
           !slide.textBoxes.contains(where: { $0.id == currentID }) {
            selectBox(id: slide.textBoxes.first?.id)
        }
        hasUnsavedChanges = (next != savedBaseline)
    }

    // MARK: - Acciones de Mutación (Formas, Tablas, Z-Order, Alineación, Rotación, Auto-Fit, Temas)

    private func mutateSelectedBox(_ mutate: (inout PPTXTextBox) -> Void) {
        guard isEditorActive, let boxIdx = selectedBoxIndex, presentation != nil else { return }
        pushDiscreteUndoSnapshot()
        mutate(&presentation!.slides[safeSlideIndex].textBoxes[boxIdx])
        presentation!.slides[safeSlideIndex].isModified = true
        hasUnsavedChanges = true
    }

    private func mutateSelectedVisualStyle(
        borderHex: String?? = nil,
        borderWidth: Double? = nil,
        cornerRadius: Double? = nil,
        opacity: Double? = nil,
        hasDropShadow: Bool? = nil
    ) {
        guard isEditorActive, presentation != nil else { return }
        if let boxIdx = selectedBoxIndex {
            pushDiscreteUndoSnapshot()
            if let borderHex { presentation!.slides[safeSlideIndex].textBoxes[boxIdx].borderColorHex = borderHex }
            if let borderWidth { presentation!.slides[safeSlideIndex].textBoxes[boxIdx].borderWidthPt = borderWidth }
            if let cornerRadius { presentation!.slides[safeSlideIndex].textBoxes[boxIdx].cornerRadiusPt = cornerRadius }
            if let opacity { presentation!.slides[safeSlideIndex].textBoxes[boxIdx].opacity = opacity }
            if let hasDropShadow { presentation!.slides[safeSlideIndex].textBoxes[boxIdx].hasDropShadow = hasDropShadow }
            presentation!.slides[safeSlideIndex].textBoxes[boxIdx].didModifyStyleOrGeometry = true
            presentation!.slides[safeSlideIndex].isModified = true
            hasUnsavedChanges = true
        } else if let imgIdx = selectedImageIndex {
            pushDiscreteUndoSnapshot()
            if let borderHex { presentation!.slides[safeSlideIndex].images[imgIdx].borderColorHex = borderHex }
            if let borderWidth { presentation!.slides[safeSlideIndex].images[imgIdx].borderWidthPt = borderWidth }
            if let cornerRadius { presentation!.slides[safeSlideIndex].images[imgIdx].cornerRadiusPt = cornerRadius }
            if let opacity { presentation!.slides[safeSlideIndex].images[imgIdx].opacity = opacity }
            if let hasDropShadow { presentation!.slides[safeSlideIndex].images[imgIdx].hasDropShadow = hasDropShadow }
            presentation!.slides[safeSlideIndex].isModified = true
            hasUnsavedChanges = true
        }
    }

    private func insertShape(_ kind: PPTXShapeKind) {
        guard isEditorActive, presentation != nil else { return }
        pushDiscreteUndoSnapshot()

        let count = presentation!.slides[safeSlideIndex].textBoxes.count
        let offsetShift = Double(count % 4) * 0.04
        let rect: CGRect
        let fillHex: String?
        let borderHex: String?
        let borderW: Double
        let textCol: String?
        let defaultText: String
        let radius: Double

        switch kind {
        case .horizontalLine:
            rect = CGRect(x: 0.12, y: min(0.84, 0.48 + offsetShift), width: 0.76, height: 0.04)
            fillHex = nil
            borderHex = "1D4ED8"
            borderW = 3.0
            textCol = nil
            defaultText = ""
            radius = 0
        case .ellipse:
            rect = CGRect(x: 0.34 + offsetShift, y: 0.28 + offsetShift, width: 0.28, height: 0.34)
            fillHex = "DBEAFE"
            borderHex = "1D4ED8"
            borderW = 2.0
            textCol = "1E3A8A"
            defaultText = loc.text(es: "Etiqueta", en: "Label")
            radius = 0
        case .rightArrow:
            rect = CGRect(x: 0.28 + offsetShift, y: 0.36 + offsetShift, width: 0.36, height: 0.18)
            fillHex = "EA580C"
            borderHex = "9A3412"
            borderW = 1.5
            textCol = "FFFFFF"
            defaultText = loc.text(es: "Siguiente", en: "Next Step")
            radius = 0
        case .callout:
            rect = CGRect(x: 0.24 + offsetShift, y: 0.26 + offsetShift, width: 0.42, height: 0.28)
            fillHex = "FEF3C7"
            borderHex = "D97706"
            borderW = 1.5
            textCol = "78350F"
            defaultText = loc.text(es: "Comentario destacado…", en: "Callout note…")
            radius = 12
        case .roundedRectangle:
            rect = CGRect(x: 0.22 + offsetShift, y: 0.28 + offsetShift, width: 0.44, height: 0.24)
            fillHex = "E0F2FE"
            borderHex = "0284C7"
            borderW = 1.5
            textCol = "0C4A6E"
            defaultText = loc.text(es: "Tarjeta destacada", en: "Highlight Card")
            radius = 16
        case .rectangle, .textBox:
            rect = CGRect(x: 0.22 + offsetShift, y: 0.28 + offsetShift, width: 0.44, height: 0.24)
            fillHex = "F1F5F9"
            borderHex = "64748B"
            borderW = 1.5
            textCol = "18181B"
            defaultText = loc.text(es: "Forma", en: "Shape")
            radius = 4
        }

        let newShape = PPTXTextBox(
            shapeIndex: nil,
            isTitle: false,
            normRect: rect,
            text: defaultText,
            fontSizePt: 18,
            isBold: kind == .rightArrow,
            textColorHex: textCol,
            fillColorHex: fillHex,
            didModifyFill: fillHex != nil,
            alignment: .center,
            shapeKind: kind,
            borderColorHex: borderHex,
            borderWidthPt: borderW,
            cornerRadiusPt: radius,
            hasDropShadow: kind == .roundedRectangle || kind == .callout,
            didModifyStyleOrGeometry: true
        )

        presentation!.slides[safeSlideIndex].textBoxes.append(newShape)
        presentation!.slides[safeSlideIndex].isModified = true
        selectBox(id: newShape.id)
        hasUnsavedChanges = true
    }

    private func insertMiniTable(rows: Int, cols: Int, headerFillHex: String) {
        guard isEditorActive, presentation != nil else { return }
        pushDiscreteUndoSnapshot()

        var data: [[String]] = []
        let headerRow = (1...cols).map { loc.text(es: "Columna \($0)", en: "Column \($0)") }
        data.append(headerRow)
        for r in 1..<rows {
            data.append((1...cols).map { c in
                c == 1 ? loc.text(es: "Fila \(r)", en: "Item \(r)") : "—"
            })
        }

        let table = PPTXSlideTable(
            normRect: CGRect(x: 0.08, y: 0.30, width: 0.84, height: min(0.54, 0.14 + Double(rows) * 0.085)),
            rows: data,
            headerFillHex: headerFillHex,
            headerTextHex: "FFFFFF",
            cellTextHex: "18181B",
            isNewlyAdded: true
        )
        presentation!.slides[safeSlideIndex].tables.append(table)
        presentation!.slides[safeSlideIndex].isModified = true
        selectTable(id: table.id)
        hasUnsavedChanges = true
        showToast(loc.text(es: "Tabla \(rows)×\(cols) insertada", en: "Inserted \(rows)×\(cols) table"))
    }

    private func addRowToSelectedTable() {
        guard isEditorActive, let tblIdx = selectedTableIndex, presentation != nil else { return }
        pushDiscreteUndoSnapshot()
        let cols = max(1, presentation!.slides[safeSlideIndex].tables[tblIdx].columnCount)
        let rowNum = presentation!.slides[safeSlideIndex].tables[tblIdx].rows.count
        let newRow = (1...cols).map { $0 == 1 ? loc.text(es: "Fila \(rowNum)", en: "Item \(rowNum)") : "—" }
        presentation!.slides[safeSlideIndex].tables[tblIdx].rows.append(newRow)
        presentation!.slides[safeSlideIndex].isModified = true
        hasUnsavedChanges = true
    }

    private func addColumnToSelectedTable() {
        guard isEditorActive, let tblIdx = selectedTableIndex, presentation != nil else { return }
        pushDiscreteUndoSnapshot()
        let nextCol = presentation!.slides[safeSlideIndex].tables[tblIdx].columnCount + 1
        for rIdx in presentation!.slides[safeSlideIndex].tables[tblIdx].rows.indices {
            let val = rIdx == 0 ? loc.text(es: "Columna \(nextCol)", en: "Column \(nextCol)") : "—"
            presentation!.slides[safeSlideIndex].tables[tblIdx].rows[rIdx].append(val)
        }
        presentation!.slides[safeSlideIndex].isModified = true
        hasUnsavedChanges = true
    }

    private func reorderSelectedBoxZOrder(_ action: PPTXZOrderAction) {
        guard isEditorActive, let idx = selectedBoxIndex, presentation != nil else { return }
        let count = presentation!.slides[safeSlideIndex].textBoxes.count
        guard count > 1 else { return }

        let targetIdx: Int
        switch action {
        case .bringToFront: targetIdx = count - 1
        case .bringForward: targetIdx = min(count - 1, idx + 1)
        case .sendBackward: targetIdx = max(0, idx - 1)
        case .sendToBack: targetIdx = 0
        }
        guard targetIdx != idx else { return }

        pushDiscreteUndoSnapshot()
        let box = presentation!.slides[safeSlideIndex].textBoxes.remove(at: idx)
        presentation!.slides[safeSlideIndex].textBoxes.insert(box, at: targetIdx)
        presentation!.slides[safeSlideIndex].didModifyZOrder = true
        presentation!.slides[safeSlideIndex].isModified = true
        hasUnsavedChanges = true
    }

    private func alignSelectedElement(_ alignment: PPTXObjectAlignmentAction) {
        guard isEditorActive, presentation != nil else { return }

        func alignedRect(from rect: CGRect) -> CGRect {
            var r = rect
            switch alignment {
            case .left: r.origin.x = 0.05
            case .center: r.origin.x = max(0, (1.0 - r.width) / 2.0)
            case .right: r.origin.x = max(0, 0.95 - r.width)
            case .top: r.origin.y = 0.05
            case .middle: r.origin.y = max(0, (1.0 - r.height) / 2.0)
            case .bottom: r.origin.y = max(0, 0.95 - r.height)
            }
            return r
        }

        if let boxIdx = selectedBoxIndex {
            pushDiscreteUndoSnapshot()
            let updated = alignedRect(from: presentation!.slides[safeSlideIndex].textBoxes[boxIdx].normRect)
            presentation!.slides[safeSlideIndex].textBoxes[boxIdx].normRect = updated
            presentation!.slides[safeSlideIndex].textBoxes[boxIdx].didModifyStyleOrGeometry = true
            presentation!.slides[safeSlideIndex].isModified = true
            hasUnsavedChanges = true
        } else if let imgIdx = selectedImageIndex {
            pushDiscreteUndoSnapshot()
            presentation!.slides[safeSlideIndex].images[imgIdx].normRect = alignedRect(from: presentation!.slides[safeSlideIndex].images[imgIdx].normRect)
            presentation!.slides[safeSlideIndex].isModified = true
            hasUnsavedChanges = true
        } else if let tblIdx = selectedTableIndex {
            pushDiscreteUndoSnapshot()
            presentation!.slides[safeSlideIndex].tables[tblIdx].normRect = alignedRect(from: presentation!.slides[safeSlideIndex].tables[tblIdx].normRect)
            presentation!.slides[safeSlideIndex].isModified = true
            hasUnsavedChanges = true
        }
    }

    private func rotateSelectedElement(delta: Double) {
        guard isEditorActive, presentation != nil else { return }
        if let boxIdx = selectedBoxIndex {
            pushDiscreteUndoSnapshot()
            let cur = presentation!.slides[safeSlideIndex].textBoxes[boxIdx].rotationDegrees
            presentation!.slides[safeSlideIndex].textBoxes[boxIdx].rotationDegrees = (cur + delta).truncatingRemainder(dividingBy: 360)
            presentation!.slides[safeSlideIndex].textBoxes[boxIdx].didModifyStyleOrGeometry = true
            presentation!.slides[safeSlideIndex].isModified = true
            hasUnsavedChanges = true
        } else if let imgIdx = selectedImageIndex {
            pushDiscreteUndoSnapshot()
            let cur = presentation!.slides[safeSlideIndex].images[imgIdx].rotationDegrees
            presentation!.slides[safeSlideIndex].images[imgIdx].rotationDegrees = (cur + delta).truncatingRemainder(dividingBy: 360)
            presentation!.slides[safeSlideIndex].isModified = true
            hasUnsavedChanges = true
        } else if let tblIdx = selectedTableIndex {
            pushDiscreteUndoSnapshot()
            let cur = presentation!.slides[safeSlideIndex].tables[tblIdx].rotationDegrees
            presentation!.slides[safeSlideIndex].tables[tblIdx].rotationDegrees = (cur + delta).truncatingRemainder(dividingBy: 360)
            presentation!.slides[safeSlideIndex].isModified = true
            hasUnsavedChanges = true
        }
    }

    private func resetSelectedElementRotation() {
        guard isEditorActive, presentation != nil else { return }
        if let boxIdx = selectedBoxIndex {
            pushDiscreteUndoSnapshot()
            presentation!.slides[safeSlideIndex].textBoxes[boxIdx].rotationDegrees = 0
            presentation!.slides[safeSlideIndex].textBoxes[boxIdx].didModifyStyleOrGeometry = true
            presentation!.slides[safeSlideIndex].isModified = true
            hasUnsavedChanges = true
        } else if let imgIdx = selectedImageIndex {
            pushDiscreteUndoSnapshot()
            presentation!.slides[safeSlideIndex].images[imgIdx].rotationDegrees = 0
            presentation!.slides[safeSlideIndex].isModified = true
            hasUnsavedChanges = true
        } else if let tblIdx = selectedTableIndex {
            pushDiscreteUndoSnapshot()
            presentation!.slides[safeSlideIndex].tables[tblIdx].rotationDegrees = 0
            presentation!.slides[safeSlideIndex].isModified = true
            hasUnsavedChanges = true
        }
    }

    private func autoFitSelectedBoxText() {
        guard isEditorActive, let box = selectedBox, let pres = presentation else { return }
        let trimmed = box.text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }

        let canvasW: CGFloat = 760.0
        let canvasH: CGFloat = canvasW / max(1.0, pres.aspectRatio)
        let boxW = max(60, box.normRect.width * canvasW - 18)
        let boxH = max(24, box.normRect.height * canvasH - 12)
        let family = activeBoxFontFamilyName

        var low: Double = 8.0
        var high: Double = 72.0
        var best: Double = 10.0

        for _ in 0..<10 {
            let mid = (low + high) / 2.0
            let font = PreviewFontResolver.resolveNSFont(
                familyName: family,
                size: CGFloat(mid),
                weight: box.isBold ? .bold : .regular,
                italic: box.isItalic
            )
            let para = NSMutableParagraphStyle()
            para.lineHeightMultiple = CGFloat(box.lineSpacingMultiplier)
            let attrs: [NSAttributedString.Key: Any] = [
                .font: font,
                .paragraphStyle: para
            ]
            let measured = (box.text as NSString).boundingRect(
                with: CGSize(width: boxW, height: .greatestFiniteMagnitude),
                options: [.usesLineFragmentOrigin, .usesFontLeading],
                attributes: attrs
            )
            if measured.height <= boxH && measured.width <= boxW + 2 {
                best = mid
                low = mid
            } else {
                high = mid
            }
        }

        let finalPt = max(8, min(72, floor(best)))
        mutateSelectedBox { $0.fontSizePt = finalPt }
        showToast(loc.text(es: "Texto ajustado a \(Int(finalPt)) pt", en: "Auto-fitted text to \(Int(finalPt)) pt"))
    }

    private func performGlobalFontReplacement() {
        guard isEditorActive, presentation != nil else { return }
        pushDiscreteUndoSnapshot()
        let src: String? = (replaceFontSource == "__ALL__") ? nil : replaceFontSource
        let count = presentation!.replaceFont(from: src, to: replaceFontTarget)
        if count > 0 {
            hasUnsavedChanges = true
            showToast(loc.text(
                es: "Fuente cambiada a \(replaceFontTarget) (\(count) elementos)",
                en: "Replaced font with \(replaceFontTarget) (\(count) items)"
            ))
        } else {
            showToast(loc.text(es: "Sin elementos que actualizar", en: "No items matched"))
        }
    }

    private func setActiveSlideBackground(hex: String?, allSlides: Bool) {
        guard isEditorActive, presentation != nil else { return }
        pushDiscreteUndoSnapshot()
        let indices = allSlides ? Array(presentation!.slides.indices) : [safeSlideIndex]
        for idx in indices where idx < presentation!.slides.count {
            presentation!.slides[idx].backgroundColorHex = hex
            presentation!.slides[idx].gradientBackground = nil
            presentation!.slides[idx].didModifyBackground = true
            presentation!.slides[idx].isModified = true
        }
        hasUnsavedChanges = true
    }

    private func setActiveSlideGradient(_ gradient: PPTXGradientBackground, allSlides: Bool) {
        guard isEditorActive, presentation != nil else { return }
        pushDiscreteUndoSnapshot()
        let indices = allSlides ? Array(presentation!.slides.indices) : [safeSlideIndex]
        for idx in indices where idx < presentation!.slides.count {
            presentation!.slides[idx].gradientBackground = gradient
            presentation!.slides[idx].backgroundColorHex = nil
            presentation!.slides[idx].didModifyBackground = true
            presentation!.slides[idx].isModified = true
        }
        hasUnsavedChanges = true
    }

    private func applyCustomGradient(allSlides: Bool) {
        let startHex = OfficeColorCodec.hexRGB(from: NSColor(customGradientStartColor)) ?? "0F172A"
        let endHex = OfficeColorCodec.hexRGB(from: NSColor(customGradientEndColor)) ?? "1E3A8A"
        let grad = PPTXGradientBackground(startHex: startHex, endHex: endHex, angleDegrees: customGradientAngle)
        setActiveSlideGradient(grad, allSlides: allSlides)
    }

    private func setSlideTransition(_ transition: PPTXSlideTransition, allSlides: Bool) {
        guard isEditorActive, presentation != nil else { return }
        pushDiscreteUndoSnapshot()
        let indices = allSlides ? Array(presentation!.slides.indices) : [safeSlideIndex]
        for idx in indices where idx < presentation!.slides.count {
            presentation!.slides[idx].transition = transition
            presentation!.slides[idx].isModified = true
        }
        hasUnsavedChanges = true
        showToast(loc.text(
            es: "Transición: \(localizedTransitionName(transition))",
            en: "Transition: \(localizedTransitionName(transition))"
        ))
    }

    private func toggleHideCurrentSlide() {
        guard isEditorActive, presentation != nil, safeSlideIndex < (presentation?.slides.count ?? 0) else { return }
        pushDiscreteUndoSnapshot()
        presentation!.slides[safeSlideIndex].isHidden.toggle()
        presentation!.slides[safeSlideIndex].isModified = true
        hasUnsavedChanges = true
        let isHidden = presentation!.slides[safeSlideIndex].isHidden
        showToast(
            isHidden
                ? loc.text(es: "Diapositiva marcada como oculta en presentación", en: "Slide hidden in Slideshow")
                : loc.text(es: "Diapositiva visible nuevamente", en: "Slide visible again")
        )
    }

    private func applySectionTitle(_ raw: String?) {
        guard isEditorActive, presentation != nil, safeSlideIndex < (presentation?.slides.count ?? 0) else { return }
        pushDiscreteUndoSnapshot()
        let cleaned = raw?.trimmingCharacters(in: .whitespacesAndNewlines)
        presentation!.slides[safeSlideIndex].sectionTitle = (cleaned?.isEmpty == false) ? cleaned : nil
        presentation!.slides[safeSlideIndex].isModified = true
        hasUnsavedChanges = true
    }

    private func applyThemePreset(_ preset: PPTXThemePreset, allSlides: Bool) {
        guard isEditorActive, presentation != nil else { return }
        pushDiscreteUndoSnapshot()
        let targetIndices: [Int] = allSlides ? Array(presentation!.slides.indices) : [safeSlideIndex]

        for idx in targetIndices where idx < presentation!.slides.count {
            presentation!.slides[idx].backgroundColorHex = preset.backgroundHex
            presentation!.slides[idx].gradientBackground = nil
            presentation!.slides[idx].didModifyBackground = true
            presentation!.slides[idx].isModified = true
            for bIdx in presentation!.slides[idx].textBoxes.indices {
                let isTitle = presentation!.slides[idx].textBoxes[bIdx].isTitle
                presentation!.slides[idx].textBoxes[bIdx].textColorHex = isTitle ? preset.titleColorHex : preset.bodyColorHex
                presentation!.slides[idx].textBoxes[bIdx].fontFamily = preset.fontFamily
            }
        }
        hasUnsavedChanges = true
        showToast(
            allSlides
                ? loc.text(es: "Tema «\(preset.localizedName)» aplicado a todas", en: "Theme \"\(preset.localizedName)\" applied to all slides")
                : loc.text(es: "Tema «\(preset.localizedName)» aplicado", en: "Theme \"\(preset.localizedName)\" applied")
        )
    }

    private func setAspectRatio(fourByThree: Bool) {
        guard isEditorActive, presentation != nil else { return }
        pushDiscreteUndoSnapshot()
        presentation!.aspectRatio = fourByThree ? (4.0 / 3.0) : (16.0 / 9.0)
        presentation!.didModifyAspectRatio = true
        hasUnsavedChanges = true
        showToast(loc.text(
            es: "Relación de aspecto: \(fourByThree ? "4:3" : "16:9")",
            en: "Aspect ratio: \(fourByThree ? "4:3" : "16:9")"
        ))
    }

    private func addTextBoxToCurrentSlide(initialText: String = "", bulleted: Bool = false) {
        guard isEditorActive, presentation != nil else { return }
        pushDiscreteUndoSnapshot()
        let count = presentation!.slides[safeSlideIndex].textBoxes.count
        let y = min(0.72, 0.22 + Double(count % 4) * 0.16)
        let darkBg = activeSlide.map(Self.isDarkSlideBackground) ?? false
        let newBox = PPTXTextBox(
            shapeIndex: nil,
            isTitle: false,
            normRect: CGRect(x: 0.08, y: y, width: 0.84, height: 0.22),
            text: initialText.isEmpty ? loc.text(es: "Nuevo texto…", en: "New text…") : initialText,
            fontSizePt: 20,
            textColorHex: darkBg ? "F8FAFC" : nil,
            isBulleted: bulleted
        )
        presentation!.slides[safeSlideIndex].textBoxes.append(newBox)
        presentation!.slides[safeSlideIndex].isModified = true
        selectBox(id: newBox.id)
        hasUnsavedChanges = true
    }

    private func addBulletItemToCurrentSlide() {
        guard isEditorActive, presentation != nil else { return }
        if selectedBoxIndex != nil {
            mutateSelectedBox { box in
                box.isBulleted = true
                let placeholder = loc.text(es: "Nuevo punto", en: "New bullet item")
                if box.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    box.text = placeholder
                } else {
                    box.text += "\n\(placeholder)"
                }
            }
        } else {
            addTextBoxToCurrentSlide(
                initialText: loc.text(es: "Primer punto\nSegundo punto", en: "First item\nSecond item"),
                bulleted: true
            )
        }
    }

    private func duplicateSelectedTextBox() {
        guard isEditorActive, let box = selectedBox, presentation != nil else { return }
        pushDiscreteUndoSnapshot()
        let shiftedRect = CGRect(
            x: min(0.82, box.normRect.origin.x + 0.04),
            y: min(0.76, box.normRect.origin.y + 0.05),
            width: box.normRect.width,
            height: box.normRect.height
        )
        let copy = PPTXTextBox(
            shapeIndex: nil,
            isTitle: false,
            normRect: shiftedRect,
            text: box.text,
            fontFamily: box.fontFamily,
            fontSizePt: box.fontSizePt,
            isBold: box.isBold,
            isItalic: box.isItalic,
            isUnderline: box.isUnderline,
            isStrikethrough: box.isStrikethrough,
            textColorHex: box.textColorHex,
            fillColorHex: box.fillColorHex,
            didModifyFill: box.fillColorHex != nil,
            alignment: box.alignment,
            isBulleted: box.isBulleted,
            shapeKind: box.shapeKind,
            borderColorHex: box.borderColorHex,
            borderWidthPt: box.borderWidthPt,
            cornerRadiusPt: box.cornerRadiusPt,
            opacity: box.opacity,
            hasDropShadow: box.hasDropShadow,
            rotationDegrees: box.rotationDegrees,
            lineSpacingMultiplier: box.lineSpacingMultiplier,
            didModifyStyleOrGeometry: true
        )
        presentation!.slides[safeSlideIndex].textBoxes.append(copy)
        presentation!.slides[safeSlideIndex].isModified = true
        selectBox(id: copy.id)
        hasUnsavedChanges = true
    }

    private func deleteSelectedElement() {
        guard isEditorActive, presentation != nil else { return }
        if let boxIdx = selectedBoxIndex {
            pushDiscreteUndoSnapshot()
            let removed = presentation!.slides[safeSlideIndex].textBoxes.remove(at: boxIdx)
            if let shapeIdx = removed.shapeIndex {
                presentation!.slides[safeSlideIndex].deletedShapeIndices.insert(shapeIdx)
            }
            presentation!.slides[safeSlideIndex].isModified = true
            selectBox(id: presentation!.slides[safeSlideIndex].textBoxes.first?.id)
            hasUnsavedChanges = true
        } else if let tblIdx = selectedTableIndex {
            pushDiscreteUndoSnapshot()
            presentation!.slides[safeSlideIndex].tables.remove(at: tblIdx)
            presentation!.slides[safeSlideIndex].isModified = true
            selectBox(id: presentation!.slides[safeSlideIndex].textBoxes.first?.id)
            hasUnsavedChanges = true
        } else if let imgIdx = selectedImageIndex {
            pushDiscreteUndoSnapshot()
            presentation!.slides[safeSlideIndex].images.remove(at: imgIdx)
            presentation!.slides[safeSlideIndex].isModified = true
            selectBox(id: presentation!.slides[safeSlideIndex].textBoxes.first?.id)
            hasUnsavedChanges = true
        }
    }

    private func insertImageIntoCurrentSlide() {
        guard isEditorActive, presentation != nil else { return }
        let panel = NSOpenPanel()
        panel.title = loc.text(es: "Insertar imagen en la diapositiva", en: "Insert Image into Slide")
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.allowedContentTypes = [.png, .jpeg, .tiff, .gif, .heic]
        guard panel.runModal() == .OK, let url = panel.url else { return }

        guard let rawData = try? Data(contentsOf: url),
              let image = NSImage(data: rawData) else {
            showToast(loc.text(es: "No se pudo leer la imagen seleccionada", en: "Could not read selected image"), isError: true)
            return
        }

        let finalData: Data
        let ext = url.pathExtension.lowercased()
        if ext == "png" || ext == "jpg" || ext == "jpeg" {
            finalData = rawData
        } else if let tiff = image.tiffRepresentation,
                  let rep = NSBitmapImageRep(data: tiff),
                  let png = rep.representation(using: .png, properties: [:]) {
            finalData = png
        } else {
            finalData = rawData
        }

        pushDiscreteUndoSnapshot()
        let embedded = PPTXEmbeddedImage(
            normRect: CGRect(x: 0.56, y: 0.24, width: 0.36, height: 0.48),
            imageData: finalData,
            isNewlyAdded: true
        )
        presentation!.slides[safeSlideIndex].images.append(embedded)
        presentation!.slides[safeSlideIndex].isModified = true
        selectImage(id: embedded.id)
        hasUnsavedChanges = true
        showToast(loc.text(es: "Imagen insertada", en: "Image inserted"))
    }

    // MARK: - Generador de los 7 Diseños Visuales de Diapositiva

    private func buildBoxes(for layout: PPTXSlideLayoutKind, darkBg: Bool) -> [PPTXTextBox] {
        let titleHex = darkBg ? "F8FAFC" : "18181B"
        let bodyHex = darkBg ? "CBD5E1" : "334155"
        let accentHex = "D9531E"

        switch layout {
        case .blank:
            return []
        case .titleSlide:
            return [
                PPTXTextBox(
                    isTitle: true,
                    normRect: CGRect(x: 0.08, y: 0.30, width: 0.84, height: 0.22),
                    text: loc.text(es: "Título de la presentación", en: "Presentation Title"),
                    fontSizePt: 42,
                    isBold: true,
                    textColorHex: titleHex,
                    alignment: .center
                ),
                PPTXTextBox(
                    isTitle: false,
                    normRect: CGRect(x: 0.14, y: 0.55, width: 0.72, height: 0.15),
                    text: loc.text(es: "Subtítulo · Autor · Fecha", en: "Subtitle · Author · Date"),
                    fontSizePt: 20,
                    textColorHex: bodyHex,
                    alignment: .center
                )
            ]
        case .titleAndContent:
            return [
                PPTXTextBox(
                    isTitle: true,
                    normRect: CGRect(x: 0.07, y: 0.07, width: 0.86, height: 0.16),
                    text: loc.text(es: "Título de la diapositiva", en: "Slide Title"),
                    fontSizePt: 30,
                    isBold: true,
                    textColorHex: titleHex
                ),
                PPTXTextBox(
                    isTitle: false,
                    normRect: CGRect(x: 0.07, y: 0.27, width: 0.86, height: 0.58),
                    text: loc.text(es: "Primer punto clave\nSegundo punto clave\nTercer punto clave", en: "First key point\nSecond key point\nThird key point"),
                    fontSizePt: 18,
                    textColorHex: bodyHex,
                    isBulleted: true
                )
            ]
        case .twoContent:
            return [
                PPTXTextBox(
                    isTitle: true,
                    normRect: CGRect(x: 0.07, y: 0.07, width: 0.86, height: 0.15),
                    text: loc.text(es: "Dos contenidos", en: "Two Content Layout"),
                    fontSizePt: 28,
                    isBold: true,
                    textColorHex: titleHex
                ),
                PPTXTextBox(
                    isTitle: false,
                    normRect: CGRect(x: 0.07, y: 0.26, width: 0.41, height: 0.58),
                    text: loc.text(es: "Bloque izquierdo…", en: "Left content…"),
                    fontSizePt: 17,
                    textColorHex: bodyHex,
                    isBulleted: true
                ),
                PPTXTextBox(
                    isTitle: false,
                    normRect: CGRect(x: 0.52, y: 0.26, width: 0.41, height: 0.58),
                    text: loc.text(es: "Bloque derecho…", en: "Right content…"),
                    fontSizePt: 17,
                    textColorHex: bodyHex,
                    isBulleted: true
                )
            ]
        case .comparison:
            return [
                PPTXTextBox(
                    isTitle: true,
                    normRect: CGRect(x: 0.07, y: 0.06, width: 0.86, height: 0.14),
                    text: loc.text(es: "Comparativa", en: "Comparison"),
                    fontSizePt: 28,
                    isBold: true,
                    textColorHex: titleHex
                ),
                PPTXTextBox(
                    isTitle: false,
                    normRect: CGRect(x: 0.07, y: 0.22, width: 0.41, height: 0.10),
                    text: loc.text(es: "Opción A", en: "Option A"),
                    fontSizePt: 18,
                    isBold: true,
                    textColorHex: "FFFFFF",
                    fillColorHex: "1D4ED8",
                    didModifyFill: true,
                    alignment: .center,
                    shapeKind: .roundedRectangle,
                    cornerRadiusPt: 8,
                    didModifyStyleOrGeometry: true
                ),
                PPTXTextBox(
                    isTitle: false,
                    normRect: CGRect(x: 0.52, y: 0.22, width: 0.41, height: 0.10),
                    text: loc.text(es: "Opción B", en: "Option B"),
                    fontSizePt: 18,
                    isBold: true,
                    textColorHex: "FFFFFF",
                    fillColorHex: "0F766E",
                    didModifyFill: true,
                    alignment: .center,
                    shapeKind: .roundedRectangle,
                    cornerRadiusPt: 8,
                    didModifyStyleOrGeometry: true
                ),
                PPTXTextBox(
                    isTitle: false,
                    normRect: CGRect(x: 0.07, y: 0.35, width: 0.41, height: 0.50),
                    text: loc.text(es: "Ventajas principales\nCosto estimado", en: "Key benefits\nEstimated cost"),
                    fontSizePt: 16,
                    textColorHex: bodyHex,
                    isBulleted: true
                ),
                PPTXTextBox(
                    isTitle: false,
                    normRect: CGRect(x: 0.52, y: 0.35, width: 0.41, height: 0.50),
                    text: loc.text(es: "Ventajas principales\nTiempo de entrega", en: "Key benefits\nDelivery timeline"),
                    fontSizePt: 16,
                    textColorHex: bodyHex,
                    isBulleted: true
                )
            ]
        case .pictureWithCaption:
            return [
                PPTXTextBox(
                    isTitle: true,
                    normRect: CGRect(x: 0.06, y: 0.14, width: 0.38, height: 0.20),
                    text: loc.text(es: "Título visual", en: "Visual Highlight"),
                    fontSizePt: 28,
                    isBold: true,
                    textColorHex: titleHex
                ),
                PPTXTextBox(
                    isTitle: false,
                    normRect: CGRect(x: 0.06, y: 0.37, width: 0.38, height: 0.44),
                    text: loc.text(es: "Agregá una descripción o contexto para acompañar la imagen de la derecha.", en: "Add a concise caption explaining the visual on the right."),
                    fontSizePt: 16,
                    textColorHex: bodyHex
                ),
                PPTXTextBox(
                    isTitle: false,
                    normRect: CGRect(x: 0.48, y: 0.12, width: 0.46, height: 0.72),
                    text: loc.text(es: "Espacio para imagen\n(Usá «Insertar imagen»)", en: "Image Placeholder\n(Click Insert Image)"),
                    fontSizePt: 16,
                    textColorHex: "64748B",
                    fillColorHex: "F1F5F9",
                    didModifyFill: true,
                    alignment: .center,
                    shapeKind: .roundedRectangle,
                    borderColorHex: "CBD5E1",
                    borderWidthPt: 1.5,
                    cornerRadiusPt: 12,
                    didModifyStyleOrGeometry: true
                )
            ]
        case .bigNumberKPI:
            return [
                PPTXTextBox(
                    isTitle: true,
                    normRect: CGRect(x: 0.08, y: 0.16, width: 0.84, height: 0.34),
                    text: "+42%",
                    fontSizePt: 68,
                    isBold: true,
                    textColorHex: accentHex,
                    alignment: .center
                ),
                PPTXTextBox(
                    isTitle: false,
                    normRect: CGRect(x: 0.12, y: 0.52, width: 0.76, height: 0.14),
                    text: loc.text(es: "Crecimiento interanual", en: "Year-over-Year Growth"),
                    fontSizePt: 26,
                    isBold: true,
                    textColorHex: titleHex,
                    alignment: .center
                ),
                PPTXTextBox(
                    isTitle: false,
                    normRect: CGRect(x: 0.16, y: 0.68, width: 0.68, height: 0.16),
                    text: loc.text(es: "Impulsado por la adopción de productos y retención de clientes.", en: "Driven by product adoption and customer retention across Q4."),
                    fontSizePt: 16,
                    textColorHex: bodyHex,
                    alignment: .center
                )
            ]
        }
    }

    private func addNewSlide(layout: PPTXSlideLayoutKind) {
        guard isEditorActive, presentation != nil else { return }
        pushDiscreteUndoSnapshot()

        let currentBg = activeSlide?.backgroundColorHex
        let currentGrad = activeSlide?.gradientBackground
        let darkBg = activeSlide.map(Self.isDarkSlideBackground) ?? false
        let boxes = buildBoxes(for: layout, darkBg: darkBg)

        let newSlide = PPTXSlideModel(
            archivePath: nil,
            textBoxes: boxes,
            backgroundColorHex: currentBg,
            gradientBackground: currentGrad,
            didModifyBackground: (currentBg != nil || currentGrad != nil),
            transition: activeSlide?.transition ?? .none,
            isModified: true
        )

        let insertIdx = min(presentation!.slides.count, safeSlideIndex + 1)
        presentation!.slides.insert(newSlide, at: insertIdx)
        activeSlideIndex = insertIdx
        selectBox(id: boxes.first?.id)
        hasUnsavedChanges = true
    }

    private func applyLayoutToCurrentSlide(_ layout: PPTXSlideLayoutKind) {
        guard isEditorActive, let slide = activeSlide, presentation != nil else { return }
        pushDiscreteUndoSnapshot()

        for box in slide.textBoxes {
            if let sIdx = box.shapeIndex {
                presentation!.slides[safeSlideIndex].deletedShapeIndices.insert(sIdx)
            }
        }
        let darkBg = Self.isDarkSlideBackground(slide)
        let boxes = buildBoxes(for: layout, darkBg: darkBg)
        presentation!.slides[safeSlideIndex].textBoxes = boxes
        presentation!.slides[safeSlideIndex].isModified = true
        selectBox(id: boxes.first?.id)
        hasUnsavedChanges = true
        showToast(loc.text(es: "Diseño «\(layout.localizedName)» aplicado", en: "Applied \"\(layout.localizedName)\" layout"))
    }

    private func duplicateCurrentSlide() {
        guard isEditorActive, let current = activeSlide, presentation != nil else { return }
        pushDiscreteUndoSnapshot()

        let clonedBoxes = current.textBoxes.map { b in
            PPTXTextBox(
                shapeIndex: nil,
                isTitle: b.isTitle,
                normRect: b.normRect,
                text: b.text,
                fontFamily: b.fontFamily,
                fontSizePt: b.fontSizePt,
                isBold: b.isBold,
                isItalic: b.isItalic,
                isUnderline: b.isUnderline,
                isStrikethrough: b.isStrikethrough,
                textColorHex: b.textColorHex,
                fillColorHex: b.fillColorHex,
                didModifyFill: b.fillColorHex != nil,
                alignment: b.alignment,
                isBulleted: b.isBulleted,
                shapeKind: b.shapeKind,
                borderColorHex: b.borderColorHex,
                borderWidthPt: b.borderWidthPt,
                cornerRadiusPt: b.cornerRadiusPt,
                opacity: b.opacity,
                hasDropShadow: b.hasDropShadow,
                rotationDegrees: b.rotationDegrees,
                lineSpacingMultiplier: b.lineSpacingMultiplier,
                didModifyStyleOrGeometry: true
            )
        }

        let clonedImages = current.images.map { img in
            PPTXEmbeddedImage(
                normRect: img.normRect,
                imageData: img.imageData,
                isNewlyAdded: true,
                rotationDegrees: img.rotationDegrees,
                opacity: img.opacity,
                cornerRadiusPt: img.cornerRadiusPt,
                hasDropShadow: img.hasDropShadow,
                borderColorHex: img.borderColorHex,
                borderWidthPt: img.borderWidthPt
            )
        }

        let clonedTables = current.tables.map { tbl in
            PPTXSlideTable(
                normRect: tbl.normRect,
                rows: tbl.rows,
                headerFillHex: tbl.headerFillHex,
                headerTextHex: tbl.headerTextHex,
                cellTextHex: tbl.cellTextHex,
                borderColorHex: tbl.borderColorHex,
                fontSizePt: tbl.fontSizePt,
                fontFamily: tbl.fontFamily,
                opacity: tbl.opacity,
                rotationDegrees: tbl.rotationDegrees,
                isNewlyAdded: true
            )
        }

        let copy = PPTXSlideModel(
            archivePath: nil,
            textBoxes: clonedBoxes,
            images: clonedImages,
            tables: clonedTables,
            speakerNotes: current.speakerNotes,
            backgroundColorHex: current.backgroundColorHex,
            gradientBackground: current.gradientBackground,
            didModifyBackground: current.backgroundColorHex != nil || current.gradientBackground != nil,
            transition: current.transition,
            isHidden: current.isHidden,
            sectionTitle: nil,
            isModified: true
        )

        let insertIndex = safeSlideIndex + 1
        presentation!.slides.insert(copy, at: insertIndex)
        activeSlideIndex = insertIndex
        selectBox(id: copy.textBoxes.first?.id)
        hasUnsavedChanges = true
        showToast(loc.text(es: "Diapositiva duplicada", en: "Slide duplicated"))
    }

    private func deleteCurrentSlide() {
        guard isEditorActive, let pres = presentation, pres.slides.count > 1 else { return }
        pushDiscreteUndoSnapshot()
        let removed = presentation!.slides.remove(at: safeSlideIndex)
        if let archivePath = removed.archivePath {
            presentation!.deletedSlideArchivePaths.insert(archivePath)
        }
        activeSlideIndex = min(safeSlideIndex, presentation!.slides.count - 1)
        selectBox(id: activeSlide?.textBoxes.first?.id)
        hasUnsavedChanges = true
        showToast(loc.text(es: "Diapositiva eliminada", en: "Slide deleted"))
    }

    private func moveSlide(at index: Int, direction: Int) {
        guard isEditorActive, let pres = presentation else { return }
        let target = index + direction
        guard index >= 0, index < pres.slides.count, target >= 0, target < pres.slides.count else { return }
        pushDiscreteUndoSnapshot()
        let moved = presentation!.slides.remove(at: index)
        presentation!.slides.insert(moved, at: target)
        activeSlideIndex = target
        selectBox(id: moved.textBoxes.first?.id)
        hasUnsavedChanges = true
    }

    // MARK: - Navegación, Zoom y Modo Presentación

    private func goToSlide(index: Int) {
        guard let pres = presentation, !pres.slides.isEmpty else { return }
        let clamped = min(max(0, index), pres.slides.count - 1)
        activeSlideIndex = clamped
        selectBox(id: pres.slides[clamped].textBoxes.first?.id)
    }

    private func performJumpToSlide() {
        guard let pres = presentation, !pres.slides.isEmpty else { return }
        if let number = Int(jumpToSlideInput.trimmingCharacters(in: .whitespacesAndNewlines)),
           number >= 1, number <= pres.slides.count {
            goToSlide(index: number - 1)
            showJumpToSlidePopover = false
        } else {
            showToast(
                loc.text(es: "Ingresá un número entre 1 y \(pres.slides.count)", en: "Enter a slide number between 1 and \(pres.slides.count)"),
                isError: true
            )
        }
    }

    private func zoomIn() {
        guard isEditorActive, !showSlideSorterGrid else { return }
        if let next = Self.zoomPresets.first(where: { $0 > zoomPercent }) {
            zoomPercent = next
        } else {
            zoomPercent = min(250, zoomPercent + 25)
        }
    }

    private func zoomOut() {
        guard isEditorActive, !showSlideSorterGrid else { return }
        if let prev = Self.zoomPresets.last(where: { $0 < zoomPercent }) {
            zoomPercent = prev
        } else {
            zoomPercent = max(50, zoomPercent - 25)
        }
    }

    private func setZoom(_ percent: Int) {
        zoomPercent = min(250, max(50, percent))
    }

    private func zoomToFit() {
        zoomPercent = 100
    }

    private func startSlideshow() {
        guard let pres = presentation, !pres.slides.isEmpty else { return }
        // Si la diapositiva actual está oculta, saltar a la primera visible disponible
        if pres.slides[safeSlideIndex].isHidden,
           let firstVisible = pres.slides.firstIndex(where: { !$0.isHidden }) {
            activeSlideIndex = firstVisible
        }
        withAnimation(.easeInOut(duration: 0.16)) {
            isPresentingSlideshow = true
        }
    }

    private func exitSlideshow() {
        withAnimation(.easeInOut(duration: 0.14)) {
            isPresentingSlideshow = false
        }
    }

    // MARK: - Buscar y Reemplazar en Todas las Diapositivas

    private func openFindAndReplace() {
        guard isEditorActive else { return }
        showFindReplaceBar = true
        isSearchFocused = true
    }

    private func toggleFindAndReplace() {
        showFindReplaceBar.toggle()
        if showFindReplaceBar {
            isSearchFocused = true
        }
    }

    private func jumpToSearchMatch(step: Int) {
        let matches = searchMatches
        guard !matches.isEmpty else {
            showToast(loc.text(es: "Sin coincidencias", en: "No matches found"), isError: true)
            return
        }
        let nextIndex = (activeMatchCursor + step + matches.count) % matches.count
        activeMatchCursor = nextIndex
        let match = matches[nextIndex]
        activeSlideIndex = match.slideIndex
        selectBox(id: match.boxID)
        showSlideSorterGrid = false
    }

    private func replaceCurrentMatch() {
        guard isEditorActive, presentation != nil else { return }
        let query = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return }
        let matches = searchMatches
        guard !matches.isEmpty else { return }

        let safeCursor = min(max(0, activeMatchCursor), matches.count - 1)
        let match = matches[safeCursor]
        let options: String.CompareOptions = searchCaseSensitive ? [] : [.caseInsensitive, .diacriticInsensitive]
        let original = presentation!.slides[match.slideIndex].textBoxes[match.boxIndex].text
        guard let range = original.range(of: query, options: options) else { return }

        pushDiscreteUndoSnapshot()
        var updated = original
        updated.replaceSubrange(range, with: replaceQuery)
        presentation!.slides[match.slideIndex].textBoxes[match.boxIndex].text = updated
        presentation!.slides[match.slideIndex].isModified = true
        activeSlideIndex = match.slideIndex
        selectBox(id: match.boxID)
        hasUnsavedChanges = true
        showToast(loc.text(es: "Coincidencia reemplazada", en: "Match replaced"))
    }

    private func replaceAllMatches() {
        guard isEditorActive, presentation != nil else { return }
        let query = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return }
        let options: String.CompareOptions = searchCaseSensitive ? [] : [.caseInsensitive, .diacriticInsensitive]

        var replacementCount = 0
        var updatedPres = presentation!

        for sIdx in updatedPres.slides.indices {
            var slideChanged = false
            for bIdx in updatedPres.slides[sIdx].textBoxes.indices {
                var text = updatedPres.slides[sIdx].textBoxes[bIdx].text
                var searchStart = text.startIndex
                var localReplaced = 0
                while searchStart < text.endIndex,
                      let range = text.range(of: query, options: options, range: searchStart..<text.endIndex) {
                    text.replaceSubrange(range, with: replaceQuery)
                    localReplaced += 1
                    searchStart = text.index(range.lowerBound, offsetBy: replaceQuery.count, limitedBy: text.endIndex) ?? text.endIndex
                }
                if localReplaced > 0 {
                    updatedPres.slides[sIdx].textBoxes[bIdx].text = text
                    replacementCount += localReplaced
                    slideChanged = true
                }
            }
            if slideChanged {
                updatedPres.slides[sIdx].isModified = true
            }
        }

        guard replacementCount > 0 else {
            showToast(loc.text(es: "Sin coincidencias para reemplazar", en: "No matches to replace"), isError: true)
            return
        }

        pushDiscreteUndoSnapshot()
        presentation = updatedPres
        hasUnsavedChanges = true
        activeMatchCursor = 0
        showToast(loc.text(
            es: "\(replacementCount) reemplazos aplicados",
            en: "\(replacementCount) replacements applied"
        ))
    }

    // MARK: - Portapapeles

    private func copySelectedBoxText() {
        guard let box = selectedBox else { return }
        copyStringToPasteboard(box.text)
        showToast(loc.text(es: "Texto copiado", en: "Text copied"))
    }

    private func cutSelectedBoxText() {
        guard selectedBox != nil else { return }
        copySelectedBoxText()
        mutateSelectedBox { $0.text = "" }
    }

    private func pasteTextIntoSlide() {
        guard isEditorActive,
              let text = NSPasteboard.general.string(forType: .string),
              !text.isEmpty else { return }
        if selectedBoxIndex != nil {
            mutateSelectedBox { box in
                box.text = box.text.isEmpty ? text : (box.text + "\n" + text)
            }
        } else {
            addTextBoxToCurrentSlide(initialText: text)
        }
    }

    private func copyCurrentSlideText() {
        guard let slide = activeSlide else { return }
        copyStringToPasteboard(slide.plainTextSummary)
        showToast(loc.text(es: "Texto de diapositiva copiado", en: "Slide text copied"))
    }

    private func copyAllSlidesOutline() {
        guard let pres = presentation else { return }
        let outline = pres.markdownOutline(
            slideLabelPrefix: loc.text(es: "Diapositiva", en: "Slide"),
            notesLabel: loc.text(es: "Notas del orador", en: "Speaker Notes")
        )
        copyStringToPasteboard(outline)
        showToast(loc.text(es: "Esquema completo copiado", en: "All slides outline copied"))
    }

    private func copySpeakerNotes() {
        guard let slide = activeSlide, slide.hasSpeakerNotes else { return }
        copyStringToPasteboard(slide.speakerNotes)
        showToast(loc.text(es: "Notas del orador copiadas", en: "Speaker notes copied"))
    }

    private func copyCurrentSlideAsPNG() {
        guard let slide = activeSlide, let pres = presentation,
              let image = renderSlideImage(slide: slide, slideNumber: safeSlideIndex + 1, presentation: pres, pixelWidth: 1600),
              let pngData = pngData(from: image) else {
            showToast(loc.text(es: "No se pudo renderizar la diapositiva", en: "Could not render slide"), isError: true)
            return
        }
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setData(pngData, forType: .png)
        if let tiff = image.tiffRepresentation {
            pb.setData(tiff, forType: .tiff)
        }
        showToast(loc.text(es: "Diapositiva copiada como PNG", en: "Slide copied as PNG"))
    }

    private func copyFilePath() {
        copyStringToPasteboard(fileURL.path(percentEncoded: false))
        showToast(loc.text(es: "Ruta copiada", en: "File path copied"))
    }

    private func copyStringToPasteboard(_ value: String) {
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(value, forType: .string)
    }

    // MARK: - Guardado, Exportación (PNG, Carpeta PNG 1080p, Markdown, PDF, Folleto 2/4-up) e Impresión

    private func savePresentationIfAllowed() {
        guard canSaveInPlace else {
            if !isLegacyBinaryFormat && officePrefs.isOfficeEditingEnabled && showOriginalQuickLook {
                showToast(
                    loc.text(es: "Cambiá a Editor para guardar cambios", en: "Switch to Editor to save changes"),
                    isError: true
                )
            }
            return
        }
        savePresentation(to: fileURL)
    }

    private func savePresentation(to destinationURL: URL) {
        guard var pres = presentation else { return }
        let needsStructuralReload = destinationURL == fileURL && (
            pres.slides.contains(where: { $0.archivePath == nil })
                || !pres.deletedSlideArchivePaths.isEmpty
                || pres.slides.contains(where: { $0.notesArchivePath == nil && $0.hasSpeakerNotes })
                || pres.slides.contains(where: { !$0.deletedShapeIndices.isEmpty || $0.images.contains(where: \.isNewlyAdded) })
        )

        do {
            try PPTXDocumentEngine.save(presentation: pres, to: destinationURL)
            if destinationURL == fileURL {
                if needsStructuralReload, var reloaded = try? PPTXDocumentEngine.load(from: fileURL) {
                    reloaded.showSlideNumbers = pres.showSlideNumbers
                    reloaded.footerText = pres.footerText
                    let prevIdx = safeSlideIndex
                    presentation = reloaded
                    savedBaseline = reloaded
                    activeSlideIndex = min(prevIdx, max(0, reloaded.slides.count - 1))
                    selectBox(id: activeSlide?.textBoxes.first?.id)
                } else {
                    for i in pres.slides.indices {
                        pres.slides[i].isModified = false
                        pres.slides[i].didModifyBackground = false
                        pres.slides[i].didModifyZOrder = false
                        pres.slides[i].deletedShapeIndices.removeAll()
                        for b in pres.slides[i].textBoxes.indices {
                            pres.slides[i].textBoxes[b].didModifyFill = false
                            pres.slides[i].textBoxes[b].didModifyStyleOrGeometry = false
                        }
                        for img in pres.slides[i].images.indices {
                            pres.slides[i].images[img].isNewlyAdded = false
                        }
                        for t in pres.slides[i].tables.indices {
                            pres.slides[i].tables[t].isNewlyAdded = false
                        }
                    }
                    pres.deletedSlideArchivePaths.removeAll()
                    pres.originalSlideOrder = pres.slides.compactMap(\.archivePath)
                    pres.didModifyAspectRatio = false
                    presentation = pres
                    savedBaseline = pres
                }
                hasUnsavedChanges = false
            }
            showToast(loc.text(es: "Presentación guardada", en: "Presentation saved"))
        } catch {
            showToast(error.localizedDescription, isError: true)
        }
    }

    private func savePresentationCopy() {
        if isLegacyBinaryFormat {
            let ext = fileURL.pathExtension
            guard let dest = OfficeSavePanelHelper.chooseCopyDestination(
                originalURL: fileURL,
                preferredExtension: ext,
                title: loc.text(es: "Guardar copia de presentación", en: "Save Presentation Copy")
            ) else { return }
            do {
                if FileManager.default.fileExists(atPath: dest.path(percentEncoded: false)) {
                    try FileManager.default.removeItem(at: dest)
                }
                try FileManager.default.copyItem(at: fileURL, to: dest)
                showToast(loc.text(es: "Copia guardada", en: "Copy saved"))
            } catch {
                showToast(error.localizedDescription, isError: true)
            }
            return
        }

        guard presentation != nil else { return }
        guard let dest = OfficeSavePanelHelper.chooseCopyDestination(
            originalURL: fileURL,
            preferredExtension: "pptx",
            title: loc.text(es: "Guardar copia de PowerPoint (.pptx)", en: "Save PowerPoint Copy (.pptx)")
        ) else { return }
        savePresentation(to: dest)
    }

    private func exportCurrentSlideAsPNG() {
        guard let slide = activeSlide, let pres = presentation else { return }
        let panel = NSSavePanel()
        panel.title = loc.text(es: "Exportar diapositiva como PNG", en: "Export Slide as PNG")
        panel.canCreateDirectories = true
        panel.directoryURL = fileURL.deletingLastPathComponent()
        let stem = fileURL.deletingPathExtension().lastPathComponent
        panel.nameFieldStringValue = "\(stem) - Slide \(safeSlideIndex + 1).png"
        panel.allowedContentTypes = [.png]
        guard panel.runModal() == .OK, let dest = panel.url else { return }

        guard let image = renderSlideImage(slide: slide, slideNumber: safeSlideIndex + 1, presentation: pres, pixelWidth: 1920),
              let data = pngData(from: image) else {
            showToast(loc.text(es: "No se pudo exportar la diapositiva", en: "Failed to export slide"), isError: true)
            return
        }
        do {
            try data.write(to: dest, options: .atomic)
            showToast(loc.text(es: "Diapositiva exportada como PNG (1920px)", en: "Slide exported as PNG (1920px)"))
        } catch {
            showToast(error.localizedDescription, isError: true)
        }
    }

    /// Exporta todas las diapositivas en alta resolución (1920×1080 en 16:9) a una carpeta elegida por el usuario.
    private func exportAllSlidesAsPNGFolder() {
        guard let pres = presentation, !pres.slides.isEmpty else { return }
        let panel = NSOpenPanel()
        panel.title = loc.text(es: "Elegir carpeta para exportar PNGs (1920×1080)", en: "Choose Folder to Export Slides as PNGs (1920×1080)")
        panel.prompt = loc.text(es: "Exportar aquí", en: "Export Here")
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = true
        panel.directoryURL = fileURL.deletingLastPathComponent()
        guard panel.runModal() == .OK, let folderURL = panel.url else { return }

        let stem = fileURL.deletingPathExtension().lastPathComponent
        var exportedCount = 0
        do {
            for (idx, slide) in pres.slides.enumerated() {
                if let img = renderSlideImage(slide: slide, slideNumber: idx + 1, presentation: pres, pixelWidth: 1920),
                   let data = pngData(from: img) {
                    let filename = String(format: "%@ - Slide %02d.png", stem, idx + 1)
                    try data.write(to: folderURL.appendingPathComponent(filename), options: .atomic)
                    exportedCount += 1
                }
            }
            showToast(loc.text(
                es: "\(exportedCount) diapositivas exportadas a PNG",
                en: "Exported \(exportedCount) slides as PNGs"
            ))
        } catch {
            showToast(error.localizedDescription, isError: true)
        }
    }

    /// Exporta PDF de folleto imprimible (2 diapositivas por página con renglones para notas, o cuadrícula de 4 por página).
    private func exportHandoutPDF(slidesPerPage: Int) {
        guard let pres = presentation, !pres.slides.isEmpty else { return }
        let perPage = (slidesPerPage == 4) ? 4 : 2
        let panel = NSSavePanel()
        panel.title = loc.text(
            es: "Exportar PDF de folleto (\(perPage) por página)",
            en: "Export Handout PDF (\(perPage) Slides/Page)"
        )
        panel.canCreateDirectories = true
        panel.directoryURL = fileURL.deletingLastPathComponent()
        let stem = fileURL.deletingPathExtension().lastPathComponent
        panel.nameFieldStringValue = "\(stem) - Handout \(perPage)up.pdf"
        panel.allowedContentTypes = [.pdf]
        guard panel.runModal() == .OK, let dest = panel.url else { return }

        let pdfDoc = buildHandoutPDFDocument(for: pres, slidesPerPage: perPage, title: stem)
        if pdfDoc.pageCount > 0, pdfDoc.write(to: dest) {
            showToast(loc.text(
                es: "Folleto PDF (\(perPage)/pág.) exportado",
                en: "Handout PDF (\(perPage)/page) exported"
            ))
        } else {
            showToast(loc.text(es: "No se pudo generar el PDF de folleto", en: "Could not generate Handout PDF"), isError: true)
        }
    }

    private func buildHandoutPDFDocument(for pres: PPTXPresentationModel, slidesPerPage: Int, title: String) -> PDFDocument {
        let pdfDoc = PDFDocument()
        let pageSize = CGSize(width: 1224, height: 1584) // US Letter @ 144 DPI
        let margin: CGFloat = 68
        let headerH: CGFloat = 46
        let totalSlides = pres.slides.count
        let totalPages = Int(ceil(Double(totalSlides) / Double(slidesPerPage)))

        for pageIdx in 0..<totalPages {
            let startSlide = pageIdx * slidesPerPage
            let endSlide = min(totalSlides, startSlide + slidesPerPage)
            let pageSlides = Array(startSlide..<endSlide)

            let pageImage = NSImage(size: pageSize)
            pageImage.lockFocus()
            NSColor.white.setFill()
            NSRect(origin: .zero, size: pageSize).fill()

            let titleAttrs: [NSAttributedString.Key: Any] = [
                .font: NSFont.systemFont(ofSize: 20, weight: .semibold),
                .foregroundColor: NSColor(white: 0.18, alpha: 1)
            ]
            let metaAttrs: [NSAttributedString.Key: Any] = [
                .font: NSFont.systemFont(ofSize: 16, weight: .regular),
                .foregroundColor: NSColor(white: 0.45, alpha: 1)
            ]

            (title as NSString).draw(at: NSPoint(x: margin, y: pageSize.height - margin - 24), withAttributes: titleAttrs)
            let pageNumStr = loc.text(es: "Página \(pageIdx + 1) de \(totalPages)", en: "Page \(pageIdx + 1) of \(totalPages)")
            let pageNumSize = (pageNumStr as NSString).size(withAttributes: metaAttrs)
            (pageNumStr as NSString).draw(
                at: NSPoint(x: pageSize.width - margin - pageNumSize.width, y: pageSize.height - margin - 22),
                withAttributes: metaAttrs
            )

            // Línea divisoria del encabezado
            NSColor(white: 0.85, alpha: 1).setStroke()
            let headerLine = NSBezierPath()
            headerLine.move(to: NSPoint(x: margin, y: pageSize.height - margin - headerH + 6))
            headerLine.line(to: NSPoint(x: pageSize.width - margin, y: pageSize.height - margin - headerH + 6))
            headerLine.lineWidth = 1.2
            headerLine.stroke()

            let contentTop = pageSize.height - margin - headerH - 22
            let contentH = contentTop - margin

            if slidesPerPage == 2 {
                let slotH = (contentH - 36) / 2.0
                let slideAreaW = (pageSize.width - margin * 2) * 0.56
                let notesX = margin + slideAreaW + 32
                let notesW = pageSize.width - margin - notesX

                for (slotIdx, slideIdx) in pageSlides.enumerated() {
                    let slide = pres.slides[slideIdx]
                    let slotTop = contentTop - CGFloat(slotIdx) * (slotH + 36)
                    let aspect = pres.aspectRatio
                    let drawW = min(slideAreaW, (slotH - 32) * aspect)
                    let drawH = drawW / aspect
                    let drawRect = NSRect(x: margin, y: slotTop - drawH, width: drawW, height: drawH)

                    if let rendered = renderSlideImage(slide: slide, slideNumber: slideIdx + 1, presentation: pres, pixelWidth: 1120) {
                        rendered.draw(in: drawRect)
                    }
                    NSColor(white: 0.72, alpha: 1).setStroke()
                    let border = NSBezierPath(rect: drawRect)
                    border.lineWidth = 1.5
                    border.stroke()

                    let caption = loc.text(es: "Diapositiva \(slideIdx + 1)", en: "Slide \(slideIdx + 1)")
                    (caption as NSString).draw(at: NSPoint(x: margin, y: drawRect.minY - 24), withAttributes: metaAttrs)

                    // Renglones de notas a la derecha
                    let notesHeading = loc.text(es: "Notas:", en: "Notes:")
                    (notesHeading as NSString).draw(at: NSPoint(x: notesX, y: slotTop - 22), withAttributes: metaAttrs)

                    if slide.hasSpeakerNotes {
                        let notesRect = NSRect(x: notesX, y: drawRect.minY, width: notesW, height: drawH - 30)
                        (slide.speakerNotes as NSString).draw(in: notesRect, withAttributes: metaAttrs)
                    } else {
                        NSColor(white: 0.82, alpha: 1).setStroke()
                        var lineY = slotTop - 52
                        while lineY > drawRect.minY + 6 {
                            let p = NSBezierPath()
                            p.move(to: NSPoint(x: notesX, y: lineY))
                            p.line(to: NSPoint(x: notesX + notesW, y: lineY))
                            p.lineWidth = 1.0
                            p.stroke()
                            lineY -= 32
                        }
                    }
                }
            } else {
                // Cuadrícula 2×2
                let gapX: CGFloat = 34
                let gapY: CGFloat = 46
                let cellW = (pageSize.width - margin * 2 - gapX) / 2.0
                let cellH = (contentH - gapY) / 2.0

                for (slotIdx, slideIdx) in pageSlides.enumerated() {
                    let col = slotIdx % 2
                    let row = slotIdx / 2
                    let slide = pres.slides[slideIdx]
                    let aspect = pres.aspectRatio
                    let drawW = min(cellW, (cellH - 72) * aspect)
                    let drawH = drawW / aspect
                    let x = margin + CGFloat(col) * (cellW + gapX) + (cellW - drawW) / 2.0
                    let cellTop = contentTop - CGFloat(row) * (cellH + gapY)
                    let drawRect = NSRect(x: x, y: cellTop - drawH, width: drawW, height: drawH)

                    if let rendered = renderSlideImage(slide: slide, slideNumber: slideIdx + 1, presentation: pres, pixelWidth: 960) {
                        rendered.draw(in: drawRect)
                    }
                    NSColor(white: 0.72, alpha: 1).setStroke()
                    let border = NSBezierPath(rect: drawRect)
                    border.lineWidth = 1.5
                    border.stroke()

                    let caption = loc.text(es: "Diapositiva \(slideIdx + 1)", en: "Slide \(slideIdx + 1)")
                    (caption as NSString).draw(at: NSPoint(x: x, y: drawRect.minY - 24), withAttributes: metaAttrs)

                    // 2 renglones de notas debajo de cada diapositiva
                    NSColor(white: 0.84, alpha: 1).setStroke()
                    for lineIdx in 1...2 {
                        let y = drawRect.minY - 28 - CGFloat(lineIdx) * 20
                        let p = NSBezierPath()
                        p.move(to: NSPoint(x: x, y: y))
                        p.line(to: NSPoint(x: x + drawW, y: y))
                        p.lineWidth = 1.0
                        p.stroke()
                    }
                }
            }

            pageImage.unlockFocus()
            if let pdfPage = PDFPage(image: pageImage) {
                pdfDoc.insert(pdfPage, at: pageIdx)
            }
        }

        return pdfDoc
    }

    private func exportDeckOutlineAsMarkdown() {
        guard let pres = presentation else { return }
        let panel = NSSavePanel()
        panel.title = loc.text(es: "Exportar esquema como Markdown", en: "Export Deck Outline as Markdown")
        panel.canCreateDirectories = true
        panel.directoryURL = fileURL.deletingLastPathComponent()
        let stem = fileURL.deletingPathExtension().lastPathComponent
        panel.nameFieldStringValue = "\(stem).md"
        if let mdType = UTType(filenameExtension: "md") {
            panel.allowedContentTypes = [mdType, .plainText]
        } else {
            panel.allowedContentTypes = [.plainText]
        }
        guard panel.runModal() == .OK, let dest = panel.url else { return }

        let header = "# \(stem)\n\n"
        let body = pres.markdownOutline(
            slideLabelPrefix: loc.text(es: "Diapositiva", en: "Slide"),
            notesLabel: loc.text(es: "Notas del orador", en: "Speaker Notes")
        )
        do {
            try (header + body).write(to: dest, atomically: true, encoding: .utf8)
            showToast(loc.text(es: "Esquema exportado en Markdown", en: "Outline exported as Markdown"))
        } catch {
            showToast(error.localizedDescription, isError: true)
        }
    }

    private func exportDeckAsPDF() {
        guard let pres = presentation, !pres.slides.isEmpty else { return }
        let panel = NSSavePanel()
        panel.title = loc.text(es: "Exportar presentación como PDF", en: "Export Deck as PDF")
        panel.canCreateDirectories = true
        panel.directoryURL = fileURL.deletingLastPathComponent()
        let stem = fileURL.deletingPathExtension().lastPathComponent
        panel.nameFieldStringValue = "\(stem).pdf"
        panel.allowedContentTypes = [.pdf]
        guard panel.runModal() == .OK, let dest = panel.url else { return }

        let pdfDoc = buildPDFDocument(for: pres)
        if pdfDoc.pageCount > 0, pdfDoc.write(to: dest) {
            showToast(loc.text(es: "Presentación exportada a PDF", en: "Deck exported to PDF"))
        } else {
            showToast(loc.text(es: "No se pudo generar el PDF", en: "Could not generate PDF"), isError: true)
        }
    }

    private func printPresentation() {
        guard let pres = presentation, !pres.slides.isEmpty else { return }
        let pdfDoc = buildPDFDocument(for: pres)
        guard pdfDoc.pageCount > 0 else { return }

        let printInfo = (NSPrintInfo.shared.copy() as? NSPrintInfo) ?? NSPrintInfo.shared
        printInfo.orientation = .landscape
        printInfo.isHorizontallyCentered = true
        printInfo.isVerticallyCentered = true

        if let printOp = pdfDoc.printOperation(for: printInfo, scalingMode: .pageScaleToFit, autoRotate: true) {
            printOp.showsPrintPanel = true
            printOp.showsProgressPanel = true
            printOp.run()
        }
    }

    private func buildPDFDocument(for pres: PPTXPresentationModel) -> PDFDocument {
        let pdfDoc = PDFDocument()
        for (idx, slide) in pres.slides.enumerated() {
            if let img = renderSlideImage(slide: slide, slideNumber: idx + 1, presentation: pres, pixelWidth: 1440),
               let page = PDFPage(image: img) {
                pdfDoc.insert(page, at: idx)
            }
        }
        return pdfDoc
    }

    private func renderSlideImage(
        slide: PPTXSlideModel,
        slideNumber: Int,
        presentation: PPTXPresentationModel,
        pixelWidth: CGFloat
    ) -> NSImage? {
        let slideW = pixelWidth
        let slideH = max(360, (pixelWidth / max(1.0, presentation.aspectRatio)).rounded())
        let renderer = ImageRenderer(
            content: SlideStaticRenderView(
                slide: slide,
                slideNumber: slideNumber,
                totalSlides: presentation.slides.count,
                showSlideNumbers: presentation.showSlideNumbers,
                footerText: presentation.footerText,
                themeMajorFont: presentation.themeMajorFont,
                themeMinorFont: presentation.themeMinorFont,
                width: slideW,
                height: slideH,
                isThumbnail: false
            )
            .environment(\.colorScheme, .light)
        )
        renderer.scale = 1.0
        return renderer.nsImage
    }

    private func pngData(from image: NSImage) -> Data? {
        guard let tiff = image.tiffRepresentation,
              let rep = NSBitmapImageRep(data: tiff) else {
            return nil
        }
        return rep.representation(using: .png, properties: [:])
    }

    // MARK: - Helpers Visuales y Toast

    private func localizedTransitionName(_ transition: PPTXSlideTransition) -> String {
        switch transition {
        case .none: return loc.text(es: "Ninguna", en: "None")
        case .fade: return loc.text(es: "Fundido (Fade)", en: "Fade")
        case .push: return loc.text(es: "Empuje (Push)", en: "Push")
        case .zoom: return loc.text(es: "Escala / Zoom", en: "Scale / Zoom")
        }
    }

    private func showToast(_ message: String, isError: Bool = false) {
        statusToast = message
        statusToastIsError = isError
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(2.8))
            if statusToast == message {
                statusToast = nil
                statusToastIsError = false
            }
        }
    }

    fileprivate static func formatDuration(seconds: Int) -> String {
        let mins = seconds / 60
        let secs = seconds % 60
        if mins == 0 {
            return String(format: "0:%02d", secs)
        }
        return String(format: "%d:%02d", mins, secs)
    }

    fileprivate static func swiftUIAlignment(_ align: PPTXTextAlignment) -> TextAlignment {
        switch align {
        case .leading: return .leading
        case .center: return .center
        case .trailing: return .trailing
        }
    }

    fileprivate static func frameAlignment(_ align: PPTXTextAlignment) -> Alignment {
        switch align {
        case .leading: return .topLeading
        case .center: return .top
        case .trailing: return .topTrailing
        }
    }

    fileprivate static func isDarkHexColor(_ hex: String?) -> Bool {
        guard let nsColor = OfficeColorCodec.nsColor(fromHex: hex)?.usingColorSpace(.sRGB) else {
            return false
        }
        let luminance = 0.299 * nsColor.redComponent + 0.587 * nsColor.greenComponent + 0.114 * nsColor.blueComponent
        return luminance < 0.45
    }

    fileprivate static func isDarkSlideBackground(_ slide: PPTXSlideModel) -> Bool {
        if let grad = slide.gradientBackground {
            return isDarkHexColor(grad.startHex)
        }
        return isDarkHexColor(slide.backgroundColorHex)
    }
}

// MARK: - Formas Vectoriales Personalizadas (Flecha Derecha y Bocadillo)

private struct PPTXRightArrowShape: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        let shaftTop = rect.minY + rect.height * 0.26
        let shaftBottom = rect.maxY - rect.height * 0.26
        let headX = rect.maxX - min(rect.width * 0.34, rect.height * 0.62)

        path.move(to: CGPoint(x: rect.minX, y: shaftTop))
        path.addLine(to: CGPoint(x: headX, y: shaftTop))
        path.addLine(to: CGPoint(x: headX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
        path.addLine(to: CGPoint(x: headX, y: rect.maxY))
        path.addLine(to: CGPoint(x: headX, y: shaftBottom))
        path.addLine(to: CGPoint(x: rect.minX, y: shaftBottom))
        path.closeSubpath()
        return path
    }
}

private struct PPTXSpeechCalloutShape: Shape {
    func path(in rect: CGRect) -> Path {
        let tailH = min(18, rect.height * 0.22)
        let bodyRect = CGRect(x: rect.minX, y: rect.minY, width: rect.width, height: max(12, rect.height - tailH))
        let r = min(12, min(bodyRect.width, bodyRect.height) * 0.22)

        var path = Path()
        path.move(to: CGPoint(x: bodyRect.minX + r, y: bodyRect.minY))
        path.addLine(to: CGPoint(x: bodyRect.maxX - r, y: bodyRect.minY))
        path.addQuadCurve(to: CGPoint(x: bodyRect.maxX, y: bodyRect.minY + r), control: CGPoint(x: bodyRect.maxX, y: bodyRect.minY))
        path.addLine(to: CGPoint(x: bodyRect.maxX, y: bodyRect.maxY - r))
        path.addQuadCurve(to: CGPoint(x: bodyRect.maxX - r, y: bodyRect.maxY), control: CGPoint(x: bodyRect.maxX, y: bodyRect.maxY))
        path.addLine(to: CGPoint(x: bodyRect.minX + bodyRect.width * 0.30, y: bodyRect.maxY))
        path.addLine(to: CGPoint(x: bodyRect.minX + bodyRect.width * 0.14, y: rect.maxY))
        path.addLine(to: CGPoint(x: bodyRect.minX + bodyRect.width * 0.18, y: bodyRect.maxY))
        path.addLine(to: CGPoint(x: bodyRect.minX + r, y: bodyRect.maxY))
        path.addQuadCurve(to: CGPoint(x: bodyRect.minX, y: bodyRect.maxY - r), control: CGPoint(x: bodyRect.minX, y: bodyRect.maxY))
        path.addLine(to: CGPoint(x: bodyRect.minX, y: bodyRect.minY + r))
        path.addQuadCurve(to: CGPoint(x: bodyRect.minX + r, y: bodyRect.minY), control: CGPoint(x: bodyRect.minX, y: bodyRect.minY))
        path.closeSubpath()
        return path
    }
}

// MARK: - Vista de Fondo Sólido o Degradado Lineal

private struct PPTXSlideBackgroundView: View {
    let backgroundColorHex: String?
    let gradientBackground: PPTXGradientBackground?

    var body: some View {
        if let grad = gradientBackground {
            let startCol = OfficeColorCodec.swiftUIColor(fromHex: grad.startHex) ?? Color(red: 0.06, green: 0.09, blue: 0.16)
            let endCol = OfficeColorCodec.swiftUIColor(fromHex: grad.endHex) ?? Color(red: 0.12, green: 0.23, blue: 0.54)
            let rad = grad.angleDegrees * .pi / 180.0
            let dx = cos(rad) * 0.5
            let dy = sin(rad) * 0.5
            LinearGradient(
                colors: [startCol, endCol],
                startPoint: UnitPoint(x: 0.5 - dx, y: 0.5 - dy),
                endPoint: UnitPoint(x: 0.5 + dx, y: 0.5 + dy)
            )
        } else {
            Rectangle()
                .fill(OfficeColorCodec.swiftUIColor(fromHex: backgroundColorHex) ?? Color.white)
        }
    }
}

// MARK: - Renderizado Estático de Diapositiva (Miniaturas, Sorter, Slideshow, PNG y PDF)

private struct SlideStaticRenderView: View {
    let slide: PPTXSlideModel
    let slideNumber: Int
    let totalSlides: Int
    let showSlideNumbers: Bool
    let footerText: String
    let themeMajorFont: String?
    let themeMinorFont: String?
    let width: CGFloat
    let height: CGFloat
    let isThumbnail: Bool

    var body: some View {
        let darkBg = OfficePowerPointPreviewView.isDarkSlideBackground(slide)
        let defaultTextColor = darkBg ? Color(white: 0.94) : Color(white: 0.12)
        let scaleFactor = width / 760.0

        ZStack(alignment: .topLeading) {
            PPTXSlideBackgroundView(
                backgroundColorHex: slide.backgroundColorHex,
                gradientBackground: slide.gradientBackground
            )

            // Imágenes incrustadas
            ForEach(slide.images) { img in
                if let nsImg = NSImage(data: img.imageData) {
                    Image(nsImage: nsImg)
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                        .frame(
                            width: max(8, img.normRect.width * width),
                            height: max(8, img.normRect.height * height)
                        )
                        .clipShape(RoundedRectangle(cornerRadius: img.cornerRadiusPt * scaleFactor, style: .continuous))
                        .opacity(img.opacity)
                        .overlay {
                            if let bHex = img.borderColorHex, img.borderWidthPt > 0,
                               let bCol = OfficeColorCodec.swiftUIColor(fromHex: bHex) {
                                RoundedRectangle(cornerRadius: img.cornerRadiusPt * scaleFactor, style: .continuous)
                                    .strokeBorder(bCol, lineWidth: max(0.5, img.borderWidthPt * scaleFactor))
                            }
                        }
                        .shadow(color: img.hasDropShadow ? .black.opacity(0.26) : .clear, radius: img.hasDropShadow ? 6 * scaleFactor : 0)
                        .rotationEffect(.degrees(img.rotationDegrees))
                        .offset(x: img.normRect.minX * width, y: img.normRect.minY * height)
                }
            }

            // Cuadros de texto y formas geométricas
            ForEach(slide.textBoxes) { box in
                let rawSize = CGFloat(box.fontSizePt) * scaleFactor
                let minFont: CGFloat = isThumbnail ? 4.2 : 10
                let scaledSize = max(minFont, min(140, rawSize))
                let effectiveFamily = box.fontFamily
                    ?? (box.isTitle ? themeMajorFont : themeMinorFont)
                    ?? PreviewFontFamily.system.familyName
                let font = PreviewFontResolver.resolveSwiftUIFont(
                    familyName: effectiveFamily,
                    size: scaledSize,
                    weight: box.isBold ? .bold : .regular,
                    italic: box.isItalic
                )
                let color = OfficeColorCodec.swiftUIColor(fromHex: box.textColorHex) ?? defaultTextColor
                let fill = OfficeColorCodec.swiftUIColor(fromHex: box.fillColorHex) ?? Color.clear
                let border = OfficeColorCodec.swiftUIColor(fromHex: box.borderColorHex)
                let boxW = max(isThumbnail ? 4 : 24, box.normRect.width * width)
                let boxH = max(isThumbnail ? 2 : 14, box.normRect.height * height)
                let scaledBorder = max(0.5, box.borderWidthPt * scaleFactor)
                let scaledRadius = box.cornerRadiusPt * scaleFactor

                ZStack(alignment: OfficePowerPointPreviewView.frameAlignment(box.alignment)) {
                    staticShapeView(kind: box.shapeKind, fill: fill, border: border, borderWidth: box.borderWidthPt > 0 ? scaledBorder : 0, cornerRadius: scaledRadius)

                    if box.shapeKind != .horizontalLine {
                        Text(formattedDisplayText(for: box))
                            .font(font)
                            .underline(box.isUnderline)
                            .strikethrough(box.isStrikethrough)
                            .lineSpacing(max(0, (box.lineSpacingMultiplier - 1.0) * scaledSize * 0.5))
                            .multilineTextAlignment(OfficePowerPointPreviewView.swiftUIAlignment(box.alignment))
                            .foregroundStyle(color)
                            .padding(isThumbnail ? 1.5 : 5 * scaleFactor)
                            .frame(width: boxW, height: boxH, alignment: OfficePowerPointPreviewView.frameAlignment(box.alignment))
                    }
                }
                .frame(width: boxW, height: boxH)
                .opacity(box.opacity)
                .shadow(color: box.hasDropShadow ? .black.opacity(0.24) : .clear, radius: box.hasDropShadow ? 8 * scaleFactor : 0, y: box.hasDropShadow ? 3 * scaleFactor : 0)
                .rotationEffect(.degrees(box.rotationDegrees))
                .offset(x: box.normRect.minX * width, y: box.normRect.minY * height)
            }

            // Tablas
            ForEach(slide.tables) { table in
                staticTableView(table: table, scaleFactor: scaleFactor)
                    .frame(
                        width: max(isThumbnail ? 20 : 100, table.normRect.width * width),
                        height: max(isThumbnail ? 14 : 60, table.normRect.height * height)
                    )
                    .opacity(table.opacity)
                    .rotationEffect(.degrees(table.rotationDegrees))
                    .offset(x: table.normRect.minX * width, y: table.normRect.minY * height)
            }

            // Pie de página y número de diapositiva
            if showSlideNumbers || !footerText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                VStack {
                    Spacer()
                    HStack {
                        Text(footerText)
                            .font(.system(size: max(isThumbnail ? 3.5 : 10, 11 * scaleFactor)))
                            .foregroundStyle(defaultTextColor.opacity(0.60))
                            .lineLimit(1)
                        Spacer()
                        if showSlideNumbers {
                            Text("\(slideNumber) / \(totalSlides)")
                                .font(.system(size: max(isThumbnail ? 3.5 : 10, 11 * scaleFactor), weight: .semibold).monospacedDigit())
                                .foregroundStyle(defaultTextColor.opacity(0.68))
                        }
                    }
                    .padding(.horizontal, max(4, width * 0.04))
                    .padding(.bottom, max(2, height * 0.025))
                }
            }
        }
        .frame(width: width, height: height)
        .clipped()
    }

    @ViewBuilder
    private func staticShapeView(kind: PPTXShapeKind, fill: Color, border: Color?, borderWidth: CGFloat, cornerRadius: CGFloat) -> some View {
        switch kind {
        case .textBox, .rectangle:
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .fill(fill)
                .overlay {
                    if let border, borderWidth > 0 {
                        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                            .strokeBorder(border, lineWidth: borderWidth)
                    }
                }
        case .roundedRectangle:
            let r = max(isThumbnail ? 3 : 10, cornerRadius)
            RoundedRectangle(cornerRadius: r, style: .continuous)
                .fill(fill)
                .overlay {
                    if let border, borderWidth > 0 {
                        RoundedRectangle(cornerRadius: r, style: .continuous)
                            .strokeBorder(border, lineWidth: borderWidth)
                    }
                }
        case .ellipse:
            Ellipse()
                .fill(fill)
                .overlay {
                    if let border, borderWidth > 0 {
                        Ellipse().strokeBorder(border, lineWidth: borderWidth)
                    }
                }
        case .rightArrow:
            PPTXRightArrowShape()
                .fill(fill)
                .overlay {
                    if let border, borderWidth > 0 {
                        PPTXRightArrowShape().stroke(border, lineWidth: borderWidth)
                    }
                }
        case .callout:
            PPTXSpeechCalloutShape()
                .fill(fill)
                .overlay {
                    if let border, borderWidth > 0 {
                        PPTXSpeechCalloutShape().stroke(border, lineWidth: borderWidth)
                    }
                }
        case .horizontalLine:
            let col = border ?? (fill == .clear ? Color(white: 0.4) : fill)
            VStack {
                Spacer()
                Rectangle().fill(col).frame(height: max(isThumbnail ? 1 : 2.5, borderWidth))
                Spacer()
            }
        }
    }

    private func staticTableView(table: PPTXSlideTable, scaleFactor: CGFloat) -> some View {
        let headerBg = OfficeColorCodec.swiftUIColor(fromHex: table.headerFillHex) ?? Color.blue
        let headerFg = OfficeColorCodec.swiftUIColor(fromHex: table.headerTextHex) ?? Color.white
        let cellFg = OfficeColorCodec.swiftUIColor(fromHex: table.cellTextHex) ?? Color(white: 0.12)
        let borderCol = OfficeColorCodec.swiftUIColor(fromHex: table.borderColorHex) ?? Color(white: 0.8)
        let fontSize = max(isThumbnail ? 3.5 : 9, CGFloat(table.fontSizePt) * scaleFactor)
        let cols = max(1, table.columnCount)

        return VStack(spacing: 0) {
            ForEach(Array(table.rows.enumerated()), id: \.offset) { rIdx, row in
                let isHeader = (rIdx == 0)
                HStack(spacing: 0) {
                    ForEach(0..<cols, id: \.self) { cIdx in
                        let val = cIdx < row.count ? row[cIdx] : ""
                        Text(val)
                            .font(PreviewFontResolver.resolveSwiftUIFont(
                                familyName: table.fontFamily ?? PreviewFontFamily.system.familyName,
                                size: fontSize,
                                weight: isHeader ? .bold : .regular
                            ))
                            .foregroundStyle(isHeader ? headerFg : cellFg)
                            .lineLimit(2)
                            .padding(.horizontal, isThumbnail ? 1.5 : 4 * scaleFactor)
                            .padding(.vertical, isThumbnail ? 1 : 2 * scaleFactor)
                            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                            .background(isHeader ? headerBg : (rIdx % 2 == 0 ? Color(white: 0.96) : Color.white))
                            .overlay(Rectangle().strokeBorder(borderCol, lineWidth: max(0.3, 0.7 * scaleFactor)))
                    }
                }
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: max(1, 3 * scaleFactor), style: .continuous))
    }

    private func formattedDisplayText(for box: PPTXTextBox) -> String {
        guard box.isBulleted else { return box.text }
        return box.text
            .components(separatedBy: .newlines)
            .map { line in
                let trimmed = line.trimmingCharacters(in: .whitespaces)
                if trimmed.isEmpty || trimmed.hasPrefix("•") || trimmed.hasPrefix("-") {
                    return line
                }
                return "• \(line)"
            }
            .joined(separator: "\n")
    }
}

// MARK: - Modo Presentación Full-Canvas (Transiciones, Puntero Láser, Cronómetro en Vivo y Omisión de Ocultas)

private struct SlideshowPresentationOverlay: View {
    let presentation: PPTXPresentationModel
    @Binding var activeSlideIndex: Int
    let accentColor: Color
    let onExit: () -> Void

    @Bindable private var loc = LocalizationManager.shared
    @ViewState private var showNotesOverlay: Bool = false
    @ViewState private var isLaserPointerEnabled: Bool = false
    @ViewState private var laserLocation: CGPoint? = nil
    @ViewState private var elapsedSeconds: Int = 0
    @ViewState private var isAdvancingForward: Bool = true

    /// Índices de diapositivas visibles (omite las ocultas automáticamente; si todas están ocultas, muestra todas).
    private var visibleSlideIndices: [Int] {
        let nonHidden = presentation.slides.indices.filter { !presentation.slides[$0].isHidden }
        return nonHidden.isEmpty ? Array(presentation.slides.indices) : nonHidden
    }

    private var currentVisiblePosition: Int {
        if let pos = visibleSlideIndices.firstIndex(of: activeSlideIndex) {
            return pos
        }
        return 0
    }

    private var currentSlideIndex: Int {
        guard !visibleSlideIndices.isEmpty else { return 0 }
        return visibleSlideIndices[min(max(0, currentVisiblePosition), visibleSlideIndices.count - 1)]
    }

    private var currentSlide: PPTXSlideModel? {
        guard currentSlideIndex < presentation.slides.count else { return nil }
        return presentation.slides[currentSlideIndex]
    }

    private func activeTransition(for slide: PPTXSlideModel) -> AnyTransition {
        switch slide.transition {
        case .none:
            return .identity
        case .fade:
            return .opacity
        case .push:
            return .asymmetric(
                insertion: .move(edge: isAdvancingForward ? .trailing : .leading).combined(with: .opacity),
                removal: .move(edge: isAdvancingForward ? .leading : .trailing).combined(with: .opacity)
            )
        case .zoom:
            return .scale(scale: 0.90).combined(with: .opacity)
        }
    }

    private func stepToPosition(_ newPos: Int) {
        guard !visibleSlideIndices.isEmpty else { return }
        let clamped = min(max(0, newPos), visibleSlideIndices.count - 1)
        guard clamped != currentVisiblePosition else { return }
        isAdvancingForward = clamped > currentVisiblePosition
        let nextIndex = visibleSlideIndices[clamped]
        let trans = presentation.slides[nextIndex].transition
        if trans == .none {
            activeSlideIndex = nextIndex
        } else {
            withAnimation(.easeInOut(duration: 0.34)) {
                activeSlideIndex = nextIndex
            }
        }
    }

    var body: some View {
        ZStack {
            Color(red: 0.05, green: 0.06, blue: 0.08)
                .ignoresSafeArea()

            SlideshowKeyEventMonitor(
                onNext: { stepToPosition(currentVisiblePosition + 1) },
                onPrevious: { stepToPosition(currentVisiblePosition - 1) },
                onFirst: { stepToPosition(0) },
                onLast: { stepToPosition(visibleSlideIndices.count - 1) },
                onExit: { onExit() }
            )
            .frame(width: 0, height: 0)

            VStack(spacing: 0) {
                GeometryReader { geo in
                    let pad: CGFloat = 26
                    let availW = max(240, geo.size.width - pad * 2)
                    let availH = max(160, geo.size.height - pad * 2)
                    let aspect = presentation.aspectRatio
                    let slideW = min(availW, availH * aspect)
                    let slideH = slideW / aspect

                    ZStack {
                        if let slide = currentSlide {
                            ZStack {
                                SlideStaticRenderView(
                                    slide: slide,
                                    slideNumber: currentSlideIndex + 1,
                                    totalSlides: presentation.slides.count,
                                    showSlideNumbers: presentation.showSlideNumbers,
                                    footerText: presentation.footerText,
                                    themeMajorFont: presentation.themeMajorFont,
                                    themeMinorFont: presentation.themeMinorFont,
                                    width: slideW,
                                    height: slideH,
                                    isThumbnail: false
                                )
                                .id(slide.id)
                                .transition(activeTransition(for: slide))
                                .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                                .shadow(color: .black.opacity(0.62), radius: 26, y: 10)
                                .onTapGesture {
                                    stepToPosition(currentVisiblePosition + 1)
                                }

                                // Puntero láser rojo brillante interactivo
                                if isLaserPointerEnabled, let pt = laserLocation {
                                    ZStack {
                                        Circle()
                                            .fill(Color.red.opacity(0.32))
                                            .frame(width: 28, height: 28)
                                            .blur(radius: 4)
                                        Circle()
                                            .fill(Color.red)
                                            .frame(width: 11, height: 11)
                                            .shadow(color: .red, radius: 6)
                                        Circle()
                                            .fill(Color.white.opacity(0.85))
                                            .frame(width: 4, height: 4)
                                    }
                                    .position(pt)
                                    .allowsHitTesting(false)
                                }
                            }
                            .frame(width: slideW, height: slideH)
                            .onContinuousHover { phase in
                                switch phase {
                                case .active(let loc):
                                    laserLocation = loc
                                case .ended:
                                    laserLocation = nil
                                }
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }

                if showNotesOverlay, let slide = currentSlide {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(loc.text(es: "Notas del orador", en: "Speaker Notes"))
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.65))
                        ScrollView {
                            Text(slide.hasSpeakerNotes
                                ? slide.speakerNotes
                                : loc.text(es: "Sin notas para esta diapositiva.", en: "No speaker notes for this slide."))
                                .font(.system(size: 13))
                                .foregroundStyle(.white.opacity(0.92))
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .frame(maxHeight: 84)
                    }
                    .padding(.horizontal, 22)
                    .padding(.vertical, 10)
                    .background(Color.white.opacity(0.08))
                }

                // Barra de presentador: Navegación + Contador + Cronómetro en vivo + Puntero Láser + Notas + Salir
                HStack(spacing: 12) {
                    Button { stepToPosition(0) } label: {
                        Image(systemName: "backward.end.fill")
                    }
                    .buttonStyle(.plain)
                    .disabled(currentVisiblePosition <= 0)
                    .opacity(currentVisiblePosition <= 0 ? 0.35 : 0.9)

                    Button { stepToPosition(currentVisiblePosition - 1) } label: {
                        Image(systemName: "chevron.left.circle.fill")
                            .font(.system(size: 18))
                    }
                    .buttonStyle(.plain)
                    .disabled(currentVisiblePosition <= 0)
                    .opacity(currentVisiblePosition <= 0 ? 0.35 : 0.95)

                    Text(loc.text(
                        es: "Diapositiva \(currentVisiblePosition + 1) / \(visibleSlideIndices.count)",
                        en: "Slide \(currentVisiblePosition + 1) / \(visibleSlideIndices.count)"
                    ))
                    .font(.system(size: 12.5, weight: .semibold).monospacedDigit())

                    Button { stepToPosition(currentVisiblePosition + 1) } label: {
                        Image(systemName: "chevron.right.circle.fill")
                            .font(.system(size: 18))
                    }
                    .buttonStyle(.plain)
                    .disabled(currentVisiblePosition >= visibleSlideIndices.count - 1)
                    .opacity(currentVisiblePosition >= visibleSlideIndices.count - 1 ? 0.35 : 0.95)

                    Button { stepToPosition(visibleSlideIndices.count - 1) } label: {
                        Image(systemName: "forward.end.fill")
                    }
                    .buttonStyle(.plain)
                    .disabled(currentVisiblePosition >= visibleSlideIndices.count - 1)
                    .opacity(currentVisiblePosition >= visibleSlideIndices.count - 1 ? 0.35 : 0.9)

                    Divider()
                        .frame(height: 14)
                        .overlay(Color.white.opacity(0.25))

                    // Cronómetro en vivo de la presentación
                    HStack(spacing: 5) {
                        Image(systemName: "timer")
                            .font(.system(size: 11.5))
                            .foregroundStyle(.white.opacity(0.8))
                        Text(OfficePowerPointPreviewView.formatDuration(seconds: elapsedSeconds))
                            .font(.system(size: 12, weight: .semibold, design: .monospaced))
                        Button {
                            elapsedSeconds = 0
                        } label: {
                            Image(systemName: "arrow.counterclockwise")
                                .font(.system(size: 10))
                                .foregroundStyle(.white.opacity(0.65))
                        }
                        .buttonStyle(.plain)
                        .help(loc.text(es: "Reiniciar cronómetro", en: "Reset Timer"))
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(Color.white.opacity(0.10), in: Capsule())

                    // Puntero láser
                    Button {
                        isLaserPointerEnabled.toggle()
                    } label: {
                        HStack(spacing: 4) {
                            Circle()
                                .fill(isLaserPointerEnabled ? Color.red : Color.white.opacity(0.5))
                                .frame(width: 7, height: 7)
                                .shadow(color: isLaserPointerEnabled ? .red : .clear, radius: 4)
                            Text(loc.text(es: "Láser", en: "Laser"))
                                .font(.system(size: 11.5, weight: .medium))
                        }
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4)
                        .background(
                            isLaserPointerEnabled ? Color.red.opacity(0.24) : Color.white.opacity(0.08),
                            in: Capsule()
                        )
                    }
                    .buttonStyle(.plain)
                    .help(loc.text(es: "Activar / desactivar puntero láser", en: "Toggle Laser Pointer"))

                    // Notas del orador
                    Button {
                        showNotesOverlay.toggle()
                    } label: {
                        Label(loc.text(es: "Notas", en: "Notes"), systemImage: "note.text")
                            .font(.system(size: 11.5, weight: .medium))
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(showNotesOverlay ? accentColor : .white.opacity(0.85))

                    // Salir
                    Button { onExit() } label: {
                        Label(loc.text(es: "Salir (Esc)", en: "Exit (Esc)"), systemImage: "xmark.circle.fill")
                            .font(.system(size: 11.5, weight: .semibold))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 4)
                            .background(Color.white.opacity(0.14), in: Capsule())
                    }
                    .buttonStyle(.plain)
                }
                .foregroundStyle(.white)
                .padding(.horizontal, 16)
                .padding(.vertical, 9)
                .background(Color.white.opacity(0.09), in: Capsule())
                .padding(.bottom, 16)
                .padding(.top, 8)
            }
        }
        .task {
            elapsedSeconds = 0
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1))
                if !Task.isCancelled {
                    elapsedSeconds += 1
                }
            }
        }
    }
}

// MARK: - Monitor de Teclado Seguro para Modo Presentación (Slideshow)

private struct SlideshowKeyEventMonitor: NSViewRepresentable {
    let onNext: @MainActor () -> Void
    let onPrevious: @MainActor () -> Void
    let onFirst: @MainActor () -> Void
    let onLast: @MainActor () -> Void
    let onExit: @MainActor () -> Void

    @MainActor
    final class Coordinator {
        var onNext: @MainActor () -> Void
        var onPrevious: @MainActor () -> Void
        var onFirst: @MainActor () -> Void
        var onLast: @MainActor () -> Void
        var onExit: @MainActor () -> Void
        nonisolated(unsafe) var monitor: Any?

        init(
            onNext: @escaping @MainActor () -> Void,
            onPrevious: @escaping @MainActor () -> Void,
            onFirst: @escaping @MainActor () -> Void,
            onLast: @escaping @MainActor () -> Void,
            onExit: @escaping @MainActor () -> Void
        ) {
            self.onNext = onNext
            self.onPrevious = onPrevious
            self.onFirst = onFirst
            self.onLast = onLast
            self.onExit = onExit
        }

        func install() {
            guard monitor == nil else { return }
            monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
                let keyCode = event.keyCode
                let consumed = MainActor.assumeIsolated { () -> Bool in
                    guard let self else { return false }
                    switch keyCode {
                    case 124, 125, 49, 121: // Right, Down, Space, PageDown
                        self.onNext()
                        return true
                    case 123, 126, 116: // Left, Up, PageUp
                        self.onPrevious()
                        return true
                    case 115: // Home
                        self.onFirst()
                        return true
                    case 119: // End
                        self.onLast()
                        return true
                    case 53: // Escape
                        self.onExit()
                        return true
                    default:
                        return false
                    }
                }
                return consumed ? nil : event
            }
        }

        func remove() {
            if let monitor {
                NSEvent.removeMonitor(monitor)
                self.monitor = nil
            }
        }

        deinit {
            if let monitor {
                NSEvent.removeMonitor(monitor)
            }
        }
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(
            onNext: onNext,
            onPrevious: onPrevious,
            onFirst: onFirst,
            onLast: onLast,
            onExit: onExit
        )
    }

    func makeNSView(context: Context) -> NSView {
        let view = NSView(frame: .zero)
        context.coordinator.install()
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        context.coordinator.onNext = onNext
        context.coordinator.onPrevious = onPrevious
        context.coordinator.onFirst = onFirst
        context.coordinator.onLast = onLast
        context.coordinator.onExit = onExit
        context.coordinator.install()
    }

    static func dismantleNSView(_ nsView: NSView, coordinator: Coordinator) {
        coordinator.remove()
    }
}
