import AppKit
import Foundation
import IOKit
import IOKit.hid

/// Servicio de lectura de bajo nivel del acelerómetro y giroscopio SPU IMU en Mac Apple Silicon.
///
/// Garantías de concurrencia y recursos:
/// - A lo sumo **1 único hilo HID** (`MacFileExplorer.Tap.SPU.HID`) activo a la vez (validado por generación y contador).
/// - Backoff exponencial y límite de reintentos ante silencio del sensor (imposible entrar en bucle infinito de reinicios).
/// - No re-despierta el driver por frecuencias normales de modo bajo consumo (solo `< 40 Hz` o silencio real).
/// - Emisión de frecuencia `Hz` limitada a cambios significativos o cuando el monitor en vivo está abierto.
public final class TapSensorService: @unchecked Sendable {
    public var onSample: ((TapSensorSample) -> Void)?
    public var onHardwareStateChanged: ((TapSensorHardwareState) -> Void)?
    public var onSampleRateUpdated: ((Double) -> Void)?
    public var onTypingActivity: (() -> Void)?

    private let lock = NSLock()

    // Estado de ejecución y control anti-duplicación de hilos
    private var isRunning = false
    private var streamGeneration: UInt64 = 0
    private var activeHIDThreadCount: Int = 0
    private var hidThread: Thread?
    private var hidRunLoop: CFRunLoop?
    private var openDevices: [IOHIDDevice] = []
    private var reportContexts: [UnsafeMutablePointer<ReportContext>] = []

    // Backoff anti-bucle de reinicios si el sensor entra en silencio (ej. clamshell/reposo)
    private var consecutiveSilentRestarts: Int = 0
    private var nextAllowedRestartTime: Double = 0
    private var silentRecoveryExhausted: Bool = false

    // Timers y observadores en Main
    private var keepAliveTimer: Timer?
    private var workspaceObservers: [NSObjectProtocol] = []
    private var keyDownMonitor: Any?

    // Filtros EMA de gravedad y métricas de frecuencia
    private var gravityX: Double = 0
    private var gravityY: Double = 0
    private var gravityZ: Double = 0
    private var gravityInitialized = false
    private var lastGX: Double = 0
    private var lastGY: Double = 0
    private var lastGZ: Double = 0

    private var sampleWindowCount: Int = 0
    private var sampleWindowStart: Double = 0
    private var lastAccelTimestamp: Double = 0
    private var currentSampleRateHz: Double = 0
    private var lastEmittedSampleRateHz: Double = -1
    private var lastWakeAttempt: Double = 0
    private var lastHardwareState: TapSensorHardwareState = .available

    private static let spuUsagePage = 0xFF00
    private static let spuUsageAccel = 3
    private static let spuUsageGyro = 9
    private static let spuReportSize = 22
    private static let gravityAlpha = 0.0025
    private static let fixedPointScale = 65536.0
    private static let maxConsecutiveSilentRestarts = 3

    private final class ReportContext {
        weak var service: TapSensorService?
        let isGyro: Bool
        let buffer: UnsafeMutablePointer<UInt8>
        let bufferSize: Int

        init(service: TapSensorService, isGyro: Bool, bufferSize: Int = 64) {
            self.service = service
            self.isGyro = isGyro
            self.bufferSize = bufferSize
            self.buffer = UnsafeMutablePointer<UInt8>.allocate(capacity: bufferSize)
            self.buffer.initialize(repeating: 0, count: bufferSize)
        }

        deinit {
            buffer.deallocate()
        }
    }

    public init() {}

    deinit {
        stop()
    }

    // MARK: - Detección de Hardware e Introspección

    /// Verifica si este Mac expone el acelerómetro interno Apple Silicon SPU (`AppleSPUHIDDevice`).
    public static func detectHardwareAvailability() -> TapSensorHardwareState {
        var iterator: io_iterator_t = 0
        guard let matching = IOServiceMatching("AppleSPUHIDDevice") else {
            return .unavailable("No se pudo consultar el registro IOKit del sensor.")
        }
        let kr = IOServiceGetMatchingServices(kIOMainPortDefault, matching, &iterator)
        guard kr == KERN_SUCCESS else {
            return .unavailable("No se encontró el subsistema AppleSPUHIDDevice en este Mac.")
        }
        defer { IOObjectRelease(iterator) }

        var foundAccel = false
        var service = IOIteratorNext(iterator)
        while service != 0 {
            defer {
                IOObjectRelease(service)
                service = IOIteratorNext(iterator)
            }
            if isMatchingSPUSensor(service: service, expectedUsage: spuUsageAccel) {
                foundAccel = true
                break
            }
        }

        if foundAccel {
            return .available
        }
        return .unavailable("Este Mac no expone un acelerómetro interno Apple Silicon SPU compatible (requiere MacBook con Apple Silicon M1–M5).")
    }

    public var hardwareState: TapSensorHardwareState {
        lock.lock()
        defer { lock.unlock() }
        return lastHardwareState
    }

    public var running: Bool {
        lock.lock()
        defer { lock.unlock() }
        return isRunning
    }

    /// Cantidad de hilos HID activos actualmente (debe ser siempre `0` en reposo o `1` en ejecución).
    public var activeThreadCount: Int {
        lock.lock()
        defer { lock.unlock() }
        return activeHIDThreadCount
    }

    // MARK: - Ciclo de Vida

    public func start() {
        lock.lock()
        if isRunning {
            lock.unlock()
            return
        }
        isRunning = true
        streamGeneration &+= 1
        let targetGeneration = streamGeneration
        gravityInitialized = false
        sampleWindowCount = 0
        sampleWindowStart = ProcessInfo.processInfo.systemUptime
        lastAccelTimestamp = 0
        currentSampleRateHz = 0
        lastEmittedSampleRateHz = -1
        consecutiveSilentRestarts = 0
        nextAllowedRestartTime = 0
        silentRecoveryExhausted = false
        lock.unlock()

        let availability = Self.detectHardwareAvailability()
        guard availability.isReady else {
            updateHardwareState(availability)
            lock.lock()
            isRunning = false
            lock.unlock()
            return
        }

        wakeSPUDriver()
        startHIDThread(generation: targetGeneration)
        installMainThreadMonitors()
    }

    public func stop() {
        lock.lock()
        let wasRunning = isRunning
        isRunning = false
        streamGeneration &+= 1
        let runLoop = hidRunLoop
        hidRunLoop = nil
        hidThread = nil
        currentSampleRateHz = 0
        lastEmittedSampleRateHz = -1
        consecutiveSilentRestarts = 0
        silentRecoveryExhausted = false
        lock.unlock()

        if let runLoop {
            CFRunLoopStop(runLoop)
        }

        tearDownMainThreadMonitors()

        if wasRunning {
            let availability = Self.detectHardwareAvailability()
            updateHardwareState(availability)
            onSampleRateUpdated?(0)
        }
    }

    /// Fuerza un reinicio limpio del stream HID (resetea backoff cuando lo pide el usuario o al salir de reposo).
    public func restartStream(resetBackoff: Bool = true) {
        lock.lock()
        guard isRunning else {
            lock.unlock()
            return
        }
        if resetBackoff {
            consecutiveSilentRestarts = 0
            silentRecoveryExhausted = false
            nextAllowedRestartTime = 0
        }
        streamGeneration &+= 1
        let targetGeneration = streamGeneration
        let oldRunLoop = hidRunLoop
        hidRunLoop = nil
        hidThread = nil
        gravityInitialized = false
        sampleWindowCount = 0
        sampleWindowStart = ProcessInfo.processInfo.systemUptime
        lock.unlock()

        if let oldRunLoop {
            CFRunLoopStop(oldRunLoop)
        }

        wakeSPUDriver()
        DispatchQueue.global(qos: .userInitiated).asyncAfter(deadline: .now() + 0.18) { [weak self] in
            guard let self else { return }
            self.lock.lock()
            let stillValid = self.isRunning && self.streamGeneration == targetGeneration
            self.lock.unlock()
            if stillValid {
                self.startHIDThread(generation: targetGeneration)
            }
        }
    }

    // MARK: - Despertar Driver SPU

    public func wakeSPUDriver() {
        lock.lock()
        lastWakeAttempt = ProcessInfo.processInfo.systemUptime
        lock.unlock()

        var iterator: io_iterator_t = 0
        guard let matching = IOServiceMatching("AppleSPUHIDDriver") else { return }
        let kr = IOServiceGetMatchingServices(kIOMainPortDefault, matching, &iterator)
        guard kr == KERN_SUCCESS else { return }
        defer { IOObjectRelease(iterator) }

        var service = IOIteratorNext(iterator)
        while service != 0 {
            defer {
                IOObjectRelease(service)
                service = IOIteratorNext(iterator)
            }
            _ = IORegistryEntrySetCFProperty(service, "SensorPropertyReportingState" as CFString, 1 as CFNumber)
            _ = IORegistryEntrySetCFProperty(service, "SensorPropertyPowerState" as CFString, 1 as CFNumber)
            _ = IORegistryEntrySetCFProperty(service, "ReportInterval" as CFString, 8000 as CFNumber)
            _ = IORegistryEntrySetCFProperty(service, "ReportInterval" as CFString, 1250 as CFNumber)
        }
    }

    // MARK: - Hilo HID Dedicado (Invariante: <= 1 hilo activo)

    private func startHIDThread(generation: UInt64) {
        let thread = Thread { [weak self] in
            self?.runHIDLoop(generation: generation)
        }
        thread.name = "MacFileExplorer.Tap.SPU.HID"
        thread.qualityOfService = .userInteractive

        lock.lock()
        guard isRunning, streamGeneration == generation else {
            lock.unlock()
            return
        }
        hidThread = thread
        lock.unlock()

        thread.start()
    }

    private func runHIDLoop(generation: UInt64) {
        autoreleasepool {
            guard let currentRL = CFRunLoopGetCurrent() else { return }

            lock.lock()
            guard isRunning, streamGeneration == generation else {
                lock.unlock()
                return
            }
            activeHIDThreadCount += 1
            hidRunLoop = currentRL
            lock.unlock()

            defer {
                lock.lock()
                activeHIDThreadCount = max(0, activeHIDThreadCount - 1)
                if hidRunLoop === currentRL {
                    hidRunLoop = nil
                }
                lock.unlock()
            }

            var localDevices: [IOHIDDevice] = []
            var localContexts: [UnsafeMutablePointer<ReportContext>] = []
            var accelOpened = false

            var iterator: io_iterator_t = 0
            if let matching = IOServiceMatching("AppleSPUHIDDevice"),
               IOServiceGetMatchingServices(kIOMainPortDefault, matching, &iterator) == KERN_SUCCESS {
                defer { IOObjectRelease(iterator) }

                var service = IOIteratorNext(iterator)
                while service != 0 {
                    defer {
                        IOObjectRelease(service)
                        service = IOIteratorNext(iterator)
                    }

                    let isAccel = Self.isMatchingSPUSensor(service: service, expectedUsage: Self.spuUsageAccel)
                    let isGyro = !isAccel && Self.isMatchingSPUSensor(service: service, expectedUsage: Self.spuUsageGyro)
                    guard isAccel || isGyro else { continue }

                    guard let device = IOHIDDeviceCreate(kCFAllocatorDefault, service) else { continue }
                    let openResult = IOHIDDeviceOpen(device, IOOptionBits(kIOHIDOptionsTypeNone))
                    guard openResult == kIOReturnSuccess else { continue }

                    let ctxObj = ReportContext(service: self, isGyro: isGyro, bufferSize: 64)
                    let ctxPtr = UnsafeMutablePointer<ReportContext>.allocate(capacity: 1)
                    ctxPtr.initialize(to: ctxObj)

                    IOHIDDeviceScheduleWithRunLoop(device, currentRL, CFRunLoopMode.defaultMode.rawValue)
                    IOHIDDeviceRegisterInputReportCallback(
                        device,
                        ctxObj.buffer,
                        ctxObj.bufferSize,
                        TapSensorService.hidReportCallback,
                        ctxPtr
                    )

                    localDevices.append(device)
                    localContexts.append(ctxPtr)
                    if isAccel {
                        accelOpened = true
                    }
                }
            }

            if !accelOpened {
                cleanupHIDResources(devices: localDevices, contexts: localContexts, runLoop: currentRL)
                updateHardwareState(
                    .unavailable("No se pudo abrir el acelerómetro interno (puede requerir permisos o no estar disponible en este Mac).")
                )
                return
            }

            lock.lock()
            // Verificar si nos detuvieron mientras abríamos dispositivos
            guard isRunning, streamGeneration == generation else {
                lock.unlock()
                cleanupHIDResources(devices: localDevices, contexts: localContexts, runLoop: currentRL)
                return
            }
            openDevices = localDevices
            reportContexts = localContexts
            lock.unlock()

            updateHardwareState(.streaming)

            // Bucle bloqueante (sin busy-wait, despierta solo con interrupciones HID del kernel)
            CFRunLoopRun()

            // Limpieza segura en el mismo hilo después de detener el RunLoop
            cleanupHIDResources(devices: localDevices, contexts: localContexts, runLoop: currentRL)

            lock.lock()
            if streamGeneration == generation {
                openDevices.removeAll()
                reportContexts.removeAll()
            }
            lock.unlock()
        }
    }

    private func cleanupHIDResources(
        devices: [IOHIDDevice],
        contexts: [UnsafeMutablePointer<ReportContext>],
        runLoop: CFRunLoop
    ) {
        for device in devices {
            IOHIDDeviceUnscheduleFromRunLoop(device, runLoop, CFRunLoopMode.defaultMode.rawValue)
            IOHIDDeviceClose(device, IOOptionBits(kIOHIDOptionsTypeNone))
        }
        for ptr in contexts {
            ptr.deinitialize(count: 1)
            ptr.deallocate()
        }
    }

    // MARK: - Callback C de Reportes IOHID

    private static let hidReportCallback: IOHIDReportCallback = { context, _, _, _, _, report, reportLength in
        guard let context, reportLength >= 18 else { return }
        let ctx = context.assumingMemoryBound(to: ReportContext.self).pointee
        guard let service = ctx.service else { return }

        let rawX = readLittleEndianInt32(report, offset: 6)
        let rawY = readLittleEndianInt32(report, offset: 10)
        let rawZ = readLittleEndianInt32(report, offset: 14)

        let x = Double(rawX) / fixedPointScale
        let y = Double(rawY) / fixedPointScale
        let z = Double(rawZ) / fixedPointScale

        if ctx.isGyro {
            service.handleGyroSample(gx: x, gy: y, gz: z)
        } else {
            service.handleAccelSample(rawX: x, rawY: y, rawZ: z)
        }
    }

    @inline(__always)
    private static func readLittleEndianInt32(_ bytes: UnsafePointer<UInt8>, offset: Int) -> Int32 {
        let b0 = UInt32(bytes[offset])
        let b1 = UInt32(bytes[offset + 1]) << 8
        let b2 = UInt32(bytes[offset + 2]) << 16
        let b3 = UInt32(bytes[offset + 3]) << 24
        return Int32(bitPattern: b0 | b1 | b2 | b3)
    }

    private func handleGyroSample(gx: Double, gy: Double, gz: Double) {
        lock.lock()
        lastGX = gx
        lastGY = gy
        lastGZ = gz
        lock.unlock()
    }

    private func handleAccelSample(rawX: Double, rawY: Double, rawZ: Double) {
        let now = ProcessInfo.processInfo.systemUptime

        lock.lock()
        guard isRunning else {
            lock.unlock()
            return
        }

        if !gravityInitialized {
            gravityX = rawX
            gravityY = rawY
            gravityZ = rawZ
            gravityInitialized = true
        } else {
            let a = Self.gravityAlpha
            gravityX += a * (rawX - gravityX)
            gravityY += a * (rawY - gravityY)
            gravityZ += a * (rawZ - gravityZ)
        }

        let hx = rawX - gravityX
        let hy = rawY - gravityY
        let hz = rawZ - gravityZ
        let gx = lastGX
        let gy = lastGY
        let gz = lastGZ

        lastAccelTimestamp = now
        // Al recibir una muestra real, resetear contadores de recuperación
        if consecutiveSilentRestarts > 0 || silentRecoveryExhausted {
            consecutiveSilentRestarts = 0
            silentRecoveryExhausted = false
            nextAllowedRestartTime = 0
        }

        sampleWindowCount += 1
        var updatedRate: Double?
        let elapsed = now - sampleWindowStart
        if elapsed >= 1.0 {
            let hzRate = Double(sampleWindowCount) / elapsed
            currentSampleRateHz = hzRate
            sampleWindowCount = 0
            sampleWindowStart = now
            // Solo notificar si el cambio es significativo (>= 15 Hz) o primera lectura
            if lastEmittedSampleRateHz < 0 || abs(hzRate - lastEmittedSampleRateHz) >= 15.0 {
                lastEmittedSampleRateHz = hzRate
                updatedRate = hzRate
            }
        }
        let callback = onSample
        let rateCallback = onSampleRateUpdated
        lock.unlock()

        if let updatedRate {
            rateCallback?(updatedRate)
        }

        let mag = sqrt(hx * hx + hy * hy + hz * hz)
        let rawMag = sqrt(rawX * rawX + rawY * rawY + rawZ * rawZ)
        let gyroMag = sqrt(gx * gx + gy * gy + gz * gz)

        let sample = TapSensorSample(
            timestamp: now,
            x: hx,
            y: hy,
            z: hz,
            magnitude: mag,
            rawMagnitude: rawMag,
            gx: gx,
            gy: gy,
            gz: gz,
            gyroMagnitude: gyroMag,
            isSimulated: false
        )
        callback?(sample)
    }

    // MARK: - Monitores de Main Thread (Keep-Alive con Backoff, Wake y Teclado)

    private func installMainThreadMonitors() {
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }

            self.lock.lock()
            guard self.isRunning else {
                self.lock.unlock()
                return
            }
            self.lock.unlock()

            self.tearDownMainThreadMonitorsSync()

            // Verificación liviana cada 2.5 s (con tolerancia para ahorro energético)
            let timer = Timer(timeInterval: 2.5, repeats: true) { [weak self] _ in
                self?.checkKeepAlive()
            }
            timer.tolerance = 0.5
            RunLoop.main.add(timer, forMode: .common)

            let nc = NSWorkspace.shared.notificationCenter
            let wakeObs = nc.addObserver(
                forName: NSWorkspace.didWakeNotification,
                object: nil,
                queue: .main
            ) { [weak self] _ in
                self?.restartStream(resetBackoff: true)
            }
            let screenWakeObs = nc.addObserver(
                forName: NSWorkspace.screensDidWakeNotification,
                object: nil,
                queue: .main
            ) { [weak self] _ in
                self?.wakeSPUDriver()
            }

            let keyMon = NSEvent.addGlobalMonitorForEvents(matching: [.keyDown]) { [weak self] _ in
                self?.onTypingActivity?()
            }

            self.lock.lock()
            self.keepAliveTimer = timer
            self.workspaceObservers = [wakeObs, screenWakeObs]
            self.keyDownMonitor = keyMon
            self.lock.unlock()
        }
    }

    private func tearDownMainThreadMonitors() {
        if Thread.isMainThread {
            tearDownMainThreadMonitorsSync()
        } else {
            DispatchQueue.main.async { [weak self] in
                self?.tearDownMainThreadMonitorsSync()
            }
        }
    }

    private func tearDownMainThreadMonitorsSync() {
        lock.lock()
        let timer = keepAliveTimer
        let observers = workspaceObservers
        let keyMon = keyDownMonitor
        keepAliveTimer = nil
        workspaceObservers = []
        keyDownMonitor = nil
        lock.unlock()

        timer?.invalidate()
        let nc = NSWorkspace.shared.notificationCenter
        for obs in observers {
            nc.removeObserver(obs)
        }
        if let keyMon {
            NSEvent.removeMonitor(keyMon)
        }
    }

    private func checkKeepAlive() {
        let now = ProcessInfo.processInfo.systemUptime
        lock.lock()
        guard isRunning else {
            lock.unlock()
            return
        }
        // Si ya agotamos los 3 reinicios silenciosos, no volver a reiniciar en bucle hasta wake o acción manual
        guard !silentRecoveryExhausted else {
            lock.unlock()
            return
        }
        let lastSample = lastAccelTimestamp
        let rate = currentSampleRateHz
        let sinceLastWake = now - lastWakeAttempt
        let allowedRestartTime = nextAllowedRestartTime
        let restarts = consecutiveSilentRestarts
        lock.unlock()

        let silence = lastSample > 0 ? (now - lastSample) : sinceLastWake
        if silence > 4.0 && now >= allowedRestartTime {
            if restarts >= Self.maxConsecutiveSilentRestarts {
                lock.lock()
                silentRecoveryExhausted = true
                lock.unlock()
                return
            }
            let backoffSeconds = [4.0, 10.0, 25.0][min(restarts, 2)]
            lock.lock()
            consecutiveSilentRestarts += 1
            nextAllowedRestartTime = now + backoffSeconds
            lock.unlock()
            restartStream(resetBackoff: false)
        } else if (silence > 1.2 || (rate > 0 && rate < 40.0)) && sinceLastWake > 3.0 {
            wakeSPUDriver()
        }
    }

    private func updateHardwareState(_ newState: TapSensorHardwareState) {
        lock.lock()
        let changed = lastHardwareState != newState
        lastHardwareState = newState
        let cb = onHardwareStateChanged
        lock.unlock()

        if changed {
            cb?(newState)
        }
    }

    // MARK: - Helpers IORegistry

    private static func isMatchingSPUSensor(service: io_service_t, expectedUsage: Int) -> Bool {
        guard let page = registryIntProperty(service: service, key: "PrimaryUsagePage"),
              let usage = registryIntProperty(service: service, key: "PrimaryUsage"),
              let reportSize = registryIntProperty(service: service, key: "MaxInputReportSize") else {
            return false
        }
        guard page == spuUsagePage, usage == expectedUsage, reportSize == spuReportSize else {
            return false
        }
        if let transport = registryStringProperty(service: service, key: "Transport"),
           !transport.isEmpty,
           !transport.localizedCaseInsensitiveContains("SPU") {
            return false
        }
        return true
    }

    private static func registryIntProperty(service: io_service_t, key: String) -> Int? {
        guard let unmanaged = IORegistryEntryCreateCFProperty(service, key as CFString, kCFAllocatorDefault, 0) else {
            return nil
        }
        let value = unmanaged.takeRetainedValue()
        return (value as? NSNumber)?.intValue
    }

    private static func registryStringProperty(service: io_service_t, key: String) -> String? {
        guard let unmanaged = IORegistryEntryCreateCFProperty(service, key as CFString, kCFAllocatorDefault, 0) else {
            return nil
        }
        let value = unmanaged.takeRetainedValue()
        return value as? String
    }
}
