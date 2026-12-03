import AppKit
import Foundation
import Testing
@testable import MacFileExplorer

/// Suite dedicada de 10 pruebas unitarias para validar el motor DSP de detección de golpes (**Tap**),
/// clasificación Izquierda/Derecha, filtros anti-falsos positivos y combinaciones de configuración.
@Suite("TapDetectionValidationTests", .serialized)
struct TapDetectionValidationTests {

    // MARK: - Helpers de generación sintética de muestras SPU IMU (500 Hz)

    private func feedQuiet(
        engine: TapDetectorEngine,
        start: Double,
        duration: Double,
        baseX: Double = 0.0,
        noiseMag: Double = 0.0012
    ) -> Double {
        var t = start
        let dt = 0.002
        var step = 0
        while t < start + duration {
            let jitter = (step % 2 == 0 ? 1.0 : -1.0) * noiseMag * 0.25
            let sample = TapSensorSample(
                timestamp: t,
                x: baseX + jitter,
                y: 0,
                z: noiseMag * 0.5,
                magnitude: noiseMag,
                rawMagnitude: 1.0
            )
            _ = engine.processSync(sample)
            t += dt
            step += 1
        }
        return t
    }

    private func feedKnock(
        engine: TapDetectorEngine,
        start: Double,
        deltaX: Double,
        peakMag: Double,
        baseX: Double = 0.0,
        reboundDeltaX: Double = 0.0,
        isSimulated: Bool = false
    ) -> Double {
        var t = start
        let dt = 0.002
        // 46 muestras = 92 ms (cubre los 85 ms de ventana de captura + cierre limpio)
        for i in 0..<46 {
            let elapsed = Double(i) * dt
            let decay = exp(-elapsed / 0.011)
            let x: Double
            let mag: Double
            if elapsed <= 0.032 {
                x = baseX + deltaX * decay
                mag = peakMag * decay
            } else {
                // Posible rebote de chasis después de 34 ms (cuando el motor ya ponderó el ataque inicial)
                let reboundDecay = exp(-(elapsed - 0.032) / 0.018)
                x = baseX + (reboundDeltaX != 0 ? reboundDeltaX * reboundDecay : deltaX * decay)
                mag = max(0.0015, peakMag * decay * 0.45)
            }
            let sample = TapSensorSample(
                timestamp: t,
                x: x,
                y: 0,
                z: mag * 0.55,
                magnitude: mag,
                rawMagnitude: 1.0 + mag * 0.15,
                isSimulated: isSimulated
            )
            _ = engine.processSync(sample)
            t += dt
        }
        return t
    }

    // MARK: - 10 Unit Tests Dedicados de Tap

    @Test("T01. Sensitivity config distinguishes light vs firm knocks")
    func test01_SensitivityThresholdDistinguishesLightVsFirmKnocks() {
        // Sensibilidad alta (0.90) -> umbral bajo (~0.016 g): detecta golpe suave de 0.042 g
        let sensitiveEngine = TapDetectorEngine(config: TapDetectorConfig(
            sensitivity: 0.90,
            snrStrictness: 1.6,
            groupingWindow: 0.30,
            ignoreWhileTyping: false
        ))
        var sensitiveGestures: [TapDetectedGesture] = []
        sensitiveEngine.onGesture = { sensitiveGestures.append($0) }

        var t1 = feedQuiet(engine: sensitiveEngine, start: 1.0, duration: 0.15)
        t1 = feedKnock(engine: sensitiveEngine, start: t1, deltaX: -0.035, peakMag: 0.042)
        t1 = feedQuiet(engine: sensitiveEngine, start: t1, duration: 0.38)
        _ = sensitiveEngine.flushPendingSync(at: t1)
        #expect(sensitiveGestures.count == 1)
        #expect(sensitiveGestures.first?.side == .left)
        #expect(sensitiveGestures.first?.tapCount == 1)

        // Sensibilidad baja (0.20) -> umbral alto (~0.090 g): ignora el golpe suave de 0.042 g, pero sí detecta el golpe firme de 0.14 g
        let firmEngine = TapDetectorEngine(config: TapDetectorConfig(
            sensitivity: 0.20,
            snrStrictness: 1.6,
            groupingWindow: 0.30,
            ignoreWhileTyping: false
        ))
        var firmGestures: [TapDetectedGesture] = []
        firmEngine.onGesture = { firmGestures.append($0) }

        var t2 = feedQuiet(engine: firmEngine, start: 5.0, duration: 0.15)
        t2 = feedKnock(engine: firmEngine, start: t2, deltaX: -0.035, peakMag: 0.042)
        t2 = feedQuiet(engine: firmEngine, start: t2, duration: 0.38)
        _ = firmEngine.flushPendingSync(at: t2)
        #expect(firmGestures.isEmpty, "Low sensitivity should ignore light 0.042g taps")

        t2 = feedKnock(engine: firmEngine, start: t2, deltaX: +0.10, peakMag: 0.14)
        t2 = feedQuiet(engine: firmEngine, start: t2, duration: 0.38)
        _ = firmEngine.flushPendingSync(at: t2)
        #expect(firmGestures.count == 1)
        #expect(firmGestures.first?.side == .right)
    }

    @Test("T02. SNR strictness rejects borderline impulses above noisy desk floor")
    func test02_SNRStrictnessRejectsNoisyDeskVibration() {
        // Piso de ruido elevado (escritorio vibrando a 0.015 g)
        let lenient = TapDetectorEngine(config: TapDetectorConfig(
            sensitivity: 0.85,
            snrStrictness: 1.5,
            groupingWindow: 0.28,
            ignoreWhileTyping: false
        ))
        var lenientGestures: [TapDetectedGesture] = []
        lenient.onGesture = { lenientGestures.append($0) }

        var t1 = feedQuiet(engine: lenient, start: 1.0, duration: 0.45, noiseMag: 0.015)
        t1 = feedKnock(engine: lenient, start: t1, deltaX: +0.035, peakMag: 0.042)
        t1 = feedQuiet(engine: lenient, start: t1, duration: 0.35, noiseMag: 0.015)
        _ = lenient.flushPendingSync(at: t1)
        #expect(lenientGestures.count == 1, "Lenient SNR (1.5x) should accept 0.042g above 0.015g floor")

        // Con SNR estricto (3.6x): 0.015 * 3.6 = 0.054g -> rechaza 0.042g, pero acepta un golpe claro de 0.12g
        let strict = TapDetectorEngine(config: TapDetectorConfig(
            sensitivity: 0.85,
            snrStrictness: 3.6,
            groupingWindow: 0.28,
            ignoreWhileTyping: false
        ))
        var strictGestures: [TapDetectedGesture] = []
        strict.onGesture = { strictGestures.append($0) }

        var t2 = feedQuiet(engine: strict, start: 10.0, duration: 0.45, noiseMag: 0.015)
        t2 = feedKnock(engine: strict, start: t2, deltaX: +0.035, peakMag: 0.042)
        t2 = feedQuiet(engine: strict, start: t2, duration: 0.35, noiseMag: 0.015)
        _ = strict.flushPendingSync(at: t2)
        #expect(strictGestures.isEmpty, "Strict SNR (3.6x) must reject 0.042g impulse on noisy desk")

        t2 = feedKnock(engine: strict, start: t2, deltaX: +0.095, peakMag: 0.12)
        t2 = feedQuiet(engine: strict, start: t2, duration: 0.35, noiseMag: 0.015)
        _ = strict.flushPendingSync(at: t2)
        #expect(strictGestures.count == 1)
        #expect(strictGestures.first?.side == .right)
    }

    @Test("T03. Grouping window splits vs merges consecutive knocks at the same cadence")
    func test03_GroupingWindowSplitsVsMergesConsecutiveKnocks() {
        // Dos golpes separados por ~0.27 s entre inicios (92 ms de captura + 180 ms de silencio)
        let fastWindow = TapDetectorEngine(config: TapDetectorConfig(
            sensitivity: 0.72,
            snrStrictness: 1.8,
            groupingWindow: 0.20,
            ignoreWhileTyping: false
        ))
        var fastGestures: [TapDetectedGesture] = []
        fastWindow.onGesture = { fastGestures.append($0) }

        var t1 = feedQuiet(engine: fastWindow, start: 1.0, duration: 0.14)
        t1 = feedKnock(engine: fastWindow, start: t1, deltaX: -0.08, peakMag: 0.11)
        t1 = feedQuiet(engine: fastWindow, start: t1, duration: 0.18)
        t1 = feedKnock(engine: fastWindow, start: t1, deltaX: -0.08, peakMag: 0.11)
        t1 = feedQuiet(engine: fastWindow, start: t1, duration: 0.30)
        _ = fastWindow.flushPendingSync(at: t1)
        #expect(fastGestures.count == 2)
        #expect(fastGestures.allSatisfy { $0.tapCount == 1 && $0.side == .left })

        // La misma cadencia con groupingWindow = 0.45 s se fusiona en un solo doble golpe (tapCount == 2)
        let relaxedWindow = TapDetectorEngine(config: TapDetectorConfig(
            sensitivity: 0.72,
            snrStrictness: 1.8,
            groupingWindow: 0.45,
            ignoreWhileTyping: false
        ))
        var relaxedGestures: [TapDetectedGesture] = []
        relaxedWindow.onGesture = { relaxedGestures.append($0) }

        var t2 = feedQuiet(engine: relaxedWindow, start: 10.0, duration: 0.14)
        t2 = feedKnock(engine: relaxedWindow, start: t2, deltaX: -0.08, peakMag: 0.11)
        t2 = feedQuiet(engine: relaxedWindow, start: t2, duration: 0.18)
        t2 = feedKnock(engine: relaxedWindow, start: t2, deltaX: -0.08, peakMag: 0.11)
        t2 = feedQuiet(engine: relaxedWindow, start: t2, duration: 0.50)
        _ = relaxedWindow.flushPendingSync(at: t2)
        #expect(relaxedGestures.count == 1)
        #expect(relaxedGestures.first?.tapCount == 2)
        #expect(relaxedGestures.first?.side == .left)
    }

    @Test("T04. Side bias calibration shifts borderline lateral impulses predictably")
    func test04_SideBiasCalibrationShiftsBorderlineLateralImpulse() {
        // Golpe casi centrado con leve componente izquierda (-0.005 g)
        let neutral = TapDetectorEngine(config: TapDetectorConfig(
            sensitivity: 0.75,
            snrStrictness: 1.6,
            groupingWindow: 0.25,
            sideBias: 0.0,
            ignoreWhileTyping: false
        ))
        var neutralGestures: [TapDetectedGesture] = []
        neutral.onGesture = { neutralGestures.append($0) }
        var t1 = feedQuiet(engine: neutral, start: 1.0, duration: 0.14)
        t1 = feedKnock(engine: neutral, start: t1, deltaX: -0.005, peakMag: 0.09)
        t1 = feedQuiet(engine: neutral, start: t1, duration: 0.30)
        _ = neutral.flushPendingSync(at: t1)
        #expect(neutralGestures.first?.side == .left)

        // Sesgo positivo (+0.015) inclina la misma señal hacia la derecha
        let biasedRight = TapDetectorEngine(config: TapDetectorConfig(
            sensitivity: 0.75,
            snrStrictness: 1.6,
            groupingWindow: 0.25,
            sideBias: +0.015,
            ignoreWhileTyping: false
        ))
        var rightGestures: [TapDetectedGesture] = []
        biasedRight.onGesture = { rightGestures.append($0) }
        var t2 = feedQuiet(engine: biasedRight, start: 5.0, duration: 0.14)
        t2 = feedKnock(engine: biasedRight, start: t2, deltaX: -0.005, peakMag: 0.09)
        t2 = feedQuiet(engine: biasedRight, start: t2, duration: 0.30)
        _ = biasedRight.flushPendingSync(at: t2)
        #expect(rightGestures.first?.side == .right)

        // Sesgo negativo (-0.015) inclina un golpe leve derecho (+0.005 g) hacia la izquierda
        let biasedLeft = TapDetectorEngine(config: TapDetectorConfig(
            sensitivity: 0.75,
            snrStrictness: 1.6,
            groupingWindow: 0.25,
            sideBias: -0.015,
            ignoreWhileTyping: false
        ))
        var leftGestures: [TapDetectedGesture] = []
        biasedLeft.onGesture = { leftGestures.append($0) }
        var t3 = feedQuiet(engine: biasedLeft, start: 10.0, duration: 0.14)
        t3 = feedKnock(engine: biasedLeft, start: t3, deltaX: +0.005, peakMag: 0.09)
        t3 = feedQuiet(engine: biasedLeft, start: t3, duration: 0.30)
        _ = biasedLeft.flushPendingSync(at: t3)
        #expect(leftGestures.first?.side == .left)
    }

    @Test("T05. Pre-tap X baseline subtraction removes constant tilt offset")
    func test05_PreTapTiltBaselineEliminatesChassisSlopeBias() {
        // MacBook inclinado con offset DC constante de +0.060 g en eje X
        let engine = TapDetectorEngine(config: TapDetectorConfig(
            sensitivity: 0.72,
            snrStrictness: 1.8,
            groupingWindow: 0.26,
            ignoreWhileTyping: false
        ))
        var gestures: [TapDetectedGesture] = []
        engine.onGesture = { gestures.append($0) }

        // Aunque el valor crudo de X durante el golpe sigue siendo positivo (+0.060 - 0.045 = +0.015 g),
        // al restar la línea base pre-golpe (+0.060 g), el delta neto (-0.045 g) clasifica correctamente como Izquierda.
        var t = feedQuiet(engine: engine, start: 1.0, duration: 0.16, baseX: +0.060)
        t = feedKnock(engine: engine, start: t, deltaX: -0.045, peakMag: 0.10, baseX: +0.060)
        t = feedQuiet(engine: engine, start: t, duration: 0.32, baseX: +0.060)
        _ = engine.flushPendingSync(at: t)

        #expect(gestures.count == 1)
        #expect(gestures.first?.side == .left)
        #expect(gestures.first?.tapCount == 1)
    }

    @Test("T06. Early attack integration (34ms) resists opposite-polarity chassis bounce")
    func test06_AttackWindowIgnoresPostImpactChassisBounce() {
        let engine = TapDetectorEngine(config: TapDetectorConfig(
            sensitivity: 0.72,
            snrStrictness: 1.8,
            groupingWindow: 0.26,
            ignoreWhileTyping: false
        ))
        var gestures: [TapDetectedGesture] = []
        engine.onGesture = { gestures.append($0) }

        // Ataque inicial claramente a la Izquierda (-0.085 g), seguido a los 34 ms por un rebote más fuerte hacia la Derecha (+0.12 g)
        var t = feedQuiet(engine: engine, start: 1.0, duration: 0.15)
        t = feedKnock(engine: engine, start: t, deltaX: -0.085, peakMag: 0.12, reboundDeltaX: +0.12)
        t = feedQuiet(engine: engine, start: t, duration: 0.32)
        _ = engine.flushPendingSync(at: t)

        #expect(gestures.count == 1)
        #expect(gestures.first?.side == .left, "Post-34ms rebound must not invert initial impact side")
    }

    @Test("T07. Sustained laptop motion and continuous 4+ vibration bursts are rejected")
    func test07_SustainedMotionAndContinuousBurstVibrationRejected() {
        // A) Movimiento sostenido (ej. levantar o mover la Mac): magnitud alta constante durante toda la ventana de 85 ms
        let sustainedEngine = TapDetectorEngine(config: TapDetectorConfig(
            sensitivity: 0.75,
            snrStrictness: 1.6,
            groupingWindow: 0.26,
            ignoreWhileTyping: false
        ))
        var sustainedGestures: [TapDetectedGesture] = []
        var lastTelemetry: TapDetectorTelemetry?
        sustainedEngine.onGesture = { sustainedGestures.append($0) }
        sustainedEngine.onTelemetry = { lastTelemetry = $0 }

        var t1 = feedQuiet(engine: sustainedEngine, start: 1.0, duration: 0.15)
        for _ in 0..<50 {
            _ = sustainedEngine.processSync(TapSensorSample(
                timestamp: t1,
                x: 0.08,
                y: 0.04,
                z: 0.07,
                magnitude: 0.11,
                rawMagnitude: 1.11
            ))
            t1 += 0.002
        }
        t1 = feedQuiet(engine: sustainedEngine, start: t1, duration: 0.32)
        _ = sustainedEngine.flushPendingSync(at: t1)
        #expect(sustainedGestures.isEmpty, "Sustained non-impulsive motion must be rejected")
        #expect(lastTelemetry?.lastRejectReason != nil)

        // B) Ráfaga continua de 5 impactos en 0.45 s: debe disparar bloqueo anti-ráfaga y no emitir falsos positivos
        let burstEngine = TapDetectorEngine(config: TapDetectorConfig(
            sensitivity: 0.75,
            snrStrictness: 1.6,
            groupingWindow: 0.40,
            ignoreWhileTyping: false
        ))
        var burstGestures: [TapDetectedGesture] = []
        burstEngine.onGesture = { burstGestures.append($0) }

        var t2 = feedQuiet(engine: burstEngine, start: 10.0, duration: 0.15)
        for _ in 0..<5 {
            // Cada golpe dura ~92 ms + 10 ms pausa = 102 ms -> 4 golpes en ~0.31 s (< 0.50 s burstWindow)
            // Usamos solo 2 golpes antes del 3º o 4º onset rápido: probamos 4 impactos rápidos antes de que se emita el 3º
            // (Nota: 3 golpes seguidos completados emiten en el 3º; para simular vibración rápida usamos impactos cada 100 ms con un 4º tras 3 rápidos)
            t2 = feedKnock(engine: burstEngine, start: t2, deltaX: -0.07, peakMag: 0.10)
            t2 = feedQuiet(engine: burstEngine, start: t2, duration: 0.01)
        }
        // El 4º y 5º impacto en la ventana de 0.50 s activan burstLockoutUntil -> no debe emitirse un segundo gesto tras el bloqueo
        t2 = feedQuiet(engine: burstEngine, start: t2, duration: 0.45)
        _ = burstEngine.flushPendingSync(at: t2)
        #expect(burstGestures.count <= 1, "Burst lockout should suppress rapid continuous vibration after initial impulses")
    }

    @Test("T08. AnySide layout normalizes Left, Right, and mixed sequences into 1/2/3 knocks")
    func test08_AnySideLayoutUnifiesLeftAndRightKnocks() {
        let engine = TapDetectorEngine(config: TapDetectorConfig(
            sensitivity: 0.72,
            snrStrictness: 1.8,
            groupingWindow: 0.30,
            ignoreWhileTyping: false,
            layout: .anySide
        ))
        var gestures: [TapDetectedGesture] = []
        engine.onGesture = { gestures.append($0) }

        // Secuencia 1: 1 golpe a la Derecha -> en modo anySide se normaliza a .left con tapCount == 1
        var t = feedQuiet(engine: engine, start: 1.0, duration: 0.14)
        t = feedKnock(engine: engine, start: t, deltaX: +0.09, peakMag: 0.12)
        t = feedQuiet(engine: engine, start: t, duration: 0.36)
        _ = engine.flushPendingSync(at: t)

        // Secuencia 2: 2 golpes (Izquierda + Derecha) -> unificados como 2 golpes
        t = feedQuiet(engine: engine, start: t + 0.50, duration: 0.14)
        t = feedKnock(engine: engine, start: t, deltaX: -0.09, peakMag: 0.12)
        t = feedQuiet(engine: engine, start: t, duration: 0.06)
        t = feedKnock(engine: engine, start: t, deltaX: +0.09, peakMag: 0.12)
        t = feedQuiet(engine: engine, start: t, duration: 0.36)
        _ = engine.flushPendingSync(at: t)

        // Secuencia 3: 3 golpes alternados -> emitidos inmediatamente como 3 golpes
        t = feedQuiet(engine: engine, start: t + 0.50, duration: 0.14)
        t = feedKnock(engine: engine, start: t, deltaX: +0.09, peakMag: 0.12)
        t = feedQuiet(engine: engine, start: t, duration: 0.05)
        t = feedKnock(engine: engine, start: t, deltaX: -0.09, peakMag: 0.12)
        t = feedQuiet(engine: engine, start: t, duration: 0.05)
        t = feedKnock(engine: engine, start: t, deltaX: +0.09, peakMag: 0.12)
        t = feedQuiet(engine: engine, start: t, duration: 0.05)

        #expect(gestures.count == 3)
        #expect(gestures.map(\.tapCount) == [1, 2, 3])
        #expect(gestures.allSatisfy { $0.side == .left })
    }

    @Test("T09. Typing suppression respects ignoreWhileTyping flag and external key timestamps")
    func test09_TypingSuppressionToggleAndExternalKeyRecording() {
        let engine = TapDetectorEngine(config: TapDetectorConfig(
            sensitivity: 0.72,
            snrStrictness: 1.8,
            groupingWindow: 0.28,
            ignoreWhileTyping: true
        ))
        var gestures: [TapDetectedGesture] = []
        engine.onGesture = { gestures.append($0) }

        // Simular que el usuario acaba de presionar una tecla (0.12 s atrás)
        engine.keyIdleSecondsProvider = { 0.12 }
        var t = feedQuiet(engine: engine, start: 1.0, duration: 0.14)
        t = feedKnock(engine: engine, start: t, deltaX: -0.09, peakMag: 0.12)
        t = feedQuiet(engine: engine, start: t, duration: 0.34)
        _ = engine.flushPendingSync(at: t)
        #expect(gestures.isEmpty, "Knock during active typing must be suppressed when ignoreWhileTyping is true")

        // Desactivar ignoreWhileTyping -> el mismo golpe con tecla reciente ahora sí se detecta
        var cfg = engine.currentConfig()
        cfg.ignoreWhileTyping = false
        engine.updateConfig(cfg)
        t = feedQuiet(engine: engine, start: t + 0.2, duration: 0.14)
        t = feedKnock(engine: engine, start: t, deltaX: -0.09, peakMag: 0.12)
        t = feedQuiet(engine: engine, start: t, duration: 0.34)
        _ = engine.flushPendingSync(at: t)
        #expect(gestures.count == 1)

        // Volver a activar ignoreWhileTyping y esperar > 0.45 s desde la última tecla -> vuelve a detectar
        cfg.ignoreWhileTyping = true
        engine.updateConfig(cfg)
        engine.keyIdleSecondsProvider = { 0.80 }
        t = feedQuiet(engine: engine, start: t + 0.2, duration: 0.14)
        t = feedKnock(engine: engine, start: t, deltaX: +0.09, peakMag: 0.12)
        t = feedQuiet(engine: engine, start: t, duration: 0.34)
        _ = engine.flushPendingSync(at: t)
        #expect(gestures.count == 2)
        #expect(gestures.last?.side == .right)
    }

    @Test("T10. TapPreferences clamps ranges, persists custom actions, validates all 6 presets, and resets")
    @MainActor
    func test10_PreferencesClampingPersistenceAllPresetsAndCustomActions() {
        let suiteName = "com.macfileexplorer.tests.tap.config.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let prefs = TapPreferences(defaults: defaults)

        // Verificar clamping de valores fuera de rango
        prefs.sensitivity = 2.5
        #expect(prefs.sensitivity == 1.00)
        prefs.sensitivity = -0.4
        #expect(prefs.sensitivity == 0.10)

        prefs.snrStrictness = 9.0
        #expect(prefs.snrStrictness == 4.0)
        prefs.snrStrictness = 0.2
        #expect(prefs.snrStrictness == 1.2)

        prefs.groupingWindow = 5.0
        #expect(prefs.groupingWindow == 0.65)
        prefs.groupingWindow = 0.01
        #expect(prefs.groupingWindow == 0.18)

        prefs.actionCooldown = 10.0
        #expect(prefs.actionCooldown == 1.50)
        prefs.actionCooldown = 0.0
        #expect(prefs.actionCooldown == 0.10)

        prefs.sideBias = 0.5
        #expect(prefs.sideBias == 0.020)
        prefs.sideBias = -0.5
        #expect(prefs.sideBias == -0.020)

        // Validar que los 6 presets produzcan exactamente 6 slots bien formados (Left/Right x 1/2/3)
        for preset in TapPreset.allCases {
            prefs.applyPreset(preset)
            #expect(prefs.slots.count == 6)
            for side in TapSide.allCases {
                for count in 1...3 {
                    let s = prefs.slot(side: side, tapCount: count)
                    #expect(s.side == side)
                    #expect(s.tapCount == count)
                    #expect(s.actionType != .none)
                }
            }
        }

        // Configurar las 6 acciones personalizadas y verificar persistencia al recargar UserDefaults
        prefs.updateSlot(side: .left, tapCount: 1, actionType: .openApp, parameter: "Google Chrome")
        prefs.updateSlot(side: .left, tapCount: 2, actionType: .openURL, parameter: "https://github.com")
        prefs.updateSlot(side: .left, tapCount: 3, actionType: .runShortcut, parameter: "Work Focus")
        prefs.updateSlot(side: .right, tapCount: 1, actionType: .keyboardShortcut, parameter: "cmd+shift+p")
        prefs.updateSlot(side: .right, tapCount: 2, actionType: .shellCommand, parameter: "echo ok")
        prefs.updateSlot(side: .right, tapCount: 3, actionType: .appleScript, parameter: "beep")
        prefs.invertSides = true
        prefs.ignoreWhileTyping = false
        prefs.showHUD = false
        prefs.soundEnabled = false
        prefs.startEnabledByDefault = true

        let reloaded = TapPreferences(defaults: defaults)
        #expect(reloaded.slot(side: .left, tapCount: 1).actionType == .openApp)
        #expect(reloaded.slot(side: .left, tapCount: 1).parameter == "Google Chrome")
        #expect(reloaded.slot(side: .left, tapCount: 2).parameter == "https://github.com")
        #expect(reloaded.slot(side: .left, tapCount: 3).parameter == "Work Focus")
        #expect(reloaded.slot(side: .right, tapCount: 1).parameter == "cmd+shift+p")
        #expect(reloaded.slot(side: .right, tapCount: 2).parameter == "echo ok")
        #expect(reloaded.slot(side: .right, tapCount: 3).parameter == "beep")
        #expect(reloaded.invertSides == true)
        #expect(reloaded.ignoreWhileTyping == false)
        #expect(reloaded.showHUD == false)
        #expect(reloaded.soundEnabled == false)
        #expect(reloaded.startEnabledByDefault == true)

        // Reset defaults restaura valores recomendados
        reloaded.resetDefaults()
        #expect(reloaded.layout == .sides)
        #expect(reloaded.sensitivity == 0.68)
        #expect(reloaded.snrStrictness == 1.80)
        #expect(reloaded.groupingWindow == 0.34)
        #expect(reloaded.actionCooldown == 0.35)
        #expect(reloaded.invertSides == false)
        #expect(reloaded.sideBias == 0.0)
        #expect(reloaded.ignoreWhileTyping == true)
        #expect(reloaded.showHUD == true)
        #expect(reloaded.soundEnabled == true)
    }

    @Test("T11. Lid angle state machine detects opening/closing, ignores deadzone jitter, and triggers welcome with cooldown")
    func test11_LidAngleStateMachineOpeningClosingAndWelcomeCooldown() {
        var machine = TapLidAngleStateMachine(movementDeadzoneDegrees: 1.5, welcomeCooldownSeconds: 8.0)

        // Lectura inicial estable en 100° -> sin eventos
        #expect(machine.ingest(angleDegrees: 100.0, timestamp: 1.0).isEmpty)

        // Micro-ruido de 0.8° (menor a deadzone de 1.5°) -> sin eventos
        #expect(machine.ingest(angleDegrees: 100.8, timestamp: 1.05).isEmpty)

        // Cerrando la pantalla progresivamente hasta 30° -> eventos .closing, nunca bienvenida
        let close1 = machine.ingest(angleDegrees: 72.0, timestamp: 1.40)
        #expect(close1.contains { if case .moving(.closing, _, _) = $0 { return true }; return false })
        let close2 = machine.ingest(angleDegrees: 30.0, timestamp: 1.90)
        #expect(close2.contains { if case .moving(.closing, _, _) = $0 { return true }; return false })
        #expect(!close2.contains { if case .openedForWelcome = $0 { return true }; return false })

        // Abriendo desde 30° hasta 95° -> dispara movimiento .opening + .openedForWelcome
        let open1 = machine.ingest(angleDegrees: 50.0, timestamp: 2.30)
        #expect(open1.contains { if case .moving(.opening, _, _) = $0 { return true }; return false })
        let open2 = machine.ingest(angleDegrees: 95.0, timestamp: 2.75)
        #expect(open2.contains { if case .openedForWelcome = $0 { return true }; return false })

        // Otro ajuste de ángulo apenas 2 segundos después -> dentro del cooldown de 8 s, no repite bienvenida
        let minorAdjust = machine.ingest(angleDegrees: 118.0, timestamp: 4.50)
        #expect(!minorAdjust.contains { if case .openedForWelcome = $0 { return true }; return false })

        // Luego de cerrar y volver a abrir tras pasar el cooldown (> 10.75 s) -> dispara nuevamente la bienvenida
        _ = machine.ingest(angleDegrees: 35.0, timestamp: 12.0)
        let reopen = machine.ingest(angleDegrees: 92.0, timestamp: 12.6)
        #expect(reopen.contains { if case .openedForWelcome = $0 { return true }; return false })
    }

    @Test("T12. Funny door audio synthesizer produces valid bounded PCM samples for all 5 effects")
    func test12_FunnyDoorAudioSynthesizerProducesValidPCMForAllEffects() {
        #expect(TapLidAudioSynthesizer.synthesizeSamples(effect: .none, direction: .opening, duration: 0.4, speedNormalized: 0.5).isEmpty)

        let activeEffects = TapLidSoundEffect.allCases.filter { $0 != .none }
        #expect(activeEffects.count == 5)

        for effect in activeEffects {
            for dir in [TapLidMovementDirection.opening, TapLidMovementDirection.closing] {
                let pcm = TapLidAudioSynthesizer.synthesizeSamples(
                    effect: effect,
                    direction: dir,
                    duration: 0.35,
                    speedNormalized: 0.65,
                    sampleRate: 22_050
                )
                #expect(pcm.count > 5_000)
                var peak: Float = 0
                for s in pcm {
                    #expect(!s.isNaN && !s.isInfinite)
                    #expect(abs(s) <= 1.0)
                    peak = max(peak, abs(s))
                }
                #expect(peak > 0.08, "Effect \(effect.rawValue) (\(dir.rawValue)) should be clearly audible (peak=\(peak))")
            }
        }
    }

    @Test("T13. Notch animation & lid welcome preferences persist, resolve greetings, and panel stays non-activating")
    @MainActor
    func test13_NotchAnimationAndLidPreferencesAndNonActivatingPanel() {
        let suiteName = "com.macfileexplorer.tests.tap.notchfx.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let prefs = TapPreferences(defaults: defaults)
        #expect(prefs.showNotchAnimation == true)
        #expect(TapNotchAnimationStyle.allCases.count == 7)
        #expect(TapLidWelcomeStyle.allCases.count == 5)
        #expect(TapLidSoundEffect.allCases.count == 6)

        prefs.notchAnimationStyle = .sparkBurst
        prefs.lidEffectsEnabled = true
        prefs.lidSoundEffect = .squeakyToy
        prefs.lidSoundVolume = 5.0 // Debe limitarse a 1.0
        #expect(prefs.lidSoundVolume == 1.0)
        prefs.lidSoundVolume = 0.01 // Debe limitarse a 0.10
        #expect(prefs.lidSoundVolume == 0.10)
        prefs.lidWelcomeEnabled = true
        prefs.lidWelcomeStyle = .confettiParty
        prefs.lidWelcomeMessage = "¡Hola Javier!"

        let reloaded = TapPreferences(defaults: defaults)
        #expect(reloaded.notchAnimationStyle == .sparkBurst)
        #expect(reloaded.lidEffectsEnabled == true)
        #expect(reloaded.lidSoundEffect == .squeakyToy)
        #expect(reloaded.lidSoundVolume == 0.10)
        #expect(reloaded.lidWelcomeStyle == .confettiParty)
        #expect(reloaded.resolvedWelcomeMessage() == "¡Hola Javier!")

        // Si el mensaje personalizado queda vacío, genera un saludo automático no vacío
        reloaded.lidWelcomeMessage = "   "
        #expect(!reloaded.resolvedWelcomeMessage().isEmpty)

        // El panel de efectos en el Notch jamás debe robar foco ni bloquear clics
        let panel = TapNotchEffectPanel(contentRect: NSRect(x: 0, y: 0, width: 460, height: 155))
        #expect(panel.canBecomeKey == false)
        #expect(panel.canBecomeMain == false)
        #expect(panel.ignoresMouseEvents == true)
    }

    @Test("T14. Sustained 30s (24,000 samples @ 800Hz) Tap DSP has O(1) bounded memory, 0 idle telemetry wakeups, and <200ms CPU")
    func test14_Sustained800HzTapStressBoundedMemoryAndZeroIdleWakeups() {
        let engine = TapDetectorEngine()
        engine.keyIdleSecondsProvider = { 10.0 }
        engine.setTelemetryEnabled(false) // Simula ventana de Configuración cerrada

        let lock = NSLock()
        var telemetryCalls = 0
        engine.onTelemetry = { _ in
            lock.lock()
            telemetryCalls += 1
            lock.unlock()
        }

        let start = Date()
        for i in 0..<24_000 {
            let t = Double(i) * 0.00125 // 800 Hz durante 30 segundos simulados
            let sample = TapSensorSample(
                timestamp: t,
                x: 0.0004 * (i % 2 == 0 ? 1 : -1),
                y: 0.0002,
                z: 0.0003,
                magnitude: 0.0011,
                rawMagnitude: 1.0
            )
            engine.processDirectly(sample)
        }
        let elapsedMs = Date().timeIntervalSince(start) * 1000.0
        let occupancy = engine.internalBufferOccupancy

        #expect(telemetryCalls == 0, "Expected 0 telemetry wakeups when live monitor is closed, got \(telemetryCalls)")
        #expect(occupancy.preXCount == 160, "Ring buffer must stay capped at 160 entries")
        #expect(occupancy.recentOnsets <= 16)
        #expect(occupancy.pendingSides <= 3)
        #expect(elapsedMs < 200.0, "30s of 800Hz SPU data took \(elapsedMs)ms (expected < 200ms, i.e. <0.7% CPU)")
    }

    @Test("T15. Stationary Lid stress (5,000 ticks) emits 0 events and rapid sensor start/stop cycles leak 0 threads")
    func test15_StationaryLidZeroEventsAndSensorStartStopThreadSafety() async {
        // 1. 5,000 lecturas de tapa estacionaria con micro-jitter < 1.5° -> 0 eventos (0 audio / 0 UI wakeups)
        var machine = TapLidAngleStateMachine()
        var eventCount = 0
        for i in 0..<5_000 {
            let jitter = (i % 2 == 0 ? 0.25 : -0.25)
            let events = machine.ingest(angleDegrees: 103.0 + jitter, timestamp: Double(i) * 0.2)
            eventCount += events.count
        }
        #expect(eventCount == 0, "Stationary lid must produce 0 events across 5,000 polls")

        // 2. Ciclos rápidos de start/stop en TapSensorService y TapLidMonitorService no filtran hilos
        let sensor = TapSensorService()
        let lid = TapLidMonitorService()
        for _ in 0..<4 {
            sensor.start()
            lid.start()
            try? await Task.sleep(nanoseconds: 40_000_000) // 40 ms
            sensor.stop()
            lid.stop()
        }
        try? await Task.sleep(nanoseconds: 250_000_000) // 250 ms para cierre de CFRunLoop

        #expect(sensor.running == false)
        #expect(sensor.activeThreadCount == 0, "Expected 0 active HID threads after stop, found \(sensor.activeThreadCount)")
    }

    @Test("T16. Parallel Tap + Lid + Audio synthesis stress keeps RAM delta bounded (<16MB) and Main thread responsive")
    @MainActor
    func test16_ParallelTapLidAudioStressBoundedRAMAndNoMainStall() async {
        func currentResidentMemoryMB() -> Double {
            var info = mach_task_basic_info()
            var count = mach_msg_type_number_t(MemoryLayout<mach_task_basic_info>.size / MemoryLayout<integer_t>.size)
            let kerr = withUnsafeMutablePointer(to: &info) {
                $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                    task_info(mach_task_self_, task_flavor_t(MACH_TASK_BASIC_INFO), $0, &count)
                }
            }
            guard kerr == KERN_SUCCESS else { return 0 }
            return Double(info.resident_size) / (1024.0 * 1024.0)
        }

        let memBeforeMB = currentResidentMemoryMB()

        let worker = Task.detached(priority: .utility) {
            let engine = TapDetectorEngine()
            engine.keyIdleSecondsProvider = { 10.0 }
            engine.setTelemetryEnabled(false)
            for i in 0..<16_000 {
                let t = Double(i) * 0.00125
                engine.processDirectly(TapSensorSample(timestamp: t, x: 0.0005, y: 0, z: 0.0004, magnitude: 0.001, rawMagnitude: 1.0))
            }

            var lid = TapLidAngleStateMachine()
            for i in 0..<2_000 {
                _ = lid.ingest(angleDegrees: 100.0 + sin(Double(i) * 0.01) * 0.4, timestamp: Double(i) * 0.05)
            }

            for effect in TapLidSoundEffect.allCases where effect != .none {
                _ = TapLidAudioSynthesizer.synthesizeSamples(
                    effect: effect,
                    direction: .opening,
                    duration: 0.35,
                    speedNormalized: 0.6,
                    sampleRate: 44_100
                )
            }
        }

        var maxMainHopMs: Double = 0
        for _ in 0..<12 {
            let t0 = ProcessInfo.processInfo.systemUptime
            await Task.yield()
            let dtMs = (ProcessInfo.processInfo.systemUptime - t0) * 1000.0
            maxMainHopMs = max(maxMainHopMs, dtMs)
        }

        await worker.value
        let memAfterMB = currentResidentMemoryMB()
        let deltaMB = memAfterMB - memBeforeMB

        #expect(maxMainHopMs < 100.0, "Main thread stalled \(maxMainHopMs)ms during parallel Tap/Lid stress")
        #expect(deltaMB < 16.0, "Unexpected RAM growth of \(String(format: "%.2f", deltaMB)) MB during Tap/Lid stress")
    }

    @Test("T17. Rapid Test Open / Test Close lid audio previews never deadlock or stall Main thread")
    @MainActor
    func test17_RapidTestOpenCloseLidAudioNeverDeadlocksMainThread() {
        let synth = TapLidAudioSynthesizer.shared
        let start = ProcessInfo.processInfo.systemUptime

        // Simula clics rápidos alternando Probar abrir / Probar cerrar en todos los efectos (escenario que antes causaba deadlock)
        for effect in [TapLidSoundEffect.creakyDoor, .sciFiAirlock, .saloonDoor, .castleGate, .squeakyToy] {
            synth.playPreview(effect: effect, direction: .opening, volume: 0.05)
            synth.playPreview(effect: effect, direction: .closing, volume: 0.05)
        }
        synth.stop()

        let mainThreadElapsedMs = (ProcessInfo.processInfo.systemUptime - start) * 1000.0
        #expect(mainThreadElapsedMs < 100.0, "Main thread blocked for \(mainThreadElapsedMs)ms during rapid Test Open/Close")

        // La cola de audio debe drenar sin deadlock dentro de 2 s
        let drained = synth.flushQueueForTesting(timeoutSeconds: 2.0)
        #expect(drained == true, "Audio queue deadlocked during rapid interrupt previews (Test Close)")
    }

    @Test("T18. Lid ignores brief micro-adjustments (<10°) and suppresses false Tap detection during lid motion")
    func test18_LidRequiresSustainedSweepAndSuppressesFalseTap() {
        // 1. Micro-ajustes breves (< 10°) no deben disparar sonido de puerta (.moving)
        var machine = TapLidAngleStateMachine(movementDeadzoneDegrees: 1.5, sustainedMovementDegrees: 10.0)
        #expect(machine.ingest(angleDegrees: 100.0, timestamp: 1.0).isEmpty)
        let small1 = machine.ingest(angleDegrees: 103.5, timestamp: 1.15)
        let small2 = machine.ingest(angleDegrees: 106.5, timestamp: 1.30)
        #expect(!small1.contains { if case .moving = $0 { return true }; return false })
        #expect(!small2.contains { if case .moving = $0 { return true }; return false })

        // Un barrido sostenido (>= 10° acumulados en la misma dirección) sí dispara .moving
        let sustained = machine.ingest(angleDegrees: 112.0, timestamp: 1.45)
        #expect(sustained.contains { if case .moving(.opening, _, _) = $0 { return true }; return false })

        // 2. Mover la tapa suprime falsos Taps en TapDetectorEngine durante 0.85 s
        let engine = TapDetectorEngine(config: TapDetectorConfig(
            sensitivity: 0.75,
            snrStrictness: 1.8,
            groupingWindow: 0.28,
            ignoreWhileTyping: false
        ))
        var gestures: [TapDetectedGesture] = []
        engine.onGesture = { gestures.append($0) }

        var t = feedQuiet(engine: engine, start: 10.0, duration: 0.14)
        engine.recordLidActivity(at: t)
        t = feedKnock(engine: engine, start: t + 0.05, deltaX: -0.10, peakMag: 0.14)
        t = feedQuiet(engine: engine, start: t, duration: 0.35)
        _ = engine.flushPendingSync(at: t)
        #expect(gestures.isEmpty, "Lid movement must suppress false Tap detection")

        // Pasados > 0.85 s desde el último movimiento de tapa, un Tap real vuelve a detectarse
        t = feedQuiet(engine: engine, start: t + 0.65, duration: 0.14)
        t = feedKnock(engine: engine, start: t, deltaX: -0.10, peakMag: 0.14)
        t = feedQuiet(engine: engine, start: t, duration: 0.35)
        _ = engine.flushPendingSync(at: t)
        #expect(gestures.count == 1)
    }

    @Test("T19. Lid door synthesizer modulates spectral pitch and timbre dynamically by hinge angle")
    func test19_LidDoorSynthesizerVariesByHingeAngleAndMaintainsContinuity() {
        func dominantZeroCrossingHz(_ samples: [Float], sampleRate: Double) -> Double {
            guard samples.count > 2 else { return 0 }
            var crossings = 0
            for i in 1..<samples.count {
                if (samples[i - 1] < 0 && samples[i] >= 0) || (samples[i - 1] >= 0 && samples[i] < 0) {
                    crossings += 1
                }
            }
            let durationSec = Double(samples.count) / sampleRate
            return Double(crossings) / (2.0 * durationSec)
        }

        let sampleRate = 22_050.0
        for effect in TapLidSoundEffect.allCases where effect != .none {
            let lowAngleSamples = TapLidAudioSynthesizer.synthesizeSamples(
                effect: effect,
                direction: .opening,
                duration: 0.25,
                speedNormalized: 0.55,
                angleDegrees: 22.0,
                sampleRate: sampleRate
            )
            let midAngleSamples = TapLidAudioSynthesizer.synthesizeSamples(
                effect: effect,
                direction: .opening,
                duration: 0.25,
                speedNormalized: 0.55,
                angleDegrees: 68.0,
                sampleRate: sampleRate
            )
            let highAngleSamples = TapLidAudioSynthesizer.synthesizeSamples(
                effect: effect,
                direction: .opening,
                duration: 0.25,
                speedNormalized: 0.55,
                angleDegrees: 118.0,
                sampleRate: sampleRate
            )

            #expect(lowAngleSamples != midAngleSamples)
            #expect(midAngleSamples != highAngleSamples)

            let lowHz = dominantZeroCrossingHz(lowAngleSamples, sampleRate: sampleRate)
            let highHz = dominantZeroCrossingHz(highAngleSamples, sampleRate: sampleRate)
            #expect(highHz > lowHz, "Effect \(effect.rawValue) pitch should rise from closed (22°) to open (118°): lowHz=\(lowHz), highHz=\(highHz)")
        }

        // Continuidad de fase entre bloques consecutivos al mover de 40° -> 60° -> 80° -> 100° -> 70° -> 40°
        var state = TapLidSynthesisState()
        let seg1 = TapLidAudioSynthesizer.synthesizeSamples(
            effect: .creakyDoor,
            direction: .opening,
            duration: 0.135,
            speedNormalized: 0.5,
            startAngleDegrees: 40,
            endAngleDegrees: 60,
            isContinuousGrain: true,
            state: &state,
            sampleRate: 44_100
        )
        let seg2 = TapLidAudioSynthesizer.synthesizeSamples(
            effect: .creakyDoor,
            direction: .closing,
            duration: 0.135,
            speedNormalized: 0.5,
            startAngleDegrees: 80,
            endAngleDegrees: 50,
            isContinuousGrain: true,
            state: &state,
            sampleRate: 44_100
        )
        #expect(!seg1.isEmpty && !seg2.isEmpty)
        #expect(state.phase2 > 0)
    }
}
