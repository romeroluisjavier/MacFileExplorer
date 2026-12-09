import AppKit
import SwiftUI

// MARK: - Pestañas de Configuración de Tap

public enum TapSettingsTab: String, CaseIterable, Identifiable, Sendable {
    case gestures
    case notchAndLid
    case precision
    case presets

    public var id: String { rawValue }

    public var systemImage: String {
        switch self {
        case .gestures: return "hand.tap.fill"
        case .notchAndLid: return "sparkles"
        case .precision: return "waveform.path.ecg"
        case .presets: return "square.grid.2x2.fill"
        }
    }

    @MainActor
    public func localizedTitle(using loc: LocalizationManager = .shared) -> String {
        switch self {
        case .gestures: return loc.text(es: "Gestos y Acciones", en: "Gestures & Actions")
        case .notchAndLid: return loc.text(es: "Notch y Tapa Mac", en: "Notch & Lid FX")
        case .precision: return loc.text(es: "Precisión y Sensor", en: "Precision & Sensor")
        case .presets: return loc.text(es: "Presets rápidos", en: "Quick Presets")
        }
    }
}

// MARK: - Controlador Singleton de la Ventana de Configuración de Tap

@MainActor
public final class TapSettingsWindowController: NSObject, NSWindowDelegate {
    public static let shared = TapSettingsWindowController()

    private var window: NSWindow?

    private override init() {
        super.init()
    }

    public var windowNumber: Int? {
        window?.windowNumber
    }

    public func show(tab: TapSettingsTab = .gestures) {
        let loc = LocalizationManager.shared
        let title = loc.text(es: "Configuración de Tap", en: "Tap Settings")
        NSApplication.shared.activate(ignoringOtherApps: true)

        TapManager.shared.installIfNeeded()
        TapManager.shared.refreshHardwareStatus()
        TapManager.shared.isLiveMonitorVisible = true

        if let existing = window {
            existing.title = title
            existing.contentView = NSHostingView(rootView: TapSettingsView(initialTab: tab))
            existing.makeKeyAndOrderFront(nil)
            return
        }

        let created = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 880, height: 670),
            styleMask: [.titled, .closable, .resizable, .miniaturizable],
            backing: .buffered,
            defer: false
        )
        created.delegate = self
        created.title = title
        created.minSize = NSSize(width: 740, height: 560)
        created.isReleasedWhenClosed = false
        created.tabbingMode = .disallowed
        created.contentView = NSHostingView(rootView: TapSettingsView(initialTab: tab))
        created.center()
        created.makeKeyAndOrderFront(nil)
        self.window = created
    }

    public func refreshLocalizedTitle() {
        window?.title = LocalizationManager.shared.text(es: "Configuración de Tap", en: "Tap Settings")
    }

    public func windowWillClose(_ notification: Notification) {
        TapManager.shared.isLiveMonitorVisible = false
        window?.contentView = nil
    }
}

// MARK: - Vista Principal de Configuración de Tap

public struct TapSettingsView: View {
    @Bindable private var prefs = TapPreferences.shared
    @Bindable private var manager = TapManager.shared
    @Bindable private var loc = LocalizationManager.shared

    @ViewState private var selectedTab: TapSettingsTab
    @ViewState private var appliedPresetBanner: String?

    public init(initialTab: TapSettingsTab = .gestures) {
        _selectedTab = ViewState(initialValue: initialTab)
    }

    public var body: some View {
        HStack(spacing: 0) {
            sidebarView
                .frame(width: 226)
                .background(Color(nsColor: .windowBackgroundColor).opacity(0.65))

            Divider()

            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    switch selectedTab {
                    case .gestures:
                        gesturesTab
                    case .notchAndLid:
                        notchAndLidTab
                    case .precision:
                        precisionTab
                    case .presets:
                        presetsTab
                    }
                }
                .padding(22)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .background(Color(nsColor: .controlBackgroundColor).opacity(0.35))
        }
    }

    // MARK: - Sidebar

    private var sidebarView: some View {
        VStack(alignment: .leading, spacing: 14) {
            // Cabecera de marca
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 10) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(
                                LinearGradient(
                                    colors: [Color.accentColor, Color.accentColor.opacity(0.7)],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                            )
                            .frame(width: 36, height: 36)
                        Image(systemName: "hand.tap.fill")
                            .font(.system(size: 17, weight: .semibold))
                            .foregroundStyle(.white)
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Tap")
                            .font(.system(size: 16, weight: .bold))
                        Text(loc.text(es: "Golpes en el chasis", en: "Chassis Knocks"))
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                    }
                }

                // Switch maestro
                HStack {
                    Text(loc.text(es: "Detección activa", en: "Tap Detection"))
                        .font(.system(size: 12, weight: .medium))
                    Spacer()
                    Toggle("", isOn: Binding(
                        get: { prefs.isEnabled },
                        set: { manager.setEnabled($0) }
                    ))
                    .labelsHidden()
                    .toggleStyle(.switch)
                    .controlSize(.small)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 8)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(Color(nsColor: .controlBackgroundColor))
                )

                // Estado del sensor
                hardwareBadgeView
            }

            Divider()

            // Navegación
            VStack(spacing: 4) {
                ForEach(TapSettingsTab.allCases) { tab in
                    let isSelected = selectedTab == tab
                    Button {
                        selectedTab = tab
                    } label: {
                        HStack(spacing: 10) {
                            Image(systemName: tab.systemImage)
                                .font(.system(size: 13, weight: .medium))
                                .frame(width: 18)
                            Text(tab.localizedTitle(using: loc))
                                .font(.system(size: 13, weight: isSelected ? .semibold : .regular))
                            Spacer()
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 8)
                        .background(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(isSelected ? Color.accentColor.opacity(0.18) : Color.clear)
                        )
                        .foregroundStyle(isSelected ? Color.accentColor : Color.primary)
                    }
                    .buttonStyle(.plain)
                }
            }

            Spacer()

            // Accesibilidad + contador
            VStack(alignment: .leading, spacing: 8) {
                accessibilityCard

                HStack {
                    Image(systemName: "sparkles")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                    Text(loc.text(
                        es: "Golpes detectados: \(prefs.totalKnocksDetected)",
                        en: "Knocks detected: \(prefs.totalKnocksDetected)"
                    ))
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                }
                .padding(.horizontal, 4)
            }
        }
        .padding(14)
    }

    private var hardwareBadgeView: some View {
        let dotColor: Color
        let statusText: String
        switch manager.hardwareState {
        case .streaming:
            dotColor = .green
            let hz = Int(manager.sampleRateHz.rounded())
            statusText = hz > 0
                ? loc.text(es: "Sensor activo (\(hz) Hz)", en: "Sensor active (\(hz) Hz)")
                : loc.text(es: "Sensor activo", en: "Sensor active")
        case .available:
            dotColor = prefs.isEnabled ? .orange : .secondary
            statusText = loc.text(es: "Sensor SPU listo", en: "SPU sensor ready")
        case .unavailable:
            dotColor = .red
            statusText = loc.text(es: "Sensor no detectado", en: "Sensor unavailable")
        }

        return HStack(spacing: 6) {
            Circle()
                .fill(dotColor)
                .frame(width: 8, height: 8)
            Text(statusText)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(.secondary)
                .lineLimit(1)
            Spacer()
        }
        .padding(.horizontal, 6)
    }

    private var accessibilityCard: some View {
        let granted = TapActionExecutor.shared.hasAccessibilityPermission
        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: granted ? "checkmark.shield.fill" : "exclamationmark.shield.fill")
                    .foregroundStyle(granted ? Color.green : Color.orange)
                    .font(.system(size: 12))
                Text(granted
                    ? loc.text(es: "Accesibilidad OK", en: "Accessibility OK")
                    : loc.text(es: "Permiso recomendado", en: "Permission needed"))
                    .font(.system(size: 11, weight: .semibold))
            }
            if !granted {
                Text(loc.text(
                    es: "Necesario para enviar atajos (Copiar, Pegar, Capturas) a otras apps.",
                    en: "Needed to send shortcuts (Copy, Paste, Screenshots) to other apps."
                ))
                .font(.system(size: 10))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

                Button(loc.text(es: "Otorgar permiso…", en: "Grant Permission…")) {
                    TapActionExecutor.shared.requestAccessibilityPermission()
                    TapActionExecutor.shared.openAccessibilitySettings()
                }
                .controlSize(.small)
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(granted ? Color.green.opacity(0.08) : Color.orange.opacity(0.10))
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .strokeBorder(granted ? Color.green.opacity(0.25) : Color.orange.opacity(0.35), lineWidth: 1)
                )
        )
    }

    // MARK: - Pestaña 1: Gestos y Acciones

    private var gesturesTab: some View {
        VStack(alignment: .leading, spacing: 18) {
            // Encabezado + selector de modo Izquierda/Derecha vs Cualquier lado
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .center) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(loc.text(es: "Gestos y Acciones", en: "Gestures & Actions"))
                            .font(.system(size: 20, weight: .bold))
                        Text(loc.text(
                            es: "Configurá qué hace tu Mac al dar 1, 2 o 3 golpes suaves en el chasis.",
                            en: "Configure what your Mac does when you knock 1, 2, or 3 times on the chassis."
                        ))
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                    }
                    Spacer()
                }

                Picker("", selection: $prefs.layout) {
                    ForEach(TapDetectionLayout.allCases) { mode in
                        Label(mode.localizedTitle(using: loc), systemImage: mode.symbolName).tag(mode)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
            }

            // Aviso si el hardware SPU no está disponible
            if case .unavailable(let reason) = manager.hardwareState {
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundStyle(.orange)
                        .font(.system(size: 15))
                    VStack(alignment: .leading, spacing: 3) {
                        Text(loc.text(es: "Sensor SPU no disponible en este equipo", en: "SPU Sensor Unavailable"))
                            .font(.system(size: 12, weight: .semibold))
                        Text(reason)
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(Color.orange.opacity(0.10))
                )
            }

            // Mapa visual interactivo del chasis
            chassisPreviewCard

            // Tarjetas de slots
            if prefs.layout == .sides {
                sideSlotsCard(side: .left)
                sideSlotsCard(side: .right)
            } else {
                anySideSlotsCard
            }
        }
    }

    private var chassisPreviewCard: some View {
        let last = manager.lastDetectedGesture
        return HStack(spacing: 14) {
            chassisZoneBadge(
                title: loc.text(es: "Lado Izquierdo", en: "Left Side"),
                subtitle: loc.text(es: "Reposamanos / borde izq.", en: "Left palm rest / edge"),
                isHighlighted: last?.side == .left && prefs.layout == .sides,
                knockCount: (last?.side == .left) ? last?.tapCount : nil,
                accent: .blue
            )

            VStack(spacing: 4) {
                Image(systemName: "laptopcomputer")
                    .font(.system(size: 28, weight: .light))
                    .foregroundStyle(.secondary)
                if !manager.lastExecutedSummary.isEmpty {
                    Text(manager.lastExecutedSummary)
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .frame(maxWidth: 180)
                } else {
                    Text(loc.text(es: "Golpeá el chasis o usá Probar", en: "Knock chassis or press Test"))
                        .font(.system(size: 10))
                        .foregroundStyle(.tertiary)
                }
            }
            .frame(minWidth: 140)

            chassisZoneBadge(
                title: loc.text(es: "Lado Derecho", en: "Right Side"),
                subtitle: loc.text(es: "Reposamanos / borde der.", en: "Right palm rest / edge"),
                isHighlighted: last?.side == .right && prefs.layout == .sides,
                knockCount: (last?.side == .right) ? last?.tapCount : nil,
                accent: .purple
            )
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color(nsColor: .controlBackgroundColor))
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
                )
        )
    }

    private func chassisZoneBadge(
        title: String,
        subtitle: String,
        isHighlighted: Bool,
        knockCount: Int?,
        accent: Color
    ) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(title)
                    .font(.system(size: 12, weight: .semibold))
                Spacer()
                if let count = knockCount {
                    Text("×\(count)")
                        .font(.system(size: 11, weight: .bold, design: .rounded))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(accent.opacity(0.22)))
                        .foregroundStyle(accent)
                }
            }
            Text(subtitle)
                .font(.system(size: 10))
                .foregroundStyle(.secondary)
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(isHighlighted ? accent.opacity(0.14) : Color.primary.opacity(0.03))
                .overlay(
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .strokeBorder(isHighlighted ? accent.opacity(0.55) : Color.primary.opacity(0.06), lineWidth: 1)
                )
        )
    }

    private func sideSlotsCard(side: TapSide) -> some View {
        let accent: Color = (side == .left) ? .blue : .purple
        let headerTitle = (side == .left)
            ? loc.text(es: "Golpes a la Izquierda", en: "Left Side Knocks")
            : loc.text(es: "Golpes a la Derecha", en: "Right Side Knocks")
        let headerIcon = (side == .left) ? "arrow.left.circle.fill" : "arrow.right.circle.fill"

        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: headerIcon)
                    .foregroundStyle(accent)
                Text(headerTitle)
                    .font(.system(size: 14, weight: .semibold))
                Spacer()
            }

            VStack(spacing: 8) {
                ForEach(1...3, id: \.self) { count in
                    slotRow(side: side, tapCount: count, accent: accent)
                }
            }
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color(nsColor: .controlBackgroundColor))
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
                )
        )
    }

    private var anySideSlotsCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: "laptopcomputer")
                    .foregroundStyle(Color.accentColor)
                Text(loc.text(es: "Golpes en cualquier lado del chasis", en: "Knocks on Any Side of the Chassis"))
                    .font(.system(size: 14, weight: .semibold))
                Spacer()
            }

            VStack(spacing: 8) {
                ForEach(1...3, id: \.self) { count in
                    slotRow(side: .left, tapCount: count, accent: .accentColor)
                }
            }
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color(nsColor: .controlBackgroundColor))
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
                )
        )
    }

    private func slotRow(side: TapSide, tapCount: Int, accent: Color) -> some View {
        let slot = prefs.slot(side: side, tapCount: tapCount)
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                // Indicador visual de 1, 2 o 3 golpes
                HStack(spacing: 3) {
                    ForEach(0..<tapCount, id: \.self) { _ in
                        Circle()
                            .fill(slot.actionType == .none ? Color.secondary.opacity(0.4) : accent)
                            .frame(width: 7, height: 7)
                    }
                }
                .frame(width: 30, alignment: .leading)

                Text(slot.knockLabel(using: loc))
                    .font(.system(size: 13, weight: .semibold))
                    .frame(width: 76, alignment: .leading)

                // Selector categorizado de las 47 acciones
                Menu {
                    ForEach(TapActionCategory.allCases) { category in
                        if category == .none {
                            ForEach(category.actions) { action in
                                Button {
                                    prefs.updateSlot(
                                        side: side,
                                        tapCount: tapCount,
                                        actionType: action,
                                        parameter: action.needsParameter ? slot.parameter : ""
                                    )
                                } label: {
                                    Label(action.localizedTitle(using: loc), systemImage: action.symbolName)
                                }
                            }
                            Divider()
                        } else {
                            Menu {
                                ForEach(category.actions) { action in
                                    Button {
                                        let nextParam = (action == slot.actionType) ? slot.parameter : ""
                                        prefs.updateSlot(
                                            side: side,
                                            tapCount: tapCount,
                                            actionType: action,
                                            parameter: nextParam
                                        )
                                    } label: {
                                        Label(action.localizedTitle(using: loc), systemImage: action.symbolName)
                                    }
                                }
                            } label: {
                                Label(category.localizedTitle(using: loc), systemImage: category.symbolName)
                            }
                        }
                    }
                } label: {
                    HStack(spacing: 7) {
                        Image(systemName: slot.actionType.symbolName)
                            .font(.system(size: 12))
                            .foregroundStyle(slot.actionType == .none ? Color.secondary : accent)
                        Text(slot.actionType.localizedTitle(using: loc))
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(slot.actionType == .none ? .secondary : .primary)
                            .lineLimit(1)
                        Spacer()
                        Image(systemName: "chevron.up.chevron.down")
                            .font(.system(size: 10))
                            .foregroundStyle(.secondary)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .fill(Color(nsColor: .textBackgroundColor))
                            .overlay(
                                RoundedRectangle(cornerRadius: 7, style: .continuous)
                                    .strokeBorder(Color.primary.opacity(0.10), lineWidth: 1)
                            )
                    )
                }
                .menuStyle(.borderlessButton)

                Button {
                    manager.simulateGesture(side: side, tapCount: tapCount, executeAction: true)
                } label: {
                    Label(loc.text(es: "Probar", en: "Test"), systemImage: "play.fill")
                        .font(.system(size: 11, weight: .medium))
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .disabled(slot.actionType == .none)
            }

            if slot.actionType.needsParameter {
                HStack(spacing: 8) {
                    Text(slot.actionType.parameterLabel(using: loc))
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.secondary)
                        .frame(width: 160, alignment: .trailing)

                    TextField(
                        slot.actionType.parameterPlaceholder,
                        text: Binding(
                            get: { prefs.slot(side: side, tapCount: tapCount).parameter },
                            set: { newValue in
                                prefs.updateSlot(
                                    side: side,
                                    tapCount: tapCount,
                                    actionType: slot.actionType,
                                    parameter: newValue
                                )
                            }
                        )
                    )
                    .textFieldStyle(.roundedBorder)
                    .font(.system(size: 12, design: slot.actionType == .shellCommand || slot.actionType == .appleScript ? .monospaced : .default))
                }
                .padding(.leading, 12)
            }
        }
        .padding(10)
        .background(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(Color.primary.opacity(0.025))
        )
    }

    // MARK: - Pestaña 2: Animaciones en el Notch y Apertura/Cierre de la Tapa

    private var notchAndLidTab: some View {
        VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 3) {
                Text(loc.text(es: "Animaciones en el Notch y Tapa del Mac", en: "Notch Animations & Mac Lid FX"))
                    .font(.system(size: 20, weight: .bold))
                Text(loc.text(
                    es: "Elegí qué animación sale del Notch al hacer Tap y activá sonidos graciosos de puerta o un saludo animado con efectos especiales al abrir o cerrar la pantalla.",
                    en: "Pick a Notch animation when tapping your Mac, and enable funny door sounds or an animated special-effects welcome when opening or closing the lid."
                ))
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
            }

            // Tarjeta 1: Animación en el Notch al hacer Tap
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Label(
                        loc.text(es: "Animación de Tap en el Notch", en: "Tap Animation in the Notch"),
                        systemImage: "sparkles"
                    )
                    .font(.system(size: 14, weight: .semibold))
                    Spacer()
                    Toggle("", isOn: $prefs.showNotchAnimation)
                        .labelsHidden()
                        .toggleStyle(.switch)
                        .controlSize(.small)
                }

                Text(loc.text(
                    es: "Cada vez que golpeás el chasis, el Notch cobra vida con el estilo visual que elijas y muestra la acción ejecutada.",
                    en: "Whenever you knock your chassis, the Notch animates with your chosen visual style and displays the triggered action."
                ))
                .font(.system(size: 11.5))
                .foregroundStyle(.secondary)

                LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                    ForEach(TapNotchAnimationStyle.allCases) { style in
                        let isSelected = prefs.notchAnimationStyle == style
                        Button {
                            prefs.notchAnimationStyle = style
                            if !prefs.showNotchAnimation {
                                prefs.showNotchAnimation = true
                            }
                            manager.previewNotchTapAnimation(style: style, side: .left, tapCount: 2)
                        } label: {
                            VStack(alignment: .leading, spacing: 5) {
                                HStack(spacing: 7) {
                                    Image(systemName: style.symbolName)
                                        .font(.system(size: 13, weight: .semibold))
                                        .foregroundStyle(isSelected ? Color.accentColor : Color.secondary)
                                    Text(style.localizedTitle(using: loc))
                                        .font(.system(size: 12.5, weight: .semibold))
                                        .foregroundStyle(.primary)
                                    Spacer()
                                    if isSelected {
                                        Image(systemName: "checkmark.circle.fill")
                                            .font(.system(size: 13))
                                            .foregroundStyle(Color.accentColor)
                                    }
                                }
                                Text(style.localizedSubtitle(using: loc))
                                    .font(.system(size: 10.5))
                                    .foregroundStyle(.secondary)
                                    .lineLimit(2)
                                    .multilineTextAlignment(.leading)
                            }
                            .padding(10)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(
                                RoundedRectangle(cornerRadius: 9, style: .continuous)
                                    .fill(isSelected ? Color.accentColor.opacity(0.13) : Color.primary.opacity(0.03))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                                            .strokeBorder(isSelected ? Color.accentColor.opacity(0.55) : Color.primary.opacity(0.07), lineWidth: 1)
                                    )
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }
                .opacity(prefs.showNotchAnimation ? 1.0 : 0.55)

                HStack(spacing: 8) {
                    Button {
                        manager.previewNotchTapAnimation(style: prefs.notchAnimationStyle, side: .left, tapCount: 1)
                    } label: {
                        Label(loc.text(es: "Probar Izquierda", en: "Preview Left"), systemImage: "play.fill")
                    }
                    .controlSize(.small)

                    Button {
                        manager.previewNotchTapAnimation(style: prefs.notchAnimationStyle, side: .right, tapCount: 2)
                    } label: {
                        Label(loc.text(es: "Probar Derecha", en: "Preview Right"), systemImage: "play.fill")
                    }
                    .controlSize(.small)

                    Spacer()
                }
            }
            .padding(14)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(Color(nsColor: .controlBackgroundColor))
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
                    )
            )

            // Tarjeta 2: Apertura y Cierre del Monitor (Sonido gracioso de puerta + Bienvenida animada)
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Label(
                        loc.text(es: "Al abrir o cerrar el monitor del Mac", en: "When Opening or Closing the Mac Lid"),
                        systemImage: "laptopcomputer"
                    )
                    .font(.system(size: 14, weight: .semibold))
                    Spacer()
                    Toggle("", isOn: $prefs.lidEffectsEnabled)
                        .labelsHidden()
                        .toggleStyle(.switch)
                        .controlSize(.small)
                }

                // Estado del sensor de bisagra en vivo
                lidSensorStatusPill

                Divider()

                // Subsección A: Sonido gracioso de puerta
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Label(
                            loc.text(es: "Sonido gracioso de puerta / bisagra", en: "Funny Door / Hinge Sound"),
                            systemImage: "door.left.hand.open"
                        )
                        .font(.system(size: 13, weight: .semibold))
                        Spacer()
                        Button {
                            manager.previewLidDoorSound(effect: prefs.lidSoundEffect, direction: .opening)
                        } label: {
                            Label(loc.text(es: "Probar abrir", en: "Test Open"), systemImage: "speaker.wave.2.fill")
                        }
                        .controlSize(.small)
                        .disabled(prefs.lidSoundEffect == .none)

                        Button {
                            manager.previewLidDoorSound(effect: prefs.lidSoundEffect, direction: .closing)
                        } label: {
                            Label(loc.text(es: "Probar cerrar", en: "Test Close"), systemImage: "speaker.wave.1.fill")
                        }
                        .controlSize(.small)
                        .disabled(prefs.lidSoundEffect == .none)
                    }

                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 8) {
                        ForEach(TapLidSoundEffect.allCases) { effect in
                            let isSelected = prefs.lidSoundEffect == effect
                            Button {
                                prefs.lidSoundEffect = effect
                                if effect != .none {
                                    manager.previewLidDoorSound(effect: effect, direction: .opening)
                                }
                            } label: {
                                VStack(alignment: .leading, spacing: 4) {
                                    HStack(spacing: 6) {
                                        Image(systemName: effect.symbolName)
                                            .font(.system(size: 12, weight: .semibold))
                                            .foregroundStyle(isSelected ? Color.accentColor : Color.secondary)
                                        Text(effect.localizedTitle(using: loc))
                                            .font(.system(size: 12, weight: .semibold))
                                            .foregroundStyle(.primary)
                                            .lineLimit(1)
                                        Spacer()
                                        if isSelected {
                                            Image(systemName: "checkmark.circle.fill")
                                                .font(.system(size: 12))
                                                .foregroundStyle(Color.accentColor)
                                        }
                                    }
                                    Text(effect.localizedSubtitle(using: loc))
                                        .font(.system(size: 10))
                                        .foregroundStyle(.secondary)
                                        .lineLimit(2)
                                        .multilineTextAlignment(.leading)
                                }
                                .padding(9)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(
                                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                                        .fill(isSelected ? Color.accentColor.opacity(0.13) : Color.primary.opacity(0.03))
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                                .strokeBorder(isSelected ? Color.accentColor.opacity(0.55) : Color.primary.opacity(0.07), lineWidth: 1)
                                        )
                                )
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    if prefs.lidSoundEffect != .none {
                        HStack(spacing: 10) {
                            Text(loc.text(es: "Volumen de la puerta", en: "Door Sound Volume"))
                                .font(.system(size: 11.5, weight: .medium))
                                .foregroundStyle(.secondary)
                            Slider(value: $prefs.lidSoundVolume, in: 0.10...1.00, step: 0.05)
                            Text("\(Int((prefs.lidSoundVolume * 100).rounded()))%")
                                .font(.system(size: 11.5, weight: .semibold, design: .monospaced))
                                .frame(width: 38, alignment: .trailing)
                        }
                    }
                }
                .opacity(prefs.lidEffectsEnabled ? 1.0 : 0.55)

                Divider()

                // Subsección B: Mensaje de bienvenida animado con efectos especiales saliendo del Notch
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Toggle(isOn: $prefs.lidWelcomeEnabled) {
                            Label(
                                loc.text(es: "Mensaje de bienvenida animado desde el Notch", en: "Animated Special-Effects Welcome from Notch"),
                                systemImage: "party.popper.fill"
                            )
                            .font(.system(size: 13, weight: .semibold))
                        }
                        Spacer()
                        Button {
                            manager.showWelcomeMessageInNotch(style: prefs.lidWelcomeStyle, angle: manager.currentLidAngle)
                        } label: {
                            Label(loc.text(es: "Probar bienvenida", en: "Preview Welcome"), systemImage: "sparkles")
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.small)
                    }

                    HStack(spacing: 8) {
                        Text(loc.text(es: "Mensaje personalizado:", en: "Custom message:"))
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundStyle(.secondary)
                        TextField(
                            loc.text(
                                es: "Vacío = saludo automático según la hora (ej. ¡Hola! A romperla hoy 🚀)",
                                en: "Empty = smart time-of-day greeting (e.g. Welcome back! 🚀)"
                            ),
                            text: $prefs.lidWelcomeMessage
                        )
                        .textFieldStyle(.roundedBorder)
                        .font(.system(size: 12))
                    }

                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 8) {
                        ForEach(TapLidWelcomeStyle.allCases) { style in
                            let isSelected = prefs.lidWelcomeStyle == style
                            Button {
                                prefs.lidWelcomeStyle = style
                                manager.showWelcomeMessageInNotch(style: style, angle: manager.currentLidAngle)
                            } label: {
                                VStack(alignment: .leading, spacing: 4) {
                                    HStack(spacing: 6) {
                                        Image(systemName: style.symbolName)
                                            .font(.system(size: 12, weight: .semibold))
                                            .foregroundStyle(isSelected ? Color.accentColor : Color.secondary)
                                        Text(style.localizedTitle(using: loc))
                                            .font(.system(size: 12, weight: .semibold))
                                            .foregroundStyle(.primary)
                                        Spacer()
                                        if isSelected {
                                            Image(systemName: "checkmark.circle.fill")
                                                .font(.system(size: 12))
                                                .foregroundStyle(Color.accentColor)
                                        }
                                    }
                                    Text(style.localizedSubtitle(using: loc))
                                        .font(.system(size: 10))
                                        .foregroundStyle(.secondary)
                                        .lineLimit(2)
                                        .multilineTextAlignment(.leading)
                                }
                                .padding(9)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(
                                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                                        .fill(isSelected ? Color.accentColor.opacity(0.13) : Color.primary.opacity(0.03))
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                                .strokeBorder(isSelected ? Color.accentColor.opacity(0.55) : Color.primary.opacity(0.07), lineWidth: 1)
                                        )
                                )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .opacity(prefs.lidEffectsEnabled && prefs.lidWelcomeEnabled ? 1.0 : 0.55)
            }
            .padding(14)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(Color(nsColor: .controlBackgroundColor))
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
                    )
            )
        }
    }

    private var lidSensorStatusPill: some View {
        let hasLiveAngle = manager.lidHardwareState.supportsLiveAngle
        let angleText: String = {
            if let deg = manager.currentLidAngle {
                let dirLabel: String
                switch manager.lidMovementDirection {
                case .opening: dirLabel = loc.text(es: " · Abriendo", en: " · Opening")
                case .closing: dirLabel = loc.text(es: " · Cerrando", en: " · Closing")
                case .idle: dirLabel = ""
                }
                return loc.text(
                    es: "Sensor de bisagra detectado · Ángulo actual: \(Int(deg.rounded()))°\(dirLabel)",
                    en: "Lid hinge sensor detected · Current angle: \(Int(deg.rounded()))°\(dirLabel)"
                )
            }
            if hasLiveAngle {
                return loc.text(es: "Sensor de ángulo de tapa listo", en: "Lid angle sensor ready")
            }
            return loc.text(
                es: "Modo respaldo: activa la bienvenida al despertar la pantalla o salir de reposo.",
                en: "Fallback mode: triggers welcome animation on screen/system wake."
            )
        }()

        return HStack(spacing: 8) {
            Circle()
                .fill(hasLiveAngle ? Color.green : Color.orange)
                .frame(width: 8, height: 8)
            Text(angleText)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(.secondary)
            Spacer()
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(Color.primary.opacity(0.035))
        )
    }

    // MARK: - Pestaña 3: Precisión y Sensor

    private var precisionTab: some View {
        VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 3) {
                Text(loc.text(es: "Precisión y Sensor", en: "Precision & Sensor"))
                    .font(.system(size: 20, weight: .bold))
                Text(loc.text(
                    es: "Calibrá la sensibilidad del acelerómetro, la precisión anti-falsos positivos y el balance Izquierda/Derecha.",
                    en: "Calibrate accelerometer sensitivity, anti-false-positive strictness, and Left/Right balance."
                ))
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
            }

            liveSensorMonitorCard
            precisionSlidersCard
            behaviorTogglesCard
        }
    }

    private var liveSensorMonitorCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label(loc.text(es: "Monitor del acelerómetro en vivo", en: "Live Accelerometer Monitor"), systemImage: "waveform.path.ecg")
                    .font(.system(size: 14, weight: .semibold))
                Spacer()
                if prefs.isEnabled {
                    Button {
                        manager.restartSensor()
                    } label: {
                        Label(loc.text(es: "Reiniciar sensor", en: "Restart Sensor"), systemImage: "arrow.clockwise")
                            .font(.system(size: 11))
                    }
                    .controlSize(.small)
                } else {
                    Button(loc.text(es: "Activar sensor ahora", en: "Enable Sensor Now")) {
                        manager.setEnabled(true)
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
                }
            }

            // Métricas instantáneas
            HStack(spacing: 12) {
                metricBox(
                    title: loc.text(es: "Fuerza actual", en: "Current Force"),
                    value: String(format: "%.3f g", manager.currentMagnitude),
                    accent: manager.currentMagnitude >= manager.effectiveThreshold ? .green : .primary
                )
                metricBox(
                    title: loc.text(es: "Umbral activo", en: "Active Threshold"),
                    value: String(format: "%.3f g", manager.effectiveThreshold),
                    accent: .orange
                )
                metricBox(
                    title: loc.text(es: "Ruido base", en: "Noise Floor"),
                    value: String(format: "%.4f g", manager.noiseFloor),
                    accent: .secondary
                )
                metricBox(
                    title: loc.text(es: "Eje X (Izq/Der)", en: "X Axis (L/R)"),
                    value: String(format: "%+.3f", manager.currentX),
                    accent: manager.currentX < -0.004 ? .blue : (manager.currentX > 0.004 ? .purple : .secondary)
                )
            }

            // Gráfico de barras en tiempo real + línea de umbral
            GeometryReader { geo in
                let maxScale = max(manager.effectiveThreshold * 2.4, 0.14)
                let thresholdY = geo.size.height * (1.0 - min(max(manager.effectiveThreshold / maxScale, 0.05), 0.95))

                ZStack(alignment: .bottomLeading) {
                    // Línea de umbral
                    Path { path in
                        path.move(to: CGPoint(x: 0, y: thresholdY))
                        path.addLine(to: CGPoint(x: geo.size.width, y: thresholdY))
                    }
                    .stroke(Color.orange.opacity(0.7), style: StrokeStyle(lineWidth: 1, dash: [4, 4]))

                    HStack(alignment: .bottom, spacing: 3) {
                        ForEach(Array(manager.waveformHistory.enumerated()), id: \.offset) { _, value in
                            let ratio = min(max(value / maxScale, 0.03), 1.0)
                            RoundedRectangle(cornerRadius: 2, style: .continuous)
                                .fill(value >= manager.effectiveThreshold ? Color.green : Color.accentColor.opacity(0.65))
                                .frame(height: max(3, geo.size.height * ratio))
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                }
            }
            .frame(height: 68)
            .padding(8)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(Color.black.opacity(0.22))
            )

            // Estado de última detección / rechazo + botones de simulación rápida
            HStack(spacing: 8) {
                if let last = manager.lastDetectedGesture {
                    let slot = prefs.slot(side: last.side, tapCount: last.tapCount)
                    Label(
                        loc.text(
                            es: "Último: \(slot.fullLabel(layout: prefs.layout, using: loc)) (\(String(format: "%.2f g", last.peakMagnitude)))",
                            en: "Last: \(slot.fullLabel(layout: prefs.layout, using: loc)) (\(String(format: "%.2f g", last.peakMagnitude)))"
                        ),
                        systemImage: "checkmark.circle.fill"
                    )
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.green)
                } else if let reject = manager.lastRejectReason {
                    Label(reject, systemImage: "shield.lefthalf.filled")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.orange)
                } else {
                    Text(loc.text(
                        es: "Golpeá suave el borde del MacBook para ver el pico superar la línea naranja.",
                        en: "Lightly knock your MacBook chassis to see the spike cross the orange line."
                    ))
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                }
                Spacer()
            }

            Divider()

            // Simulador rápido para verificar HUD y acciones sin hardware
            HStack(spacing: 6) {
                Text(loc.text(es: "Simular golpe:", en: "Simulate:"))
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.secondary)
                ForEach(1...3, id: \.self) { count in
                    Button(loc.text(es: "Izq ×\(count)", en: "L ×\(count)")) {
                        manager.simulateGesture(side: .left, tapCount: count, executeAction: true)
                    }
                    .controlSize(.mini)
                }
                if prefs.layout == .sides {
                    Divider().frame(height: 14)
                    ForEach(1...3, id: \.self) { count in
                        Button(loc.text(es: "Der ×\(count)", en: "R ×\(count)")) {
                            manager.simulateGesture(side: .right, tapCount: count, executeAction: true)
                        }
                        .controlSize(.mini)
                    }
                }
                Spacer()
            }
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color(nsColor: .controlBackgroundColor))
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
                )
        )
    }

    private func metricBox(title: String, value: String, accent: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.system(size: 10))
                .foregroundStyle(.secondary)
            Text(value)
                .font(.system(size: 13, weight: .semibold, design: .monospaced))
                .foregroundStyle(accent)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(Color.primary.opacity(0.03))
        )
    }

    private var precisionSlidersCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(loc.text(es: "Ajustes de precisión", en: "Precision Tuning"))
                .font(.system(size: 14, weight: .semibold))

            // 1. Sensibilidad
            sliderControl(
                title: loc.text(es: "Sensibilidad del golpe", en: "Knock Sensitivity"),
                valueText: "\(Int((prefs.sensitivity * 100).rounded()))%",
                subtitle: loc.text(
                    es: "Más alto detecta toques muy suaves; más bajo exige golpes más firmes.",
                    en: "Higher detects gentle taps; lower requires firmer knocks."
                ),
                value: $prefs.sensitivity,
                range: 0.10...1.00,
                step: 0.02,
                leftLabel: loc.text(es: "Firme", en: "Firm"),
                rightLabel: loc.text(es: "Muy suave", en: "Very Light")
            )

            Divider()

            // 2. Precisión anti-falsos positivos (SNR)
            sliderControl(
                title: loc.text(es: "Precisión anti-falsos positivos (SNR)", en: "Anti-False-Positive Strictness (SNR)"),
                valueText: String(format: "%.1f×", prefs.snrStrictness),
                subtitle: loc.text(
                    es: "Cuánto debe sobresalir el golpe respecto al ruido/vibración del escritorio.",
                    en: "How much higher a knock must spike above desk vibration noise."
                ),
                value: $prefs.snrStrictness,
                range: 1.2...4.0,
                step: 0.1,
                leftLabel: loc.text(es: "Permisivo", en: "Lenient"),
                rightLabel: loc.text(es: "Estricto", en: "Strict")
            )

            Divider()

            // 3. Ventana de agrupación 1/2/3 golpes
            sliderControl(
                title: loc.text(es: "Ventana para 2 y 3 golpes", en: "Multi-Knock Grouping Window"),
                valueText: "\(Int((prefs.groupingWindow * 1000).rounded())) ms",
                subtitle: loc.text(
                    es: "Tiempo máximo entre golpes seguidos para contarlos como doble o triple golpe.",
                    en: "Maximum pause between consecutive knocks to group them as 2 or 3 knocks."
                ),
                value: $prefs.groupingWindow,
                range: 0.18...0.65,
                step: 0.02,
                leftLabel: loc.text(es: "Rápido", en: "Fast"),
                rightLabel: loc.text(es: "Pausado", en: "Relaxed")
            )

            Divider()

            // 4. Cooldown entre acciones
            sliderControl(
                title: loc.text(es: "Enfriamiento entre acciones", en: "Action Cooldown"),
                valueText: "\(Int((prefs.actionCooldown * 1000).rounded())) ms",
                subtitle: loc.text(
                    es: "Evita disparar dos acciones seguidas por error.",
                    en: "Prevents triggering two actions back-to-back by accident."
                ),
                value: $prefs.actionCooldown,
                range: 0.10...1.50,
                step: 0.05,
                leftLabel: "100 ms",
                rightLabel: "1500 ms"
            )

            Divider()

            // 5. Sesgo lateral Izquierda/Derecha
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text(loc.text(es: "Balance Izquierda / Derecha (Sesgo X)", en: "Left / Right Balance (X Bias)"))
                        .font(.system(size: 12, weight: .semibold))
                    Spacer()
                    Text(String(format: "%+.3f", prefs.sideBias))
                        .font(.system(size: 12, weight: .medium, design: .monospaced))
                        .foregroundStyle(.secondary)
                    if abs(prefs.sideBias) > 0.0005 {
                        Button(loc.text(es: "Centrar", en: "Center")) {
                            prefs.sideBias = 0.0
                        }
                        .controlSize(.mini)
                    }
                }
                Slider(value: $prefs.sideBias, in: -0.020...0.020, step: 0.001)
                HStack {
                    Text(loc.text(es: "← Favorecer Izquierda", en: "← Favor Left"))
                    Spacer()
                    Text(loc.text(es: "Favorecer Derecha →", en: "Favor Right →"))
                }
                .font(.system(size: 10))
                .foregroundStyle(.secondary)
            }
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color(nsColor: .controlBackgroundColor))
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
                )
        )
    }

    private func sliderControl(
        title: String,
        valueText: String,
        subtitle: String,
        value: Binding<Double>,
        range: ClosedRange<Double>,
        step: Double,
        leftLabel: String,
        rightLabel: String
    ) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack {
                Text(title)
                    .font(.system(size: 12, weight: .semibold))
                Spacer()
                Text(valueText)
                    .font(.system(size: 12, weight: .semibold, design: .monospaced))
                    .foregroundStyle(Color.accentColor)
            }
            Text(subtitle)
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
            Slider(value: value, in: range, step: step)
            HStack {
                Text(leftLabel)
                Spacer()
                Text(rightLabel)
            }
            .font(.system(size: 10))
            .foregroundStyle(.secondary)
        }
    }

    private var behaviorTogglesCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(loc.text(es: "Comportamiento y Protección", en: "Behavior & Safeguards"))
                .font(.system(size: 14, weight: .semibold))

            Toggle(
                loc.text(es: "Ignorar golpes mientras escribo en el teclado", en: "Ignore knocks while typing"),
                isOn: $prefs.ignoreWhileTyping
            )
            Toggle(
                loc.text(es: "Invertir detección Izquierda ↔ Derecha", en: "Invert Left ↔ Right side detection"),
                isOn: $prefs.invertSides
            )
            Toggle(
                loc.text(es: "Mostrar cápsula visual (HUD) al detectar un golpe", en: "Show floating HUD capsule on knock"),
                isOn: $prefs.showHUD
            )
            Toggle(
                loc.text(es: "Reproducir sonido sutil de confirmación", en: "Play subtle confirmation sound"),
                isOn: $prefs.soundEnabled
            )
            Toggle(
                loc.text(es: "Activar Tap automáticamente al iniciar MacFileExplorer", en: "Enable Tap automatically on app launch"),
                isOn: $prefs.startEnabledByDefault
            )

            Divider()

            HStack {
                Spacer()
                Button(loc.text(es: "Restaurar valores recomendados", en: "Reset Recommended Defaults")) {
                    prefs.resetDefaults()
                }
            }
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color(nsColor: .controlBackgroundColor))
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
                )
        )
    }

    // MARK: - Pestaña 3: Presets Rápidos

    private var presetsTab: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text(loc.text(es: "Presets rápidos", en: "Quick Presets"))
                        .font(.system(size: 20, weight: .bold))
                    Text(loc.text(
                        es: "Elegí una combinación lista para usar según tu flujo de trabajo. Después podés personalizar cada golpe.",
                        en: "Pick a ready-to-use profile for your workflow. You can customize every knock afterwards."
                    ))
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                }
                Spacer()
            }

            if let banner = appliedPresetBanner {
                HStack(spacing: 8) {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(.green)
                    Text(banner)
                        .font(.system(size: 12, weight: .medium))
                }
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(Color.green.opacity(0.12))
                )
            }

            LazyVGrid(columns: [GridItem(.flexible(), spacing: 14), GridItem(.flexible(), spacing: 14)], spacing: 14) {
                ForEach(TapPreset.allCases) { preset in
                    presetCard(preset)
                }
            }
        }
    }

    private func presetCard(_ preset: TapPreset) -> some View {
        let leftSlots = preset.slots.filter { $0.side == .left }.sorted { $0.tapCount < $1.tapCount }
        let rightSlots = preset.slots.filter { $0.side == .right }.sorted { $0.tapCount < $1.tapCount }

        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: preset.symbolName)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Color.accentColor)
                Text(preset.localizedTitle(using: loc))
                    .font(.system(size: 14, weight: .bold))
                Spacer()
                Button(loc.text(es: "Aplicar", en: "Apply")) {
                    prefs.applyPreset(preset)
                    appliedPresetBanner = loc.text(
                        es: "Se aplicó el preset \"\(preset.localizedTitle(using: loc))\".",
                        en: "Applied \"\(preset.localizedTitle(using: loc))\" preset."
                    )
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
            }

            Divider()

            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(loc.text(es: "Izquierda", en: "Left"))
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(.blue)
                    ForEach(leftSlots) { s in
                        Text("×\(s.tapCount) \(s.actionType.localizedTitle(using: loc))")
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                VStack(alignment: .leading, spacing: 4) {
                    Text(loc.text(es: "Derecha", en: "Right"))
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(.purple)
                    ForEach(rightSlots) { s in
                        Text("×\(s.tapCount) \(s.actionType.localizedTitle(using: loc))")
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color(nsColor: .controlBackgroundColor))
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
                )
        )
    }
}
