import AppKit
import Foundation
import SwiftUI

// MARK: - Paleta y Métricas de la Cinta Unificada de Vista Rápida (Office + macOS)

/// Variantes visuales compartidas para los botones de la cinta unificada de vista previa.
public enum PreviewRibbonButtonVariant: Sendable, Equatable {
    case standard
    case prominent
    case active
    case subtle
    case destructive
}

/// Sistema visual unificado (colores, superficies, espaciados y acentos por formato)
/// compartido por los 8 visores y editores rápidos (PDF, Imágenes, Word, Excel, PowerPoint, Markdown, JSON, CSV).
public enum PreviewRibbonPalette {
    public static let controlHeight: CGFloat = PreviewToolbarMetrics.controlHeight
    public static let compactControlHeight: CGFloat = 22
    public static let iconButtonWidth: CGFloat = PreviewToolbarMetrics.iconButtonWidth
    public static let iconSize: CGFloat = PreviewToolbarMetrics.iconSize
    public static let labelFontSize: CGFloat = PreviewToolbarMetrics.labelFontSize
    public static let cornerRadius: CGFloat = PreviewToolbarMetrics.cornerRadius

    public static let rowHorizontalPadding: CGFloat = 12
    public static let primaryRowVerticalPadding: CGFloat = 6
    public static let secondaryRowVerticalPadding: CGFloat = 5
    public static let itemSpacing: CGFloat = 6
    public static let groupSpacing: CGFloat = 4

    // Superficies y bordes semánticos (compatibles con modo claro y oscuro de macOS)
    public static var primaryRowBackground: Color {
        Color(nsColor: .windowBackgroundColor).opacity(0.94)
    }

    public static var secondaryRowBackground: Color {
        Color.primary.opacity(0.028)
    }

    public static var footerBackground: Color {
        Color(nsColor: .windowBackgroundColor).opacity(0.95)
    }

    public static var hairlineBorder: Color {
        Color.primary.opacity(0.11)
    }

    public static var controlFill: Color {
        Color.primary.opacity(0.065)
    }

    public static var controlHoverFill: Color {
        Color.primary.opacity(0.115)
    }

    public static var controlPressedFill: Color {
        Color.primary.opacity(0.165)
    }

    public static var controlStroke: Color {
        Color.primary.opacity(0.11)
    }

    public static var dirtyIndicatorColor: Color {
        Color.orange
    }

    /// Color azul Office unificado de alto contraste (claro/oscuro) que identifica los botones de edición en todos los visores.
    public static let unifiedEditAccent = Color(red: 0.12, green: 0.45, blue: 0.92)

    public static func activeFill(accent: Color = PreviewRibbonPalette.unifiedEditAccent, hovered: Bool = false) -> Color {
        accent.opacity(hovered ? 0.28 : 0.20)
    }

    public static func activeStroke(accent: Color = PreviewRibbonPalette.unifiedEditAccent) -> Color {
        accent.opacity(0.55)
    }

    // Todos los acentos de vista previa apuntan al mismo color identificador de edición para uniformidad total
    public static let pdfAccent = unifiedEditAccent
    public static let imageAccent = unifiedEditAccent
    public static let wordAccent = unifiedEditAccent
    public static let excelAccent = unifiedEditAccent
    public static let powerPointAccent = unifiedEditAccent
    public static let csvAccent = unifiedEditAccent
    public static let markdownAccent = unifiedEditAccent
    public static let jsonAccent = unifiedEditAccent
}

// MARK: - Estilo de Botón de la Cinta Unificada

/// Estilo interactivo con hover, estado activo, acento personalizable y altura fija de `26 pt`.
public struct PreviewRibbonButtonStyle: ButtonStyle {
    public let variant: PreviewRibbonButtonVariant
    public let accentColor: Color
    public let isHovered: Bool
    public let height: CGFloat

    public init(
        variant: PreviewRibbonButtonVariant = .standard,
        accentColor: Color = PreviewRibbonPalette.unifiedEditAccent,
        isHovered: Bool = false,
        height: CGFloat = PreviewRibbonPalette.controlHeight
    ) {
        self.variant = variant
        self.accentColor = accentColor
        self.isHovered = isHovered
        self.height = height
    }

    public func makeBody(configuration: Configuration) -> some View {
        let isPressed = configuration.isPressed

        let fill: Color = {
            switch variant {
            case .prominent:
                if isPressed { return accentColor.opacity(0.80) }
                return isHovered ? accentColor.opacity(0.92) : accentColor
            case .active:
                if isPressed { return accentColor.opacity(0.30) }
                return PreviewRibbonPalette.activeFill(accent: accentColor, hovered: isHovered)
            case .standard:
                if isPressed { return PreviewRibbonPalette.controlPressedFill }
                return isHovered ? PreviewRibbonPalette.controlHoverFill : PreviewRibbonPalette.controlFill
            case .subtle:
                if isPressed { return PreviewRibbonPalette.controlPressedFill }
                return isHovered ? PreviewRibbonPalette.controlHoverFill : .clear
            case .destructive:
                if isPressed { return Color.red.opacity(0.28) }
                return isHovered ? Color.red.opacity(0.18) : Color.red.opacity(0.11)
            }
        }()

        let stroke: Color = {
            switch variant {
            case .prominent:
                return Color.white.opacity(0.16)
            case .active:
                return PreviewRibbonPalette.activeStroke(accent: accentColor)
            case .standard:
                return PreviewRibbonPalette.controlStroke
            case .subtle:
                return isHovered ? PreviewRibbonPalette.controlStroke : .clear
            case .destructive:
                return Color.red.opacity(0.32)
            }
        }()

        let fg: Color = {
            switch variant {
            case .prominent: return .white
            case .active: return accentColor
            case .standard: return .primary
            case .subtle: return .primary
            case .destructive: return .red
            }
        }()

        return configuration.label
            .foregroundStyle(fg)
            .frame(height: height)
            .background(
                RoundedRectangle(cornerRadius: PreviewRibbonPalette.cornerRadius, style: .continuous)
                    .fill(fill)
            )
            .overlay(
                RoundedRectangle(cornerRadius: PreviewRibbonPalette.cornerRadius, style: .continuous)
                    .strokeBorder(stroke, lineWidth: 0.75)
            )
            .contentShape(RoundedRectangle(cornerRadius: PreviewRibbonPalette.cornerRadius, style: .continuous))
    }
}

// MARK: - Contenedor Principal de la Cinta Unificada (Fila 1 + Fila 2 Opcional/Colapsable)

/// Contenedor unificado de 1 o 2 filas para todos los visores y editores de Vista Rápida.
/// - Fila 1 (`primary`): acciones principales con desplazamiento horizontal fluido.
/// - Fila 2 (`secondary`, opcional): tira de formato o herramientas contextuales, siempre visible o colapsable mediante `isSecondaryExpanded`.
public struct PreviewRibbonContainer<Primary: View, Secondary: View>: View {
    private let accentColor: Color
    private let isSecondaryExpanded: Binding<Bool>?
    private let secondaryToggleTitle: String?
    private let hasSecondaryContent: Bool
    private let primaryContent: Primary
    private let secondaryContent: Secondary

    private var loc: LocalizationManager { LocalizationManager.shared }

    public init(
        accentColor: Color = PreviewRibbonPalette.unifiedEditAccent,
        isSecondaryExpanded: Binding<Bool>? = nil,
        secondaryToggleTitle: String? = nil,
        @ViewBuilder primary: () -> Primary,
        @ViewBuilder secondary: () -> Secondary
    ) {
        self.accentColor = PreviewRibbonPalette.unifiedEditAccent
        self.isSecondaryExpanded = isSecondaryExpanded
        self.secondaryToggleTitle = secondaryToggleTitle
        self.hasSecondaryContent = Secondary.self != EmptyView.self
        self.primaryContent = primary()
        self.secondaryContent = secondary()
    }

    private var shouldShowSecondaryRow: Bool {
        guard hasSecondaryContent else { return false }
        return isSecondaryExpanded?.wrappedValue ?? true
    }

    public var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: PreviewRibbonPalette.itemSpacing) {
                        primaryContent
                    }
                    .padding(.horizontal, PreviewRibbonPalette.rowHorizontalPadding)
                    .padding(.vertical, PreviewRibbonPalette.primaryRowVerticalPadding)
                }

                if hasSecondaryContent, let binding = isSecondaryExpanded {
                    Divider()
                        .frame(height: 18)
                        .padding(.leading, 4)

                    PreviewRibbonPillButton(
                        secondaryToggleTitle ?? loc.text(es: "Formato", en: "Format"),
                        systemName: binding.wrappedValue ? "chevron.up" : "chevron.down",
                        variant: binding.wrappedValue ? .active : .subtle,
                        accentColor: accentColor,
                        help: binding.wrappedValue
                            ? loc.text(es: "Ocultar barra de formato y herramientas", en: "Hide format & tools bar")
                            : loc.text(es: "Mostrar barra de formato y herramientas", en: "Show format & tools bar")
                    ) {
                        withAnimation(.easeInOut(duration: 0.16)) {
                            binding.wrappedValue.toggle()
                        }
                    }
                    .padding(.horizontal, 8)
                }
            }
            .background(PreviewRibbonPalette.primaryRowBackground)

            if shouldShowSecondaryRow {
                Rectangle()
                    .fill(PreviewRibbonPalette.hairlineBorder)
                    .frame(height: 0.75)

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: PreviewRibbonPalette.itemSpacing) {
                        secondaryContent
                    }
                    .padding(.horizontal, PreviewRibbonPalette.rowHorizontalPadding)
                    .padding(.vertical, PreviewRibbonPalette.secondaryRowVerticalPadding)
                }
                .background(PreviewRibbonPalette.secondaryRowBackground)
                .transition(.opacity.combined(with: .move(edge: .top)))
            }

            Divider()
        }
    }
}

public extension PreviewRibbonContainer where Secondary == EmptyView {
    init(
        accentColor: Color = PreviewRibbonPalette.unifiedEditAccent,
        @ViewBuilder primary: () -> Primary
    ) {
        self.accentColor = PreviewRibbonPalette.unifiedEditAccent
        self.isSecondaryExpanded = nil
        self.secondaryToggleTitle = nil
        self.hasSecondaryContent = false
        self.primaryContent = primary()
        self.secondaryContent = EmptyView()
    }
}

// MARK: - Barra Inferior de Estado Unificada (Estadísticas + Estado + Zoom Rápido)

/// Pie de estado unificado para todos los visores: estadísticas a la izquierda, mensaje de estado/toast
/// en el centro y controles rápidos opcionales (zoom + etiqueta de formato) a la derecha.
public struct PreviewStatusFooterBar<Trailing: View>: View {
    public let statsText: String
    public let statusMessage: String?
    public let isError: Bool
    public let badgeText: String?
    public let badgeColor: Color
    public let zoomPercent: Int?
    public let onZoomOut: (() -> Void)?
    public let onZoomIn: (() -> Void)?
    public let onSelectZoom: ((Int) -> Void)?
    public let onZoomFit: (() -> Void)?
    private let trailingContent: Trailing

    public init(
        statsText: String,
        statusMessage: String? = nil,
        isError: Bool = false,
        badgeText: String? = nil,
        badgeColor: Color = .secondary,
        zoomPercent: Int? = nil,
        onZoomOut: (() -> Void)? = nil,
        onZoomIn: (() -> Void)? = nil,
        onSelectZoom: ((Int) -> Void)? = nil,
        onZoomFit: (() -> Void)? = nil,
        @ViewBuilder trailing: () -> Trailing
    ) {
        self.statsText = statsText
        self.statusMessage = statusMessage
        self.isError = isError
        self.badgeText = badgeText
        self.badgeColor = badgeColor
        self.zoomPercent = zoomPercent
        self.onZoomOut = onZoomOut
        self.onZoomIn = onZoomIn
        self.onSelectZoom = onSelectZoom
        self.onZoomFit = onZoomFit
        self.trailingContent = trailing()
    }

    public var body: some View {
        VStack(spacing: 0) {
            Divider()
            HStack(spacing: 10) {
                Text(statsText)
                    .font(.system(size: 11, weight: .regular))
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
                    .lineLimit(1)

                if let statusMessage, !statusMessage.isEmpty {
                    HStack(spacing: 4) {
                        Image(systemName: isError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(isError ? Color.orange : PreviewRibbonPalette.unifiedEditAccent)
                        Text(statusMessage)
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(isError ? Color.orange : PreviewRibbonPalette.unifiedEditAccent)
                            .lineLimit(1)
                    }
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2)
                    .background(
                        Capsule(style: .continuous)
                            .fill((isError ? Color.orange : PreviewRibbonPalette.unifiedEditAccent).opacity(0.12))
                    )
                    .transition(.opacity)
                }

                Spacer(minLength: 8)

                trailingContent

                if let zoomPercent,
                   let onZoomOut,
                   let onZoomIn,
                   let onSelectZoom {
                    PreviewZoomControls(
                        zoomPercent: zoomPercent,
                        compact: true,
                        onZoomOut: onZoomOut,
                        onZoomIn: onZoomIn,
                        onSelectZoom: onSelectZoom,
                        onFit: onZoomFit
                    )
                }

                if let badgeText, !badgeText.isEmpty {
                    Text(badgeText)
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(badgeColor)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(
                            Capsule(style: .continuous)
                                .fill(badgeColor.opacity(0.11))
                        )
                }
            }
            .padding(.horizontal, PreviewRibbonPalette.rowHorizontalPadding)
            .padding(.vertical, 5)
            .background(PreviewRibbonPalette.footerBackground)
        }
        .animation(.easeInOut(duration: 0.18), value: statusMessage)
    }
}

public extension PreviewStatusFooterBar where Trailing == EmptyView {
    init(
        statsText: String,
        statusMessage: String? = nil,
        isError: Bool = false,
        badgeText: String? = nil,
        badgeColor: Color = .secondary,
        zoomPercent: Int? = nil,
        onZoomOut: (() -> Void)? = nil,
        onZoomIn: (() -> Void)? = nil,
        onSelectZoom: ((Int) -> Void)? = nil,
        onZoomFit: (() -> Void)? = nil
    ) {
        self.statsText = statsText
        self.statusMessage = statusMessage
        self.isError = isError
        self.badgeText = badgeText
        self.badgeColor = badgeColor
        self.zoomPercent = zoomPercent
        self.onZoomOut = onZoomOut
        self.onZoomIn = onZoomIn
        self.onSelectZoom = onSelectZoom
        self.onZoomFit = onZoomFit
        self.trailingContent = EmptyView()
    }
}

// MARK: - Grupo Unificado de Guardado: Guardar (⌘S) + Guardar como… (⇧⌘S)

/// Bloque siempre consistente en estilo, orden e iconografía para **Guardar (`⌘S`)** (con indicador de cambios sin guardar)
/// y **Guardar como… (`⇧⌘S`)** en todos los visores y editores.
public struct PreviewSaveActionGroup: View {
    public let isDirty: Bool
    public let isSaveDisabled: Bool
    public let isSaveAsDisabled: Bool
    public let prominentOnlyWhenDirty: Bool
    public let saveTitle: String?
    public let saveAsTitle: String?
    public let saveHelp: String?
    public let saveAsHelp: String?
    public let accentColor: Color
    public let onSave: () -> Void
    public let onSaveAs: () -> Void

    @ViewState private var isSaveHovered: Bool = false
    @ViewState private var isSaveAsHovered: Bool = false

    private var loc: LocalizationManager { LocalizationManager.shared }

    public init(
        isDirty: Bool = false,
        isSaveDisabled: Bool = false,
        isSaveAsDisabled: Bool = false,
        prominentOnlyWhenDirty: Bool = false,
        saveTitle: String? = nil,
        saveAsTitle: String? = nil,
        saveHelp: String? = nil,
        saveAsHelp: String? = nil,
        accentColor: Color = PreviewRibbonPalette.unifiedEditAccent,
        onSave: @escaping () -> Void,
        onSaveAs: @escaping () -> Void
    ) {
        self.isDirty = isDirty
        self.isSaveDisabled = isSaveDisabled
        self.isSaveAsDisabled = isSaveAsDisabled
        self.prominentOnlyWhenDirty = prominentOnlyWhenDirty
        self.saveTitle = saveTitle
        self.saveAsTitle = saveAsTitle
        self.saveHelp = saveHelp
        self.saveAsHelp = saveAsHelp
        self.accentColor = PreviewRibbonPalette.unifiedEditAccent
        self.onSave = onSave
        self.onSaveAs = onSaveAs
    }

    private var saveVariant: PreviewRibbonButtonVariant {
        if isSaveDisabled { return .standard }
        if prominentOnlyWhenDirty {
            return isDirty ? .prominent : .standard
        }
        return .prominent
    }

    public var body: some View {
        HStack(spacing: PreviewRibbonPalette.groupSpacing) {
            Button(action: onSave) {
                HStack(spacing: 6) {
                    FloppyDiskIconView(size: PreviewRibbonPalette.iconSize)
                    Text(saveTitle ?? loc.text(es: "Guardar", en: "Save"))
                        .font(.system(size: PreviewRibbonPalette.labelFontSize, weight: .semibold))
                        .lineLimit(1)
                    if isDirty {
                        Circle()
                            .fill(PreviewRibbonPalette.dirtyIndicatorColor)
                            .frame(width: 6, height: 6)
                            .overlay(
                                Circle()
                                    .stroke(Color.white.opacity(saveVariant == .prominent ? 0.65 : 0.2), lineWidth: 0.75)
                            )
                    }
                }
                .padding(.horizontal, 10)
            }
            .buttonStyle(
                PreviewRibbonButtonStyle(
                    variant: saveVariant,
                    accentColor: PreviewRibbonPalette.unifiedEditAccent,
                    isHovered: isSaveHovered && !isSaveDisabled
                )
            )
            .disabled(isSaveDisabled)
            .opacity(isSaveDisabled ? 0.45 : 1.0)
            .onHover { isSaveHovered = $0 }
            .help(saveHelp ?? loc.text(es: "Guardar cambios en este archivo (⌘S)", en: "Save changes to this file (⌘S)"))

            Button(action: onSaveAs) {
                HStack(spacing: 6) {
                    FloppyDiskCopyIconView(size: PreviewRibbonPalette.iconSize)
                    Text(saveAsTitle ?? loc.text(es: "Guardar como…", en: "Save As…"))
                        .font(.system(size: PreviewRibbonPalette.labelFontSize, weight: .medium))
                        .lineLimit(1)
                }
                .padding(.horizontal, 9)
            }
            .buttonStyle(
                PreviewRibbonButtonStyle(
                    variant: .standard,
                    accentColor: PreviewRibbonPalette.unifiedEditAccent,
                    isHovered: isSaveAsHovered && !isSaveAsDisabled
                )
            )
            .disabled(isSaveAsDisabled)
            .opacity(isSaveAsDisabled ? 0.45 : 1.0)
            .onHover { isSaveAsHovered = $0 }
            .help(saveAsHelp ?? loc.text(es: "Guardar una copia nueva (⇧⌘S)", en: "Save As a new copy (⇧⌘S)"))
        }
    }
}

// MARK: - Botón y Menú Unificados de Copiado

/// Botón directo de copiado (`⌘C`) con apariencia homogénea en toda la cinta.
public struct PreviewCopyActionButton: View {
    public let title: String?
    public let systemName: String
    public let compact: Bool
    public let help: String?
    public let disabled: Bool
    public let action: () -> Void

    @ViewState private var isHovered: Bool = false

    private var loc: LocalizationManager { LocalizationManager.shared }

    public init(
        title: String? = nil,
        systemName: String = "doc.on.doc",
        compact: Bool = false,
        help: String? = nil,
        disabled: Bool = false,
        action: @escaping () -> Void
    ) {
        self.title = title
        self.systemName = systemName
        self.compact = compact
        self.help = help
        self.disabled = disabled
        self.action = action
    }

    public var body: some View {
        Button(action: action) {
            if compact {
                Image(systemName: systemName)
                    .font(.system(size: PreviewRibbonPalette.iconSize, weight: .medium))
                    .frame(width: PreviewRibbonPalette.iconButtonWidth, height: PreviewRibbonPalette.controlHeight)
            } else {
                HStack(spacing: 5) {
                    Image(systemName: systemName)
                        .font(.system(size: PreviewRibbonPalette.iconSize, weight: .medium))
                    Text(title ?? loc.text(es: "Copiar", en: "Copy"))
                        .font(.system(size: PreviewRibbonPalette.labelFontSize, weight: .medium))
                        .lineLimit(1)
                }
                .padding(.horizontal, 9)
            }
        }
        .buttonStyle(
            PreviewRibbonButtonStyle(
                variant: .standard,
                isHovered: isHovered && !disabled
            )
        )
        .disabled(disabled)
        .opacity(disabled ? 0.42 : 1.0)
        .onHover { isHovered = $0 }
        .help(help ?? loc.text(es: "Copiar al portapapeles (⌘C)", en: "Copy to clipboard (⌘C)"))
    }
}

/// Menú desplegable unificado de copiado (Copiar selección, Copiar todo, Copiar ruta, Copiar como imagen, etc.).
public struct PreviewCopyActionMenu<MenuContent: View>: View {
    public let title: String?
    public let systemName: String
    public let compact: Bool
    public let help: String?
    public let disabled: Bool
    private let menuContent: MenuContent

    private var loc: LocalizationManager { LocalizationManager.shared }

    public init(
        title: String? = nil,
        systemName: String = "doc.on.doc",
        compact: Bool = false,
        help: String? = nil,
        disabled: Bool = false,
        @ViewBuilder content: () -> MenuContent
    ) {
        self.title = title
        self.systemName = systemName
        self.compact = compact
        self.help = help
        self.disabled = disabled
        self.menuContent = content()
    }

    public var body: some View {
        PreviewRibbonMenu(
            compact ? nil : (title ?? loc.text(es: "Copiar", en: "Copy")),
            systemName: systemName,
            help: help ?? loc.text(es: "Opciones para copiar (⌘C)", en: "Copy options (⌘C)"),
            disabled: disabled
        ) {
            menuContent
        }
    }
}

// MARK: - Controles Unificados de Zoom (- | 100% ▾ | +)

/// Control segmentado de zoom (`-`, menú de porcentaje `50%`–`250%` + opción `Ajustar`, `+`)
/// utilizable tanto en la cinta superior (`compact: false`) como en el pie de estado (`compact: true`).
public struct PreviewZoomControls: View {
    public static let defaultPresets: [Int] = [50, 75, 100, 125, 150, 200, 250]

    public let zoomPercent: Int
    public let presets: [Int]
    public let minZoom: Int
    public let maxZoom: Int
    public let compact: Bool
    public let onZoomOut: () -> Void
    public let onZoomIn: () -> Void
    public let onSelectZoom: (Int) -> Void
    public let onFit: (() -> Void)?

    @ViewState private var isOutHovered: Bool = false
    @ViewState private var isMenuHovered: Bool = false
    @ViewState private var isInHovered: Bool = false

    private var loc: LocalizationManager { LocalizationManager.shared }

    public init(
        zoomPercent: Int,
        presets: [Int] = PreviewZoomControls.defaultPresets,
        minZoom: Int = 25,
        maxZoom: Int = 400,
        compact: Bool = false,
        onZoomOut: @escaping () -> Void,
        onZoomIn: @escaping () -> Void,
        onSelectZoom: @escaping (Int) -> Void,
        onFit: (() -> Void)? = nil
    ) {
        self.zoomPercent = zoomPercent
        self.presets = presets
        self.minZoom = minZoom
        self.maxZoom = maxZoom
        self.compact = compact
        self.onZoomOut = onZoomOut
        self.onZoomIn = onZoomIn
        self.onSelectZoom = onSelectZoom
        self.onFit = onFit
    }

    private var controlHeight: CGFloat {
        compact ? PreviewRibbonPalette.compactControlHeight : PreviewRibbonPalette.controlHeight
    }

    private var stepWidth: CGFloat {
        compact ? 22 : 26
    }

    private var canZoomOut: Bool { zoomPercent > minZoom }
    private var canZoomIn: Bool { zoomPercent < maxZoom }

    public var body: some View {
        HStack(spacing: 0) {
            Button(action: onZoomOut) {
                Image(systemName: "minus")
                    .font(.system(size: compact ? 10 : 11.5, weight: .semibold))
                    .frame(width: stepWidth, height: controlHeight)
                    .background(isOutHovered && canZoomOut ? PreviewRibbonPalette.controlHoverFill : .clear)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(!canZoomOut)
            .opacity(canZoomOut ? 1.0 : 0.36)
            .onHover { isOutHovered = $0 }
            .help(loc.text(es: "Alejar (⌘-)", en: "Zoom Out (⌘-)"))

            Rectangle()
                .fill(PreviewRibbonPalette.controlStroke)
                .frame(width: 0.75, height: controlHeight - 8)

            Menu {
                ForEach(presets, id: \.self) { preset in
                    Button {
                        onSelectZoom(preset)
                    } label: {
                        HStack {
                            Text("\(preset)%")
                            if zoomPercent == preset {
                                Image(systemName: "checkmark")
                            }
                        }
                    }
                }

                if let onFit {
                    Divider()
                    Button {
                        onFit()
                    } label: {
                        Label(
                            loc.text(es: "Ajustar a la ventana (⌘0)", en: "Fit to Window (⌘0)"),
                            systemImage: "arrow.up.left.and.arrow.down.right"
                        )
                    }
                }
            } label: {
                HStack(spacing: 3) {
                    Text("\(zoomPercent)%")
                        .font(.system(size: compact ? 10.5 : 11.5, weight: .medium).monospacedDigit())
                    Image(systemName: "chevron.down")
                        .font(.system(size: compact ? 7 : 8, weight: .semibold))
                        .foregroundStyle(.secondary)
                }
                .frame(minWidth: compact ? 44 : 52, minHeight: controlHeight, maxHeight: controlHeight)
                .padding(.horizontal, 4)
                .background(isMenuHovered ? PreviewRibbonPalette.controlHoverFill : .clear)
                .contentShape(Rectangle())
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
            .onHover { isMenuHovered = $0 }
            .help(loc.text(es: "Elegir nivel de zoom", en: "Choose zoom level"))

            Rectangle()
                .fill(PreviewRibbonPalette.controlStroke)
                .frame(width: 0.75, height: controlHeight - 8)

            Button(action: onZoomIn) {
                Image(systemName: "plus")
                    .font(.system(size: compact ? 10 : 11.5, weight: .semibold))
                    .frame(width: stepWidth, height: controlHeight)
                    .background(isInHovered && canZoomIn ? PreviewRibbonPalette.controlHoverFill : .clear)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(!canZoomIn)
            .opacity(canZoomIn ? 1.0 : 0.36)
            .onHover { isInHovered = $0 }
            .help(loc.text(es: "Acercar (⌘+)", en: "Zoom In (⌘+)"))
        }
        .background(
            RoundedRectangle(cornerRadius: PreviewRibbonPalette.cornerRadius, style: .continuous)
                .fill(PreviewRibbonPalette.controlFill)
        )
        .clipShape(RoundedRectangle(cornerRadius: PreviewRibbonPalette.cornerRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: PreviewRibbonPalette.cornerRadius, style: .continuous)
                .strokeBorder(PreviewRibbonPalette.controlStroke, lineWidth: 0.75)
        )
    }
}

// MARK: - Controles Unificados de Tipografía y Tamaño (Estilo Office)

/// Familias tipográficas unificadas disponibles en todos los visores y editores de Vista Rápida.
public enum PreviewFontFamily: String, CaseIterable, Identifiable, Sendable {
    case system = "System"
    case sfPro = "SF Pro"
    case helveticaNeue = "Helvetica Neue"
    case arial = "Arial"
    case georgia = "Georgia"
    case timesNewRoman = "Times New Roman"
    case verdana = "Verdana"
    case avenirNext = "Avenir Next"
    case palatino = "Palatino"
    case courierNew = "Courier New"
    case menlo = "Menlo"
    case sfMono = "SF Mono"

    public var id: String { rawValue }

    /// Nombre canónico de familia compatible con AppKit (`NSFont`) y OOXML.
    public var familyName: String { rawValue }

    @MainActor
    public var displayName: String {
        switch self {
        case .system:
            return LocalizationManager.shared.text(es: "Sistema", en: "System")
        default:
            return rawValue
        }
    }

    public var isMonospaced: Bool {
        switch self {
        case .courierNew, .menlo, .sfMono:
            return true
        default:
            return false
        }
    }

    public func swiftUIFont(size: CGFloat, weight: Font.Weight = .regular) -> Font {
        switch self {
        case .system, .sfPro:
            return .system(size: size, weight: weight, design: .default)
        case .sfMono:
            return .system(size: size, weight: weight, design: .monospaced)
        default:
            return .custom(rawValue, size: size).weight(weight)
        }
    }

    public func nsFont(size: CGFloat, weight: NSFont.Weight = .regular) -> NSFont {
        switch self {
        case .system, .sfPro:
            return NSFont.systemFont(ofSize: size, weight: weight)
        case .sfMono:
            return NSFont.monospacedSystemFont(ofSize: size, weight: weight)
        default:
            let traits: NSFontTraitMask = weight.rawValue >= NSFont.Weight.semibold.rawValue ? .boldFontMask : []
            let fontWeight = weight.rawValue >= NSFont.Weight.semibold.rawValue ? 9 : 5
            if let resolved = NSFontManager.shared.font(withFamily: rawValue, traits: traits, weight: fontWeight, size: size) {
                return resolved
            }
            return NSFont(name: rawValue, size: size) ?? NSFont.systemFont(ofSize: size, weight: weight)
        }
    }

    public static func matching(familyName: String) -> PreviewFontFamily {
        let normalized = familyName.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if normalized.isEmpty || normalized == "system" || normalized == "sistema" || normalized.hasPrefix(".applesystem") {
            return .system
        }
        return allCases.first { $0.rawValue.lowercased() == normalized } ?? .system
    }
}

/// Grupo unificado estilo Microsoft Office para seleccionar familia tipográfica, tamaño de fuente (`8–64 pt`)
/// y botones rápidos `A-` / `A+`.
public struct PreviewFontControls: View {
    public static let standardSizes: [Double] = [8, 9, 10, 11, 12, 13, 14, 16, 18, 20, 24, 28, 36, 48, 64]

    public let selectedFamily: PreviewFontFamily?
    public let customFamilyDisplayName: String?
    public let fontSize: Double
    public let availableFamilies: [PreviewFontFamily]
    public let availableSizes: [Double]
    public let minSize: Double
    public let maxSize: Double
    public let disabled: Bool
    public let accentColor: Color
    public let onSelectFamily: ((PreviewFontFamily) -> Void)?
    public let onSelectSize: (Double) -> Void
    public let onDecreaseSize: () -> Void
    public let onIncreaseSize: () -> Void

    @ViewState private var isFamilyHovered: Bool = false
    @ViewState private var isSizeHovered: Bool = false

    private var loc: LocalizationManager { LocalizationManager.shared }

    public init(
        selectedFamily: PreviewFontFamily? = nil,
        fontSize: Double,
        availableFamilies: [PreviewFontFamily] = PreviewFontFamily.allCases,
        availableSizes: [Double] = PreviewFontControls.standardSizes,
        minSize: Double = 8,
        maxSize: Double = 72,
        disabled: Bool = false,
        accentColor: Color = PreviewRibbonPalette.unifiedEditAccent,
        onSelectFamily: ((PreviewFontFamily) -> Void)? = nil,
        onSelectSize: @escaping (Double) -> Void,
        onDecreaseSize: (() -> Void)? = nil,
        onIncreaseSize: (() -> Void)? = nil
    ) {
        self.selectedFamily = selectedFamily
        self.customFamilyDisplayName = nil
        self.fontSize = fontSize
        self.availableFamilies = availableFamilies
        self.availableSizes = availableSizes
        self.minSize = minSize
        self.maxSize = maxSize
        self.disabled = disabled
        self.accentColor = PreviewRibbonPalette.unifiedEditAccent
        self.onSelectFamily = onSelectFamily
        self.onSelectSize = onSelectSize
        self.onDecreaseSize = onDecreaseSize ?? {
            onSelectSize(Self.previousSize(from: fontSize, in: availableSizes, minSize: minSize))
        }
        self.onIncreaseSize = onIncreaseSize ?? {
            onSelectSize(Self.nextSize(from: fontSize, in: availableSizes, maxSize: maxSize))
        }
    }

    public init(
        selectedFamilyName: String,
        fontSize: Double,
        availableFamilies: [PreviewFontFamily] = PreviewFontFamily.allCases,
        availableSizes: [Double] = PreviewFontControls.standardSizes,
        minSize: Double = 8,
        maxSize: Double = 72,
        disabled: Bool = false,
        accentColor: Color = PreviewRibbonPalette.unifiedEditAccent,
        onSelectFamilyName: @escaping (String) -> Void,
        onSelectSize: @escaping (Double) -> Void,
        onDecreaseSize: (() -> Void)? = nil,
        onIncreaseSize: (() -> Void)? = nil
    ) {
        let matched = PreviewFontFamily.matching(familyName: selectedFamilyName)
        self.selectedFamily = matched
        let trimmed = selectedFamilyName.trimmingCharacters(in: .whitespacesAndNewlines)
        self.customFamilyDisplayName = trimmed.isEmpty ? nil : trimmed
        self.fontSize = fontSize
        self.availableFamilies = availableFamilies
        self.availableSizes = availableSizes
        self.minSize = minSize
        self.maxSize = maxSize
        self.disabled = disabled
        self.accentColor = PreviewRibbonPalette.unifiedEditAccent
        self.onSelectFamily = { family in
            onSelectFamilyName(family.familyName)
        }
        self.onSelectSize = onSelectSize
        self.onDecreaseSize = onDecreaseSize ?? {
            onSelectSize(Self.previousSize(from: fontSize, in: availableSizes, minSize: minSize))
        }
        self.onIncreaseSize = onIncreaseSize ?? {
            onSelectSize(Self.nextSize(from: fontSize, in: availableSizes, maxSize: maxSize))
        }
    }

    public static func previousSize(
        from current: Double,
        in sizes: [Double] = standardSizes,
        minSize: Double = 8
    ) -> Double {
        let sorted = sizes.sorted()
        if let prev = sorted.last(where: { $0 < current - 0.1 }) {
            return max(minSize, prev)
        }
        return max(minSize, current - 1)
    }

    public static func nextSize(
        from current: Double,
        in sizes: [Double] = standardSizes,
        maxSize: Double = 72
    ) -> Double {
        let sorted = sizes.sorted()
        if let next = sorted.first(where: { $0 > current + 0.1 }) {
            return min(maxSize, next)
        }
        return min(maxSize, current + 1)
    }

    private var activeFamilyLabel: String {
        if let selectedFamily {
            if selectedFamily == .system, let custom = customFamilyDisplayName,
               custom.lowercased() != "system", custom.lowercased() != "sistema" {
                return custom
            }
            return selectedFamily.displayName
        }
        return customFamilyDisplayName ?? PreviewFontFamily.system.displayName
    }

    public var body: some View {
        HStack(spacing: PreviewRibbonPalette.groupSpacing) {
            if let onSelectFamily, selectedFamily != nil {
                Menu {
                    ForEach(availableFamilies) { family in
                        Button {
                            onSelectFamily(family)
                        } label: {
                            HStack {
                                Text(family.displayName)
                                if selectedFamily == family {
                                    Image(systemName: "checkmark")
                                }
                            }
                        }
                    }
                } label: {
                    HStack(spacing: 4) {
                        Text(activeFamilyLabel)
                            .font(.system(size: PreviewRibbonPalette.labelFontSize, weight: .medium))
                            .lineLimit(1)
                            .truncationMode(.tail)
                        Spacer(minLength: 2)
                        Image(systemName: "chevron.down")
                            .font(.system(size: 8.5, weight: .semibold))
                            .foregroundStyle(.secondary)
                    }
                    .padding(.horizontal, 8)
                    .frame(width: 122, height: PreviewRibbonPalette.controlHeight)
                    .background(
                        RoundedRectangle(cornerRadius: PreviewRibbonPalette.cornerRadius, style: .continuous)
                            .fill(isFamilyHovered && !disabled ? PreviewRibbonPalette.controlHoverFill : PreviewRibbonPalette.controlFill)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: PreviewRibbonPalette.cornerRadius, style: .continuous)
                            .strokeBorder(PreviewRibbonPalette.controlStroke, lineWidth: 0.75)
                    )
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .fixedSize()
                .disabled(disabled)
                .opacity(disabled ? 0.42 : 1.0)
                .onHover { isFamilyHovered = $0 }
                .help(loc.text(es: "Familia de fuente", en: "Font family"))
            }

            Menu {
                ForEach(availableSizes, id: \.self) { size in
                    Button {
                        onSelectSize(size)
                    } label: {
                        HStack {
                            Text("\(Int(size.rounded())) pt")
                            if abs(fontSize - size) < 0.4 {
                                Image(systemName: "checkmark")
                            }
                        }
                    }
                }
            } label: {
                HStack(spacing: 3) {
                    Text("\(Int(fontSize.rounded())) pt")
                        .font(.system(size: PreviewRibbonPalette.labelFontSize, weight: .medium).monospacedDigit())
                        .lineLimit(1)
                    Image(systemName: "chevron.down")
                        .font(.system(size: 8, weight: .semibold))
                        .foregroundStyle(.secondary)
                }
                .padding(.horizontal, 7)
                .frame(minWidth: 58, minHeight: PreviewRibbonPalette.controlHeight, maxHeight: PreviewRibbonPalette.controlHeight)
                .background(
                    RoundedRectangle(cornerRadius: PreviewRibbonPalette.cornerRadius, style: .continuous)
                        .fill(isSizeHovered && !disabled ? PreviewRibbonPalette.controlHoverFill : PreviewRibbonPalette.controlFill)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: PreviewRibbonPalette.cornerRadius, style: .continuous)
                        .strokeBorder(PreviewRibbonPalette.controlStroke, lineWidth: 0.75)
                )
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
            .disabled(disabled)
            .opacity(disabled ? 0.42 : 1.0)
            .onHover { isSizeHovered = $0 }
            .help(loc.text(es: "Tamaño de fuente", en: "Font size"))

            PreviewRibbonIconButton(
                "textformat.size.smaller",
                accentColor: accentColor,
                help: loc.text(es: "Reducir tamaño de fuente (A-)", en: "Decrease font size (A-)"),
                disabled: disabled || fontSize <= minSize,
                action: onDecreaseSize
            )

            PreviewRibbonIconButton(
                "textformat.size.larger",
                accentColor: accentColor,
                help: loc.text(es: "Aumentar tamaño de fuente (A+)", en: "Increase font size (A+)"),
                disabled: disabled || fontSize >= maxSize,
                action: onIncreaseSize
            )
        }
    }
}

// MARK: - Controles Atómicos de la Cinta (Divider, Icon, Toggle, Pill, Menu)

/// Separador vertical fino para agrupar secciones dentro de la cinta.
public struct PreviewRibbonDivider: View {
    public let height: CGFloat

    public init(height: CGFloat = 16) {
        self.height = height
    }

    public var body: some View {
        Rectangle()
            .fill(PreviewRibbonPalette.hairlineBorder)
            .frame(width: 1, height: height)
            .padding(.horizontal, 2)
    }
}

/// Botón cuadrado de icono (`28 × 26 pt`) con hover suave, estado activo y punto indicador opcional.
public struct PreviewRibbonIconButton: View {
    public let systemName: String
    public let active: Bool
    public let accentColor: Color
    public let badgeDot: Color?
    public let help: String
    public let disabled: Bool
    public let action: () -> Void

    @ViewState private var isHovered: Bool = false

    public init(
        _ systemName: String,
        active: Bool = false,
        accentColor: Color = PreviewRibbonPalette.unifiedEditAccent,
        badgeDot: Color? = nil,
        help: String,
        disabled: Bool = false,
        action: @escaping () -> Void
    ) {
        self.systemName = systemName
        self.active = active
        self.accentColor = PreviewRibbonPalette.unifiedEditAccent
        self.badgeDot = badgeDot
        self.help = help
        self.disabled = disabled
        self.action = action
    }

    public var body: some View {
        Button(action: action) {
            ZStack(alignment: .topTrailing) {
                Image(systemName: systemName)
                    .font(.system(size: PreviewRibbonPalette.iconSize, weight: active ? .semibold : .medium))
                    .frame(width: PreviewRibbonPalette.iconButtonWidth, height: PreviewRibbonPalette.controlHeight)

                if let badgeDot {
                    Circle()
                        .fill(badgeDot)
                        .frame(width: 5.5, height: 5.5)
                        .offset(x: -4, y: 4)
                }
            }
        }
        .buttonStyle(
            PreviewRibbonButtonStyle(
                variant: active ? .active : .standard,
                accentColor: PreviewRibbonPalette.unifiedEditAccent,
                isHovered: isHovered && !disabled
            )
        )
        .disabled(disabled)
        .opacity(disabled ? 0.42 : 1.0)
        .onHover { isHovered = $0 }
        .help(help)
    }
}

/// Botón alternable (estado ON/OFF) que admite tanto icono SF Symbol (+ texto opcional) como caracteres de formato (`B`, `I`, `U`, `S`).
public struct PreviewRibbonToggleButton: View {
    private enum ContentKind {
        case symbol(name: String, title: String?)
        case character(text: String, bold: Bool, italic: Bool, underline: Bool, strikethrough: Bool)
    }

    private let content: ContentKind
    public let isOn: Bool
    public let accentColor: Color
    public let help: String
    public let disabled: Bool
    public let action: () -> Void

    @ViewState private var isHovered: Bool = false

    public init(
        _ systemName: String,
        title: String? = nil,
        isOn: Bool,
        accentColor: Color = PreviewRibbonPalette.unifiedEditAccent,
        help: String,
        disabled: Bool = false,
        action: @escaping () -> Void
    ) {
        self.content = .symbol(name: systemName, title: title)
        self.isOn = isOn
        self.accentColor = PreviewRibbonPalette.unifiedEditAccent
        self.help = help
        self.disabled = disabled
        self.action = action
    }

    public init(
        _ systemName: String,
        title: String? = nil,
        isOn: Binding<Bool>,
        accentColor: Color = PreviewRibbonPalette.unifiedEditAccent,
        help: String,
        disabled: Bool = false
    ) {
        self.content = .symbol(name: systemName, title: title)
        self.isOn = isOn.wrappedValue
        self.accentColor = PreviewRibbonPalette.unifiedEditAccent
        self.help = help
        self.disabled = disabled
        self.action = { isOn.wrappedValue.toggle() }
    }

    public init(
        character: String,
        bold: Bool = false,
        italic: Bool = false,
        underline: Bool = false,
        strikethrough: Bool = false,
        isOn: Bool,
        accentColor: Color = PreviewRibbonPalette.unifiedEditAccent,
        help: String,
        disabled: Bool = false,
        action: @escaping () -> Void
    ) {
        self.content = .character(
            text: character,
            bold: bold,
            italic: italic,
            underline: underline,
            strikethrough: strikethrough
        )
        self.isOn = isOn
        self.accentColor = PreviewRibbonPalette.unifiedEditAccent
        self.help = help
        self.disabled = disabled
        self.action = action
    }

    public var body: some View {
        Button(action: action) {
            switch content {
            case let .symbol(name, title):
                if let title, !title.isEmpty {
                    HStack(spacing: 5) {
                        Image(systemName: name)
                            .font(.system(size: PreviewRibbonPalette.iconSize - 0.5, weight: isOn ? .semibold : .medium))
                        Text(title)
                            .font(.system(size: PreviewRibbonPalette.labelFontSize, weight: isOn ? .semibold : .medium))
                            .lineLimit(1)
                    }
                    .padding(.horizontal, 8)
                } else {
                    Image(systemName: name)
                        .font(.system(size: PreviewRibbonPalette.iconSize, weight: isOn ? .semibold : .medium))
                        .frame(width: PreviewRibbonPalette.iconButtonWidth, height: PreviewRibbonPalette.controlHeight)
                }
            case let .character(text, bold, italic, underline, strikethrough):
                Text(text)
                    .font(
                        .system(
                            size: PreviewRibbonPalette.iconSize,
                            weight: bold ? .bold : .semibold,
                            design: italic ? .serif : .default
                        )
                    )
                    .italic(italic)
                    .underline(underline)
                    .strikethrough(strikethrough)
                    .frame(width: PreviewRibbonPalette.iconButtonWidth, height: PreviewRibbonPalette.controlHeight)
            }
        }
        .buttonStyle(
            PreviewRibbonButtonStyle(
                variant: isOn ? .active : .standard,
                accentColor: PreviewRibbonPalette.unifiedEditAccent,
                isHovered: isHovered && !disabled
            )
        )
        .disabled(disabled)
        .opacity(disabled ? 0.42 : 1.0)
        .onHover { isHovered = $0 }
        .help(help)
    }
}

/// Botón tipo píldora con icono opcional + texto corto para acciones claras en la cinta.
public struct PreviewRibbonPillButton: View {
    public let title: String
    public let systemName: String?
    public let variant: PreviewRibbonButtonVariant
    public let accentColor: Color
    public let badgeDot: Color?
    public let help: String
    public let disabled: Bool
    public let action: () -> Void

    @ViewState private var isHovered: Bool = false

    public init(
        _ title: String,
        systemName: String? = nil,
        variant: PreviewRibbonButtonVariant = .standard,
        accentColor: Color = PreviewRibbonPalette.unifiedEditAccent,
        badgeDot: Color? = nil,
        help: String = "",
        disabled: Bool = false,
        action: @escaping () -> Void
    ) {
        self.title = title
        self.systemName = systemName
        self.variant = variant
        self.accentColor = PreviewRibbonPalette.unifiedEditAccent
        self.badgeDot = badgeDot
        self.help = help
        self.disabled = disabled
        self.action = action
    }

    public var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                if let systemName, !systemName.isEmpty {
                    Image(systemName: systemName)
                        .font(.system(size: PreviewRibbonPalette.iconSize - 0.5, weight: variant == .prominent ? .semibold : .medium))
                }
                Text(title)
                    .font(.system(size: PreviewRibbonPalette.labelFontSize, weight: variant == .prominent || variant == .active ? .semibold : .medium))
                    .lineLimit(1)
                if let badgeDot {
                    Circle()
                        .fill(badgeDot)
                        .frame(width: 6, height: 6)
                }
            }
            .padding(.horizontal, 9)
        }
        .buttonStyle(
            PreviewRibbonButtonStyle(
                variant: variant,
                accentColor: PreviewRibbonPalette.unifiedEditAccent,
                isHovered: isHovered && !disabled
            )
        )
        .disabled(disabled)
        .opacity(disabled ? 0.42 : 1.0)
        .onHover { isHovered = $0 }
        .help(help.isEmpty ? title : help)
    }
}

/// Etiqueta estándar interna utilizada por el inicializador abreviado de `PreviewRibbonMenu`.
public struct PreviewRibbonDefaultMenuLabel: View {
    public let title: String?
    public let systemName: String?
    public let active: Bool

    public init(title: String? = nil, systemName: String? = nil, active: Bool = false) {
        self.title = title
        self.systemName = systemName
        self.active = active
    }

    public var body: some View {
        HStack(spacing: 4) {
            if let systemName, !systemName.isEmpty {
                Image(systemName: systemName)
                    .font(.system(size: PreviewRibbonPalette.iconSize - 0.5, weight: active ? .semibold : .medium))
            }
            if let title, !title.isEmpty {
                Text(title)
                    .font(.system(size: PreviewRibbonPalette.labelFontSize, weight: active ? .semibold : .medium))
                    .lineLimit(1)
            }
            Image(systemName: "chevron.down")
                .font(.system(size: 8.5, weight: .semibold))
                .foregroundStyle(active ? .primary : .secondary)
        }
        .padding(.horizontal, title == nil ? 7 : 9)
    }
}

/// Menú desplegable unificado con el mismo alto (`26 pt`), borde y respuesta al cursor que el resto de la cinta.
public struct PreviewRibbonMenu<LabelContent: View, MenuContent: View>: View {
    public let active: Bool
    public let accentColor: Color
    public let help: String
    public let disabled: Bool
    private let labelContent: LabelContent
    private let menuContent: MenuContent

    @ViewState private var isHovered: Bool = false

    public init(
        active: Bool = false,
        accentColor: Color = PreviewRibbonPalette.unifiedEditAccent,
        help: String = "",
        disabled: Bool = false,
        @ViewBuilder label: () -> LabelContent,
        @ViewBuilder content: () -> MenuContent
    ) {
        self.active = active
        self.accentColor = PreviewRibbonPalette.unifiedEditAccent
        self.help = help
        self.disabled = disabled
        self.labelContent = label()
        self.menuContent = content()
    }

    public var body: some View {
        Menu {
            menuContent
        } label: {
            labelContent
                .foregroundStyle(active ? PreviewRibbonPalette.unifiedEditAccent : .primary)
                .frame(height: PreviewRibbonPalette.controlHeight)
                .background(
                    RoundedRectangle(cornerRadius: PreviewRibbonPalette.cornerRadius, style: .continuous)
                        .fill(
                            active
                                ? PreviewRibbonPalette.activeFill(accent: PreviewRibbonPalette.unifiedEditAccent, hovered: isHovered && !disabled)
                                : (isHovered && !disabled ? PreviewRibbonPalette.controlHoverFill : PreviewRibbonPalette.controlFill)
                        )
                )
                .overlay(
                    RoundedRectangle(cornerRadius: PreviewRibbonPalette.cornerRadius, style: .continuous)
                        .strokeBorder(
                            active ? PreviewRibbonPalette.activeStroke(accent: PreviewRibbonPalette.unifiedEditAccent) : PreviewRibbonPalette.controlStroke,
                            lineWidth: 0.75
                        )
                )
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .disabled(disabled)
        .opacity(disabled ? 0.42 : 1.0)
        .onHover { isHovered = $0 }
        .help(help)
    }
}

public extension PreviewRibbonMenu where LabelContent == PreviewRibbonDefaultMenuLabel {
    init(
        _ title: String? = nil,
        systemName: String? = nil,
        active: Bool = false,
        accentColor: Color = PreviewRibbonPalette.unifiedEditAccent,
        help: String = "",
        disabled: Bool = false,
        @ViewBuilder content: () -> MenuContent
    ) {
        self.active = active
        self.accentColor = PreviewRibbonPalette.unifiedEditAccent
        self.help = help
        self.disabled = disabled
        self.labelContent = PreviewRibbonDefaultMenuLabel(title: title, systemName: systemName, active: active)
        self.menuContent = content()
    }
}

// MARK: - Selector Compacto de Color con Paleta de Muestras (Texto / Resaltado / Relleno)

/// Muestra de color curada con nombre bilingüe, código hexadecimal RGB y conversión lista para SwiftUI/AppKit.
public struct PreviewColorSwatch: Identifiable, Sendable, Equatable {
    public let id: String
    public let nameES: String
    public let nameEN: String
    public let hex: String
    public let alpha: Double

    public init(
        id: String? = nil,
        nameES: String,
        nameEN: String,
        hex: String,
        alpha: Double = 1.0
    ) {
        let normalizedHex = hex.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "#", with: "")
            .uppercased()
        self.id = id ?? "\(normalizedHex)-\(Int((alpha * 100).rounded()))"
        self.nameES = nameES
        self.nameEN = nameEN
        self.hex = normalizedHex
        self.alpha = alpha
    }

    @MainActor
    public var localizedName: String {
        LocalizationManager.shared.text(es: nameES, en: nameEN)
    }

    public var nsColor: NSColor {
        let base = OfficeColorCodec.nsColor(fromHex: hex) ?? .labelColor
        return alpha < 0.999 ? base.withAlphaComponent(alpha) : base
    }

    public var color: Color {
        Color(nsColor: nsColor)
    }

    /// Paleta curada de 16 colores para texto, bordes y trazos.
    public static let textPalette: [PreviewColorSwatch] = [
        PreviewColorSwatch(nameES: "Negro", nameEN: "Black", hex: "18181B"),
        PreviewColorSwatch(nameES: "Grafito", nameEN: "Charcoal", hex: "3F3F46"),
        PreviewColorSwatch(nameES: "Gris medio", nameEN: "Slate Gray", hex: "71717A"),
        PreviewColorSwatch(nameES: "Blanco", nameEN: "White", hex: "FFFFFF"),
        PreviewColorSwatch(nameES: "Azul marino", nameEN: "Navy", hex: "1E3A8A"),
        PreviewColorSwatch(nameES: "Azul", nameEN: "Blue", hex: "1D4ED8"),
        PreviewColorSwatch(nameES: "Celeste", nameEN: "Sky Blue", hex: "0284C7"),
        PreviewColorSwatch(nameES: "Verde azulado", nameEN: "Teal", hex: "0F766E"),
        PreviewColorSwatch(nameES: "Verde", nameEN: "Green", hex: "15803D"),
        PreviewColorSwatch(nameES: "Oliva", nameEN: "Olive", hex: "65A30D"),
        PreviewColorSwatch(nameES: "Ámbar", nameEN: "Amber", hex: "D97706"),
        PreviewColorSwatch(nameES: "Naranja", nameEN: "Orange", hex: "EA580C"),
        PreviewColorSwatch(nameES: "Rojo", nameEN: "Red", hex: "DC2626"),
        PreviewColorSwatch(nameES: "Carmesí", nameEN: "Crimson", hex: "BE123C"),
        PreviewColorSwatch(nameES: "Violeta", nameEN: "Purple", hex: "7E22CE"),
        PreviewColorSwatch(nameES: "Marrón", nameEN: "Brown", hex: "78350F")
    ]

    /// Paleta translúcida ideal para resaltador de texto (`highlighter`).
    public static let highlightPalette: [PreviewColorSwatch] = [
        PreviewColorSwatch(nameES: "Amarillo", nameEN: "Yellow", hex: "FACC15", alpha: 0.45),
        PreviewColorSwatch(nameES: "Lima", nameEN: "Lime", hex: "84CC16", alpha: 0.35),
        PreviewColorSwatch(nameES: "Menta", nameEN: "Mint", hex: "34D399", alpha: 0.35),
        PreviewColorSwatch(nameES: "Cian", nameEN: "Cyan", hex: "22D3EE", alpha: 0.35),
        PreviewColorSwatch(nameES: "Celeste", nameEN: "Sky", hex: "60A5FA", alpha: 0.35),
        PreviewColorSwatch(nameES: "Lavanda", nameEN: "Lavender", hex: "C084FC", alpha: 0.35),
        PreviewColorSwatch(nameES: "Rosa", nameEN: "Pink", hex: "F472B6", alpha: 0.35),
        PreviewColorSwatch(nameES: "Durazno", nameEN: "Peach", hex: "FB923C", alpha: 0.35)
    ]

    /// Paleta suave para rellenos de celdas, encabezados y fondos de cuadros.
    public static let fillPalette: [PreviewColorSwatch] = [
        PreviewColorSwatch(nameES: "Gris suave", nameEN: "Soft Gray", hex: "F1F5F9"),
        PreviewColorSwatch(nameES: "Arena", nameEN: "Warm Sand", hex: "FEF3C7"),
        PreviewColorSwatch(nameES: "Amarillo pastel", nameEN: "Pastel Yellow", hex: "FEF9C3"),
        PreviewColorSwatch(nameES: "Verde pastel", nameEN: "Pastel Green", hex: "DCFCE7"),
        PreviewColorSwatch(nameES: "Celeste pastel", nameEN: "Pastel Sky", hex: "E0F2FE"),
        PreviewColorSwatch(nameES: "Azul pastel", nameEN: "Pastel Blue", hex: "DBEAFE"),
        PreviewColorSwatch(nameES: "Violeta pastel", nameEN: "Pastel Purple", hex: "F3E8FF"),
        PreviewColorSwatch(nameES: "Rosa pastel", nameEN: "Pastel Pink", hex: "FCE7F3"),
        PreviewColorSwatch(nameES: "Coral pastel", nameEN: "Pastel Coral", hex: "FEE2E2"),
        PreviewColorSwatch(nameES: "Naranja pastel", nameEN: "Pastel Orange", hex: "FFEDD5"),
        PreviewColorSwatch(nameES: "Azul intenso", nameEN: "Accent Blue", hex: "1D4ED8"),
        PreviewColorSwatch(nameES: "Verde intenso", nameEN: "Accent Green", hex: "15803D")
    ]
}

/// Selector compacto estilo Office con icono + barra indicadora de color + popover de muestras y selector personalizado.
public struct PreviewRibbonColorPicker: View {
    public let systemName: String
    public let selectedHex: String?
    public let indicatorColor: Color?
    public let swatches: [PreviewColorSwatch]
    public let allowNone: Bool
    public let noneTitle: String?
    public let allowCustomColor: Bool
    public let help: String
    public let disabled: Bool
    public let onSelect: (PreviewColorSwatch) -> Void
    public let onSelectCustomColor: ((NSColor, String) -> Void)?
    public let onClear: (() -> Void)?

    @ViewState private var isPresented: Bool = false
    @ViewState private var isHovered: Bool = false
    @ViewState private var customSwiftUIColor: Color = PreviewRibbonPalette.unifiedEditAccent

    private var loc: LocalizationManager { LocalizationManager.shared }

    public init(
        systemName: String = "textformat",
        selectedHex: String? = nil,
        indicatorColor: Color? = nil,
        swatches: [PreviewColorSwatch] = PreviewColorSwatch.textPalette,
        allowNone: Bool = false,
        noneTitle: String? = nil,
        allowCustomColor: Bool = true,
        help: String,
        disabled: Bool = false,
        onSelect: @escaping (PreviewColorSwatch) -> Void,
        onSelectCustomColor: ((NSColor, String) -> Void)? = nil,
        onClear: (() -> Void)? = nil
    ) {
        self.systemName = systemName
        self.selectedHex = selectedHex
        self.indicatorColor = indicatorColor
        self.swatches = swatches
        self.allowNone = allowNone
        self.noneTitle = noneTitle
        self.allowCustomColor = allowCustomColor
        self.help = help
        self.disabled = disabled
        self.onSelect = onSelect
        self.onSelectCustomColor = onSelectCustomColor
        self.onClear = onClear
    }

    private var normalizedSelectedHex: String? {
        guard let selectedHex else { return nil }
        let clean = selectedHex.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "#", with: "")
            .uppercased()
        return clean.isEmpty ? nil : clean
    }

    private var resolvedIndicatorColor: Color {
        if let indicatorColor { return indicatorColor }
        if let hex = normalizedSelectedHex, let c = OfficeColorCodec.swiftUIColor(fromHex: hex) {
            return c
        }
        return Color.primary.opacity(0.65)
    }

    public var body: some View {
        Button {
            if let hex = normalizedSelectedHex, let c = OfficeColorCodec.swiftUIColor(fromHex: hex) {
                customSwiftUIColor = c
            }
            isPresented.toggle()
        } label: {
            HStack(spacing: 3) {
                VStack(spacing: 1.5) {
                    Image(systemName: systemName)
                        .font(.system(size: PreviewRibbonPalette.iconSize - 1, weight: .semibold))
                    RoundedRectangle(cornerRadius: 1, style: .continuous)
                        .fill(resolvedIndicatorColor)
                        .frame(width: 14, height: 2.5)
                        .overlay(
                            RoundedRectangle(cornerRadius: 1, style: .continuous)
                                .stroke(Color.primary.opacity(0.18), lineWidth: 0.4)
                        )
                }
                Image(systemName: "chevron.down")
                    .font(.system(size: 8, weight: .semibold))
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 6)
        }
        .buttonStyle(
            PreviewRibbonButtonStyle(
                variant: isPresented ? .active : .standard,
                accentColor: PreviewRibbonPalette.unifiedEditAccent,
                isHovered: isHovered && !disabled
            )
        )
        .disabled(disabled)
        .opacity(disabled ? 0.42 : 1.0)
        .onHover { isHovered = $0 }
        .help(help)
        .popover(isPresented: $isPresented, arrowEdge: .bottom) {
            colorPopoverContent
        }
    }

    private var colorPopoverContent: some View {
        let columns = Array(repeating: GridItem(.fixed(22), spacing: 6), count: 4)
        return VStack(alignment: .leading, spacing: 10) {
            Text(help)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.secondary)

            if allowNone, let onClear {
                Button {
                    onClear()
                    isPresented = false
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "nosign")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(.secondary)
                        Text(noneTitle ?? loc.text(es: "Sin color / Automático", en: "No Color / Automatic"))
                            .font(.system(size: 11.5, weight: .medium))
                        Spacer()
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
                    .background(
                        RoundedRectangle(cornerRadius: 5, style: .continuous)
                            .fill(PreviewRibbonPalette.controlFill)
                    )
                }
                .buttonStyle(.plain)
            }

            LazyVGrid(columns: columns, spacing: 6) {
                ForEach(swatches) { swatch in
                    let isSelected = normalizedSelectedHex == swatch.hex
                    Button {
                        onSelect(swatch)
                        isPresented = false
                    } label: {
                        ZStack {
                            RoundedRectangle(cornerRadius: 5, style: .continuous)
                                .fill(swatch.color)
                                .frame(width: 22, height: 22)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                                        .strokeBorder(
                                            isSelected ? PreviewRibbonPalette.unifiedEditAccent : Color.primary.opacity(0.22),
                                            lineWidth: isSelected ? 2 : 0.75
                                        )
                                )
                            if isSelected {
                                Image(systemName: "checkmark")
                                    .font(.system(size: 9.5, weight: .bold))
                                    .foregroundStyle(swatch.hex == "FFFFFF" ? Color.black : Color.white)
                                    .shadow(color: .black.opacity(0.35), radius: 1)
                            }
                        }
                    }
                    .buttonStyle(.plain)
                    .help(swatch.localizedName)
                }
            }

            if allowCustomColor, let onSelectCustomColor {
                Divider()
                HStack(spacing: 8) {
                    ColorPicker(
                        loc.text(es: "Personalizado…", en: "Custom…"),
                        selection: $customSwiftUIColor,
                        supportsOpacity: false
                    )
                    .font(.system(size: 11.5, weight: .medium))

                    Button(loc.text(es: "Aplicar", en: "Apply")) {
                        let nsCol = NSColor(customSwiftUIColor)
                        let hex = OfficeColorCodec.hexRGB(from: nsCol) ?? "18181B"
                        onSelectCustomColor(nsCol, hex)
                        isPresented = false
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.mini)
                }
            }
        }
        .padding(12)
        .frame(width: 196)
    }
}

// MARK: - Menú Categorizado «Herramientas / ⋯» (para exponer 20+ acciones sin ruido visual)

/// Menú compacto `Herramientas` / `⋯` diseñado para organizar decenas de acciones secundarias
/// mediante `Section`, `Menu` y `Divider` sin recargar la cinta principal.
public struct PreviewMoreToolsMenu<MenuContent: View>: View {
    public let title: String?
    public let systemName: String
    public let iconOnly: Bool
    public let help: String?
    public let disabled: Bool
    private let menuContent: MenuContent

    private var loc: LocalizationManager { LocalizationManager.shared }

    public init(
        title: String? = nil,
        systemName: String = "ellipsis.circle",
        iconOnly: Bool = false,
        help: String? = nil,
        disabled: Bool = false,
        @ViewBuilder content: () -> MenuContent
    ) {
        self.title = title
        self.systemName = systemName
        self.iconOnly = iconOnly
        self.help = help
        self.disabled = disabled
        self.menuContent = content()
    }

    public var body: some View {
        PreviewRibbonMenu(
            iconOnly ? nil : (title ?? loc.text(es: "Herramientas", en: "Tools")),
            systemName: systemName,
            help: help ?? loc.text(es: "Más herramientas y acciones", en: "More tools & actions"),
            disabled: disabled
        ) {
            menuContent
        }
    }
}

// MARK: - Campo de Búsqueda Compacto Integrado en la Cinta (26 pt)

/// Campo de búsqueda unificado (`26 pt` de alto) con contador de coincidencias, flechas anterior/siguiente y botón limpiar.
public struct PreviewRibbonSearchField: View {
    @Binding public var text: String
    public let placeholder: String?
    public let matchStatus: String?
    public let width: CGFloat
    public let onSubmit: (() -> Void)?
    public let onPrevious: (() -> Void)?
    public let onNext: (() -> Void)?
    public let onClear: (() -> Void)?

    private var loc: LocalizationManager { LocalizationManager.shared }

    public init(
        text: Binding<String>,
        placeholder: String? = nil,
        matchStatus: String? = nil,
        width: CGFloat = 150,
        onSubmit: (() -> Void)? = nil,
        onPrevious: (() -> Void)? = nil,
        onNext: (() -> Void)? = nil,
        onClear: (() -> Void)? = nil
    ) {
        self._text = text
        self.placeholder = placeholder
        self.matchStatus = matchStatus
        self.width = width
        self.onSubmit = onSubmit
        self.onPrevious = onPrevious
        self.onNext = onNext
        self.onClear = onClear
    }

    public var body: some View {
        HStack(spacing: 5) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: PreviewRibbonPalette.iconSize - 1, weight: .medium))
                .foregroundStyle(.secondary)

            TextField(
                placeholder ?? loc.text(es: "Buscar (⌘F)…", en: "Find (⌘F)…"),
                text: $text
            )
            .textFieldStyle(.plain)
            .font(.system(size: PreviewRibbonPalette.labelFontSize))
            .frame(width: width)
            .onSubmit {
                onSubmit?()
            }

            if let matchStatus, !matchStatus.isEmpty, !text.isEmpty {
                Text(matchStatus)
                    .font(.system(size: 10.5, weight: .medium).monospacedDigit())
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            if !text.isEmpty {
                if let onPrevious {
                    Button(action: onPrevious) {
                        Image(systemName: "chevron.up")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                    .help(loc.text(es: "Coincidencia anterior", en: "Previous match"))
                }

                if let onNext {
                    Button(action: onNext) {
                        Image(systemName: "chevron.down")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                    .help(loc.text(es: "Siguiente coincidencia", en: "Next match"))
                }

                Button {
                    text = ""
                    onClear?()
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 11.5))
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .help(loc.text(es: "Limpiar búsqueda", en: "Clear search"))
            }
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
    }
}
