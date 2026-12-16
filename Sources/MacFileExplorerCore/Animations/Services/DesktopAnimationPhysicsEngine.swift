import CoreGraphics
import Foundation

// MARK: - Particle & Visual Effect Data Models

public enum DesktopParticleKind: Int, Sendable, Equatable {
    case flake
    case rainDrop
    case splash
    case leaf
    case petal
    case firefly
    case meteor
    case mistPuff
    case cloudPuff
    case confetti
    case matrixGlyph
    case clump
    case smoke
    case sparkle
    case cursorParticle
    case fish
    case bubble
    case windowCat
    case fireworkRocket
    case fireworkSpark
    case musicNote
}

public struct DesktopParticle: Sendable {
    public var x: CGFloat
    public var y: CGFloat
    public var vx: CGFloat
    public var vy: CGFloat
    /// 3D parallax layer in `0.35...1.0` (larger = closer to viewer).
    public var depth: CGFloat
    public var size: CGFloat
    public var rotation: CGFloat
    public var angularVelocity: CGFloat
    public var phase: CGFloat
    public var life: CGFloat
    public var maxLife: CGFloat
    public var r: CGFloat
    public var g: CGFloat
    public var b: CGFloat
    public var alpha: CGFloat
    public var kind: DesktopParticleKind
    public var glyph: String?
    /// Variant selector used by the renderer (e.g., crystal vs soft flake, head glyph, cursor sub-style).
    public var secondaryHint: Int
    public var ignoreWindowID: CGWindowID
    public var ignoreWindowTimer: CGFloat

    public init(
        x: CGFloat,
        y: CGFloat,
        vx: CGFloat,
        vy: CGFloat,
        depth: CGFloat = 1.0,
        size: CGFloat = 4.0,
        rotation: CGFloat = 0,
        angularVelocity: CGFloat = 0,
        phase: CGFloat = 0,
        life: CGFloat = 0,
        maxLife: CGFloat = 10.0,
        r: CGFloat = 1.0,
        g: CGFloat = 1.0,
        b: CGFloat = 1.0,
        alpha: CGFloat = 1.0,
        kind: DesktopParticleKind,
        glyph: String? = nil,
        secondaryHint: Int = 0,
        ignoreWindowID: CGWindowID = 0,
        ignoreWindowTimer: CGFloat = 0
    ) {
        self.x = x
        self.y = y
        self.vx = vx
        self.vy = vy
        self.depth = depth
        self.size = size
        self.rotation = rotation
        self.angularVelocity = angularVelocity
        self.phase = phase
        self.life = life
        self.maxLife = maxLife
        self.r = r
        self.g = g
        self.b = b
        self.alpha = alpha
        self.kind = kind
        self.glyph = glyph
        self.secondaryHint = secondaryHint
        self.ignoreWindowID = ignoreWindowID
        self.ignoreWindowTimer = ignoreWindowTimer
    }
}

public struct RippleEffect: Sendable {
    public var x: CGFloat
    public var y: CGFloat
    public var radius: CGFloat
    public var maxRadius: CGFloat
    public var alpha: CGFloat
    public var r: CGFloat
    public var g: CGFloat
    public var b: CGFloat

    public init(
        x: CGFloat,
        y: CGFloat,
        radius: CGFloat = 1.5,
        maxRadius: CGFloat = 14.0,
        alpha: CGFloat = 0.65,
        r: CGFloat = 0.78,
        g: CGFloat = 0.90,
        b: CGFloat = 1.0
    ) {
        self.x = x
        self.y = y
        self.radius = radius
        self.maxRadius = maxRadius
        self.alpha = alpha
        self.r = r
        self.g = g
        self.b = b
    }
}

public struct AmbientStar: Sendable {
    public var nx: CGFloat
    public var ny: CGFloat
    public var radius: CGFloat
    public var phase: CGFloat
    public var twinkleSpeed: CGFloat

    public init(nx: CGFloat, ny: CGFloat, radius: CGFloat, phase: CGFloat, twinkleSpeed: CGFloat) {
        self.nx = nx
        self.ny = ny
        self.radius = radius
        self.phase = phase
        self.twinkleSpeed = twinkleSpeed
    }
}

public struct OrbitingFirefly: Sendable {
    public var x: CGFloat
    public var y: CGFloat
    public var vx: CGFloat
    public var vy: CGFloat
    public var orbitAngle: CGFloat
    public var orbitRadius: CGFloat
    public var orbitSpeed: CGFloat
    public var pulsePhase: CGFloat
    public var size: CGFloat

    public init(
        x: CGFloat,
        y: CGFloat,
        vx: CGFloat = 0,
        vy: CGFloat = 0,
        orbitAngle: CGFloat,
        orbitRadius: CGFloat,
        orbitSpeed: CGFloat,
        pulsePhase: CGFloat,
        size: CGFloat
    ) {
        self.x = x
        self.y = y
        self.vx = vx
        self.vy = vy
        self.orbitAngle = orbitAngle
        self.orbitRadius = orbitRadius
        self.orbitSpeed = orbitSpeed
        self.pulsePhase = pulsePhase
        self.size = size
    }
}

// MARK: - Sculpted Drift Heightmap Surface

public struct DriftSurface: Sendable {
    public static let defaultBucketSpacing: CGFloat = 12.0

    public var id: CGWindowID
    public var originX: CGFloat
    public var width: CGFloat
    public var baseY: CGFloat
    public var bucketSpacing: CGFloat
    public var heights: [CGFloat]
    public var colorStyle: DesktopWeatherScene
    public var isBottomSurface: Bool

    public init(
        id: CGWindowID,
        originX: CGFloat,
        width: CGFloat,
        baseY: CGFloat,
        bucketSpacing: CGFloat = DriftSurface.defaultBucketSpacing,
        colorStyle: DesktopWeatherScene = .snow,
        isBottomSurface: Bool = false
    ) {
        self.id = id
        self.originX = originX
        self.width = max(bucketSpacing * 2, width)
        self.baseY = baseY
        self.bucketSpacing = bucketSpacing
        let count = max(3, Int(ceil(self.width / bucketSpacing)) + 1)
        self.heights = Array(repeating: 0, count: count)
        self.colorStyle = colorStyle
        self.isBottomSurface = isBottomSurface
    }

    public var hasVisibleDrift: Bool {
        for h in heights where h > 0.35 {
            return true
        }
        return false
    }

    public var maxCurrentHeight: CGFloat {
        heights.max() ?? 0
    }

    public func bucketIndex(forX x: CGFloat) -> Int {
        guard !heights.isEmpty else { return 0 }
        let raw = Int(round((x - originX) / bucketSpacing))
        return max(0, min(heights.count - 1, raw))
    }

    public func xPosition(forBucket index: Int) -> CGFloat {
        originX + CGFloat(index) * bucketSpacing
    }

    public func height(atX x: CGFloat) -> CGFloat {
        guard heights.count >= 2 else { return heights.first ?? 0 }
        let f = (x - originX) / bucketSpacing
        if f <= 0 { return heights[0] }
        let maxIdx = CGFloat(heights.count - 1)
        if f >= maxIdx { return heights[heights.count - 1] }
        let i0 = Int(floor(f))
        let i1 = min(heights.count - 1, i0 + 1)
        let t = f - CGFloat(i0)
        return heights[i0] * (1.0 - t) + heights[i1] * t
    }

    public mutating func addDeposit(atX x: CGFloat, amount: CGFloat, maxHeight: CGFloat) {
        guard heights.count >= 3 else { return }
        let center = bucketIndex(forX: x)
        let weights: [(Int, CGFloat)]
        switch colorStyle {
        case .leaves, .petals, .confetti:
            // Slightly tighter localized clusters so individual leaf/petal/confetti piles feel organic
            weights = [
                (-2, 0.14), (-1, 0.36), (0, 0.56), (1, 0.36), (2, 0.14)
            ]
        case .rain, .storm:
            // Broad thin wet meniscus film along the top bezel
            weights = [
                (-2, 0.22), (-1, 0.34), (0, 0.42), (1, 0.34), (2, 0.22)
            ]
        default:
            // Soft, gradual Gaussian snow dome (much slower & more natural buildup)
            weights = [
                (-3, 0.05), (-2, 0.16), (-1, 0.34), (0, 0.52), (1, 0.34), (2, 0.16), (3, 0.05)
            ]
        }
        for (offset, weight) in weights {
            let idx = center + offset
            guard idx >= 0 && idx < heights.count else { continue }
            // Taper gently near edges so window corners have soft rounded caps.
            var edgeFactor: CGFloat = 1.0
            if !isBottomSurface {
                if idx == 0 || idx == heights.count - 1 {
                    edgeFactor = 0.0
                } else if idx == 1 || idx == heights.count - 2 {
                    edgeFactor = 0.55
                } else if idx == 2 || idx == heights.count - 3 {
                    edgeFactor = 0.85
                }
            }
            let cap = maxHeight * edgeFactor
            heights[idx] = min(cap, heights[idx] + amount * weight * edgeFactor)
        }
    }

    public mutating func relax() {
        let n = heights.count
        guard n >= 4 else { return }
        // Angle-of-repose mass-conserving relaxation tuned per material
        let reposeThreshold: CGFloat
        let transferFactor: CGFloat
        switch colorStyle {
        case .rain, .storm:
            reposeThreshold = 0.45
            transferFactor = 0.30
        case .leaves:
            reposeThreshold = 1.85
            transferFactor = 0.20
        case .petals, .confetti:
            reposeThreshold = 1.55
            transferFactor = 0.22
        default:
            reposeThreshold = 2.35
            transferFactor = 0.22
        }
        var next = heights
        for i in 1..<(n - 2) {
            let diff = heights[i] - heights[i + 1]
            let absDiff = abs(diff)
            if absDiff > reposeThreshold {
                let sign: CGFloat = diff >= 0 ? 1.0 : -1.0
                let transfer = (diff - sign * reposeThreshold) * transferFactor
                next[i] = max(0, next[i] - transfer)
                next[i + 1] = max(0, next[i + 1] + transfer)
            }
        }
        if !isBottomSurface {
            next[0] = 0
            next[n - 1] = 0
            if n > 3 {
                next[1] = min(next[1], next[2] * 0.72)
                next[n - 2] = min(next[n - 2], next[n - 3] * 0.72)
            }
        }
        heights = next
    }

    public mutating func updateGeometry(originX newOriginX: CGFloat, width newWidth: CGFloat, baseY newBaseY: CGFloat) {
        let clampedWidth = max(bucketSpacing * 2, newWidth)
        self.originX = newOriginX
        self.baseY = newBaseY
        let targetCount = max(3, Int(ceil(clampedWidth / bucketSpacing)) + 1)
        if targetCount != heights.count {
            let oldHeights = heights
            let oldCount = oldHeights.count
            var resampled = Array(repeating: CGFloat(0), count: targetCount)
            if oldCount >= 2 {
                for i in 0..<targetCount {
                    let u = CGFloat(i) / CGFloat(max(1, targetCount - 1))
                    let oldPos = u * CGFloat(oldCount - 1)
                    let i0 = Int(floor(oldPos))
                    let i1 = min(oldCount - 1, i0 + 1)
                    let t = oldPos - CGFloat(i0)
                    resampled[i] = oldHeights[i0] * (1.0 - t) + oldHeights[i1] * t
                }
            }
            self.heights = resampled
            self.width = clampedWidth
        } else {
            self.width = clampedWidth
        }
    }

    public mutating func clearAll() {
        for i in 0..<heights.count {
            heights[i] = 0
        }
    }
}

// MARK: - Snowplough & Desktop Toys Runtime Models

public struct SnowploughState: Sendable {
    public var isActive: Bool
    public var x: CGFloat
    public var y: CGFloat
    public var speed: CGFloat
    public var targetWindowID: CGWindowID
    public var wheelPhase: CGFloat
    public var beaconPhase: CGFloat
    public var sprayAccumulator: CGFloat

    public init(
        isActive: Bool = true,
        x: CGFloat = -80,
        y: CGFloat = 4,
        speed: CGFloat = 215,
        targetWindowID: CGWindowID = 0,
        wheelPhase: CGFloat = 0,
        beaconPhase: CGFloat = 0,
        sprayAccumulator: CGFloat = 0
    ) {
        self.isActive = isActive
        self.x = x
        self.y = y
        self.speed = speed
        self.targetWindowID = targetWindowID
        self.wheelPhase = wheelPhase
        self.beaconPhase = beaconPhase
        self.sprayAccumulator = sprayAccumulator
    }
}

public struct Formula1CarState: Identifiable, Sendable {
    public let id: UUID
    public var x: CGFloat
    public var y: CGFloat
    public var vx: CGFloat
    public var vy: CGFloat
    public var facingRight: Bool
    public var livery: Formula1Livery
    public var isOnWindow: Bool
    public var targetWindowID: CGWindowID
    public var laneIndex: Int
    public var isAirborne: Bool
    public var wheelPhase: CGFloat
    public var drsOpen: Bool
    public var boostTimer: CGFloat
    public var sparkAccumulator: CGFloat
    public var scale: CGFloat
    public var isBurstCar: Bool
    public var distanceDriven: CGFloat
    public var airTime: CGFloat

    public init(
        id: UUID = UUID(),
        x: CGFloat,
        y: CGFloat,
        vx: CGFloat,
        vy: CGFloat = 0,
        facingRight: Bool,
        livery: Formula1Livery,
        isOnWindow: Bool,
        targetWindowID: CGWindowID = 0,
        laneIndex: Int = 0,
        isAirborne: Bool = false,
        wheelPhase: CGFloat = 0,
        drsOpen: Bool = false,
        boostTimer: CGFloat = 0,
        sparkAccumulator: CGFloat = 0,
        scale: CGFloat = 1.0,
        isBurstCar: Bool = false,
        distanceDriven: CGFloat = 0,
        airTime: CGFloat = 0
    ) {
        self.id = id
        self.x = x
        self.y = y
        self.vx = vx
        self.vy = vy
        self.facingRight = facingRight
        self.livery = livery
        self.isOnWindow = isOnWindow
        self.targetWindowID = targetWindowID
        self.laneIndex = laneIndex
        self.isAirborne = isAirborne
        self.wheelPhase = wheelPhase
        self.drsOpen = drsOpen
        self.boostTimer = boostTimer
        self.sparkAccumulator = sparkAccumulator
        self.scale = scale
        self.isBurstCar = isBurstCar
        self.distanceDriven = distanceDriven
        self.airTime = airTime
    }
}

public enum Formula1DebrisKind: Int, Sendable, Equatable {
    case wheel
    case frontWing
    case rearWing
    case nosecone
    case sidepod
    case carbonShard
}

public struct Formula1DebrisPiece: Identifiable, Sendable {
    public let id: UUID
    public var x: CGFloat
    public var y: CGFloat
    public var vx: CGFloat
    public var vy: CGFloat
    public var rotation: CGFloat
    public var angularVelocity: CGFloat
    public var scale: CGFloat
    public var livery: Formula1Livery
    public var kind: Formula1DebrisKind
    public var age: CGFloat
    public var maxLife: CGFloat

    public init(
        id: UUID = UUID(),
        x: CGFloat,
        y: CGFloat,
        vx: CGFloat,
        vy: CGFloat,
        rotation: CGFloat = 0,
        angularVelocity: CGFloat = 0,
        scale: CGFloat = 1.0,
        livery: Formula1Livery,
        kind: Formula1DebrisKind,
        age: CGFloat = 0,
        maxLife: CGFloat = 2.8
    ) {
        self.id = id
        self.x = x
        self.y = y
        self.vx = vx
        self.vy = vy
        self.rotation = rotation
        self.angularVelocity = angularVelocity
        self.scale = scale
        self.livery = livery
        self.kind = kind
        self.age = age
        self.maxLife = maxLife
    }
}

public struct Formula1Explosion: Identifiable, Sendable {
    public let id: UUID
    public var x: CGFloat
    public var y: CGFloat
    public var maxRadius: CGFloat
    public var age: CGFloat
    public var maxLife: CGFloat
    public var seed: Int

    public init(
        id: UUID = UUID(),
        x: CGFloat,
        y: CGFloat,
        maxRadius: CGFloat = 58.0,
        age: CGFloat = 0,
        maxLife: CGFloat = 0.82,
        seed: Int = Int.random(in: 0...9999)
    ) {
        self.id = id
        self.x = x
        self.y = y
        self.maxRadius = maxRadius
        self.age = age
        self.maxLife = maxLife
        self.seed = seed
    }
}

public struct FoxPawprint: Sendable {
    public var x: CGFloat
    public var y: CGFloat
    public var alpha: CGFloat
    public var facingRight: Bool

    public init(x: CGFloat, y: CGFloat, alpha: CGFloat = 0.65, facingRight: Bool) {
        self.x = x
        self.y = y
        self.alpha = alpha
        self.facingRight = facingRight
    }
}

public struct MeteorImpactCrack: Identifiable, Sendable {
    public enum CrackStyle: Int, CaseIterable, Sendable {
        case spiderwebShatter
        case starburstSplit
        case bullsEyeChip
        case lcdPanelBreak
    }

    public struct FractureRay: Sendable {
        public let points: [CGPoint]
        public let branches: [[CGPoint]]
        public let width: CGFloat

        public init(points: [CGPoint], branches: [[CGPoint]], width: CGFloat) {
            self.points = points
            self.branches = branches
            self.width = width
        }
    }

    public struct GlassFacet: Sendable {
        public let points: [CGPoint]
        /// Positive = bright light-catching glass facet; negative = dark angled shadow facet.
        public let shade: CGFloat

        public init(points: [CGPoint], shade: CGFloat) {
            self.points = points
            self.shade = shade
        }
    }

    public struct DeadPixelLine: Sendable {
        public let isVertical: Bool
        public let offset: CGFloat
        public let width: CGFloat
        public let r: CGFloat
        public let g: CGFloat
        public let b: CGFloat
        public let fullSpan: Bool
        public let extentNeg: CGFloat
        public let extentPos: CGFloat
        public let flickerPhase: CGFloat
        public let flickerRate: CGFloat

        public init(
            isVertical: Bool,
            offset: CGFloat,
            width: CGFloat,
            r: CGFloat,
            g: CGFloat,
            b: CGFloat,
            fullSpan: Bool,
            extentNeg: CGFloat,
            extentPos: CGFloat,
            flickerPhase: CGFloat,
            flickerRate: CGFloat
        ) {
            self.isVertical = isVertical
            self.offset = offset
            self.width = width
            self.r = r
            self.g = g
            self.b = b
            self.fullSpan = fullSpan
            self.extentNeg = extentNeg
            self.extentPos = extentPos
            self.flickerPhase = flickerPhase
            self.flickerRate = flickerRate
        }
    }

    public struct GlitchBlock: Sendable {
        public let offsetX: CGFloat
        public let offsetY: CGFloat
        public let width: CGFloat
        public let height: CGFloat
        public let r: CGFloat
        public let g: CGFloat
        public let b: CGFloat
        public let flickerPhase: CGFloat

        public init(
            offsetX: CGFloat,
            offsetY: CGFloat,
            width: CGFloat,
            height: CGFloat,
            r: CGFloat,
            g: CGFloat,
            b: CGFloat,
            flickerPhase: CGFloat
        ) {
            self.offsetX = offsetX
            self.offsetY = offsetY
            self.width = width
            self.height = height
            self.r = r
            self.g = g
            self.b = b
            self.flickerPhase = flickerPhase
        }
    }

    public let id: UUID
    /// `0` = struck the monitor glass/LCD directly; non-zero = attached to that macOS window.
    public var windowID: CGWindowID
    public var style: CrackStyle
    public var x: CGFloat
    public var y: CGFloat
    public var windowOffsetX: CGFloat
    public var windowOffsetY: CGFloat
    public var radius: CGFloat
    public var age: CGFloat
    public var maxLife: CGFloat
    public var rays: [FractureRay]
    public var webRings: [(CGPoint, CGPoint)]
    public var facets: [GlassFacet]
    public var craterPolygon: [CGPoint]
    public var lcdInkBlotch: [CGPoint]
    public var deadPixelLines: [DeadPixelLine]
    public var glitchBlocks: [GlitchBlock]
    public var chipDots: [(CGPoint, CGFloat)]
    public var concentricRingRadii: [CGFloat]

    public init(
        id: UUID = UUID(),
        windowID: CGWindowID,
        style: CrackStyle = .spiderwebShatter,
        x: CGFloat,
        y: CGFloat,
        windowOffsetX: CGFloat,
        windowOffsetY: CGFloat,
        radius: CGFloat,
        age: CGFloat = 0,
        maxLife: CGFloat = 22.0,
        rays: [FractureRay],
        webRings: [(CGPoint, CGPoint)],
        facets: [GlassFacet] = [],
        craterPolygon: [CGPoint],
        lcdInkBlotch: [CGPoint] = [],
        deadPixelLines: [DeadPixelLine] = [],
        glitchBlocks: [GlitchBlock] = [],
        chipDots: [(CGPoint, CGFloat)] = [],
        concentricRingRadii: [CGFloat] = []
    ) {
        self.id = id
        self.windowID = windowID
        self.style = style
        self.x = x
        self.y = y
        self.windowOffsetX = windowOffsetX
        self.windowOffsetY = windowOffsetY
        self.radius = radius
        self.age = age
        self.maxLife = maxLife
        self.rays = rays
        self.webRings = webRings
        self.facets = facets
        self.craterPolygon = craterPolygon
        self.lcdInkBlotch = lcdInkBlotch
        self.deadPixelLines = deadPixelLines
        self.glitchBlocks = glitchBlocks
        self.chipDots = chipDots
        self.concentricRingRadii = concentricRingRadii
    }
}

public struct DesktopToyRuntimeState: Sendable {
    public var kind: DesktopAnimationToyKind
    public var x: CGFloat
    public var y: CGFloat
    public var vx: CGFloat
    public var vy: CGFloat
    public var facingRight: Bool
    public var stateTimer: CGFloat
    public var isResting: Bool
    public var hopHeight: CGFloat
    public var hopVelocity: CGFloat
    public var wobbleAngle: CGFloat
    public var wobbleVelocity: CGFloat
    public var animPhase: CGFloat
    public var smokeAccumulator: CGFloat
    public var pawprintAccumulator: CGFloat
    public var interactionEnergy: CGFloat
    public var interactionCooldown: CGFloat

    public init(kind: DesktopAnimationToyKind, x: CGFloat, y: CGFloat) {
        self.kind = kind
        self.x = x
        self.y = y
        self.vx = kind == .fox ? 46 : 0
        self.vy = 0
        self.facingRight = true
        self.stateTimer = 4.5
        self.isResting = false
        self.hopHeight = 0
        self.hopVelocity = 0
        self.wobbleAngle = 0
        self.wobbleVelocity = 0
        self.animPhase = CGFloat.random(in: 0...(2 * .pi))
        self.smokeAccumulator = 0
        self.pawprintAccumulator = 0
        self.interactionEnergy = 0
        self.interactionCooldown = 0
    }
}

public struct CargoContainerState: Identifiable, Sendable {
    public let id: UUID
    public var slotCol: Int
    public var slotRow: Int
    public var x: CGFloat
    public var y: CGFloat
    public var vx: CGFloat
    public var vy: CGFloat
    public var rotation: CGFloat
    public var angularVelocity: CGFloat
    public var width: CGFloat
    public var height: CGFloat
    public var r: CGFloat
    public var g: CGFloat
    public var b: CGFloat
    public var isDetached: Bool
    /// `0` = intact, `0.45..<1.0` = dented/cracked, `>= 1.0` = smashed open.
    public var damage: CGFloat
    public var hitCooldown: CGFloat
    public var fadeIn: CGFloat

    public init(
        id: UUID = UUID(),
        slotCol: Int,
        slotRow: Int,
        x: CGFloat,
        y: CGFloat,
        vx: CGFloat = 0,
        vy: CGFloat = 0,
        rotation: CGFloat = 0,
        angularVelocity: CGFloat = 0,
        width: CGFloat = 29.0,
        height: CGFloat = 13.0,
        r: CGFloat,
        g: CGFloat,
        b: CGFloat,
        isDetached: Bool = false,
        damage: CGFloat = 0,
        hitCooldown: CGFloat = 0,
        fadeIn: CGFloat = 1.0
    ) {
        self.id = id
        self.slotCol = slotCol
        self.slotRow = slotRow
        self.x = x
        self.y = y
        self.vx = vx
        self.vy = vy
        self.rotation = rotation
        self.angularVelocity = angularVelocity
        self.width = width
        self.height = height
        self.r = r
        self.g = g
        self.b = b
        self.isDetached = isDetached
        self.damage = damage
        self.hitCooldown = hitCooldown
        self.fadeIn = fadeIn
    }
}

public struct CargoContainerShard: Identifiable, Sendable {
    public let id: UUID
    public var x: CGFloat
    public var y: CGFloat
    public var vx: CGFloat
    public var vy: CGFloat
    public var rotation: CGFloat
    public var angularVelocity: CGFloat
    public var width: CGFloat
    public var height: CGFloat
    public var r: CGFloat
    public var g: CGFloat
    public var b: CGFloat
    /// `true` renders as a wooden cargo crate spilling out of the broken container; `false` as a corrugated steel panel.
    public var isCrate: Bool
    public var age: CGFloat
    public var maxLife: CGFloat

    public init(
        id: UUID = UUID(),
        x: CGFloat,
        y: CGFloat,
        vx: CGFloat,
        vy: CGFloat,
        rotation: CGFloat = 0,
        angularVelocity: CGFloat = 0,
        width: CGFloat = 10,
        height: CGFloat = 6,
        r: CGFloat,
        g: CGFloat,
        b: CGFloat,
        isCrate: Bool = false,
        age: CGFloat = 0,
        maxLife: CGFloat = 2.6
    ) {
        self.id = id
        self.x = x
        self.y = y
        self.vx = vx
        self.vy = vy
        self.rotation = rotation
        self.angularVelocity = angularVelocity
        self.width = width
        self.height = height
        self.r = r
        self.g = g
        self.b = b
        self.isCrate = isCrate
        self.age = age
        self.maxLife = maxLife
    }
}

// MARK: - 60 FPS Physics Engine

@MainActor
public final class DesktopAnimationPhysicsEngine {

    // MARK: - Public Read-Only Render State

    public private(set) var particles: [DesktopParticle] = []
    public private(set) var ripples: [RippleEffect] = []
    public private(set) var windowDrifts: [CGWindowID: DriftSurface] = [:]
    public private(set) var bottomDrift: DriftSurface
    public private(set) var trackedWindows: [TrackedDesktopWindow] = []
    public private(set) var ambientStars: [AmbientStar] = []
    public private(set) var cursorFireflies: [OrbitingFirefly] = []
    public private(set) var snowplough: SnowploughState?
    public private(set) var toyStates: [DesktopAnimationToyKind: DesktopToyRuntimeState] = [:]
    private var draggedToyKind: DesktopAnimationToyKind? = nil
    private var toyDragOffsetX: CGFloat = 0
    public private(set) var foxPawprints: [FoxPawprint] = []
    public private(set) var cargoContainers: [CargoContainerState] = []
    public private(set) var cargoShards: [CargoContainerShard] = []
    public private(set) var formula1Cars: [Formula1CarState] = []
    public private(set) var formula1Debris: [Formula1DebrisPiece] = []
    public private(set) var formula1Explosions: [Formula1Explosion] = []
    public private(set) var meteorCracks: [MeteorImpactCrack] = []

    public private(set) var elapsedTime: CGFloat = 0
    public private(set) var currentWind: CGFloat = 0
    public private(set) var lightningFlashAlpha: CGFloat = 0
    public private(set) var globeSwirlTimer: CGFloat = 0
    public private(set) var auroraPhase: CGFloat = 0
    public private(set) var activeScene: DesktopWeatherScene = .snow
    public private(set) var clockHour: Double = 12.0
    public private(set) var bounds: CGRect = .zero
    public private(set) var allowGlobalEffectsOnDisplay: Bool = true

    /// Vertical baseline (in screen-local AppKit points) where the bottom drift & toys sit.
    public var bottomOffset: CGFloat = 4.0

    // MARK: - Internal Simulation State

    private var frameCounter: Int = 0
    private var spawnAccumulator: CGFloat = 0
    private var cursorSpawnAccumulator: CGFloat = 0
    private var hasSeededScene: Bool = false
    private var lightningCountdown: CGFloat = 8.5
    private var lightningSecondPulsePending: Bool = false
    private var lightningSecondPulseTimer: CGFloat = 0
    private var windowShakeCooldown: [CGWindowID: CGFloat] = [:]
    private var windowJoltCooldown: [CGWindowID: CGFloat] = [:]
    private var lastMouseLocation: CGPoint?
    private var lastBrushMouseLocation: CGPoint?
    private var formula1SpawnTimer: CGFloat = 0
    private var cargoRestockTimer: CGFloat = 0

    private static let cargoContainerColors: [(CGFloat, CGFloat, CGFloat)] = [
        (0.84, 0.20, 0.22), // Maritime Crimson
        (0.14, 0.56, 0.84), // Maersk Ocean Blue
        (0.95, 0.48, 0.14), // Hapag Orange
        (0.14, 0.62, 0.42), // Evergreen Emerald
        (0.94, 0.72, 0.14), // MSC Amber Gold
        (0.10, 0.50, 0.56), // Deep Maritime Teal
        (0.82, 0.26, 0.56)  // ONE Magenta
    ]

    private static let matrixGlyphs: [String] = [
        "ｱ", "ｲ", "ｳ", "ｴ", "ｵ", "ｶ", "ｷ", "ｸ", "ｹ", "ｺ",
        "ｻ", "ｼ", "ｽ", "ｾ", "ｿ", "ﾀ", "ﾁ", "ﾂ", "ﾃ", "ﾄ",
        "ﾅ", "ﾆ", "ﾇ", "ﾈ", "ﾉ", "ﾊ", "ﾋ", "ﾌ", "ﾍ", "ﾎ",
        "0", "1", "2", "3", "4", "5", "6", "7", "8", "9", "A", "F", "X"
    ]

    private static let autumnLeafColors: [(CGFloat, CGFloat, CGFloat)] = [
        (0.86, 0.22, 0.14), // Crimson maple
        (0.95, 0.44, 0.12), // Burnt orange
        (0.96, 0.68, 0.16), // Golden amber
        (0.82, 0.34, 0.10), // Russet
        (0.92, 0.56, 0.14), // Honey ochre
        (0.74, 0.18, 0.16)  // Deep burgundy
    ]

    private static let sakuraPetalColors: [(CGFloat, CGFloat, CGFloat)] = [
        (1.00, 0.78, 0.86), // Soft sakura pink
        (1.00, 0.86, 0.91), // Pale blush
        (0.99, 0.68, 0.80), // Rose petal
        (1.00, 0.94, 0.96), // Creamy white-pink
        (0.97, 0.74, 0.85)  // Pastel cherry
    ]

    private static let confettiColors: [(CGFloat, CGFloat, CGFloat)] = [
        (0.99, 0.34, 0.42), // Coral red
        (0.20, 0.84, 0.78), // Turquoise
        (1.00, 0.82, 0.18), // Sunshine yellow
        (0.66, 0.44, 0.99), // Vivid violet
        (0.32, 0.90, 0.56), // Mint green
        (1.00, 0.48, 0.76), // Magenta pink
        (0.28, 0.66, 1.00)  // Sky blue
    ]

    // MARK: - Initialization

    public init(initialBounds: CGRect = CGRect(x: 0, y: 0, width: 1440, height: 900)) {
        self.bounds = initialBounds
        self.bottomDrift = DriftSurface(
            id: 0,
            originX: 0,
            width: max(320, initialBounds.width),
            baseY: 4.0,
            colorStyle: .snow,
            isBottomSurface: true
        )
        regenerateAmbientStars()
        initializeCursorFireflies(around: CGPoint(x: initialBounds.midX, y: initialBounds.midY))
    }

    // MARK: - Interactive One-Shot Triggers

    public func triggerSnowGlobe() {
        globeSwirlTimer = 2.6
        let maxTotal = 540

        // Lift 70% of all settled drifts into airborne swirling particles.
        for key in Array(windowDrifts.keys) {
            guard var drift = windowDrifts[key] else { continue }
            for i in stride(from: 0, to: drift.heights.count, by: 2) {
                let h = drift.heights[i]
                if h > 1.2 && particles.count < maxTotal {
                    let x = drift.xPosition(forBucket: i)
                    let y = drift.baseY + h * 0.5
                    spawnLiftedDriftParticle(
                        at: CGPoint(x: x, y: y),
                        style: drift.colorStyle,
                        velocity: CGVector(
                            dx: CGFloat.random(in: -120...120),
                            dy: CGFloat.random(in: 140...320)
                        )
                    )
                }
                drift.heights[i] *= 0.30
            }
            windowDrifts[key] = drift
        }

        for i in stride(from: 0, to: bottomDrift.heights.count, by: 2) {
            let h = bottomDrift.heights[i]
            if h > 1.2 && particles.count < maxTotal {
                let x = bottomDrift.xPosition(forBucket: i)
                let y = bottomDrift.baseY + h * 0.5
                spawnLiftedDriftParticle(
                    at: CGPoint(x: x, y: y),
                    style: bottomDrift.colorStyle,
                    velocity: CGVector(
                        dx: CGFloat.random(in: -140...140),
                        dy: CGFloat.random(in: 170...360)
                    )
                )
            }
            bottomDrift.heights[i] *= 0.30
        }

        // Add a celebratory burst of fresh scene particles so the swirl always feels lush.
        let burstCount = min(75, max(0, maxTotal - particles.count))
        for _ in 0..<burstCount {
            if var p = makeSceneParticle(
                scene: activeScene,
                bounds: bounds,
                speedScale: 1.0,
                sizeScale: 1.0,
                initialSpread: true
            ) {
                p.vx += CGFloat.random(in: -180...180)
                p.vy += CGFloat.random(in: 80...240)
                particles.append(p)
            }
        }
    }

    public func triggerSnowplough() {
        snowplough = SnowploughState(
            isActive: true,
            x: -86,
            y: bottomOffset,
            speed: 220,
            targetWindowID: 0,
            wheelPhase: 0,
            beaconPhase: 0,
            sprayAccumulator: 0
        )
    }

    public func triggerBrushOffAll() {
        let maxTotal = 560

        for key in Array(windowDrifts.keys) {
            guard var drift = windowDrifts[key] else { continue }
            for i in 0..<drift.heights.count {
                let h = drift.heights[i]
                if h > 0.9 && particles.count < maxTotal {
                    let count = h > 12 ? 2 : 1
                    for _ in 0..<count {
                        let x = drift.xPosition(forBucket: i) + CGFloat.random(in: -5...5)
                        let y = drift.baseY + CGFloat.random(in: 0...h)
                        spawnLiftedDriftParticle(
                            at: CGPoint(x: x, y: y),
                            style: drift.colorStyle,
                            velocity: CGVector(
                                dx: CGFloat.random(in: -110...110),
                                dy: CGFloat.random(in: 55...180)
                            )
                        )
                    }
                }
            }
            drift.clearAll()
            windowDrifts[key] = drift
        }

        for i in stride(from: 0, to: bottomDrift.heights.count, by: 2) {
            let h = bottomDrift.heights[i]
            if h > 0.9 && particles.count < maxTotal {
                let x = bottomDrift.xPosition(forBucket: i) + CGFloat.random(in: -6...6)
                let y = bottomDrift.baseY + CGFloat.random(in: 0...h)
                spawnLiftedDriftParticle(
                    at: CGPoint(x: x, y: y),
                    style: bottomDrift.colorStyle,
                    velocity: CGVector(
                        dx: CGFloat.random(in: -140...140),
                        dy: CGFloat.random(in: 85...240)
                    )
                )
            }
        }
        bottomDrift.clearAll()
        meteorCracks.removeAll(keepingCapacity: true)
    }

    public func triggerFormula1Burst() {
        let prefs = DesktopAnimationsPreferences.shared
        let speedScale = CGFloat(prefs.formula1SpeedScale)
        let eligibleWindows = visibleEligibleWindowsForF1(in: trackedWindows)
        let liveries = Formula1Livery.allCases

        for idx in 0..<6 {
            let livery = liveries[idx % liveries.count]
            let useWindow = prefs.formula1CarsOnWindows && !eligibleWindows.isEmpty && (idx % 2 == 0 || !prefs.formula1CarsAtBottom)
            let facingRight = (idx % 2 == 0)

            if useWindow {
                let win = eligibleWindows[idx % eligibleWindows.count]
                let frame = win.frameInScreenLocal
                let stagger = CGFloat(idx) * 65.0
                let startX = facingRight ? (frame.minX + 10 - stagger) : (frame.maxX - 10 + stagger)
                let baseSpeed = CGFloat.random(in: 420...610) * speedScale
                formula1Cars.append(
                    Formula1CarState(
                        x: startX,
                        y: win.topY,
                        vx: facingRight ? baseSpeed : -baseSpeed,
                        facingRight: facingRight,
                        livery: livery,
                        isOnWindow: true,
                        targetWindowID: win.id,
                        laneIndex: 0,
                        drsOpen: true,
                        boostTimer: 2.0,
                        scale: CGFloat.random(in: 0.86...1.02),
                        isBurstCar: true
                    )
                )
            } else {
                let lane = idx % 2
                let stagger = CGFloat(idx) * 90.0
                let startX = facingRight ? (-65 - stagger) : (bounds.width + 65 + stagger)
                let baseSpeed = CGFloat.random(in: 500...740) * speedScale
                formula1Cars.append(
                    Formula1CarState(
                        x: startX,
                        y: bottomOffset + CGFloat(lane) * 9.0,
                        vx: facingRight ? baseSpeed : -baseSpeed,
                        facingRight: facingRight,
                        livery: livery,
                        isOnWindow: false,
                        targetWindowID: 0,
                        laneIndex: lane,
                        drsOpen: true,
                        boostTimer: 2.0,
                        scale: CGFloat.random(in: 0.90...1.05),
                        isBurstCar: true
                    )
                )
            }
        }
    }

    public func reset() {
        particles.removeAll(keepingCapacity: true)
        ripples.removeAll(keepingCapacity: true)
        windowDrifts.removeAll(keepingCapacity: true)
        bottomDrift.clearAll()
        snowplough = nil
        foxPawprints.removeAll(keepingCapacity: true)
        cargoContainers.removeAll(keepingCapacity: true)
        cargoShards.removeAll(keepingCapacity: true)
        cargoRestockTimer = 0
        formula1Cars.removeAll(keepingCapacity: true)
        formula1Debris.removeAll(keepingCapacity: true)
        formula1Explosions.removeAll(keepingCapacity: true)
        meteorCracks.removeAll(keepingCapacity: true)
        globeSwirlTimer = 0
        lightningFlashAlpha = 0
        hasSeededScene = false
        lastBrushMouseLocation = nil
    }

    // MARK: - Main 60 FPS Simulation Step

    public func step(
        dt rawDt: CGFloat,
        bounds newBounds: CGRect,
        windows: [TrackedDesktopWindow],
        mouseLocation: CGPoint?,
        mouseVelocity: CGVector,
        prefs: DesktopAnimationsPreferences,
        clockHour: Double,
        allowDesktopToys: Bool = true,
        allowGlobalEffects: Bool = true,
        isRightMouseDown: Bool = false
    ) {
        let dt = min(max(rawDt, 1.0 / 240.0), 1.0 / 20.0)
        guard newBounds.width > 10 && newBounds.height > 10 else { return }

        self.bounds = newBounds
        self.trackedWindows = windows
        self.clockHour = clockHour
        self.elapsedTime += dt
        self.frameCounter &+= 1
        self.allowGlobalEffectsOnDisplay = allowGlobalEffects

        let effectiveWeatherEnabled = allowGlobalEffects && prefs.weatherEnabled

        // 1. Handle scene change & initial pre-seeding (only when weather is enabled on this display)
        if effectiveWeatherEnabled {
            if activeScene != prefs.weatherScene {
                transitionScene(from: activeScene, to: prefs.weatherScene, prefs: prefs)
            } else if !hasSeededScene {
                hasSeededScene = true
                preseedParticles(for: prefs.weatherScene, prefs: prefs)
            }
        } else {
            hasSeededScene = false
            lightningFlashAlpha = 0
            if !meteorCracks.isEmpty {
                meteorCracks.removeAll(keepingCapacity: true)
            }
        }

        // 2. Smooth multi-frequency wind gust field
        let baseWind = CGFloat(prefs.windStrength)
        let gust1 = sin(elapsedTime * 0.55) * 0.16
        let gust2 = sin(elapsedTime * 1.37 + 1.4) * 0.08
        let gust3 = cos(elapsedTime * 0.23 - 0.8) * 0.11
        let stormBoost: CGFloat = (effectiveWeatherEnabled && prefs.weatherScene == .storm) ? (baseWind >= 0 ? 0.42 : -0.42) : 0
        self.currentWind = baseWind + gust1 + gust2 + gust3 + stormBoost

        // 3. Aurora & Lightning atmospheric timers (only when weather is enabled)
        if effectiveWeatherEnabled && prefs.weatherScene == .aurora {
            auroraPhase += dt * CGFloat(prefs.speedScale) * 0.65
        }
        stepLightning(dt: dt, isStorm: effectiveWeatherEnabled && prefs.weatherScene == .storm)

        // 4. Sync window & bottom drift geometry + jolt/shake physics
        if allowGlobalEffects {
            stepDrifts(dt: dt, windows: windows, prefs: prefs)
        } else if bottomDrift.hasVisibleDrift || !windowDrifts.isEmpty {
            bottomDrift.clearAll()
            windowDrifts.removeAll(keepingCapacity: true)
        }

        // 5. Mouse brushing drifts (knock accumulated snow/leaves/petals off windows & floor)
        if allowGlobalEffects && prefs.brushDriftsWithMouse, let mouse = mouseLocation {
            applyMouseBrush(mouse: mouse, velocity: mouseVelocity, prefs: prefs)
        } else {
            lastBrushMouseLocation = mouseLocation
        }

        // 6. Weather-reactive or independent mouse cursor animation
        if allowGlobalEffects && prefs.cursorAnimationEnabled {
            stepCursorEffects(dt: dt, mouseLocation: mouseLocation, mouseVelocity: mouseVelocity, prefs: prefs)
        } else {
            cursorFireflies.removeAll(keepingCapacity: true)
            if let mouse = mouseLocation {
                lastMouseLocation = mouse
            }
        }

        // 7. Snowplough vehicle simulation
        if allowGlobalEffects {
            stepSnowplough(dt: dt, prefs: prefs)
        } else {
            snowplough = nil
        }

        // 8. Formula 1 race cars, crash debris & explosions
        if allowGlobalEffects {
            stepFormula1Cars(dt: dt, windows: windows, mouseLocation: mouseLocation, prefs: prefs)
            stepFormula1DebrisAndExplosions(dt: dt, windows: windows)
        } else {
            formula1Cars.removeAll(keepingCapacity: true)
            formula1Debris.removeAll(keepingCapacity: true)
            formula1Explosions.removeAll(keepingCapacity: true)
        }

        // 9. Desktop toys simulation (independent toggle + per-monitor filter)
        stepDesktopToys(
            dt: dt,
            mouseLocation: mouseLocation,
            mouseVelocity: mouseVelocity,
            prefs: prefs,
            allowDesktopToys: allowDesktopToys,
            isRightMouseDown: isRightMouseDown
        )

        // 10. Spawn continuous weather particles (only when weather is enabled)
        if effectiveWeatherEnabled {
            spawnWeatherParticles(dt: dt, prefs: prefs)
        }

        // 11. Advance all airborne particles (wind, vortex, gravity, window & bottom collisions)
        stepParticles(dt: dt, windows: windows, prefs: prefs)

        // 12. Advance ripples, pawprints & meteor glass impact cracks
        stepRipples(dt: dt)
        stepPawprints(dt: dt)
        stepMeteorCracks(dt: dt, windows: windows, prefs: prefs)

        // 13. Decay snow-globe swirl timer & shake cooldowns
        if globeSwirlTimer > 0 {
            globeSwirlTimer = max(0, globeSwirlTimer - dt)
        }
        decayCooldowns(dt: dt)

        if let mouseLocation {
            lastMouseLocation = mouseLocation
        } else {
            lastBrushMouseLocation = nil
        }
    }

    // MARK: - Scene Transitions & Seeding

    private func transitionScene(
        from oldScene: DesktopWeatherScene,
        to newScene: DesktopWeatherScene,
        prefs: DesktopAnimationsPreferences
    ) {
        activeScene = newScene
        hasSeededScene = true
        lightningFlashAlpha = 0

        // Shorten life of old weather particles so they fade out smoothly instead of popping.
        for i in 0..<particles.count {
            if particles[i].kind != .smoke && particles[i].kind != .clump {
                particles[i].maxLife = min(particles[i].maxLife, particles[i].life + 0.35)
            }
        }

        if newScene != .meteors && !meteorCracks.isEmpty {
            // Smoothly fade out any leftover meteor cracks when switching scenes
            for i in 0..<meteorCracks.count {
                meteorCracks[i].maxLife = min(meteorCracks[i].maxLife, meteorCracks[i].age + 1.2)
            }
        }

        if newScene.supportsWindowSurfaceDeposits {
            let switchingMaterial = (oldScene != newScene)
            if switchingMaterial {
                // Gently clear previous material's drifts so the new scene builds organically from scratch
                bottomDrift.clearAll()
                for key in Array(windowDrifts.keys) {
                    windowDrifts[key]?.clearAll()
                    windowDrifts[key]?.colorStyle = newScene
                }
            } else {
                for key in Array(windowDrifts.keys) {
                    windowDrifts[key]?.colorStyle = newScene
                }
            }
            bottomDrift.colorStyle = newScene
        }

        preseedParticles(for: newScene, prefs: prefs)
    }

    private func preseedParticles(for scene: DesktopWeatherScene, prefs: DesktopAnimationsPreferences) {
        let targetMax = maxWeatherParticles(for: prefs)
        let seedCount: Int
        switch scene {
        case .clearSky:
            seedCount = min(14, targetMax)
        case .meteors:
            seedCount = 4
        case .mist, .clouds:
            seedCount = min(14, max(6, targetMax / 10))
        case .aurora:
            seedCount = min(28, targetMax / 4)
        case .fireflies:
            seedCount = min(36, targetMax / 3)
        case .aquarium:
            seedCount = min(22, targetMax / 4)
        case .windowCat:
            seedCount = 5
        case .fireworks:
            seedCount = 3
        case .musicReactive:
            seedCount = min(18, targetMax / 4)
        default:
            seedCount = min(85, Int(Double(targetMax) * 0.36))
        }

        let speedScale = CGFloat(prefs.speedScale)
        let sizeScale = CGFloat(prefs.particleSizeScale)

        for _ in 0..<seedCount {
            if let p = makeSceneParticle(
                scene: scene,
                bounds: bounds,
                speedScale: speedScale,
                sizeScale: sizeScale,
                initialSpread: true
            ) {
                particles.append(p)
            }
        }
    }

    private func regenerateAmbientStars() {
        var stars: [AmbientStar] = []
        stars.reserveCapacity(72)
        for _ in 0..<72 {
            stars.append(
                AmbientStar(
                    nx: CGFloat.random(in: 0.01...0.99),
                    ny: CGFloat.random(in: 0.36...0.98),
                    radius: CGFloat.random(in: 0.7...2.1),
                    phase: CGFloat.random(in: 0...(2 * .pi)),
                    twinkleSpeed: CGFloat.random(in: 1.0...3.4)
                )
            )
        }
        ambientStars = stars
    }

    private func initializeCursorFireflies(around center: CGPoint) {
        let radii: [CGFloat] = [24, 34, 42, 29]
        let speeds: [CGFloat] = [1.85, -1.45, 1.15, -2.1]
        var list: [OrbitingFirefly] = []
        for i in 0..<4 {
            let angle = CGFloat(i) * (.pi * 0.5)
            list.append(
                OrbitingFirefly(
                    x: center.x + cos(angle) * radii[i],
                    y: center.y + sin(angle) * radii[i],
                    orbitAngle: angle,
                    orbitRadius: radii[i],
                    orbitSpeed: speeds[i],
                    pulsePhase: CGFloat(i) * 1.4,
                    size: CGFloat.random(in: 3.0...4.6)
                )
            )
        }
        cursorFireflies = list
    }

    // MARK: - Lightning

    private func stepLightning(dt: CGFloat, isStorm: Bool) {
        if lightningFlashAlpha > 0 {
            lightningFlashAlpha = max(0, lightningFlashAlpha - dt * 1.35)
        }
        guard isStorm else {
            lightningSecondPulsePending = false
            return
        }

        if lightningSecondPulsePending {
            lightningSecondPulseTimer -= dt
            if lightningSecondPulseTimer <= 0 {
                lightningSecondPulsePending = false
                lightningFlashAlpha = max(lightningFlashAlpha, CGFloat.random(in: 0.13...0.19))
            }
        }

        lightningCountdown -= dt
        if lightningCountdown <= 0 {
            lightningFlashAlpha = CGFloat.random(in: 0.17...0.25)
            lightningSecondPulsePending = true
            lightningSecondPulseTimer = CGFloat.random(in: 0.12...0.22)
            lightningCountdown = CGFloat.random(in: 6.0...14.0)
        }
    }

    // MARK: - Sculpted Window & Bottom Drifts + Inertial Sliding & Shake Physics

    private func effectiveMaxDriftHeight(for scene: DesktopWeatherScene, baseMax: CGFloat) -> CGFloat {
        switch scene {
        case .snow:
            return baseMax
        case .leaves:
            return max(10.0, baseMax * 0.88)
        case .petals, .confetti:
            return max(9.0, baseMax * 0.74)
        case .rain, .storm:
            return min(4.8, max(2.8, baseMax * 0.22))
        default:
            return baseMax
        }
    }

    private func driftMotionTraits(for style: DesktopWeatherScene) -> (mobility: CGFloat, shedSensitivity: CGFloat) {
        switch style {
        case .snow:
            return (1.0, 1.0)
        case .leaves:
            return (1.65, 1.55)
        case .petals:
            return (1.90, 1.75)
        case .confetti:
            return (1.80, 1.65)
        case .rain, .storm:
            return (1.45, 1.40)
        default:
            return (1.0, 1.0)
        }
    }

    private func stepDrifts(dt: CGFloat, windows: [TrackedDesktopWindow], prefs: DesktopAnimationsPreferences) {
        // Keep bottom drift synced with screen width & bottomOffset
        bottomDrift.updateGeometry(originX: 0, width: bounds.width, baseY: bottomOffset)

        let supportsBottomAccum = prefs.weatherEnabled && prefs.weatherScene.supportsWindowAccumulation
        let supportsWindowDeposits = prefs.weatherEnabled && prefs.weatherScene.supportsWindowSurfaceDeposits
        let baseMaxHeight = CGFloat(prefs.maxDriftHeight)
        let sceneMaxHeight = effectiveMaxDriftHeight(for: prefs.weatherScene, baseMax: baseMaxHeight)

        // Melt bottom drift smoothly when switching to rain/storm/non-accumulating scene or when toggles turn off
        if !supportsBottomAccum || !prefs.accumulateAtScreenBottom {
            let meltRate: CGFloat = (prefs.weatherScene == .rain || prefs.weatherScene == .storm) ? 6.5 : 3.2
            for i in 0..<bottomDrift.heights.count where bottomDrift.heights[i] > 0 {
                bottomDrift.heights[i] = max(0, bottomDrift.heights[i] - dt * meltRate)
            }
        } else {
            for i in 0..<bottomDrift.heights.count where bottomDrift.heights[i] > sceneMaxHeight {
                bottomDrift.heights[i] = max(sceneMaxHeight, bottomDrift.heights[i] - dt * 18.0)
            }
        }

        // Track active window IDs
        var activeIDs = Set<CGWindowID>()
        activeIDs.reserveCapacity(windows.count)

        for win in windows {
            activeIDs.insert(win.id)
            let frame = win.frameInScreenLocal
            guard frame.width >= 80 else { continue }

            var drift: DriftSurface
            if let existing = windowDrifts[win.id] {
                drift = existing
                drift.updateGeometry(originX: frame.minX, width: frame.width, baseY: win.topY)
            } else if supportsWindowDeposits && prefs.accumulateOnWindows {
                drift = DriftSurface(
                    id: win.id,
                    originX: frame.minX,
                    width: frame.width,
                    baseY: win.topY,
                    colorStyle: prefs.weatherScene,
                    isBottomSurface: false
                )
            } else {
                continue
            }

            // Melt, evaporate rainwater slowly, or cap window drift
            let driftMax = effectiveMaxDriftHeight(for: drift.colorStyle, baseMax: baseMaxHeight)
            if !supportsWindowDeposits || !prefs.accumulateOnWindows {
                let meltRate: CGFloat = (prefs.weatherScene == .rain || prefs.weatherScene == .storm) ? 7.5 : 3.6
                for i in 0..<drift.heights.count where drift.heights[i] > 0 {
                    drift.heights[i] = max(0, drift.heights[i] - dt * meltRate)
                }
            } else {
                for i in 0..<drift.heights.count where drift.heights[i] > driftMax {
                    drift.heights[i] = max(driftMax, drift.heights[i] - dt * 18.0)
                }

                // In Rain / Storm, heavy water beads along the bezel periodically drip off underneath
                if (drift.colorStyle == .rain || drift.colorStyle == .storm) && frameCounter % 18 == 0 && particles.count < 580 {
                    let strideStep = max(2, drift.heights.count / 12)
                    for i in stride(from: 2, to: drift.heights.count - 2, by: strideStep) {
                        let h = drift.heights[i]
                        if h > 2.1 && Int.random(in: 0...14) == 0 {
                            drift.heights[i] = max(0.6, h - 0.85)
                            let bx = drift.xPosition(forBucket: i) + CGFloat.random(in: -3...3)
                            spawnLiftedDriftParticle(
                                at: CGPoint(x: bx, y: drift.baseY - 2.0),
                                style: drift.colorStyle,
                                velocity: CGVector(dx: currentWind * 25 + CGFloat.random(in: -12...12), dy: CGFloat.random(in: -45 ... -15)),
                                sizeScale: 0.95,
                                ignoreWindowID: win.id,
                                ignoreWindowTimer: 0.35
                            )
                        }
                    }
                }
            }

            // Window Movement, Inertial Sliding, Downward Drop & Side-to-Side Shake Physics
            if prefs.reactToWindowShake && drift.hasVisibleDrift {
                applyWindowMotionToDrift(drift: &drift, window: win, dt: dt)
            }

            if frameCounter % 4 == 0 && drift.hasVisibleDrift {
                drift.relax()
            }

            if drift.hasVisibleDrift || (supportsWindowDeposits && prefs.accumulateOnWindows) {
                windowDrifts[win.id] = drift
            } else {
                windowDrifts.removeValue(forKey: win.id)
            }
        }

        // Prune vanished windows — release any leftover accumulation gently as falling particles
        for existingID in Array(windowDrifts.keys) where !activeIDs.contains(existingID) {
            if let vanished = windowDrifts.removeValue(forKey: existingID), vanished.hasVisibleDrift {
                let maxTotal = 540
                for i in stride(from: 0, to: vanished.heights.count, by: 3) {
                    let h = vanished.heights[i]
                    if h > 1.4 && particles.count < maxTotal {
                        spawnLiftedDriftParticle(
                            at: CGPoint(x: vanished.xPosition(forBucket: i), y: vanished.baseY + h * 0.4),
                            style: vanished.colorStyle,
                            velocity: CGVector(
                                dx: CGFloat.random(in: -35...35),
                                dy: CGFloat.random(in: -20...35)
                            )
                        )
                    }
                }
            }
            windowShakeCooldown.removeValue(forKey: existingID)
            windowJoltCooldown.removeValue(forKey: existingID)
        }

        if frameCounter % 4 == 0 && bottomDrift.hasVisibleDrift {
            bottomDrift.relax()
        }
    }

    private func applyWindowMotionToDrift(drift: inout DriftSurface, window: TrackedDesktopWindow, dt: CGFloat) {
        let traits = driftMotionTraits(for: drift.colorStyle)
        let absDx = abs(window.deltaX)
        let absVx = abs(window.velocity.dx)
        let absAccelX = abs(window.acceleration.dx)

        // 1. Continuous horizontal sliding & trailing-edge spill while moving a window sideways
        if absDx >= 1.2 || absVx >= 85.0 {
            applyHorizontalSlideAndSpill(drift: &drift, window: window, dt: dt, traits: traits)
        }

        // 2. Downward drop inertia: pulling a window down rapidly leaves snow/leaves momentarily airborne
        if window.velocity.dy < -135.0 || window.deltaY < -2.8 {
            applyDownwardDropInertia(drift: &drift, window: window, dt: dt, traits: traits)
        }

        // 3. Side-to-side shake or sharp direction reversal / sudden stop avalanche
        let shakeTrigger = window.shakeImpulse > 0.25
        let stopSnapped = (window.joltImpulse > 0.26 || absAccelX > 1500.0) && (windowJoltCooldown[window.id] ?? 0) <= 0

        if shakeTrigger && (windowShakeCooldown[window.id] ?? 0) <= 0 {
            shedDriftFromShake(drift: &drift, window: window, traits: traits)
            windowShakeCooldown[window.id] = 0.085
        } else if stopSnapped {
            shedDriftFromSuddenJolt(drift: &drift, window: window, traits: traits)
            windowJoltCooldown[window.id] = 0.10
        }
    }

    private func applyHorizontalSlideAndSpill(
        drift: inout DriftSurface,
        window: TrackedDesktopWindow,
        dt: CGFloat,
        traits: (mobility: CGFloat, shedSensitivity: CGFloat)
    ) {
        let count = drift.heights.count
        guard count >= 4 else { return }

        let moveRight = (abs(window.deltaX) >= 0.4) ? (window.deltaX > 0) : (window.velocity.dx > 0)
        let speedRatio = min(1.0, max(abs(window.velocity.dx) / 520.0, abs(window.deltaX) / 16.0))
        let shiftAmount = min(0.42, (0.08 + 0.26 * speedRatio) * traits.mobility)
        var next = drift.heights
        var spilledMass: CGFloat = 0

        if moveRight {
            // Window moves right -> inertia slides accumulation toward left edge & spills off left
            spilledMass = drift.heights[1] * shiftAmount + drift.heights[2] * shiftAmount * 0.65
            for i in 1..<(count - 1) {
                let donor = (i + 1 < count) ? drift.heights[i + 1] : 0
                next[i] = drift.heights[i] * (1.0 - shiftAmount) + donor * shiftAmount
            }
        } else {
            // Window moves left -> inertia slides accumulation toward right edge & spills off right
            spilledMass = drift.heights[count - 2] * shiftAmount + drift.heights[count - 3] * shiftAmount * 0.65
            for i in stride(from: count - 2, through: 1, by: -1) {
                let donor = (i - 1 >= 0) ? drift.heights[i - 1] : 0
                next[i] = drift.heights[i] * (1.0 - shiftAmount) + donor * shiftAmount
            }
        }

        // Continuous shear shedding of loose top crests along the entire moving titlebar
        let shearRate = min(0.20, dt * (0.45 + 1.65 * speedRatio) * traits.shedSensitivity)
        let dirOpp: CGFloat = moveRight ? -1.0 : 1.0
        let maxTotal = 640

        if speedRatio > 0.18 {
            for i in 1..<(count - 1) {
                let h = next[i]
                guard h > 1.4 else { continue }
                let looseFrac = min(0.28, shearRate * (0.55 + min(0.95, h / 14.0)))
                let shed = h * looseFrac
                next[i] = max(0, h - shed)

                if shed > 0.22 && particles.count < maxTotal && (i % 3 == (frameCounter % 3) || shed > 1.2) {
                    let bx = drift.xPosition(forBucket: i) + CGFloat.random(in: -5...5)
                    let by = drift.baseY + next[i] + CGFloat.random(in: 1...max(2, shed + 2))
                    let vx = dirOpp * CGFloat.random(in: 35...130) - window.velocity.dx * 0.18 + CGFloat.random(in: -25...25)
                    let vy = CGFloat.random(in: 12...72)
                    spawnLiftedDriftParticle(
                        at: CGPoint(x: bx, y: by),
                        style: drift.colorStyle,
                        velocity: CGVector(dx: vx, dy: vy),
                        sizeScale: min(1.45, 0.80 + shed * 0.14),
                        ignoreWindowID: window.id,
                        ignoreWindowTimer: 0.45,
                        includeSnowSpray: true
                    )
                }
            }
        }

        next[0] = 0
        next[count - 1] = 0
        drift.heights = next

        // Spill visible clumps / leaves / petals off the trailing edge of the moving window
        if spilledMass > 0.35 && particles.count < maxTotal {
            let spillX = moveRight ? (drift.originX + 4) : (drift.originX + drift.width - 4)
            let countToSpawn = min(6, max(1, Int(ceil(spilledMass * 0.85))))
            for _ in 0..<countToSpawn where particles.count < maxTotal {
                spawnLiftedDriftParticle(
                    at: CGPoint(
                        x: spillX + CGFloat.random(in: -8...8),
                        y: drift.baseY + CGFloat.random(in: 1...10)
                    ),
                    style: drift.colorStyle,
                    velocity: CGVector(
                        dx: dirOpp * CGFloat.random(in: 50...155) - window.velocity.dx * 0.15,
                        dy: CGFloat.random(in: 5...65)
                    ),
                    sizeScale: CGFloat.random(in: 0.85...1.35),
                    ignoreWindowID: window.id,
                    ignoreWindowTimer: 0.45,
                    includeSnowSpray: true
                )
            }
        }
    }

    private func applyDownwardDropInertia(
        drift: inout DriftSurface,
        window: TrackedDesktopWindow,
        dt: CGFloat,
        traits: (mobility: CGFloat, shedSensitivity: CGFloat)
    ) {
        let dropSpeed = max(abs(window.velocity.dy), abs(window.deltaY) / max(dt, 1.0 / 120.0))
        let dropStrength = min(1.0, max(0.15, (dropSpeed - 120.0) / 560.0))
        let detachFrac = min(0.32, dt * (2.6 + 6.8 * dropStrength) * traits.shedSensitivity)
        let maxTotal = 640
        let liftOffset = min(22.0, abs(window.deltaY) + 3.0)

        for i in 1..<(drift.heights.count - 1) {
            let h = drift.heights[i]
            guard h > 1.0 else { continue }
            let shed = h * detachFrac
            drift.heights[i] = max(0, h - shed)

            if shed > 0.24 && particles.count < maxTotal && (i % 2 == (frameCounter % 2) || shed > 1.4) {
                let bx = drift.xPosition(forBucket: i) + CGFloat.random(in: -5...5)
                let by = drift.baseY + drift.heights[i] + liftOffset
                spawnLiftedDriftParticle(
                    at: CGPoint(x: bx, y: by),
                    style: drift.colorStyle,
                    velocity: CGVector(
                        dx: CGFloat.random(in: -55...55) + window.velocity.dx * 0.12,
                        dy: CGFloat.random(in: -15...45)
                    ),
                    sizeScale: min(1.4, 0.82 + shed * 0.12),
                    ignoreWindowID: window.id,
                    ignoreWindowTimer: 0.42,
                    includeSnowSpray: true
                )
            }
        }
    }

    private func shedDriftFromSuddenJolt(
        drift: inout DriftSurface,
        window: TrackedDesktopWindow,
        traits: (mobility: CGFloat, shedSensitivity: CGFloat)
    ) {
        let jolt = min(1.0, max(0.25, window.joltImpulse))
        let shedFraction = min(0.38, (0.14 + 0.22 * jolt) * traits.shedSensitivity)
        // Inertial throw opposes window acceleration (e.g. stopping rightward drag throws snow rightward!)
        let throwDir: CGFloat
        if abs(window.acceleration.dx) > 400 {
            throwDir = window.acceleration.dx > 0 ? -1.0 : 1.0
        } else {
            throwDir = window.velocity.dx >= 0 ? -1.0 : 1.0
        }
        let maxTotal = 640

        for i in 1..<(drift.heights.count - 1) {
            let h = drift.heights[i]
            guard h > 0.8 else { continue }
            let shed = h * shedFraction
            drift.heights[i] = max(0, h - shed)

            if shed > 0.35 && particles.count < maxTotal && (i % 2 == 0 || shed > 2.2) {
                let x = drift.xPosition(forBucket: i) + CGFloat.random(in: -5...5)
                let y = drift.baseY + drift.heights[i] + CGFloat.random(in: 1...max(2, shed))
                let vx = throwDir * CGFloat.random(in: 65...195) * (0.65 + 0.55 * jolt) + CGFloat.random(in: -35...35)
                let vy = CGFloat.random(in: 22...110) * (0.7 + 0.4 * jolt)
                spawnLiftedDriftParticle(
                    at: CGPoint(x: x, y: y),
                    style: drift.colorStyle,
                    velocity: CGVector(dx: vx, dy: vy),
                    sizeScale: min(1.5, 0.85 + shed * 0.10),
                    ignoreWindowID: window.id,
                    ignoreWindowTimer: 0.48,
                    includeSnowSpray: true
                )
            }
        }
    }

    private func shedDriftFromShake(
        drift: inout DriftSurface,
        window: TrackedDesktopWindow,
        traits: (mobility: CGFloat, shedSensitivity: CGFloat)
    ) {
        let strength = min(1.0, max(0.25, window.shakeImpulse))
        let shedFraction = min(0.68, (0.24 + (strength - 0.25) * 0.44) * traits.shedSensitivity)
        let throwDir: CGFloat = (abs(window.acceleration.dx) > 300)
            ? (window.acceleration.dx > 0 ? -1.0 : 1.0)
            : (window.velocity.dx >= 0 ? -1.0 : 1.0)
        let maxTotal = 660

        for i in 1..<(drift.heights.count - 1) {
            let h = drift.heights[i]
            guard h > 0.5 else { continue }
            let shed = h * shedFraction
            drift.heights[i] = max(0, h - shed)

            if shed > 0.30 && particles.count < maxTotal && (i % 2 == 0 || shed > 1.8) {
                let x = drift.xPosition(forBucket: i) + CGFloat.random(in: -5...5)
                let y = drift.baseY + drift.heights[i] + CGFloat.random(in: 1...max(2, shed))
                let burstX = throwDir * CGFloat.random(in: 55...180) + CGFloat.random(in: -85...85) + max(-150, min(150, -window.velocity.dx * 0.18))
                let burstY = CGFloat.random(in: 25...135)
                spawnLiftedDriftParticle(
                    at: CGPoint(x: x, y: y),
                    style: drift.colorStyle,
                    velocity: CGVector(dx: burstX, dy: burstY),
                    sizeScale: min(1.55, 0.88 + shed * 0.09),
                    ignoreWindowID: window.id,
                    ignoreWindowTimer: 0.48,
                    includeSnowSpray: true
                )
            }
        }
    }

    // MARK: - Mouse Brushing Drifts (Sweeping Snow / Leaves / Petals Off Windows)

    private func applyMouseBrush(mouse: CGPoint, velocity: CGVector, prefs: DesktopAnimationsPreferences) {
        let speed = hypot(velocity.dx, velocity.dy)
        let prev = lastBrushMouseLocation ?? mouse
        lastBrushMouseLocation = mouse

        guard speed > 32 else { return }

        let maxTotal = 640
        let scoopRadius: CGFloat = 42.0
        let verticalTolerance: CGFloat = 34.0
        let belowBaseTolerance: CGFloat = 18.0
        let strength = min(1.0, (speed - 32.0) / 420.0)

        // Interpolate along segment from previous mouse sample to current so fast swipes never skip snow
        let segDx = mouse.x - prev.x
        let segDy = mouse.y - prev.y
        let segLen = hypot(segDx, segDy)
        let sampleCount = min(12, max(1, Int(ceil(segLen / 18.0))))

        func brushSurface(_ drift: inout DriftSurface, at sample: CGPoint) {
            guard drift.hasVisibleDrift else { return }
            guard sample.x >= drift.originX - scoopRadius && sample.x <= drift.originX + drift.width + scoopRadius else {
                return
            }
            let localH = drift.height(atX: sample.x)
            let minY = drift.baseY - belowBaseTolerance
            let maxY = drift.baseY + localH + verticalTolerance
            guard sample.y >= minY && sample.y <= maxY else { return }

            let startIdx = max(0, drift.bucketIndex(forX: sample.x - scoopRadius))
            let endIdx = min(drift.heights.count - 1, drift.bucketIndex(forX: sample.x + scoopRadius))
            guard startIdx <= endIdx else { return }

            let ignoreID: CGWindowID = drift.isBottomSurface ? 0 : drift.id

            for idx in startIdx...endIdx {
                let bx = drift.xPosition(forBucket: idx)
                let dist = abs(bx - sample.x)
                guard dist <= scoopRadius else { continue }
                let falloff = 1.0 - (dist / scoopRadius)
                let h = drift.heights[idx]
                guard h > 0.35 else { continue }

                let carve = min(h, (5.5 + 14.5 * strength) * falloff)
                drift.heights[idx] = max(0, h - carve)

                if carve > 0.45 && particles.count < maxTotal {
                    let clumpCount = (carve > 5.0 || strength > 0.55) ? 2 : 1
                    for _ in 0..<clumpCount where particles.count < maxTotal {
                        let clampedVx = max(-420, min(420, velocity.dx * 0.55)) + CGFloat.random(in: -65...65)
                        let clampedVy = max(30, min(320, velocity.dy * 0.40 + 75.0 + 90.0 * strength)) + CGFloat.random(in: -20...45)
                        spawnLiftedDriftParticle(
                            at: CGPoint(x: bx + CGFloat.random(in: -4...4), y: drift.baseY + drift.heights[idx] + 2.0),
                            style: drift.colorStyle,
                            velocity: CGVector(dx: clampedVx, dy: clampedVy),
                            sizeScale: min(1.55, 0.90 + carve * 0.08),
                            ignoreWindowID: ignoreID,
                            ignoreWindowTimer: 0.30
                        )
                    }

                    // Extra fine powder spray when brushing snow cleanly
                    if drift.colorStyle == .snow && particles.count < maxTotal {
                        let sprayVx = max(-440, min(440, velocity.dx * 0.62)) + CGFloat.random(in: -85...85)
                        let sprayVy = max(25, min(300, velocity.dy * 0.35 + 60.0 + 80.0 * strength))
                        particles.append(
                            DesktopParticle(
                                x: bx + CGFloat.random(in: -5...5),
                                y: drift.baseY + drift.heights[idx] + 3.0,
                                vx: sprayVx,
                                vy: sprayVy,
                                depth: CGFloat.random(in: 0.72...1.0),
                                size: CGFloat.random(in: 2.2...4.2),
                                rotation: CGFloat.random(in: 0...(2 * .pi)),
                                angularVelocity: CGFloat.random(in: -3...3),
                                phase: CGFloat.random(in: 0...(2 * .pi)),
                                life: 0,
                                maxLife: CGFloat.random(in: 1.4...2.8),
                                r: 1.0,
                                g: 1.0,
                                b: 1.0,
                                alpha: 0.88,
                                kind: .flake,
                                secondaryHint: 0,
                                ignoreWindowID: ignoreID,
                                ignoreWindowTimer: 0.30
                            )
                        )
                    }
                }
            }
        }

        for s in 1...sampleCount {
            let t = CGFloat(s) / CGFloat(sampleCount)
            let pt = CGPoint(x: prev.x + segDx * t, y: prev.y + segDy * t)
            brushSurface(&bottomDrift, at: pt)
            for key in Array(windowDrifts.keys) {
                if var drift = windowDrifts[key] {
                    brushSurface(&drift, at: pt)
                    windowDrifts[key] = drift
                }
            }
        }
    }

    // MARK: - Weather-Reactive & Independent Mouse / Cursor Animation

    private func resolvedCursorStyle(for prefs: DesktopAnimationsPreferences) -> DesktopCursorEffectStyle {
        if prefs.cursorEffectStyle != .followWeather {
            return prefs.cursorEffectStyle
        }
        if prefs.weatherEnabled {
            switch prefs.weatherScene {
            case .snow: return .snow
            case .rain: return .rain
            case .storm: return .storm
            case .leaves: return .leaves
            case .petals: return .petals
            case .fireflies: return .fireflies
            case .meteors: return .meteors
            case .mist, .clouds: return .mist
            case .confetti: return .confetti
            case .digitalRain: return .digitalRain
            case .aurora: return .aurora
            case .clearSky: return .starlight
            case .aquarium: return .rain
            case .windowCat: return .petals
            case .fireworks: return .confetti
            case .musicReactive: return .aurora
            }
        }
        if prefs.isFormula1Enabled {
            return .formula1Sparks
        }
        return .starlight
    }

    private func stepCursorEffects(
        dt: CGFloat,
        mouseLocation: CGPoint?,
        mouseVelocity: CGVector,
        prefs: DesktopAnimationsPreferences
    ) {
        let style = resolvedCursorStyle(for: prefs)
        let intensity = CGFloat(prefs.cursorTrailIntensity)

        // Dedicated spring-damper orbiting fireflies for `.fireflies`
        if style == .fireflies, let mouse = mouseLocation {
            stepOrbitingCursorFireflies(dt: dt, target: mouse, intensity: intensity)
        } else if !cursorFireflies.isEmpty {
            cursorFireflies.removeAll(keepingCapacity: true)
        }

        guard let mouse = mouseLocation else { return }
        let speed = hypot(mouseVelocity.dx, mouseVelocity.dy)

        // Determine spawn rate based on cursor style & cursor motion
        let baseRate: CGFloat
        switch style {
        case .fireflies:
            baseRate = speed > 60 ? 5.0 : 0.8
        case .starlight:
            baseRate = speed > 160 ? 18.0 : 1.0
        case .mist:
            baseRate = speed > 45 ? 10.0 : 0.6
        case .rain, .storm:
            baseRate = speed > 40 ? 22.0 : 2.5
        case .meteors:
            baseRate = speed > 35 ? 28.0 : 3.0
        case .confetti:
            baseRate = speed > 45 ? 24.0 : 0.0
        case .digitalRain:
            baseRate = speed > 35 ? 20.0 : 2.0
        case .aurora:
            baseRate = speed > 30 ? 22.0 : 3.5
        case .formula1Sparks:
            baseRate = speed > 45 ? 32.0 : 2.0
        case .snow, .leaves, .petals:
            baseRate = speed > 35 ? 20.0 : 2.2
        case .followWeather:
            baseRate = 12.0
        }

        let speedBoost = min(2.4, 0.45 + speed / 260.0)
        cursorSpawnAccumulator += dt * baseRate * intensity * speedBoost

        let maxCap = maxWeatherParticles(for: prefs) + 180
        while cursorSpawnAccumulator >= 1.0 {
            cursorSpawnAccumulator -= 1.0
            guard particles.count < maxCap else { break }
            spawnCursorParticle(
                style: style,
                mouse: mouse,
                velocity: mouseVelocity,
                speed: speed,
                sizeScale: CGFloat(prefs.particleSizeScale)
            )
        }
    }

    private func stepOrbitingCursorFireflies(dt: CGFloat, target: CGPoint, intensity: CGFloat) {
        if cursorFireflies.count != 4 {
            initializeCursorFireflies(around: target)
        }
        let radiusScale = 0.75 + 0.35 * min(1.8, intensity)
        let stiffness: CGFloat = 24.0
        let damping: CGFloat = 5.4

        for i in 0..<cursorFireflies.count {
            cursorFireflies[i].orbitAngle += cursorFireflies[i].orbitSpeed * dt
            cursorFireflies[i].pulsePhase += dt * (2.4 + CGFloat(i) * 0.35)
            let r = cursorFireflies[i].orbitRadius * radiusScale
            let goalX = target.x + cos(cursorFireflies[i].orbitAngle) * r
            let goalY = target.y + sin(cursorFireflies[i].orbitAngle) * r * 0.78

            let ax = (goalX - cursorFireflies[i].x) * stiffness - cursorFireflies[i].vx * damping
            let ay = (goalY - cursorFireflies[i].y) * stiffness - cursorFireflies[i].vy * damping
            cursorFireflies[i].vx += ax * dt
            cursorFireflies[i].vy += ay * dt
            cursorFireflies[i].x += cursorFireflies[i].vx * dt
            cursorFireflies[i].y += cursorFireflies[i].vy * dt
        }
    }

    private func spawnCursorParticle(
        style: DesktopCursorEffectStyle,
        mouse: CGPoint,
        velocity: CGVector,
        speed: CGFloat,
        sizeScale: CGFloat
    ) {
        let jitterX = CGFloat.random(in: -10...10)
        let jitterY = CGFloat.random(in: -10...10)
        let pos = CGPoint(x: mouse.x + jitterX, y: mouse.y + jitterY)
        let trailVx = max(-180, min(180, -velocity.dx * 0.14))
        let trailVy = max(-180, min(180, -velocity.dy * 0.14))

        switch style {
        case .snow:
            let isCrystal = Int.random(in: 0...2) == 0
            particles.append(
                DesktopParticle(
                    x: pos.x,
                    y: pos.y,
                    vx: trailVx + CGFloat.random(in: -38...38),
                    vy: trailVy + CGFloat.random(in: -22...28),
                    depth: CGFloat.random(in: 0.7...1.0),
                    size: CGFloat.random(in: 2.6...5.4) * sizeScale,
                    rotation: CGFloat.random(in: 0...(2 * .pi)),
                    angularVelocity: CGFloat.random(in: -2.8...2.8),
                    phase: CGFloat.random(in: 0...(2 * .pi)),
                    life: 0,
                    maxLife: CGFloat.random(in: 0.55...1.15),
                    r: 0.88,
                    g: 0.96,
                    b: 1.0,
                    alpha: 0.92,
                    kind: isCrystal ? .flake : .cursorParticle,
                    secondaryHint: isCrystal ? 1 : 0 // 0 = ice sparkle
                )
            )

        case .rain:
            if Int.random(in: 0...4) == 0 && ripples.count < 42 {
                ripples.append(
                    RippleEffect(
                        x: pos.x,
                        y: pos.y,
                        radius: 2.0,
                        maxRadius: CGFloat.random(in: 12...20),
                        alpha: 0.55,
                        r: 0.72,
                        g: 0.88,
                        b: 1.0
                    )
                )
            }
            particles.append(
                DesktopParticle(
                    x: pos.x,
                    y: pos.y,
                    vx: trailVx + CGFloat.random(in: -50...50),
                    vy: trailVy + CGFloat.random(in: -60...40),
                    depth: 0.95,
                    size: CGFloat.random(in: 2.0...3.6) * sizeScale,
                    life: 0,
                    maxLife: CGFloat.random(in: 0.35...0.75),
                    r: 0.70,
                    g: 0.88,
                    b: 1.0,
                    alpha: 0.82,
                    kind: .splash,
                    secondaryHint: 0
                )
            )

        case .storm:
            let isElectricSpark = speed > 320 && Int.random(in: 0...2) == 0
            if !isElectricSpark && Int.random(in: 0...5) == 0 && ripples.count < 42 {
                ripples.append(
                    RippleEffect(
                        x: pos.x,
                        y: pos.y,
                        radius: 2.0,
                        maxRadius: CGFloat.random(in: 14...24),
                        alpha: 0.58,
                        r: 0.62,
                        g: 0.86,
                        b: 1.0
                    )
                )
            }
            particles.append(
                DesktopParticle(
                    x: pos.x,
                    y: pos.y,
                    vx: trailVx + CGFloat.random(in: -85...85),
                    vy: trailVy + CGFloat.random(in: -70...70),
                    depth: 1.0,
                    size: (isElectricSpark ? CGFloat.random(in: 4.0...7.5) : CGFloat.random(in: 2.2...3.8)) * sizeScale,
                    rotation: CGFloat.random(in: 0...(2 * .pi)),
                    life: 0,
                    maxLife: isElectricSpark ? CGFloat.random(in: 0.16...0.34) : CGFloat.random(in: 0.35...0.65),
                    r: isElectricSpark ? 0.52 : 0.68,
                    g: isElectricSpark ? 0.92 : 0.86,
                    b: 1.0,
                    alpha: isElectricSpark ? 0.98 : 0.80,
                    kind: isElectricSpark ? .cursorParticle : .splash,
                    secondaryHint: isElectricSpark ? 2 : 0 // 2 = cyan electric spark
                )
            )

        case .leaves:
            let col = Self.autumnLeafColors.randomElement() ?? (0.94, 0.45, 0.14)
            particles.append(
                DesktopParticle(
                    x: pos.x,
                    y: pos.y,
                    vx: trailVx + CGFloat.random(in: -48...48),
                    vy: trailVy + CGFloat.random(in: -15...45),
                    depth: CGFloat.random(in: 0.75...1.0),
                    size: CGFloat.random(in: 4.5...7.8) * sizeScale,
                    rotation: CGFloat.random(in: 0...(2 * .pi)),
                    angularVelocity: CGFloat.random(in: -4.2...4.2),
                    phase: CGFloat.random(in: 0...(2 * .pi)),
                    life: 0,
                    maxLife: CGFloat.random(in: 0.75...1.45),
                    r: col.0,
                    g: col.1,
                    b: col.2,
                    alpha: 0.92,
                    kind: .leaf,
                    secondaryHint: Int.random(in: 0...1)
                )
            )

        case .petals:
            let col = Self.sakuraPetalColors.randomElement() ?? (1.0, 0.78, 0.86)
            particles.append(
                DesktopParticle(
                    x: pos.x,
                    y: pos.y,
                    vx: trailVx + CGFloat.random(in: -44...44),
                    vy: trailVy + CGFloat.random(in: -10...42),
                    depth: CGFloat.random(in: 0.78...1.0),
                    size: CGFloat.random(in: 4.0...7.0) * sizeScale,
                    rotation: CGFloat.random(in: 0...(2 * .pi)),
                    angularVelocity: CGFloat.random(in: -3.6...3.6),
                    phase: CGFloat.random(in: 0...(2 * .pi)),
                    life: 0,
                    maxLife: CGFloat.random(in: 0.85...1.6),
                    r: col.0,
                    g: col.1,
                    b: col.2,
                    alpha: 0.94,
                    kind: .petal,
                    secondaryHint: 0
                )
            )

        case .fireflies:
            particles.append(
                DesktopParticle(
                    x: pos.x,
                    y: pos.y,
                    vx: trailVx * 0.5 + CGFloat.random(in: -24...24),
                    vy: trailVy * 0.5 + CGFloat.random(in: -18...24),
                    depth: 0.95,
                    size: CGFloat.random(in: 2.2...3.8) * sizeScale,
                    phase: CGFloat.random(in: 0...(2 * .pi)),
                    life: 0,
                    maxLife: CGFloat.random(in: 0.5...0.95),
                    r: 0.88,
                    g: 1.0,
                    b: 0.45,
                    alpha: 0.85,
                    kind: .sparkle,
                    secondaryHint: 0
                )
            )

        case .meteors:
            let goldMix = CGFloat.random(in: 0...1)
            particles.append(
                DesktopParticle(
                    x: pos.x,
                    y: pos.y,
                    vx: trailVx * 0.8 + CGFloat.random(in: -30...30),
                    vy: trailVy * 0.8 + CGFloat.random(in: -30...30),
                    depth: 1.0,
                    size: CGFloat.random(in: 2.2...4.8) * sizeScale,
                    rotation: CGFloat.random(in: 0...(2 * .pi)),
                    life: 0,
                    maxLife: CGFloat.random(in: 0.45...0.95),
                    r: 0.82 + 0.18 * goldMix,
                    g: 0.92 + 0.04 * goldMix,
                    b: 1.0 - 0.25 * goldMix,
                    alpha: 0.95,
                    kind: .cursorParticle,
                    secondaryHint: 1 // 1 = comet stardust
                )
            )

        case .mist:
            particles.append(
                DesktopParticle(
                    x: pos.x,
                    y: pos.y,
                    vx: trailVx * 0.45 + CGFloat.random(in: -18...18),
                    vy: trailVy * 0.45 + CGFloat.random(in: 4...22),
                    depth: 0.8,
                    size: CGFloat.random(in: 14...28) * sizeScale,
                    life: 0,
                    maxLife: CGFloat.random(in: 0.75...1.35),
                    r: 0.92,
                    g: 0.95,
                    b: 1.0,
                    alpha: 0.26,
                    kind: .cursorParticle,
                    secondaryHint: 3 // 3 = soft vapor wisp
                )
            )

        case .confetti:
            let col = Self.confettiColors.randomElement() ?? (1.0, 0.4, 0.6)
            let isStar = Int.random(in: 0...3) == 0
            particles.append(
                DesktopParticle(
                    x: pos.x,
                    y: pos.y,
                    vx: trailVx + CGFloat.random(in: -95...95),
                    vy: trailVy + CGFloat.random(in: 25...120),
                    depth: 1.0,
                    size: CGFloat.random(in: 3.8...6.8) * sizeScale,
                    rotation: CGFloat.random(in: 0...(2 * .pi)),
                    angularVelocity: CGFloat.random(in: -7.0...7.0),
                    phase: CGFloat.random(in: 0...(2 * .pi)),
                    life: 0,
                    maxLife: CGFloat.random(in: 0.65...1.25),
                    r: col.0,
                    g: col.1,
                    b: col.2,
                    alpha: 0.95,
                    kind: isStar ? .sparkle : .confetti,
                    secondaryHint: 0
                )
            )

        case .digitalRain:
            let glyph = Self.matrixGlyphs.randomElement() ?? "1"
            particles.append(
                DesktopParticle(
                    x: pos.x,
                    y: pos.y,
                    vx: CGFloat.random(in: -14...14),
                    vy: CGFloat.random(in: -95 ... -35),
                    depth: 1.0,
                    size: CGFloat.random(in: 10...13) * sizeScale,
                    life: 0,
                    maxLife: CGFloat.random(in: 0.45...0.85),
                    r: 0.16,
                    g: 1.0,
                    b: 0.48,
                    alpha: 0.92,
                    kind: .matrixGlyph,
                    glyph: glyph,
                    secondaryHint: Int.random(in: 0...3) == 0 ? 1 : 0
                )
            )

        case .aurora:
            let palette: [(CGFloat, CGFloat, CGFloat)] = [
                (0.20, 0.96, 0.64),
                (0.22, 0.88, 0.98),
                (0.68, 0.42, 0.98)
            ]
            let col = palette.randomElement() ?? (0.2, 0.95, 0.7)
            particles.append(
                DesktopParticle(
                    x: pos.x,
                    y: pos.y,
                    vx: trailVx * 0.55 + CGFloat.random(in: -26...26),
                    vy: trailVy * 0.55 + CGFloat.random(in: 6...34),
                    depth: 1.0,
                    size: CGFloat.random(in: 2.8...5.5) * sizeScale,
                    phase: CGFloat.random(in: 0...(2 * .pi)),
                    life: 0,
                    maxLife: CGFloat.random(in: 0.65...1.25),
                    r: col.0,
                    g: col.1,
                    b: col.2,
                    alpha: 0.88,
                    kind: .cursorParticle,
                    secondaryHint: 4
                )
            )

        case .formula1Sparks:
            let isFlame = Int.random(in: 0...3) == 0
            particles.append(
                DesktopParticle(
                    x: pos.x,
                    y: pos.y,
                    vx: trailVx * 1.1 + CGFloat.random(in: -75...75),
                    vy: trailVy * 1.1 + CGFloat.random(in: -35...65),
                    depth: 1.0,
                    size: (isFlame ? CGFloat.random(in: 3.6...6.4) : CGFloat.random(in: 2.2...4.4)) * sizeScale,
                    rotation: CGFloat.random(in: 0...(2 * .pi)),
                    phase: CGFloat.random(in: 0...(2 * .pi)),
                    life: 0,
                    maxLife: CGFloat.random(in: 0.22...0.52),
                    r: isFlame ? 1.0 : 1.0,
                    g: isFlame ? 0.42 : 0.84,
                    b: isFlame ? 0.12 : 0.28,
                    alpha: 0.98,
                    kind: isFlame ? .cursorParticle : .sparkle,
                    secondaryHint: isFlame ? 1 : 0
                )
            )

        case .starlight, .followWeather:
            particles.append(
                DesktopParticle(
                    x: pos.x,
                    y: pos.y,
                    vx: trailVx * 0.4 + CGFloat.random(in: -22...22),
                    vy: trailVy * 0.4 + CGFloat.random(in: -14...24),
                    depth: 1.0,
                    size: CGFloat.random(in: 2.0...4.2) * sizeScale,
                    phase: CGFloat.random(in: 0...(2 * .pi)),
                    life: 0,
                    maxLife: CGFloat.random(in: 0.45...0.85),
                    r: 1.0,
                    g: 0.96,
                    b: 0.82,
                    alpha: 0.82,
                    kind: .sparkle,
                    secondaryHint: 0
                )
            )
        }
    }

    // MARK: - Snowplough Vehicle Simulation

    private func stepSnowplough(dt: CGFloat, prefs: DesktopAnimationsPreferences) {
        guard var plough = snowplough, plough.isActive else { return }

        plough.x += plough.speed * dt
        plough.y = bottomOffset
        plough.wheelPhase += plough.speed * dt * 0.16
        plough.beaconPhase += dt * 7.5

        // Plow blade tip sits ~44 pt ahead of vehicle center
        let bladeX = plough.x + 44
        let startIdx = max(0, bottomDrift.bucketIndex(forX: plough.x - 10))
        let endIdx = min(bottomDrift.heights.count - 1, bottomDrift.bucketIndex(forX: bladeX + 8))

        var carvedTotal: CGFloat = 0
        if startIdx <= endIdx {
            for idx in startIdx...endIdx {
                let h = bottomDrift.heights[idx]
                if h > 0.2 {
                    carvedTotal += h
                    bottomDrift.heights[idx] = 0
                }
            }
        }

        // Throw a joyous spray fountain of snow/leaves/petals from the plow blade!
        plough.sprayAccumulator += dt * (carvedTotal > 0.5 ? (36.0 + min(50.0, carvedTotal * 1.4)) : 12.0)
        let style = bottomDrift.colorStyle
        while plough.sprayAccumulator >= 1.0 {
            plough.sprayAccumulator -= 1.0
            if particles.count < 580 {
                spawnLiftedDriftParticle(
                    at: CGPoint(
                        x: bladeX + CGFloat.random(in: -4...6),
                        y: plough.y + CGFloat.random(in: 6...16)
                    ),
                    style: style,
                    velocity: CGVector(
                        dx: plough.speed * CGFloat.random(in: 0.45...1.05) + CGFloat.random(in: 20...90),
                        dy: CGFloat.random(in: 120...285)
                    ),
                    sizeScale: CGFloat.random(in: 0.65...1.25)
                )
            }
        }

        if plough.x > bounds.width + 120 {
            snowplough = nil
        } else {
            snowplough = plough
        }
    }

    // MARK: - Formula 1 Race Cars Simulation

    /// Returns windows whose top edges are actually visible (not hidden behind frontmost windows),
    /// ordered front-to-back so F1 cars always launch visibly on real foreground/exposed windows.
    private func visibleEligibleWindowsForF1(in windows: [TrackedDesktopWindow]) -> [TrackedDesktopWindow] {
        var result: [TrackedDesktopWindow] = []
        for (idx, win) in windows.enumerated() {
            let frame = win.frameInScreenLocal
            guard frame.width >= 220,
                  win.topY < bounds.height - 42,
                  win.topY > bottomOffset + 55 else { continue }

            // Sample 5 points along this window's top edge; require at least 2 unoccluded points
            var visibleSamples = 0
            for s in 0..<5 {
                let u = 0.15 + CGFloat(s) * 0.175
                let pt = CGPoint(x: frame.minX + frame.width * u, y: win.topY + 4)
                var occluded = false
                if idx > 0 {
                    for frontIdx in 0..<idx {
                        if windows[frontIdx].frameInScreenLocal.contains(pt) {
                            occluded = true
                            break
                        }
                    }
                }
                if !occluded {
                    visibleSamples += 1
                }
            }
            if visibleSamples >= 2 {
                result.append(win)
                if result.count >= 4 { break }
            }
        }
        return result
    }

    private func stepFormula1Cars(
        dt: CGFloat,
        windows: [TrackedDesktopWindow],
        mouseLocation: CGPoint?,
        prefs: DesktopAnimationsPreferences
    ) {
        let hasActiveBurst = formula1Cars.contains(where: { $0.isBurstCar })
        guard prefs.isFormula1Enabled || hasActiveBurst else {
            if !formula1Cars.isEmpty {
                formula1Cars.removeAll(keepingCapacity: true)
            }
            return
        }

        let speedScale = CGFloat(prefs.formula1SpeedScale)
        let eligibleWindows = visibleEligibleWindowsForF1(in: windows)
        let targetCount = prefs.isFormula1Enabled ? prefs.formula1CarCount : 0
        let nonBurstCount = formula1Cars.filter { !$0.isBurstCar }.count

        // Spawn steady-state F1 cars up to `prefs.formula1CarCount`
        if prefs.isFormula1Enabled && nonBurstCount < targetCount {
            formula1SpawnTimer -= dt
            if formula1SpawnTimer <= 0 {
                formula1SpawnTimer = max(0.35, 1.4 / max(0.4, speedScale))
                let canWindow = prefs.formula1CarsOnWindows && !eligibleWindows.isEmpty
                let canBottom = prefs.formula1CarsAtBottom
                if canWindow || canBottom {
                    let chooseWindow = canWindow && (!canBottom || Int.random(in: 0...2) != 0)
                    let livery = Formula1Livery.allCases.randomElement() ?? .ferrari
                    let facingRight = Bool.random()

                    if chooseWindow, let win = eligibleWindows.randomElement() {
                        let frame = win.frameInScreenLocal
                        let baseSpeed = CGFloat.random(in: 360...560) * speedScale
                        // Spawn right at the window's entry edge so it immediately appears driving across the top!
                        let startX = facingRight ? (frame.minX + 8) : (frame.maxX - 8)
                        formula1Cars.append(
                            Formula1CarState(
                                x: startX,
                                y: win.topY,
                                vx: facingRight ? baseSpeed : -baseSpeed,
                                facingRight: facingRight,
                                livery: livery,
                                isOnWindow: true,
                                targetWindowID: win.id,
                                laneIndex: 0,
                                drsOpen: Int.random(in: 0...2) == 0,
                                scale: CGFloat.random(in: 0.84...0.98)
                            )
                        )
                    } else if canBottom {
                        let lane = Int.random(in: 0...1)
                        let baseSpeed = CGFloat.random(in: 440...720) * speedScale
                        let startX = facingRight ? -65 : (bounds.width + 65)
                        formula1Cars.append(
                            Formula1CarState(
                                x: startX,
                                y: bottomOffset + CGFloat(lane) * 9.0,
                                vx: facingRight ? baseSpeed : -baseSpeed,
                                facingRight: facingRight,
                                livery: livery,
                                isOnWindow: false,
                                targetWindowID: 0,
                                laneIndex: lane,
                                drsOpen: Int.random(in: 0...1) == 0,
                                scale: CGFloat.random(in: 0.88...1.04)
                            )
                        )
                    }
                }
            }
        }

        // Update each active F1 car
        var windowLookup: [CGWindowID: TrackedDesktopWindow] = [:]
        var windowIndexLookup: [CGWindowID: Int] = [:]
        windowLookup.reserveCapacity(windows.count)
        windowIndexLookup.reserveCapacity(windows.count)
        for (wIdx, win) in windows.enumerated() {
            windowLookup[win.id] = win
            windowIndexLookup[win.id] = wIdx
        }

        var idx = 0
        while idx < formula1Cars.count {
            var car = formula1Cars[idx]

            // Trim steady-state cars if user disabled that track type or lowered count
            if !car.isBurstCar && !prefs.isFormula1Enabled {
                formula1Cars.remove(at: idx)
                continue
            }

            if car.boostTimer > 0 {
                car.boostTimer = max(0, car.boostTimer - dt)
                if car.boostTimer <= 0 {
                    car.drsOpen = false
                }
            }

            // Mouse cursor proximity triggers DRS turbo boost!
            if let mouse = mouseLocation {
                let dist = hypot(mouse.x - car.x, mouse.y - (car.y + 8))
                if dist < 85 && car.boostTimer < 0.25 {
                    car.boostTimer = 1.1
                    car.drsOpen = true
                }
            }

            let boostMult: CGFloat = car.boostTimer > 0 ? 1.38 : 1.0
            let prevX = car.x
            let stepDx = car.vx * boostMult * dt
            car.x += stepDx
            car.distanceDriven += abs(stepDx)
            car.wheelPhase += abs(stepDx) * 0.22

            var crashed = false

            if car.isAirborne {
                car.airTime += dt
                car.vy -= 620.0 * dt
                let prevY = car.y
                car.y += car.vy * dt

                // 1. Falling onto ANOTHER visible window's top edge -> break apart & explode!
                if car.vy < -55 && car.airTime > 0.08, let hitWin = hitTestVisibleWindowTop(
                    x: car.x,
                    prevY: prevY,
                    newY: car.y,
                    windows: windows,
                    ignoreWindowID: car.targetWindowID
                ) {
                    triggerFormula1CrashExplosion(
                        car: car,
                        impactPoint: CGPoint(x: car.x, y: hitWin.topY + 4),
                        impactWindowID: hitWin.id,
                        normalX: 0,
                        normalY: 1.0
                    )
                    crashed = true
                }

                // 2. While falling, only collide with the SIDE edge of a window STRICTLY IN FRONT of launch window
                //    (never against huge background windows behind the car!)
                if !crashed && car.airTime > 0.12 && car.x > 14 && car.x < bounds.width - 14 {
                    let originZ = windowIndexLookup[car.targetWindowID] ?? windows.count
                    let noseOffset: CGFloat = (car.facingRight ? 20 : -20) * car.scale
                    let prevNosePt = CGPoint(x: prevX + noseOffset, y: prevY + 6)
                    let nosePt = CGPoint(x: car.x + noseOffset, y: car.y + 6)
                    if originZ > 0 {
                        for frontIdx in 0..<originZ {
                            let frontWin = windows[frontIdx]
                            let fFrame = frontWin.frameInScreenLocal
                            // Must actually cross from outside the front window's side edge into it
                            if !fFrame.contains(prevNosePt) && fFrame.contains(nosePt) {
                                let normalX: CGFloat = car.facingRight ? -1.0 : 1.0
                                triggerFormula1CrashExplosion(
                                    car: car,
                                    impactPoint: nosePt,
                                    impactWindowID: frontWin.id,
                                    normalX: normalX,
                                    normalY: 0.35
                                )
                                crashed = true
                                break
                            }
                        }
                    }
                }

                // 3. Missed all other windows -> land cleanly on the bottom screen track and keep racing!
                if !crashed {
                    let floorY = bottomOffset + CGFloat(car.laneIndex) * 9.0
                    if car.y <= floorY {
                        car.y = floorY
                        car.vy = 0
                        car.isAirborne = false
                        car.isOnWindow = false
                        car.targetWindowID = 0
                        car.airTime = 0
                        if prefs.formula1ShowSparks {
                            spawnF1TitaniumSparks(at: CGPoint(x: car.x, y: car.y + 2), vx: car.vx, count: 8)
                        }
                    }
                }
            } else if car.isOnWindow {
                if let win = windowLookup[car.targetWindowID] {
                    car.x += win.deltaX
                    car.y = win.topY
                    let frame = win.frameInScreenLocal
                    let originIdx = windowIndexLookup[win.id] ?? 0

                    // Only collide with a window STRICTLY IN FRONT of `win` (`frontIdx < originIdx`) whose vertical
                    // wall rises above `win.topY` and that the car visibly drives into from outside!
                    if originIdx > 0 && car.distanceDriven > 45 {
                        let noseOffset: CGFloat = (car.facingRight ? 24 : -24) * car.scale
                        let prevNosePt = CGPoint(x: prevX + noseOffset, y: car.y + 8)
                        let nosePt = CGPoint(x: car.x + noseOffset, y: car.y + 8)
                        for frontIdx in 0..<originIdx {
                            let frontWin = windows[frontIdx]
                            let fFrame = frontWin.frameInScreenLocal
                            guard fFrame.maxY > car.y + 14 && fFrame.minY < car.y + 10 else { continue }
                            if !fFrame.contains(prevNosePt) && fFrame.contains(nosePt) {
                                let normalX: CGFloat = car.facingRight ? -1.0 : 1.0
                                triggerFormula1CrashExplosion(
                                    car: car,
                                    impactPoint: nosePt,
                                    impactWindowID: frontWin.id,
                                    normalX: normalX,
                                    normalY: 0.45
                                )
                                crashed = true
                                break
                            }
                        }
                    }

                    if !crashed {
                        // Rooster-tail spray if driving through accumulated snow on this window!
                        if var drift = windowDrifts[win.id], drift.hasVisibleDrift {
                            let bIdx = drift.bucketIndex(forX: car.x)
                            let h = drift.heights[bIdx]
                            if h > 1.2 {
                                let carve = min(h, 2.2)
                                drift.heights[bIdx] = max(0, h - carve)
                                windowDrifts[win.id] = drift
                                if particles.count < 600 && Int.random(in: 0...1) == 0 {
                                    spawnLiftedDriftParticle(
                                        at: CGPoint(x: car.x, y: win.topY + 4),
                                        style: drift.colorStyle,
                                        velocity: CGVector(
                                            dx: -car.vx * 0.22 + CGFloat.random(in: -35...35),
                                            dy: CGFloat.random(in: 55...140)
                                        ),
                                        sizeScale: 0.85,
                                        ignoreWindowID: win.id,
                                        ignoreWindowTimer: 0.25
                                    )
                                }
                            }
                        }

                        // Launch off edge of window into a visible airborne jump!
                        let passedRight = car.facingRight && car.x > frame.maxX + 6
                        let passedLeft = !car.facingRight && car.x < frame.minX - 6
                        if passedRight || passedLeft {
                            car.isAirborne = true
                            car.vy = 78.0
                            car.airTime = 0
                        }
                    }
                } else {
                    // Window closed or vanished -> fall cleanly
                    car.isAirborne = true
                    car.vy = 24.0
                    car.airTime = 0
                }
            } else {
                // Bottom track
                car.y = bottomOffset + CGFloat(car.laneIndex) * 9.0
            }

            if crashed {
                formula1Cars.remove(at: idx)
                continue
            }

            // Titanium sparks trailing behind rear diffuser
            if prefs.formula1ShowSparks && !car.isAirborne {
                let sparkRate: CGFloat = (car.boostTimer > 0) ? 28.0 : 8.0
                car.sparkAccumulator += dt * sparkRate
                while car.sparkAccumulator >= 1.0 {
                    car.sparkAccumulator -= 1.0
                    if particles.count < 620 {
                        let rearOffset: CGFloat = car.facingRight ? -24 * car.scale : 24 * car.scale
                        spawnF1TitaniumSparks(
                            at: CGPoint(x: car.x + rearOffset, y: car.y + 2.5),
                            vx: car.vx * boostMult,
                            count: 1
                        )
                    }
                }
            }

            // Despawn once car exits off screen
            let offRight = car.facingRight && car.x > bounds.width + 110
            let offLeft = !car.facingRight && car.x < -110
            if offRight || offLeft {
                formula1Cars.remove(at: idx)
            } else {
                formula1Cars[idx] = car
                idx += 1
            }
        }
    }

    private func spawnF1TitaniumSparks(at point: CGPoint, vx: CGFloat, count: Int) {
        let dirBack: CGFloat = vx >= 0 ? -1.0 : 1.0
        for _ in 0..<count where particles.count < 640 {
            let hot = Bool.random()
            particles.append(
                DesktopParticle(
                    x: point.x + CGFloat.random(in: -3...3),
                    y: point.y + CGFloat.random(in: 0...3),
                    vx: dirBack * CGFloat.random(in: 75...195) + vx * 0.12,
                    vy: CGFloat.random(in: 18...78),
                    depth: 1.0,
                    size: CGFloat.random(in: 1.8...3.6),
                    life: 0,
                    maxLife: CGFloat.random(in: 0.16...0.38),
                    r: 1.0,
                    g: hot ? 0.84 : 0.48,
                    b: hot ? 0.24 : 0.12,
                    alpha: 0.96,
                    kind: .sparkle,
                    secondaryHint: 0
                )
            )
        }
    }

    private func triggerFormula1CrashExplosion(
        car: Formula1CarState,
        impactPoint: CGPoint,
        impactWindowID: CGWindowID,
        normalX: CGFloat,
        normalY: CGFloat
    ) {
        // 1. Multi-layered fiery explosion fireball
        formula1Explosions.append(
            Formula1Explosion(
                x: impactPoint.x,
                y: impactPoint.y + 4,
                maxRadius: CGFloat.random(in: 52...70) * car.scale,
                age: 0,
                maxLife: 0.85
            )
        )
        if formula1Explosions.count > 10 {
            formula1Explosions.removeFirst(formula1Explosions.count - 10)
        }

        // 2. Fiery expanding shockwave ripples
        if ripples.count < 54 {
            ripples.append(
                RippleEffect(
                    x: impactPoint.x,
                    y: impactPoint.y + 4,
                    radius: 5.0,
                    maxRadius: 86.0 * car.scale,
                    alpha: 0.90,
                    r: 1.0,
                    g: 0.52,
                    b: 0.14
                )
            )
            ripples.append(
                RippleEffect(
                    x: impactPoint.x,
                    y: impactPoint.y + 4,
                    radius: 3.0,
                    maxRadius: 52.0 * car.scale,
                    alpha: 0.82,
                    r: 1.0,
                    g: 0.92,
                    b: 0.48
                )
            )
        }

        // 3. Break the F1 car into flying spinning parts (2 wheels, wings, nosecone, sidepod, carbon shards)
        let piecesToSpawn: [Formula1DebrisKind] = [
            .wheel, .wheel, .frontWing, .rearWing, .nosecone, .sidepod, .carbonShard, .carbonShard, .carbonShard
        ]
        for kind in piecesToSpawn where formula1Debris.count < 64 {
            let bounceVx = normalX * CGFloat.random(in: 95...260) + CGFloat.random(in: -185...185) + car.vx * 0.14
            let bounceVy = max(65, normalY * CGFloat.random(in: 140...290) + CGFloat.random(in: 85...260))
            formula1Debris.append(
                Formula1DebrisPiece(
                    x: impactPoint.x + CGFloat.random(in: -14...14),
                    y: impactPoint.y + CGFloat.random(in: 0...10),
                    vx: bounceVx,
                    vy: bounceVy,
                    rotation: CGFloat.random(in: 0...(2 * .pi)),
                    angularVelocity: CGFloat.random(in: -13.0...13.0),
                    scale: car.scale,
                    livery: car.livery,
                    kind: kind,
                    age: 0,
                    maxLife: kind == .wheel ? CGFloat.random(in: 2.6...3.6) : CGFloat.random(in: 1.8...2.9)
                )
            )
        }

        // 4. Spray fiery embers, titanium sparks & dark billowing smoke puffs
        for _ in 0..<24 where particles.count < 660 {
            let angle = CGFloat.random(in: 0...(2 * .pi))
            let spd = CGFloat.random(in: 85...340)
            let bright = Bool.random()
            particles.append(
                DesktopParticle(
                    x: impactPoint.x + CGFloat.random(in: -8...8),
                    y: impactPoint.y + CGFloat.random(in: -2...10),
                    vx: cos(angle) * spd + normalX * 70,
                    vy: sin(angle) * spd + 75,
                    depth: 1.0,
                    size: CGFloat.random(in: 2.4...5.6),
                    phase: CGFloat.random(in: 0...(2 * .pi)),
                    life: 0,
                    maxLife: CGFloat.random(in: 0.30...0.88),
                    r: 1.0,
                    g: bright ? 0.86 : 0.36,
                    b: bright ? 0.28 : 0.08,
                    alpha: 0.98,
                    kind: .sparkle,
                    secondaryHint: 0
                )
            )
        }

        for _ in 0..<6 where particles.count < 660 {
            let dark = Bool.random()
            particles.append(
                DesktopParticle(
                    x: impactPoint.x + CGFloat.random(in: -14...14),
                    y: impactPoint.y + CGFloat.random(in: 2...14),
                    vx: currentWind * 30 + CGFloat.random(in: -38...38),
                    vy: CGFloat.random(in: 35...95),
                    depth: 0.95,
                    size: CGFloat.random(in: 12...24),
                    life: 0,
                    maxLife: CGFloat.random(in: 0.95...1.85),
                    r: dark ? 0.18 : 0.36,
                    g: dark ? 0.18 : 0.26,
                    b: dark ? 0.20 : 0.22,
                    alpha: 0.58,
                    kind: .smoke,
                    secondaryHint: 0
                )
            )
        }

        // 5. Blast nearby accumulated snow/leaves off the struck window if present
        if var drift = windowDrifts[impactWindowID], drift.hasVisibleDrift {
            let startIdx = max(0, drift.bucketIndex(forX: impactPoint.x - 56))
            let endIdx = min(drift.heights.count - 1, drift.bucketIndex(forX: impactPoint.x + 56))
            if startIdx <= endIdx {
                for bIdx in startIdx...endIdx {
                    let h = drift.heights[bIdx]
                    if h > 0.6 {
                        drift.heights[bIdx] = h * 0.25
                        if particles.count < 660 && bIdx % 2 == 0 {
                            spawnLiftedDriftParticle(
                                at: CGPoint(x: drift.xPosition(forBucket: bIdx), y: drift.baseY + h * 0.5),
                                style: drift.colorStyle,
                                velocity: CGVector(dx: CGFloat.random(in: -160...160), dy: CGFloat.random(in: 95...240)),
                                ignoreWindowID: impactWindowID,
                                ignoreWindowTimer: 0.45,
                                includeSnowSpray: true
                            )
                        }
                    }
                }
                windowDrifts[impactWindowID] = drift
            }
        }
    }

    private func stepFormula1DebrisAndExplosions(dt: CGFloat, windows: [TrackedDesktopWindow]) {
        // Advance fireball explosions
        var eIdx = 0
        while eIdx < formula1Explosions.count {
            formula1Explosions[eIdx].age += dt
            if formula1Explosions[eIdx].age >= formula1Explosions[eIdx].maxLife {
                formula1Explosions.remove(at: eIdx)
            } else {
                eIdx += 1
            }
        }

        // Advance flying & bouncing F1 car debris
        var dIdx = 0
        while dIdx < formula1Debris.count {
            var d = formula1Debris[dIdx]
            d.age += dt
            if d.age >= d.maxLife {
                formula1Debris.remove(at: dIdx)
                continue
            }

            let prevY = d.y
            d.vy -= 680.0 * dt
            d.vx *= (1.0 - 0.35 * dt)
            d.x += d.vx * dt
            d.y += d.vy * dt
            d.rotation += d.angularVelocity * dt

            // Bounce wheels & parts realistically off visible window tops
            if d.vy < -40, let win = hitTestVisibleWindowTop(x: d.x, prevY: prevY, newY: d.y, windows: windows) {
                d.y = win.topY + 2
                let bounceRestitution: CGFloat = (d.kind == .wheel) ? 0.56 : 0.34
                d.vy = -d.vy * bounceRestitution
                d.vx *= 0.74
                d.angularVelocity *= 0.72
            }

            // Bounce off screen floor
            let floorY = bottomOffset + (d.kind == .wheel ? 5.5 : 2.5)
            if d.y <= floorY {
                d.y = floorY
                if abs(d.vy) > 55 {
                    let bounceRestitution: CGFloat = (d.kind == .wheel) ? 0.55 : 0.32
                    d.vy = -d.vy * bounceRestitution
                    d.vx *= 0.76
                    d.angularVelocity *= 0.75
                } else {
                    d.vy = 0
                    d.vx *= (1.0 - 3.5 * dt)
                    d.angularVelocity *= (1.0 - 4.0 * dt)
                }
            }

            // Occasional tiny smoke wisp off hot tumbling parts right after explosion
            if d.age < 0.9 && (d.kind == .sidepod || d.kind == .nosecone) && frameCounter % 5 == 0 && particles.count < 640 {
                particles.append(
                    DesktopParticle(
                        x: d.x,
                        y: d.y,
                        vx: currentWind * 18 + CGFloat.random(in: -10...10),
                        vy: CGFloat.random(in: 18...42),
                        depth: 0.95,
                        size: CGFloat.random(in: 5...9),
                        life: 0,
                        maxLife: CGFloat.random(in: 0.45...0.85),
                        r: 0.28,
                        g: 0.26,
                        b: 0.26,
                        alpha: 0.38,
                        kind: .smoke,
                        secondaryHint: 0
                    )
                )
            }

            formula1Debris[dIdx] = d
            dIdx += 1
        }
    }

    // MARK: - Animated Desktop Toys (All Interactive with Mouse + Cargo Ship Containers)

    private func stepDesktopToys(
        dt: CGFloat,
        mouseLocation: CGPoint?,
        mouseVelocity: CGVector,
        prefs: DesktopAnimationsPreferences,
        allowDesktopToys: Bool,
        isRightMouseDown: Bool
    ) {
        guard allowDesktopToys, prefs.desktopToysEnabled, !prefs.enabledToys.isEmpty else {
            if !toyStates.isEmpty {
                toyStates.removeAll(keepingCapacity: true)
            }
            if !foxPawprints.isEmpty {
                foxPawprints.removeAll(keepingCapacity: true)
            }
            if !cargoContainers.isEmpty {
                cargoContainers.removeAll(keepingCapacity: true)
            }
            if !cargoShards.isEmpty {
                cargoShards.removeAll(keepingCapacity: true)
            }
            cargoRestockTimer = 0
            return
        }
        let enabled = prefs.enabledToys
        // Remove disabled toys
        for kind in Array(toyStates.keys) where !enabled.contains(kind) {
            toyStates.removeValue(forKey: kind)
            if kind == .cargoShip {
                cargoContainers.removeAll(keepingCapacity: true)
                cargoShards.removeAll(keepingCapacity: true)
                cargoRestockTimer = 0
            }
        }

        // Ensure all enabled toys exist and stay properly positioned
        for kind in enabled {
            if toyStates[kind] == nil {
                let initialX = defaultXPosition(for: kind, width: bounds.width)
                toyStates[kind] = DesktopToyRuntimeState(kind: kind, x: initialX, y: bottomOffset)
                if kind == .cargoShip {
                    spawnInitialCargoContainers(shipX: initialX, shipY: bottomOffset)
                }
            }
        }

        let mouseSpeed = hypot(mouseVelocity.dx, mouseVelocity.dy)

        // Right-click & drag any Desktop Toy left/right to reposition it on screen
        if isRightMouseDown, let mouse = mouseLocation {
            if draggedToyKind == nil {
                var bestKind: DesktopAnimationToyKind? = nil
                var bestDist: CGFloat = 76
                for kind in enabled {
                    guard let st = toyStates[kind] else { continue }
                    let hitRadius: CGFloat = (kind == .cargoShip) ? 92 : 62
                    let dx = abs(mouse.x - st.x)
                    if dx < hitRadius && mouse.y >= st.y - 24 && mouse.y <= st.y + 108 && dx < bestDist {
                        bestDist = dx
                        bestKind = kind
                    }
                }
                if let hitKind = bestKind, let hitState = toyStates[hitKind] {
                    draggedToyKind = hitKind
                    toyDragOffsetX = hitState.x - mouse.x
                }
            }

            if let activeKind = draggedToyKind, var activeState = toyStates[activeKind] {
                let prevX = activeState.x
                let clampedX = max(36, min(bounds.width - 36, mouse.x + toyDragOffsetX))
                activeState.x = clampedX
                activeState.interactionEnergy = 0.85
                if activeKind == .fox {
                    if abs(clampedX - prevX) > 0.5 {
                        activeState.facingRight = (clampedX >= prevX)
                    }
                    activeState.vx = 0
                } else if activeKind == .cargoShip {
                    let deltaX = clampedX - prevX
                    for i in cargoContainers.indices {
                        cargoContainers[i].x += deltaX
                    }
                }
                toyStates[activeKind] = activeState
                prefs.setNormalizedXPosition(clampedX / max(1, bounds.width), for: activeKind)
            }
        } else {
            draggedToyKind = nil
        }

        for kind in enabled {
            guard var state = toyStates[kind] else { continue }
            state.animPhase += dt * 3.0
            state.interactionEnergy = max(0, state.interactionEnergy - dt * 1.45)
            state.interactionCooldown = max(0, state.interactionCooldown - dt)

            switch kind {
            case .pineTree:
                let normX = prefs.normalizedXPosition(for: .pineTree) ?? 0.12
                state.x = max(36, min(bounds.width - 36, bounds.width * normX))
                state.y = bottomOffset + min(10, bottomDrift.height(atX: state.x) * 0.35)

                // Mouse brush sways the pine tree & shakes off snow + golden sparkles
                if let mouse = mouseLocation {
                    let dist = hypot(mouse.x - state.x, mouse.y - (state.y + 34))
                    if dist < 64 && mouseSpeed > 42 {
                        let pushDir: CGFloat = mouseVelocity.dx >= 0 ? 1.0 : -1.0
                        let impulse = min(3.4, (mouseSpeed / 240.0) * (1.0 - dist / 64.0) * 4.2)
                        state.wobbleVelocity += pushDir * impulse * dt * 26.0
                        state.interactionEnergy = min(1.0, state.interactionEnergy + 0.55)

                        if state.interactionCooldown <= 0 && particles.count < 600 {
                            state.interactionCooldown = 0.16
                            for _ in 0..<3 {
                                let isSparkle = Bool.random()
                                particles.append(
                                    DesktopParticle(
                                        x: state.x + CGFloat.random(in: -22...22),
                                        y: state.y + CGFloat.random(in: 18...60),
                                        vx: mouseVelocity.dx * 0.20 + CGFloat.random(in: -48...48),
                                        vy: CGFloat.random(in: 24...88),
                                        depth: 0.95,
                                        size: isSparkle ? CGFloat.random(in: 2.2...3.8) : CGFloat.random(in: 2.6...4.4),
                                        phase: CGFloat.random(in: 0...(2 * .pi)),
                                        life: 0,
                                        maxLife: CGFloat.random(in: 0.75...1.65),
                                        r: 1.0,
                                        g: isSparkle ? 0.88 : 1.0,
                                        b: isSparkle ? 0.32 : 1.0,
                                        alpha: 0.92,
                                        kind: isSparkle ? .sparkle : .flake,
                                        secondaryHint: 0
                                    )
                                )
                            }
                        }
                    }
                }
                let treeTargetAngle = currentWind * 0.10 + sin(elapsedTime * 1.3) * 0.025
                let treeAccel = -30.0 * (state.wobbleAngle - treeTargetAngle) - 4.0 * state.wobbleVelocity
                state.wobbleVelocity += treeAccel * dt
                state.wobbleAngle = max(-0.34, min(0.34, state.wobbleAngle + state.wobbleVelocity * dt))

            case .lantern:
                let normX = prefs.normalizedXPosition(for: .lantern) ?? 0.24
                state.x = max(36, min(bounds.width - 36, bounds.width * normX))
                state.y = bottomOffset + min(10, bottomDrift.height(atX: state.x) * 0.35)

                // Hanging lantern swings like a real pendulum and releases golden sparks when brushed!
                if let mouse = mouseLocation {
                    let lampX = state.x + 11
                    let lampY = state.y + 34
                    let dist = hypot(mouse.x - lampX, mouse.y - lampY)
                    if dist < 58 && mouseSpeed > 35 {
                        let pushDir: CGFloat = mouseVelocity.dx >= 0 ? -1.0 : 1.0
                        let impulse = min(4.2, (mouseSpeed / 220.0) * (1.0 - dist / 58.0) * 5.0)
                        state.wobbleVelocity += pushDir * impulse * dt * 28.0
                        state.interactionEnergy = 1.0

                        if state.interactionCooldown <= 0 && particles.count < 600 {
                            state.interactionCooldown = 0.18
                            for _ in 0..<3 {
                                particles.append(
                                    DesktopParticle(
                                        x: lampX + CGFloat.random(in: -9...9),
                                        y: lampY + CGFloat.random(in: -6...8),
                                        vx: CGFloat.random(in: -36...36) + mouseVelocity.dx * 0.10,
                                        vy: CGFloat.random(in: 22...68),
                                        depth: 1.0,
                                        size: CGFloat.random(in: 2.2...4.0),
                                        phase: CGFloat.random(in: 0...(2 * .pi)),
                                        life: 0,
                                        maxLife: CGFloat.random(in: 0.65...1.35),
                                        r: 1.0,
                                        g: 0.84,
                                        b: 0.32,
                                        alpha: 0.95,
                                        kind: .sparkle,
                                        secondaryHint: 0
                                    )
                                )
                            }
                        }
                    }
                }
                let lampTarget = sin(elapsedTime * 1.4) * 0.05 + currentWind * 0.12
                let lampAccel = -22.0 * (state.wobbleAngle - lampTarget) - 2.6 * state.wobbleVelocity
                state.wobbleVelocity += lampAccel * dt
                state.wobbleAngle = max(-0.58, min(0.58, state.wobbleAngle + state.wobbleVelocity * dt))

            case .cabin:
                let normX = prefs.normalizedXPosition(for: .cabin) ?? 0.88
                state.x = max(36, min(bounds.width - 36, bounds.width * normX))
                state.y = bottomOffset + min(10, bottomDrift.height(atX: state.x) * 0.35)

                // Hovering or brushing the cabin warms up its glowing windows, gently bounces & puffs extra chimney smoke!
                if let mouse = mouseLocation {
                    let dist = hypot(mouse.x - state.x, mouse.y - (state.y + 28))
                    if dist < 68 {
                        state.interactionEnergy = min(1.0, state.interactionEnergy + dt * 4.5)
                        if mouseSpeed > 65 && state.interactionCooldown <= 0 {
                            state.interactionCooldown = 0.28
                            state.hopVelocity = 68.0
                            let chimneyX = state.x + 22
                            let chimneyY = state.y + 58
                            for _ in 0..<3 where particles.count < 600 {
                                particles.append(
                                    DesktopParticle(
                                        x: chimneyX + CGFloat.random(in: -3...3),
                                        y: chimneyY + CGFloat.random(in: 0...4),
                                        vx: currentWind * 28 + CGFloat.random(in: -14...14),
                                        vy: CGFloat.random(in: 36...64),
                                        depth: 0.92,
                                        size: CGFloat.random(in: 6.5...10.5),
                                        life: 0,
                                        maxLife: CGFloat.random(in: 2.2...3.6),
                                        r: 0.95,
                                        g: 0.94,
                                        b: 0.96,
                                        alpha: 0.54,
                                        kind: .smoke,
                                        secondaryHint: 0
                                    )
                                )
                            }
                            for _ in 0..<2 where particles.count < 600 {
                                particles.append(
                                    DesktopParticle(
                                        x: chimneyX + CGFloat.random(in: -3...3),
                                        y: chimneyY + 2,
                                        vx: currentWind * 30 + CGFloat.random(in: -20...20),
                                        vy: CGFloat.random(in: 45...90),
                                        depth: 1.0,
                                        size: CGFloat.random(in: 2.0...3.4),
                                        phase: CGFloat.random(in: 0...(2 * .pi)),
                                        life: 0,
                                        maxLife: CGFloat.random(in: 0.65...1.25),
                                        r: 1.0,
                                        g: 0.72,
                                        b: 0.24,
                                        alpha: 0.95,
                                        kind: .sparkle,
                                        secondaryHint: 0
                                    )
                                )
                            }
                        }
                    }
                }
                // Subtle cozy bounce spring on cabin
                if state.hopHeight > 0 || state.hopVelocity != 0 {
                    state.hopHeight += state.hopVelocity * dt
                    state.hopVelocity -= 420.0 * dt
                    if state.hopHeight <= 0 {
                        state.hopHeight = 0
                        state.hopVelocity = 0
                    }
                }

                state.smokeAccumulator += dt
                if state.smokeAccumulator >= 0.42 {
                    state.smokeAccumulator = 0
                    if particles.count < 560 {
                        let chimneyX = state.x + 22
                        let chimneyY = state.y + 58 + state.hopHeight
                        particles.append(
                            DesktopParticle(
                                x: chimneyX + CGFloat.random(in: -2...2),
                                y: chimneyY,
                                vx: currentWind * 26 + CGFloat.random(in: -6...8),
                                vy: CGFloat.random(in: 22...36),
                                depth: 0.9,
                                size: CGFloat.random(in: 5.5...8.5),
                                life: 0,
                                maxLife: CGFloat.random(in: 2.6...4.0),
                                r: 0.92,
                                g: 0.93,
                                b: 0.96,
                                alpha: 0.42,
                                kind: .smoke,
                                secondaryHint: 0
                            )
                        )
                    }
                }

            case .snowman:
                let normX = prefs.normalizedXPosition(for: .snowman) ?? 0.75
                state.x = max(36, min(bounds.width - 36, bounds.width * normX))
                state.y = bottomOffset + min(10, bottomDrift.height(atX: state.x) * 0.35)

                // React with playful damped harmonic wobble & snowflake burst when mouse brushes near
                if let mouse = mouseLocation {
                    let dx = mouse.x - state.x
                    let dy = mouse.y - (state.y + 28)
                    let dist = hypot(dx, dy)
                    if dist < 76 && mouseSpeed > 50 {
                        let pushDir: CGFloat = mouseVelocity.dx >= 0 ? 1.0 : -1.0
                        let impulse = min(3.4, (mouseSpeed / 250.0) * (1.0 - dist / 76.0) * 4.2)
                        state.wobbleVelocity += pushDir * impulse * dt * 28.0
                        state.interactionEnergy = min(1.0, state.interactionEnergy + 0.5)

                        if mouseSpeed > 110 && state.interactionCooldown <= 0 && particles.count < 600 {
                            state.interactionCooldown = 0.22
                            for _ in 0..<3 {
                                particles.append(
                                    DesktopParticle(
                                        x: state.x + CGFloat.random(in: -14...14),
                                        y: state.y + CGFloat.random(in: 36...58),
                                        vx: mouseVelocity.dx * 0.22 + CGFloat.random(in: -45...45),
                                        vy: CGFloat.random(in: 30...95),
                                        depth: 0.96,
                                        size: CGFloat.random(in: 2.4...4.2),
                                        phase: CGFloat.random(in: 0...(2 * .pi)),
                                        life: 0,
                                        maxLife: CGFloat.random(in: 0.85...1.6),
                                        r: 1.0,
                                        g: 1.0,
                                        b: 1.0,
                                        alpha: 0.92,
                                        kind: .flake,
                                        secondaryHint: 1
                                    )
                                )
                            }
                        }
                    }
                }
                let springK: CGFloat = 34.0
                let springDamp: CGFloat = 4.2
                let accel = -springK * state.wobbleAngle - springDamp * state.wobbleVelocity
                state.wobbleVelocity += accel * dt
                state.wobbleAngle += state.wobbleVelocity * dt
                state.wobbleAngle = max(-0.42, min(0.42, state.wobbleAngle))

            case .fox:
                let minX = max(55, bounds.width * 0.08)
                let maxX = min(bounds.width - 55, bounds.width * 0.92)
                state.x = max(minX, min(maxX, state.x))

                if let mouse = mouseLocation {
                    let dx = state.x - mouse.x
                    let dy = (state.y + 18 + state.hopHeight) - mouse.y
                    let dist = hypot(dx, dy)
                    if dist < 90 && state.hopHeight <= 0.5 {
                        state.isResting = false
                        state.stateTimer = CGFloat.random(in: 2.5...5.0)
                        state.hopVelocity = 235
                        let runRight = dx >= 0
                        state.facingRight = runRight
                        state.vx = runRight ? 118 : -118
                    }
                }

                if state.hopHeight > 0 || state.hopVelocity != 0 {
                    state.hopHeight += state.hopVelocity * dt
                    state.hopVelocity -= 620 * dt
                    if state.hopHeight <= 0 {
                        state.hopHeight = 0
                        state.hopVelocity = 0
                        state.vx = state.facingRight ? 46 : -46
                    }
                }

                state.stateTimer -= dt
                if state.stateTimer <= 0 && state.hopHeight == 0 {
                    state.isResting.toggle()
                    if state.isResting {
                        state.stateTimer = CGFloat.random(in: 2.6...5.4)
                        state.vx = 0
                    } else {
                        state.stateTimer = CGFloat.random(in: 4.0...8.5)
                        if Int.random(in: 0...2) == 0 {
                            state.facingRight.toggle()
                        }
                        state.vx = state.facingRight ? 46 : -46
                    }
                }

                if !state.isResting {
                    state.x += state.vx * dt
                    if state.x <= minX {
                        state.x = minX
                        state.facingRight = true
                        state.vx = abs(state.vx)
                    } else if state.x >= maxX {
                        state.x = maxX
                        state.facingRight = false
                        state.vx = -abs(state.vx)
                    }
                    if state.hopHeight == 0 {
                        state.pawprintAccumulator += abs(state.vx) * dt
                        if state.pawprintAccumulator >= 22 {
                            state.pawprintAccumulator = 0
                            if foxPawprints.count < 28 {
                                foxPawprints.append(
                                    FoxPawprint(
                                        x: state.x,
                                        y: state.y + 2,
                                        alpha: 0.62,
                                        facingRight: state.facingRight
                                    )
                                )
                            }
                        }
                    }
                }

                state.y = bottomOffset + min(14, bottomDrift.height(atX: state.x) * 0.45)

            case .cargoShip:
                let normX = prefs.normalizedXPosition(for: .cargoShip) ?? 0.54
                let homeX = max(36, min(bounds.width - 36, bounds.width * normX))
                // Gentle ocean tide sway & vertical heave
                state.x = (draggedToyKind == .cargoShip) ? homeX : (homeX + sin(elapsedTime * 0.55) * 14.0)
                state.y = bottomOffset + 2.0 + sin(elapsedTime * 2.1) * 1.8

                // Hull rocking when mouse brushes near the ship
                if let mouse = mouseLocation {
                    let dx = mouse.x - state.x
                    let dy = mouse.y - (state.y + 18)
                    if abs(dx) < 88 && abs(dy) < 34 && mouseSpeed > 55 {
                        let torqueDir: CGFloat = mouseVelocity.dx >= 0 ? -1.0 : 1.0
                        let impulse = min(1.8, mouseSpeed / 420.0)
                        state.wobbleVelocity += torqueDir * impulse * dt * 10.0
                        state.interactionEnergy = min(1.0, state.interactionEnergy + 0.35)
                        if state.interactionCooldown <= 0 && particles.count < 620 {
                            state.interactionCooldown = 0.30
                            // Tiny sea spray droplets along the hull waterline
                            for _ in 0..<2 {
                                particles.append(
                                    DesktopParticle(
                                        x: mouse.x + CGFloat.random(in: -14...14),
                                        y: state.y + 5,
                                        vx: mouseVelocity.dx * 0.16 + CGFloat.random(in: -35...35),
                                        vy: CGFloat.random(in: 35...85),
                                        depth: 0.95,
                                        size: CGFloat.random(in: 1.8...3.2),
                                        life: 0,
                                        maxLife: CGFloat.random(in: 0.35...0.70),
                                        r: 0.74,
                                        g: 0.91,
                                        b: 1.0,
                                        alpha: 0.85,
                                        kind: .splash,
                                        secondaryHint: 0
                                    )
                                )
                            }
                        }
                    }
                }
                let shipWaveTarget = cos(elapsedTime * 1.7) * 0.028
                let shipAccel = -18.0 * (state.wobbleAngle - shipWaveTarget) - 3.0 * state.wobbleVelocity
                state.wobbleVelocity += shipAccel * dt
                state.wobbleAngle = max(-0.14, min(0.14, state.wobbleAngle + state.wobbleVelocity * dt))

                // Steady funnel smoke puff from the cargo ship bridge
                state.smokeAccumulator += dt
                if state.smokeAccumulator >= (state.interactionEnergy > 0.3 ? 0.24 : 0.65) {
                    state.smokeAccumulator = 0
                    if particles.count < 590 {
                        let funnelX = state.x + 56
                        let funnelY = state.y + 46
                        particles.append(
                            DesktopParticle(
                                x: funnelX + CGFloat.random(in: -2...2),
                                y: funnelY,
                                vx: currentWind * 28 + CGFloat.random(in: -8...8),
                                vy: CGFloat.random(in: 24...42),
                                depth: 0.9,
                                size: CGFloat.random(in: 5.0...8.5),
                                life: 0,
                                maxLife: CGFloat.random(in: 1.8...3.0),
                                r: 0.90,
                                g: 0.92,
                                b: 0.95,
                                alpha: 0.42,
                                kind: .smoke,
                                secondaryHint: 0
                            )
                        )
                    }
                }

                stepCargoContainers(
                    dt: dt,
                    shipState: &state,
                    mouseLocation: mouseLocation,
                    mouseVelocity: mouseVelocity,
                    mouseSpeed: mouseSpeed
                )
            }

            toyStates[kind] = state
        }
    }

    private func defaultXPosition(for kind: DesktopAnimationToyKind, width: CGFloat) -> CGFloat {
        if let customNorm = DesktopAnimationsPreferences.shared.normalizedXPosition(for: kind) {
            return max(36, min(width - 36, width * customNorm))
        }
        switch kind {
        case .pineTree: return width * 0.12
        case .lantern: return width * 0.24
        case .fox: return width * 0.38
        case .cargoShip: return width * 0.54
        case .snowman: return width * 0.75
        case .cabin: return width * 0.88
        }
    }

    // MARK: - Cargo Ship Interactive Shipping Containers Physics

    private func cargoDeckSlotPosition(col: Int, row: Int, shipX: CGFloat, shipY: CGFloat) -> CGPoint {
        // 3 columns across the forward/mid cargo bay of the ship, stacked vertically in rows 0, 1, 2
        let colSpacing: CGFloat = 31.0
        let rowSpacing: CGFloat = 13.5
        let baseStartX = shipX - 52.0
        let baseDeckY = shipY + 23.5
        return CGPoint(
            x: baseStartX + CGFloat(col) * colSpacing,
            y: baseDeckY + CGFloat(row) * rowSpacing
        )
    }

    private func spawnInitialCargoContainers(shipX: CGFloat, shipY: CGFloat) {
        cargoContainers.removeAll(keepingCapacity: true)
        let slots: [(col: Int, row: Int)] = [
            (0, 0), (1, 0), (2, 0),
            (0, 1), (1, 1), (2, 1),
            (1, 2)
        ]
        for (idx, slot) in slots.enumerated() {
            let col = Self.cargoContainerColors[idx % Self.cargoContainerColors.count]
            let pos = cargoDeckSlotPosition(col: slot.col, row: slot.row, shipX: shipX, shipY: shipY)
            cargoContainers.append(
                CargoContainerState(
                    slotCol: slot.col,
                    slotRow: slot.row,
                    x: pos.x,
                    y: pos.y,
                    r: col.0,
                    g: col.1,
                    b: col.2,
                    isDetached: false,
                    damage: 0,
                    fadeIn: 1.0
                )
            )
        }
    }

    private func stepCargoContainers(
        dt: CGFloat,
        shipState: inout DesktopToyRuntimeState,
        mouseLocation: CGPoint?,
        mouseVelocity: CGVector,
        mouseSpeed: CGFloat
    ) {
        if cargoContainers.isEmpty && cargoRestockTimer <= 0 {
            spawnInitialCargoContainers(shipX: shipState.x, shipY: shipState.y)
        }

        let deckMinX = shipState.x - 74.0
        let deckMaxX = shipState.x + 28.0
        let deckSurfaceY = shipState.y + 17.0

        var idx = 0
        while idx < cargoContainers.count {
            var c = cargoContainers[idx]
            c.hitCooldown = max(0, c.hitCooldown - dt)
            c.fadeIn = min(1.0, c.fadeIn + dt * 2.8)

            // Attached containers ride smoothly on the ship's deck
            if !c.isDetached {
                let target = cargoDeckSlotPosition(col: c.slotCol, row: c.slotRow, shipX: shipState.x, shipY: shipState.y)
                c.x = target.x
                c.y = target.y
                c.rotation = shipState.wobbleAngle
            }

            // Mouse interaction:
            //   - Slow pass (18...290 pt/s): drag & slide the container smoothly to a new spot
            //   - Medium swipe (290...740 pt/s): knock & tumble it off the stack (adds dent damage)
            //   - Fast slash (> 740 pt/s or already dented): smash & shatter the container open!
            var smashed = false
            if let mouse = mouseLocation, mouseSpeed > 18 {
                let dx = mouse.x - c.x
                let dy = mouse.y - c.y
                let hitX = c.width * 0.68 + 10.0
                let hitY = c.height * 0.85 + 10.0
                if abs(dx) <= hitX && abs(dy) <= hitY {
                    if mouseSpeed >= 740.0 {
                        // Fast violent slash -> SMASH immediately!
                        smashCargoContainer(c, impactVelocity: mouseVelocity)
                        shipState.wobbleVelocity += (mouseVelocity.dx >= 0 ? -1.0 : 1.0) * 1.4
                        smashed = true
                    } else if mouseSpeed >= 290.0 && c.hitCooldown <= 0 {
                        // Medium brisk swipe -> knock flying & dent (2nd hard hit smashes it!)
                        c.isDetached = true
                        c.hitCooldown = 0.22
                        c.damage += (mouseSpeed > 520.0) ? 0.62 : 0.36
                        if c.damage >= 1.0 {
                            smashCargoContainer(c, impactVelocity: mouseVelocity)
                            shipState.wobbleVelocity += (mouseVelocity.dx >= 0 ? -1.0 : 1.0) * 1.2
                            smashed = true
                        } else {
                            c.vx = max(-520, min(520, mouseVelocity.dx * 0.68)) + CGFloat.random(in: -45...45)
                            c.vy = max(115, min(380, mouseVelocity.dy * 0.45 + 155))
                            c.angularVelocity = (mouseVelocity.dx >= 0 ? -1.0 : 1.0) * CGFloat.random(in: 3.5...8.5)
                            shipState.wobbleVelocity += (mouseVelocity.dx >= 0 ? -1.0 : 1.0) * 0.85
                            spawnContainerMetallicSparks(at: CGPoint(x: c.x, y: c.y), count: 5)
                        }
                    } else {
                        // Gentle / slow cursor pass -> smoothly drag & push container along!
                        c.isDetached = true
                        let targetVx = max(-240, min(240, mouseVelocity.dx * 0.85))
                        let targetVy = max(-40, min(145, mouseVelocity.dy * 0.45 + 14.0))
                        c.vx += (targetVx - c.vx) * min(1.0, dt * 18.0)
                        c.vy += (targetVy - c.vy) * min(1.0, dt * 12.0)
                        c.angularVelocity = max(-2.2, min(2.2, -mouseVelocity.dx * 0.004))
                    }
                }
            }

            if smashed {
                cargoContainers.remove(at: idx)
                continue
            }

            // Free rigid-body physics for detached containers
            if c.isDetached {
                c.vy -= 580.0 * dt
                c.vx *= (1.0 - 0.85 * dt)
                c.x += c.vx * dt
                c.y += c.vy * dt
                c.rotation += c.angularVelocity * dt

                // Keep inside screen horizontal bounds with soft wall bounce
                let minX: CGFloat = 22.0
                let maxX: CGFloat = max(44.0, bounds.width - 22.0)
                if c.x < minX {
                    c.x = minX
                    c.vx = abs(c.vx) * 0.45
                } else if c.x > maxX {
                    c.x = maxX
                    c.vx = -abs(c.vx) * 0.45
                }

                // Land / bounce on the ship's cargo deck OR the bottom screen edge
                let halfH = c.height * 0.5
                let overDeck = (c.x >= deckMinX && c.x <= deckMaxX)
                let supportY: CGFloat = (overDeck && c.y >= deckSurfaceY - 4.0)
                    ? (deckSurfaceY + halfH)
                    : (bottomOffset + halfH)

                if c.y <= supportY {
                    c.y = supportY
                    if abs(c.vy) > 95 {
                        c.vy = -c.vy * 0.34
                        c.vx *= 0.72
                        c.angularVelocity *= 0.60
                    } else {
                        c.vy = 0
                        c.vx *= (1.0 - 6.5 * dt)
                        // Settle upright smoothly once resting on ground/deck
                        c.rotation *= (1.0 - min(1.0, dt * 8.0))
                        c.angularVelocity *= (1.0 - min(1.0, dt * 9.0))
                    }
                }
            }

            cargoContainers[idx] = c
            idx += 1
        }

        // Light container-to-container collision separation & stacking impulse (domino effect!)
        if cargoContainers.count >= 2 {
            for a in 0..<cargoContainers.count {
                for b in (a + 1)..<cargoContainers.count {
                    let ca = cargoContainers[a]
                    let cb = cargoContainers[b]
                    guard ca.isDetached || cb.isDetached else { continue }
                    let dx = cb.x - ca.x
                    let dy = cb.y - ca.y
                    let minDx = (ca.width + cb.width) * 0.48
                    let minDy = (ca.height + cb.height) * 0.48
                    if abs(dx) < minDx && abs(dy) < minDy {
                        let overlapX = minDx - abs(dx)
                        let overlapY = minDy - abs(dy)
                        if overlapY <= overlapX {
                            // Vertical stacking support
                            let signY: CGFloat = dy >= 0 ? 1.0 : -1.0
                            if signY > 0 && cb.isDetached {
                                cargoContainers[b].y += overlapY
                                if cargoContainers[b].vy < ca.vy {
                                    cargoContainers[b].vy = max(0, -cargoContainers[b].vy * 0.25)
                                    cargoContainers[b].vx *= 0.85
                                    cargoContainers[b].rotation *= 0.88
                                }
                            } else if signY < 0 && ca.isDetached {
                                cargoContainers[a].y += overlapY
                                if cargoContainers[a].vy < cb.vy {
                                    cargoContainers[a].vy = max(0, -cargoContainers[a].vy * 0.25)
                                    cargoContainers[a].vx *= 0.85
                                    cargoContainers[a].rotation *= 0.88
                                }
                            }
                        } else {
                            // Horizontal domino knock!
                            let signX: CGFloat = dx >= 0 ? 1.0 : -1.0
                            let relSpeed = abs(ca.vx - cb.vx)
                            if relSpeed > 90 {
                                cargoContainers[a].isDetached = true
                                cargoContainers[b].isDetached = true
                            }
                            let push = overlapX * 0.5
                            if cargoContainers[a].isDetached { cargoContainers[a].x -= signX * push }
                            if cargoContainers[b].isDetached { cargoContainers[b].x += signX * push }
                            let avgVx = (cargoContainers[a].vx + cargoContainers[b].vx) * 0.5
                            if cargoContainers[a].isDetached { cargoContainers[a].vx = avgVx - signX * 22 }
                            if cargoContainers[b].isDetached { cargoContainers[b].vx = avgVx + signX * 22 }
                        }
                    }
                }
            }
        }

        // Auto-restock empty deck slots after ~5.5s when deck gets sparse so the ship stays lively
        let deckCount = cargoContainers.filter { !$0.isDetached }.count
        if deckCount < 3 {
            cargoRestockTimer += dt
            if cargoRestockTimer >= 5.5 {
                cargoRestockTimer = 0
                // Trim oldest scattered floor containers if too many before restocking fresh stack
                if cargoContainers.count > 10 {
                    cargoContainers.removeFirst(cargoContainers.count - 6)
                }
                let slots: [(col: Int, row: Int)] = [(0, 0), (1, 0), (2, 0), (0, 1), (1, 1), (2, 1), (1, 2)]
                for (sIdx, slot) in slots.enumerated() {
                    let occupied = cargoContainers.contains { !$0.isDetached && $0.slotCol == slot.col && $0.slotRow == slot.row }
                    if !occupied {
                        let col = Self.cargoContainerColors[(sIdx + frameCounter) % Self.cargoContainerColors.count]
                        let pos = cargoDeckSlotPosition(col: slot.col, row: slot.row, shipX: shipState.x, shipY: shipState.y)
                        cargoContainers.append(
                            CargoContainerState(
                                slotCol: slot.col,
                                slotRow: slot.row,
                                x: pos.x,
                                y: pos.y,
                                r: col.0,
                                g: col.1,
                                b: col.2,
                                isDetached: false,
                                damage: 0,
                                fadeIn: 0.05
                            )
                        )
                    }
                }
            }
        } else {
            cargoRestockTimer = 0
        }

        // Step flying broken container panels & wooden cargo crates
        var sIdx = 0
        while sIdx < cargoShards.count {
            var sh = cargoShards[sIdx]
            sh.age += dt
            if sh.age >= sh.maxLife {
                cargoShards.remove(at: sIdx)
                continue
            }
            sh.vy -= 620.0 * dt
            sh.vx *= (1.0 - 0.55 * dt)
            sh.x += sh.vx * dt
            sh.y += sh.vy * dt
            sh.rotation += sh.angularVelocity * dt

            let floorY = bottomOffset + sh.height * 0.5
            if sh.y <= floorY {
                sh.y = floorY
                if abs(sh.vy) > 55 {
                    sh.vy = -sh.vy * 0.38
                    sh.vx *= 0.72
                    sh.angularVelocity *= 0.65
                } else {
                    sh.vy = 0
                    sh.vx *= (1.0 - 5.5 * dt)
                    sh.angularVelocity *= (1.0 - 5.5 * dt)
                }
            }
            cargoShards[sIdx] = sh
            sIdx += 1
        }
    }

    private func smashCargoContainer(_ container: CargoContainerState, impactVelocity: CGVector) {
        let baseVx = max(-360, min(360, impactVelocity.dx * 0.45))

        // 5 corrugated steel panels flying off
        for _ in 0..<5 where cargoShards.count < 42 {
            cargoShards.append(
                CargoContainerShard(
                    x: container.x + CGFloat.random(in: -10...10),
                    y: container.y + CGFloat.random(in: -4...4),
                    vx: baseVx + CGFloat.random(in: -170...170),
                    vy: CGFloat.random(in: 95...270),
                    rotation: CGFloat.random(in: 0...(2 * .pi)),
                    angularVelocity: CGFloat.random(in: -11...11),
                    width: CGFloat.random(in: 9...15),
                    height: CGFloat.random(in: 4.5...7.5),
                    r: container.r,
                    g: container.g,
                    b: container.b,
                    isCrate: false,
                    age: 0,
                    maxLife: CGFloat.random(in: 2.0...3.1)
                )
            )
        }

        // 3 miniature wooden cargo crates tumbling out of the broken container!
        for _ in 0..<3 where cargoShards.count < 44 {
            cargoShards.append(
                CargoContainerShard(
                    x: container.x + CGFloat.random(in: -8...8),
                    y: container.y + CGFloat.random(in: -2...5),
                    vx: baseVx * 0.6 + CGFloat.random(in: -135...135),
                    vy: CGFloat.random(in: 75...210),
                    rotation: CGFloat.random(in: 0...(2 * .pi)),
                    angularVelocity: CGFloat.random(in: -8...8),
                    width: CGFloat.random(in: 6.5...8.5),
                    height: CGFloat.random(in: 6.5...8.5),
                    r: 0.78,
                    g: 0.56,
                    b: 0.30,
                    isCrate: true,
                    age: 0,
                    maxLife: CGFloat.random(in: 2.4...3.6)
                )
            )
        }

        spawnContainerMetallicSparks(at: CGPoint(x: container.x, y: container.y), count: 10)

        // Dust puff on smash
        if particles.count < 630 {
            particles.append(
                DesktopParticle(
                    x: container.x,
                    y: container.y + 2,
                    vx: baseVx * 0.2,
                    vy: CGFloat.random(in: 24...52),
                    depth: 0.95,
                    size: CGFloat.random(in: 10...16),
                    life: 0,
                    maxLife: CGFloat.random(in: 0.55...1.0),
                    r: 0.88,
                    g: 0.86,
                    b: 0.82,
                    alpha: 0.44,
                    kind: .smoke,
                    secondaryHint: 0
                )
            )
        }
    }

    private func spawnContainerMetallicSparks(at point: CGPoint, count: Int) {
        for _ in 0..<count where particles.count < 640 {
            let ang = CGFloat.random(in: 0...(2 * .pi))
            let spd = CGFloat.random(in: 65...210)
            particles.append(
                DesktopParticle(
                    x: point.x + CGFloat.random(in: -5...5),
                    y: point.y + CGFloat.random(in: -3...3),
                    vx: cos(ang) * spd,
                    vy: sin(ang) * spd + 45,
                    depth: 1.0,
                    size: CGFloat.random(in: 1.8...3.6),
                    phase: CGFloat.random(in: 0...(2 * .pi)),
                    life: 0,
                    maxLife: CGFloat.random(in: 0.22...0.55),
                    r: 1.0,
                    g: CGFloat.random(in: 0.65...0.92),
                    b: 0.28,
                    alpha: 0.96,
                    kind: .sparkle,
                    secondaryHint: 0
                )
            )
        }
    }

    // MARK: - Weather Particle Spawning

    private func maxWeatherParticles(for prefs: DesktopAnimationsPreferences) -> Int {
        let base = Double(prefs.intensity.maxParticles)
        let scaled = Int(round(base * prefs.densityScale))
        return max(20, min(520, scaled))
    }

    private func spawnWeatherParticles(dt: CGFloat, prefs: DesktopAnimationsPreferences) {
        let scene = prefs.weatherScene
        let maxTarget = maxWeatherParticles(for: prefs)
        let currentCount = particles.count
        guard currentCount < maxTarget else { return }

        let baseRate: CGFloat
        switch scene {
        case .snow:        baseRate = 24.0
        case .rain:        baseRate = 82.0
        case .storm:       baseRate = 115.0
        case .leaves:      baseRate = 11.5
        case .petals:      baseRate = 15.5
        case .fireflies:   baseRate = 7.0
        case .meteors:     baseRate = 2.15
        case .mist:        baseRate = 2.4
        case .clouds:      baseRate = 1.4
        case .confetti:    baseRate = 20.0
        case .digitalRain: baseRate = 28.0
        case .aurora:      baseRate = 7.5
        case .clearSky:    baseRate = 2.0
        case .aquarium:    baseRate = 4.2
        case .windowCat:   baseRate = 0.45
        case .fireworks:   baseRate = 1.45
        case .musicReactive: baseRate = 7.5
        }

        let rate = baseRate * CGFloat(prefs.intensity.spawnRateMultiplier) * CGFloat(prefs.densityScale)
        spawnAccumulator += dt * rate

        let speedScale = CGFloat(prefs.speedScale)
        let sizeScale = CGFloat(prefs.particleSizeScale)

        while spawnAccumulator >= 1.0 && particles.count < maxTarget {
            spawnAccumulator -= 1.0
            if let p = makeSceneParticle(
                scene: scene,
                bounds: bounds,
                speedScale: speedScale,
                sizeScale: sizeScale,
                initialSpread: false
            ) {
                particles.append(p)
            }
        }
    }

    private func makeSceneParticle(
        scene: DesktopWeatherScene,
        bounds: CGRect,
        speedScale: CGFloat,
        sizeScale: CGFloat,
        initialSpread: Bool
    ) -> DesktopParticle? {
        let w = bounds.width
        let h = bounds.height
        guard w > 0 && h > 0 else { return nil }

        let depth = CGFloat.random(in: 0.35...1.0)
        // Bias spawn X slightly upwind so wind-blown particles cover the entire screen cleanly
        let windLead = -currentWind * 220.0
        let spawnX = CGFloat.random(in: min(0, windLead)...max(w, w + windLead))
        let spawnY = initialSpread ? CGFloat.random(in: (bottomOffset + 20)...h) : (h + CGFloat.random(in: 6...36))

        switch scene {
        case .snow:
            let size = (2.2 + 4.4 * depth) * sizeScale
            let isCrystal = depth > 0.68 && Int.random(in: 0...2) == 0
            return DesktopParticle(
                x: spawnX,
                y: spawnY,
                vx: currentWind * (38 + 42 * depth),
                vy: -(28 + 68 * depth) * speedScale,
                depth: depth,
                size: size,
                rotation: CGFloat.random(in: 0...(2 * .pi)),
                angularVelocity: CGFloat.random(in: -1.4...1.4),
                phase: CGFloat.random(in: 0...(2 * .pi)),
                life: 0,
                maxLife: 24.0,
                r: 1.0,
                g: 1.0,
                b: 1.0,
                alpha: 0.42 + 0.55 * depth,
                kind: .flake,
                secondaryHint: isCrystal ? 1 : 0
            )

        case .rain:
            let speed = (520 + 300 * depth) * speedScale
            let vx = currentWind * 210 * (0.6 + 0.4 * depth)
            return DesktopParticle(
                x: spawnX,
                y: spawnY,
                vx: vx,
                vy: -speed,
                depth: depth,
                size: (11 + 14 * depth) * sizeScale,
                life: 0,
                maxLife: 4.5,
                r: 0.72,
                g: 0.87,
                b: 1.0,
                alpha: 0.28 + 0.44 * depth,
                kind: .rainDrop,
                secondaryHint: 0
            )

        case .storm:
            let speed = (680 + 340 * depth) * speedScale
            let vx = currentWind * 290 * (0.65 + 0.35 * depth)
            return DesktopParticle(
                x: spawnX,
                y: spawnY,
                vx: vx,
                vy: -speed,
                depth: depth,
                size: (15 + 17 * depth) * sizeScale,
                life: 0,
                maxLife: 4.0,
                r: 0.66,
                g: 0.82,
                b: 0.98,
                alpha: 0.32 + 0.50 * depth,
                kind: .rainDrop,
                secondaryHint: 1
            )

        case .leaves:
            let col = Self.autumnLeafColors.randomElement() ?? (0.94, 0.44, 0.14)
            return DesktopParticle(
                x: spawnX,
                y: spawnY,
                vx: currentWind * 75,
                vy: -(36 + 52 * depth) * speedScale,
                depth: depth,
                size: (6.5 + 7.5 * depth) * sizeScale,
                rotation: CGFloat.random(in: 0...(2 * .pi)),
                angularVelocity: CGFloat.random(in: -2.8...2.8),
                phase: CGFloat.random(in: 0...(2 * .pi)),
                life: 0,
                maxLife: 24.0,
                r: col.0,
                g: col.1,
                b: col.2,
                alpha: 0.68 + 0.30 * depth,
                kind: .leaf,
                secondaryHint: Int.random(in: 0...1)
            )

        case .petals:
            let col = Self.sakuraPetalColors.randomElement() ?? (1.0, 0.80, 0.88)
            return DesktopParticle(
                x: spawnX,
                y: spawnY,
                vx: currentWind * 85,
                vy: -(24 + 44 * depth) * speedScale,
                depth: depth,
                size: (5.0 + 5.8 * depth) * sizeScale,
                rotation: CGFloat.random(in: 0...(2 * .pi)),
                angularVelocity: CGFloat.random(in: -2.6...2.6),
                phase: CGFloat.random(in: 0...(2 * .pi)),
                life: 0,
                maxLife: 26.0,
                r: col.0,
                g: col.1,
                b: col.2,
                alpha: 0.64 + 0.34 * depth,
                kind: .petal,
                secondaryHint: 0
            )

        case .fireflies:
            let warmShift = CGFloat.random(in: 0...1)
            return DesktopParticle(
                x: CGFloat.random(in: 20...(w - 20)),
                y: CGFloat.random(in: (bottomOffset + 25)...(h * 0.78)),
                vx: CGFloat.random(in: -22...22) * speedScale,
                vy: CGFloat.random(in: -16...20) * speedScale,
                depth: depth,
                size: (2.8 + 3.4 * depth) * sizeScale,
                phase: CGFloat.random(in: 0...(2 * .pi)),
                life: 0,
                maxLife: CGFloat.random(in: 6.0...12.5),
                r: 0.86 + 0.14 * warmShift,
                g: 0.98 - 0.14 * warmShift,
                b: 0.28 + 0.14 * (1 - warmShift),
                alpha: 0.85,
                kind: .firefly,
                secondaryHint: 0
            )

        case .meteors:
            let goRight = currentWind >= -0.05
            let isImpactMeteor = !initialSpread && Int.random(in: 0...99) < 42
            let vx = (goRight ? 1.0 : -1.0) * CGFloat.random(in: 460...780) * speedScale
            let vy = -CGFloat.random(in: 270...470) * speedScale
            let startX = goRight ? CGFloat.random(in: -40...(w * 0.78)) : CGFloat.random(in: (w * 0.22)...(w + 40))
            let startY = CGFloat.random(in: (h * 0.62)...(h + 25))
            let warmTint = CGFloat.random(in: 0...1)
            // For impact meteors, store target impact Y in `phase` so it strikes cleanly along its natural diagonal flight
            let impactTargetY = isImpactMeteor ? CGFloat.random(in: max(bottomOffset + 60, h * 0.16)...(h * 0.76)) : 0
            return DesktopParticle(
                x: startX,
                y: startY,
                vx: vx,
                vy: vy,
                depth: isImpactMeteor ? CGFloat.random(in: 0.85...1.0) : CGFloat.random(in: 0.65...1.0),
                size: (isImpactMeteor ? CGFloat.random(in: 3.2...4.8) : CGFloat.random(in: 2.3...3.8)) * sizeScale,
                phase: impactTargetY,
                life: 0,
                maxLife: isImpactMeteor ? 3.2 : CGFloat.random(in: 0.85...1.65),
                r: isImpactMeteor ? 1.0 : (0.86 + 0.14 * warmTint),
                g: isImpactMeteor ? (0.82 + 0.12 * warmTint) : 0.94,
                b: isImpactMeteor ? (0.58 + 0.22 * warmTint) : (1.0 - 0.18 * warmTint),
                alpha: 0.98,
                kind: .meteor,
                secondaryHint: isImpactMeteor ? 1 : 0
            )

        case .mist:
            let dir: CGFloat = currentWind >= -0.02 ? 1.0 : -1.0
            let puffSize = CGFloat.random(in: 110...230) * sizeScale
            let px = initialSpread
                ? CGFloat.random(in: 0...w)
                : (dir > 0 ? -puffSize : w + puffSize)
            return DesktopParticle(
                x: px,
                y: CGFloat.random(in: (bottomOffset + 8)...(h * 0.36)),
                vx: dir * CGFloat.random(in: 14...36) * speedScale + currentWind * 28,
                vy: CGFloat.random(in: -3...3),
                depth: depth,
                size: puffSize,
                phase: CGFloat.random(in: 0...(2 * .pi)),
                life: 0,
                maxLife: CGFloat.random(in: 18...30),
                r: 0.92,
                g: 0.95,
                b: 1.0,
                alpha: CGFloat.random(in: 0.08...0.17),
                kind: .mistPuff,
                secondaryHint: 0
            )

        case .clouds:
            let dir: CGFloat = currentWind >= -0.02 ? 1.0 : -1.0
            let cloudSize = CGFloat.random(in: 130...255) * sizeScale
            let px = initialSpread
                ? CGFloat.random(in: 0...w)
                : (dir > 0 ? -cloudSize : w + cloudSize)
            return DesktopParticle(
                x: px,
                y: CGFloat.random(in: (h * 0.62)...(h * 0.94)),
                vx: dir * CGFloat.random(in: 10...26) * speedScale + currentWind * 22,
                vy: 0,
                depth: depth,
                size: cloudSize,
                phase: CGFloat.random(in: 0...(2 * .pi)),
                life: 0,
                maxLife: CGFloat.random(in: 28...46),
                r: 0.96,
                g: 0.97,
                b: 1.0,
                alpha: CGFloat.random(in: 0.14...0.26),
                kind: .cloudPuff,
                secondaryHint: Int.random(in: 0...2)
            )

        case .confetti:
            let col = Self.confettiColors.randomElement() ?? (1.0, 0.4, 0.5)
            return DesktopParticle(
                x: spawnX,
                y: spawnY,
                vx: currentWind * 65 + CGFloat.random(in: -22...22),
                vy: -(52 + 78 * depth) * speedScale,
                depth: depth,
                size: (5.2 + 4.8 * depth) * sizeScale,
                rotation: CGFloat.random(in: 0...(2 * .pi)),
                angularVelocity: CGFloat.random(in: -5.5...5.5),
                phase: CGFloat.random(in: 0...(2 * .pi)),
                life: 0,
                maxLife: 20.0,
                r: col.0,
                g: col.1,
                b: col.2,
                alpha: 0.85 + 0.15 * depth,
                kind: .confetti,
                secondaryHint: Int.random(in: 0...1)
            )

        case .digitalRain:
            let colWidth: CGFloat = 16.0
            let colCount = max(1, Int(w / colWidth))
            let snappedX = CGFloat(Int.random(in: 0..<colCount)) * colWidth + colWidth * 0.5
            let isHead = Int.random(in: 0...3) == 0
            let glyph = Self.matrixGlyphs.randomElement() ?? "ｱ"
            return DesktopParticle(
                x: snappedX,
                y: spawnY,
                vx: 0,
                vy: -(165 + 190 * depth) * speedScale,
                depth: depth,
                size: (11.0 + 4.5 * depth) * sizeScale,
                life: 0,
                maxLife: 12.0,
                r: isHead ? 0.80 : 0.10,
                g: 1.0,
                b: isHead ? 0.88 : 0.42,
                alpha: isHead ? 0.96 : (0.34 + 0.50 * depth),
                kind: .matrixGlyph,
                glyph: glyph,
                secondaryHint: isHead ? 1 : 0
            )

        case .aurora:
            let palette: [(CGFloat, CGFloat, CGFloat)] = [
                (0.24, 0.98, 0.66),
                (0.26, 0.88, 1.00),
                (0.72, 0.48, 1.00)
            ]
            let col = palette.randomElement() ?? (0.24, 0.98, 0.66)
            return DesktopParticle(
                x: CGFloat.random(in: 10...(w - 10)),
                y: CGFloat.random(in: (h * 0.48)...(h * 0.96)),
                vx: currentWind * 18 + CGFloat.random(in: -10...10),
                vy: CGFloat.random(in: 4...18) * speedScale,
                depth: depth,
                size: (1.6 + 2.6 * depth) * sizeScale,
                phase: CGFloat.random(in: 0...(2 * .pi)),
                life: 0,
                maxLife: CGFloat.random(in: 4.5...9.0),
                r: col.0,
                g: col.1,
                b: col.2,
                alpha: 0.72,
                kind: .sparkle,
                secondaryHint: 0
            )

        case .clearSky:
            return DesktopParticle(
                x: CGFloat.random(in: 10...(w - 10)),
                y: CGFloat.random(in: (bottomOffset + 40)...(h - 20)),
                vx: currentWind * 12 + CGFloat.random(in: -6...6),
                vy: CGFloat.random(in: -6...8) * speedScale,
                depth: depth,
                size: (1.2 + 1.8 * depth) * sizeScale,
                phase: CGFloat.random(in: 0...(2 * .pi)),
                life: 0,
                maxLife: CGFloat.random(in: 6.0...12.0),
                r: 1.0,
                g: 0.98,
                b: 0.88,
                alpha: 0.38,
                kind: .sparkle,
                secondaryHint: 0
            )

        case .aquarium:
            let existingFish = particles.filter { $0.kind == .fish }.count
            let spawnFish = existingFish < 11 && (initialSpread ? Int.random(in: 0...2) == 0 : Int.random(in: 0...4) == 0)
            if spawnFish {
                let goingRight = Bool.random()
                let fishPalettes: [(CGFloat, CGFloat, CGFloat)] = [
                    (1.00, 0.44, 0.14), // Clownfish orange
                    (0.14, 0.66, 0.98), // Blue tang
                    (0.98, 0.82, 0.14), // Yellow tang
                    (0.96, 0.34, 0.68), // Coral pink betta
                    (0.18, 0.90, 0.72)  // Tropical turquoise
                ]
                let variant = Int.random(in: 0..<fishPalettes.count)
                let col = fishPalettes[variant]
                let startX = initialSpread ? CGFloat.random(in: 40...(w - 40)) : (goingRight ? -38 : w + 38)
                return DesktopParticle(
                    x: startX,
                    y: CGFloat.random(in: (bottomOffset + 64)...max(bottomOffset + 120, h - 75)),
                    vx: (goingRight ? 1 : -1) * CGFloat.random(in: 32...74) * speedScale,
                    vy: CGFloat.random(in: -5...5),
                    depth: depth,
                    size: (13 + 11 * depth) * sizeScale,
                    phase: CGFloat.random(in: 0...(2 * .pi)),
                    life: 0,
                    maxLife: 34.0,
                    r: col.0, g: col.1, b: col.2, alpha: 0.94,
                    kind: .fish,
                    secondaryHint: variant
                )
            } else {
                return DesktopParticle(
                    x: CGFloat.random(in: 24...(w - 24)),
                    y: initialSpread ? CGFloat.random(in: (bottomOffset + 16)...(h - 40)) : (bottomOffset + 10),
                    vx: CGFloat.random(in: -6...6),
                    vy: CGFloat.random(in: 38...88) * speedScale,
                    depth: depth,
                    size: (3.2 + 5.2 * depth) * sizeScale,
                    phase: CGFloat.random(in: 0...(2 * .pi)),
                    life: 0,
                    maxLife: CGFloat.random(in: 5.5...11.0),
                    r: 0.68, g: 0.95, b: 1.0, alpha: 0.78,
                    kind: .bubble,
                    secondaryHint: 0
                )
            }

        case .windowCat:
            let existingCats = particles.filter { $0.kind == .windowCat }.count
            guard existingCats < 6 else { return nil }
            let goingRight = Bool.random()
            let catColors: [(CGFloat, CGFloat, CGFloat)] = [
                (0.95, 0.58, 0.22), // Ginger tabby
                (0.22, 0.23, 0.27), // Tuxedo black
                (0.92, 0.86, 0.76), // Cream Siamese
                (0.56, 0.60, 0.66)  // British shorthair gray
            ]
            let variant = Int.random(in: 0..<catColors.count)
            let col = catColors[variant]
            // Prefer perching on top of a visible tracked window if one exists
            var spawnX = initialSpread ? CGFloat.random(in: 80...(w - 80)) : (goingRight ? 28 : w - 28)
            var spawnY = bottomOffset + 2
            var hostWinID: CGWindowID = 0
            if let win = trackedWindows.filter({ $0.frameInScreenLocal.width > 180 && $0.topY < h - 50 }).randomElement() {
                let f = win.frameInScreenLocal
                spawnX = CGFloat.random(in: (f.minX + 36)...max(f.minX + 40, f.maxX - 36))
                spawnY = win.topY
                hostWinID = win.id
            }
            return DesktopParticle(
                x: spawnX,
                y: spawnY,
                vx: (goingRight ? 1 : -1) * CGFloat.random(in: 26...46) * speedScale,
                vy: 0,
                depth: 0.85,
                size: (16 + 5 * depth) * sizeScale,
                phase: CGFloat.random(in: 0...(2 * .pi)),
                life: 0,
                maxLife: CGFloat.random(in: 22.0...38.0),
                r: col.0, g: col.1, b: col.2, alpha: 0.98,
                kind: .windowCat,
                secondaryHint: variant,
                ignoreWindowID: hostWinID
            )

        case .fireworks:
            let fwPalettes: [(CGFloat, CGFloat, CGFloat)] = [
                (1.00, 0.26, 0.52), // Ruby pink
                (0.22, 0.88, 1.00), // Electric cyan
                (1.00, 0.82, 0.20), // Championship gold
                (0.68, 0.36, 1.00), // Neon violet
                (0.26, 0.98, 0.58)  // Emerald spark
            ]
            let col = fwPalettes.randomElement() ?? (1.0, 0.82, 0.20)
            let startX = CGFloat.random(in: (w * 0.14)...(w * 0.86))
            let targetHeight = CGFloat.random(in: (h * 0.48)...(h * 0.86))
            let startY = initialSpread ? CGFloat.random(in: (bottomOffset + 40)...(targetHeight * 0.75)) : (bottomOffset + 10)
            let launchSpeed = CGFloat.random(in: 360...520) * speedScale
            let fuseTime = max(0.45, min(1.35, (targetHeight - startY) / max(180, launchSpeed)))
            return DesktopParticle(
                x: startX,
                y: startY,
                vx: CGFloat.random(in: -38...38),
                vy: launchSpeed,
                depth: 0.9,
                size: (3.2 + 1.8 * depth) * sizeScale,
                phase: CGFloat.random(in: 0...(2 * .pi)),
                life: 0,
                maxLife: fuseTime,
                r: col.0, g: col.1, b: col.2, alpha: 0.98,
                kind: .fireworkRocket,
                secondaryHint: Int.random(in: 0...2)
            )

        case .musicReactive:
            let noteColors: [(CGFloat, CGFloat, CGFloat)] = [
                (0.64, 0.36, 1.00), // Electric purple
                (0.14, 0.86, 1.00), // Cyan wave
                (1.00, 0.30, 0.66), // Hot magenta
                (0.24, 0.96, 0.68)  // Neon mint
            ]
            let col = noteColors.randomElement() ?? (0.64, 0.36, 1.00)
            return DesktopParticle(
                x: CGFloat.random(in: 32...(w - 32)),
                y: initialSpread ? CGFloat.random(in: (bottomOffset + 20)...(h * 0.75)) : (bottomOffset + 24),
                vx: CGFloat.random(in: -22...22),
                vy: CGFloat.random(in: 48...108) * speedScale,
                depth: depth,
                size: (11 + 7 * depth) * sizeScale,
                phase: CGFloat.random(in: 0...(2 * .pi)),
                life: 0,
                maxLife: CGFloat.random(in: 3.4...6.2),
                r: col.0, g: col.1, b: col.2, alpha: 0.92,
                kind: .musicNote,
                secondaryHint: Int.random(in: 0...1)
            )
        }
    }

    private func spawnLiftedDriftParticle(
        at point: CGPoint,
        style: DesktopWeatherScene,
        velocity: CGVector,
        sizeScale: CGFloat = 1.0,
        ignoreWindowID: CGWindowID = 0,
        ignoreWindowTimer: CGFloat = 0,
        includeSnowSpray: Bool = false
    ) {
        let color: (CGFloat, CGFloat, CGFloat)
        let kind: DesktopParticleKind
        let baseSize: CGFloat
        let maxLife: CGFloat
        switch style {
        case .leaves:
            color = Self.autumnLeafColors.randomElement() ?? (0.92, 0.45, 0.14)
            kind = .leaf
            baseSize = CGFloat.random(in: 6.2...10.8)
            maxLife = CGFloat.random(in: 3.4...6.2)
        case .petals:
            color = Self.sakuraPetalColors.randomElement() ?? (1.0, 0.80, 0.88)
            kind = .petal
            baseSize = CGFloat.random(in: 4.8...8.4)
            maxLife = CGFloat.random(in: 3.6...6.6)
        case .confetti:
            color = Self.confettiColors.randomElement() ?? (0.3, 0.85, 0.95)
            kind = .confetti
            baseSize = CGFloat.random(in: 4.8...8.2)
            maxLife = CGFloat.random(in: 3.0...5.5)
        case .rain, .storm:
            color = (0.74, 0.90, 1.0)
            kind = .splash
            baseSize = CGFloat.random(in: 2.0...3.4)
            maxLife = CGFloat.random(in: 0.45...0.95)
        default:
            color = (0.96, 0.98, 1.0)
            kind = .clump
            baseSize = CGFloat.random(in: 3.2...6.4)
            maxLife = CGFloat.random(in: 2.8...5.2)
        }

        particles.append(
            DesktopParticle(
                x: point.x,
                y: point.y,
                vx: velocity.dx,
                vy: velocity.dy,
                depth: CGFloat.random(in: 0.78...1.0),
                size: baseSize * sizeScale,
                rotation: CGFloat.random(in: 0...(2 * .pi)),
                angularVelocity: CGFloat.random(in: -5.2...5.2),
                phase: CGFloat.random(in: 0...(2 * .pi)),
                life: 0,
                maxLife: maxLife,
                r: color.0,
                g: color.1,
                b: color.2,
                alpha: kind == .splash ? 0.84 : 0.95,
                kind: kind,
                secondaryHint: 0,
                ignoreWindowID: ignoreWindowID,
                ignoreWindowTimer: ignoreWindowTimer
            )
        )

        // Add soft airborne powder snow spray alongside snow clumps so shaking a window feels fluffy & volumetric
        if includeSnowSpray && style == .snow && particles.count < 660 && Int.random(in: 0...1) == 0 {
            particles.append(
                DesktopParticle(
                    x: point.x + CGFloat.random(in: -5...5),
                    y: point.y + CGFloat.random(in: 0...4),
                    vx: velocity.dx * 0.75 + CGFloat.random(in: -55...55),
                    vy: velocity.dy * 0.65 + CGFloat.random(in: 10...55),
                    depth: CGFloat.random(in: 0.68...0.98),
                    size: CGFloat.random(in: 2.2...4.0),
                    rotation: CGFloat.random(in: 0...(2 * .pi)),
                    angularVelocity: CGFloat.random(in: -2.8...2.8),
                    phase: CGFloat.random(in: 0...(2 * .pi)),
                    life: 0,
                    maxLife: CGFloat.random(in: 1.6...3.2),
                    r: 1.0,
                    g: 1.0,
                    b: 1.0,
                    alpha: 0.86,
                    kind: .flake,
                    secondaryHint: 0,
                    ignoreWindowID: ignoreWindowID,
                    ignoreWindowTimer: ignoreWindowTimer
                )
            )
        }
    }

    // MARK: - Particle Integration & Collisions

    private func stepParticles(
        dt: CGFloat,
        windows: [TrackedDesktopWindow],
        prefs: DesktopAnimationsPreferences
    ) {
        let speedScale = CGFloat(prefs.speedScale)
        let maxDrift = effectiveMaxDriftHeight(for: prefs.weatherScene, baseMax: CGFloat(prefs.maxDriftHeight))
        let swirlActive = globeSwirlTimer > 0
        let swirlStrength = min(1.0, globeSwirlTimer / 1.4)
        let centerX = bounds.midX
        let centerY = bounds.midY

        var i = 0
        while i < particles.count {
            var p = particles[i]
            p.life += dt

            if p.life >= p.maxLife {
                particles.swapAt(i, particles.count - 1)
                particles.removeLast()
                continue
            }

            let prevY = p.y

            // Snow-globe swirling vortex force when triggered
            if swirlActive && p.kind != .smoke && p.kind != .mistPuff && p.kind != .cloudPuff {
                let dx = p.x - centerX
                let dy = p.y - centerY
                let dist = max(35.0, hypot(dx, dy))
                let tangentX = -dy / dist
                let tangentY = dx / dist
                let radialPull = (dist > bounds.height * 0.42) ? -140.0 : 20.0
                p.vx += (tangentX * 520.0 + (dx / dist) * radialPull) * swirlStrength * dt
                p.vy += (tangentY * 420.0 + 165.0) * swirlStrength * dt
                // Gentle drag so vortex stays graceful
                p.vx *= (1.0 - 0.75 * dt)
                p.vy *= (1.0 - 0.75 * dt)
            }

            // Per-kind physics forces
            switch p.kind {
            case .flake:
                let sway = sin(elapsedTime * (1.4 + p.depth * 0.9) + p.phase) * (22 + 20 * p.depth)
                let targetVx = currentWind * (45 + 50 * p.depth) + sway
                let targetVy = -(28 + 68 * p.depth) * speedScale
                p.vx += (targetVx - p.vx) * min(1.0, dt * 2.6)
                p.vy += (targetVy - p.vy) * min(1.0, dt * 2.2)
                p.rotation += p.angularVelocity * dt

            case .rainDrop:
                let targetVx = currentWind * (prefs.weatherScene == .storm ? 290 : 210) * (0.6 + 0.4 * p.depth)
                p.vx += (targetVx - p.vx) * min(1.0, dt * 4.0)

            case .splash:
                p.vy -= 540 * dt
                p.vx *= (1.0 - 1.2 * dt)

            case .leaf:
                p.phase += dt * (2.6 + p.depth * 1.4)
                let flutterX = sin(p.phase) * (62 + 35 * p.depth)
                let liftY = cos(p.phase * 1.7) * 24
                let targetVx = currentWind * 88 + flutterX
                let targetVy = (-(34 + 46 * p.depth) + liftY) * speedScale
                p.vx += (targetVx - p.vx) * min(1.0, dt * 3.0)
                p.vy += (targetVy - p.vy) * min(1.0, dt * 2.8)
                p.rotation += p.angularVelocity * dt

            case .petal:
                p.phase += dt * (2.2 + p.depth * 1.2)
                let flutterX = sin(p.phase) * (54 + 28 * p.depth)
                let liftY = cos(p.phase * 1.3) * 20
                let targetVx = currentWind * 98 + flutterX
                let targetVy = (-(22 + 38 * p.depth) + liftY) * speedScale
                p.vx += (targetVx - p.vx) * min(1.0, dt * 2.6)
                p.vy += (targetVy - p.vy) * min(1.0, dt * 2.4)
                p.rotation += p.angularVelocity * dt

            case .firefly:
                p.phase += dt * 2.5
                let steerX = sin(elapsedTime * 0.9 + p.phase * 1.7) * 38
                let steerY = cos(elapsedTime * 1.1 + p.phase * 1.3) * 30
                p.vx += steerX * dt
                p.vy += steerY * dt
                p.vx *= (1.0 - 0.85 * dt)
                p.vy *= (1.0 - 0.85 * dt)
                // Softly keep fireflies inside lower 82% of screen
                if p.y < bottomOffset + 18 { p.vy += 45 * dt }
                if p.y > bounds.height * 0.84 { p.vy -= 45 * dt }

            case .meteor:
                // Emit occasional stardust sparkle behind meteors
                if frameCounter % 3 == 0 && particles.count < 540 {
                    particles.append(
                        DesktopParticle(
                            x: p.x - p.vx * 0.015,
                            y: p.y - p.vy * 0.015,
                            vx: p.vx * 0.06 + CGFloat.random(in: -14...14),
                            vy: p.vy * 0.06 + CGFloat.random(in: -14...14),
                            depth: p.depth,
                            size: CGFloat.random(in: 1.4...2.8),
                            life: 0,
                            maxLife: CGFloat.random(in: 0.25...0.55),
                            r: p.r,
                            g: p.g,
                            b: p.b,
                            alpha: 0.72,
                            kind: .sparkle,
                            secondaryHint: 0
                        )
                    )
                }

            case .mistPuff:
                p.y += sin(elapsedTime * 0.45 + p.phase) * 4.5 * dt
                p.vx += ((currentWind * 36 + (currentWind >= -0.02 ? 22 : -22)) - p.vx) * dt * 0.5

            case .cloudPuff:
                p.vx += ((currentWind * 28 + (currentWind >= -0.02 ? 16 : -16)) - p.vx) * dt * 0.4

            case .confetti:
                p.phase += dt * 5.2
                let flutter = sin(p.phase) * 44
                p.vx += ((currentWind * 65 + flutter) - p.vx) * min(1.0, dt * 3.0)
                p.vy += (-(48 + 62 * p.depth) * speedScale - p.vy) * min(1.0, dt * 2.5)
                p.rotation += p.angularVelocity * dt

            case .matrixGlyph:
                // Periodically mutate character like classic digital rain
                if Int.random(in: 0...18) == 0 {
                    p.glyph = Self.matrixGlyphs.randomElement()
                }

            case .clump:
                p.vy -= 480 * dt
                p.vx += currentWind * 24 * dt
                p.rotation += p.angularVelocity * dt

            case .smoke:
                p.vx += (currentWind * 28 - p.vx) * dt * 0.8
                p.size += 11.5 * dt

            case .sparkle:
                p.phase += dt * 5.0
                p.vx *= (1.0 - 1.5 * dt)
                p.vy *= (1.0 - 1.5 * dt)

            case .cursorParticle:
                p.phase += dt * 4.0
                if p.secondaryHint == 3 {
                    // Vapor wisp expands gently
                    p.size += 14.0 * dt
                } else if p.secondaryHint == 0 {
                    // Mini ice flake drifts down slightly
                    p.vy -= 28.0 * dt
                }
                p.vx *= (1.0 - 2.2 * dt)
                p.vy *= (1.0 - 2.0 * dt)

            case .fish:
                p.phase += dt * 7.2
                p.vy = sin(p.phase * 0.45) * 18.0
                // Gently dart away if mouse moves fast nearby
                if let mouse = lastMouseLocation {
                    let dx = p.x - mouse.x
                    let dy = p.y - mouse.y
                    let dist = hypot(dx, dy)
                    if dist < 95 && dist > 1 {
                        p.vx += (dx / dist) * 180 * dt
                        p.vy += (dy / dist) * 90 * dt
                    }
                }
                let maxSwim: CGFloat = 115 * speedScale
                p.vx = max(-maxSwim, min(maxSwim, p.vx))
                if abs(p.vx) < 22 { p.vx = (p.vx >= 0 ? 1 : -1) * 26 }

            case .bubble:
                p.phase += dt * 4.4
                p.vx = sin(p.phase) * 20.0

            case .windowCat:
                p.phase += dt * 5.8
                // Keep perched on host window top edge if still visible, else walk on screen bottom
                if p.ignoreWindowID != 0,
                   let host = windows.first(where: { $0.id == p.ignoreWindowID }) {
                    let f = host.frameInScreenLocal
                    p.y = host.topY
                    if p.x < f.minX + 22 {
                        p.x = f.minX + 22
                        p.vx = abs(p.vx)
                    } else if p.x > f.maxX - 22 {
                        p.x = f.maxX - 22
                        p.vx = -abs(p.vx)
                    }
                } else {
                    p.ignoreWindowID = 0
                    p.y = bottomOffset + 2
                    if p.x < 28 {
                        p.x = 28
                        p.vx = abs(p.vx)
                    } else if p.x > bounds.width - 28 {
                        p.x = bounds.width - 28
                        p.vx = -abs(p.vx)
                    }
                }

            case .fireworkRocket:
                p.phase += dt * 12.0
                p.vy -= 130.0 * dt
                // Explode into a radial burst of colorful sparks near apex!
                if p.life >= p.maxLife - dt * 1.5 || p.vy <= 25 {
                    let burstCount = 26
                    let ringStyle = p.secondaryHint
                    for b in 0..<burstCount {
                        let angle = (CGFloat(b) / CGFloat(burstCount)) * (2.0 * .pi) + CGFloat.random(in: -0.09...0.09)
                        let spd = (ringStyle == 1 ? CGFloat.random(in: 120...145) : CGFloat.random(in: 55...185)) * speedScale
                        let sr = min(1.0, p.r + CGFloat.random(in: -0.10...0.22))
                        let sg = min(1.0, p.g + CGFloat.random(in: -0.10...0.22))
                        let sb = min(1.0, p.b + CGFloat.random(in: -0.10...0.22))
                        particles.append(DesktopParticle(
                            x: p.x,
                            y: p.y,
                            vx: cos(angle) * spd,
                            vy: sin(angle) * spd,
                            depth: 0.95,
                            size: CGFloat.random(in: 2.2...3.8) * CGFloat(prefs.particleSizeScale),
                            phase: CGFloat.random(in: 0...(2 * .pi)),
                            life: 0,
                            maxLife: CGFloat.random(in: 1.0...2.0),
                            r: sr, g: sg, b: sb, alpha: 1.0,
                            kind: .fireworkSpark,
                            secondaryHint: 0
                        ))
                    }
                    p.life = p.maxLife + 1
                }

            case .fireworkSpark:
                p.phase += dt * 9.0
                p.vx *= (1.0 - 1.35 * dt)
                p.vy = p.vy * (1.0 - 1.15 * dt) - 125.0 * dt

            case .musicNote:
                p.phase += dt * 5.2
                p.vx = sin(p.phase) * 28.0
            }

            p.x += p.vx * dt
            p.y += p.vy * dt
            if p.ignoreWindowTimer > 0 {
                p.ignoreWindowTimer = max(0, p.ignoreWindowTimer - dt)
            }

            // Wrap horizontally for continuous falling weather particles
            if p.kind == .flake || p.kind == .rainDrop || p.kind == .leaf || p.kind == .petal || p.kind == .confetti {
                let margin: CGFloat = 90
                if p.x < -margin { p.x += bounds.width + margin * 2 }
                else if p.x > bounds.width + margin { p.x -= bounds.width + margin * 2 }
            }

            // Collision against visible window top edges, screen bottom, and meteor glass impacts
            var consumed = false
            if !swirlActive && p.kind == .meteor && p.secondaryHint == 1 && p.phase > 0 {
                if p.y <= p.phase && p.x >= 46 && p.x <= bounds.width - 46 && p.y >= bottomOffset + 36 {
                    spawnMeteorImpact(at: CGPoint(x: p.x, y: p.y), meteor: p, windows: windows)
                    consumed = true
                }
            }
            if !consumed && !swirlActive && p.vy < 0 {
                let canAccumulate = (p.kind == .flake || p.kind == .leaf || p.kind == .petal || p.kind == .confetti || p.kind == .clump)
                let canSplash = (p.kind == .rainDrop || (p.kind == .matrixGlyph && p.secondaryHint == 1))

                if canAccumulate || canSplash {
                    // 1. Check visible window top edges (front-to-back occlusion aware!)
                    let hitsWindows = (p.kind == .clump) || (p.depth >= 0.45)
                    if hitsWindows && !windows.isEmpty {
                        let wantsWinAccum = canAccumulate && prefs.accumulateOnWindows && prefs.weatherEnabled && prefs.weatherScene.supportsWindowAccumulation
                        let wantsWinSplash = canSplash && prefs.weatherEnabled && prefs.weatherScene.supportsWindowSplashes

                        if wantsWinAccum || wantsWinSplash {
                            let activeIgnoreID: CGWindowID = p.ignoreWindowTimer > 0 ? p.ignoreWindowID : 0
                            if let hitWin = hitTestVisibleWindowTop(
                                x: p.x,
                                prevY: prevY,
                                newY: p.y,
                                windows: windows,
                                ignoreWindowID: activeIgnoreID
                            ) {
                                if wantsWinAccum {
                                    if var drift = windowDrifts[hitWin.id] {
                                        let deposit = depositAmount(for: p.kind, size: p.size)
                                        drift.addDeposit(atX: p.x, amount: deposit, maxHeight: maxDrift)
                                        windowDrifts[hitWin.id] = drift
                                    }
                                    consumed = true
                                } else if wantsWinSplash {
                                    spawnImpactSplash(at: CGPoint(x: p.x, y: hitWin.topY), kind: p.kind)
                                    // Rain & Storm also build a subtle glossy rainwater sheen + hanging water beads on window tops
                                    if p.kind == .rainDrop && prefs.accumulateOnWindows && prefs.weatherScene.supportsWindowCondensation {
                                        if var drift = windowDrifts[hitWin.id] {
                                            drift.addDeposit(atX: p.x, amount: depositAmount(for: .rainDrop, size: p.size), maxHeight: maxDrift)
                                            windowDrifts[hitWin.id] = drift
                                        }
                                    }
                                    consumed = true
                                }
                            }
                        }
                    }

                    // 2. Check bottom of screen
                    if !consumed {
                        let bottomH = bottomDrift.height(atX: p.x)
                        let surfaceY = bottomDrift.baseY + bottomH
                        if p.y <= surfaceY {
                            if canAccumulate && prefs.accumulateAtScreenBottom && prefs.weatherEnabled && prefs.weatherScene.supportsWindowAccumulation {
                                let deposit = depositAmount(for: p.kind, size: p.size)
                                bottomDrift.addDeposit(atX: p.x, amount: deposit, maxHeight: maxDrift)
                                consumed = true
                            } else if canSplash && prefs.weatherEnabled && prefs.weatherScene.supportsWindowSplashes {
                                spawnImpactSplash(at: CGPoint(x: p.x, y: bottomOffset), kind: p.kind)
                                consumed = true
                            } else if p.y < -30 {
                                consumed = true
                            }
                        }
                    }
                }
            }

            // Cull particles that exit off-screen
            if !consumed {
                let offBottom = p.y < -60 && p.kind != .mistPuff && p.kind != .cloudPuff
                let offTop = p.y > bounds.height + 120 && p.vy > 0
                let offSides = (p.kind == .mistPuff || p.kind == .cloudPuff || p.kind == .meteor || p.kind == .fish)
                    && (p.x < -p.size - 140 || p.x > bounds.width + p.size + 140)
                if offBottom || offTop || offSides {
                    consumed = true
                }
            }

            if consumed {
                particles.swapAt(i, particles.count - 1)
                particles.removeLast()
            } else {
                particles[i] = p
                i += 1
            }
        }
    }

    private func hitTestVisibleWindowTop(
        x: CGFloat,
        prevY: CGFloat,
        newY: CGFloat,
        windows: [TrackedDesktopWindow],
        ignoreWindowID: CGWindowID = 0
    ) -> TrackedDesktopWindow? {
        for idx in 0..<windows.count {
            let win = windows[idx]
            guard ignoreWindowID == 0 || win.id != ignoreWindowID else { continue }
            let frame = win.frameInScreenLocal
            guard x >= frame.minX + 6 && x <= frame.maxX - 6 else { continue }
            let driftH = windowDrifts[win.id]?.height(atX: x) ?? 0
            let surfaceY = win.topY + driftH
            guard prevY >= win.topY - 6 && newY <= surfaceY else { continue }

            // Check if any higher (frontmost) window occludes this point on `win`'s top edge
            var occluded = false
            if idx > 0 {
                let testPoint = CGPoint(x: x, y: win.topY)
                for frontIdx in 0..<idx {
                    if windows[frontIdx].frameInScreenLocal.contains(testPoint) {
                        occluded = true
                        break
                    }
                }
            }
            if !occluded {
                return win
            }
        }
        return nil
    }

    private func depositAmount(for kind: DesktopParticleKind, size: CGFloat) -> CGFloat {
        switch kind {
        case .clump:    return min(2.2, 0.85 + size * 0.16)
        case .leaf:     return 0.95
        case .petal:    return 0.80
        case .confetti: return 0.72
        case .rainDrop: return 0.26
        default:        return 0.42 + size * 0.08
        }
    }

    private func spawnImpactSplash(at point: CGPoint, kind: DesktopParticleKind) {
        let isMatrix = (kind == .matrixGlyph)
        let dropletCount = Int.random(in: 2...4)

        if ripples.count < 48 {
            ripples.append(
                RippleEffect(
                    x: point.x,
                    y: point.y + 1,
                    radius: 1.5,
                    maxRadius: isMatrix ? CGFloat.random(in: 10...16) : CGFloat.random(in: 9...17),
                    alpha: isMatrix ? 0.72 : 0.52,
                    r: isMatrix ? 0.20 : 0.75,
                    g: isMatrix ? 1.00 : 0.90,
                    b: isMatrix ? 0.54 : 1.00
                )
            )
        }

        for _ in 0..<dropletCount where particles.count < 580 {
            particles.append(
                DesktopParticle(
                    x: point.x + CGFloat.random(in: -3...3),
                    y: point.y + 1.5,
                    vx: CGFloat.random(in: -75...75),
                    vy: CGFloat.random(in: 55...145),
                    depth: 0.95,
                    size: isMatrix ? CGFloat.random(in: 1.8...3.2) : CGFloat.random(in: 1.5...2.8),
                    life: 0,
                    maxLife: CGFloat.random(in: 0.20...0.42),
                    r: isMatrix ? 0.35 : 0.78,
                    g: isMatrix ? 1.00 : 0.92,
                    b: isMatrix ? 0.62 : 1.00,
                    alpha: isMatrix ? 0.95 : 0.76,
                    kind: .splash,
                    secondaryHint: isMatrix ? 1 : 0
                )
            )
        }
    }

    // MARK: - Ripples, Pawprints & Cooldowns

    private func stepRipples(dt: CGFloat) {
        var i = 0
        while i < ripples.count {
            ripples[i].radius += (ripples[i].maxRadius - ripples[i].radius) * min(1.0, dt * 6.5) + dt * 26.0
            ripples[i].alpha -= dt * 1.75
            if ripples[i].alpha <= 0.02 || ripples[i].radius >= ripples[i].maxRadius {
                ripples.swapAt(i, ripples.count - 1)
                ripples.removeLast()
            } else {
                i += 1
            }
        }
    }

    private func stepPawprints(dt: CGFloat) {
        var i = 0
        while i < foxPawprints.count {
            foxPawprints[i].alpha -= dt * 0.14
            if foxPawprints[i].alpha <= 0.02 {
                foxPawprints.remove(at: i)
            } else {
                i += 1
            }
        }
    }

    // MARK: - Meteor Impact Glass Cracks (Windows & Monitor Glass / LCD Panel Damage)

    private func spawnMeteorImpact(at point: CGPoint, meteor: DesktopParticle, windows: [TrackedDesktopWindow]) {
        // ~48% strike the monitor glass/LCD directly (with green dead-pixel lines & LCD damage),
        // ~52% strike a visible window underneath!
        var hitWindow: TrackedDesktopWindow? = nil
        let preferMonitorGlass = Int.random(in: 0...99) < 48
        if !preferMonitorGlass {
            for win in windows {
                let insetFrame = win.frameInScreenLocal.insetBy(dx: 16, dy: 16)
                if insetFrame.contains(point) {
                    hitWindow = win
                    break
                }
            }
        }
        let isMonitorStrike = (hitWindow == nil)

        // Choose distinct visual break style for rich variety
        let style: MeteorImpactCrack.CrackStyle
        let roll = Int.random(in: 0...99)
        if isMonitorStrike {
            if roll < 46 {
                style = .lcdPanelBreak
            } else if roll < 70 {
                style = .spiderwebShatter
            } else if roll < 88 {
                style = .starburstSplit
            } else {
                style = .bullsEyeChip
            }
        } else {
            if roll < 44 {
                style = .spiderwebShatter
            } else if roll < 76 {
                style = .starburstSplit
            } else {
                style = .bullsEyeChip
            }
        }

        let baseRadius: CGFloat
        switch style {
        case .lcdPanelBreak:
            baseRadius = CGFloat.random(in: 68...112)
        case .spiderwebShatter:
            baseRadius = isMonitorStrike ? CGFloat.random(in: 62...102) : CGFloat.random(in: 48...82)
        case .starburstSplit:
            baseRadius = isMonitorStrike ? CGFloat.random(in: 76...124) : CGFloat.random(in: 56...94)
        case .bullsEyeChip:
            baseRadius = isMonitorStrike ? CGFloat.random(in: 52...84) : CGFloat.random(in: 40...68)
        }
        let radius = min(132.0, max(38.0, baseRadius * (0.82 + meteor.size * 0.05)))

        let rayCount: Int
        switch style {
        case .spiderwebShatter: rayCount = Int.random(in: 11...15)
        case .lcdPanelBreak:    rayCount = Int.random(in: 9...14)
        case .starburstSplit:   rayCount = Int.random(in: 7...10)
        case .bullsEyeChip:     rayCount = Int.random(in: 6...9)
        }

        var rays: [MeteorImpactCrack.FractureRay] = []
        rays.reserveCapacity(rayCount)

        let baseAngleOffset = CGFloat.random(in: 0...(2 * .pi))
        let stepAngle = (2.0 * .pi) / CGFloat(rayCount)

        for rIdx in 0..<rayCount {
            let angle = baseAngleOffset + CGFloat(rIdx) * stepAngle + CGFloat.random(in: -stepAngle * 0.30...stepAngle * 0.30)
            // Starburst has 2-3 dramatically sweeping main fracture splits
            let isLongSplit = (style == .starburstSplit && rIdx % 3 == 0) || (style == .lcdPanelBreak && rIdx % 4 == 0)
            let rayLen = radius * (isLongSplit ? CGFloat.random(in: 0.98...1.32) : CGFloat.random(in: 0.48...0.96))
            let segCount = isLongSplit ? Int.random(in: 5...7) : Int.random(in: 3...5)
            var pts: [CGPoint] = [.zero]
            pts.reserveCapacity(segCount + 1)

            var curAngle = angle
            for seg in 1...segCount {
                let frac = CGFloat(seg) / CGFloat(segCount)
                curAngle += CGFloat.random(in: -0.22...0.22)
                let dist = rayLen * frac
                pts.append(CGPoint(x: cos(curAngle) * dist, y: sin(curAngle) * dist))
            }

            // Secondary hairline fork branches (1-2 forks for realistic stress splitting)
            var branches: [[CGPoint]] = []
            let forkChance = (style == .bullsEyeChip) ? 48 : 76
            if Int.random(in: 0...99) < forkChance, pts.count >= 3 {
                let forkCount = (isLongSplit && pts.count >= 5) ? 2 : 1
                for _ in 0..<forkCount {
                    let forkIdx = Int.random(in: 1..<(pts.count - 1))
                    let origin = pts[forkIdx]
                    let forkSide: CGFloat = Bool.random() ? 1.0 : -1.0
                    let forkAngle = curAngle + forkSide * CGFloat.random(in: 0.32...0.85)
                    let forkLen = rayLen * CGFloat.random(in: 0.22...0.44)
                    let midPt = CGPoint(
                        x: origin.x + cos(forkAngle) * forkLen * 0.50,
                        y: origin.y + sin(forkAngle) * forkLen * 0.50
                    )
                    let endAngle = forkAngle + CGFloat.random(in: -0.28...0.28)
                    let endPt = CGPoint(
                        x: origin.x + cos(endAngle) * forkLen,
                        y: origin.y + sin(endAngle) * forkLen
                    )
                    branches.append([origin, midPt, endPt])
                }
            }

            rays.append(
                MeteorImpactCrack.FractureRay(
                    points: pts,
                    branches: branches,
                    width: isLongSplit ? CGFloat.random(in: 1.25...1.85) : CGFloat.random(in: 0.80...1.35)
                )
            )
        }

        // Build organic concentric spiderweb rings + realistic angled 3D glass wedge facets
        var webRings: [(CGPoint, CGPoint)] = []
        var facets: [MeteorImpactCrack.GlassFacet] = []

        let ringFractions: [CGFloat]
        switch style {
        case .spiderwebShatter: ringFractions = [0.16, 0.32, 0.50, 0.68, 0.84]
        case .lcdPanelBreak:    ringFractions = [0.18, 0.36, 0.56, 0.74]
        case .starburstSplit:   ringFractions = [0.16, 0.34, 0.52]
        case .bullsEyeChip:     ringFractions = [0.14, 0.26, 0.40]
        }

        var ringNodes: [[CGPoint]] = Array(repeating: [], count: ringFractions.count)
        for (ringIdx, frac) in ringFractions.enumerated() {
            var nodes: [CGPoint] = []
            nodes.reserveCapacity(rays.count)
            for i in 0..<rays.count {
                nodes.append(samplePolyline(rays[i].points, fraction: frac + CGFloat.random(in: -0.035...0.035)))
            }
            ringNodes[ringIdx] = nodes

            for i in 0..<rays.count {
                let skipChance: Int
                if ringIdx == 0 { skipChance = 8 }
                else if ringIdx == 1 { skipChance = 18 }
                else if ringIdx == 2 { skipChance = 32 }
                else { skipChance = 54 }
                if Int.random(in: 0...99) < skipChance { continue }

                let nextIdx = (i + 1) % rays.count
                let pA = nodes[i]
                let pB = nodes[nextIdx]
                webRings.append((pA, pB))

                // Populate shimmering angled glass shard facets between adjacent rings
                if ringIdx > 0 && Int.random(in: 0...99) < (style == .spiderwebShatter ? 52 : 36) {
                    let prevA = ringNodes[ringIdx - 1][i]
                    let prevB = ringNodes[ringIdx - 1][nextIdx]
                    let shade = Bool.random()
                        ? CGFloat.random(in: 0.08...0.24)   // Specular white-ice reflection facet
                        : -CGFloat.random(in: 0.07...0.20)  // Dark angled depth facet
                    facets.append(MeteorImpactCrack.GlassFacet(points: [prevA, pA, pB, prevB], shade: shade))
                }
            }
        }

        // Small jagged central crushed-glass impact crater polygon
        let craterSides = Int.random(in: 8...12)
        var craterPoly: [CGPoint] = []
        craterPoly.reserveCapacity(craterSides)
        let baseCraterR = max(5.0, radius * (style == .bullsEyeChip ? 0.14 : 0.105))
        for s in 0..<craterSides {
            let a = (CGFloat(s) / CGFloat(craterSides)) * 2.0 * .pi + CGFloat.random(in: -0.14...0.14)
            let cr = baseCraterR * CGFloat.random(in: 0.62...1.32)
            craterPoly.append(CGPoint(x: cos(a) * cr, y: sin(a) * cr))
        }

        // Micro-chipped glass dust flecks near impact crater
        var chipDots: [(CGPoint, CGFloat)] = []
        for _ in 0..<Int.random(in: 8...15) {
            let a = CGFloat.random(in: 0...(2 * .pi))
            let d = CGFloat.random(in: (baseCraterR * 0.9)...(radius * 0.42))
            chipDots.append((CGPoint(x: cos(a) * d, y: sin(a) * d), CGFloat.random(in: 0.8...2.0)))
        }

        // Bull's-eye concentric conchoidal rings
        let concentricRadii: [CGFloat] = (style == .bullsEyeChip)
            ? [baseCraterR * 1.35, baseCraterR * 1.95, baseCraterR * 2.65]
            : []

        // Monitor-only authentic broken LCD/OLED display damage:
        //   - Black liquid-crystal ink bleed blotch with oily iridescent pressure border
        //   - Iconic neon-green vertical dead-pixel line(s) + companion RGB/magenta/cyan subpixel scanlines
        //   - Corrupted RGB glitch micro-blocks near the puncture!
        var lcdInkBlotch: [CGPoint] = []
        var deadPixelLines: [MeteorImpactCrack.DeadPixelLine] = []
        var glitchBlocks: [MeteorImpactCrack.GlitchBlock] = []

        if isMonitorStrike {
            // 1. Irregular black LCD liquid-crystal bleed pool (most prominent on .lcdPanelBreak)
            if style == .lcdPanelBreak || (style == .starburstSplit && Int.random(in: 0...1) == 0) {
                let inkSides = Int.random(in: 10...14)
                let inkBaseR = radius * (style == .lcdPanelBreak ? CGFloat.random(in: 0.19...0.30) : CGFloat.random(in: 0.12...0.18))
                let stretchAngle = CGFloat.random(in: 0...(2 * .pi))
                let stretchX = CGFloat.random(in: 1.0...1.45)
                let stretchY = CGFloat.random(in: 0.72...1.12)
                for s in 0..<inkSides {
                    let a = (CGFloat(s) / CGFloat(inkSides)) * 2.0 * .pi
                    let rLocal = inkBaseR * CGFloat.random(in: 0.58...1.32)
                    let lx = cos(a) * rLocal * stretchX
                    let ly = sin(a) * rLocal * stretchY
                    let rx = lx * cos(stretchAngle) - ly * sin(stretchAngle)
                    let ry = lx * sin(stretchAngle) + ly * cos(stretchAngle)
                    lcdInkBlotch.append(CGPoint(x: rx, y: ry))
                }
            }

            // 2. Iconic neon-green vertical broken-monitor pixel line(s) + RGB neighbor scanlines!
            let wantsPixelLines = (style == .lcdPanelBreak) || (Int.random(in: 0...99) < 82)
            if wantsPixelLines {
                // Primary signature neon-green vertical OLED/LCD dead-pixel line!
                let primaryFull = (style == .lcdPanelBreak) || (Int.random(in: 0...99) < 75)
                deadPixelLines.append(
                    MeteorImpactCrack.DeadPixelLine(
                        isVertical: true,
                        offset: CGFloat.random(in: -2.0...2.0),
                        width: CGFloat.random(in: 1.2...2.0),
                        r: 0.08,
                        g: 1.00,
                        b: 0.28,
                        fullSpan: primaryFull,
                        extentNeg: CGFloat.random(in: 140...360),
                        extentPos: CGFloat.random(in: 140...360),
                        flickerPhase: CGFloat.random(in: 0...(2 * .pi)),
                        flickerRate: CGFloat.random(in: 14...28)
                    )
                )

                // Companion adjacent RGB / magenta / cyan / white subpixel columns (classic broken display look!)
                let companionPalette: [(CGFloat, CGFloat, CGFloat)] = [
                    (0.18, 1.00, 0.42), // Secondary green
                    (1.00, 0.14, 0.78), // Electric magenta
                    (0.06, 0.94, 1.00), // Bright cyan
                    (0.96, 1.00, 0.98)  // Stuck white subpixel
                ]
                let extraVCount = (style == .lcdPanelBreak) ? Int.random(in: 2...4) : Int.random(in: 1...2)
                for cIdx in 0..<extraVCount {
                    let col = companionPalette[(cIdx + Int.random(in: 0...3)) % companionPalette.count]
                    let side: CGFloat = (cIdx % 2 == 0) ? 1.0 : -1.0
                    let off = side * CGFloat.random(in: 2.2...13.0)
                    deadPixelLines.append(
                        MeteorImpactCrack.DeadPixelLine(
                            isVertical: true,
                            offset: off,
                            width: CGFloat.random(in: 0.75...1.35),
                            r: col.0,
                            g: col.1,
                            b: col.2,
                            fullSpan: cIdx == 0 && style == .lcdPanelBreak,
                            extentNeg: CGFloat.random(in: 70...280),
                            extentPos: CGFloat.random(in: 70...280),
                            flickerPhase: CGFloat.random(in: 0...(2 * .pi)),
                            flickerRate: CGFloat.random(in: 18...42)
                        )
                    )
                }

                // Occasional horizontal broken-scanline bar intersecting the puncture
                if style == .lcdPanelBreak || Int.random(in: 0...99) < 42 {
                    let horizCount = (style == .lcdPanelBreak) ? Int.random(in: 1...2) : 1
                    for hIdx in 0..<horizCount {
                        let isGreen = (hIdx == 0) || Bool.random()
                        deadPixelLines.append(
                            MeteorImpactCrack.DeadPixelLine(
                                isVertical: false,
                                offset: CGFloat.random(in: -8...8),
                                width: CGFloat.random(in: 0.85...1.5),
                                r: isGreen ? 0.10 : 1.0,
                                g: isGreen ? 1.00 : 0.20,
                                b: isGreen ? 0.34 : 0.84,
                                fullSpan: false,
                                extentNeg: CGFloat.random(in: 65...220),
                                extentPos: CGFloat.random(in: 65...220),
                                flickerPhase: CGFloat.random(in: 0...(2 * .pi)),
                                flickerRate: CGFloat.random(in: 20...38)
                            )
                        )
                    }
                }

                // Corrupted RGB micro-glitch pixel cluster right around the broken panel core
                let blockPalette: [(CGFloat, CGFloat, CGFloat)] = [
                    (0.08, 1.00, 0.30),
                    (1.00, 0.14, 0.74),
                    (0.08, 0.92, 1.00),
                    (1.00, 1.00, 1.00),
                    (0.04, 0.04, 0.06)
                ]
                let blockCount = (style == .lcdPanelBreak) ? Int.random(in: 7...13) : Int.random(in: 3...6)
                for _ in 0..<blockCount {
                    let col = blockPalette.randomElement() ?? (0.08, 1.0, 0.30)
                    glitchBlocks.append(
                        MeteorImpactCrack.GlitchBlock(
                            offsetX: CGFloat.random(in: -22...22),
                            offsetY: CGFloat.random(in: -22...22),
                            width: CGFloat.random(in: 2.0...11.0),
                            height: CGFloat.random(in: 1.5...4.5),
                            r: col.0,
                            g: col.1,
                            b: col.2,
                            flickerPhase: CGFloat.random(in: 0...(2 * .pi))
                        )
                    )
                }
            }
        }

        let crack = MeteorImpactCrack(
            windowID: hitWindow?.id ?? 0,
            style: style,
            x: point.x,
            y: point.y,
            windowOffsetX: hitWindow.map { point.x - $0.frameInScreenLocal.origin.x } ?? 0,
            windowOffsetY: hitWindow.map { point.y - $0.frameInScreenLocal.origin.y } ?? 0,
            radius: radius,
            age: 0,
            maxLife: CGFloat.random(in: 18.0...26.0),
            rays: rays,
            webRings: webRings,
            facets: facets,
            craterPolygon: craterPoly,
            lcdInkBlotch: lcdInkBlotch,
            deadPixelLines: deadPixelLines,
            glitchBlocks: glitchBlocks,
            chipDots: chipDots,
            concentricRingRadii: concentricRadii
        )
        meteorCracks.append(crack)

        // Keep at most 7 active cracks; gently accelerate fade-out of oldest if exceeded
        if meteorCracks.count > 7 {
            let excess = meteorCracks.count - 7
            for idx in 0..<excess {
                meteorCracks[idx].maxLife = min(meteorCracks[idx].maxLife, meteorCracks[idx].age + 1.4)
            }
        }

        // Expanding fiery shockwave + crisp glass stress ring
        if ripples.count < 54 {
            ripples.append(
                RippleEffect(
                    x: point.x,
                    y: point.y,
                    radius: 4.0,
                    maxRadius: radius * 1.45,
                    alpha: 0.85,
                    r: 1.0,
                    g: 0.72,
                    b: 0.34
                )
            )
            ripples.append(
                RippleEffect(
                    x: point.x,
                    y: point.y,
                    radius: 2.0,
                    maxRadius: radius * 0.85,
                    alpha: 0.72,
                    r: 0.88,
                    g: 0.96,
                    b: 1.0
                )
            )
        }

        // Burst of fiery meteor sparks + glittering glass shards + faint hot smoke wisp
        let sparkCount = Int.random(in: 14...20)
        for _ in 0..<sparkCount where particles.count < 640 {
            let angle = CGFloat.random(in: 0...(2 * .pi))
            let spd = CGFloat.random(in: 75...290)
            let isHot = Bool.random()
            particles.append(
                DesktopParticle(
                    x: point.x + CGFloat.random(in: -4...4),
                    y: point.y + CGFloat.random(in: -4...4),
                    vx: cos(angle) * spd + meteor.vx * 0.08,
                    vy: sin(angle) * spd + meteor.vy * 0.08,
                    depth: 1.0,
                    size: CGFloat.random(in: 2.0...4.6),
                    phase: CGFloat.random(in: 0...(2 * .pi)),
                    life: 0,
                    maxLife: CGFloat.random(in: 0.32...0.85),
                    r: 1.0,
                    g: isHot ? 0.90 : 0.52,
                    b: isHot ? 0.45 : 0.16,
                    alpha: 0.98,
                    kind: .sparkle,
                    secondaryHint: 0
                )
            )
        }

        let shardCount = Int.random(in: 8...13)
        for _ in 0..<shardCount where particles.count < 650 {
            let angle = CGFloat.random(in: 0...(2 * .pi))
            let spd = CGFloat.random(in: 60...210)
            particles.append(
                DesktopParticle(
                    x: point.x + CGFloat.random(in: -5...5),
                    y: point.y + CGFloat.random(in: -5...5),
                    vx: cos(angle) * spd,
                    vy: sin(angle) * spd + CGFloat.random(in: 20...95),
                    depth: 1.0,
                    size: CGFloat.random(in: 2.0...3.8),
                    life: 0,
                    maxLife: CGFloat.random(in: 0.55...1.25),
                    r: 0.88,
                    g: 0.96,
                    b: 1.0,
                    alpha: 0.90,
                    kind: .splash,
                    secondaryHint: 0
                )
            )
        }

        for _ in 0..<2 where particles.count < 650 {
            particles.append(
                DesktopParticle(
                    x: point.x + CGFloat.random(in: -5...5),
                    y: point.y + CGFloat.random(in: -3...5),
                    vx: currentWind * 24 + CGFloat.random(in: -14...14),
                    vy: CGFloat.random(in: 22...46),
                    depth: 0.95,
                    size: CGFloat.random(in: 8...14),
                    life: 0,
                    maxLife: CGFloat.random(in: 1.1...2.1),
                    r: 0.85,
                    g: 0.88,
                    b: 0.94,
                    alpha: 0.34,
                    kind: .smoke,
                    secondaryHint: 0
                )
            )
        }
    }

    private func samplePolyline(_ points: [CGPoint], fraction: CGFloat) -> CGPoint {
        guard points.count >= 2 else { return points.first ?? .zero }
        let clamped = max(0, min(1, fraction))
        let scaled = clamped * CGFloat(points.count - 1)
        let idx = min(points.count - 2, Int(floor(scaled)))
        let t = scaled - CGFloat(idx)
        let a = points[idx]
        let b = points[idx + 1]
        return CGPoint(x: a.x + (b.x - a.x) * t, y: a.y + (b.y - a.y) * t)
    }

    private func stepMeteorCracks(
        dt: CGFloat,
        windows: [TrackedDesktopWindow],
        prefs: DesktopAnimationsPreferences
    ) {
        guard !meteorCracks.isEmpty else { return }

        var windowLookup: [CGWindowID: TrackedDesktopWindow] = [:]
        windowLookup.reserveCapacity(windows.count)
        for win in windows {
            windowLookup[win.id] = win
        }

        var i = 0
        while i < meteorCracks.count {
            meteorCracks[i].age += dt
            if meteorCracks[i].age >= meteorCracks[i].maxLife {
                meteorCracks.remove(at: i)
                continue
            }

            if meteorCracks[i].windowID != 0 {
                if let win = windowLookup[meteorCracks[i].windowID] {
                    meteorCracks[i].x = win.frameInScreenLocal.origin.x + meteorCracks[i].windowOffsetX
                    meteorCracks[i].y = win.frameInScreenLocal.origin.y + meteorCracks[i].windowOffsetY

                    // Shaking a cracked window shakes loose tiny glittering glass dust!
                    if prefs.reactToWindowShake && win.shakeImpulse > 0.45 && frameCounter % 4 == 0 && particles.count < 640 {
                        let cx = meteorCracks[i].x + CGFloat.random(in: -14...14)
                        let cy = meteorCracks[i].y + CGFloat.random(in: -14...14)
                        particles.append(
                            DesktopParticle(
                                x: cx,
                                y: cy,
                                vx: CGFloat.random(in: -70...70),
                                vy: CGFloat.random(in: -20...45),
                                depth: 1.0,
                                size: CGFloat.random(in: 1.6...2.8),
                                life: 0,
                                maxLife: CGFloat.random(in: 0.45...0.95),
                                r: 0.90,
                                g: 0.97,
                                b: 1.0,
                                alpha: 0.82,
                                kind: .splash,
                                secondaryHint: 0
                            )
                        )
                    }
                } else {
                    // Window closed/minimized -> remove attached crack cleanly
                    meteorCracks.remove(at: i)
                    continue
                }
            }

            i += 1
        }
    }

    private func decayCooldowns(dt: CGFloat) {
        for key in Array(windowShakeCooldown.keys) {
            let next = (windowShakeCooldown[key] ?? 0) - dt
            if next <= 0 {
                windowShakeCooldown.removeValue(forKey: key)
            } else {
                windowShakeCooldown[key] = next
            }
        }
        for key in Array(windowJoltCooldown.keys) {
            let next = (windowJoltCooldown[key] ?? 0) - dt
            if next <= 0 {
                windowJoltCooldown.removeValue(forKey: key)
            } else {
                windowJoltCooldown[key] = next
            }
        }
    }
}
