import CoreGraphics
import Foundation

/// Configuración inmutable consumida por el motor DSP `TapDetectorEngine`.
public struct TapDetectorConfig: Equatable, Sendable {
    public var sensitivity: Double
    public var snrStrictness: Double
    public var groupingWindow: Double
    public var invertSides: Bool
    public var sideBias: Double
    public var ignoreWhileTyping: Bool
    public var layout: TapDetectionLayout

    public init(
        sensitivity: Double = 0.68,
        snrStrictness: Double = 1.80,
        groupingWindow: Double = 0.34,
        invertSides: Bool = false,
        sideBias: Double = 0.0,
        ignoreWhileTyping: Bool = true,
        layout: TapDetectionLayout = .sides
    ) {
        self.sensitivity = min(max(sensitivity, 0.10), 1.00)
        self.snrStrictness = min(max(snrStrictness, 1.2), 4.0)
        self.groupingWindow = min(max(groupingWindow, 0.18), 0.65)
        self.invertSides = invertSides
        self.sideBias = min(max(sideBias, -0.020), 0.020)
        self.ignoreWhileTyping = ignoreWhileTyping
        self.layout = layout
    }

    /// Umbral mínimo de aceleración lineal (en g) calculado a partir de `sensitivity`.
    public var baseThresholdG: Double {
        let clamped = min(max(sensitivity, 0.10), 1.00)
        return 0.014 + pow(1.0 - clamped, 1.65) * 0.110
    }
}

/// Instantánea ligera de telemetría para el monitor en vivo en la ventana de configuración.
public struct TapDetectorTelemetry: Sendable {
    public let currentMagnitude: Double
    public let currentX: Double
    public let noiseFloor: Double
    public let effectiveThreshold: Double
    public let pendingTapCount: Int
    public let lastRejectReason: String?

    public init(
        currentMagnitude: Double,
        currentX: Double,
        noiseFloor: Double,
        effectiveThreshold: Double,
        pendingTapCount: Int,
        lastRejectReason: String?
    ) {
        self.currentMagnitude = currentMagnitude
        self.currentX = currentX
        self.noiseFloor = noiseFloor
        self.effectiveThreshold = effectiveThreshold
        self.pendingTapCount = pendingTapCount
        self.lastRejectReason = lastRejectReason
    }
}

/// Motor DSP de detección y clasificación de golpes (1, 2 o 3 golpes; Izquierda vs Derecha).
///
/// Optimizaciones de CPU y memoria:
/// - **Buffer circular fijo (`preXRing`, 160 slots, O(1))**: cero desplazamientos de memoria ni realocaciones a 800 Hz.
/// - **`processDirectly(_:)`**: ejecuta el DSP inline en el hilo dedicado `MacFileExplorer.Tap.SPU.HID` (0 saltos GCD/s en reposo).
/// - **Telemetría bajo demanda (`isTelemetryEnabled`)**: 0 wakeups hacia Main Thread cuando la ventana de Configuración está cerrada.
public final class TapDetectorEngine: @unchecked Sendable {
    public var onGesture: ((TapDetectedGesture) -> Void)?
    public var onTelemetry: ((TapDetectorTelemetry) -> Void)?

    private let timerQueue = DispatchQueue(label: "com.macfileexplorer.tap.detector.timer", qos: .userInteractive)
    private let stateLock = NSLock()

    private var config: TapDetectorConfig
    private var telemetryEnabled: Bool = false

    // Filtros y ring buffer fijo O(1) de línea base X pre-golpe (160 slots = ~200 ms a 800 Hz)
    private var noiseFloor: Double = 0.003
    private var magEMA: Double = 0.002
    private var preXRingTimestamps = [Double](repeating: -100.0, count: 160)
    private var preXRingValues = [Double](repeating: 0.0, count: 160)
    private var preXWriteIndex: Int = 0
    private var preXCount: Int = 0
    private var lastSampleTimestamp: Double = 0

    // Captura del golpe en curso
    private var capturingTap = false
    private var captureStartTime: Double = 0
    private var captureBaselineX: Double = 0
    private var captureWeightedXSum: Double = 0
    private var captureWeightSum: Double = 0
    private var capturePeakX: Double = 0
    private var capturePeakAbsX: Double = 0
    private var capturePeakMag: Double = 0
    private var captureIsSimulated = false
    private var captureTailElevatedSamples = 0
    private var captureTailTotalSamples = 0
    private var lastTapOnsetTime: Double = -10

    // Agrupación de 1, 2 o 3 golpes
    private var pendingCount: Int = 0
    private var pendingSides: [TapSide] = []
    private var pendingPeakMag: Double = 0
    private var pendingPeakX: Double = 0
    private var pendingSimulated: Bool = false
    private var pendingLastTapTime: Double = 0
    private var pendingFlushWorkItem: DispatchWorkItem?

    // Anti-falsos positivos (teclado + ráfaga continua + movimiento de tapa)
    private var recentOnsetTimes: [Double] = []
    private var burstLockoutUntil: Double = 0
    private var lastExternalKeyActivityTime: Double = -10
    private var lastLidActivityTime: Double = -10
    private var lastRejectReason: String?

    // Throttle de telemetría hacia la UI (~20 Hz solo cuando telemetryEnabled == true)
    private var lastTelemetryEmitTime: Double = 0
    private var windowPeakMagForUI: Double = 0
    private var windowPeakXForUI: Double = 0

    /// Inyectable en tests unitarios para simular tiempo transcurrido desde la última tecla presionada.
    public var keyIdleSecondsProvider: (() -> Double)?

    private static let ringCapacity = 160
    private static let captureDuration = 0.085
    private static let attackWindow = 0.034
    private static let attackTau = 0.011
    private static let refractoryWindow = 0.095
    private static let typingSuppressionWindow = 0.45
    private static let burstWindow = 0.50
    private static let burstMaxImpulses = 4
    private static let burstLockoutDuration = 0.75
    private static let telemetryInterval = 1.0 / 20.0

    public init(config: TapDetectorConfig = TapDetectorConfig()) {
        self.config = config
        self.pendingSides.reserveCapacity(4)
        self.recentOnsetTimes.reserveCapacity(8)
    }

    public func updateConfig(_ newConfig: TapDetectorConfig) {
        stateLock.lock()
        config = newConfig
        stateLock.unlock()
    }

    public func setTelemetryEnabled(_ enabled: Bool) {
        stateLock.lock()
        telemetryEnabled = enabled
        if !enabled {
            windowPeakMagForUI = 0
            windowPeakXForUI = 0
        }
        stateLock.unlock()
    }

    public func currentConfig() -> TapDetectorConfig {
        stateLock.lock()
        defer { stateLock.unlock() }
        return config
    }

    /// Métrica de diagnóstico para tests de memoria acotada.
    public var internalBufferOccupancy: (preXCount: Int, recentOnsets: Int, pendingSides: Int) {
        stateLock.lock()
        defer { stateLock.unlock() }
        return (preXCount, recentOnsetTimes.count, pendingSides.count)
    }

    public func recordTypingActivity(at timestamp: Double = ProcessInfo.processInfo.systemUptime) {
        stateLock.lock()
        lastExternalKeyActivityTime = max(lastExternalKeyActivityTime, timestamp)
        stateLock.unlock()
    }

    /// Registra movimiento de la tapa/monitor del MacBook para suprimir falsos Taps durante 0.85 s.
    public func recordLidActivity(at timestamp: Double = ProcessInfo.processInfo.systemUptime) {
        stateLock.lock()
        lastLidActivityTime = max(lastLidActivityTime, timestamp)
        clearPendingLocked()
        stateLock.unlock()
    }

    public func reset() {
        stateLock.lock()
        noiseFloor = 0.003
        magEMA = 0.002
        preXWriteIndex = 0
        preXCount = 0
        lastSampleTimestamp = 0
        capturingTap = false
        lastTapOnsetTime = -10
        clearPendingLocked()
        recentOnsetTimes.removeAll(keepingCapacity: true)
        burstLockoutUntil = 0
        lastRejectReason = nil
        windowPeakMagForUI = 0
        windowPeakXForUI = 0
        stateLock.unlock()
    }

    /// Ruta de producción optimizada: procesa inline en el hilo dedicado SPU HID sin despachar 800 closures/s por GCD.
    public func processDirectly(_ sample: TapSensorSample) {
        let emitted = processInternal(sample, scheduleAsyncTimer: true)
        if let emitted {
            onGesture?(emitted)
        }
    }

    /// Alias asíncrono opcional para llamadas desde hilos que no deben ejecutar el DSP inline.
    public func process(_ sample: TapSensorSample) {
        timerQueue.async { [weak self] in
            self?.processDirectly(sample)
        }
    }

    /// Procesamiento síncrono determinista para tests unitarios y simulaciones controladas.
    @discardableResult
    public func processSync(_ sample: TapSensorSample) -> TapDetectedGesture? {
        let emitted = processInternal(sample, scheduleAsyncTimer: false)
        if let emitted {
            onGesture?(emitted)
        }
        return emitted
    }

    /// Fuerza la emisión de un gesto pendiente si ya venció `groupingWindow`.
    @discardableResult
    public func flushPendingSync(at timestamp: Double) -> TapDetectedGesture? {
        stateLock.lock()
        var emitted: TapDetectedGesture?
        if capturingTap && (timestamp - captureStartTime) >= Self.captureDuration {
            emitted = finishCaptureLocked(at: timestamp, scheduleAsyncTimer: false)
        }
        if emitted == nil && pendingCount > 0 && (timestamp - pendingLastTapTime) >= config.groupingWindow {
            emitted = buildPendingGestureAndClearLocked(timestamp: timestamp)
        }
        stateLock.unlock()

        if let emitted {
            onGesture?(emitted)
        }
        return emitted
    }

    // MARK: - Núcleo DSP (O(1) por muestra, 0 heap allocations en estado estable)

    private func processInternal(_ sample: TapSensorSample, scheduleAsyncTimer: Bool) -> TapDetectedGesture? {
        stateLock.lock()

        let cfg = config
        let now = sample.timestamp
        lastSampleTimestamp = now

        var emittedGesture: TapDetectedGesture?

        // 1. Verificar expiración de agrupación previa
        if pendingCount > 0 && !capturingTap && (now - pendingLastTapTime) >= cfg.groupingWindow {
            emittedGesture = buildPendingGestureAndClearLocked(timestamp: now)
        }

        // 2. Insertar en buffer circular fijo O(1) cuando no estamos capturando un golpe
        if !capturingTap {
            preXRingTimestamps[preXWriteIndex] = now
            preXRingValues[preXWriteIndex] = sample.x
            preXWriteIndex = (preXWriteIndex + 1) % Self.ringCapacity
            if preXCount < Self.ringCapacity {
                preXCount += 1
            }
        }

        let baseThreshold = cfg.baseThresholdG
        let effectiveThreshold = max(baseThreshold, noiseFloor * cfg.snrStrictness)

        // 3. Captura del ataque direccional del golpe
        if capturingTap {
            let dt = now - captureStartTime
            if dt <= Self.captureDuration {
                let dx = sample.x - captureBaselineX
                if dt <= Self.attackWindow {
                    let weight = exp(-dt / Self.attackTau)
                    captureWeightedXSum += dx * weight
                    captureWeightSum += weight
                    if abs(dx) > capturePeakAbsX {
                        capturePeakAbsX = abs(dx)
                        capturePeakX = dx
                    }
                } else {
                    captureTailTotalSamples += 1
                    if sample.magnitude > capturePeakMag * 0.55 {
                        captureTailElevatedSamples += 1
                    }
                }
                if sample.magnitude > capturePeakMag {
                    capturePeakMag = sample.magnitude
                }
            } else {
                if let g = finishCaptureLocked(at: now, scheduleAsyncTimer: scheduleAsyncTimer) {
                    emittedGesture = g
                }
            }
        } else {
            // 4. Detección de inicio (onset)
            let delta = sample.magnitude - magEMA
            let isAboveThreshold = (delta >= effectiveThreshold) || (sample.magnitude >= effectiveThreshold * 1.15)
            let pastRefractory = (now - lastTapOnsetTime) >= Self.refractoryWindow

            if isAboveThreshold && pastRefractory {
                if !sample.isSimulated && now < burstLockoutUntil {
                    lastRejectReason = "Vibración continua ignorada"
                } else if !sample.isSimulated && (now - lastLidActivityTime) < 0.85 {
                    lastRejectReason = "Movimiento de pantalla ignorado"
                    lastTapOnsetTime = now
                } else if !sample.isSimulated && cfg.ignoreWhileTyping && isTypingActiveLocked(at: now) {
                    lastRejectReason = "Ignorado al escribir"
                    lastTapOnsetTime = now
                } else {
                    recentOnsetTimes.append(now)
                    recentOnsetTimes.removeAll { (now - $0) > Self.burstWindow }
                    if recentOnsetTimes.count > 16 {
                        recentOnsetTimes.removeFirst(recentOnsetTimes.count - 16)
                    }
                    if !sample.isSimulated && recentOnsetTimes.count >= Self.burstMaxImpulses {
                        burstLockoutUntil = now + Self.burstLockoutDuration
                        clearPendingLocked()
                        lastRejectReason = "Vibración continua ignorada"
                    } else {
                        beginCaptureLocked(sample: sample, at: now)
                    }
                }
            } else if sample.magnitude < min(baseThreshold, 0.035) {
                noiseFloor = min(max(noiseFloor * 0.97 + sample.magnitude * 0.03, 0.0008), 0.025)
            }

            magEMA = magEMA * 0.98 + sample.magnitude * 0.02
        }

        // 5. Telemetría emitida SOLO cuando la ventana de Configuración (o un observador de tests) está activa
        var telemetryToEmit: TapDetectorTelemetry?
        let telemetryCallback = onTelemetry
        let shouldEmitTelemetry = (telemetryEnabled || !scheduleAsyncTimer) && telemetryCallback != nil
        if shouldEmitTelemetry {
            if sample.magnitude > windowPeakMagForUI {
                windowPeakMagForUI = sample.magnitude
                windowPeakXForUI = sample.x
            }
            if (now - lastTelemetryEmitTime) >= Self.telemetryInterval || lastTelemetryEmitTime == 0 {
                lastTelemetryEmitTime = now
                telemetryToEmit = TapDetectorTelemetry(
                    currentMagnitude: windowPeakMagForUI,
                    currentX: windowPeakXForUI,
                    noiseFloor: noiseFloor,
                    effectiveThreshold: effectiveThreshold,
                    pendingTapCount: pendingCount,
                    lastRejectReason: lastRejectReason
                )
                windowPeakMagForUI = 0
                windowPeakXForUI = 0
            }
        }
        stateLock.unlock()

        if let telemetryToEmit {
            telemetryCallback?(telemetryToEmit)
        }
        return emittedGesture
    }

    private func beginCaptureLocked(sample: TapSensorSample, at now: Double) {
        // Promedio de línea base X pre-golpe en [now - 0.100, now - 0.012] recorriendo el ring buffer fijo
        var sumX = 0.0
        var countX = 0
        for i in 0..<preXCount {
            let age = now - preXRingTimestamps[i]
            if age >= 0.012 && age <= 0.100 {
                sumX += preXRingValues[i]
                countX += 1
            }
        }
        captureBaselineX = countX > 0 ? (sumX / Double(countX)) : 0.0

        let dx = sample.x - captureBaselineX
        capturingTap = true
        captureStartTime = now
        lastTapOnsetTime = now
        captureWeightedXSum = dx
        captureWeightSum = 1.0
        capturePeakX = dx
        capturePeakAbsX = abs(dx)
        capturePeakMag = sample.magnitude
        captureIsSimulated = sample.isSimulated
        captureTailElevatedSamples = 0
        captureTailTotalSamples = 0
        lastRejectReason = nil
    }

    private func finishCaptureLocked(at now: Double, scheduleAsyncTimer: Bool) -> TapDetectedGesture? {
        capturingTap = false

        // Rechazar movimientos sostenidos (no impulsivos) con enfriamiento de 300 ms para bloquear su borde final
        if !captureIsSimulated && captureTailTotalSamples >= 12 {
            let sustainedRatio = Double(captureTailElevatedSamples) / Double(captureTailTotalSamples)
            if sustainedRatio > 0.65 {
                burstLockoutUntil = max(burstLockoutUntil, now + 0.30)
                clearPendingLocked()
                lastRejectReason = "Movimiento sostenido ignorado"
                return nil
            }
        }

        let weightedMeanX = captureWeightSum > 0 ? (captureWeightedXSum / captureWeightSum) : 0.0
        let adjMean = weightedMeanX + config.sideBias
        let adjPeak = capturePeakX + config.sideBias

        var side: TapSide
        if abs(adjMean) >= 0.0020 {
            side = adjMean < 0 ? .left : .right
        } else if abs(adjPeak) >= 0.0035 {
            side = adjPeak < 0 ? .left : .right
        } else {
            side = (adjMean != 0 ? adjMean : adjPeak) <= 0 ? .left : .right
        }

        if config.invertSides {
            side = side.opposite
        }

        let effectiveSide: TapSide = (config.layout == .anySide) ? .left : side

        if pendingCount == 0 || (captureStartTime - pendingLastTapTime) > config.groupingWindow {
            pendingCount = 1
            pendingSides.removeAll(keepingCapacity: true)
            pendingSides.append(effectiveSide)
            pendingPeakMag = capturePeakMag
            pendingPeakX = adjPeak
            pendingSimulated = captureIsSimulated
            pendingLastTapTime = captureStartTime
        } else {
            pendingCount += 1
            pendingSides.append(effectiveSide)
            pendingPeakMag = max(pendingPeakMag, capturePeakMag)
            pendingLastTapTime = captureStartTime
        }

        if pendingCount >= 3 {
            return buildPendingGestureAndClearLocked(timestamp: now)
        }

        if scheduleAsyncTimer {
            schedulePendingFlushLocked(delay: config.groupingWindow)
        }
        return nil
    }

    private func schedulePendingFlushLocked(delay: Double) {
        pendingFlushWorkItem?.cancel()
        let expectedCount = pendingCount
        let expectedTapTime = pendingLastTapTime

        let item = DispatchWorkItem { [weak self] in
            guard let self else { return }
            self.stateLock.lock()
            var emitted: TapDetectedGesture?
            if !self.capturingTap,
               self.pendingCount == expectedCount,
               self.pendingLastTapTime == expectedTapTime,
               self.pendingCount > 0 {
                emitted = self.buildPendingGestureAndClearLocked(timestamp: ProcessInfo.processInfo.systemUptime)
            }
            self.stateLock.unlock()

            if let emitted {
                self.onGesture?(emitted)
            }
        }
        pendingFlushWorkItem = item
        timerQueue.asyncAfter(deadline: .now() + delay, execute: item)
    }

    private func buildPendingGestureAndClearLocked(timestamp: Double) -> TapDetectedGesture {
        let count = min(max(pendingCount, 1), 3)
        let leftVotes = pendingSides.filter { $0 == .left }.count
        let rightVotes = pendingSides.count - leftVotes
        let chosenSide: TapSide
        if config.layout == .anySide {
            chosenSide = .left
        } else if leftVotes == rightVotes {
            chosenSide = pendingSides.first ?? .left
        } else {
            chosenSide = leftVotes > rightVotes ? .left : .right
        }

        let gesture = TapDetectedGesture(
            side: chosenSide,
            tapCount: count,
            timestamp: timestamp,
            peakMagnitude: pendingPeakMag,
            peakX: pendingPeakX,
            isSimulated: pendingSimulated
        )
        clearPendingLocked()
        return gesture
    }

    private func clearPendingLocked() {
        pendingFlushWorkItem?.cancel()
        pendingFlushWorkItem = nil
        pendingCount = 0
        pendingSides.removeAll(keepingCapacity: true)
        pendingPeakMag = 0
        pendingPeakX = 0
        pendingSimulated = false
        pendingLastTapTime = 0
    }

    private func isTypingActiveLocked(at now: Double) -> Bool {
        if let customProvider = keyIdleSecondsProvider {
            return customProvider() < Self.typingSuppressionWindow
        }
        if (now - lastExternalKeyActivityTime) < Self.typingSuppressionWindow {
            return true
        }
        let combined = CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: .keyDown)
        let hid = CGEventSource.secondsSinceLastEventType(.hidSystemState, eventType: .keyDown)
        return min(combined, hid) < Self.typingSuppressionWindow
    }
}
