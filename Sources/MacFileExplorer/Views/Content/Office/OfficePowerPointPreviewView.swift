import AppKit
import PDFKit
import SwiftUI
import UniformTypeIdentifiers

// MARK: - Plantillas y Temas de Presentación PowerPoint (.pptx)

private enum PPTXSlideTemplate: String, CaseIterable, Identifiable, Sendable {
    case titleAndBullets
    case blank
    case twoColumns
    case sectionHeader

    var id: String { rawValue }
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
        case .lightOffice: return PreviewFontFamily.helveticaNeue.familyName
        case .darkExecutive: return PreviewFontFamily.avenirNext.familyName
        case .warmPaper: return PreviewFontFamily.georgia.familyName
        case .slateBlue: return PreviewFontFamily.sfPro.familyName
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

private struct PPTXSearchMatch: Identifiable, Equatable, Sendable {
    let slideIndex: Int
    let boxIndex: Int
    let boxID: String

    var id: String { "\(slideIndex)-\(boxID)" }
}

// MARK: - Visor / Editor Unificado para Microsoft PowerPoint (.pptx / .ppt)

public struct OfficePowerPointPreviewView: View {
    public let fileURL: URL

    @Bindable private var loc = LocalizationManager.shared
    @Bindable private var officePrefs = OfficePreferences.shared

    @ViewState private var presentation: PPTXPresentationModel? = nil
    @ViewState private var savedBaseline: PPTXPresentationModel? = nil
    @ViewState private var activeSlideIndex: Int = 0
    @ViewState private var selectedBoxID: String? = nil

    @ViewState private var showOriginalQuickLook: Bool = true
    @ViewState private var isSecondaryRibbonExpanded: Bool = true
    @ViewState private var showThumbnailsSidebar: Bool = true
    @ViewState private var showSlideSorterGrid: Bool = false
    @ViewState private var showSpeakerNotes: Bool = false
    @ViewState private var showFindReplaceBar: Bool = false
    @ViewState private var showAlignmentGuides: Bool = false
    @ViewState private var isPresentingSlideshow: Bool = false
    @ViewState private var slideshowShowNotesOverlay: Bool = false

    @ViewState private var showStatsPopover: Bool = false
    @ViewState private var showJumpToSlidePopover: Bool = false
    @ViewState private var jumpToSlideInput: String = ""

    @ViewState private var zoomPercent: Int = 100
    @ViewState private var searchQuery: String = ""
    @ViewState private var replaceQuery: String = ""
    @ViewState private var searchCaseSensitive: Bool = false
    @ViewState private var activeMatchCursor: Int = 0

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

    private var accentColor: Color {
        PreviewRibbonPalette.powerPointAccent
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
        if total == 0 {
            return "0"
        }
        let current = min(max(0, activeMatchCursor), total - 1) + 1
        return "\(current)/\(total)"
    }

    // MARK: - Vista Principal

    public var body: some View {
        ZStack {
            VStack(spacing: 0) {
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
            .background(Color(nsColor: .windowBackgroundColor))

            if isPresentingSlideshow, let pres = presentation {
                slideshowOverlay(presentation: pres)
                    .transition(.opacity)
                    .zIndex(10)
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

    // MARK: - Cinta Unificada (Modo Editor: Fila 1 + Fila 2 Colapsable)

    private var editorRibbon: some View {
        PreviewRibbonContainer(
            accentColor: accentColor,
            isSecondaryExpanded: $isSecondaryRibbonExpanded,
            secondaryToggleTitle: loc.text(es: "Formato", en: "Format")
        ) {
            primaryRibbonItems
        } secondary: {
            secondaryFormattingRow
        }
    }

    // MARK: - Cinta Unificada (Vista Original / Solo Lectura: Fila 1 Compacta)

    private var viewerRibbon: some View {
        PreviewRibbonContainer(accentColor: accentColor) {
            primaryRibbonItems
        }
    }

    @ViewBuilder
    private var primaryRibbonItems: some View {
        PreviewSaveActionGroup(
            isDirty: hasUnsavedChanges,
            isSaveDisabled: !canSaveInPlace,
            isSaveAsDisabled: isLoading && !isLegacyBinaryFormat,
            accentColor: accentColor,
            onSave: { savePresentationIfAllowed() },
            onSaveAs: { savePresentationCopy() }
        )

        PreviewRibbonDivider()

        PreviewRibbonIconButton(
            "arrow.uturn.backward",
            accentColor: accentColor,
            help: loc.text(es: "Deshacer", en: "Undo"),
            disabled: !isEditorActive || undoStack.isEmpty
        ) {
            performUndo()
        }

        PreviewRibbonIconButton(
            "arrow.uturn.forward",
            accentColor: accentColor,
            help: loc.text(es: "Rehacer", en: "Redo"),
            disabled: !isEditorActive || redoStack.isEmpty
        ) {
            performRedo()
        }

        PreviewRibbonDivider()

        PreviewCopyActionMenu(
            help: loc.text(es: "Opciones para copiar", en: "Copy options")
        ) {
            if isEditorActive {
                Button {
                    copySelectedBoxText()
                } label: {
                    Label(
                        loc.text(es: "Copiar texto del cuadro seleccionado", en: "Copy Selected Box Text"),
                        systemImage: "text.cursor"
                    )
                }
                .disabled(selectedBox == nil)

                Button {
                    cutSelectedBoxText()
                } label: {
                    Label(
                        loc.text(es: "Cortar texto del cuadro seleccionado", en: "Cut Selected Box Text"),
                        systemImage: "scissors"
                    )
                }
                .disabled(selectedBox == nil)

                Button {
                    pasteTextIntoSlide()
                } label: {
                    Label(
                        loc.text(es: "Pegar texto en la diapositiva", en: "Paste Text into Slide"),
                        systemImage: "doc.on.clipboard"
                    )
                }

                Divider()
            }

            Button {
                copyCurrentSlideText()
            } label: {
                Label(
                    loc.text(es: "Copiar texto de la diapositiva", en: "Copy Slide Text"),
                    systemImage: "text.document"
                )
            }
            .disabled(activeSlide == nil)

            Button {
                copyAllSlidesOutline()
            } label: {
                Label(
                    loc.text(es: "Copiar esquema de todas las diapositivas", en: "Copy All Slides Outline"),
                    systemImage: "list.bullet.rectangle.portrait"
                )
            }
            .disabled(presentation == nil)

            if let slide = activeSlide, slide.hasSpeakerNotes {
                Button {
                    copySpeakerNotes()
                } label: {
                    Label(
                        loc.text(es: "Copiar notas del orador", en: "Copy Speaker Notes"),
                        systemImage: "note.text"
                    )
                }
            }

            Divider()

            Button {
                copyCurrentSlideAsPNG()
            } label: {
                Label(
                    loc.text(es: "Copiar diapositiva como imagen PNG", en: "Copy Slide as PNG"),
                    systemImage: "photo.on.rectangle"
                )
            }
            .disabled(activeSlide == nil)

            Button {
                copyFilePath()
            } label: {
                Label(
                    loc.text(es: "Copiar ruta del archivo", en: "Copy File Path"),
                    systemImage: "link"
                )
            }
        }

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
        .disabled(!isEditorActive || showSlideSorterGrid)
        .opacity((!isEditorActive || showSlideSorterGrid) ? 0.45 : 1.0)

        PreviewRibbonDivider()

        if presentation != nil {
            if isEditorActive {
                PreviewRibbonToggleButton(
                    "magnifyingglass",
                    isOn: showFindReplaceBar,
                    accentColor: accentColor,
                    help: loc.text(es: "Buscar y reemplazar en todas las diapositivas (⌘F)", en: "Find & Replace across all slides (⌘F)")
                ) {
                    toggleFindAndReplace()
                }

                PreviewRibbonToggleButton(
                    "sidebar.left",
                    isOn: $showThumbnailsSidebar,
                    accentColor: accentColor,
                    help: loc.text(es: "Mostrar / ocultar panel de miniaturas", en: "Toggle slide thumbnails sidebar"),
                    disabled: showSlideSorterGrid
                )

                PreviewRibbonToggleButton(
                    "square.grid.2x2",
                    isOn: $showSlideSorterGrid,
                    accentColor: accentColor,
                    help: loc.text(es: "Vista de cuadrícula / clasificador de diapositivas", en: "Toggle Grid / Slide Sorter overview")
                )

                PreviewRibbonToggleButton(
                    "note.text",
                    isOn: $showSpeakerNotes,
                    accentColor: accentColor,
                    help: loc.text(es: "Mostrar / ocultar notas del orador", en: "Toggle speaker notes panel"),
                    disabled: showSlideSorterGrid
                )
            }

            PreviewRibbonPillButton(
                loc.text(es: "Presentar", en: "Present"),
                systemName: "play.fill",
                variant: isPresentingSlideshow ? .active : .standard,
                accentColor: accentColor,
                help: loc.text(es: "Modo presentación a pantalla completa", en: "Start Full-Canvas Slideshow Mode")
            ) {
                startSlideshow()
            }

            PreviewRibbonDivider()
        }

        compactModeSwitcher

        PreviewRibbonDivider()

        PreviewMoreToolsMenu(
            help: loc.text(es: "Más herramientas de PowerPoint", en: "More PowerPoint tools"),
            disabled: presentation == nil && !isLegacyBinaryFormat
        ) {
            moreToolsMenuContent
        }
    }

    @ViewBuilder
    private var compactModeSwitcher: some View {
        if !isLegacyBinaryFormat && officePrefs.isOfficeEditingEnabled {
            HStack(spacing: 4) {
                PreviewRibbonPillButton(
                    loc.text(es: "Editor", en: "Editor"),
                    systemName: "square.and.pencil",
                    variant: !showOriginalQuickLook ? .active : .standard,
                    accentColor: accentColor,
                    badgeDot: (showOriginalQuickLook && hasUnsavedChanges) ? PreviewRibbonPalette.dirtyIndicatorColor : nil,
                    help: loc.text(es: "Editar presentación en vivo", en: "Edit presentation live")
                ) {
                    showOriginalQuickLook = false
                }

                PreviewRibbonPillButton(
                    loc.text(es: "Original", en: "Original"),
                    systemName: "eye",
                    variant: showOriginalQuickLook ? .active : .standard,
                    accentColor: accentColor,
                    help: loc.text(es: "Ver diseño original (Quick Look)", en: "Original View (Quick Look)")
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
                    RoundedRectangle(cornerRadius: PreviewRibbonPalette.cornerRadius, style: .continuous)
                        .fill(PreviewRibbonPalette.controlFill)
                )
        }
    }

    @ViewBuilder
    private var secondaryFormattingRow: some View {
        let box = selectedBox
        let boxDisabled = (box == nil || showSlideSorterGrid)
        let slideDisabled = (activeSlide == nil)

        PreviewFontControls(
            selectedFamilyName: box?.fontFamily ?? PreviewFontFamily.system.familyName,
            fontSize: box?.fontSizePt ?? 18,
            availableFamilies: PreviewFontFamily.allCases,
            availableSizes: Self.fontSizes,
            minSize: 8,
            maxSize: 72,
            disabled: boxDisabled,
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

        PreviewRibbonDivider()

        PreviewRibbonToggleButton(
            character: "B",
            bold: true,
            isOn: box?.isBold ?? false,
            accentColor: accentColor,
            help: loc.text(es: "Negrita", en: "Bold"),
            disabled: boxDisabled
        ) {
            mutateSelectedBox { $0.isBold.toggle() }
        }

        PreviewRibbonToggleButton(
            character: "I",
            italic: true,
            isOn: box?.isItalic ?? false,
            accentColor: accentColor,
            help: loc.text(es: "Cursiva", en: "Italic"),
            disabled: boxDisabled
        ) {
            mutateSelectedBox { $0.isItalic.toggle() }
        }

        PreviewRibbonToggleButton(
            character: "U",
            underline: true,
            isOn: box?.isUnderline ?? false,
            accentColor: accentColor,
            help: loc.text(es: "Subrayado", en: "Underline"),
            disabled: boxDisabled
        ) {
            mutateSelectedBox { $0.isUnderline.toggle() }
        }

        PreviewRibbonToggleButton(
            character: "S",
            strikethrough: true,
            isOn: box?.isStrikethrough ?? false,
            accentColor: accentColor,
            help: loc.text(es: "Tachado", en: "Strikethrough"),
            disabled: boxDisabled
        ) {
            mutateSelectedBox { $0.isStrikethrough.toggle() }
        }

        PreviewRibbonDivider()

        PreviewRibbonColorPicker(
            systemName: "textformat",
            selectedHex: box?.textColorHex,
            swatches: PreviewColorSwatch.textPalette,
            allowNone: true,
            noneTitle: loc.text(es: "Color automático", en: "Automatic Color"),
            allowCustomColor: true,
            help: loc.text(es: "Color de texto", en: "Text Color"),
            disabled: boxDisabled,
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

        PreviewRibbonColorPicker(
            systemName: "rectangle.fill",
            selectedHex: activeSlide?.backgroundColorHex,
            indicatorColor: OfficeColorCodec.swiftUIColor(fromHex: activeSlide?.backgroundColorHex) ?? Color.white,
            swatches: Self.slideBackgroundSwatches,
            allowNone: true,
            noneTitle: loc.text(es: "Fondo blanco por defecto", en: "Default White Background"),
            allowCustomColor: true,
            help: loc.text(es: "Color de fondo de la diapositiva", en: "Slide Background Color"),
            disabled: slideDisabled,
            onSelect: { swatch in
                setActiveSlideBackground(hex: swatch.hex)
            },
            onSelectCustomColor: { _, hex in
                setActiveSlideBackground(hex: hex)
            },
            onClear: {
                setActiveSlideBackground(hex: nil)
            }
        )

        PreviewRibbonDivider()

        PreviewRibbonIconButton(
            "text.alignleft",
            active: box?.alignment == .leading,
            accentColor: accentColor,
            help: loc.text(es: "Alinear a la izquierda", en: "Align Left"),
            disabled: boxDisabled
        ) {
            mutateSelectedBox { $0.alignment = .leading }
        }

        PreviewRibbonIconButton(
            "text.aligncenter",
            active: box?.alignment == .center,
            accentColor: accentColor,
            help: loc.text(es: "Centrar texto", en: "Align Center"),
            disabled: boxDisabled
        ) {
            mutateSelectedBox { $0.alignment = .center }
        }

        PreviewRibbonIconButton(
            "text.alignright",
            active: box?.alignment == .trailing,
            accentColor: accentColor,
            help: loc.text(es: "Alinear a la derecha", en: "Align Right"),
            disabled: boxDisabled
        ) {
            mutateSelectedBox { $0.alignment = .trailing }
        }

        PreviewRibbonIconButton(
            "list.bullet",
            active: box?.isBulleted ?? false,
            accentColor: accentColor,
            help: loc.text(es: "Activar / desactivar viñetas", en: "Toggle Bullet List"),
            disabled: boxDisabled
        ) {
            mutateSelectedBox { $0.isBulleted.toggle() }
        }

        PreviewRibbonIconButton(
            "text.badge.plus",
            accentColor: accentColor,
            help: loc.text(es: "Agregar elemento con viñeta", en: "Add Bullet Item"),
            disabled: slideDisabled || showSlideSorterGrid
        ) {
            addBulletItemToCurrentSlide()
        }

        PreviewRibbonDivider()

        // Acciones rápidas de diapositiva y cajas
        PreviewRibbonMenu(
            nil,
            systemName: "plus.rectangle.on.rectangle",
            accentColor: accentColor,
            help: loc.text(es: "Nueva diapositiva (elegir diseño)", en: "Add New Slide (choose layout)")
        ) {
            Button {
                addNewSlide(template: .titleAndBullets)
            } label: {
                Label(loc.text(es: "Título y viñetas", en: "Title + Bullets Slide"), systemImage: "list.bullet.rectangle")
            }
            Button {
                addNewSlide(template: .blank)
            } label: {
                Label(loc.text(es: "Diapositiva en blanco", en: "Blank Slide"), systemImage: "rectangle")
            }
            Button {
                addNewSlide(template: .twoColumns)
            } label: {
                Label(loc.text(es: "Dos columnas", en: "Two Columns Slide"), systemImage: "rectangle.split.2x1")
            }
            Button {
                addNewSlide(template: .sectionHeader)
            } label: {
                Label(loc.text(es: "Encabezado de sección", en: "Section Header Slide"), systemImage: "textformat.size.larger")
            }
        }

        PreviewRibbonIconButton(
            "square.on.square",
            accentColor: accentColor,
            help: loc.text(es: "Duplicar diapositiva actual", en: "Duplicate Current Slide"),
            disabled: slideDisabled
        ) {
            duplicateCurrentSlide()
        }

        PreviewRibbonIconButton(
            "arrow.up.square",
            accentColor: accentColor,
            help: loc.text(es: "Mover diapositiva hacia arriba", en: "Move Slide Up"),
            disabled: safeSlideIndex <= 0
        ) {
            moveSlide(at: safeSlideIndex, direction: -1)
        }

        PreviewRibbonIconButton(
            "arrow.down.square",
            accentColor: accentColor,
            help: loc.text(es: "Mover diapositiva hacia abajo", en: "Move Slide Down"),
            disabled: safeSlideIndex >= ((presentation?.slides.count ?? 1) - 1)
        ) {
            moveSlide(at: safeSlideIndex, direction: 1)
        }

        PreviewRibbonIconButton(
            "trash",
            accentColor: accentColor,
            help: loc.text(es: "Eliminar diapositiva actual", en: "Delete Current Slide"),
            disabled: (presentation?.slides.count ?? 0) <= 1
        ) {
            deleteCurrentSlide()
        }

        PreviewRibbonDivider()

        PreviewRibbonIconButton(
            "textbox",
            accentColor: accentColor,
            help: loc.text(es: "Agregar cuadro de texto", en: "Add Text Box"),
            disabled: slideDisabled || showSlideSorterGrid
        ) {
            addTextBoxToCurrentSlide()
        }

        PreviewRibbonIconButton(
            "xmark.rectangle",
            accentColor: accentColor,
            help: loc.text(es: "Eliminar cuadro de texto seleccionado", en: "Delete Selected Text Box"),
            disabled: boxDisabled
        ) {
            deleteSelectedTextBox()
        }

        PreviewRibbonDivider()

        // Selector de Tema rápido
        PreviewRibbonMenu(
            loc.text(es: "Tema", en: "Theme"),
            systemName: "paintpalette",
            accentColor: accentColor,
            help: loc.text(es: "Aplicar tema visual a la diapositiva o presentación", en: "Apply theme preset to slide or entire deck"),
            disabled: slideDisabled
        ) {
            Section(loc.text(es: "Aplicar a diapositiva actual", en: "Apply to Current Slide")) {
                ForEach(PPTXThemePreset.allCases) { preset in
                    Button(preset.localizedName) {
                        applyThemePreset(preset, allSlides: false)
                    }
                }
            }
            Divider()
            Section(loc.text(es: "Aplicar a todas las diapositivas", en: "Apply to All Slides")) {
                ForEach(PPTXThemePreset.allCases) { preset in
                    Button(preset.localizedName) {
                        applyThemePreset(preset, allSlides: true)
                    }
                }
            }
        }

        // Selector de relación de aspecto 16:9 / 4:3
        PreviewRibbonMenu(
            presentation?.aspectRatioLabel ?? "16:9",
            systemName: "aspectratio",
            accentColor: accentColor,
            help: loc.text(es: "Cambiar relación de aspecto (16:9 / 4:3)", en: "Switch Slide Aspect Ratio (16:9 / 4:3)")
        ) {
            Button {
                setAspectRatio(fourByThree: false)
            } label: {
                HStack {
                    Text(loc.text(es: "Panorámica 16:9", en: "Widescreen 16:9"))
                    if presentation?.isFourByThreeAspect == false {
                        Image(systemName: "checkmark")
                    }
                }
            }
            Button {
                setAspectRatio(fourByThree: true)
            } label: {
                HStack {
                    Text(loc.text(es: "Estándar 4:3", en: "Standard 4:3"))
                    if presentation?.isFourByThreeAspect == true {
                        Image(systemName: "checkmark")
                    }
                }
            }
        }

        // Estadísticas de la presentación
        PreviewRibbonIconButton(
            "chart.bar.doc.horizontal",
            active: showStatsPopover,
            accentColor: accentColor,
            help: loc.text(es: "Estadísticas de la presentación", en: "Deck Statistics")
        ) {
            showStatsPopover.toggle()
        }
        .popover(isPresented: $showStatsPopover, arrowEdge: .bottom) {
            deckStatisticsPopover
        }
    }

    // MARK: - Menú Categorizado «Herramientas»

    @ViewBuilder
    private var moreToolsMenuContent: some View {
        if isEditorActive {
            Section(loc.text(es: "Diapositivas", en: "Slides")) {
                Button {
                    addNewSlide(template: .titleAndBullets)
                } label: {
                    Label(loc.text(es: "Nueva diapositiva (Título y viñetas)", en: "New Title + Bullets Slide"), systemImage: "list.bullet.rectangle")
                }

                Button {
                    addNewSlide(template: .blank)
                } label: {
                    Label(loc.text(es: "Nueva diapositiva en blanco", en: "New Blank Slide"), systemImage: "rectangle")
                }

                Button {
                    addNewSlide(template: .twoColumns)
                } label: {
                    Label(loc.text(es: "Nueva diapositiva (Dos columnas)", en: "New Two-Column Slide"), systemImage: "rectangle.split.2x1")
                }

                Button {
                    duplicateCurrentSlide()
                } label: {
                    Label(loc.text(es: "Duplicar diapositiva actual", en: "Duplicate Current Slide"), systemImage: "square.on.square")
                }
                .disabled(activeSlide == nil)

                Button {
                    moveSlide(at: safeSlideIndex, direction: -1)
                } label: {
                    Label(loc.text(es: "Mover diapositiva arriba", en: "Move Slide Up"), systemImage: "arrow.up.square")
                }
                .disabled(safeSlideIndex <= 0)

                Button {
                    moveSlide(at: safeSlideIndex, direction: 1)
                } label: {
                    Label(loc.text(es: "Mover diapositiva abajo", en: "Move Slide Down"), systemImage: "arrow.down.square")
                }
                .disabled(safeSlideIndex >= ((presentation?.slides.count ?? 1) - 1))

                Button(role: .destructive) {
                    deleteCurrentSlide()
                } label: {
                    Label(loc.text(es: "Eliminar diapositiva actual", en: "Delete Current Slide"), systemImage: "trash")
                }
                .disabled((presentation?.slides.count ?? 0) <= 1)
            }

            Divider()

            Section(loc.text(es: "Contenido y formato", en: "Content & Formatting")) {
                Button {
                    addTextBoxToCurrentSlide()
                } label: {
                    Label(loc.text(es: "Agregar cuadro de texto", en: "Add Text Box"), systemImage: "textbox")
                }
                .disabled(activeSlide == nil)

                Button {
                    addBulletItemToCurrentSlide()
                } label: {
                    Label(loc.text(es: "Agregar elemento con viñeta", en: "Add Bullet Item"), systemImage: "text.badge.plus")
                }
                .disabled(activeSlide == nil)

                Button {
                    duplicateSelectedTextBox()
                } label: {
                    Label(loc.text(es: "Duplicar cuadro de texto", en: "Duplicate Selected Text Box"), systemImage: "plus.square.on.square")
                }
                .disabled(selectedBox == nil)

                Button {
                    deleteSelectedTextBox()
                } label: {
                    Label(loc.text(es: "Eliminar cuadro de texto", en: "Delete Selected Text Box"), systemImage: "xmark.rectangle")
                }
                .disabled(selectedBox == nil)

                Button {
                    insertImageIntoCurrentSlide()
                } label: {
                    Label(loc.text(es: "Insertar imagen en la diapositiva…", en: "Insert Image into Slide…"), systemImage: "photo.badge.plus")
                }
                .disabled(activeSlide == nil)

                Menu(loc.text(es: "Transformar mayúsculas/minúsculas", en: "Transform Text Case")) {
                    Button(loc.text(es: "MAYÚSCULAS", en: "UPPERCASE")) {
                        mutateSelectedBox { $0.text = $0.text.uppercased() }
                    }
                    Button(loc.text(es: "minúsculas", en: "lowercase")) {
                        mutateSelectedBox { $0.text = $0.text.lowercased() }
                    }
                    Button(loc.text(es: "Tipo Título", en: "Title Case")) {
                        mutateSelectedBox { $0.text = $0.text.localizedCapitalized }
                    }
                }
                .disabled(selectedBox == nil)

                Toggle(isOn: $showAlignmentGuides) {
                    Label(loc.text(es: "Guías de alineación y márgenes", en: "Alignment Guides & Safe Margins"), systemImage: "ruler")
                }
            }

            Divider()
        }

        if presentation != nil {
            Section(loc.text(es: "Navegación y vista", en: "Navigation & View")) {
                Button {
                    goToSlide(index: 0)
                } label: {
                    Label(loc.text(es: "Primera diapositiva", en: "First Slide"), systemImage: "backward.end")
                }
                .disabled(safeSlideIndex <= 0)

                Button {
                    goToSlide(index: safeSlideIndex - 1)
                } label: {
                    Label(loc.text(es: "Diapositiva anterior", en: "Previous Slide"), systemImage: "chevron.left")
                }
                .disabled(safeSlideIndex <= 0)

                Button {
                    goToSlide(index: safeSlideIndex + 1)
                } label: {
                    Label(loc.text(es: "Diapositiva siguiente", en: "Next Slide"), systemImage: "chevron.right")
                }
                .disabled(safeSlideIndex >= ((presentation?.slides.count ?? 1) - 1))

                Button {
                    goToSlide(index: (presentation?.slides.count ?? 1) - 1)
                } label: {
                    Label(loc.text(es: "Última diapositiva", en: "Last Slide"), systemImage: "forward.end")
                }
                .disabled(safeSlideIndex >= ((presentation?.slides.count ?? 1) - 1))

                Button {
                    jumpToSlideInput = "\(safeSlideIndex + 1)"
                    showJumpToSlidePopover = true
                } label: {
                    Label(loc.text(es: "Ir a diapositiva…", en: "Jump to Slide…"), systemImage: "arrow.right.to.line")
                }

                if isEditorActive {
                    Button {
                        openFindAndReplace()
                    } label: {
                        Label(loc.text(es: "Buscar y reemplazar… (⌘F)", en: "Find & Replace… (⌘F)"), systemImage: "magnifyingglass")
                    }
                }

                Button {
                    startSlideshow()
                } label: {
                    Label(loc.text(es: "Iniciar presentación", en: "Start Slideshow"), systemImage: "play.rectangle.fill")
                }
            }

            Divider()

            Section(loc.text(es: "Exportar e imprimir", en: "Export & Print")) {
                Button {
                    exportCurrentSlideAsPNG()
                } label: {
                    Label(loc.text(es: "Exportar diapositiva actual como PNG…", en: "Export Current Slide as PNG…"), systemImage: "photo")
                }
                .disabled(activeSlide == nil)

                Button {
                    exportDeckOutlineAsMarkdown()
                } label: {
                    Label(loc.text(es: "Exportar esquema como Markdown (.md)…", en: "Export Deck Outline as Markdown (.md)…"), systemImage: "doc.plaintext")
                }

                Button {
                    exportDeckAsPDF()
                } label: {
                    Label(loc.text(es: "Exportar presentación como PDF…", en: "Export Deck as PDF…"), systemImage: "doc.richtext")
                }

                Button {
                    printPresentation()
                } label: {
                    Label(loc.text(es: "Imprimir presentación… (⌘P)", en: "Print Presentation… (⌘P)"), systemImage: "printer")
                }

                Divider()

                Button {
                    showStatsPopover = true
                } label: {
                    Label(loc.text(es: "Estadísticas de la presentación", en: "Deck Statistics"), systemImage: "chart.bar.doc.horizontal")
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
                        RoundedRectangle(cornerRadius: PreviewRibbonPalette.cornerRadius, style: .continuous)
                            .fill(PreviewRibbonPalette.controlFill)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: PreviewRibbonPalette.cornerRadius, style: .continuous)
                            .strokeBorder(PreviewRibbonPalette.controlStroke, lineWidth: 0.75)
                    )

                    PreviewRibbonToggleButton(
                        character: "Aa",
                        isOn: searchCaseSensitive,
                        accentColor: accentColor,
                        help: loc.text(es: "Distinguir mayúsculas y minúsculas", en: "Match Case")
                    ) {
                        searchCaseSensitive.toggle()
                    }

                    PreviewRibbonPillButton(
                        loc.text(es: "Reemplazar", en: "Replace"),
                        variant: .standard,
                        accentColor: accentColor,
                        help: loc.text(es: "Reemplazar en el cuadro actual", en: "Replace in current match"),
                        disabled: searchMatches.isEmpty
                    ) {
                        replaceCurrentMatch()
                    }

                    PreviewRibbonPillButton(
                        loc.text(es: "Reemplazar todo", en: "Replace All"),
                        variant: .standard,
                        accentColor: accentColor,
                        help: loc.text(es: "Reemplazar en toda la presentación", en: "Replace across all slides"),
                        disabled: searchMatches.isEmpty
                    ) {
                        replaceAllMatches()
                    }

                    PreviewRibbonIconButton(
                        "xmark",
                        accentColor: accentColor,
                        help: loc.text(es: "Cerrar búsqueda", en: "Close Find & Replace")
                    ) {
                        showFindReplaceBar = false
                    }
                }
                .padding(.horizontal, PreviewRibbonPalette.rowHorizontalPadding)
                .padding(.vertical, 6)
            }
            .background(PreviewRibbonPalette.secondaryRowBackground)

            Divider()
        }
    }

    // MARK: - Área de Contenido Principal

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
                        Spacer()
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(Color.orange.opacity(0.10))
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

    // MARK: - Panel Lateral de Miniaturas de Diapositivas

    private func slideThumbnailsSidebar(presentation: PPTXPresentationModel) -> some View {
        VStack(spacing: 0) {
            ScrollView {
                LazyVStack(spacing: 8) {
                    ForEach(Array(presentation.slides.enumerated()), id: \.element.id) { idx, slide in
                        let isSelected = (idx == safeSlideIndex)
                        let matchesSearch = !searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                            && slide.plainTextSummary.localizedCaseInsensitiveContains(searchQuery)
                        let thumbAspect = presentation.aspectRatio
                        let thumbW: CGFloat = 122
                        let thumbH: CGFloat = max(64, (thumbW / max(1.1, thumbAspect)).rounded())

                        Button {
                            goToSlide(index: idx)
                        } label: {
                            HStack(alignment: .top, spacing: 6) {
                                VStack(spacing: 2) {
                                    Text("\(idx + 1)")
                                        .font(.system(size: 10, weight: isSelected ? .bold : .medium, design: .monospaced))
                                        .foregroundStyle(isSelected ? accentColor : .secondary)
                                    if slide.hasSpeakerNotes {
                                        Image(systemName: "note.text")
                                            .font(.system(size: 8.5))
                                            .foregroundStyle(.secondary.opacity(0.75))
                                    }
                                }
                                .frame(width: 18, alignment: .trailing)

                                SlideStaticRenderView(slide: slide, width: thumbW, height: thumbH, isThumbnail: true)
                                    .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 5, style: .continuous)
                                            .stroke(
                                                isSelected
                                                    ? accentColor
                                                    : (matchesSearch ? Color.orange : Color.black.opacity(0.16)),
                                                lineWidth: isSelected ? 2 : (matchesSearch ? 1.5 : 0.75)
                                            )
                                    )
                                    .shadow(color: .black.opacity(0.10), radius: 2.5, y: 1)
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
                                moveSlide(at: idx, direction: -1)
                            } label: {
                                Label(loc.text(es: "Mover arriba", en: "Move Up"), systemImage: "arrow.up")
                            }
                            .disabled(idx <= 0)
                            Button {
                                moveSlide(at: idx, direction: 1)
                            } label: {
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

            Button {
                addNewSlide(template: .titleAndBullets)
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "plus")
                        .font(.system(size: 11, weight: .semibold))
                    Text(loc.text(es: "Nueva diapositiva", en: "New Slide"))
                        .font(.system(size: 11, weight: .medium))
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 6)
            }
            .buttonStyle(.plain)
            .foregroundStyle(accentColor)
            .background(Color.primary.opacity(0.03))
        }
        .frame(width: 164)
        .background(Color(nsColor: .controlBackgroundColor).opacity(0.65))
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
                        SlideStaticRenderView(slide: slide, width: cardW, height: cardH, isThumbnail: true)
                            .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 7, style: .continuous)
                                    .stroke(isSelected ? accentColor : Color.primary.opacity(0.14), lineWidth: isSelected ? 2.5 : 1)
                            )
                            .shadow(color: .black.opacity(0.14), radius: 6, y: 3)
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
                                .lineLimit(1)
                                .truncationMode(.tail)

                            Spacer()

                            HStack(spacing: 3) {
                                Button {
                                    moveSlide(at: idx, direction: -1)
                                } label: {
                                    Image(systemName: "arrow.left")
                                        .font(.system(size: 10, weight: .semibold))
                                        .frame(width: 20, height: 20)
                                }
                                .buttonStyle(.plain)
                                .disabled(idx <= 0)
                                .opacity(idx <= 0 ? 0.35 : 0.85)
                                .help(loc.text(es: "Mover antes", en: "Move Earlier"))

                                Button {
                                    moveSlide(at: idx, direction: 1)
                                } label: {
                                    Image(systemName: "arrow.right")
                                        .font(.system(size: 10, weight: .semibold))
                                        .frame(width: 20, height: 20)
                                }
                                .buttonStyle(.plain)
                                .disabled(idx >= presentation.slides.count - 1)
                                .opacity(idx >= presentation.slides.count - 1 ? 0.35 : 0.85)
                                .help(loc.text(es: "Mover después", en: "Move Later"))

                                Button {
                                    activeSlideIndex = idx
                                    duplicateCurrentSlide()
                                } label: {
                                    Image(systemName: "square.on.square")
                                        .font(.system(size: 10, weight: .semibold))
                                        .frame(width: 20, height: 20)
                                }
                                .buttonStyle(.plain)
                                .help(loc.text(es: "Duplicar", en: "Duplicate"))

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
                                .help(loc.text(es: "Eliminar", en: "Delete"))
                            }
                        }
                    }
                    .padding(10)
                    .background(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(isSelected ? accentColor.opacity(0.08) : Color(nsColor: .controlBackgroundColor).opacity(0.7))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .strokeBorder(isSelected ? accentColor.opacity(0.45) : Color.primary.opacity(0.08), lineWidth: 1)
                    )
                }
            }
            .padding(20)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(nsColor: .underPageBackgroundColor))
    }

    // MARK: - Lienzo Central Interactivo y con Zoom de la Diapositiva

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
                        editableSlideCanvas(slide: slide, slideW: slideW, slideH: slideH)
                    }
                }
                .frame(
                    minWidth: max(geo.size.width, slideW + pad * 2),
                    minHeight: max(geo.size.height, slideH + pad * 2)
                )
            }
            .background(Color(nsColor: .underPageBackgroundColor))
        }
    }

    private func editableSlideCanvas(slide: PPTXSlideModel, slideW: CGFloat, slideH: CGFloat) -> some View {
        let bgColor = OfficeColorCodec.swiftUIColor(fromHex: slide.backgroundColorHex) ?? Color.white
        let darkCanvas = Self.isDarkHexColor(slide.backgroundColorHex)
        let defaultTextColor = darkCanvas
            ? Color(white: 0.94)
            : Color(red: 0x11 / 255.0, green: 0x18 / 255.0, blue: 0x27 / 255.0)
        let subtleStroke = darkCanvas ? Color.white.opacity(0.18) : Color.black.opacity(0.12)

        return ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(bgColor)
                .overlay(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .strokeBorder(darkCanvas ? Color.white.opacity(0.12) : Color.black.opacity(0.10), lineWidth: 0.75)
                )
                .shadow(color: .black.opacity(0.24), radius: 14, y: 6)

            // Guías opcionales de alineación y márgenes seguros
            if showAlignmentGuides {
                ZStack {
                    Rectangle()
                        .strokeBorder(accentColor.opacity(0.35), style: StrokeStyle(lineWidth: 1, dash: [6, 4]))
                        .padding(min(slideW, slideH) * 0.05)

                    Rectangle()
                        .fill(accentColor.opacity(0.25))
                        .frame(width: 1, height: slideH)

                    Rectangle()
                        .fill(accentColor.opacity(0.25))
                        .frame(width: slideW, height: 1)
                }
                .allowsHitTesting(false)
            }

            // Imágenes incrustadas de la diapositiva
            ForEach(slide.images) { img in
                if let nsImg = NSImage(data: img.imageData) {
                    Image(nsImage: nsImg)
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                        .frame(
                            width: max(36, img.normRect.width * slideW),
                            height: max(36, img.normRect.height * slideH)
                        )
                        .offset(
                            x: img.normRect.minX * slideW,
                            y: img.normRect.minY * slideH
                        )
                }
            }

            // Cuadros de texto interactivos y editables
            ForEach(Array(slide.textBoxes.enumerated()), id: \.element.id) { boxIdx, box in
                let isSelected = (selectedBoxID == box.id)
                let scaledFontSize = max(9, min(68, CGFloat(box.fontSizePt) * (slideW / 760.0)))
                let boxFont = Self.resolvedSwiftUIFont(familyName: box.fontFamily, size: scaledFontSize, isBold: box.isBold)
                let boxColor = OfficeColorCodec.swiftUIColor(fromHex: box.textColorHex) ?? defaultTextColor
                let boxFill = OfficeColorCodec.swiftUIColor(fromHex: box.fillColorHex)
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
                        .padding(.leading, 4)
                    }

                    TextEditor(text: boxBinding)
                        .font(boxFont)
                        .italic(box.isItalic)
                        .underline(box.isUnderline)
                        .strikethrough(box.isStrikethrough)
                        .multilineTextAlignment(Self.swiftUIAlignment(box.alignment))
                        .foregroundStyle(boxColor)
                        .scrollContentBackground(.hidden)
                        .padding(4)
                }
                .frame(
                    width: max(84, box.normRect.width * slideW),
                    height: max(36, box.normRect.height * slideH),
                    alignment: .topLeading
                )
                .background(
                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                        .fill(
                            boxFill
                                ?? (isSearchMatch
                                    ? Color.yellow.opacity(0.22)
                                    : (isSelected ? accentColor.opacity(0.07) : Color.clear))
                        )
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                        .stroke(
                            isSelected
                                ? accentColor
                                : (isSearchMatch ? Color.orange : subtleStroke),
                            style: StrokeStyle(
                                lineWidth: isSelected ? 1.6 : (isSearchMatch ? 1.4 : 0.75),
                                dash: (isSelected || isSearchMatch) ? [] : [4, 3]
                            )
                        )
                )
                .offset(
                    x: box.normRect.minX * slideW,
                    y: box.normRect.minY * slideH
                )
                .onTapGesture {
                    selectedBoxID = box.id
                }
            }
        }
        .frame(width: slideW, height: slideH)
        .clipped()
        .environment(\.colorScheme, darkCanvas ? .dark : .light)
    }

    // MARK: - Panel de Notas del Orador

    private var speakerNotesDrawer: some View {
        let slideID = activeSlide?.id ?? "none"
        let notesWords = activeSlide?.notesWordCount ?? 0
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
            HStack(spacing: 8) {
                Label(loc.text(es: "Notas del orador", en: "Speaker Notes"), systemImage: "note.text")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.secondary)

                Text(loc.text(es: "\(notesWords) palabras", en: "\(notesWords) words"))
                    .font(.system(size: 10.5).monospacedDigit())
                    .foregroundStyle(.tertiary)

                Spacer()

                if notesWords > 0 {
                    Button {
                        copySpeakerNotes()
                    } label: {
                        Label(loc.text(es: "Copiar notas", en: "Copy Notes"), systemImage: "doc.on.doc")
                            .font(.system(size: 10.5, weight: .medium))
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(accentColor)
                }
            }

            TextEditor(text: notesBinding)
                .font(.system(size: 12))
                .frame(height: 70)
                .scrollContentBackground(.hidden)
                .padding(6)
                .background(Color(nsColor: .textBackgroundColor), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous).stroke(Color.primary.opacity(0.12), lineWidth: 0.75))
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(Color.primary.opacity(0.03))
    }

    // MARK: - Modo Presentación (Full-Canvas Slideshow)

    private func slideshowOverlay(presentation: PPTXPresentationModel) -> some View {
        ZStack {
            Color.black.opacity(0.96)
                .ignoresSafeArea()

            SlideshowKeyEventMonitor(
                onNext: {
                    if safeSlideIndex < presentation.slides.count - 1 {
                        goToSlide(index: safeSlideIndex + 1)
                    }
                },
                onPrevious: {
                    if safeSlideIndex > 0 {
                        goToSlide(index: safeSlideIndex - 1)
                    }
                },
                onFirst: {
                    goToSlide(index: 0)
                },
                onLast: {
                    goToSlide(index: max(0, presentation.slides.count - 1))
                },
                onExit: {
                    exitSlideshow()
                }
            )
            .frame(width: 0, height: 0)

            VStack(spacing: 0) {
                GeometryReader { geo in
                    let pad: CGFloat = 28
                    let availW = max(240, geo.size.width - pad * 2)
                    let availH = max(160, geo.size.height - pad * 2)
                    let aspect = presentation.aspectRatio
                    let slideW = min(availW, availH * aspect)
                    let slideH = slideW / aspect

                    ZStack {
                        if let slide = activeSlide {
                            SlideStaticRenderView(slide: slide, width: slideW, height: slideH, isThumbnail: false)
                                .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                                .shadow(color: .black.opacity(0.6), radius: 24, y: 10)
                                .onTapGesture {
                                    if safeSlideIndex < presentation.slides.count - 1 {
                                        goToSlide(index: safeSlideIndex + 1)
                                    }
                                }
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }

                if slideshowShowNotesOverlay, let slide = activeSlide {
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
                    .padding(.horizontal, 20)
                    .padding(.vertical, 10)
                    .background(Color.white.opacity(0.08))
                }

                // Controles inferiores de presentación
                HStack(spacing: 14) {
                    Button {
                        goToSlide(index: 0)
                    } label: {
                        Image(systemName: "backward.end.fill")
                    }
                    .buttonStyle(.plain)
                    .disabled(safeSlideIndex <= 0)
                    .opacity(safeSlideIndex <= 0 ? 0.35 : 0.9)

                    Button {
                        goToSlide(index: safeSlideIndex - 1)
                    } label: {
                        Image(systemName: "chevron.left.circle.fill")
                            .font(.system(size: 18))
                    }
                    .buttonStyle(.plain)
                    .disabled(safeSlideIndex <= 0)
                    .opacity(safeSlideIndex <= 0 ? 0.35 : 0.95)

                    Text(loc.text(
                        es: "Diapositiva \(safeSlideIndex + 1) / \(presentation.slides.count)",
                        en: "Slide \(safeSlideIndex + 1) / \(presentation.slides.count)"
                    ))
                    .font(.system(size: 12.5, weight: .semibold).monospacedDigit())

                    Button {
                        goToSlide(index: safeSlideIndex + 1)
                    } label: {
                        Image(systemName: "chevron.right.circle.fill")
                            .font(.system(size: 18))
                    }
                    .buttonStyle(.plain)
                    .disabled(safeSlideIndex >= presentation.slides.count - 1)
                    .opacity(safeSlideIndex >= presentation.slides.count - 1 ? 0.35 : 0.95)

                    Button {
                        goToSlide(index: presentation.slides.count - 1)
                    } label: {
                        Image(systemName: "forward.end.fill")
                    }
                    .buttonStyle(.plain)
                    .disabled(safeSlideIndex >= presentation.slides.count - 1)
                    .opacity(safeSlideIndex >= presentation.slides.count - 1 ? 0.35 : 0.9)

                    Divider()
                        .frame(height: 14)
                        .overlay(Color.white.opacity(0.25))

                    Button {
                        slideshowShowNotesOverlay.toggle()
                    } label: {
                        Label(loc.text(es: "Notas", en: "Notes"), systemImage: "note.text")
                            .font(.system(size: 11.5, weight: .medium))
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(slideshowShowNotesOverlay ? accentColor : .white.opacity(0.85))

                    Button {
                        exitSlideshow()
                    } label: {
                        Label(loc.text(es: "Salir (Esc)", en: "Exit (Esc)"), systemImage: "xmark.circle.fill")
                            .font(.system(size: 11.5, weight: .semibold))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 4)
                            .background(Color.white.opacity(0.14), in: Capsule())
                    }
                    .buttonStyle(.plain)
                }
                .foregroundStyle(.white)
                .padding(.horizontal, 18)
                .padding(.vertical, 10)
                .background(Color.white.opacity(0.08), in: Capsule())
                .padding(.bottom, 16)
                .padding(.top, 8)
            }
        }
    }

    // MARK: - Popovers: Estadísticas & Ir a Diapositiva

    private var deckStatisticsPopover: some View {
        let pres = presentation
        let slideCount = pres?.slides.count ?? 0
        let totalWords = pres?.totalWordCount ?? 0
        let notesSlides = pres?.slidesWithNotesCount ?? 0
        let notesWords = pres?.totalNotesWordCount ?? 0
        let textBoxes = pres?.totalTextBoxCount ?? 0
        let images = pres?.totalImageCount ?? 0
        let minutes = pres?.estimatedSpeakingMinutes ?? 0
        let aspect = pres?.aspectRatioLabel ?? "16:9"

        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                Image(systemName: "chart.bar.doc.horizontal")
                    .foregroundStyle(accentColor)
                Text(loc.text(es: "Estadísticas de la presentación", en: "Deck Statistics"))
                    .font(.system(size: 12.5, weight: .semibold))
            }

            Divider()

            statRow(loc.text(es: "Diapositivas", en: "Slides"), value: "\(slideCount)")
            statRow(loc.text(es: "Palabras totales", en: "Total Words"), value: "\(totalWords)")
            statRow(loc.text(es: "Diapositivas con notas", en: "Slides with Notes"), value: "\(notesSlides) (\(notesWords) \(loc.text(es: "pal.", en: "w")))")
            statRow(loc.text(es: "Cuadros de texto", en: "Text Boxes"), value: "\(textBoxes)")
            statRow(loc.text(es: "Imágenes incrustadas", en: "Embedded Images"), value: "\(images)")
            statRow(loc.text(es: "Relación de aspecto", en: "Aspect Ratio"), value: aspect)
            statRow(
                loc.text(es: "Duración estimada", en: "Est. Speaking Time"),
                value: minutes > 0
                    ? loc.text(es: "~\(minutes) min", en: "~\(minutes) min")
                    : loc.text(es: "< 1 min", en: "< 1 min")
            )
        }
        .padding(14)
        .frame(width: 248)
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

                Button(loc.text(es: "Ir", en: "Go")) {
                    performJumpToSlide()
                }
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
        .frame(width: 230)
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
                return "\(slidePart) · \(wordsPart) · \(pres.aspectRatioLabel)"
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
                        Button {
                            goToSlide(index: safeSlideIndex - 1)
                        } label: {
                            Image(systemName: "chevron.left")
                                .font(.system(size: 10, weight: .semibold))
                                .frame(width: 20, height: 20)
                        }
                        .buttonStyle(.plain)
                        .disabled(safeSlideIndex <= 0)
                        .opacity(safeSlideIndex <= 0 ? 0.35 : 0.9)
                        .help(loc.text(es: "Diapositiva anterior", en: "Previous Slide"))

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
                        .help(loc.text(es: "Ir a diapositiva…", en: "Jump to Slide…"))
                        .popover(isPresented: $showJumpToSlidePopover, arrowEdge: .top) {
                            jumpToSlidePopover
                        }

                        Button {
                            goToSlide(index: safeSlideIndex + 1)
                        } label: {
                            Image(systemName: "chevron.right")
                                .font(.system(size: 10, weight: .semibold))
                                .frame(width: 20, height: 20)
                        }
                        .buttonStyle(.plain)
                        .disabled(safeSlideIndex >= pres.slides.count - 1)
                        .opacity(safeSlideIndex >= pres.slides.count - 1 ? 0.35 : 0.9)
                        .help(loc.text(es: "Diapositiva siguiente", en: "Next Slide"))
                    }
                    .padding(.horizontal, 4)
                    .background(
                        RoundedRectangle(cornerRadius: 5, style: .continuous)
                            .fill(PreviewRibbonPalette.controlFill)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 5, style: .continuous)
                            .strokeBorder(PreviewRibbonPalette.controlStroke, lineWidth: 0.75)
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
            selectedBoxID = model.slides.first?.textBoxes.first?.id
            undoStack.removeAll()
            redoStack.removeAll()
            lastTextUndoCoalesceKey = nil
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

    // MARK: - Undo / Redo Coalesced (Sin Explotar por Tecla)

    /// Guarda un snapshot discreto para acciones puntuales (formato, color, agregar/eliminar/reordenar diapositiva, etc.).
    private func pushDiscreteUndoSnapshot() {
        guard let pres = presentation else { return }
        lastTextUndoCoalesceKey = nil
        if undoStack.last != pres {
            undoStack.append(pres)
            if undoStack.count > Self.maxUndoDepth { undoStack.removeFirst() }
            redoStack.removeAll()
        }
    }

    /// Agrupa ráfagas de escritura continua dentro de una ventana de 1.25s para que Deshacer restaure bloques de texto significativos en lugar de un carácter por paso.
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
            selectedBoxID = slide.textBoxes.first?.id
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
            selectedBoxID = slide.textBoxes.first?.id
        }
        hasUnsavedChanges = (next != savedBaseline)
    }

    // MARK: - Mutaciones de Cuadros de Texto, Diapositivas, Fondos y Temas

    private func mutateSelectedBox(_ mutate: (inout PPTXTextBox) -> Void) {
        guard isEditorActive, let boxIdx = selectedBoxIndex, presentation != nil else { return }
        pushDiscreteUndoSnapshot()
        mutate(&presentation!.slides[safeSlideIndex].textBoxes[boxIdx])
        presentation!.slides[safeSlideIndex].isModified = true
        hasUnsavedChanges = true
    }

    private func setActiveSlideBackground(hex: String?) {
        guard isEditorActive, presentation != nil, safeSlideIndex < (presentation?.slides.count ?? 0) else { return }
        pushDiscreteUndoSnapshot()
        presentation!.slides[safeSlideIndex].backgroundColorHex = hex
        presentation!.slides[safeSlideIndex].didModifyBackground = true
        presentation!.slides[safeSlideIndex].isModified = true
        hasUnsavedChanges = true
    }

    private func applyThemePreset(_ preset: PPTXThemePreset, allSlides: Bool) {
        guard isEditorActive, presentation != nil else { return }
        pushDiscreteUndoSnapshot()
        let targetIndices: [Int] = allSlides
            ? Array(presentation!.slides.indices)
            : [safeSlideIndex]

        for idx in targetIndices where idx < presentation!.slides.count {
            presentation!.slides[idx].backgroundColorHex = preset.backgroundHex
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
        let darkBg = Self.isDarkHexColor(presentation!.slides[safeSlideIndex].backgroundColorHex)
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
        selectedBoxID = newBox.id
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
            isBulleted: box.isBulleted
        )
        presentation!.slides[safeSlideIndex].textBoxes.append(copy)
        presentation!.slides[safeSlideIndex].isModified = true
        selectedBoxID = copy.id
        hasUnsavedChanges = true
    }

    private func deleteSelectedTextBox() {
        guard isEditorActive, let boxIdx = selectedBoxIndex, presentation != nil else { return }
        pushDiscreteUndoSnapshot()
        let removed = presentation!.slides[safeSlideIndex].textBoxes.remove(at: boxIdx)
        if let shapeIdx = removed.shapeIndex {
            presentation!.slides[safeSlideIndex].deletedShapeIndices.insert(shapeIdx)
        }
        presentation!.slides[safeSlideIndex].isModified = true
        selectedBoxID = presentation!.slides[safeSlideIndex].textBoxes.first?.id
        hasUnsavedChanges = true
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

        // Normalizar a PNG si no es PNG/JPEG para máxima compatibilidad OOXML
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
        hasUnsavedChanges = true
        showToast(loc.text(es: "Imagen insertada", en: "Image inserted"))
    }

    private func addNewSlide(template: PPTXSlideTemplate) {
        guard isEditorActive, presentation != nil else { return }
        pushDiscreteUndoSnapshot()

        let currentBg = activeSlide?.backgroundColorHex
        let darkBg = Self.isDarkHexColor(currentBg)
        let titleHex = darkBg ? "F8FAFC" : "18181B"
        let bodyHex = darkBg ? "CBD5E1" : "334155"

        let boxes: [PPTXTextBox]
        switch template {
        case .titleAndBullets:
            boxes = [
                PPTXTextBox(
                    isTitle: true,
                    normRect: CGRect(x: 0.07, y: 0.08, width: 0.86, height: 0.16),
                    text: loc.text(es: "Título de la diapositiva", en: "Slide Title"),
                    fontSizePt: 30,
                    isBold: true,
                    textColorHex: titleHex
                ),
                PPTXTextBox(
                    isTitle: false,
                    normRect: CGRect(x: 0.07, y: 0.28, width: 0.86, height: 0.56),
                    text: loc.text(es: "Primer punto clave\nSegundo punto clave\nTercer punto clave", en: "First key point\nSecond key point\nThird key point"),
                    fontSizePt: 18,
                    textColorHex: bodyHex,
                    isBulleted: true
                )
            ]
        case .blank:
            boxes = []
        case .twoColumns:
            boxes = [
                PPTXTextBox(
                    isTitle: true,
                    normRect: CGRect(x: 0.07, y: 0.07, width: 0.86, height: 0.15),
                    text: loc.text(es: "Comparativa de dos columnas", en: "Two-Column Comparison"),
                    fontSizePt: 28,
                    isBold: true,
                    textColorHex: titleHex
                ),
                PPTXTextBox(
                    isTitle: false,
                    normRect: CGRect(x: 0.07, y: 0.26, width: 0.41, height: 0.58),
                    text: loc.text(es: "Columna izquierda…", en: "Left column…"),
                    fontSizePt: 17,
                    textColorHex: bodyHex,
                    isBulleted: true
                ),
                PPTXTextBox(
                    isTitle: false,
                    normRect: CGRect(x: 0.52, y: 0.26, width: 0.41, height: 0.58),
                    text: loc.text(es: "Columna derecha…", en: "Right column…"),
                    fontSizePt: 17,
                    textColorHex: bodyHex,
                    isBulleted: true
                )
            ]
        case .sectionHeader:
            boxes = [
                PPTXTextBox(
                    isTitle: true,
                    normRect: CGRect(x: 0.08, y: 0.34, width: 0.84, height: 0.20),
                    text: loc.text(es: "Nueva sección", en: "Section Header"),
                    fontSizePt: 40,
                    isBold: true,
                    textColorHex: titleHex,
                    alignment: .center
                ),
                PPTXTextBox(
                    isTitle: false,
                    normRect: CGRect(x: 0.14, y: 0.56, width: 0.72, height: 0.14),
                    text: loc.text(es: "Subtítulo o resumen breve", en: "Subtitle or brief overview"),
                    fontSizePt: 20,
                    textColorHex: bodyHex,
                    alignment: .center
                )
            ]
        }

        let newSlide = PPTXSlideModel(
            archivePath: nil,
            textBoxes: boxes,
            backgroundColorHex: currentBg,
            didModifyBackground: currentBg != nil,
            isModified: true
        )

        let insertIdx = min(presentation!.slides.count, safeSlideIndex + 1)
        presentation!.slides.insert(newSlide, at: insertIdx)
        activeSlideIndex = insertIdx
        selectedBoxID = boxes.first?.id
        hasUnsavedChanges = true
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
                isBulleted: b.isBulleted
            )
        }

        // Preservar imágenes incrustadas al duplicar diapositiva (fix #62)
        let clonedImages = current.images.map { img in
            PPTXEmbeddedImage(
                normRect: img.normRect,
                imageData: img.imageData,
                isNewlyAdded: true
            )
        }

        let copy = PPTXSlideModel(
            archivePath: nil,
            textBoxes: clonedBoxes,
            images: clonedImages,
            speakerNotes: current.speakerNotes,
            backgroundColorHex: current.backgroundColorHex,
            didModifyBackground: current.backgroundColorHex != nil,
            isModified: true
        )

        let insertIndex = safeSlideIndex + 1
        presentation!.slides.insert(copy, at: insertIndex)
        activeSlideIndex = insertIndex
        selectedBoxID = copy.textBoxes.first?.id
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
        selectedBoxID = activeSlide?.textBoxes.first?.id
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
        selectedBoxID = moved.textBoxes.first?.id
        hasUnsavedChanges = true
    }

    // MARK: - Navegación, Zoom y Modo Presentación

    private func goToSlide(index: Int) {
        guard let pres = presentation, !pres.slides.isEmpty else { return }
        let clamped = min(max(0, index), pres.slides.count - 1)
        activeSlideIndex = clamped
        selectedBoxID = pres.slides[clamped].textBoxes.first?.id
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
        guard presentation != nil else { return }
        slideshowShowNotesOverlay = false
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
        selectedBoxID = match.boxID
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
        selectedBoxID = match.boxID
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
              let image = renderSlideImage(slide: slide, aspectRatio: pres.aspectRatio, pixelWidth: 1600),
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

    // MARK: - Guardado, Exportación (PNG / Markdown / PDF) e Impresión

    /// Respeta Vista Original y archivos `.ppt` de solo lectura (fix del falso guardado en #62).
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
                if needsStructuralReload, let reloaded = try? PPTXDocumentEngine.load(from: fileURL) {
                    let prevIdx = safeSlideIndex
                    presentation = reloaded
                    savedBaseline = reloaded
                    activeSlideIndex = min(prevIdx, max(0, reloaded.slides.count - 1))
                    selectedBoxID = activeSlide?.textBoxes.first?.id
                } else {
                    for i in pres.slides.indices {
                        pres.slides[i].isModified = false
                        pres.slides[i].didModifyBackground = false
                        pres.slides[i].deletedShapeIndices.removeAll()
                        for b in pres.slides[i].textBoxes.indices {
                            pres.slides[i].textBoxes[b].didModifyFill = false
                        }
                        for img in pres.slides[i].images.indices {
                            pres.slides[i].images[img].isNewlyAdded = false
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

        guard let image = renderSlideImage(slide: slide, aspectRatio: pres.aspectRatio, pixelWidth: 1600),
              let data = pngData(from: image) else {
            showToast(loc.text(es: "No se pudo exportar la diapositiva", en: "Failed to export slide"), isError: true)
            return
        }
        do {
            try data.write(to: dest, options: .atomic)
            showToast(loc.text(es: "Diapositiva exportada como PNG", en: "Slide exported as PNG"))
        } catch {
            showToast(error.localizedDescription, isError: true)
        }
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
            if let img = renderSlideImage(slide: slide, aspectRatio: pres.aspectRatio, pixelWidth: 1440),
               let page = PDFPage(image: img) {
                pdfDoc.insert(page, at: idx)
            }
        }
        return pdfDoc
    }

    private func renderSlideImage(slide: PPTXSlideModel, aspectRatio: CGFloat, pixelWidth: CGFloat) -> NSImage? {
        let slideW = pixelWidth
        let slideH = max(360, (pixelWidth / max(1.0, aspectRatio)).rounded())
        let renderer = ImageRenderer(
            content: SlideStaticRenderView(slide: slide, width: slideW, height: slideH, isThumbnail: false)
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

    fileprivate static func resolvedSwiftUIFont(familyName: String?, size: CGFloat, isBold: Bool) -> Font {
        let weight: Font.Weight = isBold ? .bold : .regular
        guard let familyName, !familyName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return .system(size: size, weight: weight)
        }
        let matched = PreviewFontFamily.matching(familyName: familyName)
        if matched != .system {
            return matched.swiftUIFont(size: size, weight: weight)
        }
        let normalized = familyName.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if normalized == "system" || normalized == "sistema" {
            return .system(size: size, weight: weight)
        }
        return .custom(familyName, size: size).weight(weight)
    }

    fileprivate static func isDarkHexColor(_ hex: String?) -> Bool {
        guard let nsColor = OfficeColorCodec.nsColor(fromHex: hex)?.usingColorSpace(.sRGB) else {
            return false
        }
        let luminance = 0.299 * nsColor.redComponent + 0.587 * nsColor.greenComponent + 0.114 * nsColor.blueComponent
        return luminance < 0.45
    }
}

// MARK: - Renderizado Estático de Diapositiva (Miniaturas, Slide Sorter, Slideshow, PNG y PDF)

private struct SlideStaticRenderView: View {
    let slide: PPTXSlideModel
    let width: CGFloat
    let height: CGFloat
    let isThumbnail: Bool

    var body: some View {
        let bgColor = OfficeColorCodec.swiftUIColor(fromHex: slide.backgroundColorHex) ?? Color.white
        let darkBg = OfficePowerPointPreviewView.isDarkHexColor(slide.backgroundColorHex)
        let defaultTextColor = darkBg
            ? Color(white: 0.94)
            : Color(red: 0x11 / 255.0, green: 0x18 / 255.0, blue: 0x27 / 255.0)

        ZStack(alignment: .topLeading) {
            Rectangle().fill(bgColor)

            ForEach(slide.images) { img in
                if let nsImg = NSImage(data: img.imageData) {
                    Image(nsImage: nsImg)
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                        .frame(
                            width: max(8, img.normRect.width * width),
                            height: max(8, img.normRect.height * height)
                        )
                        .offset(
                            x: img.normRect.minX * width,
                            y: img.normRect.minY * height
                        )
                }
            }

            ForEach(slide.textBoxes) { box in
                let rawSize = CGFloat(box.fontSizePt) * (width / 760.0)
                let minFont: CGFloat = isThumbnail ? 4.5 : 10
                let scaledSize = max(minFont, min(96, rawSize))
                let font = OfficePowerPointPreviewView.resolvedSwiftUIFont(
                    familyName: box.fontFamily,
                    size: scaledSize,
                    isBold: box.isBold
                )
                let color = OfficeColorCodec.swiftUIColor(fromHex: box.textColorHex) ?? defaultTextColor
                let fill = OfficeColorCodec.swiftUIColor(fromHex: box.fillColorHex)
                let renderedText = formattedDisplayText(for: box)

                Text(renderedText)
                    .font(font)
                    .italic(box.isItalic)
                    .underline(box.isUnderline)
                    .strikethrough(box.isStrikethrough)
                    .multilineTextAlignment(OfficePowerPointPreviewView.swiftUIAlignment(box.alignment))
                    .foregroundStyle(color)
                    .padding(isThumbnail ? 1 : 4)
                    .frame(
                        width: max(isThumbnail ? 14 : 60, box.normRect.width * width),
                        height: max(isThumbnail ? 8 : 28, box.normRect.height * height),
                        alignment: OfficePowerPointPreviewView.frameAlignment(box.alignment)
                    )
                    .background(fill ?? Color.clear)
                    .offset(
                        x: box.normRect.minX * width,
                        y: box.normRect.minY * height
                    )
            }
        }
        .frame(width: width, height: height)
        .clipped()
        .environment(\.colorScheme, darkBg ? .dark : .light)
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
