import AppKit
import CoreGraphics
import Foundation
import QuartzCore

/// Instantánea física de una ventana de macOS proyectada en coordenadas locales de un monitor (`NSScreen`).
public struct TrackedDesktopWindow: Identifiable, Sendable, Equatable {
    public let id: CGWindowID
    public let ownerPID: pid_t
    public let ownerName: String
    public let frameInScreenLocal: CGRect
    public let topY: CGFloat
    public let velocity: CGVector
    public let deltaX: CGFloat
    public let deltaY: CGFloat
    public let acceleration: CGVector
    public let shakeImpulse: CGFloat
    public let joltImpulse: CGFloat
    public let isFrontmost: Bool

    public init(
        id: CGWindowID,
        ownerPID: pid_t,
        ownerName: String,
        frameInScreenLocal: CGRect,
        topY: CGFloat? = nil,
        velocity: CGVector = .zero,
        deltaX: CGFloat = 0,
        deltaY: CGFloat = 0,
        acceleration: CGVector = .zero,
        shakeImpulse: CGFloat = 0,
        joltImpulse: CGFloat = 0,
        isFrontmost: Bool = false
    ) {
        self.id = id
        self.ownerPID = ownerPID
        self.ownerName = ownerName
        self.frameInScreenLocal = frameInScreenLocal
        self.topY = topY ?? frameInScreenLocal.maxY
        self.velocity = velocity
        self.deltaX = deltaX
        self.deltaY = deltaY
        self.acceleration = acceleration
        self.shakeImpulse = shakeImpulse
        self.joltImpulse = joltImpulse
        self.isFrontmost = isFrontmost
    }
}

/// Rastreador de ventanas de macOS orientado a física de escritorio (acumulación, salpicaduras, sacudidas y golpes).
@MainActor
public final class DesktopWindowTracker {
    private struct DirectionReversal {
        let timestamp: CFTimeInterval
        let strength: CGFloat
    }

    private struct WindowMotionHistory {
        var lastFrame: CGRect
        var lastTimestamp: CFTimeInterval
        var lastVelocity: CGVector
        var lastDirX: Int
        var travelSinceFlipX: CGFloat
        var lastDirY: Int
        var travelSinceFlipY: CGFloat
        var recentReversals: [DirectionReversal]
        var decayedShake: CGFloat
        var decayedJolt: CGFloat
    }

    private struct ScreenTrackingState {
        var histories: [CGWindowID: WindowMotionHistory] = [:]
    }

    private static let excludedOwnerNames: Set<String> = [
        "dock",
        "windowserver",
        "window server",
        "controlcenter",
        "control center",
        "notificationcenter",
        "notification center"
    ]

    private static let fullScreenExcludedOwnerNames: Set<String> = [
        "dock",
        "windowserver",
        "window server",
        "controlcenter",
        "control center",
        "notificationcenter",
        "notification center",
        "wallpaper",
        "spotlight"
    ]

    private static let minimumWindowWidth: CGFloat = 120
    private static let minimumWindowHeight: CGFloat = 80
    private static let minimumAlpha: CGFloat = 0.05
    private static let shakeWindowSeconds: CFTimeInterval = 0.78

    private var statesByDisplayID: [CGDirectDisplayID: ScreenTrackingState] = [:]

    public init() {}

    /// Captura el snapshot crudo de ventanas visibles fuera del hilo principal para evitar bloqueos de WindowServer en clics/menús.
    public nonisolated static func captureRawWindowSnapshot() -> [[String: Any]]? {
        let options: CGWindowListOption = [.optionOnScreenOnly, .excludeDesktopElements]
        return CGWindowListCopyWindowInfo(options, kCGNullWindowID) as? [[String: Any]]
    }

    /// Consulta las ventanas visibles en `screen`, convierte sus coordenadas a sistema local de AppKit
    /// (origen abajo-izquierda del monitor) y calcula velocidad, desplazamientos e impulsos de sacudida/golpe.
    public func pollWindows(
        for screen: NSScreen,
        excludingWindowNumbers: Set<Int>,
        preloadedWindowList: [[String: Any]]? = nil
    ) -> (windows: [TrackedDesktopWindow], hasFullScreenApp: Bool) {
        let now = CACurrentMediaTime()
        let screenFrame = screen.frame
        let displayID = Self.displayID(for: screen)
        let primaryHeight = NSScreen.screens.first?.frame.height ?? screenFrame.height
        let frontmostPID = NSWorkspace.shared.frontmostApplication?.processIdentifier

        pruneDisconnectedDisplays()

        guard let rawList = preloadedWindowList ?? Self.captureRawWindowSnapshot() else {
            statesByDisplayID[displayID] = ScreenTrackingState()
            return ([], false)
        }

        var state = statesByDisplayID[displayID] ?? ScreenTrackingState()
        var activeIDs = Set<CGWindowID>()
        var trackedWindows: [TrackedDesktopWindow] = []
        var hasFullScreenApp = false
        var markedFrontmost = false

        for info in rawList {
            let layer = (info[kCGWindowLayer as String] as? NSNumber)?.intValue ?? 0
            guard layer == 0 else { continue }

            if let isOnscreen = info[kCGWindowIsOnscreen as String] as? Bool, !isOnscreen {
                continue
            }

            let alpha = CGFloat((info[kCGWindowAlpha as String] as? NSNumber)?.doubleValue ?? 1.0)
            guard alpha > Self.minimumAlpha else { continue }

            guard let windowNumber = (info[kCGWindowNumber as String] as? NSNumber)?.uint32Value else {
                continue
            }
            if excludingWindowNumbers.contains(Int(windowNumber)) {
                continue
            }

            let ownerName = (info[kCGWindowOwnerName as String] as? String) ?? ""
            let normalizedOwner = ownerName.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            if Self.excludedOwnerNames.contains(normalizedOwner) {
                continue
            }

            guard let boundsDict = info[kCGWindowBounds as String] as? NSDictionary,
                  let cgBounds = CGRect(dictionaryRepresentation: boundsDict) else {
                continue
            }

            guard cgBounds.width >= Self.minimumWindowWidth,
                  cgBounds.height >= Self.minimumWindowHeight else {
                continue
            }

            let ownerPID = pid_t((info[kCGWindowOwnerPID as String] as? NSNumber)?.int32Value ?? 0)

            // Convertir Quartz global (origen arriba-izquierda del monitor primario) a AppKit global (abajo-izquierda)
            let appKitGlobalY = primaryHeight - cgBounds.origin.y - cgBounds.height
            let appKitGlobalRect = CGRect(
                x: cgBounds.origin.x,
                y: appKitGlobalY,
                width: cgBounds.width,
                height: cgBounds.height
            )

            // Detectar si alguna ventana cubre completamente este monitor (app en pantalla completa)
            if !hasFullScreenApp, !Self.fullScreenExcludedOwnerNames.contains(normalizedOwner) {
                let coversWidth = appKitGlobalRect.width >= screenFrame.width - 2.0
                let coversHeight = appKitGlobalRect.height >= screenFrame.height - 2.0
                let matchesOrigin = abs(appKitGlobalRect.minX - screenFrame.minX) <= 4.0 &&
                    abs(appKitGlobalRect.minY - screenFrame.minY) <= 4.0
                if coversWidth && coversHeight && matchesOrigin {
                    hasFullScreenApp = true
                }
            }

            let intersection = appKitGlobalRect.intersection(screenFrame)
            guard !intersection.isNull, intersection.width >= 24.0, intersection.height >= 24.0 else {
                continue
            }

            let localRect = CGRect(
                x: appKitGlobalRect.origin.x - screenFrame.origin.x,
                y: appKitGlobalRect.origin.y - screenFrame.origin.y,
                width: appKitGlobalRect.width,
                height: appKitGlobalRect.height
            )

            let windowID = CGWindowID(windowNumber)
            activeIDs.insert(windowID)

            let motion = updateMotion(
                for: windowID,
                localRect: localRect,
                now: now,
                in: &state
            )

            let isFrontmost: Bool
            if !markedFrontmost, let frontmostPID, ownerPID == frontmostPID {
                isFrontmost = true
                markedFrontmost = true
            } else {
                isFrontmost = false
            }

            trackedWindows.append(
                TrackedDesktopWindow(
                    id: windowID,
                    ownerPID: ownerPID,
                    ownerName: ownerName,
                    frameInScreenLocal: localRect,
                    topY: localRect.maxY,
                    velocity: motion.velocity,
                    deltaX: motion.deltaX,
                    deltaY: motion.deltaY,
                    acceleration: motion.acceleration,
                    shakeImpulse: motion.shakeImpulse,
                    joltImpulse: motion.joltImpulse,
                    isFrontmost: isFrontmost
                )
            )
        }

        // Limpiar ventanas que desaparecieron de este monitor para mantener memoria acotada
        if state.histories.count > activeIDs.count {
            state.histories = state.histories.filter { activeIDs.contains($0.key) }
        }
        statesByDisplayID[displayID] = state

        return (trackedWindows, hasFullScreenApp)
    }

    private struct MotionSample {
        let velocity: CGVector
        let deltaX: CGFloat
        let deltaY: CGFloat
        let acceleration: CGVector
        let shakeImpulse: CGFloat
        let joltImpulse: CGFloat
    }

    private func updateMotion(
        for windowID: CGWindowID,
        localRect: CGRect,
        now: CFTimeInterval,
        in state: inout ScreenTrackingState
    ) -> MotionSample {
        guard var history = state.histories[windowID] else {
            state.histories[windowID] = WindowMotionHistory(
                lastFrame: localRect,
                lastTimestamp: now,
                lastVelocity: .zero,
                lastDirX: 0,
                travelSinceFlipX: 0,
                lastDirY: 0,
                travelSinceFlipY: 0,
                recentReversals: [],
                decayedShake: 0,
                decayedJolt: 0
            )
            return MotionSample(
                velocity: .zero,
                deltaX: 0,
                deltaY: 0,
                acceleration: .zero,
                shakeImpulse: 0,
                joltImpulse: 0
            )
        }

        let rawDt = now - history.lastTimestamp
        let dt = CGFloat(min(max(rawDt, 1.0 / 240.0), 0.25))

        let deltaX = localRect.origin.x - history.lastFrame.origin.x
        let deltaY = localRect.maxY - history.lastFrame.maxY
        let isResizing = abs(localRect.width - history.lastFrame.width) > 0.5 ||
            abs(localRect.height - history.lastFrame.height) > 0.5

        let isEffectivelyStationary = abs(deltaX) < 0.25 && abs(deltaY) < 0.25
        let velocity: CGVector = isEffectivelyStationary
            ? .zero
            : CGVector(dx: deltaX / dt, dy: deltaY / dt)

        let speed = hypot(velocity.dx, velocity.dy)
        let dvx = velocity.dx - history.lastVelocity.dx
        let dvy = velocity.dy - history.lastVelocity.dy
        let dvMag = hypot(dvx, dvy)
        let acceleration: CGVector = isResizing
            ? .zero
            : CGVector(
                dx: max(-18000, min(18000, dvx / dt)),
                dy: max(-18000, min(18000, dvy / dt))
            )

        // Impulso de golpe/arranque/frenado brusco (jolt) — también detecta frenados en seco
        let rawJolt: CGFloat
        if isResizing {
            rawJolt = 0
        } else {
            let fromDeltaV = max(0, (dvMag - 135.0) / 720.0)
            let fromSpeed = isEffectivelyStationary ? 0 : max(0, (speed - 210.0) / 1050.0)
            rawJolt = min(1.0, max(fromDeltaV, fromSpeed))
        }

        let joltDecay = CGFloat(exp(-Double(dt) / 0.16))
        var nextJolt = max(rawJolt, history.decayedJolt * joltDecay)
        if nextJolt < 0.02 { nextJolt = 0 }

        // Detección de sacudida (cambios rápidos de dirección horizontal o vertical)
        if !isResizing {
            recordDirectionalMotion(
                delta: deltaX,
                now: now,
                lastDir: &history.lastDirX,
                travelSinceFlip: &history.travelSinceFlipX,
                reversals: &history.recentReversals
            )
            recordDirectionalMotion(
                delta: deltaY,
                now: now,
                lastDir: &history.lastDirY,
                travelSinceFlip: &history.travelSinceFlipY,
                reversals: &history.recentReversals
            )
        }

        let cutoff = now - Self.shakeWindowSeconds
        history.recentReversals.removeAll { $0.timestamp < cutoff }

        let reversalCount = history.recentReversals.count
        let rawShake: CGFloat
        if reversalCount >= 2 {
            let averageStrength = history.recentReversals.reduce(CGFloat(0)) { $0 + $1.strength } / CGFloat(reversalCount)
            let countBoost = CGFloat(reversalCount - 2) * 0.18
            let speedBonus = min(0.28, speed / 1500.0)
            rawShake = min(1.0, 0.56 + averageStrength * 0.32 + countBoost + speedBonus)
        } else if reversalCount == 1 {
            let revStrength = history.recentReversals[0].strength
            let speedBonus = min(0.26, speed / 1400.0)
            rawShake = min(0.66, 0.28 + revStrength * 0.24 + speedBonus)
        } else {
            rawShake = 0
        }

        let shakeDecay = CGFloat(exp(-Double(dt) / 0.24))
        var nextShake = max(rawShake, history.decayedShake * shakeDecay)
        if nextShake < 0.02 { nextShake = 0 }

        // Si el usuario se detiene un instante, resetear dirección acumulada lentamente
        if isEffectivelyStationary && history.recentReversals.isEmpty {
            history.lastDirX = 0
            history.travelSinceFlipX = 0
            history.lastDirY = 0
            history.travelSinceFlipY = 0
        }

        history.lastFrame = localRect
        history.lastTimestamp = now
        history.lastVelocity = velocity
        history.decayedJolt = nextJolt
        history.decayedShake = nextShake
        state.histories[windowID] = history

        return MotionSample(
            velocity: velocity,
            deltaX: deltaX,
            deltaY: deltaY,
            acceleration: acceleration,
            shakeImpulse: nextShake,
            joltImpulse: nextJolt
        )
    }

    private func recordDirectionalMotion(
        delta: CGFloat,
        now: CFTimeInterval,
        lastDir: inout Int,
        travelSinceFlip: inout CGFloat,
        reversals: inout [DirectionReversal]
    ) {
        let absDelta = abs(delta)
        guard absDelta >= 1.5 else { return }

        let dir = delta > 0 ? 1 : -1
        if lastDir == 0 {
            lastDir = dir
            travelSinceFlip = absDelta
        } else if dir == lastDir {
            travelSinceFlip += absDelta
        } else {
            if travelSinceFlip >= 6.0 {
                let strength = min(1.0, (travelSinceFlip + absDelta) / 48.0)
                reversals.append(DirectionReversal(timestamp: now, strength: strength))
            }
            lastDir = dir
            travelSinceFlip = absDelta
        }
    }

    private func pruneDisconnectedDisplays() {
        let connectedIDs = Set(NSScreen.screens.map(Self.displayID(for:)))
        if statesByDisplayID.count > connectedIDs.count {
            statesByDisplayID = statesByDisplayID.filter { connectedIDs.contains($0.key) }
        }
    }

    private static func displayID(for screen: NSScreen) -> CGDirectDisplayID {
        let key = NSDeviceDescriptionKey("NSScreenNumber")
        if let number = screen.deviceDescription[key] as? NSNumber {
            return CGDirectDisplayID(number.uint32Value)
        }
        return CGMainDisplayID()
    }
}
