import AppKit
import AVFoundation
import Foundation

/// Sintetizador nativo de efectos sonoros graciosos de puerta/bisagra para la tapa del MacBook.
///
/// Diseño libre de deadlocks y sin bloqueo del hilo principal:
/// - Toda la síntesis PCM y el control de `AVAudioEngine` / `AVAudioPlayerNode` corren en una cola serial dedicada (`audioQueue`).
/// - **Cero `NSLock`** alrededor de llamadas a AVFoundation: los `completionHandler` de `scheduleBuffer` solo notifican
///   de forma asíncrona a `audioQueue`, por lo que `node.stop()` al interrumpir un sonido jamás puede producir deadlock.
/// - Detiene y libera automáticamente `AVAudioEngine` tras inactividad para mantener 0% de uso de audio/RAM en reposo.
/// Estado continuo de osciladores y filtros para enlazar segmentos sonoros al mover la tapa en vivo sin saltos.
public struct TapLidSynthesisState: Sendable {
    public var phase1: Double = 0
    public var phase2: Double = 0
    public var phase3: Double = 0
    public var lpState: Double = 0
    public var bpState1: Double = 0
    public var bpState2: Double = 0
    public var rngState: UInt64 = 0x5EED_C0DE_1234_5678

    public init() {}
}

public final class TapLidAudioSynthesizer: @unchecked Sendable {
    public static let shared = TapLidAudioSynthesizer()

    private let audioQueue = DispatchQueue(label: "com.macfileexplorer.tap.lid.audio", qos: .userInitiated)

    // Estado mutado EXCLUSIVAMENTE dentro de `audioQueue`
    private var engine: AVAudioEngine?
    private var playerNode: AVAudioPlayerNode?
    private var audioFormat: AVAudioFormat?
    private var autoStopWorkItem: DispatchWorkItem?
    private var autoReleaseWorkItem: DispatchWorkItem?
    private var lastLiveTriggerTime: Double = -10
    private var lastLiveAngleDegrees: Double?
    private var liveSynthesisState = TapLidSynthesisState()
    private var scheduledBuffersCount: Int = 0
    private var isCurrentlyPlayingLive = false
    private var isSystemSleeping = false
    private var wakeGraceWorkItem: DispatchWorkItem?

    private let sampleRate: Double = 44_100.0

    private init() {
        registerLifecycleObservers()
    }

    private func registerLifecycleObservers() {
        let wsCenter = NSWorkspace.shared.notificationCenter
        wsCenter.addObserver(
            forName: NSWorkspace.willSleepNotification,
            object: nil,
            queue: nil
        ) { [weak self] _ in
            guard let self else { return }
            self.audioQueue.async {
                self.wakeGraceWorkItem?.cancel()
                self.wakeGraceWorkItem = nil
                self.isSystemSleeping = true
                self.stopAndReleaseOnAudioQueue()
            }
        }

        wsCenter.addObserver(
            forName: NSWorkspace.didWakeNotification,
            object: nil,
            queue: nil
        ) { [weak self] _ in
            guard let self else { return }
            self.audioQueue.async {
                self.stopAndReleaseOnAudioQueue()
                self.isSystemSleeping = true
                self.wakeGraceWorkItem?.cancel()
                let grace = DispatchWorkItem { [weak self] in
                    guard let self else { return }
                    self.isSystemSleeping = false
                }
                self.wakeGraceWorkItem = grace
                // Esperar a que CoreAudio termine de reactivar el hardware de salida al despertar
                self.audioQueue.asyncAfter(deadline: .now() + 0.85, execute: grace)
            }
        }

        NotificationCenter.default.addObserver(
            forName: .AVAudioEngineConfigurationChange,
            object: nil,
            queue: nil
        ) { [weak self] _ in
            guard let self else { return }
            self.audioQueue.async {
                // Invalidar el grafo obsoleto ante cambios de salida/hardware para evitar NSException al reproducir
                self.stopAndReleaseOnAudioQueue()
            }
        }
    }

    /// Reproduce una demostración completa del efecto sonoro elegido barriendo el rango real de ángulos (nunca bloquea el hilo principal).
    public func playPreview(
        effect: TapLidSoundEffect,
        direction: TapLidMovementDirection = .opening,
        volume: Double = 0.78
    ) {
        guard effect != .none else { return }
        let vol = Float(min(max(volume, 0.05), 1.0))
        let duration = effect == .squeakyToy ? 0.72 : 1.25
        let rate = sampleRate
        let startAngle = (direction == .closing) ? 120.0 : 18.0
        let endAngle = (direction == .closing) ? 18.0 : 120.0

        audioQueue.async { [weak self] in
            guard let self else { return }
            var previewState = TapLidSynthesisState()
            let samples = Self.synthesizeSamples(
                effect: effect,
                direction: direction,
                duration: duration,
                speedNormalized: 0.65,
                startAngleDegrees: startAngle,
                endAngleDegrees: endAngle,
                isContinuousGrain: false,
                state: &previewState,
                sampleRate: rate
            )
            self.playSamplesOnAudioQueue(samples, volume: vol, interruptCurrent: true)
        }
    }

    /// Reproduce un segmento sonoro continuo modulado en vivo por el ángulo actual (`0°...140°`) y velocidad de la tapa.
    public func playLiveMovement(
        effect: TapLidSoundEffect,
        direction: TapLidMovementDirection,
        angleDegrees: Double = 75.0,
        angularSpeedDegPerSec: Double,
        volume: Double
    ) {
        guard effect != .none, direction != .idle else { return }

        let now = ProcessInfo.processInfo.systemUptime
        let speedNorm = min(max(angularSpeedDegPerSec / 75.0, 0.12), 1.0)
        let minInterval = 0.085
        let grainDuration = 0.135

        let vol = Float(min(max(volume, 0.05), 1.0))
        let rate = sampleRate
        let clampedAngle = min(max(angleDegrees, 0.0), 140.0)

        audioQueue.async { [weak self] in
            guard let self else { return }
            let elapsed = now - self.lastLiveTriggerTime
            guard elapsed >= minInterval else { return }
            guard self.scheduledBuffersCount < 3 else { return }

            // Si hubo una pausa prolongada entre movimientos, iniciar un nuevo gesto conservando el ángulo previo cercano
            if elapsed > 0.55 {
                self.liveSynthesisState = TapLidSynthesisState()
                self.lastLiveAngleDegrees = nil
            }

            let fallbackStart = (direction == .closing) ? min(140.0, clampedAngle + 6.0) : max(0.0, clampedAngle - 6.0)
            let startAngle = self.lastLiveAngleDegrees ?? fallbackStart
            self.lastLiveTriggerTime = now
            self.lastLiveAngleDegrees = clampedAngle

            let samples = Self.synthesizeSamples(
                effect: effect,
                direction: direction,
                duration: grainDuration,
                speedNormalized: speedNorm,
                startAngleDegrees: startAngle,
                endAngleDegrees: clampedAngle,
                isContinuousGrain: true,
                state: &self.liveSynthesisState,
                sampleRate: rate
            )
            self.playSamplesOnAudioQueue(samples, volume: vol, interruptCurrent: false)
        }
    }

    public func stop() {
        audioQueue.async { [weak self] in
            self?.stopAndReleaseOnAudioQueue()
        }
    }

    /// Utilidad de test para esperar de forma acotada a que la cola de audio termine el trabajo encolado.
    public func flushQueueForTesting(timeoutSeconds: Double = 2.0) -> Bool {
        let sem = DispatchSemaphore(value: 0)
        audioQueue.async {
            sem.signal()
        }
        return sem.wait(timeout: .now() + timeoutSeconds) == .success
    }

    // MARK: - Síntesis Procedural Determinista (Testeable sin hardware de audio)

    /// Normaliza un ángulo de tapa (`12°...127°`) en `[0.0 ... 1.0]` para modular tono, timbre y tensión de bisagra.
    public static func normalizedAngleFactor(for angleDegrees: Double) -> Double {
        min(max((angleDegrees - 12.0) / 115.0, 0.0), 1.0)
    }

    /// Sintetiza muestras PCM mono `[-1.0 ... 1.0]` moduladas por ángulo (`startAngleDegrees -> endAngleDegrees`) y velocidad.
    public static func synthesizeSamples(
        effect: TapLidSoundEffect,
        direction: TapLidMovementDirection,
        duration: Double,
        speedNormalized: Double,
        angleDegrees: Double = 75.0,
        sampleRate: Double = 44_100.0
    ) -> [Float] {
        var state = TapLidSynthesisState()
        let span = 6.0
        let startDeg = (direction == .closing) ? min(140.0, angleDegrees + span) : max(0.0, angleDegrees - span)
        return synthesizeSamples(
            effect: effect,
            direction: direction,
            duration: duration,
            speedNormalized: speedNormalized,
            startAngleDegrees: startDeg,
            endAngleDegrees: angleDegrees,
            isContinuousGrain: false,
            state: &state,
            sampleRate: sampleRate
        )
    }

    /// Sintetiza un bloque PCM preservando fase entre granos sucesivos para simular una puerta real al subir/bajar la pantalla.
    public static func synthesizeSamples(
        effect: TapLidSoundEffect,
        direction: TapLidMovementDirection,
        duration: Double,
        speedNormalized: Double,
        startAngleDegrees: Double,
        endAngleDegrees: Double,
        isContinuousGrain: Bool,
        state: inout TapLidSynthesisState,
        sampleRate: Double = 44_100.0
    ) -> [Float] {
        guard effect != .none else { return [] }
        let clampedDuration = min(max(duration, 0.06), 2.0)
        let count = max(1, Int(clampedDuration * sampleRate))
        let speed = min(max(speedNormalized, 0.10), 1.0)
        let opening = (direction != .closing)
        let startNorm = normalizedAngleFactor(for: startAngleDegrees)
        let endNorm = normalizedAngleFactor(for: endAngleDegrees)

        var output = [Float](repeating: 0, count: count)
        @inline(__always)
        func nextNoise() -> Double {
            state.rngState = state.rngState &* 6364136223846793005 &+ 1442695040888963407
            let val = Double((state.rngState >> 33) & 0x7FFF_FFFF) / Double(0x7FFF_FFFF)
            return val * 2.0 - 1.0
        }

        let fadeInDuration = isContinuousGrain ? 0.014 : 0.025
        let fadeOutDuration = isContinuousGrain ? 0.022 : 0.045

        for i in 0..<count {
            let t = Double(i) / sampleRate
            let u = Double(i) / Double(max(1, count - 1))
            let angleNorm = startNorm + (endNorm - startNorm) * u
            let fadeIn = min(1.0, t / fadeInDuration)
            let fadeOut = min(1.0, (clampedDuration - t) / fadeOutDuration)
            let env = fadeIn * fadeOut
            var sample = 0.0

            switch effect {
            case .none:
                sample = 0.0

            case .creakyDoor:
                // Curva física de bisagra: tono base creciente con el ángulo + variaciones de fricción en puntos intermedios
                let hingeTension = 0.58 + 0.96 * angleNorm + 0.16 * sin(angleNorm * .pi * 3.5)
                let pulseRate = (14.0 + 36.0 * speed + 24.0 * angleNorm) * (opening ? 1.0 : 0.88)
                let formantFreq = (230.0 + 275.0 * speed) * hingeTension
                let squeakFreq = (820.0 + 520.0 * speed) * (0.72 + 0.68 * angleNorm) * (0.94 + 0.10 * sin(angleNorm * 19.0))

                state.phase1 += pulseRate / sampleRate
                if state.phase1 >= 1.0 { state.phase1 -= 1.0 }
                state.phase2 += formantFreq / sampleRate
                state.phase3 += squeakFreq / sampleRate

                let stickSlip = pow(1.0 - state.phase1, 2.5)
                let harmonicWeight = 0.25 + 0.45 * angleNorm
                let woodResonance = sin(2.0 * .pi * state.phase2) * (0.78 - 0.22 * angleNorm)
                    + sin(4.0 * .pi * state.phase2) * harmonicWeight
                let rustySqueal = sin(2.0 * .pi * state.phase3) * (0.18 + 0.34 * angleNorm)
                let grit = nextNoise() * (0.12 + 0.10 * speed)
                sample = (stickSlip * (woodResonance + rustySqueal) + grit * stickSlip) * env * 0.80

            case .sciFiAirlock:
                let noise = nextNoise()
                let hpAlpha = 0.04 + 0.30 * angleNorm
                let lpAlpha = 0.14 + 0.42 * angleNorm
                state.lpState += lpAlpha * (noise - state.lpState)
                state.bpState1 += hpAlpha * (state.lpState - state.bpState1)
                let hiss = (state.lpState - state.bpState1) * (0.20 + 0.16 * angleNorm)

                let baseFreq = 185.0 + 480.0 * angleNorm + 40.0 * speed
                state.phase1 += baseFreq / sampleRate
                let chimeFreq = opening ? (740.0 + 440.0 * angleNorm) : (640.0 - 220.0 * (1.0 - angleNorm))
                state.phase2 += chimeFreq / sampleRate
                let chimePresence = isContinuousGrain ? (0.14 + 0.22 * angleNorm) : ((u > 0.45) ? exp(-(u - 0.45) * 6.0) * 0.36 : 0.0)
                let motorHum = sin(2.0 * .pi * state.phase1) * (0.34 + 0.14 * speed)
                let chime = sin(2.0 * .pi * state.phase2) * chimePresence
                sample = (hiss + motorHum + chime) * env * 0.84

            case .saloonDoor:
                let wobbleFreq = 8.0 + 11.0 * angleNorm + 5.0 * speed
                let wobbler = sin(2.0 * .pi * wobbleFreq * (state.phase3 + t))
                let baseF = 125.0 + 285.0 * pow(angleNorm, 0.82)
                let instFreq = max(70.0, baseF + wobbler * (55.0 * (0.35 + 0.65 * (1.0 - angleNorm))))
                state.phase1 += instFreq / sampleRate
                state.phase2 += (instFreq * 2.02) / sampleRate
                state.phase3 += 1.0 / sampleRate
                let grainDecay = isContinuousGrain ? 1.0 : exp(-u * 1.9)
                let body = sin(2.0 * .pi * state.phase1) * 0.72 + sin(2.0 * .pi * state.phase2) * 0.28
                sample = body * grainDecay * env * 0.80

            case .castleGate:
                let groanFreq = (62.0 + 78.0 * angleNorm) + 10.0 * sin(angleNorm * 18.0)
                state.phase1 += groanFreq / sampleRate
                state.phase2 += (groanFreq * (2.6 + 0.7 * angleNorm)) / sampleRate
                let woodGroan = sin(2.0 * .pi * state.phase1) * 0.62 + sin(2.0 * .pi * state.phase2) * 0.28

                let n = nextNoise()
                state.bpState1 += (0.03 + 0.05 * angleNorm) * (n - state.bpState1)
                state.bpState2 += 0.02 * (state.bpState1 - state.bpState2)
                let scrape = (state.bpState1 - state.bpState2) * 2.4

                let latchTrigger = (!isContinuousGrain && u > 0.78) ? exp(-(u - 0.78) * 32.0) : 0.0
                state.phase3 += 145.0 / sampleRate
                let latchThud = sin(2.0 * .pi * state.phase3) * latchTrigger * 0.75
                sample = (woodGroan * 0.65 + scrape * 0.45 + latchThud) * env * 0.85

            case .squeakyToy:
                let freq = (520.0 + 960.0 * angleNorm) * (0.85 + 0.25 * speed)
                state.phase1 += freq / sampleRate
                state.phase2 += (freq * 1.98) / sampleRate
                state.phase3 += (freq * 3.03) / sampleRate
                let duckEnv = isContinuousGrain ? 0.92 : sin(u * .pi)
                let raw = sin(2.0 * .pi * state.phase1) * 0.55
                    + sin(2.0 * .pi * state.phase2) * 0.30
                    + sin(2.0 * .pi * state.phase3) * 0.15
                sample = tanh(raw * 1.85) * duckEnv * env * 0.72
            }

            output[i] = Float(min(max(sample, -0.98), 0.98))
        }

        return output
    }

    // MARK: - Reproducción Segura en `audioQueue` (0 locks, 0 deadlocks)

    private func ensureEngineReadyOnAudioQueue() -> (AVAudioEngine, AVAudioPlayerNode, AVAudioFormat)? {
        if let eng = engine, let node = playerNode, let fmt = audioFormat {
            return (eng, node, fmt)
        }
        guard let fmt = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 1) else {
            return nil
        }
        let eng = AVAudioEngine()
        let node = AVAudioPlayerNode()
        eng.attach(node)
        eng.connect(node, to: eng.mainMixerNode, format: fmt)
        eng.prepare()
        engine = eng
        playerNode = node
        audioFormat = fmt
        return (eng, node, fmt)
    }

    private func hasHealthyAudioOutput(_ eng: AVAudioEngine) -> Bool {
        let outFmt = eng.outputNode.outputFormat(forBus: 0)
        return outFmt.channelCount > 0 && outFmt.sampleRate > 0
    }

    private func playSamplesOnAudioQueue(_ samples: [Float], volume: Float, interruptCurrent: Bool) {
        guard !samples.isEmpty, !isSystemSleeping else { return }

        if !interruptCurrent && scheduledBuffersCount >= 2 {
            return
        }

        autoStopWorkItem?.cancel()
        autoStopWorkItem = nil
        autoReleaseWorkItem?.cancel()
        autoReleaseWorkItem = nil

        guard let (eng, node, fmt) = ensureEngineReadyOnAudioQueue() else { return }
        guard hasHealthyAudioOutput(eng) else {
            stopAndReleaseOnAudioQueue()
            return
        }
        guard let buffer = AVAudioPCMBuffer(pcmFormat: fmt, frameCapacity: AVAudioFrameCount(samples.count)) else {
            return
        }
        buffer.frameLength = AVAudioFrameCount(samples.count)
        if let channelData = buffer.floatChannelData?[0] {
            samples.withUnsafeBufferPointer { src in
                if let base = src.baseAddress {
                    channelData.update(from: base, count: samples.count)
                }
            }
        }

        node.volume = volume
        var activeEngine = eng
        var activeNode = node
        if !activeEngine.isRunning {
            do {
                try activeEngine.start()
            } catch {
                // Reintentar reconstruyendo el grafo una vez si cambió el dispositivo de salida
                stopAndReleaseOnAudioQueue()
                guard let (freshEng, freshNode, _) = ensureEngineReadyOnAudioQueue(),
                      hasHealthyAudioOutput(freshEng) else {
                    stopAndReleaseOnAudioQueue()
                    return
                }
                freshNode.volume = volume
                do {
                    try freshEng.start()
                } catch {
                    stopAndReleaseOnAudioQueue()
                    return
                }
                activeEngine = freshEng
                activeNode = freshNode
            }
        }

        guard activeEngine.isRunning,
              activeNode.engine === activeEngine,
              activeEngine.attachedNodes.contains(activeNode),
              hasHealthyAudioOutput(activeEngine) else {
            stopAndReleaseOnAudioQueue()
            return
        }

        scheduleAndPlay(buffer: buffer, on: activeNode, engine: activeEngine, samplesCount: samples.count, interruptCurrent: interruptCurrent)
    }

    private func scheduleAndPlay(
        buffer: AVAudioPCMBuffer,
        on node: AVAudioPlayerNode,
        engine eng: AVAudioEngine,
        samplesCount: Int,
        interruptCurrent: Bool
    ) {
        guard !isSystemSleeping,
              eng.isRunning,
              node.engine === eng,
              eng.attachedNodes.contains(node),
              hasHealthyAudioOutput(eng) else {
            stopAndReleaseOnAudioQueue()
            return
        }

        if interruptCurrent && node.isPlaying {
            // Seguro: no sostenemos ningún NSLock, y el completionHandler solo encola async en audioQueue
            node.stop()
            scheduledBuffersCount = 0
        }

        scheduledBuffersCount += 1
        isCurrentlyPlayingLive = true

        node.scheduleBuffer(buffer, at: nil, options: []) { [weak self] in
            guard let self else { return }
            self.audioQueue.async {
                self.scheduledBuffersCount = max(0, self.scheduledBuffersCount - 1)
            }
        }

        // Doble verificación inmediatamente antes de `node.play()` para evitar NSException de AVAudioPlayerNodeImpl::StartImpl
        guard !isSystemSleeping, eng.isRunning, node.engine === eng, hasHealthyAudioOutput(eng) else {
            stopAndReleaseOnAudioQueue()
            return
        }

        if !node.isPlaying {
            node.play()
        }

        let durationSec = Double(samplesCount) / sampleRate
        let stopItem = DispatchWorkItem { [weak self] in
            guard let self else { return }
            self.playerNode?.stop()
            self.engine?.stop()
            self.isCurrentlyPlayingLive = false
            self.scheduledBuffersCount = 0
        }
        let releaseItem = DispatchWorkItem { [weak self] in
            guard let self, !self.isCurrentlyPlayingLive else { return }
            self.stopAndReleaseOnAudioQueue()
        }
        autoStopWorkItem = stopItem
        autoReleaseWorkItem = releaseItem

        audioQueue.asyncAfter(deadline: .now() + durationSec + 0.45, execute: stopItem)
        audioQueue.asyncAfter(deadline: .now() + durationSec + 6.0, execute: releaseItem)
    }

    private func stopAndReleaseOnAudioQueue() {
        autoStopWorkItem?.cancel()
        autoStopWorkItem = nil
        autoReleaseWorkItem?.cancel()
        autoReleaseWorkItem = nil

        playerNode?.stop()
        engine?.stop()
        engine?.reset()
        playerNode = nil
        engine = nil
        audioFormat = nil
        scheduledBuffersCount = 0
        isCurrentlyPlayingLive = false
        lastLiveAngleDegrees = nil
        liveSynthesisState = TapLidSynthesisState()
    }
}
