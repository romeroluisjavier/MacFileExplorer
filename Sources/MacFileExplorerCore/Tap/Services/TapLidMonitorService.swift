import AppKit
import Foundation
import IOKit.hid

/// Eventos producidos por la máquina de estados del ángulo de la tapa del MacBook.
public enum TapLidAngleEvent: Equatable, Sendable {
    case moving(direction: TapLidMovementDirection, angleDegrees: Double, angularSpeedDegPerSec: Double)
    case openedForWelcome(angleDegrees: Double)
}

/// Máquina de estados pura y determinista que interpreta lecturas sucesivas del sensor de ángulo de la tapa (`0°...140°`).
///
/// Detecta:
/// - Movimiento real de apertura o cierre con banda muerta anti-ruido (`>= 1.5°`) y cálculo de velocidad angular (`°/s`).
/// - Apertura real del MacBook para disparar el mensaje animado de bienvenida en el Notch (con cooldown de 8 s).
public struct TapLidAngleStateMachine: Sendable {
    public private(set) var lastAngle: Double?
    public private(set) var lastTimestamp: Double = 0
    public private(set) var lastDirection: TapLidMovementDirection = .idle
    private var lastMovedTimestamp: Double = 0
    private var minAngleInEpisode: Double = 180.0
    private var lastWelcomeTimestamp: Double = -100.0
    private var accumulatedOpenDelta: Double = 0.0
    private var accumulatedDirectionalDelta: Double = 0.0
    private var activeSweepDirection: TapLidMovementDirection = .idle
    private var lastRawMoveTimestamp: Double = -100.0
    private var isSustainedMoving: Bool = false

    public var movementDeadzoneDegrees: Double
    public var sustainedMovementDegrees: Double
    public var welcomeCooldownSeconds: Double

    public init(
        movementDeadzoneDegrees: Double = 1.5,
        sustainedMovementDegrees: Double = 10.0,
        welcomeCooldownSeconds: Double = 8.0
    ) {
        self.movementDeadzoneDegrees = movementDeadzoneDegrees
        self.sustainedMovementDegrees = sustainedMovementDegrees
        self.welcomeCooldownSeconds = welcomeCooldownSeconds
    }

    public mutating func reset() {
        lastAngle = nil
        lastTimestamp = 0
        lastMovedTimestamp = 0
        lastDirection = .idle
        minAngleInEpisode = 180.0
        accumulatedOpenDelta = 0.0
        accumulatedDirectionalDelta = 0.0
        activeSweepDirection = .idle
        lastRawMoveTimestamp = -100.0
        isSustainedMoving = false
    }

    public mutating func ingest(angleDegrees: Double, timestamp: Double) -> [TapLidAngleEvent] {
        let clamped = min(max(angleDegrees, 0.0), 180.0)
        guard let prevAngle = lastAngle else {
            lastAngle = clamped
            lastTimestamp = timestamp
            lastMovedTimestamp = timestamp
            minAngleInEpisode = clamped
            return []
        }

        let delta = clamped - prevAngle
        lastTimestamp = timestamp

        // Si dejó de moverse por > 0.65 s, resetear el barrido sostenido
        if (timestamp - lastRawMoveTimestamp) > 0.65 {
            accumulatedDirectionalDelta = 0.0
            activeSweepDirection = .idle
            isSustainedMoving = false
        }

        let effectiveDeadzone = isSustainedMoving ? min(movementDeadzoneDegrees, 0.65) : movementDeadzoneDegrees

        // Si el ángulo casi no cambió, quedar en reposo
        guard abs(delta) >= effectiveDeadzone else {
            lastDirection = .idle
            if clamped < 45.0 {
                minAngleInEpisode = min(minAngleInEpisode, clamped)
            }
            return []
        }

        let dt = max(timestamp - lastMovedTimestamp, 0.01)
        lastMovedTimestamp = timestamp
        lastAngle = clamped
        lastRawMoveTimestamp = timestamp
        let speed = abs(delta) / dt
        let direction: TapLidMovementDirection = delta > 0 ? .opening : .closing
        lastDirection = direction

        if activeSweepDirection != direction {
            activeSweepDirection = direction
            accumulatedDirectionalDelta = abs(delta)
            isSustainedMoving = false
        } else {
            accumulatedDirectionalDelta += abs(delta)
        }

        if accumulatedDirectionalDelta >= sustainedMovementDegrees {
            isSustainedMoving = true
        }

        var events: [TapLidAngleEvent] = []
        if isSustainedMoving {
            events.append(.moving(direction: direction, angleDegrees: clamped, angularSpeedDegPerSec: speed))
        }

        if direction == .closing {
            minAngleInEpisode = min(minAngleInEpisode, clamped)
            accumulatedOpenDelta = 0.0
        } else {
            accumulatedOpenDelta += delta
            let cooldownClear = (timestamp - lastWelcomeTimestamp) >= welcomeCooldownSeconds
            let roseFromClosed = (minAngleInEpisode <= 52.0 && clamped >= 65.0)
            let sustainedOpeningSweep = (accumulatedOpenDelta >= 22.0 && clamped >= 58.0)

            if cooldownClear && (roseFromClosed || sustainedOpeningSweep) {
                lastWelcomeTimestamp = timestamp
                minAngleInEpisode = clamped
                accumulatedOpenDelta = 0.0
                events.append(.openedForWelcome(angleDegrees: clamped))
            }
        }

        return events
    }
}

/// Servicio que monitorea el sensor real de ángulo de la tapa (`AppleSPUHIDDevice` — `las`, página `0x0020`, uso `0x008A`)
/// y los eventos de despertar de pantalla (`screensDidWake` / `didWake`) para disparar sonidos de puerta y bienvenida en el Notch.
public final class TapLidMonitorService: @unchecked Sendable {
    public var onAngleUpdated: ((Double, TapLidMovementDirection) -> Void)?
    public var onLidMoving: ((TapLidMovementDirection, Double, Double) -> Void)?
    public var onLidOpenedForWelcome: ((Double?) -> Void)?
    public var onLidMotionForTapSuppression: (() -> Void)?
    public var onHardwareStateChanged: ((TapLidHardwareState) -> Void)?

    private let lock = NSLock()
    private let pollQueue = DispatchQueue(label: "com.macfileexplorer.tap.lid.poll", qos: .utility)
    private var isRunning = false
    private var hidManager: IOHIDManager?
    private var lidDevice: IOHIDDevice?
    private var pollTimer: DispatchSourceTimer?
    private var workspaceObservers: [NSObjectProtocol] = []
    private var stateMachine = TapLidAngleStateMachine()
    private var lastWakeWelcomeTime: Double = -100
    private var lastHardwareState: TapLidHardwareState = .wakeFallbackOnly

    // Polling adaptativo y supresión de callbacks redundantes hacia Main Thread
    private var isFastPolling = false
    private var lastMovementTimestamp: Double = -100
    private var lastEmittedAngle: Double?
    private var lastEmittedDirection: TapLidMovementDirection = .idle

    private static let lidUsagePage = 0x0020
    private static let lidUsageOrientation = 0x008A
    private static let idlePollIntervalMs = 200   // 5 Hz cuando la tapa está quieta (ahorro máximo de CPU)
    private static let activePollIntervalMs = 40  // 25 Hz cuando la tapa se está moviendo (audio fluido)
    private static let fastPollHoldSeconds = 1.5

    public init() {}

    deinit {
        stop()
    }

    /// Detecta si el Mac dispone del sensor de ángulo de bisagra (`0x0020` / `0x008A`) y devuelve el ángulo actual si es posible.
    public static func detectHardwareAvailability() -> TapLidHardwareState {
        let mgr = IOHIDManagerCreate(kCFAllocatorDefault, IOOptionBits(kIOHIDOptionsTypeNone))
        let matching: [String: Any] = [
            kIOHIDDeviceUsagePageKey as String: lidUsagePage,
            kIOHIDDeviceUsageKey as String: lidUsageOrientation
        ]
        IOHIDManagerSetDeviceMatching(mgr, matching as CFDictionary)
        let openRet = IOHIDManagerOpen(mgr, IOOptionBits(kIOHIDOptionsTypeNone))
        defer { IOHIDManagerClose(mgr, IOOptionBits(kIOHIDOptionsTypeNone)) }

        guard openRet == kIOReturnSuccess,
              let devices = IOHIDManagerCopyDevices(mgr) as? Set<IOHIDDevice>,
              let first = devices.first else {
            return .wakeFallbackOnly
        }
        if let angle = readAngle(from: first) {
            return .streaming(angleDegrees: angle)
        }
        return .available
    }

    public func start() {
        lock.lock()
        if isRunning {
            lock.unlock()
            return
        }
        isRunning = true
        stateMachine.reset()
        lock.unlock()

        openLidHIDDevice()
        installWakeObservers()
        startPollingTimerIfNeeded()
    }

    public func stop() {
        lock.lock()
        isRunning = false
        let timer = pollTimer
        pollTimer = nil
        let mgr = hidManager
        hidManager = nil
        lidDevice = nil
        lock.unlock()

        timer?.cancel()
        if let mgr {
            IOHIDManagerClose(mgr, IOOptionBits(kIOHIDOptionsTypeNone))
        }
        removeWakeObservers()
    }

    // MARK: - Apertura y Lectura HID del Sensor de Bisagra

    private func openLidHIDDevice() {
        let mgr = IOHIDManagerCreate(kCFAllocatorDefault, IOOptionBits(kIOHIDOptionsTypeNone))
        let matching: [String: Any] = [
            kIOHIDDeviceUsagePageKey as String: Self.lidUsagePage,
            kIOHIDDeviceUsageKey as String: Self.lidUsageOrientation
        ]
        IOHIDManagerSetDeviceMatching(mgr, matching as CFDictionary)
        let ret = IOHIDManagerOpen(mgr, IOOptionBits(kIOHIDOptionsTypeNone))

        if ret == kIOReturnSuccess,
           let devices = IOHIDManagerCopyDevices(mgr) as? Set<IOHIDDevice>,
           let device = devices.first {
            lock.lock()
            hidManager = mgr
            lidDevice = device
            lock.unlock()

            if let angle = Self.readAngle(from: device) {
                lock.lock()
                _ = stateMachine.ingest(angleDegrees: angle, timestamp: ProcessInfo.processInfo.systemUptime)
                lock.unlock()
                updateHardwareState(.streaming(angleDegrees: angle))
                onAngleUpdated?(angle, .idle)
            } else {
                updateHardwareState(.available)
            }
        } else {
            IOHIDManagerClose(mgr, IOOptionBits(kIOHIDOptionsTypeNone))
            updateHardwareState(.wakeFallbackOnly)
        }
    }

    private func startPollingTimerIfNeeded() {
        lock.lock()
        guard isRunning, lidDevice != nil else {
            lock.unlock()
            return
        }
        // Cancelar cualquier timer anterior antes de crear uno nuevo (invariante: <= 1 timer)
        pollTimer?.cancel()
        isFastPolling = false
        lastEmittedAngle = nil
        lastEmittedDirection = .idle

        let timer = DispatchSource.makeTimerSource(queue: pollQueue)
        timer.schedule(
            deadline: .now() + .milliseconds(Self.idlePollIntervalMs),
            repeating: .milliseconds(Self.idlePollIntervalMs),
            leeway: .milliseconds(40)
        )
        timer.setEventHandler { [weak self] in
            self?.pollLidAngleTick()
        }
        pollTimer = timer
        lock.unlock()
        timer.resume()
    }

    private func pollLidAngleTick() {
        lock.lock()
        guard isRunning, let device = lidDevice else {
            lock.unlock()
            return
        }
        lock.unlock()

        guard let angle = Self.readAngle(from: device) else { return }
        let now = ProcessInfo.processInfo.systemUptime

        lock.lock()
        let events = stateMachine.ingest(angleDegrees: angle, timestamp: now)
        let currentDir = stateMachine.lastDirection

        // Polling adaptativo: 25 Hz mientras la tapa se mueve, 5 Hz tras 1.5 s quieta
        if !events.isEmpty {
            lastMovementTimestamp = now
            if !isFastPolling, let timer = pollTimer {
                isFastPolling = true
                timer.schedule(
                    deadline: .now() + .milliseconds(Self.activePollIntervalMs),
                    repeating: .milliseconds(Self.activePollIntervalMs),
                    leeway: .milliseconds(8)
                )
            }
        } else if isFastPolling && (now - lastMovementTimestamp) >= Self.fastPollHoldSeconds, let timer = pollTimer {
            isFastPolling = false
            timer.schedule(
                deadline: .now() + .milliseconds(Self.idlePollIntervalMs),
                repeating: .milliseconds(Self.idlePollIntervalMs),
                leeway: .milliseconds(40)
            )
        }

        // Emitir onAngleUpdated SOLO cuando cambia el ángulo (>= 0.5°) o la dirección (0 wakeups/s en reposo)
        let shouldEmitAngle: Bool
        if let prev = lastEmittedAngle {
            shouldEmitAngle = abs(angle - prev) >= 0.5 || currentDir != lastEmittedDirection
        } else {
            shouldEmitAngle = true
        }
        if shouldEmitAngle {
            lastEmittedAngle = angle
            lastEmittedDirection = currentDir
        }

        let angleCb = shouldEmitAngle ? onAngleUpdated : nil
        let movingCb = onLidMoving
        let welcomeCb = onLidOpenedForWelcome
        let suppressTapCb = (shouldEmitAngle && currentDir != .idle) ? onLidMotionForTapSuppression : nil
        lock.unlock()

        suppressTapCb?()
        angleCb?(angle, currentDir)

        for event in events {
            switch event {
            case .moving(let direction, let deg, let speed):
                movingCb?(direction, deg, speed)
            case .openedForWelcome(let deg):
                lock.lock()
                lastWakeWelcomeTime = now
                lock.unlock()
                welcomeCb?(deg)
            }
        }
    }

    private static func readAngle(from device: IOHIDDevice) -> Double? {
        var report = [UInt8](repeating: 0, count: 8)
        var length = report.count
        let result = IOHIDDeviceGetReport(device, kIOHIDReportTypeFeature, 1, &report, &length)
        guard result == kIOReturnSuccess, length >= 3 else { return nil }
        let rawAngle = (UInt16(report[2]) << 8) | UInt16(report[1])
        return Double(rawAngle)
    }

    // MARK: - Observadores de Despertar (Respaldo Universal)

    private func installWakeObservers() {
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.removeWakeObserversSync()

            self.lock.lock()
            guard self.isRunning else {
                self.lock.unlock()
                return
            }
            self.lock.unlock()

            let nc = NSWorkspace.shared.notificationCenter
            let wake1 = nc.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in
                self?.handleSystemWakeEvent()
            }
            let wake2 = nc.addObserver(forName: NSWorkspace.screensDidWakeNotification, object: nil, queue: .main) { [weak self] _ in
                self?.handleSystemWakeEvent()
            }

            self.lock.lock()
            self.workspaceObservers = [wake1, wake2]
            self.lock.unlock()
        }
    }

    private func removeWakeObservers() {
        if Thread.isMainThread {
            removeWakeObserversSync()
        } else {
            DispatchQueue.main.async { [weak self] in
                self?.removeWakeObserversSync()
            }
        }
    }

    private func removeWakeObserversSync() {
        lock.lock()
        let obs = workspaceObservers
        workspaceObservers = []
        lock.unlock()

        let nc = NSWorkspace.shared.notificationCenter
        for o in obs {
            nc.removeObserver(o)
        }
    }

    private func handleSystemWakeEvent() {
        let now = ProcessInfo.processInfo.systemUptime
        lock.lock()
        guard isRunning, (now - lastWakeWelcomeTime) >= 6.0 else {
            lock.unlock()
            return
        }
        lastWakeWelcomeTime = now
        let welcomeCb = onLidOpenedForWelcome
        lock.unlock()

        // Dar 0.45 s para que la pantalla termine de encender antes de animar el saludo del Notch
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) {
            welcomeCb?(nil)
        }
    }

    private func updateHardwareState(_ newState: TapLidHardwareState) {
        lock.lock()
        let changed = lastHardwareState != newState
        lastHardwareState = newState
        let cb = onHardwareStateChanged
        lock.unlock()
        if changed {
            cb?(newState)
        }
    }
}
