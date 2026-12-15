import AppKit
import SwiftUI

// MARK: - Controlador Singleton de la Ventana de Configuración de Animaciones

/// Controlador nativo de la ventana **Animaciones de escritorio / Desktop Animations Settings**.
/// Libera el árbol SwiftUI (`contentView = nil`) al cerrarse para mantener 0% de consumo en reposo.
@MainActor
public final class DesktopAnimationsSettingsWindowController: NSObject, NSWindowDelegate {
    public static let shared = DesktopAnimationsSettingsWindowController()

    private var window: NSWindow?

    private override init() {
        super.init()
    }

    public func show() {
        let title = localizedWindowTitle()
        NSApplication.shared.activate(ignoringOtherApps: true)

        if let existing = window {
            existing.title = title
            existing.contentView = NSHostingView(rootView: DesktopAnimationsSettingsView())
            existing.makeKeyAndOrderFront(nil)
            return
        }

        let created = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 720, height: 640),
            styleMask: [.titled, .closable, .resizable, .miniaturizable],
            backing: .buffered,
            defer: false
        )
        created.delegate = self
        created.title = title
        created.minSize = NSSize(width: 640, height: 520)
        created.titlebarAppearsTransparent = true
        created.isReleasedWhenClosed = false
        created.tabbingMode = .disallowed
        created.contentView = NSHostingView(rootView: DesktopAnimationsSettingsView())
        created.center()
        created.makeKeyAndOrderFront(nil)
        self.window = created
    }

    public func close() {
        window?.close()
    }

    public func refreshLocalizedTitle() {
        window?.title = localizedWindowTitle()
    }

    public func windowWillClose(_ notification: Notification) {
        window?.contentView = nil
    }

    private func localizedWindowTitle() -> String {
        LocalizationManager.shared.text(
            es: "Configuración de Animaciones",
            en: "Animations Settings"
        )
    }
}

// MARK: - Vista Principal de Configuración de Animaciones

public struct DesktopAnimationsSettingsView: View {
    @Bindable private var prefs = DesktopAnimationsPreferences.shared
    @Bindable private var loc = LocalizationManager.shared

    @ViewState private var hoveredScene: DesktopWeatherScene? = nil
    @ViewState private var actionFeedback: String? = nil
    @ViewState private var feedbackTask: Task<Void, Never>? = nil

    public init() {}

    private var activeSceneColor: Color {
        Self.color(fromHex: prefs.weatherScene.accentColorHex)
    }

    private var isActivelyRunning: Bool {
        prefs.isEnabled && !prefs.isPaused
    }

    public var body: some View {
        VStack(spacing: 0) {
            heroHeaderBar

            Divider()

            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    weatherSceneGridCard
                    formula1Card
                    cursorAnimationCard
                    intensityAndPhysicsCard
                    stringLightsCard
                    desktopToysCard
                    displayAndPerformanceCard
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 18)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .background(Color(nsColor: .controlBackgroundColor).opacity(0.32))

            Divider()

            footerBar
        }
        .frame(minWidth: 640, minHeight: 520)
        .onDisappear {
            feedbackTask?.cancel()
            feedbackTask = nil
        }
    }

    // MARK: - Top Hero Bar

    private var heroHeaderBar: some View {
        VStack(spacing: 12) {
            HStack(spacing: 14) {
                ZStack {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [
                                    activeSceneColor,
                                    activeSceneColor.opacity(0.65)
                                ],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .frame(width: 42, height: 42)
                        .shadow(color: activeSceneColor.opacity(0.32), radius: 6, y: 2)

                    Image(systemName: prefs.isEnabled ? prefs.weatherScene.systemImage : "sparkles")
                        .font(.system(size: 19, weight: .semibold))
                        .foregroundStyle(.white)
                }

                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 8) {
                        Text(loc.text(es: "Animaciones de escritorio", en: "Desktop Animations"))
                            .font(.system(size: 16, weight: .bold))

                        statusBadge
                    }

                    Text(
                        loc.text(
                            es: "Clima con física en vivo sobre tus ventanas, luces colgantes, cursor animado y adornos.",
                            en: "Live simulated-physics weather over your windows, string lights, animated cursor & toys."
                        )
                    )
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                }

                Spacer(minLength: 10)

                HStack(spacing: 10) {
                    Button {
                        prefs.isPaused.toggle()
                    } label: {
                        Label(
                            prefs.isPaused
                                ? loc.text(es: "Reanudar", en: "Resume")
                                : loc.text(es: "Pausar", en: "Pause"),
                            systemImage: prefs.isPaused ? "play.fill" : "pause.fill"
                        )
                        .font(.system(size: 12, weight: .medium))
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.regular)
                    .disabled(!prefs.isEnabled)

                    Toggle(isOn: $prefs.isEnabled) {
                        Text(loc.text(es: "Activar", en: "Enable"))
                            .font(.system(size: 12, weight: .semibold))
                    }
                    .toggleStyle(.switch)
                    .controlSize(.regular)
                }
            }

            HStack(spacing: 8) {
                interactiveActionButton(
                    title: loc.text(es: "Agitar esfera", en: "Shake Globe"),
                    icon: "sparkles",
                    tint: .cyan
                ) {
                    DesktopAnimationsManager.shared.triggerSnowGlobe()
                    showFeedback(loc.text(es: "¡Esfera agitada!", en: "Snow globe shaken!"))
                }

                interactiveActionButton(
                    title: loc.text(es: "Enviar quitanieves", en: "Send Plough"),
                    icon: "car.side.fill",
                    tint: .orange
                ) {
                    DesktopAnimationsManager.shared.triggerSnowplough()
                    showFeedback(loc.text(es: "Quitanieves en camino", en: "Snowplough dispatched"))
                }

                interactiveActionButton(
                    title: loc.text(es: "Barrer todo", en: "Brush Off"),
                    icon: "wind",
                    tint: .indigo
                ) {
                    DesktopAnimationsManager.shared.triggerBrushOffAll()
                    showFeedback(loc.text(es: "Acumulaciones barridas", en: "All drifts brushed off"))
                }

                interactiveActionButton(
                    title: loc.text(es: "Largada F1", en: "Launch F1"),
                    icon: "flag.checkered",
                    tint: .red,
                    requiresActive: false
                ) {
                    DesktopAnimationsManager.shared.triggerFormula1Burst()
                    showFeedback(loc.text(es: "¡Autos F1 en pista!", en: "F1 Grid Race launched!"))
                }

                Spacer()

                if let feedback = actionFeedback {
                    HStack(spacing: 5) {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 11))
                            .foregroundStyle(.green)
                        Text(feedback)
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(.secondary)
                    }
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4)
                    .background(
                        Capsule()
                            .fill(Color(nsColor: .controlBackgroundColor))
                            .overlay(
                                Capsule()
                                    .stroke(Color.primary.opacity(0.08), lineWidth: 1)
                            )
                    )
                    .transition(.opacity)
                }
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 14)
        .padding(.bottom, 13)
        .background(
            LinearGradient(
                colors: [
                    activeSceneColor.opacity(prefs.isEnabled ? 0.12 : 0.04),
                    Color(nsColor: .windowBackgroundColor).opacity(0.95)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        )
    }

    private var statusBadge: some View {
        let label: String
        let dotColor: Color
        if !prefs.isEnabled {
            label = loc.text(es: "Desactivado", en: "Off")
            dotColor = .secondary
        } else if prefs.isPaused {
            label = loc.text(es: "En pausa", en: "Paused")
            dotColor = .orange
        } else {
            label = prefs.weatherScene.localizedTitle(using: loc)
            dotColor = activeSceneColor
        }

        return HStack(spacing: 5) {
            Circle()
                .fill(dotColor)
                .frame(width: 6, height: 6)
            Text(label)
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundStyle(prefs.isEnabled ? .primary : .secondary)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 2.5)
        .background(
            Capsule()
                .fill(dotColor.opacity(0.14))
        )
    }

    private func interactiveActionButton(
        title: String,
        icon: String,
        tint: Color,
        requiresActive: Bool = true,
        action: @escaping () -> Void
    ) -> some View {
        let enabled = requiresActive ? isActivelyRunning : true
        return Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: icon)
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(enabled ? tint : .secondary)
                Text(title)
                    .font(.system(size: 11.5, weight: .medium))
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(Color(nsColor: .controlBackgroundColor))
                    .overlay(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .stroke(
                                enabled ? tint.opacity(0.32) : Color.primary.opacity(0.08),
                                lineWidth: 1
                            )
                    )
            )
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .opacity(enabled ? 1.0 : 0.5)
    }

    // MARK: - 1. Weather Scene Postcard Grid

    private var weatherSceneGridCard: some View {
        settingsCard(
            title: loc.text(es: "Escenas climáticas", en: "Weather Scenes"),
            subtitle: loc.text(
                es: "Elegí una atmósfera o apaga el clima para usar solo el mouse, F1, luces o adornos.",
                en: "Pick an atmosphere or turn weather off to run Mouse, F1, Lights, or Toys on their own."
            ),
            icon: "cloud.sun.rain.fill",
            accent: activeSceneColor
        ) {
            VStack(alignment: .leading, spacing: 12) {
                toggleRow(
                    title: loc.text(es: "Activar animaciones climáticas", en: "Enable Weather Animations"),
                    subtitle: loc.text(
                        es: "Podés desactivar el clima y dejar encendidos Fórmula 1, el mouse o los adornos por separado.",
                        en: "You can switch Weather off while keeping Formula 1, Mouse effects, or Desktop Toys active."
                    ),
                    isOn: $prefs.weatherEnabled
                )

                let columns = Array(repeating: GridItem(.flexible(), spacing: 10), count: 4)
                LazyVGrid(columns: columns, spacing: 10) {
                    ForEach(DesktopWeatherScene.allCases) { scene in
                        weatherPostcard(for: scene)
                    }
                }
                .opacity(prefs.weatherEnabled ? 1.0 : 0.62)
            }
        }
    }

    // MARK: - 1B. Formula 1 Racing Card

    private var formula1Card: some View {
        settingsCard(
            title: loc.text(es: "Fórmula 1 (Ventanas y Pista inferior)", en: "Formula 1 Racing (Windows & Track)"),
            subtitle: loc.text(
                es: "Monoplazas a toda velocidad recorriendo los bordes superiores de tus ventanas y la base de la pantalla.",
                en: "Open-wheel F1 race cars tearing across open window tops and along the bottom of your screen."
            ),
            icon: "flag.checkered",
            accent: .red
        ) {
            VStack(alignment: .leading, spacing: 12) {
                toggleRow(
                    title: loc.text(es: "Activar autos de Fórmula 1", en: "Enable Formula 1 Cars"),
                    subtitle: loc.text(
                        es: "Funciona solo o combinado con cualquier clima; acercar el mouse activa el DRS y turbo.",
                        en: "Runs standalone or alongside any weather; hovering near a car triggers DRS boost."
                    ),
                    isOn: $prefs.isFormula1Enabled
                )

                Divider()

                VStack(alignment: .leading, spacing: 10) {
                    toggleRow(
                        title: loc.text(es: "Autos pasando por arriba de las ventanas", en: "Cars racing across window tops"),
                        subtitle: loc.text(
                            es: "Se lanzan desde los bordes de tus ventanas y saltan hacia ventanas inferiores o a la pista.",
                            en: "Race across open window titlebars, plow through snow, and leap onto lower windows."
                        ),
                        isOn: $prefs.formula1CarsOnWindows
                    )

                    toggleRow(
                        title: loc.text(es: "Autos pasando abajo en la pantalla", en: "Cars racing along screen bottom"),
                        subtitle: loc.text(
                            es: "Carriles rápidos en ambos sentidos a lo largo de la base del monitor.",
                            en: "High-speed dual-lane racing back and forth along the bottom edge of your screen."
                        ),
                        isOn: $prefs.formula1CarsAtBottom
                    )

                    toggleRow(
                        title: loc.text(es: "Chispas de titanio y estela DRS", en: "Titanium sparks & DRS wake"),
                        isOn: $prefs.formula1ShowSparks
                    )

                    sliderRow(
                        title: loc.text(es: "Cantidad de autos en pista", en: "Cars on track"),
                        valueText: "\(prefs.formula1CarCount)",
                        value: Binding(
                            get: { Double(prefs.formula1CarCount) },
                            set: { prefs.formula1CarCount = Int($0.rounded()) }
                        ),
                        range: 1.0...10.0
                    )

                    sliderRow(
                        title: loc.text(es: "Velocidad de carrera", en: "Race speed"),
                        valueText: String(format: "%.2fx", prefs.formula1SpeedScale),
                        value: $prefs.formula1SpeedScale,
                        range: 0.5...2.0
                    )

                    HStack {
                        Spacer()
                        Button {
                            DesktopAnimationsManager.shared.triggerFormula1Burst()
                            showFeedback(loc.text(es: "¡Largada F1 lanzada!", en: "F1 Grid Race launched!"))
                        } label: {
                            Label(
                                loc.text(es: "Lanzar largada de 6 autos F1", en: "Launch 6-Car F1 Grid Race"),
                                systemImage: "flag.checkered.2.crossed"
                            )
                            .font(.system(size: 12, weight: .semibold))
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(.red)
                        .controlSize(.small)
                    }
                }
                .opacity(prefs.isFormula1Enabled ? 1.0 : 0.65)
            }
        }
    }

    private func weatherPostcard(for scene: DesktopWeatherScene) -> some View {
        let isSelected = prefs.weatherScene == scene
        let isHovered = hoveredScene == scene
        let accent = Self.color(fromHex: scene.accentColorHex)

        return Button {
            prefs.weatherScene = scene
            if !prefs.weatherEnabled {
                prefs.weatherEnabled = true
            }
            if !prefs.isEnabled {
                prefs.isEnabled = true
            }
            if prefs.isPaused {
                prefs.isPaused = false
            }
        } label: {
            VStack(alignment: .leading, spacing: 7) {
                HStack(alignment: .top) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(accent.opacity(isSelected ? 0.28 : 0.16))
                            .frame(width: 30, height: 30)

                        Image(systemName: scene.systemImage)
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(accent)
                    }

                    Spacer(minLength: 4)

                    if isSelected {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(accent)
                    } else if scene.supportsWindowAccumulation {
                        Image(systemName: "square.tophalf.filled")
                            .font(.system(size: 10))
                            .foregroundStyle(.secondary.opacity(0.65))
                            .help(loc.text(es: "Se acumula sobre ventanas", en: "Accumulates on windows"))
                    } else if scene.supportsWindowSplashes {
                        Image(systemName: "drop.fill")
                            .font(.system(size: 10))
                            .foregroundStyle(.secondary.opacity(0.65))
                            .help(loc.text(es: "Salpica sobre ventanas", en: "Splashes on windows"))
                    }
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text(scene.localizedTitle(using: loc))
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.primary)
                        .lineLimit(1)

                    Text(scene.localizedSubtitle(using: loc))
                        .font(.system(size: 10.5))
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: 0)
            }
            .padding(10)
            .frame(maxWidth: .infinity, minHeight: 88, alignment: .topLeading)
            .background(
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [
                                accent.opacity(isSelected ? 0.18 : (isHovered ? 0.10 : 0.05)),
                                Color(nsColor: .controlBackgroundColor).opacity(0.95)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
            )
            .overlay(
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .stroke(
                        isSelected
                            ? accent
                            : (isHovered ? accent.opacity(0.45) : Color.primary.opacity(0.08)),
                        lineWidth: isSelected ? 2 : 1
                    )
            )
            .shadow(
                color: isSelected ? accent.opacity(0.22) : .clear,
                radius: 5,
                y: 2
            )
            .contentShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
        }
        .buttonStyle(.plain)
        .onHover { hovering in
            hoveredScene = hovering ? scene : (hoveredScene == scene ? nil : hoveredScene)
        }
    }

    // MARK: - 2. Mouse / Cursor Weather Animation Card

    private var cursorAnimationCard: some View {
        settingsCard(
            title: loc.text(es: "Animación del cursor del mouse", en: "Mouse Cursor Animation"),
            subtitle: loc.text(
                es: "Activá efectos en el puntero de forma independiente o siguiendo el clima activo.",
                en: "Enable motion effects around your pointer on its own or following the active weather."
            ),
            icon: "cursorarrow.motionlines",
            accent: activeSceneColor
        ) {
            VStack(alignment: .leading, spacing: 12) {
                toggleRow(
                    title: loc.text(es: "Activar animación en el mouse (independiente)", en: "Enable Mouse Cursor Animation (Independent)"),
                    subtitle: loc.text(
                        es: "Funciona aunque apagues el clima. Sumá estelas, destellos, chispas F1 o luciérnagas al mover el puntero.",
                        en: "Works even with Weather off. Adds trails, glints, F1 sparks, or orbiting fireflies to your cursor."
                    ),
                    isOn: $prefs.cursorAnimationEnabled
                )

                HStack {
                    Text(loc.text(es: "Estilo de animación del cursor", en: "Cursor Effect Style"))
                        .font(.system(size: 12.5, weight: .medium))

                    Spacer()

                    Picker("", selection: $prefs.cursorEffectStyle) {
                        ForEach(DesktopCursorEffectStyle.allCases) { style in
                            Label(style.localizedTitle(using: loc), systemImage: style.systemImage)
                                .tag(style)
                        }
                    }
                    .labelsHidden()
                    .frame(width: 245)
                }
                .disabled(!prefs.cursorAnimationEnabled)
                .opacity(prefs.cursorAnimationEnabled ? 1.0 : 0.55)

                // Badge en vivo con el efecto del cursor activo
                HStack(spacing: 10) {
                    ZStack {
                        Circle()
                            .fill(activeSceneColor.opacity(0.18))
                            .frame(width: 28, height: 28)
                        Image(systemName: prefs.cursorEffectStyle == .followWeather ? prefs.weatherScene.systemImage : prefs.cursorEffectStyle.systemImage)
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(activeSceneColor)
                    }

                    VStack(alignment: .leading, spacing: 2) {
                        Text(
                            prefs.cursorEffectStyle == .followWeather
                                ? loc.text(
                                    es: "Efecto activo para \(prefs.weatherScene.localizedTitle(using: loc))",
                                    en: "Active cursor effect for \(prefs.weatherScene.localizedTitle(using: loc))"
                                )
                                : prefs.cursorEffectStyle.localizedTitle(using: loc)
                        )
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(activeSceneColor)

                        Text(
                            prefs.cursorEffectStyle == .followWeather
                                ? prefs.weatherScene.localizedCursorEffectDescription(using: loc)
                                : loc.text(
                                    es: "Efecto independiente activo sobre el puntero del mouse.",
                                    en: "Independent cursor effect active around your mouse pointer."
                                )
                        )
                            .font(.system(size: 11.5))
                            .foregroundStyle(.primary)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    Spacer(minLength: 0)
                }
                .padding(10)
                .background(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(activeSceneColor.opacity(0.08))
                        .overlay(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .stroke(activeSceneColor.opacity(0.24), lineWidth: 1)
                        )
                )
                .opacity(prefs.cursorAnimationEnabled ? 1.0 : 0.55)

                sliderRow(
                    title: loc.text(es: "Intensidad de la estela del cursor", en: "Cursor trail intensity"),
                    valueText: "\(Int((prefs.cursorTrailIntensity * 100).rounded()))%",
                    value: $prefs.cursorTrailIntensity,
                    range: 0.3...2.0
                )
                .disabled(!prefs.cursorAnimationEnabled)
                .opacity(prefs.cursorAnimationEnabled ? 1.0 : 0.5)

                Divider()

                toggleRow(
                    title: loc.text(es: "Tirar nieve acumulada con el mouse", en: "Knock accumulated snow off with mouse"),
                    subtitle: loc.text(
                        es: "Al pasar el cursor sobre la nieve, hojas o pétalos arriba de las ventanas, salen volando y caen abajo.",
                        en: "Swiping your pointer across settled snow, leaves, or petals on window tops knocks clumps flying down."
                    ),
                    isOn: $prefs.brushDriftsWithMouse
                )
            }
        }
    }

    // MARK: - 3. Intensity & Simulated Physics Card

    private var intensityAndPhysicsCard: some View {
        settingsCard(
            title: loc.text(es: "Intensidad y física simulada", en: "Intensity & Simulated Physics"),
            subtitle: loc.text(
                es: "Ajustá densidad, velocidad, viento y cómo interactúa el clima con tus ventanas.",
                en: "Fine-tune density, gravity, wind, and how weather interacts with your windows."
            ),
            icon: "slider.horizontal.3",
            accent: .blue
        ) {
            VStack(alignment: .leading, spacing: 13) {
                HStack {
                    Text(loc.text(es: "Nivel de intensidad", en: "Intensity Preset"))
                        .font(.system(size: 12.5, weight: .medium))

                    Spacer()

                    Picker("", selection: $prefs.intensity) {
                        ForEach(DesktopAnimationIntensity.allCases) { level in
                            Text(level.localizedTitle(using: loc)).tag(level)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.segmented)
                    .frame(width: 260)
                }

                Divider()

                VStack(spacing: 11) {
                    sliderRow(
                        title: loc.text(es: "Densidad de partículas", en: "Density"),
                        valueText: "\(Int((prefs.densityScale * 100).rounded()))%",
                        value: $prefs.densityScale,
                        range: 0.3...2.0
                    )

                    sliderRow(
                        title: loc.text(es: "Velocidad / Gravedad", en: "Speed / Gravity"),
                        valueText: String(format: "%.2fx", prefs.speedScale),
                        value: $prefs.speedScale,
                        range: 0.4...2.0
                    )

                    windSliderRow

                    sliderRow(
                        title: loc.text(es: "Tamaño de partículas", en: "Particle Size"),
                        valueText: "\(Int((prefs.particleSizeScale * 100).rounded()))%",
                        value: $prefs.particleSizeScale,
                        range: 0.6...1.6
                    )

                    sliderRow(
                        title: loc.text(es: "Altura máxima de acumulación", en: "Max Drift Height"),
                        valueText: "\(Int(prefs.maxDriftHeight.rounded())) pt",
                        value: $prefs.maxDriftHeight,
                        range: 10.0...54.0
                    )
                }

                Divider()

                VStack(alignment: .leading, spacing: 10) {
                    toggleRow(
                        title: loc.text(es: "Acumular sobre los bordes de las ventanas", en: "Accumulate on window edges"),
                        subtitle: loc.text(
                            es: "La nieve, hojas, pétalos y confeti descansan sobre el borde superior de cada ventana.",
                            en: "Snow, leaves, petals, and confetti settle along the top edge of your open windows."
                        ),
                        isOn: $prefs.accumulateOnWindows
                    )

                    toggleRow(
                        title: loc.text(es: "Acumular en la base de la pantalla", en: "Accumulate at screen bottom"),
                        subtitle: loc.text(
                            es: "Crea montículos suaves a lo largo del borde inferior de tu monitor.",
                            en: "Builds gentle sculpted drifts along the bottom edge of your display."
                        ),
                        isOn: $prefs.accumulateAtScreenBottom
                    )

                    toggleRow(
                        title: loc.text(es: "Agitar una ventana para soltar acumulación", en: "Shake window to drop clumps"),
                        subtitle: loc.text(
                            es: "Al mover o sacudir una ventana, las partículas acumuladas caen por gravedad.",
                            en: "Dragging or shaking a window dislodges settled drifts into falling clumps."
                        ),
                        isOn: $prefs.reactToWindowShake
                    )

                    toggleRow(
                        title: loc.text(es: "Tinte cromático según la hora del día", en: "Time-of-day warm color tint"),
                        subtitle: loc.text(
                            es: "Aplica tonos cálidos al amanecer/atardecer y matices frescos de noche.",
                            en: "Applies subtle warm hues at sunrise/sunset and crisp cool tones at night."
                        ),
                        isOn: $prefs.timeOfDayColorTint
                    )
                }
            }
        }
    }

    private var windSliderRow: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack {
                Text(loc.text(es: "Viento", en: "Wind"))
                    .font(.system(size: 12.5, weight: .medium))
                Spacer()
                Text(windDirectionLabel)
                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2)
                    .background(
                        Capsule()
                            .fill(Color.primary.opacity(0.06))
                    )
            }

            HStack(spacing: 8) {
                Text(loc.text(es: "Izq.", en: "Left"))
                    .font(.system(size: 10.5))
                    .foregroundStyle(.secondary)
                    .frame(width: 30, alignment: .leading)

                ZStack {
                    Rectangle()
                        .fill(Color.secondary.opacity(0.35))
                        .frame(width: 1.5, height: 12)
                        .allowsHitTesting(false)

                    Slider(value: $prefs.windStrength, in: -1.0...1.0)
                }

                Text(loc.text(es: "Der.", en: "Right"))
                    .font(.system(size: 10.5))
                    .foregroundStyle(.secondary)
                    .frame(width: 32, alignment: .trailing)
            }
        }
    }

    private var windDirectionLabel: String {
        let value = prefs.windStrength
        if abs(value) < 0.05 {
            return loc.text(es: "Calma (0%)", en: "Calm (0%)")
        } else if value < 0 {
            return loc.text(
                es: "← \(Int((abs(value) * 100).rounded()))%",
                en: "← \(Int((abs(value) * 100).rounded()))%"
            )
        } else {
            return loc.text(
                es: "\(Int((value * 100).rounded()))% →",
                en: "\(Int((value * 100).rounded()))% →"
            )
        }
    }

    // MARK: - 4. Window String Lights Card

    private var stringLightsCard: some View {
        settingsCard(
            title: loc.text(es: "Luces colgantes en ventanas", en: "Window String Lights"),
            subtitle: loc.text(
                es: "Guirnaldas luminosas suaves colgando del borde superior de tus ventanas.",
                en: "Soft glowing fairy-light garlands draped along the top edge of your windows."
            ),
            icon: "lightbulb.led.fill",
            accent: .yellow
        ) {
            VStack(alignment: .leading, spacing: 12) {
                toggleRow(
                    title: loc.text(es: "Mostrar luces colgantes en ventanas", en: "Hanging string lights on windows"),
                    subtitle: loc.text(
                        es: "Funciona con cualquier clima activo, incluso con cielo despejado.",
                        en: "Works alongside any active weather scene, even Clear Sky."
                    ),
                    isOn: $prefs.stringLightsEnabled
                )

                VStack(alignment: .leading, spacing: 8) {
                    Text(loc.text(es: "Paleta de colores", en: "Color Palette"))
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.secondary)

                    let columns = Array(repeating: GridItem(.flexible(), spacing: 8), count: 2)
                    LazyVGrid(columns: columns, spacing: 8) {
                        ForEach(DesktopStringLightsPalette.allCases) { palette in
                            stringLightsPaletteButton(for: palette)
                        }
                    }
                }
                .opacity(prefs.stringLightsEnabled ? 1.0 : 0.55)
            }
        }
    }

    private func stringLightsPaletteButton(for palette: DesktopStringLightsPalette) -> some View {
        let isSelected = prefs.stringLightsPalette == palette

        return Button {
            prefs.stringLightsPalette = palette
            if !prefs.stringLightsEnabled {
                prefs.stringLightsEnabled = true
            }
        } label: {
            HStack(spacing: 10) {
                HStack(spacing: 4) {
                    ForEach(Array(palette.rgbColors.prefix(5).enumerated()), id: \.offset) { _, rgb in
                        let bulbColor = Color(red: Double(rgb.0), green: Double(rgb.1), blue: Double(rgb.2))
                        Circle()
                            .fill(bulbColor)
                            .frame(width: 9, height: 9)
                            .shadow(color: bulbColor.opacity(0.65), radius: 2.5)
                    }
                }

                Text(palette.localizedTitle(using: loc))
                    .font(.system(size: 12, weight: isSelected ? .semibold : .medium))
                    .foregroundStyle(.primary)
                    .lineLimit(1)

                Spacer(minLength: 4)

                if isSelected {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 13))
                        .foregroundStyle(Color.accentColor)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .background(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(isSelected ? Color.accentColor.opacity(0.11) : Color(nsColor: .controlBackgroundColor))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .stroke(
                        isSelected ? Color.accentColor : Color.primary.opacity(0.08),
                        lineWidth: isSelected ? 1.5 : 1
                    )
            )
        }
        .buttonStyle(.plain)
    }

    // MARK: - 5. Desktop Toys Card

    private var desktopToysCard: some View {
        settingsCard(
            title: loc.text(es: "Adornos interactivos en el escritorio", en: "Desktop Toys"),
            subtitle: loc.text(
                es: "Pequeños compañeros animados que podés activar por separado aunque el clima esté apagado.",
                en: "Playful animated companions you can enable independently even with Weather switched off."
            ),
            icon: "gift.fill",
            accent: .green
        ) {
            VStack(alignment: .leading, spacing: 12) {
                toggleRow(
                    title: loc.text(es: "Activar adornos en el escritorio (independiente)", en: "Enable Desktop Toys (Independent)"),
                    subtitle: loc.text(
                        es: "Prende o apaga todos tus adornos seleccionados en un clic.",
                        en: "Toggle all selected desktop companions on or off in one click."
                    ),
                    isOn: $prefs.desktopToysEnabled
                )

                HStack(alignment: .center, spacing: 12) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(loc.text(es: "Monitor donde mostrar los adornos", en: "Monitor for Desktop Toys"))
                            .font(.system(size: 12.5, weight: .medium))
                        Text(
                            loc.text(
                                es: "Elegí si querés verlos en todos los monitores o solo en una pantalla puntual.",
                                en: "Choose whether toys appear on all monitors or only on one specific display."
                            )
                        )
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                    }

                    Spacer(minLength: 10)

                    Picker("", selection: $prefs.desktopToysMonitorDisplayID) {
                        Text(loc.text(es: "Todos los monitores", en: "All Monitors"))
                            .tag(UInt32(0))
                        ForEach(availableMonitorOptions, id: \.displayID) { option in
                            Text(option.label).tag(option.displayID)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                    .frame(width: 230)
                }
                .opacity(prefs.desktopToysEnabled ? 1.0 : 0.6)

                let columns = Array(repeating: GridItem(.flexible(), spacing: 10), count: 2)
                LazyVGrid(columns: columns, spacing: 10) {
                    ForEach(DesktopAnimationToyKind.allCases) { toy in
                        toyCard(for: toy)
                    }
                }
                .opacity(prefs.desktopToysEnabled ? 1.0 : 0.6)
            }
        }
    }

    private func toyCard(for toy: DesktopAnimationToyKind) -> some View {
        let enabled = prefs.isToyEnabled(toy)
        let tint = toyAccentColor(for: toy)

        return HStack(alignment: .top, spacing: 10) {
            ZStack {
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(tint.opacity(enabled ? 0.22 : 0.10))
                    .frame(width: 34, height: 34)

                Image(systemName: toy.systemImage)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(enabled ? tint : .secondary)
            }

            VStack(alignment: .leading, spacing: 2) {
                Text(toy.localizedTitle(using: loc))
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(.primary)

                Text(toy.localizedDescription(using: loc))
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 6)

            Toggle("", isOn: Binding(
                get: { prefs.isToyEnabled(toy) },
                set: { prefs.setToy(toy, enabled: $0) }
            ))
            .labelsHidden()
            .toggleStyle(.switch)
            .controlSize(.small)
        }
        .padding(11)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(enabled ? tint.opacity(0.07) : Color(nsColor: .controlBackgroundColor))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(
                    enabled ? tint.opacity(0.45) : Color.primary.opacity(0.08),
                    lineWidth: 1
                )
        )
    }

    private func toyAccentColor(for toy: DesktopAnimationToyKind) -> Color {
        switch toy {
        case .pineTree: return .green
        case .cabin: return .brown
        case .lantern: return .orange
        case .fox: return .red
        case .snowman: return .cyan
        case .cargoShip: return .blue
        }
    }

    private struct MonitorOption {
        let displayID: UInt32
        let label: String
    }

    private var availableMonitorOptions: [MonitorOption] {
        let screens = NSScreen.screens
        var options: [MonitorOption] = []
        options.reserveCapacity(screens.count)
        for (index, screen) in screens.enumerated() {
            let number = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber
            let displayID = number?.uint32Value ?? UInt32(CGMainDisplayID())
            let baseName = screen.localizedName.isEmpty
                ? loc.text(es: "Monitor \(index + 1)", en: "Display \(index + 1)")
                : screen.localizedName
            let suffix = index == 0
                ? loc.text(es: " (Principal)", en: " (Primary)")
                : " · \(Int(screen.frame.width))×\(Int(screen.frame.height))"
            options.append(MonitorOption(displayID: displayID, label: "\(index + 1). \(baseName)\(suffix)"))
        }
        // Keep current selection visible in Picker even if that external display is currently disconnected
        let savedID = prefs.desktopToysMonitorDisplayID
        if savedID > 0 && !options.contains(where: { $0.displayID == savedID }) {
            options.append(
                MonitorOption(
                    displayID: savedID,
                    label: loc.text(es: "Monitor desconectado (#\(savedID))", en: "Disconnected Display (#\(savedID))")
                )
            )
        }
        return options
    }

    // MARK: - 6. Display & Performance Card

    private var displayAndPerformanceCard: some View {
        settingsCard(
            title: loc.text(es: "Pantallas y rendimiento", en: "Display & Performance"),
            subtitle: loc.text(
                es: "Controlá la capa visual, múltiples monitores y el ahorro automático en pantalla completa.",
                en: "Control visual layering, multi-monitor coverage, and fullscreen auto-pause."
            ),
            icon: "display.2",
            accent: .purple
        ) {
            VStack(alignment: .leading, spacing: 12) {
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text(loc.text(es: "Capa de visualización", en: "Layer Mode"))
                            .font(.system(size: 12.5, weight: .medium))

                        Spacer()

                        Picker("", selection: $prefs.layerMode) {
                            ForEach(DesktopAnimationLayerMode.allCases) { mode in
                                Text(mode.localizedTitle(using: loc)).tag(mode)
                            }
                        }
                        .labelsHidden()
                        .pickerStyle(.segmented)
                        .frame(width: 280)
                    }

                    Text(
                        prefs.layerMode == .overWindows
                            ? loc.text(
                                es: "Las partículas fluyen sobre todas las ventanas sin bloquear ningún clic.",
                                en: "Particles float cleanly above all windows while remaining 100% click-through."
                            )
                            : loc.text(
                                es: "Mantiene libre la ventana activa mientras el clima anima el fondo del escritorio.",
                                en: "Keeps your active window clear while animating smoothly behind it."
                            )
                    )
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                }

                Divider()

                toggleRow(
                    title: loc.text(es: "Mostrar en todos los monitores", en: "Show on all monitors"),
                    subtitle: loc.text(
                        es: "Si está desactivado, solo se anima la pantalla principal.",
                        en: "When off, animations run only on your primary display."
                    ),
                    isOn: $prefs.showOnAllMonitors
                )

                toggleRow(
                    title: loc.text(es: "Pausar automáticamente en apps a pantalla completa", en: "Auto-pause in fullscreen apps"),
                    subtitle: loc.text(
                        es: "Detiene el renderizado al ver videos, presentaciones o juegos en pantalla completa.",
                        en: "Pauses rendering automatically while watching videos, presenting, or gaming."
                    ),
                    isOn: $prefs.pauseInFullScreen
                )
            }
        }
    }

    // MARK: - Footer Bar

    private var footerBar: some View {
        HStack(spacing: 12) {
            Button {
                prefs.resetToDefaults()
                showFeedback(loc.text(es: "Valores restablecidos", en: "Reset to defaults"))
            } label: {
                Label(
                    loc.text(es: "Restablecer valores", en: "Reset to Defaults"),
                    systemImage: "arrow.counterclockwise"
                )
                .font(.system(size: 12))
            }
            .buttonStyle(.bordered)
            .controlSize(.regular)

            if !prefs.isEnabled {
                Text(
                    loc.text(
                        es: "0% de CPU mientras las animaciones están desactivadas.",
                        en: "0% CPU usage while animations are turned off."
                    )
                )
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
            }

            Spacer()

            Button(loc.text(es: "Listo", en: "Done")) {
                DesktopAnimationsSettingsWindowController.shared.close()
            }
            .buttonStyle(.borderedProminent)
            .keyboardShortcut(.defaultAction)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
        .background(Color(nsColor: .windowBackgroundColor))
    }

    // MARK: - Reusable Layout Helpers

    private func settingsCard<Content: View>(
        title: String,
        subtitle: String,
        icon: String,
        accent: Color,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 10) {
                ZStack {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(accent.opacity(0.15))
                        .frame(width: 28, height: 28)
                    Image(systemName: icon)
                        .font(.system(size: 13.5, weight: .semibold))
                        .foregroundStyle(accent)
                }

                VStack(alignment: .leading, spacing: 1.5) {
                    Text(title)
                        .font(.system(size: 13.5, weight: .semibold))
                    Text(subtitle)
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }
            }

            content()
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 13, style: .continuous)
                .fill(Color(nsColor: .windowBackgroundColor))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 13, style: .continuous)
                .stroke(Color.primary.opacity(0.08), lineWidth: 1)
        )
    }

    private func toggleRow(
        title: String,
        subtitle: String? = nil,
        isOn: Binding<Bool>
    ) -> some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 12.5, weight: .medium))
                if let subtitle, !subtitle.isEmpty {
                    Text(subtitle)
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            Spacer(minLength: 10)

            Toggle("", isOn: isOn)
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.small)
        }
    }

    private func sliderRow(
        title: String,
        valueText: String,
        value: Binding<Double>,
        range: ClosedRange<Double>
    ) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(title)
                    .font(.system(size: 12.5, weight: .medium))
                Spacer()
                Text(valueText)
                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2)
                    .background(
                        Capsule()
                            .fill(Color.primary.opacity(0.06))
                    )
            }
            Slider(value: value, in: range)
        }
    }

    private func showFeedback(_ message: String) {
        feedbackTask?.cancel()
        withAnimation(.easeInOut(duration: 0.18)) {
            actionFeedback = message
        }
        feedbackTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(2.2))
            guard !Task.isCancelled else { return }
            withAnimation(.easeInOut(duration: 0.25)) {
                actionFeedback = nil
            }
        }
    }

    private static func color(fromHex hex: String) -> Color {
        let cleaned = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var value: UInt64 = 0
        guard Scanner(string: cleaned).scanHexInt64(&value) else {
            return .accentColor
        }
        let r, g, b: Double
        switch cleaned.count {
        case 6:
            r = Double((value >> 16) & 0xFF) / 255.0
            g = Double((value >> 8) & 0xFF) / 255.0
            b = Double(value & 0xFF) / 255.0
        case 8:
            r = Double((value >> 24) & 0xFF) / 255.0
            g = Double((value >> 16) & 0xFF) / 255.0
            b = Double((value >> 8) & 0xFF) / 255.0
        default:
            return .accentColor
        }
        return Color(red: r, green: g, blue: b)
    }
}
