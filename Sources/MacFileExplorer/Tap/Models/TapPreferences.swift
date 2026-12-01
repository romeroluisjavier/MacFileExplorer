import Foundation
import Observation

/// Preferencias persistentes del módulo **Tap** (golpes en el chasis del MacBook vía sensor SPU IMU).
@MainActor
@Observable
public final class TapPreferences {
    public static let shared = TapPreferences()

    private let defaults: UserDefaults
    private var isBootstrapping = false

    private enum Keys {
        static let startEnabledByDefault = "com.macfileexplorer.tap.startEnabledByDefault"
        static let layout = "com.macfileexplorer.tap.layout"
        static let sensitivity = "com.macfileexplorer.tap.sensitivity"
        static let snrStrictness = "com.macfileexplorer.tap.snrStrictness"
        static let groupingWindow = "com.macfileexplorer.tap.groupingWindow"
        static let actionCooldown = "com.macfileexplorer.tap.actionCooldown"
        static let invertSides = "com.macfileexplorer.tap.invertSides"
        static let sideBias = "com.macfileexplorer.tap.sideBias"
        static let ignoreWhileTyping = "com.macfileexplorer.tap.ignoreWhileTyping"
        static let showHUD = "com.macfileexplorer.tap.showHUD"
        static let soundEnabled = "com.macfileexplorer.tap.soundEnabled"
        static let showNotchAnimation = "com.macfileexplorer.tap.showNotchAnimation"
        static let notchAnimationStyle = "com.macfileexplorer.tap.notchAnimationStyle"
        static let lidEffectsEnabled = "com.macfileexplorer.tap.lidEffectsEnabled"
        static let lidSoundEffect = "com.macfileexplorer.tap.lidSoundEffect"
        static let lidSoundVolume = "com.macfileexplorer.tap.lidSoundVolume"
        static let lidWelcomeEnabled = "com.macfileexplorer.tap.lidWelcomeEnabled"
        static let lidWelcomeStyle = "com.macfileexplorer.tap.lidWelcomeStyle"
        static let lidWelcomeMessage = "com.macfileexplorer.tap.lidWelcomeMessage"
        static let slotsJSON = "com.macfileexplorer.tap.slotsJSON"
        static let totalKnocksDetected = "com.macfileexplorer.tap.totalKnocksDetected"
    }

    public var onEnabledChanged: ((Bool) -> Void)?
    public var onConfigChanged: (() -> Void)?
    public var onLidConfigChanged: (() -> Void)?

    public var isEnabled: Bool {
        didSet {
            guard !isBootstrapping, isEnabled != oldValue else { return }
            onEnabledChanged?(isEnabled)
            StatusBarManager.shared.refreshTooltipAndMenu()
        }
    }

    public var startEnabledByDefault: Bool {
        didSet {
            guard !isBootstrapping, startEnabledByDefault != oldValue else { return }
            defaults.set(startEnabledByDefault, forKey: Keys.startEnabledByDefault)
        }
    }

    public var layout: TapDetectionLayout {
        didSet {
            guard !isBootstrapping, layout != oldValue else { return }
            defaults.set(layout.rawValue, forKey: Keys.layout)
            onConfigChanged?()
        }
    }

    /// Sensibilidad (`0.10` = golpes firmes ... `1.00` = golpes muy suaves).
    public var sensitivity: Double {
        didSet {
            let clamped = min(max(sensitivity, 0.10), 1.00)
            if clamped != sensitivity { sensitivity = clamped; return }
            guard !isBootstrapping, clamped != oldValue else { return }
            defaults.set(clamped, forKey: Keys.sensitivity)
            onConfigChanged?()
        }
    }

    /// Precisión anti-falsos positivos / relación señal-ruido (`1.2` permisivo ... `4.0` muy estricto).
    public var snrStrictness: Double {
        didSet {
            let clamped = min(max(snrStrictness, 1.2), 4.0)
            if clamped != snrStrictness { snrStrictness = clamped; return }
            guard !isBootstrapping, clamped != oldValue else { return }
            defaults.set(clamped, forKey: Keys.snrStrictness)
            onConfigChanged?()
        }
    }

    /// Ventana temporal para agrupar 1, 2 o 3 golpes consecutivos (`0.18` s ... `0.65` s).
    public var groupingWindow: Double {
        didSet {
            let clamped = min(max(groupingWindow, 0.18), 0.65)
            if clamped != groupingWindow { groupingWindow = clamped; return }
            guard !isBootstrapping, clamped != oldValue else { return }
            defaults.set(clamped, forKey: Keys.groupingWindow)
            onConfigChanged?()
        }
    }

    /// Tiempo mínimo entre ejecuciones de acciones (`0.10` s ... `1.50` s).
    public var actionCooldown: Double {
        didSet {
            let clamped = min(max(actionCooldown, 0.10), 1.50)
            if clamped != actionCooldown { actionCooldown = clamped; return }
            guard !isBootstrapping, clamped != oldValue else { return }
            defaults.set(clamped, forKey: Keys.actionCooldown)
            onConfigChanged?()
        }
    }

    /// Invierte detección izquierda ↔ derecha si el sensor o postura del Mac resulta espejado.
    public var invertSides: Bool {
        didSet {
            guard !isBootstrapping, invertSides != oldValue else { return }
            defaults.set(invertSides, forKey: Keys.invertSides)
            onConfigChanged?()
        }
    }

    /// Ajuste fino de sesgo lateral X (`-0.020` favorece izquierda ... `+0.020` favorece derecha).
    public var sideBias: Double {
        didSet {
            let clamped = min(max(sideBias, -0.020), 0.020)
            if clamped != sideBias { sideBias = clamped; return }
            guard !isBootstrapping, clamped != oldValue else { return }
            defaults.set(clamped, forKey: Keys.sideBias)
            onConfigChanged?()
        }
    }

    /// Ignora vibraciones del chasis durante `0.45 s` tras presionar teclas en el teclado.
    public var ignoreWhileTyping: Bool {
        didSet {
            guard !isBootstrapping, ignoreWhileTyping != oldValue else { return }
            defaults.set(ignoreWhileTyping, forKey: Keys.ignoreWhileTyping)
            onConfigChanged?()
        }
    }

    /// Muestra una cápsula flotante (HUD) no intrusiva al detectar cada golpe.
    public var showHUD: Bool {
        didSet {
            guard !isBootstrapping, showHUD != oldValue else { return }
            defaults.set(showHUD, forKey: Keys.showHUD)
        }
    }

    /// Reproduce un clic sutil al confirmar un gesto de golpe.
    public var soundEnabled: Bool {
        didSet {
            guard !isBootstrapping, soundEnabled != oldValue else { return }
            defaults.set(soundEnabled, forKey: Keys.soundEnabled)
        }
    }

    /// Muestra una animación luminosa saliendo del Notch al detectar un golpe (Tap).
    public var showNotchAnimation: Bool {
        didSet {
            guard !isBootstrapping, showNotchAnimation != oldValue else { return }
            defaults.set(showNotchAnimation, forKey: Keys.showNotchAnimation)
        }
    }

    /// Estilo de animación en el Notch cuando se detecta un Tap.
    public var notchAnimationStyle: TapNotchAnimationStyle {
        didSet {
            guard !isBootstrapping, notchAnimationStyle != oldValue else { return }
            defaults.set(notchAnimationStyle.rawValue, forKey: Keys.notchAnimationStyle)
        }
    }

    /// Activa la detección de apertura/cierre de la tapa del MacBook (sonido gracioso de puerta y/o bienvenida animada).
    public var lidEffectsEnabled: Bool {
        didSet {
            guard !isBootstrapping, lidEffectsEnabled != oldValue else { return }
            defaults.set(lidEffectsEnabled, forKey: Keys.lidEffectsEnabled)
            onLidConfigChanged?()
            StatusBarManager.shared.refreshTooltipAndMenu()
        }
    }

    /// Sonido gracioso de puerta al abrir o cerrar el monitor del MacBook.
    public var lidSoundEffect: TapLidSoundEffect {
        didSet {
            guard !isBootstrapping, lidSoundEffect != oldValue else { return }
            defaults.set(lidSoundEffect.rawValue, forKey: Keys.lidSoundEffect)
            onLidConfigChanged?()
        }
    }

    /// Volumen del efecto sonoro de puerta (`0.10` ... `1.00`).
    public var lidSoundVolume: Double {
        didSet {
            let clamped = min(max(lidSoundVolume, 0.10), 1.00)
            if clamped != lidSoundVolume { lidSoundVolume = clamped; return }
            guard !isBootstrapping, clamped != oldValue else { return }
            defaults.set(clamped, forKey: Keys.lidSoundVolume)
            onLidConfigChanged?()
        }
    }

    /// Muestra un mensaje de bienvenida animado con efectos especiales saliendo del Notch al abrir la pantalla.
    public var lidWelcomeEnabled: Bool {
        didSet {
            guard !isBootstrapping, lidWelcomeEnabled != oldValue else { return }
            defaults.set(lidWelcomeEnabled, forKey: Keys.lidWelcomeEnabled)
            onLidConfigChanged?()
        }
    }

    /// Estilo de efectos especiales para el mensaje de bienvenida del Notch.
    public var lidWelcomeStyle: TapLidWelcomeStyle {
        didSet {
            guard !isBootstrapping, lidWelcomeStyle != oldValue else { return }
            defaults.set(lidWelcomeStyle.rawValue, forKey: Keys.lidWelcomeStyle)
        }
    }

    /// Texto personalizado de bienvenida (si está vacío usa saludo automático según la hora del día).
    public var lidWelcomeMessage: String {
        didSet {
            guard !isBootstrapping, lidWelcomeMessage != oldValue else { return }
            defaults.set(lidWelcomeMessage, forKey: Keys.lidWelcomeMessage)
        }
    }

    /// Los 6 slots de gestos configurables (`Izquierda × 1/2/3`, `Derecha × 1/2/3`).
    public var slots: [TapGestureSlot] {
        didSet {
            guard !isBootstrapping, slots != oldValue else { return }
            persistSlots()
            onConfigChanged?()
        }
    }

    public var totalKnocksDetected: Int {
        didSet {
            guard !isBootstrapping, totalKnocksDetected != oldValue else { return }
            defaults.set(totalKnocksDetected, forKey: Keys.totalKnocksDetected)
        }
    }

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        self.isBootstrapping = true

        let savedStart = defaults.object(forKey: Keys.startEnabledByDefault) as? Bool ?? false
        self.startEnabledByDefault = savedStart
        self.isEnabled = savedStart

        self.layout = defaults.string(forKey: Keys.layout).flatMap(TapDetectionLayout.init(rawValue:)) ?? .sides
        self.sensitivity = min(max(defaults.object(forKey: Keys.sensitivity) as? Double ?? 0.68, 0.10), 1.00)
        self.snrStrictness = min(max(defaults.object(forKey: Keys.snrStrictness) as? Double ?? 1.80, 1.2), 4.0)
        self.groupingWindow = min(max(defaults.object(forKey: Keys.groupingWindow) as? Double ?? 0.34, 0.18), 0.65)
        self.actionCooldown = min(max(defaults.object(forKey: Keys.actionCooldown) as? Double ?? 0.35, 0.10), 1.50)
        self.invertSides = defaults.object(forKey: Keys.invertSides) as? Bool ?? false
        self.sideBias = min(max(defaults.object(forKey: Keys.sideBias) as? Double ?? 0.0, -0.020), 0.020)
        self.ignoreWhileTyping = defaults.object(forKey: Keys.ignoreWhileTyping) as? Bool ?? true
        self.showHUD = defaults.object(forKey: Keys.showHUD) as? Bool ?? true
        self.soundEnabled = defaults.object(forKey: Keys.soundEnabled) as? Bool ?? true
        self.showNotchAnimation = defaults.object(forKey: Keys.showNotchAnimation) as? Bool ?? true
        self.notchAnimationStyle = defaults.string(forKey: Keys.notchAnimationStyle)
            .flatMap(TapNotchAnimationStyle.init(rawValue:)) ?? .sideRipple
        self.lidEffectsEnabled = defaults.object(forKey: Keys.lidEffectsEnabled) as? Bool ?? false
        self.lidSoundEffect = defaults.string(forKey: Keys.lidSoundEffect)
            .flatMap(TapLidSoundEffect.init(rawValue:)) ?? .creakyDoor
        self.lidSoundVolume = min(max(defaults.object(forKey: Keys.lidSoundVolume) as? Double ?? 0.78, 0.10), 1.00)
        self.lidWelcomeEnabled = defaults.object(forKey: Keys.lidWelcomeEnabled) as? Bool ?? true
        self.lidWelcomeStyle = defaults.string(forKey: Keys.lidWelcomeStyle)
            .flatMap(TapLidWelcomeStyle.init(rawValue:)) ?? .auroraWave
        self.lidWelcomeMessage = defaults.string(forKey: Keys.lidWelcomeMessage) ?? ""
        self.totalKnocksDetected = defaults.integer(forKey: Keys.totalKnocksDetected)

        if let data = defaults.data(forKey: Keys.slotsJSON),
           let decoded = try? JSONDecoder().decode([TapGestureSlot].self, from: data),
           !decoded.isEmpty {
            self.slots = Self.normalizedSlots(decoded)
        } else {
            self.slots = TapPreset.daily.slots
        }

        self.isBootstrapping = false
    }

    public func slot(side: TapSide, tapCount: Int) -> TapGestureSlot {
        let effectiveSide: TapSide = (layout == .anySide) ? .left : side
        let clampedCount = min(max(tapCount, 1), 3)
        return slots.first { $0.side == effectiveSide && $0.tapCount == clampedCount }
            ?? TapGestureSlot(side: effectiveSide, tapCount: clampedCount, actionType: .none)
    }

    public func updateSlot(side: TapSide, tapCount: Int, actionType: TapActionType, parameter: String) {
        let clamped = min(max(tapCount, 1), 3)
        var copy = slots
        if let idx = copy.firstIndex(where: { $0.side == side && $0.tapCount == clamped }) {
            copy[idx] = TapGestureSlot(side: side, tapCount: clamped, actionType: actionType, parameter: parameter)
        } else {
            copy.append(TapGestureSlot(side: side, tapCount: clamped, actionType: actionType, parameter: parameter))
        }
        slots = Self.normalizedSlots(copy)
    }

    public func applyPreset(_ preset: TapPreset) {
        slots = Self.normalizedSlots(preset.slots)
    }

    public func resetDefaults() {
        layout = .sides
        sensitivity = 0.68
        snrStrictness = 1.80
        groupingWindow = 0.34
        actionCooldown = 0.35
        invertSides = false
        sideBias = 0.0
        ignoreWhileTyping = true
        showHUD = true
        soundEnabled = true
        showNotchAnimation = true
        notchAnimationStyle = .sideRipple
        lidEffectsEnabled = false
        lidSoundEffect = .creakyDoor
        lidSoundVolume = 0.78
        lidWelcomeEnabled = true
        lidWelcomeStyle = .auroraWave
        lidWelcomeMessage = ""
        slots = TapPreset.daily.slots
    }

    /// Devuelve el mensaje efectivo de bienvenida (personalizado o saludo inteligente según la hora).
    public func resolvedWelcomeMessage(
        date: Date = Date(),
        using loc: LocalizationManager = .shared
    ) -> String {
        let custom = lidWelcomeMessage.trimmingCharacters(in: .whitespacesAndNewlines)
        if !custom.isEmpty { return custom }
        let hour = Calendar.current.component(.hour, from: date)
        if hour >= 5 && hour < 12 {
            return loc.text(es: "¡Buenos días! Bienvenido de vuelta ✨", en: "Good morning! Welcome back ✨")
        } else if hour >= 12 && hour < 19 {
            return loc.text(es: "¡Buenas tardes! Listo para seguir 🚀", en: "Good afternoon! Ready to roll 🚀")
        } else {
            return loc.text(es: "¡Buenas noches! Bienvenido de vuelta 🌙", en: "Good evening! Welcome back 🌙")
        }
    }

    private func persistSlots() {
        if let data = try? JSONEncoder().encode(slots) {
            defaults.set(data, forKey: Keys.slotsJSON)
        }
    }

    private static func normalizedSlots(_ input: [TapGestureSlot]) -> [TapGestureSlot] {
        var result: [TapGestureSlot] = []
        for side in TapSide.allCases {
            for count in 1...3 {
                if let existing = input.first(where: { $0.side == side && $0.tapCount == count }) {
                    result.append(existing)
                } else {
                    result.append(TapGestureSlot(side: side, tapCount: count, actionType: .none))
                }
            }
        }
        return result
    }
}
