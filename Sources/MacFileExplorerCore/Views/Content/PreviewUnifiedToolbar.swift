import AppKit
import CoreText
import Foundation
import SwiftUI

// MARK: - Paleta y Métricas de la Cinta Unificada de Vista Rápida (Microsoft Office + Google Drive)

/// Variantes visuales compartidas para los botones de la cinta unificada de vista previa.
public enum PreviewRibbonButtonVariant: Sendable, Equatable {
    case standard
    case prominent
    case active
    case subtle
    case destructive
}

/// Sistema visual unificado siempre claro/blanco (con soporte en tiempo real para estilos
/// **Microsoft Office** y **Google Drive / Docs**) compartido por los 8 visores y editores rápidos
/// (PDF, Imágenes, Word, Excel, PowerPoint, Markdown, JSON, CSV).
public enum PreviewRibbonPalette {
    public static let controlHeight: CGFloat = PreviewToolbarMetrics.controlHeight
    public static let compactControlHeight: CGFloat = 22
    public static let iconButtonWidth: CGFloat = PreviewToolbarMetrics.iconButtonWidth
    public static let iconSize: CGFloat = PreviewToolbarMetrics.iconSize
    public static let labelFontSize: CGFloat = PreviewToolbarMetrics.labelFontSize
    public static let cornerRadius: CGFloat = PreviewToolbarMetrics.cornerRadius

    public static let rowHorizontalPadding: CGFloat = 10
    public static let primaryRowVerticalPadding: CGFloat = 5
    public static let secondaryRowVerticalPadding: CGFloat = 4
    public static let itemSpacing: CGFloat = 5
    public static let groupSpacing: CGFloat = 4

    // MARK: Tokens Auténticos — Microsoft 365 Fluent White Ribbon

    /// Fondo perla exterior del Ribbon de Microsoft 365 (`#F3F2F1`).
    public static let officePearlSurface = Color(red: 0.953, green: 0.949, blue: 0.945)
    /// Tarjeta blanca elevada de comandos de Microsoft 365 (`#FFFFFF`).
    public static let officeCardSurface = Color.white
    /// Borde fino de tarjeta y divisores de Microsoft 365 (`#E1DFDD`).
    public static let officeBorder = Color(red: 0.882, green: 0.875, blue: 0.867)
    /// Borde de cajas de texto/desplegables estilo Office (`#C8C6C4`).
    public static let officeInputBorder = Color(red: 0.784, green: 0.776, blue: 0.769)
    /// Tinta oscura de alto contraste para iconos y textos en Office (`#201F1E`).
    public static let officeInk = Color(red: 0.125, green: 0.122, blue: 0.118)
    /// Tinta secundaria de Office (`#605E5C`).
    public static let officeSecondaryInk = Color(red: 0.376, green: 0.369, blue: 0.361)
    /// Azul primario clásico de Office (`#185ABD`).
    public static let officePrimaryBlue = Color(red: 0.094, green: 0.353, blue: 0.741)
    /// Relleno activo azul hielo de Office (`#D0E4FB`).
    public static let officeActiveFill = Color(red: 0.816, green: 0.894, blue: 0.984)
    /// Relleno hover suave de Office (`#F3F2F1`).
    public static let officeHoverFill = Color(red: 0.937, green: 0.933, blue: 0.929)
    /// Relleno pressed de Office (`#E8E6E4`).
    public static let officePressedFill = Color(red: 0.902, green: 0.898, blue: 0.890)

    // MARK: Tokens Auténticos — Google Workspace (Docs / Sheets / Slides)

    /// Fondo exterior blanco puro de Google Docs (`#FFFFFF`).
    public static let googleOuterSurface = Color.white
    /// Barra cápsula azul hielo icónica de Google Workspace (`#EDF2FA`).
    public static let googlePillSurface = Color(red: 0.929, green: 0.949, blue: 0.980)
    /// Borde sutil de la barra píldora de Google (`#DFE7F5`).
    public static let googleBorder = Color(red: 0.875, green: 0.906, blue: 0.961)
    /// Divisor vertical fino de Google (`#C7D0DD`).
    public static let googleDivider = Color(red: 0.780, green: 0.816, blue: 0.867)
    /// Tinta grafito Material Design de Google (`#444746`).
    public static let googleInk = Color(red: 0.267, green: 0.278, blue: 0.275)
    /// Tinta secundaria de Google (`#5F6368`).
    public static let googleSecondaryInk = Color(red: 0.373, green: 0.388, blue: 0.408)
    /// Azul primario Google Workspace (`#0B57D0`).
    public static let googlePrimaryBlue = Color(red: 0.043, green: 0.341, blue: 0.816)
    /// Relleno activo de píldora Google (`#D3E3FD`).
    public static let googleActiveFill = Color(red: 0.827, green: 0.890, blue: 0.992)
    /// Relleno hover suave dentro de la barra `#EDF2FA` (`#DDE5F3`).
    public static let googleHoverFill = Color(red: 0.867, green: 0.898, blue: 0.953)
    /// Relleno pressed en barra Google (`#D0DDF2`).
    public static let googlePressedFill = Color(red: 0.816, green: 0.867, blue: 0.949)

    // MARK: Superficies y Colores Retrocompatibles (siempre claros / blancos)

    public static var primaryRowBackground: Color { officeCardSurface }
    public static var secondaryRowBackground: Color { officePearlSurface }
    public static var footerBackground: Color { officePearlSurface }
    public static var hairlineBorder: Color { officeBorder }
    public static var controlFill: Color { Color.black.opacity(0.04) }
    public static var controlHoverFill: Color { officeHoverFill }
    public static var controlPressedFill: Color { officePressedFill }
    public static var controlStroke: Color { officeBorder }
    public static var dirtyIndicatorColor: Color { Color.orange }

    /// Color azul Office unificado de alto contraste que identifica los botones de edición en todos los visores.
    public static let unifiedEditAccent = Color(red: 0.12, green: 0.45, blue: 0.92)

    public static func activeFill(accent: Color = PreviewRibbonPalette.unifiedEditAccent, hovered: Bool = false) -> Color {
        accent.opacity(hovered ? 0.24 : 0.17)
    }

    public static func activeStroke(accent: Color = PreviewRibbonPalette.unifiedEditAccent) -> Color {
        accent.opacity(0.45)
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

    // MARK: Helpers Sensibles al Estilo Visual Activo (.microsoftOffice vs .googleDrive)

    public static func outerBackground(for style: OfficeRibbonVisualStyle) -> Color {
        switch style {
        case .microsoftOffice: return officePearlSurface
        case .googleDrive: return googleOuterSurface
        }
    }

    public static func cardBackground(for style: OfficeRibbonVisualStyle) -> Color {
        switch style {
        case .microsoftOffice: return officeCardSurface
        case .googleDrive: return googlePillSurface
        }
    }

    public static func cardBorder(for style: OfficeRibbonVisualStyle) -> Color {
        switch style {
        case .microsoftOffice: return officeBorder
        case .googleDrive: return googleBorder
        }
    }

    public static func cardCornerRadius(for style: OfficeRibbonVisualStyle) -> CGFloat {
        switch style {
        case .microsoftOffice: return 8
        case .googleDrive: return 18
        }
    }

    public static func controlCornerRadius(for style: OfficeRibbonVisualStyle) -> CGFloat {
        switch style {
        case .microsoftOffice: return 5
        case .googleDrive: return 13
        }
    }

    public static func inputCornerRadius(for style: OfficeRibbonVisualStyle) -> CGFloat {
        switch style {
        case .microsoftOffice: return 4
        case .googleDrive: return 8
        }
    }

    public static func primaryAccent(for style: OfficeRibbonVisualStyle) -> Color {
        switch style {
        case .microsoftOffice: return officePrimaryBlue
        case .googleDrive: return googlePrimaryBlue
        }
    }

    public static func inkColor(for style: OfficeRibbonVisualStyle) -> Color {
        switch style {
        case .microsoftOffice: return officeInk
        case .googleDrive: return googleInk
        }
    }

    public static func secondaryInkColor(for style: OfficeRibbonVisualStyle) -> Color {
        switch style {
        case .microsoftOffice: return officeSecondaryInk
        case .googleDrive: return googleSecondaryInk
        }
    }

    public static func dividerColor(for style: OfficeRibbonVisualStyle) -> Color {
        switch style {
        case .microsoftOffice: return officeBorder
        case .googleDrive: return googleDivider
        }
    }

    public static func activeFill(for style: OfficeRibbonVisualStyle, hovered: Bool = false) -> Color {
        switch style {
        case .microsoftOffice:
            return hovered ? Color(red: 0.745, green: 0.855, blue: 0.976) : officeActiveFill
        case .googleDrive:
            return hovered ? Color(red: 0.761, green: 0.851, blue: 0.988) : googleActiveFill
        }
    }

    public static func activeStroke(for style: OfficeRibbonVisualStyle) -> Color {
        switch style {
        case .microsoftOffice: return officePrimaryBlue.opacity(0.42)
        case .googleDrive: return googlePrimaryBlue.opacity(0.28)
        }
    }

    public static func controlFill(for style: OfficeRibbonVisualStyle, hovered: Bool, pressed: Bool) -> Color {
        switch style {
        case .microsoftOffice:
            if pressed { return officePressedFill }
            return hovered ? officeHoverFill : Color.black.opacity(0.025)
        case .googleDrive:
            if pressed { return googlePressedFill }
            return hovered ? googleHoverFill : Color.clear
        }
    }

    public static func controlStroke(for style: OfficeRibbonVisualStyle, hovered: Bool) -> Color {
        switch style {
        case .microsoftOffice:
            return hovered ? officeInputBorder : officeBorder.opacity(0.85)
        case .googleDrive:
            return hovered ? googleDivider.opacity(0.65) : Color.clear
        }
    }

    public static func inputBackground(for style: OfficeRibbonVisualStyle, hovered: Bool) -> Color {
        switch style {
        case .microsoftOffice:
            return hovered ? Color(red: 0.985, green: 0.985, blue: 0.985) : Color.white
        case .googleDrive:
            return hovered ? googleHoverFill : Color.white.opacity(0.72)
        }
    }

    public static func inputBorder(for style: OfficeRibbonVisualStyle, hovered: Bool) -> Color {
        switch style {
        case .microsoftOffice:
            return hovered ? officeSecondaryInk.opacity(0.55) : officeInputBorder
        case .googleDrive:
            return hovered ? googleDivider : googleBorder
        }
    }

    public static func footerBackground(for style: OfficeRibbonVisualStyle) -> Color {
        switch style {
        case .microsoftOffice: return officePearlSurface
        case .googleDrive: return googleOuterSurface
        }
    }

    public static func footerTopBorder(for style: OfficeRibbonVisualStyle) -> Color {
        switch style {
        case .microsoftOffice: return officeBorder
        case .googleDrive: return Color(red: 0.890, green: 0.890, blue: 0.890)
        }
    }
}

// MARK: - Estilo de Botón de la Cinta Unificada (Sensible a Office vs Google Drive)

/// Estilo interactivo con hover, estado activo, adaptación en vivo a `OfficePreferences.shared.ribbonVisualStyle`
/// y altura fija de `26 pt` sobre superficie clara de alto contraste.
public struct PreviewRibbonButtonStyle: ButtonStyle {
    public let variant: PreviewRibbonButtonVariant
    public let accentColor: Color
    public let isHovered: Bool
    public let height: CGFloat
    public let explicitStyle: OfficeRibbonVisualStyle?

    public init(
        variant: PreviewRibbonButtonVariant = .standard,
        accentColor: Color = PreviewRibbonPalette.unifiedEditAccent,
        isHovered: Bool = false,
        height: CGFloat = PreviewRibbonPalette.controlHeight,
        style: OfficeRibbonVisualStyle? = nil
    ) {
        self.variant = variant
        self.accentColor = accentColor
        self.isHovered = isHovered
        self.height = height
        self.explicitStyle = style
    }

    public func makeBody(configuration: Configuration) -> some View {
        let visualStyle = explicitStyle ?? OfficePreferences.shared.ribbonVisualStyle
        let primaryBlue = PreviewRibbonPalette.primaryAccent(for: visualStyle)
        let cornerRadius = PreviewRibbonPalette.controlCornerRadius(for: visualStyle)
        let isPressed = configuration.isPressed

        let fill: Color = {
            switch variant {
            case .prominent:
                if isPressed { return primaryBlue.opacity(0.82) }
                return isHovered ? primaryBlue.opacity(0.92) : primaryBlue
            case .active:
                if isPressed { return primaryBlue.opacity(0.28) }
                return PreviewRibbonPalette.activeFill(for: visualStyle, hovered: isHovered)
            case .standard:
                return PreviewRibbonPalette.controlFill(for: visualStyle, hovered: isHovered, pressed: isPressed)
            case .subtle:
                if isPressed {
                    return visualStyle == .googleDrive ? PreviewRibbonPalette.googlePressedFill : PreviewRibbonPalette.officePressedFill
                }
                if isHovered {
                    return visualStyle == .googleDrive ? PreviewRibbonPalette.googleHoverFill : PreviewRibbonPalette.officeHoverFill
                }
                return .clear
            case .destructive:
                if isPressed { return Color.red.opacity(0.24) }
                return isHovered ? Color.red.opacity(0.15) : Color.red.opacity(0.09)
            }
        }()

        let stroke: Color = {
            switch variant {
            case .prominent:
                return Color.white.opacity(0.14)
            case .active:
                return PreviewRibbonPalette.activeStroke(for: visualStyle)
            case .standard:
                return PreviewRibbonPalette.controlStroke(for: visualStyle, hovered: isHovered)
            case .subtle:
                return (isHovered && visualStyle == .microsoftOffice) ? PreviewRibbonPalette.officeBorder : .clear
            case .destructive:
                return Color.red.opacity(0.28)
            }
        }()

        let fg: Color = {
            switch variant {
            case .prominent: return .white
            case .active: return primaryBlue
            case .standard: return PreviewRibbonPalette.inkColor(for: visualStyle)
            case .subtle: return PreviewRibbonPalette.inkColor(for: visualStyle)
            case .destructive: return Color(red: 0.78, green: 0.14, blue: 0.14)
            }
        }()

        return configuration.label
            .foregroundStyle(fg)
            .frame(height: height)
            .background(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(fill)
            )
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(stroke, lineWidth: 0.75)
            )
            .contentShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
    }
}

// MARK: - Selector Rápido 1-Clic de Estilo Visual (Office ↔ Drive)

/// Píldora compacta integrada en la cinta para cambiar instantáneamente entre **Microsoft Office**
/// y **Google Drive / Docs** desde cualquier visor.
public struct PreviewRibbonStyleSwitcher: View {
    @ViewState private var isHovered: Bool = false

    private var loc: LocalizationManager { LocalizationManager.shared }
    private var prefs: OfficePreferences { OfficePreferences.shared }

    public init() {}

    public var body: some View {
        let style = prefs.ribbonVisualStyle
        let ink = PreviewRibbonPalette.inkColor(for: style)
        let secondaryInk = PreviewRibbonPalette.secondaryInkColor(for: style)
        let primaryBlue = PreviewRibbonPalette.primaryAccent(for: style)
        let cornerRadius = PreviewRibbonPalette.controlCornerRadius(for: style)

        Menu {
            Section(loc.text(es: "Estilo de barra", en: "Toolbar Style")) {
                ForEach(OfficeRibbonVisualStyle.allCases) { option in
                    Button {
                        withAnimation(.easeInOut(duration: 0.18)) {
                            prefs.ribbonVisualStyle = option
                        }
                    } label: {
                        HStack {
                            Label(option.localizedTitle(using: loc), systemImage: option.systemImage)
                            if style == option {
                                Image(systemName: "checkmark")
                            }
                        }
                    }
                }
            }
        } label: {
            HStack(spacing: 4) {
                Image(systemName: style.systemImage)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(primaryBlue)
                Text(style.localizedShortTitle(using: loc))
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(ink)
                    .lineLimit(1)
                Image(systemName: "chevron.down")
                    .font(.system(size: 7.5, weight: .semibold))
                    .foregroundStyle(secondaryInk)
            }
            .padding(.horizontal, 8)
            .frame(height: PreviewRibbonPalette.controlHeight)
            .background(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(PreviewRibbonPalette.controlFill(for: style, hovered: isHovered, pressed: false))
            )
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(PreviewRibbonPalette.controlStroke(for: style, hovered: isHovered), lineWidth: 0.75)
            )
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .onHover { isHovered = $0 }
        .help(loc.text(es: "Cambiar estilo visual de la cinta (Microsoft Office / Google Drive)", en: "Switch ribbon visual style (Microsoft Office / Google Drive)"))
    }
}

// MARK: - Agrupador Opcional de Sección para la Cinta (Estilo Office)

/// Agrupa controles relacionados con espaciado compacto y etiqueta opcional sutil en estilo Microsoft Office.
public struct PreviewRibbonGroup<Content: View>: View {
    public let label: String?
    private let content: Content

    public init(
        _ label: String? = nil,
        @ViewBuilder content: () -> Content
    ) {
        self.label = label
        self.content = content()
    }

    public var body: some View {
        let style = OfficePreferences.shared.ribbonVisualStyle
        VStack(spacing: 1.5) {
            HStack(spacing: PreviewRibbonPalette.groupSpacing) {
                content
            }
            if let label, !label.isEmpty, style == .microsoftOffice {
                Text(label)
                    .font(.system(size: 8.5, weight: .medium))
                    .foregroundStyle(PreviewRibbonPalette.officeSecondaryInk.opacity(0.85))
                    .lineLimit(1)
            }
        }
    }
}

// MARK: - Contenedor Principal de la Cinta Unificada (Siempre Blanca · Office / Google Drive)

/// Contenedor unificado de 1 o 2 filas para todos los visores y editores de Vista Rápida.
/// Siempre renderiza en superficie clara/blanca (incluso con macOS en Modo Oscuro) para integrarse
/// con el papel blanco del documento y adaptarse en vivo a **Microsoft Office** o **Google Drive / Docs**.
public struct PreviewRibbonContainer<Primary: View, Secondary: View>: View {
    private let accentColor: Color
    private let isSecondaryExpanded: Binding<Bool>?
    private let secondaryToggleTitle: String?
    private let showStyleSwitcher: Bool
    private let hasSecondaryContent: Bool
    private let primaryContent: Primary
    private let secondaryContent: Secondary

    private var loc: LocalizationManager { LocalizationManager.shared }

    public init(
        accentColor: Color = PreviewRibbonPalette.unifiedEditAccent,
        isSecondaryExpanded: Binding<Bool>? = nil,
        secondaryToggleTitle: String? = nil,
        showStyleSwitcher: Bool = false,
        @ViewBuilder primary: () -> Primary,
        @ViewBuilder secondary: () -> Secondary
    ) {
        self.accentColor = PreviewRibbonPalette.unifiedEditAccent
        self.isSecondaryExpanded = isSecondaryExpanded
        self.secondaryToggleTitle = secondaryToggleTitle
        self.showStyleSwitcher = showStyleSwitcher
        self.hasSecondaryContent = Secondary.self != EmptyView.self
        self.primaryContent = primary()
        self.secondaryContent = secondary()
    }

    private var shouldShowSecondaryRow: Bool {
        guard hasSecondaryContent else { return false }
        return isSecondaryExpanded?.wrappedValue ?? true
    }

    public var body: some View {
        let style = OfficePreferences.shared.ribbonVisualStyle
        let cardCorner = PreviewRibbonPalette.cardCornerRadius(for: style)
        let cardBg = PreviewRibbonPalette.cardBackground(for: style)
        let cardBorder = PreviewRibbonPalette.cardBorder(for: style)
        let outerBg = PreviewRibbonPalette.outerBackground(for: style)

        VStack(spacing: 0) {
            VStack(spacing: style == .googleDrive ? 5 : 0) {
                if style == .microsoftOffice {
                    // Microsoft 365 Fluent White Ribbon: tarjeta blanca elevada sobre fondo perla #F3F2F1
                    VStack(spacing: 0) {
                        primaryStrip(style: style)

                        if shouldShowSecondaryRow {
                            Rectangle()
                                .fill(PreviewRibbonPalette.officeBorder.opacity(0.85))
                                .frame(height: 0.75)
                                .padding(.horizontal, 8)

                            secondaryStrip(style: style)
                                .transition(.opacity.combined(with: .move(edge: .top)))
                        }
                    }
                    .background(
                        RoundedRectangle(cornerRadius: cardCorner, style: .continuous)
                            .fill(cardBg)
                            .shadow(color: Color.black.opacity(0.055), radius: 2.5, x: 0, y: 1)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: cardCorner, style: .continuous)
                            .strokeBorder(cardBorder, lineWidth: 0.85)
                    )
                    .padding(.horizontal, 8)
                    .padding(.vertical, 6)
                } else {
                    // Google Workspace: píldoras suaves azul hielo #EDF2FA sobre contenedor blanco puro #FFFFFF
                    primaryStrip(style: style)
                        .background(
                            RoundedRectangle(cornerRadius: cardCorner, style: .continuous)
                                .fill(cardBg)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: cardCorner, style: .continuous)
                                .strokeBorder(cardBorder, lineWidth: 0.75)
                        )
                        .padding(.horizontal, 10)
                        .padding(.top, 6)
                        .padding(.bottom, shouldShowSecondaryRow ? 0 : 6)

                    if shouldShowSecondaryRow {
                        secondaryStrip(style: style)
                            .background(
                                RoundedRectangle(cornerRadius: cardCorner, style: .continuous)
                                    .fill(cardBg)
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: cardCorner, style: .continuous)
                                    .strokeBorder(cardBorder, lineWidth: 0.75)
                            )
                            .padding(.horizontal, 10)
                            .padding(.bottom, 6)
                            .transition(.opacity.combined(with: .move(edge: .top)))
                    }
                }
            }
            .background(outerBg)

            Rectangle()
                .fill(style == .microsoftOffice ? PreviewRibbonPalette.officeBorder : Color(red: 0.89, green: 0.89, blue: 0.89))
                .frame(height: 0.75)
        }
        .environment(\.colorScheme, .light)
    }

    @ViewBuilder
    private func primaryStrip(style: OfficeRibbonVisualStyle) -> some View {
        HStack(spacing: 0) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: PreviewRibbonPalette.itemSpacing) {
                    primaryContent
                }
                .padding(.horizontal, PreviewRibbonPalette.rowHorizontalPadding)
                .padding(.vertical, PreviewRibbonPalette.primaryRowVerticalPadding)
            }

            if hasSecondaryContent && isSecondaryExpanded != nil {
                Rectangle()
                    .fill(PreviewRibbonPalette.dividerColor(for: style))
                    .frame(width: 0.75, height: 18)
                    .padding(.leading, 4)

                HStack(spacing: 4) {
                    if hasSecondaryContent, let binding = isSecondaryExpanded {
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
                    }
                }
                .padding(.horizontal, 8)
            }
        }
    }

    @ViewBuilder
    private func secondaryStrip(style: OfficeRibbonVisualStyle) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: PreviewRibbonPalette.itemSpacing) {
                secondaryContent
            }
            .padding(.horizontal, PreviewRibbonPalette.rowHorizontalPadding)
            .padding(.vertical, PreviewRibbonPalette.secondaryRowVerticalPadding)
        }
    }
}

public extension PreviewRibbonContainer where Secondary == EmptyView {
    init(
        accentColor: Color = PreviewRibbonPalette.unifiedEditAccent,
        showStyleSwitcher: Bool = true,
        @ViewBuilder primary: () -> Primary
    ) {
        self.accentColor = PreviewRibbonPalette.unifiedEditAccent
        self.isSecondaryExpanded = nil
        self.secondaryToggleTitle = nil
        self.showStyleSwitcher = showStyleSwitcher
        self.hasSecondaryContent = false
        self.primaryContent = primary()
        self.secondaryContent = EmptyView()
    }
}

// MARK: - Barra Inferior de Estado Unificada (Siempre Clara · Office / Google Drive)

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
        let style = OfficePreferences.shared.ribbonVisualStyle
        let primaryBlue = PreviewRibbonPalette.primaryAccent(for: style)
        let secondaryInk = PreviewRibbonPalette.secondaryInkColor(for: style)

        VStack(spacing: 0) {
            Rectangle()
                .fill(PreviewRibbonPalette.footerTopBorder(for: style))
                .frame(height: 0.75)

            HStack(spacing: 10) {
                Text(statsText)
                    .font(.system(size: 11, weight: .regular))
                    .foregroundStyle(secondaryInk)
                    .monospacedDigit()
                    .lineLimit(1)

                if let statusMessage, !statusMessage.isEmpty {
                    HStack(spacing: 4) {
                        Image(systemName: isError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(isError ? Color.orange : primaryBlue)
                        Text(statusMessage)
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(isError ? Color.orange : primaryBlue)
                            .lineLimit(1)
                    }
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2)
                    .background(
                        Capsule(style: .continuous)
                            .fill((isError ? Color.orange : primaryBlue).opacity(0.12))
                    )
                    .transition(.opacity)
                }

                Spacer(minLength: 8)

                if let driveBanner = StandaloneOfficeAppDelegate.activeSession?.driveUploadBanner {
                    let tint: Color = driveBanner.isFailed ? .red : (driveBanner.isCompleted ? .green : .accentColor)
                    HStack(spacing: 6) {
                        GoogleServiceIconView(service: .drive, size: 12.5)

                        if !driveBanner.isTerminal {
                            ProgressView()
                                .controlSize(.mini)
                        } else {
                            Image(systemName: driveBanner.isFailed ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                                .font(.system(size: 10.5, weight: .semibold))
                                .foregroundStyle(tint)
                        }

                        Text(driveBanner.message)
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(Color(red: 0.14, green: 0.16, blue: 0.20))
                            .lineLimit(1)
                            .truncationMode(.middle)

                        Button {
                            StandaloneOfficeAppDelegate.activeSession?.driveUploadBanner = nil
                        } label: {
                            Image(systemName: "xmark")
                                .font(.system(size: 9, weight: .semibold))
                                .foregroundStyle(Color.secondary)
                                .padding(2)
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(.horizontal, 9)
                    .padding(.vertical, 2.5)
                    .background(Capsule().fill(tint.opacity(0.10)))
                    .overlay(Capsule().strokeBorder(tint.opacity(0.24), lineWidth: 0.6))

                    Spacer(minLength: 8)
                }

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
                        .foregroundStyle(badgeColor == .secondary ? secondaryInk : badgeColor)
                        .padding(.horizontal, 6.5)
                        .padding(.vertical, 2)
                        .background(
                            Capsule(style: .continuous)
                                .fill((badgeColor == .secondary ? secondaryInk : badgeColor).opacity(0.11))
                        )
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 5)
            .background(PreviewRibbonPalette.footerBackground(for: style))
        }
        .environment(\.colorScheme, .light)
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
        let style = OfficePreferences.shared.ribbonVisualStyle
        let primaryBlue = PreviewRibbonPalette.primaryAccent(for: style)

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
                                    .stroke(Color.white.opacity(saveVariant == .prominent ? 0.72 : 0.25), lineWidth: 0.75)
                            )
                    }
                }
                .padding(.horizontal, style == .googleDrive ? 11 : 10)
            }
            .buttonStyle(
                PreviewRibbonButtonStyle(
                    variant: saveVariant,
                    accentColor: primaryBlue,
                    isHovered: isSaveHovered && !isSaveDisabled,
                    style: style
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
                    accentColor: primaryBlue,
                    isHovered: isSaveAsHovered && !isSaveAsDisabled,
                    style: style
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
        let style = OfficePreferences.shared.ribbonVisualStyle
        Button(action: action) {
            if compact {
                Image(systemName: systemName)
                    .font(.system(size: PreviewRibbonPalette.iconSize, weight: style == .googleDrive ? .regular : .medium))
                    .frame(width: PreviewRibbonPalette.iconButtonWidth, height: PreviewRibbonPalette.controlHeight)
            } else {
                HStack(spacing: 5) {
                    Image(systemName: systemName)
                        .font(.system(size: PreviewRibbonPalette.iconSize, weight: style == .googleDrive ? .regular : .medium))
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
                isHovered: isHovered && !disabled,
                style: style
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
        compact ? 22 : 25
    }

    private var canZoomOut: Bool { zoomPercent > minZoom }
    private var canZoomIn: Bool { zoomPercent < maxZoom }

    public var body: some View {
        let style = OfficePreferences.shared.ribbonVisualStyle
        let ink = PreviewRibbonPalette.inkColor(for: style)
        let secondaryInk = PreviewRibbonPalette.secondaryInkColor(for: style)
        let hoverFill = style == .googleDrive ? PreviewRibbonPalette.googleHoverFill : PreviewRibbonPalette.officeHoverFill
        let dividerCol = PreviewRibbonPalette.dividerColor(for: style)
        let corner = style == .googleDrive ? (compact ? 11.0 : 13.0) : PreviewRibbonPalette.inputCornerRadius(for: style)

        if style == .googleDrive {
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
                        .font(.system(size: compact ? 11 : 12, weight: .medium).monospacedDigit())
                        .foregroundStyle(ink)
                    Image(systemName: "arrowtriangle.down.fill")
                        .font(.system(size: 6.5, weight: .semibold))
                        .foregroundStyle(secondaryInk)
                }
                .padding(.horizontal, 7)
                .frame(height: controlHeight)
                .background(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(isMenuHovered ? hoverFill : .clear)
                )
                .contentShape(Rectangle())
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
            .onHover { isMenuHovered = $0 }
            .help(loc.text(es: "Elegir nivel de zoom", en: "Choose zoom level"))
        } else {
        HStack(spacing: 0) {
            Button(action: onZoomOut) {
                Image(systemName: "minus")
                    .font(.system(size: compact ? 10 : 11, weight: .semibold))
                    .foregroundStyle(ink)
                    .frame(width: stepWidth, height: controlHeight)
                    .background(isOutHovered && canZoomOut ? hoverFill : .clear)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(!canZoomOut)
            .opacity(canZoomOut ? 1.0 : 0.36)
            .onHover { isOutHovered = $0 }
            .help(loc.text(es: "Alejar (⌘-)", en: "Zoom Out (⌘-)"))

            Rectangle()
                .fill(dividerCol)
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
                        .foregroundStyle(ink)
                    Image(systemName: "chevron.down")
                        .font(.system(size: compact ? 7 : 8, weight: .semibold))
                        .foregroundStyle(secondaryInk)
                }
                .frame(minWidth: compact ? 44 : 52, minHeight: controlHeight, maxHeight: controlHeight)
                .padding(.horizontal, 4)
                .background(isMenuHovered ? hoverFill : .clear)
                .contentShape(Rectangle())
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
            .onHover { isMenuHovered = $0 }
            .help(loc.text(es: "Elegir nivel de zoom", en: "Choose zoom level"))

            Rectangle()
                .fill(dividerCol)
                .frame(width: 0.75, height: controlHeight - 8)

            Button(action: onZoomIn) {
                Image(systemName: "plus")
                    .font(.system(size: compact ? 10 : 11, weight: .semibold))
                    .foregroundStyle(ink)
                    .frame(width: stepWidth, height: controlHeight)
                    .background(isInHovered && canZoomIn ? hoverFill : .clear)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(!canZoomIn)
            .opacity(canZoomIn ? 1.0 : 0.36)
            .onHover { isInHovered = $0 }
            .help(loc.text(es: "Acercar (⌘+)", en: "Zoom In (⌘+)"))
        }
        .background(
            RoundedRectangle(cornerRadius: corner, style: .continuous)
                .fill(PreviewRibbonPalette.inputBackground(for: style, hovered: false))
        )
        .clipShape(RoundedRectangle(cornerRadius: corner, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: corner, style: .continuous)
                .strokeBorder(PreviewRibbonPalette.inputBorder(for: style, hovered: false), lineWidth: 0.75)
        )
        }
    }
}

// MARK: - Catálogo Expandido de Fuentes (Microsoft Office + Google Docs + Editorial + Mac) y Resolver Métrico

/// Categoría editorial utilizada para agrupar las fuentes en el selector tipográfico unificado.
public enum PreviewFontCategory: String, CaseIterable, Identifiable, Sendable {
    case microsoftOffice
    case googleModernSans
    case serifEditorial
    case monospace

    public var id: String { rawValue }

    @MainActor
    public func localizedTitle(using loc: LocalizationManager = .shared) -> String {
        switch self {
        case .microsoftOffice:
            return loc.text(es: "Microsoft Office", en: "Microsoft Office")
        case .googleModernSans:
            return loc.text(es: "Google / Sans moderno", en: "Google / Modern Sans")
        case .serifEditorial:
            return loc.text(es: "Serif / Editorial", en: "Serif / Editorial")
        case .monospace:
            return loc.text(es: "Monoespaciadas", en: "Monospace")
        }
    }
}

/// Resolvedor métrico-compatible para familias tipográficas de Windows/Office, Google Docs y macOS.
/// Busca primero la familia instalada exacta y, si no está instalada en macOS, selecciona el equivalente
/// métricamente más fiel (ej. `Aptos`/`Calibri` → `Carlito`/`Helvetica Neue`, `Cambria` → `Caladea`/`Georgia`).
public enum PreviewFontResolver {
    public static let metricCompatibleFallbacks: [String: [String]] = [
        "aptos": ["Aptos", "Carlito", "Helvetica Neue", "SF Pro Text", "Arial"],
        "aptos display": ["Aptos Display", "Aptos", "Carlito", "Helvetica Neue"],
        "aptos narrow": ["Aptos Narrow", "Arial Narrow", "Helvetica Neue"],
        "calibri": ["Calibri", "Carlito", "Helvetica Neue", "Arial"],
        "calibri light": ["Calibri Light", "Calibri", "Carlito", "Helvetica Neue"],
        "cambria": ["Cambria", "Caladea", "Georgia", "Times New Roman"],
        "cambria math": ["Cambria Math", "Cambria", "Georgia"],
        "segoe ui": ["Segoe UI", "SF Pro Text", "Helvetica Neue", "Lucida Grande"],
        "consolas": ["Consolas", "Menlo", "SF Mono", "Courier New"],
        "garamond": ["Garamond", "Apple Garamond", "Baskerville", "Georgia"],
        "book antiqua": ["Book Antiqua", "Palatino", "Georgia"],
        "century gothic": ["Century Gothic", "Avenir Next", "Futura", "Helvetica Neue"],
        "tahoma": ["Tahoma", "Verdana", "Helvetica Neue"],
        "trebuchet ms": ["Trebuchet MS", "Verdana", "Helvetica Neue"],
        "candara": ["Candara", "Optima", "Avenir Next", "Helvetica Neue"],
        "corbel": ["Corbel", "Avenir Next", "Optima", "Helvetica Neue"],
        "constantia": ["Constantia", "Georgia", "Palatino"],
        "franklin gothic": ["Franklin Gothic Medium", "Franklin Gothic", "Helvetica Neue", "Arial"],
        "arial narrow": ["Arial Narrow", "Helvetica Neue", "Arial"],
        "comic sans ms": ["Comic Sans MS", "Chalkboard SE", "Marker Felt"],
        "impact": ["Impact", "Arial Black", "Helvetica Neue"],
        "lucida grande": ["Lucida Grande", "Helvetica Neue", "Arial"],
        "roboto": ["Roboto", "Helvetica Neue", "Arial"],
        "open sans": ["Open Sans", "Helvetica Neue", "Arial"],
        "lato": ["Lato", "Avenir Next", "Helvetica Neue"],
        "montserrat": ["Montserrat", "Avenir Next", "Futura", "Helvetica Neue"],
        "inter": ["Inter", "SF Pro Text", "Helvetica Neue"],
        "merriweather": ["Merriweather", "Georgia", "Palatino"],
        "source code pro": ["Source Code Pro", "Menlo", "SF Mono", "Courier New"]
    ]

    /// Lista ordenada y deduplicada de todas las familias de fuentes instaladas en este Mac.
    public static func installedFamilyNames() -> [String] {
        let cfNames = (CTFontManagerCopyAvailableFontFamilyNames() as? [String]) ?? []
        let filtered = cfNames.filter { name in
            let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
            return !trimmed.isEmpty && !trimmed.hasPrefix(".")
        }
        return Array(Set(filtered)).sorted {
            $0.localizedCaseInsensitiveCompare($1) == .orderedAscending
        }
    }

    /// Resuelve un `NSFont` fiel para cualquier nombre de familia (instalada en macOS o equivalente métrico Office/Google).
    public static func resolveNSFont(
        familyName: String,
        size: CGFloat,
        weight: NSFont.Weight = .regular,
        italic: Bool = false
    ) -> NSFont {
        let clampedSize = max(6, size)
        let trimmed = familyName.trimmingCharacters(in: .whitespacesAndNewlines)
        let lower = trimmed.lowercased()

        let isBold = weight.rawValue >= NSFont.Weight.semibold.rawValue
        let fontManagerWeight: Int = {
            if weight.rawValue >= NSFont.Weight.heavy.rawValue { return 11 }
            if weight.rawValue >= NSFont.Weight.bold.rawValue { return 9 }
            if weight.rawValue >= NSFont.Weight.semibold.rawValue { return 8 }
            if weight.rawValue >= NSFont.Weight.medium.rawValue { return 6 }
            if weight.rawValue <= NSFont.Weight.light.rawValue { return 3 }
            return 5
        }()

        var traits: NSFontTraitMask = []
        if isBold { traits.insert(.boldFontMask) }
        if italic { traits.insert(.italicFontMask) }

        func applySymbolicTraits(_ font: NSFont) -> NSFont {
            var result = font
            if isBold {
                result = NSFontManager.shared.convert(result, toHaveTrait: .boldFontMask)
            }
            if italic {
                result = NSFontManager.shared.convert(result, toHaveTrait: .italicFontMask)
            }
            return result
        }

        if trimmed.isEmpty || lower == "system" || lower == "sistema" || lower == "sf pro" || lower == "sf pro text" || lower.hasPrefix(".applesystem") {
            return applySymbolicTraits(NSFont.systemFont(ofSize: clampedSize, weight: weight))
        }

        if lower == "sf mono" {
            return applySymbolicTraits(NSFont.monospacedSystemFont(ofSize: clampedSize, weight: weight))
        }

        // Construir lista ordenada de candidatos: familia solicitada + equivalentes métricos
        var candidates: [String] = [trimmed]
        if let mapped = metricCompatibleFallbacks[lower] {
            for candidate in mapped where !candidates.contains(where: { $0.caseInsensitiveCompare(candidate) == .orderedSame }) {
                candidates.append(candidate)
            }
        }

        for candidate in candidates {
            let candidateLower = candidate.lowercased()
            if candidateLower == "sf pro text" || candidateLower == "sf pro" {
                return applySymbolicTraits(NSFont.systemFont(ofSize: clampedSize, weight: weight))
            }
            if candidateLower == "sf mono" {
                return applySymbolicTraits(NSFont.monospacedSystemFont(ofSize: clampedSize, weight: weight))
            }

            if let exact = NSFontManager.shared.font(
                withFamily: candidate,
                traits: traits,
                weight: fontManagerWeight,
                size: clampedSize
            ) {
                return exact
            }
            if let fallbackBase = NSFontManager.shared.font(
                withFamily: candidate,
                traits: [],
                weight: 5,
                size: clampedSize
            ) {
                return applySymbolicTraits(fallbackBase)
            }
            if let named = NSFont(name: candidate, size: clampedSize) {
                return applySymbolicTraits(named)
            }
        }

        return applySymbolicTraits(NSFont.systemFont(ofSize: clampedSize, weight: weight))
    }

    /// Resuelve un `SwiftUI.Font` usando el mismo resolvedor métrico para renderizar previsualizaciones y elementos de menú en su tipografía real.
    public static func resolveSwiftUIFont(
        familyName: String,
        size: CGFloat,
        weight: Font.Weight = .regular,
        italic: Bool = false
    ) -> Font {
        let nsWeight: NSFont.Weight = {
            switch weight {
            case .ultraLight: return .ultraLight
            case .thin: return .thin
            case .light: return .light
            case .medium: return .medium
            case .semibold: return .semibold
            case .bold: return .bold
            case .heavy: return .heavy
            case .black: return .black
            default: return .regular
            }
        }()
        let resolved = resolveNSFont(familyName: familyName, size: size, weight: nsWeight, italic: italic)
        return Font(resolved as CTFont)
    }
}

/// Familias tipográficas unificadas disponibles en todos los visores y editores de Vista Rápida
/// (Microsoft Office + Google Docs + Editorial + Monoespaciadas).
public enum PreviewFontFamily: String, CaseIterable, Identifiable, Sendable {
    // 12 casos originales preservados intactos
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

    // Microsoft Office clásicos y modernos
    case aptos = "Aptos"
    case calibri = "Calibri"
    case cambria = "Cambria"
    case segoeUI = "Segoe UI"
    case arialNarrow = "Arial Narrow"
    case tahoma = "Tahoma"
    case trebuchetMS = "Trebuchet MS"
    case garamond = "Garamond"
    case centuryGothic = "Century Gothic"
    case bookAntiqua = "Book Antiqua"
    case candara = "Candara"
    case corbel = "Corbel"
    case constantia = "Constantia"
    case franklinGothic = "Franklin Gothic"
    case comicSansMS = "Comic Sans MS"
    case impact = "Impact"
    case lucidaGrande = "Lucida Grande"
    case consolas = "Consolas"

    // Editorial y clásicas de macOS
    case baskerville = "Baskerville"
    case didot = "Didot"
    case futura = "Futura"
    case gillSans = "Gill Sans"
    case optima = "Optima"

    // Google Docs / Sans modernos y monoespaciada editorial
    case roboto = "Roboto"
    case openSans = "Open Sans"
    case lato = "Lato"
    case montserrat = "Montserrat"
    case inter = "Inter"
    case merriweather = "Merriweather"
    case sourceCodePro = "Source Code Pro"

    public var id: String { rawValue }

    /// Nombre canónico de familia compatible con AppKit (`NSFont`), OOXML y Google Docs.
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
        case .courierNew, .menlo, .sfMono, .consolas, .sourceCodePro:
            return true
        default:
            return false
        }
    }

    public var category: PreviewFontCategory {
        switch self {
        case .aptos, .calibri, .cambria, .segoeUI, .arial, .arialNarrow,
             .timesNewRoman, .verdana, .tahoma, .trebuchetMS, .georgia,
             .garamond, .centuryGothic, .bookAntiqua, .candara, .corbel,
             .constantia, .franklinGothic, .comicSansMS, .impact:
            return .microsoftOffice
        case .system, .sfPro, .helveticaNeue, .avenirNext, .lucidaGrande,
             .roboto, .openSans, .lato, .montserrat, .inter,
             .futura, .gillSans, .optima:
            return .googleModernSans
        case .palatino, .baskerville, .didot, .merriweather:
            return .serifEditorial
        case .sfMono, .menlo, .consolas, .courierNew, .sourceCodePro:
            return .monospace
        }
    }

    public func swiftUIFont(size: CGFloat, weight: Font.Weight = .regular) -> Font {
        PreviewFontResolver.resolveSwiftUIFont(familyName: rawValue, size: size, weight: weight)
    }

    public func nsFont(size: CGFloat, weight: NSFont.Weight = .regular) -> NSFont {
        PreviewFontResolver.resolveNSFont(familyName: rawValue, size: size, weight: weight)
    }

    public static func matching(familyName: String) -> PreviewFontFamily {
        let normalized = familyName.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if normalized.isEmpty || normalized == "system" || normalized == "sistema" || normalized.hasPrefix(".applesystem") {
            return .system
        }
        return allCases.first { $0.rawValue.lowercased() == normalized } ?? .system
    }
}

/// Catálogo estructurado de tipografías agrupadas por categoría editorial + fuentes instaladas del Mac.
public enum PreviewFontCatalog {
    public struct Section: Identifiable, Sendable {
        public let id: String
        public let category: PreviewFontCategory
        public let families: [PreviewFontFamily]

        public init(category: PreviewFontCategory, families: [PreviewFontFamily]) {
            self.id = category.rawValue
            self.category = category
            self.families = families
        }
    }

    /// Secciones curadas de 42 fuentes (Microsoft Office, Google / Modern Sans, Serif / Editorial, Monospace).
    public static let curatedSections: [Section] = [
        Section(
            category: .microsoftOffice,
            families: [
                .aptos, .calibri, .cambria, .segoeUI, .arial, .arialNarrow,
                .timesNewRoman, .verdana, .tahoma, .trebuchetMS, .georgia,
                .garamond, .centuryGothic, .bookAntiqua, .candara, .corbel,
                .constantia, .franklinGothic, .comicSansMS, .impact
            ]
        ),
        Section(
            category: .googleModernSans,
            families: [
                .system, .sfPro, .helveticaNeue, .avenirNext, .lucidaGrande,
                .roboto, .openSans, .lato, .montserrat, .inter,
                .futura, .gillSans, .optima
            ]
        ),
        Section(
            category: .serifEditorial,
            families: [
                .palatino, .baskerville, .didot, .merriweather
            ]
        ),
        Section(
            category: .monospace,
            families: [
                .sfMono, .menlo, .consolas, .courierNew, .sourceCodePro
            ]
        )
    ]

    public static let curatedFamilyNames: [String] = curatedSections.flatMap { $0.families.map(\.familyName) }

    /// Todas las familias tipográficas instaladas actualmente en macOS (leídas dinámicamente).
    public static var allInstalledMacFonts: [String] {
        PreviewFontResolver.installedFamilyNames()
    }

    public static func sections(filteredBy allowed: [PreviewFontFamily]) -> [Section] {
        let allowedSet = Set(allowed)
        return curatedSections.compactMap { section in
            let kept = section.families.filter { allowedSet.contains($0) }
            guard !kept.isEmpty else { return nil }
            return Section(category: section.category, families: kept)
        }
    }
}

/// Grupo unificado estilo Microsoft Office / Google Docs para seleccionar familia tipográfica (con vista previa
/// real de cada fuente, secciones agrupadas y submenú de todas las fuentes del Mac), tamaño (`8–64 pt`)
/// y controles rápidos `A-`/`A+` (Office) o `- 12 +` (Google Docs).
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
    private let onSelectRawFamilyName: ((String) -> Void)?
    public let onSelectSize: (Double) -> Void
    public let onDecreaseSize: () -> Void
    public let onIncreaseSize: () -> Void

    @ViewState private var isFamilyHovered: Bool = false
    @ViewState private var isSizeHovered: Bool = false
    @ViewState private var isMinusHovered: Bool = false
    @ViewState private var isPlusHovered: Bool = false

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
        self.onSelectRawFamilyName = nil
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
        self.onSelectRawFamilyName = onSelectFamilyName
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
        if let custom = customFamilyDisplayName,
           custom.lowercased() != "system", custom.lowercased() != "sistema" {
            return custom
        }
        if let selectedFamily {
            return selectedFamily.displayName
        }
        return PreviewFontFamily.system.displayName
    }

    private func isFamilyCurrentlySelected(_ family: PreviewFontFamily) -> Bool {
        if let custom = customFamilyDisplayName, !custom.isEmpty {
            return custom.caseInsensitiveCompare(family.familyName) == .orderedSame
                || (family == .system && (custom.lowercased() == "system" || custom.lowercased() == "sistema"))
        }
        return selectedFamily == family
    }

    public var body: some View {
        let style = OfficePreferences.shared.ribbonVisualStyle
        let ink = PreviewRibbonPalette.inkColor(for: style)
        let secondaryInk = PreviewRibbonPalette.secondaryInkColor(for: style)
        let inputCorner = PreviewRibbonPalette.inputCornerRadius(for: style)

        HStack(spacing: PreviewRibbonPalette.groupSpacing) {
            // 1. Menú de Familia Tipográfica (agrupado por categoría + fuentes instaladas del Mac)
            if let onSelectFamily, selectedFamily != nil {
                let groupedSections = PreviewFontCatalog.sections(filteredBy: availableFamilies)
                Menu {
                    ForEach(groupedSections) { section in
                        Section(section.category.localizedTitle(using: loc)) {
                            ForEach(section.families) { family in
                                Button {
                                    onSelectFamily(family)
                                } label: {
                                    HStack {
                                        Text(family.displayName)
                                            .font(PreviewFontResolver.resolveSwiftUIFont(familyName: family.familyName, size: 13))
                                        if isFamilyCurrentlySelected(family) {
                                            Image(systemName: "checkmark")
                                        }
                                    }
                                }
                            }
                        }
                    }

                    if let onSelectRawFamilyName {
                        Divider()
                        Menu(loc.text(es: "Todas las fuentes del Mac", en: "All Installed Mac Fonts")) {
                            ForEach(PreviewFontCatalog.allInstalledMacFonts, id: \.self) { macFamily in
                                Button {
                                    onSelectRawFamilyName(macFamily)
                                } label: {
                                    HStack {
                                        Text(macFamily)
                                            .font(PreviewFontResolver.resolveSwiftUIFont(familyName: macFamily, size: 13))
                                        if activeFamilyLabel.caseInsensitiveCompare(macFamily) == .orderedSame {
                                            Image(systemName: "checkmark")
                                        }
                                    }
                                }
                            }
                        }
                    }
                } label: {
                    HStack(spacing: 4) {
                        Text(activeFamilyLabel)
                            .font(.system(size: PreviewRibbonPalette.labelFontSize, weight: .medium))
                            .foregroundStyle(ink)
                            .lineLimit(1)
                            .truncationMode(.tail)
                        Spacer(minLength: 2)
                        Image(systemName: "chevron.down")
                            .font(.system(size: 8, weight: .semibold))
                            .foregroundStyle(secondaryInk)
                    }
                    .padding(.horizontal, 8)
                    .frame(width: 126, height: PreviewRibbonPalette.controlHeight)
                    .background(
                        RoundedRectangle(cornerRadius: style == .googleDrive ? 13 : inputCorner, style: .continuous)
                            .fill(
                                style == .googleDrive
                                    ? (isFamilyHovered && !disabled ? PreviewRibbonPalette.googleHoverFill : Color.clear)
                                    : PreviewRibbonPalette.inputBackground(for: style, hovered: isFamilyHovered && !disabled)
                            )
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: style == .googleDrive ? 13 : inputCorner, style: .continuous)
                            .strokeBorder(
                                style == .googleDrive
                                    ? (isFamilyHovered && !disabled ? PreviewRibbonPalette.googleDivider : Color.clear)
                                    : PreviewRibbonPalette.inputBorder(for: style, hovered: isFamilyHovered && !disabled),
                                lineWidth: 0.75
                            )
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

            // 2. Tamaño de fuente + paso rápido (Office: [12 pt ▾][A-][A+] vs Google Docs: [- [12] +])
            if style == .googleDrive {
                googleFontSizeStepper(ink: ink, secondaryInk: secondaryInk)
            } else {
                officeFontSizeControls(ink: ink, secondaryInk: secondaryInk, inputCorner: inputCorner)
            }
        }
    }

    @ViewBuilder
    private func officeFontSizeControls(ink: Color, secondaryInk: Color, inputCorner: CGFloat) -> some View {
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
                    .foregroundStyle(ink)
                    .lineLimit(1)
                Image(systemName: "chevron.down")
                    .font(.system(size: 8, weight: .semibold))
                    .foregroundStyle(secondaryInk)
            }
            .padding(.horizontal, 7)
            .frame(minWidth: 58, minHeight: PreviewRibbonPalette.controlHeight, maxHeight: PreviewRibbonPalette.controlHeight)
            .background(
                RoundedRectangle(cornerRadius: inputCorner, style: .continuous)
                    .fill(PreviewRibbonPalette.inputBackground(for: .microsoftOffice, hovered: isSizeHovered && !disabled))
            )
            .overlay(
                RoundedRectangle(cornerRadius: inputCorner, style: .continuous)
                    .strokeBorder(PreviewRibbonPalette.inputBorder(for: .microsoftOffice, hovered: isSizeHovered && !disabled), lineWidth: 0.75)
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

    @ViewBuilder
    private func googleFontSizeStepper(ink: Color, secondaryInk: Color) -> some View {
        let canDec = !disabled && fontSize > minSize
        let canInc = !disabled && fontSize < maxSize

        HStack(spacing: 2) {
            Button(action: onDecreaseSize) {
                Image(systemName: "minus")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(ink)
                    .frame(width: 24, height: PreviewRibbonPalette.controlHeight)
                    .background(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(isMinusHovered && canDec ? PreviewRibbonPalette.googleHoverFill : .clear)
                    )
            }
            .buttonStyle(.plain)
            .disabled(!canDec)
            .opacity(canDec ? 1.0 : 0.36)
            .onHover { isMinusHovered = $0 }
            .help(loc.text(es: "Reducir tamaño de fuente (A-)", en: "Decrease font size (A-)"))

            Menu {
                ForEach(availableSizes, id: \.self) { size in
                    Button {
                        onSelectSize(size)
                    } label: {
                        HStack {
                            Text("\(Int(size.rounded()))")
                            if abs(fontSize - size) < 0.4 {
                                Image(systemName: "checkmark")
                            }
                        }
                    }
                }
            } label: {
                Text("\(Int(fontSize.rounded()))")
                    .font(.system(size: PreviewRibbonPalette.labelFontSize, weight: .medium).monospacedDigit())
                    .foregroundStyle(ink)
                    .frame(width: 34, height: PreviewRibbonPalette.controlHeight - 2)
                    .background(
                        RoundedRectangle(cornerRadius: 4, style: .continuous)
                            .fill(isSizeHovered && !disabled ? Color.white : Color.white.opacity(0.75))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 4, style: .continuous)
                            .strokeBorder(PreviewRibbonPalette.googleDivider, lineWidth: 0.75)
                    )
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
            .disabled(disabled)
            .opacity(disabled ? 0.42 : 1.0)
            .onHover { isSizeHovered = $0 }
            .help(loc.text(es: "Tamaño de fuente", en: "Font size"))

            Button(action: onIncreaseSize) {
                Image(systemName: "plus")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(ink)
                    .frame(width: 24, height: PreviewRibbonPalette.controlHeight)
                    .background(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(isPlusHovered && canInc ? PreviewRibbonPalette.googleHoverFill : .clear)
                    )
            }
            .buttonStyle(.plain)
            .disabled(!canInc)
            .opacity(canInc ? 1.0 : 0.36)
            .onHover { isPlusHovered = $0 }
            .help(loc.text(es: "Aumentar tamaño de fuente (A+)", en: "Increase font size (A+)"))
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
        let style = OfficePreferences.shared.ribbonVisualStyle
        Rectangle()
            .fill(PreviewRibbonPalette.dividerColor(for: style))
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
        let style = OfficePreferences.shared.ribbonVisualStyle
        let iconWeight: Font.Weight = active ? .semibold : (style == .googleDrive ? .regular : .medium)

        Button(action: action) {
            ZStack(alignment: .topTrailing) {
                Image(systemName: systemName)
                    .font(.system(size: PreviewRibbonPalette.iconSize, weight: iconWeight))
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
                accentColor: PreviewRibbonPalette.primaryAccent(for: style),
                isHovered: isHovered && !disabled,
                style: style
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
        let style = OfficePreferences.shared.ribbonVisualStyle
        let iconWeight: Font.Weight = isOn ? .semibold : (style == .googleDrive ? .regular : .medium)

        Button(action: action) {
            switch content {
            case let .symbol(name, title):
                if let title, !title.isEmpty {
                    HStack(spacing: 5) {
                        Image(systemName: name)
                            .font(.system(size: PreviewRibbonPalette.iconSize - 0.5, weight: iconWeight))
                        Text(title)
                            .font(.system(size: PreviewRibbonPalette.labelFontSize, weight: isOn ? .semibold : .medium))
                            .lineLimit(1)
                    }
                    .padding(.horizontal, 8)
                } else {
                    Image(systemName: name)
                        .font(.system(size: PreviewRibbonPalette.iconSize, weight: iconWeight))
                        .frame(width: PreviewRibbonPalette.iconButtonWidth, height: PreviewRibbonPalette.controlHeight)
                }
            case let .character(text, bold, italic, underline, strikethrough):
                Text(text)
                    .font(
                        .system(
                            size: PreviewRibbonPalette.iconSize + 0.5,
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
                accentColor: PreviewRibbonPalette.primaryAccent(for: style),
                isHovered: isHovered && !disabled,
                style: style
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
        let style = OfficePreferences.shared.ribbonVisualStyle
        let iconWeight: Font.Weight = (variant == .prominent || variant == .active)
            ? .semibold
            : (style == .googleDrive ? .regular : .medium)

        Button(action: action) {
            HStack(spacing: 5) {
                if let systemName, !systemName.isEmpty {
                    Image(systemName: systemName)
                        .font(.system(size: PreviewRibbonPalette.iconSize - 0.5, weight: iconWeight))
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
                accentColor: PreviewRibbonPalette.primaryAccent(for: style),
                isHovered: isHovered && !disabled,
                style: style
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
        let style = OfficePreferences.shared.ribbonVisualStyle
        let iconWeight: Font.Weight = active ? .semibold : (style == .googleDrive ? .regular : .medium)
        let secondaryInk = PreviewRibbonPalette.secondaryInkColor(for: style)

        HStack(spacing: 4) {
            if let systemName, !systemName.isEmpty {
                Image(systemName: systemName)
                    .font(.system(size: PreviewRibbonPalette.iconSize - 0.5, weight: iconWeight))
            }
            if let title, !title.isEmpty {
                Text(title)
                    .font(.system(size: PreviewRibbonPalette.labelFontSize, weight: active ? .semibold : .medium))
                    .lineLimit(1)
            }
            Image(systemName: "chevron.down")
                .font(.system(size: 8, weight: .semibold))
                .foregroundStyle(active ? PreviewRibbonPalette.primaryAccent(for: style) : secondaryInk)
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
        let style = OfficePreferences.shared.ribbonVisualStyle
        let primaryBlue = PreviewRibbonPalette.primaryAccent(for: style)
        let ink = PreviewRibbonPalette.inkColor(for: style)
        let corner = PreviewRibbonPalette.controlCornerRadius(for: style)

        Menu {
            menuContent
        } label: {
            labelContent
                .foregroundStyle(active ? primaryBlue : ink)
                .frame(height: PreviewRibbonPalette.controlHeight)
                .background(
                    RoundedRectangle(cornerRadius: corner, style: .continuous)
                        .fill(
                            active
                                ? PreviewRibbonPalette.activeFill(for: style, hovered: isHovered && !disabled)
                                : PreviewRibbonPalette.controlFill(for: style, hovered: isHovered && !disabled, pressed: false)
                        )
                )
                .overlay(
                    RoundedRectangle(cornerRadius: corner, style: .continuous)
                        .strokeBorder(
                            active
                                ? PreviewRibbonPalette.activeStroke(for: style)
                                : PreviewRibbonPalette.controlStroke(for: style, hovered: isHovered && !disabled),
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

/// Selector compacto estilo Office / Google Docs con icono + barra indicadora de color + popover claro de muestras y selector personalizado.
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
        return PreviewRibbonPalette.officeInk
    }

    public var body: some View {
        let style = OfficePreferences.shared.ribbonVisualStyle
        let secondaryInk = PreviewRibbonPalette.secondaryInkColor(for: style)

        Button {
            if let hex = normalizedSelectedHex, let c = OfficeColorCodec.swiftUIColor(fromHex: hex) {
                customSwiftUIColor = c
            }
            isPresented.toggle()
        } label: {
            HStack(spacing: 3) {
                VStack(spacing: 1.5) {
                    if systemName == "textformat" {
                        Text("A")
                            .font(.system(size: 12.5, weight: .bold))
                            .frame(height: 12)
                    } else {
                        Image(systemName: systemName)
                            .font(.system(size: PreviewRibbonPalette.iconSize - 1, weight: style == .googleDrive ? .regular : .semibold))
                    }
                    RoundedRectangle(cornerRadius: 1, style: .continuous)
                        .fill(resolvedIndicatorColor)
                        .frame(width: 14, height: 2.8)
                        .overlay(
                            RoundedRectangle(cornerRadius: 1, style: .continuous)
                                .stroke(Color.black.opacity(0.16), lineWidth: 0.4)
                        )
                }
                Image(systemName: "chevron.down")
                    .font(.system(size: 7.5, weight: .semibold))
                    .foregroundStyle(secondaryInk)
            }
            .padding(.horizontal, 6)
        }
        .buttonStyle(
            PreviewRibbonButtonStyle(
                variant: isPresented ? .active : .standard,
                accentColor: PreviewRibbonPalette.primaryAccent(for: style),
                isHovered: isHovered && !disabled,
                style: style
            )
        )
        .disabled(disabled)
        .opacity(disabled ? 0.42 : 1.0)
        .onHover { isHovered = $0 }
        .help(help)
        .popover(isPresented: $isPresented, arrowEdge: .bottom) {
            colorPopoverContent
                .environment(\.colorScheme, .light)
        }
    }

    private var colorPopoverContent: some View {
        let style = OfficePreferences.shared.ribbonVisualStyle
        let primaryBlue = PreviewRibbonPalette.primaryAccent(for: style)
        let columns = Array(repeating: GridItem(.fixed(22), spacing: 6), count: 4)
        return VStack(alignment: .leading, spacing: 10) {
            Text(help)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(PreviewRibbonPalette.secondaryInkColor(for: style))

            if allowNone, let onClear {
                Button {
                    onClear()
                    isPresented = false
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "nosign")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(PreviewRibbonPalette.secondaryInkColor(for: style))
                        Text(noneTitle ?? loc.text(es: "Sin color / Automático", en: "No Color / Automatic"))
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundStyle(PreviewRibbonPalette.inkColor(for: style))
                        Spacer()
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
                    .background(
                        RoundedRectangle(cornerRadius: 5, style: .continuous)
                            .fill(PreviewRibbonPalette.officePearlSurface)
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
                                            isSelected ? primaryBlue : Color.black.opacity(0.20),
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
                    .tint(primaryBlue)
                    .controlSize(.mini)
                }
            }
        }
        .padding(12)
        .frame(width: 196)
        .background(Color.white)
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
        let style = OfficePreferences.shared.ribbonVisualStyle
        let ink = PreviewRibbonPalette.inkColor(for: style)
        let secondaryInk = PreviewRibbonPalette.secondaryInkColor(for: style)
        let corner = style == .googleDrive ? 13.0 : PreviewRibbonPalette.inputCornerRadius(for: style)

        HStack(spacing: 5) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: PreviewRibbonPalette.iconSize - 1, weight: .medium))
                .foregroundStyle(secondaryInk)

            TextField(
                placeholder ?? loc.text(es: "Buscar (⌘F)…", en: "Find (⌘F)…"),
                text: $text
            )
            .textFieldStyle(.plain)
            .font(.system(size: PreviewRibbonPalette.labelFontSize))
            .foregroundStyle(ink)
            .frame(width: width)
            .onSubmit {
                onSubmit?()
            }

            if let matchStatus, !matchStatus.isEmpty, !text.isEmpty {
                Text(matchStatus)
                    .font(.system(size: 10.5, weight: .medium).monospacedDigit())
                    .foregroundStyle(secondaryInk)
                    .lineLimit(1)
            }

            if !text.isEmpty {
                if let onPrevious {
                    Button(action: onPrevious) {
                        Image(systemName: "chevron.up")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(secondaryInk)
                    }
                    .buttonStyle(.plain)
                    .help(loc.text(es: "Coincidencia anterior", en: "Previous match"))
                }

                if let onNext {
                    Button(action: onNext) {
                        Image(systemName: "chevron.down")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(secondaryInk)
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
                        .foregroundStyle(secondaryInk)
                }
                .buttonStyle(.plain)
                .help(loc.text(es: "Limpiar búsqueda", en: "Clear search"))
            }
        }
        .padding(.horizontal, 8)
        .frame(height: PreviewRibbonPalette.controlHeight)
        .background(
            RoundedRectangle(cornerRadius: corner, style: .continuous)
                .fill(PreviewRibbonPalette.inputBackground(for: style, hovered: false))
        )
        .overlay(
            RoundedRectangle(cornerRadius: corner, style: .continuous)
                .strokeBorder(PreviewRibbonPalette.inputBorder(for: style, hovered: false), lineWidth: 0.75)
        )
    }
}
