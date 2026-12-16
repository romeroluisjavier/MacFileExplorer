import AppKit
import SwiftUI

@MainActor
public final class MenuBarSettingsWindowController {
    public static let shared = MenuBarSettingsWindowController()
    private var window: NSWindow?

    public func show() {
        let loc = LocalizationManager.shared
        if let existing = window {
            existing.contentView = NSHostingView(rootView: MenuBarSettingsView())
            existing.title = loc.text(es: "Barra de Menús, Temas y Privacidad", en: "Menu Bar, Themes & Privacy")
            existing.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            return
        }
        let created = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 620, height: 640),
            styleMask: [.titled, .closable, .miniaturizable],
            backing: .buffered,
            defer: false
        )
        created.title = loc.text(es: "Barra de Menús, Temas y Privacidad", en: "Menu Bar, Themes & Privacy")
        created.isReleasedWhenClosed = false
        created.center()
        created.contentView = NSHostingView(rootView: MenuBarSettingsView())
        created.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        window = created
    }
}

/// Ventana unificada de Personalización de Barra de Menús (#17–#20), Temas Visuales (#23) y Modo Privacidad (#24).
public struct MenuBarSettingsView: View {
    @Bindable private var prefs = MenuBarPreferences.shared
    @Bindable private var themePrefs = AppThemePreferences.shared
    @Bindable private var privacyManager = PrivacyPresentationManager.shared
    @Bindable private var loc = LocalizationManager.shared
    @Environment(\.dismiss) private var dismiss

    public init() {}

    public var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Image(systemName: "menubar.rectangle")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(Color.accentColor)
                VStack(alignment: .leading, spacing: 1) {
                    Text(loc.text(es: "Barra de Menús, Temas y Privacidad", en: "Menu Bar, Themes & Privacy"))
                        .font(.system(size: 14, weight: .bold))
                    Text(loc.text(
                        es: "Organizá íconos tipo Bartender, personalizá la barra superior y elegí tu tema",
                        en: "Organize menu bar icons like Bartender, style the top bar & pick your theme"
                    ))
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                }
                Spacer()
                Button(loc.text(es: "Listo", en: "Done")) { dismiss() }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 11)
            .background(.bar)

            Divider()

            Form {
                Section(loc.text(es: "Organizador de Íconos (tipo Bartender / Ice)", en: "Icon Organizer (Bartender / Ice Style)")) {
                    Toggle(
                        loc.text(es: "Activar divisor para ocultar íconos secundarios", en: "Enable divider to hide secondary menu bar icons"),
                        isOn: Binding(
                            get: { prefs.isOrganizerEnabled },
                            set: { v in
                                prefs.isOrganizerEnabled = v
                                MenuBarOrganizerManager.shared.syncState()
                            }
                        )
                    )
                    if prefs.isOrganizerEnabled {
                        HStack {
                            Button(loc.text(
                                es: prefs.isCollapsed ? "Mostrar íconos ocultos ahora" : "Ocultar íconos ahora",
                                en: prefs.isCollapsed ? "Show Hidden Icons Now" : "Hide Secondary Icons Now"
                            )) {
                                MenuBarOrganizerManager.shared.toggleCollapsed()
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.small)

                            Button(loc.text(es: "Restablecer «|»", en: "Reset \"|\"")) {
                                MenuBarOrganizerManager.shared.resetDividerPositions()
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.small)

                            Spacer()

                            Stepper(
                                prefs.autoCollapseSeconds <= 0
                                    ? loc.text(es: "Auto-ocultar: Manual", en: "Auto-collapse: Manual")
                                    : loc.text(es: "Auto-ocultar: \(Int(prefs.autoCollapseSeconds)) s", en: "Auto-collapse: \(Int(prefs.autoCollapseSeconds)) s"),
                                value: $prefs.autoCollapseSeconds,
                                in: 0...30,
                                step: 1
                            )
                            .font(.system(size: 11.5))
                        }

                        Toggle(loc.text(es: "Ocultar automáticamente al usar Zoom / Meet / Teams", en: "Auto-hide during Zoom / Meet / Teams"), isOn: $prefs.autoHideOnScreenShare)
                        Toggle(loc.text(es: "Colapsar automáticamente al usar solo pantalla del MacBook", en: "Auto-collapse on built-in MacBook display"), isOn: $prefs.autoCompactOnBuiltIn)

                        Divider()

                        VStack(alignment: .leading, spacing: 6) {
                            Text(loc.text(es: "Íconos visibles por pantalla:", en: "Visible Icons per Display:"))
                                .font(.system(size: 11.5, weight: .semibold))
                            ForEach(connectedDisplays, id: \.id) { display in
                                HStack(spacing: 8) {
                                    Image(systemName: display.isBuiltIn ? "laptopcomputer" : "display")
                                        .foregroundStyle(.secondary)
                                    Text(display.name)
                                        .font(.system(size: 11.5))
                                        .lineLimit(1)
                                    Spacer()
                                    let currentMax = prefs.perDisplayMaxVisibleIcons(for: display.id)
                                    Picker("", selection: Binding(
                                        get: { currentMax },
                                        set: { newVal in
                                            prefs.setPerDisplayMaxVisibleIcons(newVal, for: display.id)
                                            MenuBarOrganizerManager.shared.evaluateAutomaticProfiles()
                                        }
                                    )) {
                                        Text(loc.text(es: "Todos", en: "All")).tag(0)
                                        ForEach(1...15, id: \.self) { count in
                                            Text(loc.text(es: "Máx. \(count) íconos", en: "Max \(count) icons")).tag(count)
                                        }
                                    }
                                    .labelsHidden()
                                    .frame(width: 140)
                                }
                            }
                            Text(loc.text(
                                es: "Cómo funciona: dejá «» visible a la derecha, expandilo para ver el separador «|» y mantené ⌘ mientras arrastrás «|» (o tus íconos) para elegir qué queda oculto a la izquierda de «|».",
                                en: "How it works: keep «» on the right, expand to see the \"|\" divider, then hold ⌘ and drag \"|\" (or icons) to choose which icons hide to the left of \"|\"."
                            ))
                            .font(.system(size: 10.5))
                            .foregroundStyle(.secondary)
                        }
                    }
                }

                Section(loc.text(es: "Personalización Visual de la Barra Superior", en: "Menu Bar Visual Styling")) {
                    Picker(loc.text(es: "Estilo visual", en: "Visual Style"), selection: Binding(
                        get: { prefs.visualStyle },
                        set: { v in
                            prefs.visualStyle = v
                            MenuBarOrganizerManager.shared.syncVisualOverlayWindows()
                        }
                    )) {
                        ForEach(MenuBarVisualStyle.allCases) { st in
                            Text(st.localizedTitle(using: loc)).tag(st)
                        }
                    }

                    if prefs.visualStyle != .none {
                        HStack(spacing: 12) {
                            Text(loc.text(es: "Color de tinte:", en: "Tint color:"))
                            ForEach(["0A84FF", "6366F1", "10B981", "F59E0B", "EC4899", "FFFFFF"], id: \.self) { hex in
                                Button {
                                    prefs.tintHex = hex
                                    MenuBarOrganizerManager.shared.syncVisualOverlayWindows()
                                } label: {
                                    Circle()
                                        .fill(Color(nsColor: OfficeColorCodec.nsColor(fromHex: hex) ?? .systemBlue))
                                        .frame(width: 18, height: 18)
                                        .overlay(Circle().strokeBorder(.primary.opacity(prefs.tintHex == hex ? 0.9 : 0.2), lineWidth: prefs.tintHex == hex ? 2 : 0.6))
                                }
                                .buttonStyle(.plain)
                            }
                        }

                        Slider(value: Binding(
                            get: { prefs.tintOpacity },
                            set: { v in
                                prefs.tintOpacity = v
                                MenuBarOrganizerManager.shared.syncVisualOverlayWindows()
                            }
                        ), in: 0.05...0.55) {
                            Text(loc.text(es: "Intensidad", en: "Intensity"))
                        }

                        Toggle(loc.text(es: "Sombra sutil", en: "Subtle drop shadow"), isOn: Binding(
                            get: { prefs.showShadow },
                            set: { v in
                                prefs.showShadow = v
                                MenuBarOrganizerManager.shared.syncVisualOverlayWindows()
                            }
                        ))
                    }

                    Picker(loc.text(es: "Espaciado entre íconos de macOS", en: "macOS Icon Spacing"), selection: Binding(
                        get: { prefs.spacingPreset },
                        set: { v in
                            MenuBarOrganizerManager.shared.applyIconSpacingPreset(v, restartSystemUIServer: true)
                        }
                    )) {
                        ForEach(MenuBarIconSpacingPreset.allCases) { sp in
                            Text(sp.localizedTitle(using: loc)).tag(sp)
                        }
                    }
                    Text(loc.text(
                        es: "Reinicia ControlCenter y SystemUIServer al instante. Las apps de terceros aplican el nuevo espaciado al reiniciarse.",
                        en: "Restarts ControlCenter & SystemUIServer immediately. Third-party apps apply the new spacing on relaunch."
                    ))
                    .font(.system(size: 10.5))
                    .foregroundStyle(.secondary)
                }

                Section(loc.text(es: "Tema Visual de MacFileExplorer", en: "MacFileExplorer Visual Theme")) {
                    Picker(loc.text(es: "Tema", en: "Theme"), selection: $themePrefs.preset) {
                        ForEach(AppVisualThemePreset.allCases) { p in
                            Text(p.localizedTitle(using: loc)).tag(p)
                        }
                    }
                    Toggle(loc.text(es: "Color de acento personalizado", en: "Custom Accent Color"), isOn: $themePrefs.customAccentEnabled)
                    if themePrefs.customAccentEnabled {
                        HStack(spacing: 10) {
                            ForEach(["0A84FF", "7C3AED", "10B981", "F97316", "EF4444", "EC4899"], id: \.self) { hex in
                                Button {
                                    themePrefs.customAccentHex = hex
                                } label: {
                                    Circle()
                                        .fill(Color(nsColor: OfficeColorCodec.nsColor(fromHex: hex) ?? .systemBlue))
                                        .frame(width: 20, height: 20)
                                        .overlay(Circle().strokeBorder(.primary.opacity(themePrefs.customAccentHex == hex ? 0.9 : 0.2), lineWidth: themePrefs.customAccentHex == hex ? 2 : 0.6))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }

                Section(loc.text(es: "Modo Privacidad / Presentación (1 Clic)", en: "Privacy / Presentation Mode (1-Click)")) {
                    Toggle(
                        loc.text(es: "Modo Privacidad activo (oculta portapapeles, íconos y animaciones)", en: "Privacy Mode active (hides clipboard, menu icons & animations)"),
                        isOn: Binding(
                            get: { privacyManager.isPrivacyModeActive },
                            set: { on in
                                if on { privacyManager.activate() } else { privacyManager.deactivate() }
                            }
                        )
                    )
                }
            }
            .formStyle(.grouped)
        }
        .frame(width: 580, height: 650)
    }

    private struct DisplayOption {
        let id: UInt32
        let name: String
        let isBuiltIn: Bool
    }

    private var connectedDisplays: [DisplayOption] {
        NSScreen.screens.enumerated().map { idx, screen in
            let num = (screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value ?? UInt32(idx + 1)
            let isBuiltIn = CGDisplayIsBuiltin(num) != 0
            let w = Int(screen.frame.width)
            let h = Int(screen.frame.height)
            let base = screen.localizedName.isEmpty ? "Display \(idx + 1)" : screen.localizedName
            return DisplayOption(id: num, name: "\(base) (\(w)×\(h))", isBuiltIn: isBuiltIn)
        }
    }
}
