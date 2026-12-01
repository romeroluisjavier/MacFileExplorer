import AVFoundation
import Foundation

/// Sintetizador nativo de efectos sonoros graciosos de puerta/bisagra para la tapa del MacBook.
///
/// Diseño libre de deadlocks y sin bloqueo del hilo principal:
/// - Toda la síntesis PCM y el control de `AVAudioEngine` / `AVAudioPlayerNode` corren en una cola serial dedicada (`audioQueue`).
/// - **Cero `NSLock`** alrededor de llamadas a AVFoundation: los `completionHandler` de `scheduleBuffer` solo notifican
///   de forma asíncrona a `audioQueue`, por lo que `node.stop()` al interrumpir un sonido jamás puede producir deadlock.
/// - Detiene y libera automáticamente `AVAudioEngine` tras inactividad para mantener 0% de uso de audio/RAM en reposo.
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
    private var scheduledBuffersCount: Int = 0
    private var isCurrentlyPlayingLive = false

    private let sampleRate: Double = 44_100.0

    private init() {}

    /// Reproduce una demostración completa del efecto sonoro elegido (nunca bloquea el hilo principal).
    public func playPreview(
        effect: TapLidSoundEffect,
        direction: TapLidMovementDirection = .opening,
        volume: Double = 0.78
    ) {
        guard effect != .none else { return }
        let vol = Float(min(max(volume, 0.05), 1.0))
        let duration = effect == .squeakyToy ? 0.65 : 1.15
        let rate = sampleRate

        audioQueue.async { [weak self] in
            guard let self else { return }
            let samples = Self.synthesizeSamples(
                effect: effect,
                direction: direction,
                duration: duration,
                speedNormalized: 0.65,
                sampleRate: rate
            )
            self.playSamplesOnAudioQueue(samples, volume: vol, interruptCurrent: true)
        }
    }

    /// Reproduce un segmento sonoro proporcional al movimiento en vivo de la tapa del MacBook.
    public func playLiveMovement(
        effect: TapLidSoundEffect,
        direction: TapLidMovementDirection,
        angularSpeedDegPerSec: Double,
        volume: Double
    ) {
        guard effect != .none, direction != .idle else { return }

        let now = ProcessInfo.processInfo.systemUptime
        let speedNorm = min(max(angularSpeedDegPerSec / 75.0, 0.15), 1.0)
        let minInterval: Double
        let grainDuration: Double
        switch effect {
        case .creakyDoor:
            minInterval = 0.24
            grainDuration = 0.34
        case .squeakyToy:
            minInterval = 0.30
            grainDuration = 0.32
        case .sciFiAirlock:
            minInterval = 0.55
            grainDuration = 0.65
        case .saloonDoor:
            minInterval = 0.50
            grainDuration = 0.58
        case .castleGate:
            minInterval = 0.42
            grainDuration = 0.55
        case .none:
            return
        }

        let vol = Float(min(max(volume, 0.05), 1.0))
        let rate = sampleRate

        audioQueue.async { [weak self] in
            guard let self else { return }
            let elapsed = now - self.lastLiveTriggerTime
            guard elapsed >= minInterval else { return }
            guard self.scheduledBuffersCount < 2 else { return }
            self.lastLiveTriggerTime = now

            let samples = Self.synthesizeSamples(
                effect: effect,
                direction: direction,
                duration: grainDuration,
                speedNormalized: speedNorm,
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

    /// Sintetiza muestras PCM mono `[-1.0 ... 1.0]` para cada efecto gracioso de puerta/bisagra.
    public static func synthesizeSamples(
        effect: TapLidSoundEffect,
        direction: TapLidMovementDirection,
        duration: Double,
        speedNormalized: Double,
        sampleRate: Double = 44_100.0
    ) -> [Float] {
        guard effect != .none else { return [] }
        let clampedDuration = min(max(duration, 0.12), 2.0)
        let count = max(1, Int(clampedDuration * sampleRate))
        let speed = min(max(speedNormalized, 0.10), 1.0)
        let opening = (direction != .closing)

        var output = [Float](repeating: 0, count: count)
        var rngState: UInt64 = 0x5EED_C0DE_1234_5678
        @inline(__always)
        func nextNoise() -> Double {
            rngState = rngState &* 6364136223846793005 &+ 1442695040888963407
            let val = Double((rngState >> 33) & 0x7FFF_FFFF) / Double(0x7FFF_FFFF)
            return val * 2.0 - 1.0
        }

        var phase1 = 0.0
        var phase2 = 0.0
        var phase3 = 0.0
        var lpState = 0.0
        var bpState1 = 0.0
        var bpState2 = 0.0

        for i in 0..<count {
            let t = Double(i) / sampleRate
            let u = Double(i) / Double(max(1, count - 1))
            let fadeIn = min(1.0, t / 0.025)
            let fadeOut = min(1.0, (clampedDuration - t) / 0.045)
            let env = fadeIn * fadeOut
            var sample = 0.0

            switch effect {
            case .none:
                sample = 0.0

            case .creakyDoor:
                let sweep = opening ? (0.75 + 0.55 * sin(u * .pi * 1.15) + 0.25 * u) : (1.35 - 0.65 * u)
                let pulseRate = (26.0 + 38.0 * speed) * sweep
                let formantFreq = (320.0 + 260.0 * speed) * sweep
                let squeakFreq = (1180.0 + 480.0 * speed) * (0.9 + 0.22 * sin(u * 19.0))

                phase1 += pulseRate / sampleRate
                if phase1 >= 1.0 { phase1 -= 1.0 }
                phase2 += formantFreq / sampleRate
                phase3 += squeakFreq / sampleRate

                let stickSlip = pow(1.0 - phase1, 2.8)
                let woodResonance = sin(2.0 * .pi * phase2) * 0.65 + sin(4.0 * .pi * phase2) * 0.35
                let rustySqueal = sin(2.0 * .pi * phase3) * 0.32
                let grit = nextNoise() * 0.14
                sample = (stickSlip * (woodResonance + rustySqueal) + grit * stickSlip) * env * 0.78

            case .sciFiAirlock:
                let noise = nextNoise()
                let alpha = opening ? (0.08 + 0.24 * u) : (0.30 - 0.22 * u)
                lpState += alpha * (noise - lpState)
                let hiss = (noise - lpState) * 0.42 * sin(u * .pi)

                let baseFreq = opening ? (220.0 + 420.0 * u) : (620.0 - 390.0 * u)
                phase1 += baseFreq / sampleRate
                let chimeFreq = (u > 0.62) ? (opening ? 1174.66 : 587.33) : (opening ? 880.0 : 783.99)
                phase2 += chimeFreq / sampleRate
                let chimeEnv = (u > 0.45) ? exp(-(u - 0.45) * 6.0) * 0.36 : 0.0
                let motorHum = sin(2.0 * .pi * phase1) * 0.24 * sin(u * .pi)
                let chime = sin(2.0 * .pi * phase2) * chimeEnv
                sample = (hiss + motorHum + chime) * env * 0.85

            case .saloonDoor:
                let wobbler = sin(2.0 * .pi * (11.0 + 7.0 * speed) * t)
                let baseF = opening ? (135.0 + 260.0 * pow(u, 0.7)) : (360.0 - 210.0 * pow(u, 0.8))
                let instFreq = max(70.0, baseF + wobbler * (65.0 * (1.0 - 0.55 * u)))
                phase1 += instFreq / sampleRate
                phase2 += (instFreq * 2.02) / sampleRate
                let springDecay = exp(-u * 2.3)
                let body = sin(2.0 * .pi * phase1) * 0.72 + sin(2.0 * .pi * phase2) * 0.28
                sample = body * springDecay * env * 0.82

            case .castleGate:
                let groanFreq = (opening ? (72.0 + 42.0 * u) : (112.0 - 44.0 * u)) + 9.0 * sin(u * 22.0)
                phase1 += groanFreq / sampleRate
                phase2 += (groanFreq * 2.97) / sampleRate
                let woodGroan = (sin(2.0 * .pi * phase1) * 0.60 + sin(2.0 * .pi * phase2) * 0.25)

                let n = nextNoise()
                bpState1 += 0.05 * (n - bpState1)
                bpState2 += 0.02 * (bpState1 - bpState2)
                let scrape = (bpState1 - bpState2) * 2.4

                let latchTrigger = u > 0.78 ? exp(-(u - 0.78) * 32.0) : 0.0
                phase3 += 145.0 / sampleRate
                let latchThud = sin(2.0 * .pi * phase3) * latchTrigger * 0.75
                sample = (woodGroan * 0.65 + scrape * 0.45 + latchThud) * env * 0.85

            case .squeakyToy:
                let bend = opening
                    ? (680.0 + 780.0 * sin(u * .pi) + 120.0 * u)
                    : (1320.0 - 680.0 * pow(u, 0.85))
                let freq = bend * (0.85 + 0.30 * speed)
                phase1 += freq / sampleRate
                phase2 += (freq * 1.98) / sampleRate
                phase3 += (freq * 3.03) / sampleRate
                let duckEnv = sin(u * .pi)
                let raw = sin(2.0 * .pi * phase1) * 0.55
                    + sin(2.0 * .pi * phase2) * 0.30
                    + sin(2.0 * .pi * phase3) * 0.15
                sample = tanh(raw * 1.9) * duckEnv * env * 0.72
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

    private func playSamplesOnAudioQueue(_ samples: [Float], volume: Float, interruptCurrent: Bool) {
        guard !samples.isEmpty else { return }

        if !interruptCurrent && scheduledBuffersCount >= 2 {
            return
        }

        autoStopWorkItem?.cancel()
        autoStopWorkItem = nil
        autoReleaseWorkItem?.cancel()
        autoReleaseWorkItem = nil

        guard let (eng, node, fmt) = ensureEngineReadyOnAudioQueue() else { return }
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
        if !eng.isRunning {
            do {
                try eng.start()
            } catch {
                // Reintentar reconstruyendo el grafo una vez si cambió el dispositivo de salida
                stopAndReleaseOnAudioQueue()
                guard let (freshEng, freshNode, _) = ensureEngineReadyOnAudioQueue() else { return }
                freshNode.volume = volume
                do {
                    try freshEng.start()
                } catch {
                    return
                }
                scheduleAndPlay(buffer: buffer, on: freshNode, samplesCount: samples.count, interruptCurrent: interruptCurrent)
                return
            }
        }

        scheduleAndPlay(buffer: buffer, on: node, samplesCount: samples.count, interruptCurrent: interruptCurrent)
    }

    private func scheduleAndPlay(
        buffer: AVAudioPCMBuffer,
        on node: AVAudioPlayerNode,
        samplesCount: Int,
        interruptCurrent: Bool
    ) {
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
    }
}
