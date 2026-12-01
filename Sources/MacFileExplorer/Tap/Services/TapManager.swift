import AppKit
import Foundation
import Observation

/// Coordinador principal del módulo **Tap** (golpes en el chasis del MacBook, animaciones en el Notch y efectos al abrir/cerrar la tapa).
@MainActor
@Observable
public final class TapManager {
    public static let shared = TapManager()

    private let prefs: TapPreferences
    private let sensor: TapSensorService
    private let detector: TapDetectorEngine
    private let executor: TapActionExecutor
    private let lidMonitor: TapLidMonitorService

    private var isInstalled = false
    private var lastActionExecutionUptime: Double = -10

    // MARK: - Estado Observable para Menú y Ventana de Configuración

    public private(set) var hardwareState: TapSensorHardwareState = .available
    public private(set) var sampleRateHz: Double = 0
    public private(set) var currentMagnitude: Double = 0
    public private(set) var currentX: Double = 0
    public private(set) var noiseFloor: Double = 0.003
    public private(set) var effectiveThreshold: Double = 0.032
    public private(set) var pendingTapCount: Int = 0
    public private(set) var waveformHistory: [Double] = Array(repeating: 0, count: 44)
    public private(set) var lastDetectedGesture: TapDetectedGesture?
    public private(set) var lastExecutedSummary: String = ""
    public private(set) var lastRejectReason: String?
    public private(set) var lastErrorMessage: String?

    // Estado del sensor de apertura/cierre de pantalla (Bisagra)
    public private(set) var lidHardwareState: TapLidHardwareState = .wakeFallbackOnly
    public private(set) var currentLidAngle: Double?
    public private(set) var lidMovementDirection: TapLidMovementDirection = .idle

    /// Cuando la ventana de Configuración de Tap está abierta se activa la telemetría en vivo (0 wakeups en reposo).
    public var isLiveMonitorVisible: Bool = false {
        didSet {
            detector.setTelemetryEnabled(isLiveMonitorVisible)
        }
    }

    private init(
        prefs: TapPreferences = .shared,
        sensor: TapSensorService = TapSensorService(),
        detector: TapDetectorEngine = TapDetectorEngine(),
        executor: TapActionExecutor = .shared,
        lidMonitor: TapLidMonitorService = TapLidMonitorService()
    ) {
        self.prefs = prefs
        self.sensor = sensor
        self.detector = detector
        self.executor = executor
        self.lidMonitor = lidMonitor
    }

    // MARK: - Ciclo de Vida

    public func installIfNeeded() {
        guard !isInstalled else { return }
        isInstalled = true

        hardwareState = TapSensorService.detectHardwareAvailability()
        refreshLidHardwareStatus()
        syncDetectorConfig()

        prefs.onEnabledChanged = { [weak self] enabled in
            self?.applyEnabledState(enabled)
        }
        prefs.onConfigChanged = { [weak self] in
            self?.syncDetectorConfig()
        }
        prefs.onLidConfigChanged = { [weak self] in
            self?.syncLidMonitoring()
        }

        sensor.onSample = { [weak self] sample in
            // Procesar inline en el hilo dedicado SPU HID (evita 800 saltos GCD/s)
            self?.detector.processDirectly(sample)
        }
        sensor.onTypingActivity = { [weak self] in
            self?.detector.recordTypingActivity()
        }
        sensor.onHardwareStateChanged = { [weak self] state in
            DispatchQueue.main.async {
                self?.hardwareState = state
            }
        }
        sensor.onSampleRateUpdated = { [weak self] hz in
            DispatchQueue.main.async {
                self?.sampleRateHz = hz
            }
        }

        detector.onGesture = { [weak self] gesture in
            DispatchQueue.main.async {
                self?.handleDetectedGesture(gesture)
            }
        }
        detector.onTelemetry = { [weak self] telemetry in
            DispatchQueue.main.async {
                self?.handleTelemetry(telemetry)
            }
        }

        lidMonitor.onHardwareStateChanged = { [weak self] state in
            DispatchQueue.main.async {
                self?.lidHardwareState = state
                if case .streaming(let angle) = state {
                    self?.currentLidAngle = angle
                }
            }
        }
        lidMonitor.onAngleUpdated = { [weak self] angle, direction in
            DispatchQueue.main.async {
                guard let self else { return }
                if self.isLiveMonitorVisible || self.currentLidAngle == nil {
                    self.currentLidAngle = angle
                    self.lidMovementDirection = direction
                }
            }
        }
        lidMonitor.onLidMoving = { [weak self] direction, angle, speed in
            DispatchQueue.main.async {
                self?.handleLidMoving(direction: direction, angle: angle, speed: speed)
            }
        }
        lidMonitor.onLidOpenedForWelcome = { [weak self] angle in
            DispatchQueue.main.async {
                self?.handleLidOpenedForWelcome(angle: angle)
            }
        }

        TaskbarWindowTracker.shared.registerOwnedWindowNumbersProvider(key: "tap") {
            var nums = Set<Int>()
            if let hudNum = TapHUDWindowController.shared.windowNumber {
                nums.insert(hudNum)
            }
            if let notchFxNum = TapNotchEffectWindowController.shared.windowNumber {
                nums.insert(notchFxNum)
            }
            if let settingsNum = TapSettingsWindowController.shared.windowNumber {
                nums.insert(settingsNum)
            }
            return nums
        }

        if prefs.isEnabled {
            applyEnabledState(true)
        }
        syncLidMonitoring()
    }

    public func setEnabled(_ enabled: Bool) {
        if prefs.isEnabled != enabled {
            prefs.isEnabled = enabled
        } else {
            applyEnabledState(enabled)
        }
    }

    public func toggleEnabled() {
        setEnabled(!prefs.isEnabled)
    }

    public func refreshHardwareStatus() {
        if sensor.running {
            hardwareState = .streaming
        } else {
            hardwareState = TapSensorService.detectHardwareAvailability()
        }
        refreshLidHardwareStatus()
    }

    private func refreshLidHardwareStatus() {
        let detected = TapLidMonitorService.detectHardwareAvailability()
        lidHardwareState = detected
        if case .streaming(let angle) = detected {
            currentLidAngle = angle
        }
    }

    public func restartSensor() {
        guard prefs.isEnabled else { return }
        detector.reset()
        sensor.restartStream()
    }

    public func prepareForTermination() {
        sensor.stop()
        lidMonitor.stop()
        TapLidAudioSynthesizer.shared.stop()
        TapHUDWindowController.shared.hideImmediately()
        TapNotchEffectWindowController.shared.hideImmediately()
    }

    // MARK: - Monitoreo de Apertura / Cierre de Tapa (Monitor MacBook)

    public func syncLidMonitoring() {
        let shouldMonitor = prefs.lidEffectsEnabled && (prefs.lidSoundEffect != .none || prefs.lidWelcomeEnabled)
        if shouldMonitor {
            lidMonitor.start()
        } else {
            lidMonitor.stop()
            lidMovementDirection = .idle
            TapLidAudioSynthesizer.shared.stop()
        }
    }

    private func handleLidMoving(direction: TapLidMovementDirection, angle: Double, speed: Double) {
        currentLidAngle = angle
        lidMovementDirection = direction
        guard prefs.lidEffectsEnabled, prefs.lidSoundEffect != .none else { return }

        TapLidAudioSynthesizer.shared.playLiveMovement(
            effect: prefs.lidSoundEffect,
            direction: direction,
            angularSpeedDegPerSec: speed,
            volume: prefs.lidSoundVolume
        )
    }

    private func handleLidOpenedForWelcome(angle: Double?) {
        if let angle {
            currentLidAngle = angle
        }
        guard prefs.lidEffectsEnabled, prefs.lidWelcomeEnabled else { return }
        showWelcomeMessageInNotch(angle: angle)
    }

    // MARK: - Configuración y Acciones de Tap

    private func applyEnabledState(_ enabled: Bool) {
        if enabled {
            syncDetectorConfig()
            detector.reset()
            sensor.start()
        } else {
            sensor.stop()
            detector.reset()
            sampleRateHz = 0
            currentMagnitude = 0
            pendingTapCount = 0
        }
    }

    private func syncDetectorConfig() {
        let cfg = TapDetectorConfig(
            sensitivity: prefs.sensitivity,
            snrStrictness: prefs.snrStrictness,
            groupingWindow: prefs.groupingWindow,
            invertSides: prefs.invertSides,
            sideBias: prefs.sideBias,
            ignoreWhileTyping: prefs.ignoreWhileTyping,
            layout: prefs.layout
        )
        detector.updateConfig(cfg)
        effectiveThreshold = max(cfg.baseThresholdG, noiseFloor * cfg.snrStrictness)
    }

    private func handleTelemetry(_ telemetry: TapDetectorTelemetry) {
        guard isLiveMonitorVisible else { return }
        currentMagnitude = telemetry.currentMagnitude
        currentX = telemetry.currentX
        noiseFloor = telemetry.noiseFloor
        effectiveThreshold = telemetry.effectiveThreshold
        pendingTapCount = telemetry.pendingTapCount
        if let reject = telemetry.lastRejectReason {
            lastRejectReason = reject
        }

        var next = waveformHistory
        if next.count >= 44 {
            next.removeFirst()
        }
        next.append(telemetry.currentMagnitude)
        waveformHistory = next
    }

    private func handleDetectedGesture(_ gesture: TapDetectedGesture) {
        let now = ProcessInfo.processInfo.systemUptime
        lastDetectedGesture = gesture
        lastRejectReason = nil

        if !gesture.isSimulated && (now - lastActionExecutionUptime) < prefs.actionCooldown {
            lastRejectReason = LocalizationManager.shared.text(
                es: "En enfriamiento (\(String(format: "%.2f", prefs.actionCooldown)) s)",
                en: "Cooldown active (\(String(format: "%.2f", prefs.actionCooldown)) s)"
            )
            return
        }

        let slot = prefs.slot(side: gesture.side, tapCount: gesture.tapCount)
        prefs.totalKnocksDetected += 1

        let loc = LocalizationManager.shared
        let gestureLabel = slot.fullLabel(layout: prefs.layout, using: loc)
        let actionLabel = slot.actionSummary(using: loc)

        if slot.actionType == .none {
            if prefs.showNotchAnimation {
                TapNotchEffectWindowController.shared.showTapAnimation(
                    style: prefs.notchAnimationStyle,
                    side: gesture.side,
                    tapCount: gesture.tapCount,
                    gestureLabel: gestureLabel,
                    actionLabel: loc.text(es: "Sin acción asignada", en: "No action assigned"),
                    symbolName: "hand.tap",
                    peakMagnitude: gesture.peakMagnitude
                )
            }
            if prefs.showHUD {
                TapHUDWindowController.shared.showFeedback(
                    gestureLabel: gestureLabel,
                    actionLabel: loc.text(es: "Sin acción asignada", en: "No action assigned"),
                    symbolName: "hand.tap",
                    isError: false
                )
            }
            return
        }

        lastActionExecutionUptime = now
        if prefs.soundEnabled && slot.actionType != .soundFX {
            playSubtleConfirmationSound()
        }

        if prefs.showNotchAnimation {
            TapNotchEffectWindowController.shared.showTapAnimation(
                style: prefs.notchAnimationStyle,
                side: gesture.side,
                tapCount: gesture.tapCount,
                gestureLabel: gestureLabel,
                actionLabel: actionLabel,
                symbolName: slot.actionType.symbolName,
                peakMagnitude: gesture.peakMagnitude
            )
        }

        if prefs.showHUD {
            TapHUDWindowController.shared.showFeedback(
                gestureLabel: gestureLabel,
                actionLabel: actionLabel,
                symbolName: slot.actionType.symbolName,
                isError: false
            )
        }

        executor.execute(slot: slot) { [weak self] result in
            guard let self else { return }
            self.lastExecutedSummary = "\(gestureLabel) → \(result.summary)"
            self.lastErrorMessage = result.errorMessage
            if !result.succeeded, self.prefs.showHUD, let err = result.errorMessage {
                TapHUDWindowController.shared.showFeedback(
                    gestureLabel: gestureLabel,
                    actionLabel: err,
                    symbolName: "exclamationmark.triangle.fill",
                    isError: true
                )
            }
        }
    }

    // MARK: - Simuladores y Vistas Previas Instantáneas

    public func simulateGesture(side: TapSide, tapCount: Int, executeAction: Bool = true) {
        let effectiveSide: TapSide = (prefs.layout == .anySide) ? .left : side
        let clampedCount = min(max(tapCount, 1), 3)
        let gesture = TapDetectedGesture(
            side: effectiveSide,
            tapCount: clampedCount,
            timestamp: ProcessInfo.processInfo.systemUptime,
            peakMagnitude: max(effectiveThreshold * 2.2, 0.095),
            peakX: effectiveSide == .left ? -0.05 : 0.05,
            isSimulated: true
        )

        if executeAction {
            handleDetectedGesture(gesture)
        } else {
            lastDetectedGesture = gesture
            let slot = prefs.slot(side: effectiveSide, tapCount: clampedCount)
            let gestureLabel = slot.fullLabel(layout: prefs.layout)
            let actionLabel = slot.actionSummary()
            if prefs.showNotchAnimation {
                TapNotchEffectWindowController.shared.showTapAnimation(
                    style: prefs.notchAnimationStyle,
                    side: effectiveSide,
                    tapCount: clampedCount,
                    gestureLabel: gestureLabel,
                    actionLabel: actionLabel,
                    symbolName: slot.actionType.symbolName,
                    peakMagnitude: gesture.peakMagnitude
                )
            }
            if prefs.showHUD {
                TapHUDWindowController.shared.showFeedback(
                    gestureLabel: gestureLabel,
                    actionLabel: actionLabel,
                    symbolName: slot.actionType.symbolName,
                    isError: false
                )
            }
        }
    }

    /// Previsualiza en vivo cualquier estilo de animación de Tap saliendo del Notch.
    public func previewNotchTapAnimation(
        style: TapNotchAnimationStyle? = nil,
        side: TapSide = .left,
        tapCount: Int = 2
    ) {
        let chosenStyle = style ?? prefs.notchAnimationStyle
        let slot = prefs.slot(side: side, tapCount: tapCount)
        let loc = LocalizationManager.shared
        TapNotchEffectWindowController.shared.showTapAnimation(
            style: chosenStyle,
            side: side,
            tapCount: tapCount,
            gestureLabel: slot.fullLabel(layout: prefs.layout, using: loc),
            actionLabel: slot.actionType == .none
                ? chosenStyle.localizedTitle(using: loc)
                : slot.actionSummary(using: loc),
            symbolName: slot.actionType == .none ? chosenStyle.symbolName : slot.actionType.symbolName,
            peakMagnitude: 0.11
        )
    }

    /// Previsualiza el sonido gracioso de puerta elegido (apertura o cierre).
    public func previewLidDoorSound(
        effect: TapLidSoundEffect? = nil,
        direction: TapLidMovementDirection = .opening
    ) {
        let chosen = effect ?? prefs.lidSoundEffect
        TapLidAudioSynthesizer.shared.playPreview(
            effect: chosen,
            direction: direction,
            volume: prefs.lidSoundVolume
        )
    }

    /// Muestra en el Notch el mensaje animado de bienvenida con efectos especiales.
    public func showWelcomeMessageInNotch(
        style: TapLidWelcomeStyle? = nil,
        angle: Double? = nil
    ) {
        let loc = LocalizationManager.shared
        let chosenStyle = style ?? prefs.lidWelcomeStyle
        let message = prefs.resolvedWelcomeMessage(using: loc)
        let subtitle: String
        if let angle {
            subtitle = loc.text(
                es: "MacBook abierto (\(Int(angle.rounded()))°) · \(chosenStyle.localizedTitle(using: loc))",
                en: "MacBook opened (\(Int(angle.rounded()))°) · \(chosenStyle.localizedTitle(using: loc))"
            )
        } else {
            subtitle = loc.text(
                es: "MacFileExplorer · \(chosenStyle.localizedTitle(using: loc))",
                en: "MacFileExplorer · \(chosenStyle.localizedTitle(using: loc))"
            )
        }

        TapNotchEffectWindowController.shared.showWelcomeAnimation(
            style: chosenStyle,
            message: message,
            subtitle: subtitle
        )
    }

    private func playSubtleConfirmationSound() {
        if let sound = NSSound(named: NSSound.Name("Tink")) {
            sound.volume = 0.35
            sound.play()
        }
    }
}
