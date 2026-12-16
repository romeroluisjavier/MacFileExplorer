import AppKit
import CoreGraphics
import CoreText
import Foundation

@MainActor
public final class DesktopAnimationOverlayView: NSView {

    // MARK: - Render Inputs

    public weak var engine: DesktopAnimationPhysicsEngine?
    public var preferences: DesktopAnimationsPreferences = .shared

    // MARK: - Cached CoreGraphics / CoreText Resources

    private let colorSpace = CGColorSpaceCreateDeviceRGB()
    private var matrixNormalLines: [String: CTLine] = [:]
    private var matrixHeadLines: [String: CTLine] = [:]
    private let matrixFont: CTFont = CTFontCreateWithName("Menlo-Bold" as CFString, 13.0, nil)

    // MARK: - Initialization

    public override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        configureLayer()
    }

    @available(*, unavailable)
    public required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    private func configureLayer() {
        wantsLayer = true
        layer?.drawsAsynchronously = true
        layer?.isOpaque = false
        layer?.backgroundColor = NSColor.clear.cgColor
    }

    public override var isOpaque: Bool { false }

    public override func hitTest(_ point: NSPoint) -> NSView? {
        nil
    }

    // MARK: - CoreGraphics 60 FPS Render Pipeline

    public override func draw(_ dirtyRect: NSRect) {
        guard let ctx = NSGraphicsContext.current?.cgContext,
              let engine else {
            return
        }

        let bounds = self.bounds
        guard bounds.width > 1 && bounds.height > 1 else { return }

        ctx.clear(dirtyRect)

        let prefs = self.preferences
        let tint = timeOfDayTint(clockHour: engine.clockHour, enabled: prefs.timeOfDayColorTint)
        let scene = prefs.weatherScene

        let allowGlobal = engine.allowGlobalEffectsOnDisplay

        // 1. Sky / Atmosphere Layer (Aurora, Ambient Stars, Storm Lightning) — only when weather is active
        if allowGlobal && prefs.weatherEnabled {
            if scene == .aurora {
                drawAuroraCurtains(ctx: ctx, bounds: bounds, phase: engine.auroraPhase, time: engine.elapsedTime)
                drawAmbientStars(ctx: ctx, bounds: bounds, stars: engine.ambientStars, time: engine.elapsedTime, baseAlpha: 0.72)
            } else if scene == .meteors {
                drawAmbientStars(ctx: ctx, bounds: bounds, stars: engine.ambientStars, time: engine.elapsedTime, baseAlpha: 0.85)
            } else if scene == .clearSky && isNighttime(clockHour: engine.clockHour) {
                drawAmbientStars(ctx: ctx, bounds: bounds, stars: engine.ambientStars, time: engine.elapsedTime, baseAlpha: 0.42)
            } else if scene == .aquarium {
                drawAquariumCaustics(ctx: ctx, bounds: bounds, time: engine.elapsedTime)
            } else if scene == .musicReactive {
                drawMusicReactiveEqualizer(ctx: ctx, bounds: bounds, time: engine.elapsedTime, bottomOffset: engine.bottomOffset)
            }

            if engine.lightningFlashAlpha > 0.005 {
                ctx.setFillColor(red: 0.84, green: 0.92, blue: 1.0, alpha: engine.lightningFlashAlpha)
                ctx.fill(bounds)
            }
        }

        // 2. Draped Window String Lights (back-to-front so frontmost windows stay crisp)
        if allowGlobal && prefs.stringLightsEnabled {
            drawWindowStringLights(
                ctx: ctx,
                windows: engine.trackedWindows,
                palette: prefs.stringLightsPalette,
                time: engine.elapsedTime
            )
        }

        // 3. Sculpted Window Drifts (with front-window occlusion clipping) & Bottom Screen Drift
        let windows = engine.trackedWindows
        for idx in stride(from: windows.count - 1, through: 0, by: -1) {
            let win = windows[idx]
            if let drift = engine.windowDrifts[win.id], drift.hasVisibleDrift {
                if idx > 0 {
                    ctx.saveGState()
                    let clipPath = CGMutablePath()
                    clipPath.addRect(bounds)
                    for frontIdx in 0..<idx {
                        clipPath.addRect(windows[frontIdx].frameInScreenLocal)
                    }
                    ctx.addPath(clipPath)
                    ctx.clip(using: .evenOdd)
                    drawDriftSurface(ctx: ctx, drift: drift, tint: tint, time: engine.elapsedTime, wind: engine.currentWind)
                    ctx.restoreGState()
                } else {
                    drawDriftSurface(ctx: ctx, drift: drift, tint: tint, time: engine.elapsedTime, wind: engine.currentWind)
                }
            }
        }
        if engine.bottomDrift.hasVisibleDrift {
            drawDriftSurface(ctx: ctx, drift: engine.bottomDrift, tint: tint, time: engine.elapsedTime, wind: engine.currentWind)
        }

        // 4. Desktop Toys & Fox Pawprints (independent toggle)
        if prefs.desktopToysEnabled && !engine.toyStates.isEmpty {
            drawFoxPawprints(ctx: ctx, pawprints: engine.foxPawprints)
            drawDesktopToys(ctx: ctx, engine: engine, prefs: prefs, tint: tint)
        }

        // 5. Impact & Cursor Ripples + Meteor Glass Impact Cracks
        drawRipples(ctx: ctx, ripples: engine.ripples)
        if !engine.meteorCracks.isEmpty {
            drawMeteorImpactCracks(ctx: ctx, cracks: engine.meteorCracks, windows: windows, bounds: bounds, time: engine.elapsedTime)
        }

        // 6. All Weather & Cursor Particles
        drawParticles(ctx: ctx, particles: engine.particles, tint: tint, time: engine.elapsedTime, lanternState: engine.toyStates[.lantern])

        // 7. Dedicated Orbiting Cursor Fireflies
        let showOrbitingFireflies = prefs.cursorAnimationEnabled && (
            prefs.cursorEffectStyle == .fireflies ||
            (prefs.cursorEffectStyle == .followWeather && prefs.weatherEnabled && scene == .fireflies)
        )
        if showOrbitingFireflies {
            drawOrbitingFireflies(ctx: ctx, fireflies: engine.cursorFireflies, time: engine.elapsedTime)
        }

        // 8. Formula 1 Race Cars, Broken Parts & Crash Explosions (windows & bottom track)
        if !engine.formula1Cars.isEmpty {
            drawFormula1Cars(ctx: ctx, cars: engine.formula1Cars, windows: windows, bounds: bounds, time: engine.elapsedTime)
        }
        if !engine.formula1Debris.isEmpty {
            drawFormula1Debris(ctx: ctx, debris: engine.formula1Debris)
        }
        if !engine.formula1Explosions.isEmpty {
            drawFormula1Explosions(ctx: ctx, explosions: engine.formula1Explosions)
        }

        // 9. Animated Snowcat Plough
        if let plough = engine.snowplough, plough.isActive {
            drawSnowplough(ctx: ctx, plough: plough)
        }
    }

    // MARK: - Time-of-Day Color Tinting

    private func isNighttime(clockHour: Double) -> Bool {
        clockHour < 5.75 || clockHour >= 20.25
    }

    private func timeOfDayTint(clockHour: Double, enabled: Bool) -> (r: CGFloat, g: CGFloat, b: CGFloat) {
        guard enabled else { return (1.0, 1.0, 1.0) }
        let h = clockHour.truncatingRemainder(dividingBy: 24.0)
        // Sunrise warm peach (5.5...8.5)
        if h >= 5.5 && h < 8.5 {
            let t = CGFloat(sin((h - 5.5) / 3.0 * .pi))
            return (1.0, 1.0 - 0.07 * t, 1.0 - 0.14 * t)
        }
        // Midday pure crisp white (8.5...16.5)
        if h >= 8.5 && h < 16.5 {
            return (1.0, 1.0, 1.0)
        }
        // Sunset warm amber-rose (16.5...20.0)
        if h >= 16.5 && h < 20.0 {
            let t = CGFloat(sin((h - 16.5) / 3.5 * .pi))
            return (1.0, 1.0 - 0.12 * t, 1.0 - 0.21 * t)
        }
        // Night cool moonlight ice-blue (20.0...5.5)
        return (0.85, 0.93, 1.0)
    }

    // MARK: - Aurora & Ambient Stars

    private func drawAuroraCurtains(ctx: CGContext, bounds: CGRect, phase: CGFloat, time: CGFloat) {
        let w = bounds.width
        let h = bounds.height
        let topY = h
        let bands: [(baseFrac: CGFloat, amp: CGFloat, freq: CGFloat, speed: CGFloat, r: CGFloat, g: CGFloat, b: CGFloat, alpha: CGFloat)] = [
            (0.68, 34, 0.0042, 1.00, 0.14, 0.96, 0.60, 0.24), // Emerald curtain
            (0.61, 42, 0.0031, -0.78, 0.16, 0.84, 0.98, 0.20), // Cyan curtain
            (0.74, 28, 0.0054, 1.32, 0.62, 0.34, 0.98, 0.17)  // Violet-magenta ribbon
        ]

        let stepX: CGFloat = 28.0
        for (idx, band) in bands.enumerated() {
            let baseY = h * band.baseFrac
            let path = CGMutablePath()
            path.move(to: CGPoint(x: 0, y: topY))

            var x: CGFloat = 0
            var firstBottom = true
            var bottomPoints: [CGPoint] = []
            while x <= w + stepX {
                let cx = min(w, x)
                let wave1 = sin(cx * band.freq + phase * band.speed + CGFloat(idx) * 1.6) * band.amp
                let wave2 = cos(cx * band.freq * 1.9 - phase * band.speed * 0.7) * (band.amp * 0.45)
                let by = baseY + wave1 + wave2
                bottomPoints.append(CGPoint(x: cx, y: by))
                if firstBottom {
                    firstBottom = false
                }
                x += stepX
            }

            if let lastPt = bottomPoints.last {
                path.addLine(to: CGPoint(x: w, y: topY))
                path.addLine(to: lastPt)
                for pt in bottomPoints.reversed().dropFirst() {
                    path.addLine(to: pt)
                }
            }
            path.closeSubpath()

            ctx.saveGState()
            ctx.addPath(path)
            ctx.clip()

            let shimmer = 0.85 + 0.15 * sin(time * 0.9 + CGFloat(idx) * 2.1)
            let colors = [
                CGColor(colorSpace: colorSpace, components: [band.r, band.g, band.b, 0.0])!,
                CGColor(colorSpace: colorSpace, components: [band.r, band.g, band.b, band.alpha * shimmer])!,
                CGColor(colorSpace: colorSpace, components: [band.r, band.g, band.b, band.alpha * 0.35 * shimmer])!,
                CGColor(colorSpace: colorSpace, components: [band.r, band.g, band.b, 0.0])!
            ] as CFArray
            let locs: [CGFloat] = [0.0, 0.32, 0.72, 1.0]
            if let gradient = CGGradient(colorsSpace: colorSpace, colors: colors, locations: locs) {
                ctx.drawLinearGradient(
                    gradient,
                    start: CGPoint(x: 0, y: baseY - band.amp * 1.4),
                    end: CGPoint(x: 0, y: topY),
                    options: [.drawsBeforeStartLocation, .drawsAfterEndLocation]
                )
            }
            ctx.restoreGState()
        }
    }

    private func drawAmbientStars(
        ctx: CGContext,
        bounds: CGRect,
        stars: [AmbientStar],
        time: CGFloat,
        baseAlpha: CGFloat
    ) {
        let w = bounds.width
        let h = bounds.height
        for star in stars {
            let x = star.nx * w
            let y = star.ny * h
            let twinkle = 0.35 + 0.65 * (0.5 + 0.5 * sin(time * star.twinkleSpeed + star.phase))
            let alpha = baseAlpha * twinkle
            let r = star.radius

            ctx.setFillColor(red: 0.94, green: 0.97, blue: 1.0, alpha: alpha)
            ctx.fillEllipse(in: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2))

            if r > 1.45 && twinkle > 0.72 {
                ctx.setStrokeColor(red: 0.95, green: 0.98, blue: 1.0, alpha: alpha * 0.65)
                ctx.setLineWidth(0.7)
                let arm = r * 2.5
                ctx.move(to: CGPoint(x: x - arm, y: y))
                ctx.addLine(to: CGPoint(x: x + arm, y: y))
                ctx.move(to: CGPoint(x: x, y: y - arm))
                ctx.addLine(to: CGPoint(x: x, y: y + arm))
                ctx.strokePath()
            }
        }
    }

    // MARK: - Draped Window String Lights

    private func drawWindowStringLights(
        ctx: CGContext,
        windows: [TrackedDesktopWindow],
        palette: DesktopStringLightsPalette,
        time: CGFloat
    ) {
        let colors = palette.rgbColors
        guard !colors.isEmpty else { return }

        // Draw back-to-front up to 6 largest/frontmost windows to stay clean and fast
        let maxLitWindows = min(windows.count, 6)
        for idx in stride(from: maxLitWindows - 1, through: 0, by: -1) {
            let win = windows[idx]
            let frame = win.frameInScreenLocal
            guard frame.width >= 150 else { continue }

            let startX = frame.minX + 14
            let endX = frame.maxX - 14
            let spanWidth = endX - startX
            guard spanWidth > 60 else { continue }

            let bulbSpacing: CGFloat = 34.0
            let bulbCount = max(3, Int(floor(spanWidth / bulbSpacing)) + 1)
            let actualSpacing = spanWidth / CGFloat(max(1, bulbCount - 1))
            let topY = win.topY - 1.5

            // Build draped catenary swags (every 4 bulbs creates a gentle scalloped drape)
            let wirePath = CGMutablePath()
            var bulbPositions: [(CGPoint, Int)] = []
            bulbPositions.reserveCapacity(bulbCount)

            for i in 0..<bulbCount {
                let bx = startX + CGFloat(i) * actualSpacing
                let swagPeriod: CGFloat = 4.0
                let localT = CGFloat(i).truncatingRemainder(dividingBy: swagPeriod) / swagPeriod
                // Parabolic catenary sag: 0 at anchors, ~11 pt at mid-swag
                let sag = 4.0 * localT * (1.0 - localT) * 11.5
                let by = topY - sag

                if i == 0 {
                    wirePath.move(to: CGPoint(x: bx, y: by))
                } else {
                    let prevX = startX + CGFloat(i - 1) * actualSpacing
                    let prevT = CGFloat(i - 1).truncatingRemainder(dividingBy: swagPeriod) / swagPeriod
                    let prevSag = 4.0 * prevT * (1.0 - prevT) * 11.5
                    let midX = (prevX + bx) * 0.5
                    let midY = topY - max(sag, prevSag) - 2.2
                    wirePath.addQuadCurve(to: CGPoint(x: bx, y: by), control: CGPoint(x: midX, y: midY))
                }
                bulbPositions.append((CGPoint(x: bx, y: by), i))
            }

            // Skip wire segments completely occluded? Draw subtle wire + skip occluded bulbs!
            ctx.saveGState()
            ctx.setStrokeColor(red: 0.14, green: 0.16, blue: 0.18, alpha: 0.58)
            ctx.setLineWidth(1.25)
            ctx.addPath(wirePath)
            ctx.strokePath()

            for (pos, bulbIdx) in bulbPositions {
                // Skip bulb if covered by a frontmost window
                var occluded = false
                if idx > 0 {
                    for frontIdx in 0..<idx {
                        if windows[frontIdx].frameInScreenLocal.contains(pos) {
                            occluded = true
                            break
                        }
                    }
                }
                if occluded { continue }

                let rgb = colors[(bulbIdx + Int(win.id % 7)) % colors.count]
                let twinkle = 0.68 + 0.32 * sin(time * 2.6 + CGFloat(bulbIdx) * 1.15 + CGFloat(win.id % 13))

                // Soft warm radial glow halo
                let glowRadius: CGFloat = 13.5 * (0.85 + 0.25 * twinkle)
                drawRadialGlow(
                    ctx: ctx,
                    center: CGPoint(x: pos.x, y: pos.y - 3.5),
                    radius: glowRadius,
                    r: rgb.0,
                    g: rgb.1,
                    b: rgb.2,
                    centerAlpha: 0.42 * twinkle
                )

                // Tiny dark bulb cap
                ctx.setFillColor(red: 0.16, green: 0.18, blue: 0.20, alpha: 0.85)
                ctx.fill(CGRect(x: pos.x - 1.6, y: pos.y - 2.2, width: 3.2, height: 2.6))

                // Colored bulb body (teardrop oval)
                let bulbRect = CGRect(x: pos.x - 2.8, y: pos.y - 7.8, width: 5.6, height: 6.4)
                ctx.setFillColor(red: rgb.0, green: rgb.1, blue: rgb.2, alpha: 0.94 * twinkle)
                ctx.fillEllipse(in: bulbRect)

                // Bright incandescent core highlight
                let coreRect = CGRect(x: pos.x - 1.3, y: pos.y - 6.0, width: 2.6, height: 3.0)
                ctx.setFillColor(red: 1.0, green: 1.0, blue: 0.96, alpha: 0.78 * twinkle)
                ctx.fillEllipse(in: coreRect)
            }
            ctx.restoreGState()
        }
    }

    // MARK: - Sculpted & Layered Drift Surfaces (Snow, Leaves, Petals, Confetti, Rainwater)

    private func drawDriftSurface(
        ctx: CGContext,
        drift: DriftSurface,
        tint: (r: CGFloat, g: CGFloat, b: CGFloat),
        time: CGFloat,
        wind: CGFloat
    ) {
        let count = drift.heights.count
        guard count >= 3 else { return }

        switch drift.colorStyle {
        case .leaves:
            drawLayeredLeavesDrift(ctx: ctx, drift: drift, tint: tint, time: time, wind: wind)
            return
        case .petals:
            drawLayeredPetalsDrift(ctx: ctx, drift: drift, tint: tint, time: time, wind: wind)
            return
        case .confetti:
            drawLayeredConfettiDrift(ctx: ctx, drift: drift, tint: tint, time: time, wind: wind)
            return
        case .rain, .storm:
            drawRainwaterCondensationDrift(ctx: ctx, drift: drift, tint: tint, time: time)
            return
        default:
            break
        }

        let inset: CGFloat = drift.isBottomSurface ? 0 : min(6.0, drift.width * 0.05)
        func clampedX(_ bucket: Int) -> CGFloat {
            let raw = drift.xPosition(forBucket: bucket)
            if drift.isBottomSurface { return raw }
            return min(drift.originX + drift.width - inset, max(drift.originX + inset, raw))
        }

        func overhangY(at x: CGFloat, height h: CGFloat) -> CGFloat {
            guard !drift.isBottomSurface && h > 1.6 else { return drift.baseY }
            let wave = 0.70 + 0.30 * sin(x * 0.09 + CGFloat(drift.id % 11))
            let drape = min(5.5, (h - 1.4) * 0.25) * wave
            return drift.baseY - drape
        }

        // Partition into contiguous non-empty snow patches so empty parts of a window NEVER render a line.
        let runs = visibleDriftRuns(heights: drift.heights, threshold: 0.22)
        guard !runs.isEmpty else { return }

        for run in runs {
            let lo = run.lowerBound
            let hi = run.upperBound
            guard hi - lo >= 2 else { continue }

            var patchMaxH: CGFloat = 0
            for idx in lo...hi {
                if drift.heights[idx] > patchMaxH { patchMaxH = drift.heights[idx] }
            }
            guard patchMaxH > 0.22 else { continue }

            let patchAlpha = min(1.0, patchMaxH / 2.2)

            let fillPath = CGMutablePath()
            let crestPath = CGMutablePath()

            let startX = clampedX(lo)
            let startH = (lo == 0 && drift.isBottomSurface) ? drift.heights[lo] : (drift.heights[lo] > 0.22 ? drift.heights[lo] : 0)
            let startY = drift.baseY + startH
            fillPath.move(to: CGPoint(x: startX, y: overhangY(at: startX, height: startH)))
            fillPath.addLine(to: CGPoint(x: startX, y: startY))
            crestPath.move(to: CGPoint(x: startX, y: startY))

            for i in (lo + 1)..<hi {
                let x1 = clampedX(i)
                let x2 = clampedX(i + 1)
                let h1 = drift.heights[i]
                let h2 = (i + 1 == hi && !(hi == count - 1 && drift.isBottomSurface))
                    ? (drift.heights[i + 1] > 0.22 ? drift.heights[i + 1] : 0)
                    : drift.heights[i + 1]
                let p1 = CGPoint(x: x1, y: drift.baseY + h1)
                let p2 = CGPoint(x: x2, y: drift.baseY + h2)
                let mid = CGPoint(x: (p1.x + p2.x) * 0.5, y: (p1.y + p2.y) * 0.5)
                fillPath.addQuadCurve(to: mid, control: p1)
                crestPath.addQuadCurve(to: mid, control: p1)
            }

            let endX = clampedX(hi)
            let endH = (hi == count - 1 && drift.isBottomSurface) ? drift.heights[hi] : (drift.heights[hi] > 0.22 ? drift.heights[hi] : 0)
            let endY = drift.baseY + endH
            fillPath.addLine(to: CGPoint(x: endX, y: endY))
            crestPath.addLine(to: CGPoint(x: endX, y: endY))

            // Return path along scalloped overhang underside (hugs window bezel naturally)
            if !drift.isBottomSurface {
                for i in stride(from: hi, through: lo + 1, by: -1) {
                    let x1 = clampedX(i)
                    let x2 = clampedX(i - 1)
                    let h1 = (i == hi && drift.heights[i] <= 0.22) ? 0 : drift.heights[i]
                    let h2 = (i - 1 == lo && drift.heights[i - 1] <= 0.22) ? 0 : drift.heights[i - 1]
                    let y1 = overhangY(at: x1, height: h1)
                    let y2 = overhangY(at: x2, height: h2)
                    let mid = CGPoint(x: (x1 + x2) * 0.5, y: (y1 + y2) * 0.5)
                    fillPath.addQuadCurve(to: mid, control: CGPoint(x: x1, y: y1))
                }
            }
            fillPath.addLine(to: CGPoint(x: startX, y: overhangY(at: startX, height: startH)))
            fillPath.closeSubpath()

            let gradMaxH = max(3.5, patchMaxH)

            // Subtle underside drop shadow (only appears once snow has real volume)
            let shadowAlpha = min(0.22, max(0, patchMaxH - 1.2) * 0.036)
            if shadowAlpha > 0.01 {
                ctx.saveGState()
                ctx.translateBy(x: 0, y: -1.8)
                ctx.addPath(fillPath)
                ctx.setFillColor(red: 0.06, green: 0.12, blue: 0.22, alpha: shadowAlpha)
                ctx.fillPath()
                ctx.restoreGState()
            }

            // Main sculpted snow gradient fill
            ctx.saveGState()
            ctx.addPath(fillPath)
            ctx.clip()

            let bottomColor: [CGFloat] = [0.78 * tint.r, 0.88 * tint.g, 0.98 * tint.b, 0.94 * patchAlpha]
            let midColor: [CGFloat]    = [0.95 * tint.r, 0.98 * tint.g, 1.00 * tint.b, 0.96 * patchAlpha]
            let topColor: [CGFloat]    = [1.00 * tint.r, 1.00 * tint.g, 1.00 * tint.b, 0.98 * patchAlpha]
            let colors = [
                CGColor(colorSpace: colorSpace, components: bottomColor)!,
                CGColor(colorSpace: colorSpace, components: midColor)!,
                CGColor(colorSpace: colorSpace, components: topColor)!
            ] as CFArray
            if let gradient = CGGradient(colorsSpace: colorSpace, colors: colors, locations: [0.0, 0.38, 1.0]) {
                ctx.drawLinearGradient(
                    gradient,
                    start: CGPoint(x: 0, y: drift.baseY - 4.0),
                    end: CGPoint(x: 0, y: drift.baseY + gradMaxH),
                    options: [.drawsBeforeStartLocation, .drawsAfterEndLocation]
                )
            }
            ctx.restoreGState()

            // Soft glossy top crest highlight — fades in smoothly ONLY on plush snow mounds (> 2.2 pt)
            let crestAlpha = min(0.80, max(0, (patchMaxH - 2.2) / 5.5))
            if crestAlpha > 0.02 {
                ctx.saveGState()
                ctx.addPath(crestPath)
                ctx.setStrokeColor(red: 1.0, green: 1.0, blue: 1.0, alpha: crestAlpha)
                ctx.setLineWidth(1.4)
                ctx.setLineCap(.round)
                ctx.strokePath()
                ctx.restoreGState()
            }
        }

        // Subtle twinkling snow glints on thick mounds
        ctx.saveGState()
        for i in stride(from: 2, to: count - 2, by: 4) {
            let h = drift.heights[i]
            guard h > 6.0 else { continue }
            let gx = clampedX(i)
            let gy = drift.baseY + h * 0.65
            let glint = 0.45 + 0.55 * sin(time * 2.4 + CGFloat(i) * 1.7 + CGFloat(drift.id % 9))
            if glint > 0.72 {
                drawSparkle4(
                    ctx: ctx,
                    x: gx,
                    y: gy,
                    radius: 2.2,
                    r: 1.0,
                    g: 1.0,
                    b: 1.0,
                    alpha: 0.75 * (glint - 0.5) * 2.0
                )
            }
        }
        ctx.restoreGState()
    }

    /// Splits a heightmap into contiguous non-empty spans (expanded by 1 tapered shoulder bucket on each side).
    private func visibleDriftRuns(heights: [CGFloat], threshold: CGFloat) -> [ClosedRange<Int>] {
        let n = heights.count
        guard n >= 3 else { return [] }
        var runs: [ClosedRange<Int>] = []
        var i = 0
        while i < n {
            if heights[i] > threshold {
                let start = max(0, i - 1)
                var j = i
                while j + 1 < n && heights[j + 1] > threshold {
                    j += 1
                }
                let end = min(n - 1, j + 1)
                if let last = runs.last, start <= last.upperBound {
                    runs[runs.count - 1] = last.lowerBound...max(last.upperBound, end)
                } else {
                    runs.append(start...end)
                }
                i = j + 1
            } else {
                i += 1
            }
        }
        return runs
    }

    /// Deterministic fast hash in `[0, 1)` for stable per-bucket leaf/petal/confetti placement.
    private func driftHash(_ a: Int, _ b: Int, _ c: Int) -> CGFloat {
        var h = UInt64(bitPattern: Int64(a)) &* 0x9E3779B97F4A7C15
        h ^= UInt64(bitPattern: Int64(b)) &* 0xBF58476D1CE4E5B9
        h ^= UInt64(bitPattern: Int64(c)) &* 0x94D049BB133111EB
        h ^= h >> 30
        h &*= 0xBF58476D1CE4E5B9
        h ^= h >> 27
        return CGFloat(h & 0xFFFF) / 65536.0
    }

    private func drawLayeredLeavesDrift(
        ctx: CGContext,
        drift: DriftSurface,
        tint: (r: CGFloat, g: CGFloat, b: CGFloat),
        time: CGFloat,
        wind: CGFloat
    ) {
        let palette: [(CGFloat, CGFloat, CGFloat)] = [
            (0.86, 0.22, 0.14), // Crimson maple
            (0.95, 0.44, 0.12), // Burnt orange
            (0.96, 0.68, 0.16), // Golden amber
            (0.78, 0.31, 0.10), // Russet
            (0.92, 0.56, 0.14), // Honey ochre
            (0.68, 0.17, 0.14)  // Deep burgundy
        ]

        let count = drift.heights.count
        let inset: CGFloat = drift.isBottomSurface ? 0 : min(8.0, drift.width * 0.05)
        let windAmp = min(0.11, 0.03 + abs(wind) * 0.06)
        let winSeed = Int(drift.id)

        // Subtle warm under-bed shadow only where piles get thick so deep beds look cozy and grounded
        for i in 1..<(count - 1) {
            let h = drift.heights[i]
            guard h > 3.8 else { continue }
            let bx = drift.isBottomSurface
                ? drift.xPosition(forBucket: i)
                : min(drift.originX + drift.width - inset, max(drift.originX + inset, drift.xPosition(forBucket: i)))
            let bedW = drift.bucketSpacing * 1.45
            let bedH = min(h * 0.72, 14.0)
            ctx.setFillColor(red: 0.34 * tint.r, green: 0.14 * tint.g, blue: 0.06 * tint.b, alpha: min(0.45, (h - 3.5) * 0.04))
            ctx.fillEllipse(in: CGRect(x: bx - bedW * 0.5, y: drift.baseY - 2.0, width: bedW, height: bedH))
        }

        // Draw layered overlapping autumn leaves from bottom layer upward
        for layer in 0..<5 {
            let layerThreshold = CGFloat(layer) * 3.8 + 0.55
            for i in 1..<(count - 1) {
                let h = drift.heights[i]
                guard h >= layerThreshold else { continue }

                let rawX = drift.xPosition(forBucket: i)
                let bx = drift.isBottomSurface
                    ? rawX
                    : min(drift.originX + drift.width - inset, max(drift.originX + inset, rawX))

                let u1 = driftHash(winSeed, i, layer * 7 + 1)
                let u2 = driftHash(winSeed, i, layer * 7 + 2)
                let u3 = driftHash(winSeed, i, layer * 7 + 3)
                let u4 = driftHash(winSeed, i, layer * 7 + 4)

                let growScale = min(1.0, (h - layerThreshold + 0.6) / 2.6)
                let leafSize = (5.4 + u1 * 3.8) * (0.68 + 0.32 * growScale)
                let jitterX = (u2 - 0.5) * drift.bucketSpacing * 0.95
                let baseLift = min(h - 1.0, CGFloat(layer) * 3.1 + u3 * 2.2)
                let drape = (!drift.isBottomSurface && layer == 0) ? -1.4 : 0.0
                let ly = drift.baseY + max(0, baseLift) + drape

                let rustle = sin(time * (1.8 + u4 * 1.4) + CGFloat(i) * 0.9 + CGFloat(layer)) * windAmp
                // Leaves rest horizontally/diagonally like real fallen leaves (~±50 deg from horizontal)
                let baseAngle = (.pi * 0.5) + (u4 - 0.5) * 1.45 + rustle
                let col = palette[Int(u1 * 97.0 + u3 * 13.0) % palette.count]
                // Lower layers slightly darker for realistic 3D overlap depth
                let depthShade: CGFloat = 0.78 + CGFloat(layer) * 0.055

                ctx.saveGState()
                ctx.translateBy(x: bx + jitterX, y: ly)
                ctx.rotate(by: baseAngle)

                // Soft leaf contact shadow
                ctx.setFillColor(red: 0.14, green: 0.06, blue: 0.02, alpha: 0.24 * growScale)
                ctx.fillEllipse(in: CGRect(x: -leafSize * 0.55, y: -leafSize * 0.95, width: leafSize * 1.1, height: leafSize * 1.75))

                let leafPath = CGMutablePath()
                leafPath.move(to: CGPoint(x: 0, y: leafSize))
                leafPath.addQuadCurve(to: CGPoint(x: 0, y: -leafSize * 0.80), control: CGPoint(x: leafSize * 0.92, y: leafSize * 0.14))
                leafPath.addQuadCurve(to: CGPoint(x: 0, y: leafSize), control: CGPoint(x: -leafSize * 0.92, y: leafSize * 0.14))
                leafPath.closeSubpath()

                ctx.setFillColor(
                    red: min(1.0, col.0 * depthShade * tint.r),
                    green: min(1.0, col.1 * depthShade * tint.g),
                    blue: min(1.0, col.2 * depthShade * tint.b),
                    alpha: 0.94 * growScale
                )
                ctx.addPath(leafPath)
                ctx.fillPath()

                // Delicate center vein & short stem
                ctx.setStrokeColor(red: col.0 * 0.55, green: col.1 * 0.48, blue: col.2 * 0.42, alpha: 0.72 * growScale)
                ctx.setLineWidth(0.75)
                ctx.move(to: CGPoint(x: 0, y: leafSize * 0.78))
                ctx.addLine(to: CGPoint(x: 0, y: -leafSize * 1.05))
                ctx.strokePath()
                ctx.restoreGState()
            }
        }
    }

    private func drawLayeredPetalsDrift(
        ctx: CGContext,
        drift: DriftSurface,
        tint: (r: CGFloat, g: CGFloat, b: CGFloat),
        time: CGFloat,
        wind: CGFloat
    ) {
        let palette: [(CGFloat, CGFloat, CGFloat)] = [
            (1.00, 0.78, 0.86), // Soft sakura pink
            (1.00, 0.87, 0.92), // Pale blush
            (0.99, 0.68, 0.80), // Rose petal
            (1.00, 0.94, 0.96), // Creamy white-pink
            (0.97, 0.74, 0.85)  // Pastel cherry
        ]

        let count = drift.heights.count
        let inset: CGFloat = drift.isBottomSurface ? 0 : min(8.0, drift.width * 0.05)
        let windAmp = min(0.14, 0.04 + abs(wind) * 0.08)
        let winSeed = Int(drift.id)

        // Subtle soft blush cushion underneath thick petal beds
        for i in 1..<(count - 1) {
            let h = drift.heights[i]
            guard h > 4.2 else { continue }
            let bx = drift.isBottomSurface
                ? drift.xPosition(forBucket: i)
                : min(drift.originX + drift.width - inset, max(drift.originX + inset, drift.xPosition(forBucket: i)))
            let bedW = drift.bucketSpacing * 1.4
            let bedH = min(h * 0.68, 12.0)
            ctx.setFillColor(red: 0.96 * tint.r, green: 0.68 * tint.g, blue: 0.80 * tint.b, alpha: min(0.32, (h - 4.0) * 0.03))
            ctx.fillEllipse(in: CGRect(x: bx - bedW * 0.5, y: drift.baseY - 1.5, width: bedW, height: bedH))
        }

        for layer in 0..<5 {
            let layerThreshold = CGFloat(layer) * 3.2 + 0.5
            for i in 1..<(count - 1) {
                let h = drift.heights[i]
                guard h >= layerThreshold else { continue }

                let rawX = drift.xPosition(forBucket: i)
                let bx = drift.isBottomSurface
                    ? rawX
                    : min(drift.originX + drift.width - inset, max(drift.originX + inset, rawX))

                let u1 = driftHash(winSeed, i, layer * 11 + 3)
                let u2 = driftHash(winSeed, i, layer * 11 + 5)
                let u3 = driftHash(winSeed, i, layer * 11 + 7)
                let u4 = driftHash(winSeed, i, layer * 11 + 9)

                let growScale = min(1.0, (h - layerThreshold + 0.5) / 2.2)
                let s = (4.4 + u1 * 3.0) * (0.70 + 0.30 * growScale)
                let jitterX = (u2 - 0.5) * drift.bucketSpacing * 0.95
                let baseLift = min(h - 0.8, CGFloat(layer) * 2.6 + u3 * 2.0)
                let ly = drift.baseY + max(0, baseLift) + ((!drift.isBottomSurface && layer == 0) ? -1.0 : 0.0)

                let flutter = sin(time * (2.1 + u4 * 1.5) + CGFloat(i) * 1.1 + CGFloat(layer)) * windAmp
                let angle = (u4 - 0.5) * 2.1 + flutter
                let col = palette[Int(u1 * 83.0 + u2 * 17.0) % palette.count]

                ctx.saveGState()
                ctx.translateBy(x: bx + jitterX, y: ly)
                ctx.rotate(by: angle)

                let petal = CGMutablePath()
                petal.move(to: CGPoint(x: 0, y: -s * 0.82))
                petal.addCurve(
                    to: CGPoint(x: -s * 0.24, y: s * 0.84),
                    control1: CGPoint(x: -s * 0.92, y: -s * 0.22),
                    control2: CGPoint(x: -s * 0.82, y: s * 0.72)
                )
                petal.addLine(to: CGPoint(x: 0, y: s * 0.58))
                petal.addLine(to: CGPoint(x: s * 0.24, y: s * 0.84))
                petal.addCurve(
                    to: CGPoint(x: 0, y: -s * 0.82),
                    control1: CGPoint(x: s * 0.82, y: s * 0.72),
                    control2: CGPoint(x: s * 0.92, y: -s * 0.22)
                )
                petal.closeSubpath()

                ctx.setFillColor(red: col.0 * tint.r, green: col.1 * tint.g, blue: col.2 * tint.b, alpha: 0.93 * growScale)
                ctx.addPath(petal)
                ctx.fillPath()

                ctx.setFillColor(red: 0.98, green: 0.52, blue: 0.68, alpha: 0.32 * growScale)
                ctx.fillEllipse(in: CGRect(x: -s * 0.20, y: -s * 0.52, width: s * 0.40, height: s * 0.44))
                ctx.restoreGState()
            }
        }
    }

    private func drawLayeredConfettiDrift(
        ctx: CGContext,
        drift: DriftSurface,
        tint: (r: CGFloat, g: CGFloat, b: CGFloat),
        time: CGFloat,
        wind: CGFloat
    ) {
        let palette: [(CGFloat, CGFloat, CGFloat)] = [
            (0.99, 0.34, 0.42), // Coral red
            (0.20, 0.84, 0.78), // Turquoise
            (1.00, 0.82, 0.18), // Sunshine yellow
            (0.66, 0.44, 0.99), // Vivid violet
            (0.32, 0.90, 0.56), // Mint green
            (1.00, 0.48, 0.76), // Magenta pink
            (0.28, 0.66, 1.00)  // Sky blue
        ]

        let count = drift.heights.count
        let inset: CGFloat = drift.isBottomSurface ? 0 : min(8.0, drift.width * 0.05)
        let winSeed = Int(drift.id)

        for layer in 0..<5 {
            let layerThreshold = CGFloat(layer) * 3.0 + 0.45
            for i in 1..<(count - 1) {
                let h = drift.heights[i]
                guard h >= layerThreshold else { continue }

                let rawX = drift.xPosition(forBucket: i)
                let bx = drift.isBottomSurface
                    ? rawX
                    : min(drift.originX + drift.width - inset, max(drift.originX + inset, rawX))

                let u1 = driftHash(winSeed, i, layer * 13 + 2)
                let u2 = driftHash(winSeed, i, layer * 13 + 4)
                let u3 = driftHash(winSeed, i, layer * 13 + 6)
                let u4 = driftHash(winSeed, i, layer * 13 + 8)

                let growScale = min(1.0, (h - layerThreshold + 0.5) / 2.0)
                let pieceW = (5.2 + u1 * 3.6) * (0.72 + 0.28 * growScale)
                let pieceH = (2.6 + u2 * 2.0) * (0.72 + 0.28 * growScale)
                let jitterX = (u2 - 0.5) * drift.bucketSpacing * 0.95
                let baseLift = min(h - 0.6, CGFloat(layer) * 2.5 + u3 * 1.9)
                let ly = drift.baseY + max(0, baseLift)
                let angle = (u4 - 0.5) * 2.6 + sin(time * 2.4 + CGFloat(i)) * min(0.08, abs(wind) * 0.05)
                let col = palette[Int(u1 * 71.0 + u3 * 19.0) % palette.count]

                ctx.saveGState()
                ctx.translateBy(x: bx + jitterX, y: ly)
                ctx.rotate(by: angle)
                ctx.setFillColor(red: col.0 * tint.r, green: col.1 * tint.g, blue: col.2 * tint.b, alpha: 0.95 * growScale)
                ctx.fill(CGRect(x: -pieceW * 0.5, y: -pieceH * 0.5, width: pieceW, height: pieceH))
                if u3 > 0.55 {
                    ctx.setFillColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 0.34 * growScale)
                    ctx.fill(CGRect(x: -pieceW * 0.45, y: 0, width: pieceW * 0.9, height: pieceH * 0.42))
                }
                ctx.restoreGState()
            }
        }
    }

    private func drawRainwaterCondensationDrift(
        ctx: CGContext,
        drift: DriftSurface,
        tint: (r: CGFloat, g: CGFloat, b: CGFloat),
        time: CGFloat
    ) {
        let count = drift.heights.count
        guard count >= 3 else { return }
        let inset: CGFloat = drift.isBottomSurface ? 0 : min(8.0, drift.width * 0.05)
        func clampedX(_ bucket: Int) -> CGFloat {
            let raw = drift.xPosition(forBucket: bucket)
            if drift.isBottomSurface { return raw }
            return min(drift.originX + drift.width - inset, max(drift.originX + inset, raw))
        }

        // 1. Localized soft translucent water micro-puddles ONLY where rain actually landed (never a full-width line)
        let runs = visibleDriftRuns(heights: drift.heights, threshold: 0.35)
        ctx.saveGState()
        for run in runs {
            let lo = run.lowerBound
            let hi = run.upperBound
            guard hi - lo >= 2 else { continue }

            var patchMaxH: CGFloat = 0
            for idx in lo...hi {
                if drift.heights[idx] > patchMaxH { patchMaxH = drift.heights[idx] }
            }
            guard patchMaxH > 0.65 else { continue }

            let fillPath = CGMutablePath()
            let topArc = CGMutablePath()
            let startX = clampedX(lo)
            fillPath.move(to: CGPoint(x: startX, y: drift.baseY))
            topArc.move(to: CGPoint(x: startX, y: drift.baseY))

            for i in (lo + 1)..<hi {
                let x1 = clampedX(i)
                let x2 = clampedX(i + 1)
                let h1 = min(3.4, max(0, drift.heights[i] - 0.35) * 0.62)
                let h2 = (i + 1 == hi) ? 0 : min(3.4, max(0, drift.heights[i + 1] - 0.35) * 0.62)
                let p1 = CGPoint(x: x1, y: drift.baseY + h1)
                let p2 = CGPoint(x: x2, y: drift.baseY + h2)
                let mid = CGPoint(x: (p1.x + p2.x) * 0.5, y: (p1.y + p2.y) * 0.5)
                fillPath.addQuadCurve(to: mid, control: p1)
                topArc.addQuadCurve(to: mid, control: p1)
            }

            let endX = clampedX(hi)
            fillPath.addLine(to: CGPoint(x: endX, y: drift.baseY))
            fillPath.closeSubpath()
            topArc.addLine(to: CGPoint(x: endX, y: drift.baseY))

            let fillAlpha = min(0.28, (patchMaxH - 0.55) * 0.09)
            ctx.addPath(fillPath)
            ctx.setFillColor(red: 0.66 * tint.r, green: 0.87 * tint.g, blue: 1.0 * tint.b, alpha: fillAlpha)
            ctx.fillPath()

            // Delicate specular glint only on the top curve of deeper wet patches (never stroking baseY!)
            let sheenAlpha = min(0.38, max(0, (patchMaxH - 1.35) * 0.16))
            if sheenAlpha > 0.02 {
                ctx.addPath(topArc)
                ctx.setStrokeColor(red: 0.94, green: 0.99, blue: 1.0, alpha: sheenAlpha)
                ctx.setLineWidth(0.95)
                ctx.setLineCap(.round)
                ctx.strokePath()
            }
        }

        // 2. Organic scattered glistening water beads sitting on top of the window edge & hanging beneath
        let winSeed = Int(drift.id)
        for i in 1..<(count - 1) {
            let h = drift.heights[i]
            guard h > 0.30 else { continue }

            let u1 = driftHash(winSeed, i, 17)
            let u2 = driftHash(winSeed, i, 29)
            let bx = clampedX(i) + (u1 - 0.5) * drift.bucketSpacing * 0.78

            // Surface water bead dome resting on top edge (grows organically as rain lands here)
            if u1 > 0.28 {
                let beadAlpha = min(0.62, (h - 0.25) * 0.32)
                let beadW = min(6.2, 2.2 + h * 0.95 + u2 * 1.4)
                let beadH = min(3.4, 1.2 + h * 0.52)
                ctx.setFillColor(red: 0.72 * tint.r, green: 0.90 * tint.g, blue: 1.0 * tint.b, alpha: beadAlpha)
                ctx.fillEllipse(in: CGRect(x: bx - beadW * 0.5, y: drift.baseY - 0.3, width: beadW, height: beadH))
                ctx.setFillColor(red: 1.0, green: 1.0, blue: 1.0, alpha: beadAlpha * 0.95)
                let spec = max(0.9, beadH * 0.34)
                ctx.fillEllipse(in: CGRect(x: bx - beadW * 0.18, y: drift.baseY + beadH * 0.42, width: spec, height: spec))
            }

            // Hanging teardrop water beads along the underside once moisture builds up locally
            if h > 1.25 && u2 > 0.52 {
                let pulse = 0.88 + 0.12 * sin(time * 2.2 + CGFloat(i) * 1.3)
                let grow = min(1.0, (h - 1.25) / 1.4)
                let dropW = min(4.2, (1.6 + h * 0.52) * pulse) * grow
                let dropH = dropW * 1.35
                let by = drift.baseY - dropH * 0.82
                ctx.setFillColor(red: 0.72 * tint.r, green: 0.90 * tint.g, blue: 1.0 * tint.b, alpha: 0.56 * grow)
                ctx.fillEllipse(in: CGRect(x: bx - dropW * 0.5, y: by, width: dropW, height: dropH))
                ctx.setFillColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 0.86 * grow)
                ctx.fillEllipse(in: CGRect(x: bx - dropW * 0.18, y: by + dropH * 0.52, width: dropW * 0.34, height: dropW * 0.34))
            }
        }
        ctx.restoreGState()
    }

    // MARK: - Meteor Impact Glass Cracks (Windows & Monitor Glass / LCD Panel Break)

    private func drawMeteorImpactCracks(
        ctx: CGContext,
        cracks: [MeteorImpactCrack],
        windows: [TrackedDesktopWindow],
        bounds: CGRect,
        time: CGFloat
    ) {
        for crack in cracks {
            if crack.windowID != 0,
               let winIdx = windows.firstIndex(where: { $0.id == crack.windowID }) {
                ctx.saveGState()
                // Clip crack inside its own window AND behind any frontmost overlapping windows
                let winFrame = windows[winIdx].frameInScreenLocal
                ctx.clip(to: winFrame)
                if winIdx > 0 {
                    let occludePath = CGMutablePath()
                    occludePath.addRect(bounds)
                    for frontIdx in 0..<winIdx {
                        occludePath.addRect(windows[frontIdx].frameInScreenLocal)
                    }
                    ctx.addPath(occludePath)
                    ctx.clip(using: .evenOdd)
                }
                drawSingleMeteorCrack(ctx: ctx, crack: crack, bounds: bounds, time: time)
                ctx.restoreGState()
            } else if crack.windowID == 0 {
                // Direct monitor glass/LCD strike renders above all windows
                drawSingleMeteorCrack(ctx: ctx, crack: crack, bounds: bounds, time: time)
            }
        }
    }

    private func drawSingleMeteorCrack(
        ctx: CGContext,
        crack: MeteorImpactCrack,
        bounds: CGRect,
        time: CGFloat
    ) {
        let remaining = crack.maxLife - crack.age
        guard remaining > 0 else { return }

        // Snap-out fracture growth in 90ms; gentle self-healing fade over final 3.2s
        let grow = min(1.0, crack.age / 0.09)
        let lineGrow = min(1.0, crack.age / 0.14)
        let fade = min(1.0, remaining / 3.2)
        let alpha = fade
        let isMonitorStrike = (crack.windowID == 0)

        // 0. Iconic broken-monitor dead-pixel lines (green OLED/LCD failure line + RGB subpixel scanlines)
        // Drawn in screen space so full-height lines reach cleanly from bottom to top of the monitor!
        if isMonitorStrike && !crack.deadPixelLines.isEmpty {
            ctx.saveGState()
            for line in crack.deadPixelLines {
                let flickerWave = sin(time * line.flickerRate + line.flickerPhase)
                // Occasional sharp electrical glitch dip, mostly solid bright neon line
                let flicker: CGFloat = (flickerWave > -0.82) ? (0.86 + 0.14 * flickerWave) : 0.32
                let lineAlpha = alpha * flicker

                if line.isVertical {
                    let lx = crack.x + line.offset
                    let topTarget = line.fullSpan ? bounds.maxY : min(bounds.maxY, crack.y + line.extentPos)
                    let botTarget = line.fullSpan ? bounds.minY : max(bounds.minY, crack.y - line.extentNeg)
                    let yHi = crack.y + (topTarget - crack.y) * lineGrow
                    let yLo = crack.y - (crack.y - botTarget) * lineGrow
                    let rect = CGRect(x: lx - line.width * 0.5, y: yLo, width: line.width, height: max(1, yHi - yLo))

                    // Subtle neon glow bloom around the green/RGB stuck pixel column
                    let glowRect = rect.insetBy(dx: -line.width * 1.6, dy: 0)
                    ctx.setFillColor(red: line.r, green: line.g, blue: line.b, alpha: 0.22 * lineAlpha)
                    ctx.fill(glowRect)

                    // Crisp 1-2px bright razor-sharp stuck pixel line
                    ctx.setFillColor(red: line.r, green: line.g, blue: line.b, alpha: 0.94 * lineAlpha)
                    ctx.fill(rect)

                    // Hot white core on primary green line for authentic OLED luminosity
                    if line.width >= 1.2 {
                        let coreRect = CGRect(x: lx - 0.35, y: yLo, width: 0.70, height: max(1, yHi - yLo))
                        ctx.setFillColor(red: 0.88, green: 1.0, blue: 0.92, alpha: 0.58 * lineAlpha)
                        ctx.fill(coreRect)
                    }
                } else {
                    let ly = crack.y + line.offset
                    let rightTarget = line.fullSpan ? bounds.maxX : min(bounds.maxX, crack.x + line.extentPos)
                    let leftTarget = line.fullSpan ? bounds.minX : max(bounds.minX, crack.x - line.extentNeg)
                    let xHi = crack.x + (rightTarget - crack.x) * lineGrow
                    let xLo = crack.x - (crack.x - leftTarget) * lineGrow
                    let rect = CGRect(x: xLo, y: ly - line.width * 0.5, width: max(1, xHi - xLo), height: line.width)

                    ctx.setFillColor(red: line.r, green: line.g, blue: line.b, alpha: 0.20 * lineAlpha)
                    ctx.fill(rect.insetBy(dx: 0, dy: -line.width * 1.4))
                    ctx.setFillColor(red: line.r, green: line.g, blue: line.b, alpha: 0.88 * lineAlpha)
                    ctx.fill(rect)
                }
            }
            ctx.restoreGState()
        }

        ctx.saveGState()
        ctx.translateBy(x: crack.x, y: crack.y)
        ctx.scaleBy(x: grow, y: grow)

        // 1. Brief incandescent impact flash (0...0.28s)
        if crack.age < 0.28 {
            let flash = max(0, 1.0 - crack.age / 0.28)
            drawRadialGlow(
                ctx: ctx,
                center: .zero,
                radius: crack.radius * (1.20 + (1.0 - flash) * 0.45),
                r: 1.0,
                g: 0.88,
                b: 0.56,
                centerAlpha: 0.70 * flash * flash
            )
        }

        // 2. Shimmering 3D angled glass shard facets (catching specular reflection & shadow!)
        for facet in crack.facets where facet.points.count >= 3 {
            let fPath = CGMutablePath()
            fPath.move(to: facet.points[0])
            for pt in facet.points.dropFirst() {
                fPath.addLine(to: pt)
            }
            fPath.closeSubpath()
            if facet.shade >= 0 {
                ctx.setFillColor(red: 0.90, green: 0.96, blue: 1.0, alpha: facet.shade * alpha)
            } else {
                ctx.setFillColor(red: 0.04, green: 0.07, blue: 0.14, alpha: abs(facet.shade) * alpha)
            }
            ctx.addPath(fPath)
            ctx.fillPath()
        }

        // 3. Monitor LCD black liquid-crystal bleed blotch with oily iridescent pressure rim
        if isMonitorStrike && crack.lcdInkBlotch.count >= 4 {
            let inkPath = CGMutablePath()
            inkPath.move(to: crack.lcdInkBlotch[0])
            for i in 1..<crack.lcdInkBlotch.count {
                let prev = crack.lcdInkBlotch[i - 1]
                let cur = crack.lcdInkBlotch[i]
                let mid = CGPoint(x: (prev.x + cur.x) * 0.5, y: (prev.y + cur.y) * 0.5)
                inkPath.addQuadCurve(to: mid, control: prev)
            }
            if let last = crack.lcdInkBlotch.last {
                inkPath.addQuadCurve(to: crack.lcdInkBlotch[0], control: last)
            }
            inkPath.closeSubpath()

            // Outer iridescent rainbow LCD pressure halo (magenta/purple/cyan oily sheen)
            ctx.saveGState()
            ctx.addPath(inkPath)
            ctx.setStrokeColor(red: 0.78, green: 0.20, blue: 0.96, alpha: 0.48 * alpha)
            ctx.setLineWidth(4.5)
            ctx.strokePath()

            ctx.addPath(inkPath)
            ctx.setStrokeColor(red: 0.10, green: 0.92, blue: 0.88, alpha: 0.42 * alpha)
            ctx.setLineWidth(2.2)
            ctx.strokePath()

            // Deep dead liquid-crystal black ink pool
            ctx.addPath(inkPath)
            ctx.setFillColor(red: 0.02, green: 0.02, blue: 0.04, alpha: 0.86 * alpha)
            ctx.fillPath()
            ctx.restoreGState()
        }

        // 4. Corrupted RGB glitch pixel micro-blocks near broken monitor impact
        if isMonitorStrike && !crack.glitchBlocks.isEmpty {
            for blk in crack.glitchBlocks {
                let pulse = 0.65 + 0.35 * sin(time * 22.0 + blk.flickerPhase)
                ctx.setFillColor(red: blk.r, green: blk.g, blue: blk.b, alpha: 0.88 * pulse * alpha)
                ctx.fill(CGRect(x: blk.offsetX, y: blk.offsetY, width: blk.width, height: blk.height))
            }
        }

        // 5. Cooling molten ember glow at impact crater (0...2.4s)
        if crack.age < 2.4 {
            let heat = max(0, 1.0 - crack.age / 2.4)
            drawRadialGlow(
                ctx: ctx,
                center: .zero,
                radius: max(18.0, crack.radius * 0.38),
                r: 1.0,
                g: 0.46 + 0.34 * heat,
                b: 0.14 + 0.20 * heat,
                centerAlpha: 0.58 * heat * alpha
            )
        }

        // 6. Bull's-eye concentric conchoidal glass rings (for .bullsEyeChip variety)
        if !crack.concentricRingRadii.isEmpty {
            for (rIdx, ringR) in crack.concentricRingRadii.enumerated() {
                let rect = CGRect(x: -ringR, y: -ringR, width: ringR * 2, height: ringR * 2)
                let ringFade = (1.0 - CGFloat(rIdx) * 0.22) * alpha
                ctx.setStrokeColor(red: 0.04, green: 0.08, blue: 0.14, alpha: 0.36 * ringFade)
                ctx.setLineWidth(1.3)
                ctx.strokeEllipse(in: rect.offsetBy(dx: 0.8, dy: -0.8))

                ctx.setStrokeColor(red: 0.90, green: 0.96, blue: 1.0, alpha: 0.68 * ringFade)
                ctx.setLineWidth(0.95)
                ctx.strokeEllipse(in: rect)
            }
        }

        // 7. Build fracture line paths (primary rays, hairline forks & spiderweb rings)
        let primaryPath = CGMutablePath()
        let hairlinePath = CGMutablePath()
        let innerGlintPath = CGMutablePath()

        for ray in crack.rays {
            guard ray.points.count >= 2 else { continue }
            primaryPath.move(to: ray.points[0])
            for pt in ray.points.dropFirst() {
                primaryPath.addLine(to: pt)
            }
            innerGlintPath.move(to: ray.points[0])
            innerGlintPath.addLine(to: ray.points[1])

            for branch in ray.branches where branch.count >= 2 {
                hairlinePath.move(to: branch[0])
                for pt in branch.dropFirst() {
                    hairlinePath.addLine(to: pt)
                }
            }
        }

        for (pA, pB) in crack.webRings {
            hairlinePath.move(to: pA)
            hairlinePath.addLine(to: pB)
        }

        ctx.setLineCap(.round)
        ctx.setLineJoin(.round)

        // Pass A — Dark depth shadow offset (razor sharp on light backgrounds & white windows!)
        ctx.saveGState()
        ctx.translateBy(x: 0.95, y: -0.95)
        ctx.setStrokeColor(red: 0.04, green: 0.07, blue: 0.14, alpha: 0.56 * alpha)
        ctx.setLineWidth(1.65)
        ctx.addPath(primaryPath)
        ctx.strokePath()

        ctx.setStrokeColor(red: 0.05, green: 0.09, blue: 0.16, alpha: 0.40 * alpha)
        ctx.setLineWidth(0.95)
        ctx.addPath(hairlinePath)
        ctx.strokePath()
        ctx.restoreGState()

        // Pass B — Subtle chromatic prismatic glass dispersion on monitor strikes (cyan/magenta refraction)
        if isMonitorStrike {
            ctx.saveGState()
            ctx.translateBy(x: -0.65, y: 0.45)
            ctx.setStrokeColor(red: 0.15, green: 0.94, blue: 1.0, alpha: 0.34 * alpha)
            ctx.setLineWidth(1.1)
            ctx.addPath(primaryPath)
            ctx.strokePath()

            ctx.translateBy(x: 1.2, y: -0.3)
            ctx.setStrokeColor(red: 1.0, green: 0.24, blue: 0.82, alpha: 0.24 * alpha)
            ctx.setLineWidth(0.95)
            ctx.addPath(innerGlintPath)
            ctx.strokePath()
            ctx.restoreGState()
        }

        // Pass C — Crisp icy glass refraction highlight (shines clearly on dark backgrounds!)
        ctx.setStrokeColor(red: 0.92, green: 0.97, blue: 1.0, alpha: 0.90 * alpha)
        ctx.setLineWidth(1.15)
        ctx.addPath(primaryPath)
        ctx.strokePath()

        ctx.setStrokeColor(red: 0.86, green: 0.94, blue: 1.0, alpha: 0.68 * alpha)
        ctx.setLineWidth(0.75)
        ctx.addPath(hairlinePath)
        ctx.strokePath()

        // Extra bright specular root near the crater
        ctx.setStrokeColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 0.94 * alpha)
        ctx.setLineWidth(1.5)
        ctx.addPath(innerGlintPath)
        ctx.strokePath()

        // 8. Micro-chipped white glass dust flecks scattered near impact center
        for (dotPt, dotR) in crack.chipDots {
            ctx.setFillColor(red: 0.95, green: 0.98, blue: 1.0, alpha: 0.76 * alpha)
            ctx.fillEllipse(in: CGRect(x: dotPt.x - dotR, y: dotPt.y - dotR, width: dotR * 2, height: dotR * 2))
        }

        // 9. Frosted crushed-glass impact crater center
        if crack.craterPolygon.count >= 3 {
            let craterPath = CGMutablePath()
            craterPath.move(to: crack.craterPolygon[0])
            for pt in crack.craterPolygon.dropFirst() {
                craterPath.addLine(to: pt)
            }
            craterPath.closeSubpath()

            // Frosted crushed white-blue glass fill
            ctx.setFillColor(red: 0.92, green: 0.97, blue: 1.0, alpha: (isMonitorStrike && !crack.lcdInkBlotch.isEmpty ? 0.36 : 0.56) * alpha)
            ctx.addPath(craterPath)
            ctx.fillPath()

            // Sharp bright rim around impact pit
            ctx.setStrokeColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 0.92 * alpha)
            ctx.setLineWidth(1.05)
            ctx.addPath(craterPath)
            ctx.strokePath()

            // Punctured core (glows molten orange right after impact, cools to dark chip hole)
            let pitR = max(2.4, crack.radius * 0.044)
            let heat = max(0, 1.0 - crack.age / 2.2)
            if heat > 0.05 {
                ctx.setFillColor(red: 1.0, green: 0.68 + 0.30 * heat, blue: 0.25 + 0.45 * heat, alpha: (0.78 + 0.22 * heat) * alpha)
            } else {
                ctx.setFillColor(red: 0.06, green: 0.09, blue: 0.14, alpha: 0.78 * alpha)
            }
            ctx.fillEllipse(in: CGRect(x: -pitR, y: -pitR, width: pitR * 2, height: pitR * 2))
        }

        ctx.restoreGState()
    }

    // MARK: - Animated Desktop Toys

    private func drawFoxPawprints(ctx: CGContext, pawprints: [FoxPawprint]) {
        for paw in pawprints {
            ctx.setFillColor(red: 0.56, green: 0.66, blue: 0.78, alpha: paw.alpha * 0.55)
            ctx.fillEllipse(in: CGRect(x: paw.x - 2.2, y: paw.y - 1.2, width: 4.4, height: 2.4))
            let dir: CGFloat = paw.facingRight ? 1 : -1
            ctx.fillEllipse(in: CGRect(x: paw.x + dir * 2.8 - 1.0, y: paw.y + 0.6, width: 2.0, height: 1.5))
            ctx.fillEllipse(in: CGRect(x: paw.x + dir * 2.8 - 1.0, y: paw.y - 1.8, width: 2.0, height: 1.5))
        }
    }

    private func drawDesktopToys(
        ctx: CGContext,
        engine: DesktopAnimationPhysicsEngine,
        prefs: DesktopAnimationsPreferences,
        tint: (r: CGFloat, g: CGFloat, b: CGFloat)
    ) {
        let time = engine.elapsedTime
        if let state = engine.toyStates[.pineTree] {
            drawPineTreeToy(ctx: ctx, state: state, time: time, tint: tint)
        }
        if let state = engine.toyStates[.cabin] {
            drawCabinToy(ctx: ctx, state: state, time: time, tint: tint)
        }
        if let state = engine.toyStates[.lantern] {
            drawLanternToy(ctx: ctx, state: state, time: time)
        }
        if let state = engine.toyStates[.cargoShip] {
            drawCargoShipToy(
                ctx: ctx,
                state: state,
                containers: engine.cargoContainers,
                shards: engine.cargoShards,
                time: time
            )
        }
        if let state = engine.toyStates[.snowman] {
            drawSnowmanToy(ctx: ctx, state: state, tint: tint)
        }
        if let state = engine.toyStates[.fox] {
            drawFoxToy(ctx: ctx, state: state)
        }
    }

    private func drawPineTreeToy(
        ctx: CGContext,
        state: DesktopToyRuntimeState,
        time: CGFloat,
        tint: (r: CGFloat, g: CGFloat, b: CGFloat)
    ) {
        ctx.saveGState()
        ctx.translateBy(x: state.x, y: state.y)

        // Subtle ground shadow (stays flat while pine sways)
        ctx.setFillColor(red: 0.08, green: 0.14, blue: 0.22, alpha: 0.20)
        ctx.fillEllipse(in: CGRect(x: -22, y: -3, width: 44, height: 7))

        ctx.rotate(by: state.wobbleAngle)

        // Wooden trunk
        ctx.setFillColor(red: 0.42, green: 0.25, blue: 0.14, alpha: 0.98)
        ctx.fill(CGRect(x: -5.5, y: 0, width: 11, height: 15))

        // Three lush evergreen tiers with snow caps
        let tiers: [(baseY: CGFloat, halfW: CGFloat, h: CGFloat, gShade: CGFloat)] = [
            (11, 28, 28, 0.34),
            (27, 23, 25, 0.40),
            (42, 17, 23, 0.46)
        ]
        for tier in tiers {
            let tri = CGMutablePath()
            tri.move(to: CGPoint(x: 0, y: tier.baseY + tier.h))
            tri.addLine(to: CGPoint(x: -tier.halfW, y: tier.baseY))
            tri.addQuadCurve(to: CGPoint(x: tier.halfW, y: tier.baseY), control: CGPoint(x: 0, y: tier.baseY - 4))
            tri.closeSubpath()
            ctx.setFillColor(red: 0.10, green: tier.gShade, blue: 0.22, alpha: 0.98)
            ctx.addPath(tri)
            ctx.fillPath()

            // Snow dusting along top boughs
            let cap = CGMutablePath()
            cap.move(to: CGPoint(x: 0, y: tier.baseY + tier.h))
            cap.addLine(to: CGPoint(x: -tier.halfW * 0.56, y: tier.baseY + tier.h * 0.42))
            cap.addQuadCurve(
                to: CGPoint(x: 0, y: tier.baseY + tier.h * 0.50),
                control: CGPoint(x: -tier.halfW * 0.28, y: tier.baseY + tier.h * 0.34)
            )
            cap.addQuadCurve(
                to: CGPoint(x: tier.halfW * 0.56, y: tier.baseY + tier.h * 0.42),
                control: CGPoint(x: tier.halfW * 0.28, y: tier.baseY + tier.h * 0.34)
            )
            cap.closeSubpath()
            ctx.setFillColor(red: 0.96 * tint.r, green: 0.98 * tint.g, blue: 1.0 * tint.b, alpha: 0.92)
            ctx.addPath(cap)
            ctx.fillPath()
        }

        // Twinkling colored baubles (glow extra bright when mouse brushes tree!)
        let excite = state.interactionEnergy
        let baubles: [(CGFloat, CGFloat, CGFloat, CGFloat, CGFloat)] = [
            (-12, 18, 0.98, 0.26, 0.30),
            (10, 21, 1.00, 0.80, 0.18),
            (-2, 26, 0.28, 0.78, 1.00),
            (-9, 36, 1.00, 0.78, 0.22),
            (9, 34, 0.96, 0.32, 0.42),
            (-5, 48, 0.38, 0.94, 0.62),
            (6, 46, 1.00, 0.48, 0.76)
        ]
        for (idx, b) in baubles.enumerated() {
            let tw = min(1.3, (0.72 + 0.28 * sin(time * 3.1 + CGFloat(idx) * 1.4)) + excite * 0.35)
            drawRadialGlow(ctx: ctx, center: CGPoint(x: b.0, y: b.1), radius: 6.5 + excite * 3.0, r: b.2, g: b.3, b: b.4, centerAlpha: min(0.75, 0.38 * tw))
            ctx.setFillColor(red: b.2, green: b.3, blue: b.4, alpha: 0.96)
            ctx.fillEllipse(in: CGRect(x: b.0 - 2.6, y: b.1 - 2.6, width: 5.2, height: 5.2))
            ctx.setFillColor(red: 1.0, green: 1.0, blue: 1.0, alpha: min(1.0, 0.75 * tw))
            ctx.fillEllipse(in: CGRect(x: b.0 - 1.1, y: b.1 + 0.2, width: 1.6, height: 1.6))
        }

        // Golden glowing 5-point star on top
        let starY: CGFloat = 67.5
        let starPulse = 0.82 + 0.18 * sin(time * 2.4) + excite * 0.32
        drawRadialGlow(ctx: ctx, center: CGPoint(x: 0, y: starY), radius: 13.0 + excite * 7.0, r: 1.0, g: 0.86, b: 0.26, centerAlpha: min(0.88, 0.55 * starPulse))
        drawStar5(ctx: ctx, center: CGPoint(x: 0, y: starY), outerR: 6.8 + excite * 1.0, innerR: 3.0)
        ctx.setFillColor(red: 1.0, green: 0.88, blue: 0.32, alpha: 0.98)
        ctx.fillPath()

        ctx.restoreGState()
    }

    private func drawCabinToy(
        ctx: CGContext,
        state: DesktopToyRuntimeState,
        time: CGFloat,
        tint: (r: CGFloat, g: CGFloat, b: CGFloat)
    ) {
        ctx.saveGState()
        ctx.translateBy(x: state.x, y: state.y)

        // Ground shadow
        ctx.setFillColor(red: 0.08, green: 0.12, blue: 0.20, alpha: 0.22)
        ctx.fillEllipse(in: CGRect(x: -36, y: -3, width: 72, height: 8))

        // Subtle cozy bounce when brushed with mouse
        ctx.translateBy(x: 0, y: state.hopHeight)

        // Warm glow spill from cabin windows (brightens warmly when mouse approaches!)
        let warmth = state.interactionEnergy
        let flicker = 0.90 + 0.10 * sin(time * 4.2) * cos(time * 2.7)
        drawRadialGlow(ctx: ctx, center: CGPoint(x: -14, y: 18), radius: 26 + warmth * 14, r: 1.0, g: 0.74, b: 0.28, centerAlpha: (0.24 + warmth * 0.26) * flicker)
        drawRadialGlow(ctx: ctx, center: CGPoint(x: 15, y: 18), radius: 26 + warmth * 14, r: 1.0, g: 0.74, b: 0.28, centerAlpha: (0.24 + warmth * 0.26) * flicker)

        // Brick chimney (matches smoke origin at x + 22, y + 58)
        ctx.setFillColor(red: 0.56, green: 0.26, blue: 0.22, alpha: 0.98)
        ctx.fill(CGRect(x: 16, y: 36, width: 11, height: 22))
        ctx.setFillColor(red: 0.96 * tint.r, green: 0.98 * tint.g, blue: 1.0 * tint.b, alpha: 0.95)
        ctx.fill(CGRect(x: 14.5, y: 56, width: 14, height: 3.5))

        // Main timber cabin body
        ctx.setFillColor(red: 0.45, green: 0.27, blue: 0.15, alpha: 0.98)
        ctx.fill(CGRect(x: -30, y: 0, width: 60, height: 33))

        // Horizontal log shading stripes
        ctx.setStrokeColor(red: 0.30, green: 0.17, blue: 0.09, alpha: 0.65)
        ctx.setLineWidth(1.1)
        for ly in stride(from: CGFloat(5), to: 32, by: 5.5) {
            ctx.move(to: CGPoint(x: -30, y: ly))
            ctx.addLine(to: CGPoint(x: 30, y: ly))
        }
        ctx.strokePath()

        // Cute wooden front door
        ctx.setFillColor(red: 0.31, green: 0.18, blue: 0.10, alpha: 0.98)
        ctx.fill(CGRect(x: -5.5, y: 0, width: 11, height: 19))
        ctx.setFillColor(red: 0.96, green: 0.78, blue: 0.32, alpha: 0.95)
        ctx.fillEllipse(in: CGRect(x: 2.2, y: 8.2, width: 2.2, height: 2.2))

        // Glowing paned windows
        let windowRects = [
            CGRect(x: -22, y: 12, width: 12, height: 11),
            CGRect(x: 10, y: 12, width: 12, height: 11)
        ]
        for wr in windowRects {
            ctx.setFillColor(red: 1.0, green: min(1.0, 0.84 + warmth * 0.12), blue: min(1.0, 0.42 + warmth * 0.25), alpha: min(1.0, (0.94 + warmth * 0.06) * flicker))
            ctx.fill(wr)
            ctx.setStrokeColor(red: 0.30, green: 0.17, blue: 0.09, alpha: 0.95)
            ctx.setLineWidth(1.2)
            ctx.stroke(wr)
            ctx.move(to: CGPoint(x: wr.midX, y: wr.minY))
            ctx.addLine(to: CGPoint(x: wr.midX, y: wr.maxY))
            ctx.move(to: CGPoint(x: wr.minX, y: wr.midY))
            ctx.addLine(to: CGPoint(x: wr.maxX, y: wr.midY))
            ctx.strokePath()
        }

        // Pitched dark timber roof
        let roof = CGMutablePath()
        roof.move(to: CGPoint(x: -36, y: 31))
        roof.addLine(to: CGPoint(x: 0, y: 55))
        roof.addLine(to: CGPoint(x: 36, y: 31))
        roof.closeSubpath()
        ctx.setFillColor(red: 0.28, green: 0.16, blue: 0.11, alpha: 0.98)
        ctx.addPath(roof)
        ctx.fillPath()

        // Thick cozy snow blanket on roof
        let roofSnow = CGMutablePath()
        roofSnow.move(to: CGPoint(x: -37, y: 32))
        roofSnow.addLine(to: CGPoint(x: 0, y: 57.5))
        roofSnow.addLine(to: CGPoint(x: 37, y: 32))
        roofSnow.addQuadCurve(to: CGPoint(x: 31, y: 29.5), control: CGPoint(x: 35, y: 28))
        roofSnow.addLine(to: CGPoint(x: 0, y: 50.5))
        roofSnow.addLine(to: CGPoint(x: -31, y: 29.5))
        roofSnow.addQuadCurve(to: CGPoint(x: -37, y: 32), control: CGPoint(x: -35, y: 28))
        roofSnow.closeSubpath()
        ctx.setFillColor(red: 0.97 * tint.r, green: 0.99 * tint.g, blue: 1.0 * tint.b, alpha: 0.97)
        ctx.addPath(roofSnow)
        ctx.fillPath()

        ctx.restoreGState()
    }

    private func drawLanternToy(ctx: CGContext, state: DesktopToyRuntimeState, time: CGFloat) {
        ctx.saveGState()
        ctx.translateBy(x: state.x, y: state.y)

        let sway = state.wobbleAngle
        let flare = state.interactionEnergy
        let flicker = 0.88 + 0.12 * sin(time * 6.5) * cos(time * 3.7)

        // Large warm golden lantern glow halo (tracks pendulum swing & brightens on brush!)
        let lampCenter = CGPoint(x: 11 + sin(sway) * 14, y: 47 - cos(sway) * 14)
        drawRadialGlow(ctx: ctx, center: lampCenter, radius: 64 + flare * 24, r: 1.0, g: 0.72, b: 0.24, centerAlpha: (0.30 + flare * 0.22) * flicker)
        drawRadialGlow(ctx: ctx, center: lampCenter, radius: 24 + flare * 10, r: 1.0, g: 0.86, b: 0.42, centerAlpha: (0.52 + flare * 0.28) * flicker)

        // Dark wrought-iron shepherd's post
        ctx.setStrokeColor(red: 0.18, green: 0.20, blue: 0.24, alpha: 0.96)
        ctx.setLineWidth(3.0)
        ctx.setLineCap(.round)
        let post = CGMutablePath()
        post.move(to: CGPoint(x: 0, y: 0))
        post.addLine(to: CGPoint(x: 0, y: 48))
        post.addQuadCurve(to: CGPoint(x: 11, y: 47), control: CGPoint(x: 5, y: 56))
        ctx.addPath(post)
        ctx.strokePath()

        // Base plate
        ctx.setFillColor(red: 0.18, green: 0.20, blue: 0.24, alpha: 0.96)
        ctx.fill(CGRect(x: -7, y: 0, width: 14, height: 3.5))

        // Hanging lantern housing with real spring pendulum swing
        ctx.saveGState()
        ctx.translateBy(x: 11, y: 47)
        ctx.rotate(by: sway)

        // Chain link
        ctx.setStrokeColor(red: 0.22, green: 0.24, blue: 0.28, alpha: 0.95)
        ctx.setLineWidth(1.3)
        ctx.move(to: .zero)
        ctx.addLine(to: CGPoint(x: 0, y: -5))
        ctx.strokePath()

        // Lantern cap
        ctx.setFillColor(red: 0.18, green: 0.20, blue: 0.24, alpha: 0.98)
        let cap = CGMutablePath()
        cap.move(to: CGPoint(x: -7, y: -8))
        cap.addLine(to: CGPoint(x: 0, y: -4))
        cap.addLine(to: CGPoint(x: 7, y: -8))
        cap.closeSubpath()
        ctx.addPath(cap)
        ctx.fillPath()

        // Warm glass body
        let glassRect = CGRect(x: -5.5, y: -20, width: 11, height: 12)
        ctx.setFillColor(red: 1.0, green: min(1.0, 0.84 + flare * 0.12), blue: min(1.0, 0.36 + flare * 0.28), alpha: min(1.0, (0.94 + flare * 0.06) * flicker))
        ctx.fill(glassRect)

        // Inner bright candle flame
        ctx.setFillColor(red: 1.0, green: 0.98, blue: 0.82, alpha: 0.98)
        ctx.fillEllipse(in: CGRect(x: -2.2, y: -17.5, width: 4.4, height: 6.5))

        // Lantern frame & bottom
        ctx.setStrokeColor(red: 0.18, green: 0.20, blue: 0.24, alpha: 0.95)
        ctx.setLineWidth(1.3)
        ctx.stroke(glassRect)
        ctx.setFillColor(red: 0.18, green: 0.20, blue: 0.24, alpha: 0.98)
        ctx.fill(CGRect(x: -6.5, y: -22, width: 13, height: 2.5))

        ctx.restoreGState()
        ctx.restoreGState()
    }

    // MARK: - Container Ship & Interactive Shipping Containers Renderer

    private func drawCargoShipToy(
        ctx: CGContext,
        state: DesktopToyRuntimeState,
        containers: [CargoContainerState],
        shards: [CargoContainerShard],
        time: CGFloat
    ) {
        // 1. Ship hull, bridge superstructure & funnel (tilted smoothly by live wave/mouse rocking)
        ctx.saveGState()
        ctx.translateBy(x: state.x, y: state.y)
        ctx.rotate(by: state.wobbleAngle)

        // Soft ocean water shadow beneath hull
        ctx.setFillColor(red: 0.04, green: 0.14, blue: 0.26, alpha: 0.28)
        ctx.fillEllipse(in: CGRect(x: -88, y: -3.5, width: 176, height: 8.5))

        // Lower red maritime anti-fouling hull band
        let lowerHull = CGMutablePath()
        lowerHull.move(to: CGPoint(x: -84, y: 6.5))
        lowerHull.addLine(to: CGPoint(x: -74, y: 0.5))
        lowerHull.addLine(to: CGPoint(x: 72, y: 0.5))
        lowerHull.addLine(to: CGPoint(x: 79, y: 6.5))
        lowerHull.closeSubpath()
        ctx.setFillColor(red: 0.74, green: 0.18, blue: 0.16, alpha: 0.98)
        ctx.addPath(lowerHull)
        ctx.fillPath()

        // Upper dark navy-slate cargo ship hull with flared bow
        let upperHull = CGMutablePath()
        upperHull.move(to: CGPoint(x: -84, y: 6.5))
        upperHull.addLine(to: CGPoint(x: -91, y: 18.5)) // Flared bow tip
        upperHull.addLine(to: CGPoint(x: -68, y: 18.5))
        upperHull.addLine(to: CGPoint(x: -64, y: 16.5)) // Cargo deck rail step
        upperHull.addLine(to: CGPoint(x: 76, y: 16.5))
        upperHull.addLine(to: CGPoint(x: 81, y: 14.5))
        upperHull.addLine(to: CGPoint(x: 79, y: 6.5))
        upperHull.closeSubpath()
        ctx.setFillColor(red: 0.13, green: 0.18, blue: 0.26, alpha: 0.99)
        ctx.addPath(upperHull)
        ctx.fillPath()

        // Crisp white Plimsoll waterline stripe
        ctx.setStrokeColor(red: 0.94, green: 0.96, blue: 0.99, alpha: 0.88)
        ctx.setLineWidth(1.2)
        ctx.move(to: CGPoint(x: -83.5, y: 6.8))
        ctx.addLine(to: CGPoint(x: 78.5, y: 6.8))
        ctx.strokePath()

        // Subtle deck coaming lip along cargo bay
        ctx.setFillColor(red: 0.88, green: 0.90, blue: 0.93, alpha: 0.95)
        ctx.fill(CGRect(x: -68, y: 16.2, width: 102, height: 1.8))

        // Stern white accommodation & bridge superstructure
        ctx.setFillColor(red: 0.94, green: 0.96, blue: 0.98, alpha: 0.99)
        ctx.fill(CGRect(x: 34, y: 16.5, width: 32, height: 22.0))
        // Upper bridge wing overhang
        ctx.fill(CGRect(x: 30, y: 34.0, width: 38, height: 6.2))

        // Bridge navigation glass strip (glows warmly)
        ctx.setFillColor(red: 0.18, green: 0.28, blue: 0.40, alpha: 0.96)
        ctx.fill(CGRect(x: 32, y: 35.4, width: 22, height: 3.2))
        ctx.setFillColor(red: 1.0, green: 0.86, blue: 0.42, alpha: 0.85)
        for px in [CGFloat(38), 44, 50, 56] {
            ctx.fill(CGRect(x: px, y: 27.5, width: 3.2, height: 2.6))
            ctx.fill(CGRect(x: px, y: 21.5, width: 3.2, height: 2.6))
        }

        // Red & black maritime funnel smokestack (matches smoke origin at x + 56, y + 46)
        ctx.setFillColor(red: 0.86, green: 0.22, blue: 0.18, alpha: 0.98)
        ctx.fill(CGRect(x: 52, y: 39.5, width: 8.5, height: 7.5))
        ctx.setFillColor(red: 0.14, green: 0.15, blue: 0.18, alpha: 0.98)
        ctx.fill(CGRect(x: 52, y: 44.8, width: 8.5, height: 2.4))

        // Radar mast & blinking red navigation beacon
        ctx.setStrokeColor(red: 0.78, green: 0.82, blue: 0.88, alpha: 0.96)
        ctx.setLineWidth(1.3)
        ctx.move(to: CGPoint(x: 42, y: 40.2))
        ctx.addLine(to: CGPoint(x: 42, y: 52.0))
        ctx.move(to: CGPoint(x: 37.5, y: 47.0))
        ctx.addLine(to: CGPoint(x: 46.5, y: 47.0))
        ctx.strokePath()
        let beaconBlink = 0.45 + 0.55 * sin(time * 5.2)
        drawRadialGlow(ctx: ctx, center: CGPoint(x: 42, y: 52.8), radius: 7.0, r: 1.0, g: 0.24, b: 0.20, centerAlpha: 0.65 * beaconBlink)
        ctx.setFillColor(red: 1.0, green: 0.26, blue: 0.22, alpha: 0.98)
        ctx.fillEllipse(in: CGRect(x: 40.5, y: 51.3, width: 3.0, height: 3.0))

        ctx.restoreGState()

        // 2. Subtle animated ocean waves lapping in front of hull waterline
        ctx.saveGState()
        let wavePath = CGMutablePath()
        let waveStartX = state.x - 94
        let waveEndX = state.x + 88
        wavePath.move(to: CGPoint(x: waveStartX, y: state.y + 1.5))
        var wx = waveStartX
        while wx <= waveEndX {
            let wy = state.y + 1.8 + sin((wx - state.x) * 0.11 - time * 3.8) * 1.9
            wavePath.addLine(to: CGPoint(x: wx, y: wy))
            wx += 8.0
        }
        ctx.setStrokeColor(red: 0.56, green: 0.84, blue: 1.0, alpha: 0.55)
        ctx.setLineWidth(2.0)
        ctx.setLineCap(.round)
        ctx.addPath(wavePath)
        ctx.strokePath()
        ctx.restoreGState()

        // 3. Draw all intact & detached ISO shipping containers
        for container in containers {
            drawSingleCargoContainer(ctx: ctx, container: container)
        }

        // 4. Draw broken corrugated steel panels & spilled wooden cargo crates
        for shard in shards {
            drawCargoShard(ctx: ctx, shard: shard)
        }
    }

    private func drawSingleCargoContainer(ctx: CGContext, container: CargoContainerState) {
        let w = container.width
        let h = container.height
        let alpha = container.fadeIn

        ctx.saveGState()
        ctx.translateBy(x: container.x, y: container.y)
        ctx.rotate(by: container.rotation)
        ctx.setAlpha(alpha)

        let rect = CGRect(x: -w * 0.5, y: -h * 0.5, width: w, height: h)

        // Subtle contact shadow
        ctx.setFillColor(red: 0.05, green: 0.08, blue: 0.14, alpha: 0.26)
        ctx.fill(CGRect(x: -w * 0.5 + 1.0, y: -h * 0.5 - 1.2, width: w, height: h))

        // Main steel container body
        ctx.setFillColor(red: container.r, green: container.g, blue: container.b, alpha: 0.98)
        ctx.fill(rect)

        // Top highlight bevel
        ctx.setFillColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 0.22)
        ctx.fill(CGRect(x: -w * 0.5, y: h * 0.5 - 2.0, width: w, height: 2.0))

        // Vertical corrugated steel ribs
        ctx.setStrokeColor(red: container.r * 0.62, green: container.g * 0.62, blue: container.b * 0.62, alpha: 0.72)
        ctx.setLineWidth(1.0)
        var rx = -w * 0.5 + 3.5
        while rx < w * 0.5 - 2.5 {
            ctx.move(to: CGPoint(x: rx, y: -h * 0.5 + 1.4))
            ctx.addLine(to: CGPoint(x: rx, y: h * 0.5 - 1.4))
            rx += 3.6
        }
        ctx.strokePath()

        // Crisp dark maritime frame border & corner ISO castings
        ctx.setStrokeColor(red: 0.10, green: 0.12, blue: 0.16, alpha: 0.72)
        ctx.setLineWidth(0.95)
        ctx.stroke(rect)

        // Tiny white shipping line logo stencil bar
        ctx.setFillColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 0.78)
        ctx.fill(CGRect(x: -w * 0.34, y: -1.2, width: w * 0.36, height: 2.0))

        // Visible dent & jagged stress crack if container has been struck hard!
        if container.damage >= 0.35 {
            ctx.setStrokeColor(red: 0.12, green: 0.10, blue: 0.10, alpha: 0.90)
            ctx.setLineWidth(1.3)
            ctx.move(to: CGPoint(x: -3.5, y: h * 0.45))
            ctx.addLine(to: CGPoint(x: 0.5, y: 0.5))
            ctx.addLine(to: CGPoint(x: -1.8, y: -2.5))
            ctx.addLine(to: CGPoint(x: 2.8, y: -h * 0.45))
            ctx.strokePath()

            ctx.setStrokeColor(red: 1.0, green: 0.92, blue: 0.72, alpha: 0.65)
            ctx.setLineWidth(0.75)
            ctx.move(to: CGPoint(x: -2.8, y: h * 0.42))
            ctx.addLine(to: CGPoint(x: 1.2, y: 0.2))
            ctx.strokePath()
        }

        ctx.restoreGState()
    }

    private func drawCargoShard(ctx: CGContext, shard: CargoContainerShard) {
        let remaining = shard.maxLife - shard.age
        guard remaining > 0 else { return }
        let alpha = min(1.0, remaining / 0.65)
        let w = shard.width
        let h = shard.height

        ctx.saveGState()
        ctx.translateBy(x: shard.x, y: shard.y)
        ctx.rotate(by: shard.rotation)
        ctx.setAlpha(alpha)

        let rect = CGRect(x: -w * 0.5, y: -h * 0.5, width: w, height: h)
        if shard.isCrate {
            // Miniature wooden cargo crate with classic X cross-bracing
            ctx.setFillColor(red: shard.r, green: shard.g, blue: shard.b, alpha: 0.98)
            ctx.fill(rect)
            ctx.setStrokeColor(red: 0.46, green: 0.30, blue: 0.14, alpha: 0.92)
            ctx.setLineWidth(0.95)
            ctx.stroke(rect)
            ctx.move(to: CGPoint(x: rect.minX, y: rect.minY))
            ctx.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
            ctx.move(to: CGPoint(x: rect.minX, y: rect.maxY))
            ctx.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
            ctx.strokePath()
        } else {
            // Broken corrugated steel container panel
            ctx.setFillColor(red: shard.r, green: shard.g, blue: shard.b, alpha: 0.96)
            ctx.fill(rect)
            ctx.setStrokeColor(red: 0.14, green: 0.15, blue: 0.18, alpha: 0.80)
            ctx.setLineWidth(0.8)
            ctx.stroke(rect)
        }

        ctx.restoreGState()
    }

    private func drawSnowmanToy(
        ctx: CGContext,
        state: DesktopToyRuntimeState,
        tint: (r: CGFloat, g: CGFloat, b: CGFloat)
    ) {
        ctx.saveGState()
        ctx.translateBy(x: state.x, y: state.y)

        // Ground shadow (stays flat while snowman wobbles)
        ctx.setFillColor(red: 0.08, green: 0.14, blue: 0.24, alpha: 0.20)
        ctx.fillEllipse(in: CGRect(x: -18, y: -3, width: 36, height: 7))

        ctx.rotate(by: state.wobbleAngle)

        // Twig arms
        ctx.setStrokeColor(red: 0.38, green: 0.24, blue: 0.14, alpha: 0.95)
        ctx.setLineWidth(2.1)
        ctx.setLineCap(.round)
        ctx.move(to: CGPoint(x: -11, y: 29))
        ctx.addLine(to: CGPoint(x: -24, y: 36))
        ctx.move(to: CGPoint(x: -19, y: 33.5))
        ctx.addLine(to: CGPoint(x: -22, y: 39.5))
        ctx.move(to: CGPoint(x: 11, y: 29))
        ctx.addLine(to: CGPoint(x: 24, y: 36))
        ctx.move(to: CGPoint(x: 19, y: 33.5))
        ctx.addLine(to: CGPoint(x: 23, y: 39.5))
        ctx.strokePath()

        // Stacked 3 snowy spheres (base, torso, head)
        let spheres: [(y: CGFloat, r: CGFloat)] = [
            (12.5, 14.5),
            (30.5, 11.2),
            (45.5, 8.6)
        ]
        for s in spheres {
            let rect = CGRect(x: -s.r, y: s.y - s.r, width: s.r * 2, height: s.r * 2)
            ctx.setFillColor(red: 0.96 * tint.r, green: 0.98 * tint.g, blue: 1.0 * tint.b, alpha: 0.98)
            ctx.fillEllipse(in: rect)
            ctx.setStrokeColor(red: 0.74 * tint.r, green: 0.84 * tint.g, blue: 0.94 * tint.b, alpha: 0.65)
            ctx.setLineWidth(1.0)
            ctx.strokeEllipse(in: rect)
        }

        // Coal buttons on torso
        ctx.setFillColor(red: 0.14, green: 0.16, blue: 0.20, alpha: 0.95)
        for by in [CGFloat(26), 31.5, 36.5] {
            ctx.fillEllipse(in: CGRect(x: -1.6, y: by - 1.6, width: 3.2, height: 3.2))
        }

        // Cozy crimson scarf + fluttering tail
        ctx.setFillColor(red: 0.86, green: 0.16, blue: 0.22, alpha: 0.98)
        ctx.fill(CGRect(x: -9.5, y: 37.5, width: 19, height: 4.5))
        let tailSway = sin(state.animPhase * 1.1) * 2.0
        let tail = CGMutablePath()
        tail.move(to: CGPoint(x: 5, y: 38))
        tail.addLine(to: CGPoint(x: 11 + tailSway, y: 26))
        tail.addLine(to: CGPoint(x: 6.5 + tailSway, y: 25))
        tail.addLine(to: CGPoint(x: 2, y: 38))
        tail.closeSubpath()
        ctx.addPath(tail)
        ctx.fillPath()
        // Gold stripe on scarf
        ctx.setFillColor(red: 1.0, green: 0.82, blue: 0.26, alpha: 0.95)
        ctx.fill(CGRect(x: -9.5, y: 39.2, width: 19, height: 1.2))

        // Coal eyes & cheerful dot smile
        ctx.setFillColor(red: 0.12, green: 0.14, blue: 0.18, alpha: 0.98)
        ctx.fillEllipse(in: CGRect(x: -4.2, y: 47.0, width: 2.4, height: 2.4))
        ctx.fillEllipse(in: CGRect(x: 1.8, y: 47.0, width: 2.4, height: 2.4))

        // Carrot nose
        let carrot = CGMutablePath()
        carrot.move(to: CGPoint(x: 0, y: 46.5))
        carrot.addLine(to: CGPoint(x: 8.8, y: 44.8))
        carrot.addLine(to: CGPoint(x: 0, y: 43.6))
        carrot.closeSubpath()
        ctx.setFillColor(red: 0.98, green: 0.48, blue: 0.10, alpha: 0.98)
        ctx.addPath(carrot)
        ctx.fillPath()

        // Top hat + crimson ribbon
        ctx.setFillColor(red: 0.15, green: 0.17, blue: 0.21, alpha: 0.98)
        ctx.fill(CGRect(x: -11.5, y: 52.0, width: 23, height: 3.0))
        ctx.fill(CGRect(x: -7.5, y: 54.5, width: 15, height: 11.5))
        ctx.setFillColor(red: 0.86, green: 0.16, blue: 0.22, alpha: 0.98)
        ctx.fill(CGRect(x: -7.5, y: 54.8, width: 15, height: 2.6))

        ctx.restoreGState()
    }

    private func drawFoxToy(ctx: CGContext, state: DesktopToyRuntimeState) {
        ctx.saveGState()
        ctx.translateBy(x: state.x, y: state.y)

        // Shadow stays on drift surface while fox hops
        let shadowScale = max(0.45, 1.0 - state.hopHeight / 140.0)
        ctx.setFillColor(red: 0.08, green: 0.14, blue: 0.22, alpha: 0.20 * shadowScale)
        ctx.fillEllipse(in: CGRect(x: -18 * shadowScale, y: -2.5, width: 36 * shadowScale, height: 6 * shadowScale))

        ctx.translateBy(x: 0, y: state.hopHeight)
        if !state.facingRight {
            ctx.scaleBy(x: -1.0, y: 1.0)
        }

        let trot = state.isResting ? 0.0 : sin(state.animPhase * 3.4)
        let tailWag = sin(state.animPhase * 2.0) * 0.22
        let bodyBob: CGFloat = state.isResting ? -3.0 : abs(trot) * 1.8

        // Bushy orange tail with white tip
        ctx.saveGState()
        ctx.translateBy(x: -13, y: 12 + bodyBob)
        ctx.rotate(by: (state.isResting ? -0.35 : 0.25) + tailWag)
        let tail = CGMutablePath()
        tail.move(to: .zero)
        tail.addQuadCurve(to: CGPoint(x: -18, y: 7), control: CGPoint(x: -10, y: 11))
        tail.addQuadCurve(to: .zero, control: CGPoint(x: -10, y: -3))
        tail.closeSubpath()
        ctx.setFillColor(red: 0.92, green: 0.42, blue: 0.14, alpha: 0.98)
        ctx.addPath(tail)
        ctx.fillPath()
        // White tail tip
        ctx.setFillColor(red: 0.98, green: 0.97, blue: 0.95, alpha: 0.98)
        ctx.fillEllipse(in: CGRect(x: -20.5, y: 3.8, width: 6.5, height: 5.5))
        ctx.restoreGState()

        // Legs (trotting or tucked)
        ctx.setStrokeColor(red: 0.24, green: 0.16, blue: 0.14, alpha: 0.98)
        ctx.setLineWidth(3.0)
        ctx.setLineCap(.round)
        if state.isResting {
            // Tucked paws
            ctx.setFillColor(red: 0.24, green: 0.16, blue: 0.14, alpha: 0.98)
            ctx.fillEllipse(in: CGRect(x: 6, y: 0, width: 7, height: 3.8))
            ctx.fillEllipse(in: CGRect(x: -11, y: 0, width: 7, height: 3.8))
        } else {
            let strideA = trot * 5.0
            let strideB = -trot * 5.0
            ctx.move(to: CGPoint(x: -8, y: 10 + bodyBob))
            ctx.addLine(to: CGPoint(x: -9 + strideA, y: 1))
            ctx.move(to: CGPoint(x: -3, y: 10 + bodyBob))
            ctx.addLine(to: CGPoint(x: -4 + strideB, y: 1))
            ctx.move(to: CGPoint(x: 7, y: 10 + bodyBob))
            ctx.addLine(to: CGPoint(x: 8 + strideB, y: 1))
            ctx.move(to: CGPoint(x: 11, y: 10 + bodyBob))
            ctx.addLine(to: CGPoint(x: 12 + strideA, y: 1))
            ctx.strokePath()
        }

        // Torso (warm russet-orange oval + white belly/chest)
        ctx.setFillColor(red: 0.92, green: 0.42, blue: 0.14, alpha: 0.98)
        ctx.fillEllipse(in: CGRect(x: -14, y: 6 + bodyBob, width: 28, height: 14))
        ctx.setFillColor(red: 0.98, green: 0.97, blue: 0.95, alpha: 0.96)
        ctx.fillEllipse(in: CGRect(x: 4, y: 7 + bodyBob, width: 11, height: 10))

        // Fox head
        let headX: CGFloat = 13.5
        let headY: CGFloat = 18.5 + bodyBob

        // Pointed ears + dark tips
        let leftEar = CGMutablePath()
        leftEar.move(to: CGPoint(x: headX - 5, y: headY + 3))
        leftEar.addLine(to: CGPoint(x: headX - 7.5, y: headY + 12))
        leftEar.addLine(to: CGPoint(x: headX - 0.5, y: headY + 5.5))
        leftEar.closeSubpath()
        ctx.setFillColor(red: 0.92, green: 0.42, blue: 0.14, alpha: 0.98)
        ctx.addPath(leftEar)
        ctx.fillPath()

        let rightEar = CGMutablePath()
        rightEar.move(to: CGPoint(x: headX - 0.5, y: headY + 4))
        rightEar.addLine(to: CGPoint(x: headX + 2.0, y: headY + 12.5))
        rightEar.addLine(to: CGPoint(x: headX + 5.0, y: headY + 4))
        rightEar.closeSubpath()
        ctx.addPath(rightEar)
        ctx.fillPath()

        // Dark ear tips
        ctx.setFillColor(red: 0.22, green: 0.15, blue: 0.14, alpha: 0.95)
        ctx.fillEllipse(in: CGRect(x: headX - 8.2, y: headY + 9.2, width: 3.0, height: 3.2))
        ctx.fillEllipse(in: CGRect(x: headX + 0.6, y: headY + 9.8, width: 3.0, height: 3.2))

        // Main orange head & tapered snout
        let head = CGMutablePath()
        head.move(to: CGPoint(x: headX - 6.5, y: headY + 3))
        head.addQuadCurve(to: CGPoint(x: headX + 11.0, y: headY - 1.5), control: CGPoint(x: headX + 4, y: headY + 6.5))
        head.addQuadCurve(to: CGPoint(x: headX - 6.5, y: headY - 4.5), control: CGPoint(x: headX + 3, y: headY - 6.5))
        head.closeSubpath()
        ctx.setFillColor(red: 0.93, green: 0.44, blue: 0.15, alpha: 0.98)
        ctx.addPath(head)
        ctx.fillPath()

        // White cheek fluff
        ctx.setFillColor(red: 0.99, green: 0.98, blue: 0.96, alpha: 0.96)
        ctx.fillEllipse(in: CGRect(x: headX - 3.0, y: headY - 5.2, width: 9.5, height: 5.2))

        // Cute dark button nose & eye
        ctx.setFillColor(red: 0.12, green: 0.12, blue: 0.14, alpha: 0.98)
        ctx.fillEllipse(in: CGRect(x: headX + 9.4, y: headY - 2.6, width: 2.8, height: 2.4))
        if state.isResting {
            // Peaceful closed eye arc
            ctx.setStrokeColor(red: 0.14, green: 0.14, blue: 0.16, alpha: 0.95)
            ctx.setLineWidth(1.3)
            ctx.move(to: CGPoint(x: headX + 1.2, y: headY + 0.5))
            ctx.addQuadCurve(to: CGPoint(x: headX + 4.4, y: headY + 0.5), control: CGPoint(x: headX + 2.8, y: headY - 1.0))
            ctx.strokePath()
        } else {
            ctx.fillEllipse(in: CGRect(x: headX + 1.8, y: headY + 0.2, width: 2.5, height: 2.5))
            ctx.setFillColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 0.85)
            ctx.fillEllipse(in: CGRect(x: headX + 2.6, y: headY + 1.3, width: 1.0, height: 1.0))
        }

        ctx.restoreGState()
    }

    // MARK: - Ripples

    private func drawRipples(ctx: CGContext, ripples: [RippleEffect]) {
        guard !ripples.isEmpty else { return }
        ctx.saveGState()
        ctx.setLineWidth(1.1)
        for rip in ripples {
            ctx.setStrokeColor(red: rip.r, green: rip.g, blue: rip.b, alpha: max(0, rip.alpha))
            let rect = CGRect(
                x: rip.x - rip.radius,
                y: rip.y - rip.radius * 0.34,
                width: rip.radius * 2,
                height: rip.radius * 0.68
            )
            ctx.strokeEllipse(in: rect)
        }
        ctx.restoreGState()
    }

    // MARK: - Weather & Cursor Particles

    private func drawParticles(
        ctx: CGContext,
        particles: [DesktopParticle],
        tint: (r: CGFloat, g: CGFloat, b: CGFloat),
        time: CGFloat,
        lanternState: DesktopToyRuntimeState?
    ) {
        let lanternPos: CGPoint? = lanternState.map { CGPoint(x: $0.x + 11, y: $0.y + 35) }

        for p in particles {
            let lifeFrac = p.maxLife > 0 ? (p.life / p.maxLife) : 0
            // Smooth fade-in and fade-out
            let fadeIn = min(1.0, p.life / 0.16)
            let fadeOut = lifeFrac > 0.72 ? max(0, (1.0 - lifeFrac) / 0.28) : 1.0
            let alpha = p.alpha * fadeIn * fadeOut
            guard alpha > 0.01 else { continue }

            // Subtle warm golden tint when falling close to the hanging lantern toy!
            var warmBoost: CGFloat = 0
            if let lp = lanternPos {
                let d = hypot(p.x - lp.x, p.y - lp.y)
                if d < 95 {
                    warmBoost = (1.0 - d / 95.0) * 0.55
                }
            }

            switch p.kind {
            case .flake:
                let r = min(1.0, p.r * tint.r + warmBoost * 0.22)
                let g = min(1.0, p.g * tint.g + warmBoost * 0.04)
                let b = max(0.45, p.b * tint.b - warmBoost * 0.28)
                if p.secondaryHint == 1 {
                    drawSnowCrystal(ctx: ctx, x: p.x, y: p.y, radius: p.size * 1.15, rotation: p.rotation, r: r, g: g, b: b, alpha: alpha)
                } else {
                    // Soft 2-layer glowing snow orb
                    ctx.setFillColor(red: r, green: g, blue: b, alpha: alpha * 0.30)
                    let outer = p.size * 1.35
                    ctx.fillEllipse(in: CGRect(x: p.x - outer, y: p.y - outer, width: outer * 2, height: outer * 2))
                    ctx.setFillColor(red: r, green: g, blue: b, alpha: alpha)
                    ctx.fillEllipse(in: CGRect(x: p.x - p.size * 0.72, y: p.y - p.size * 0.72, width: p.size * 1.44, height: p.size * 1.44))
                }

            case .rainDrop:
                let speed = max(1.0, hypot(p.vx, p.vy))
                let ux = p.vx / speed
                let uy = p.vy / speed
                let tailX = p.x - ux * p.size
                let tailY = p.y - uy * p.size

                ctx.setLineCap(.round)
                ctx.setLineWidth(p.secondaryHint == 1 ? (1.1 + 0.7 * p.depth) : (0.9 + 0.5 * p.depth))
                ctx.setStrokeColor(red: p.r, green: p.g, blue: p.b, alpha: alpha)
                ctx.move(to: CGPoint(x: tailX, y: tailY))
                ctx.addLine(to: CGPoint(x: p.x, y: p.y))
                ctx.strokePath()

                // Bright leading raindrop tip
                ctx.setFillColor(red: 0.92, green: 0.97, blue: 1.0, alpha: min(1.0, alpha * 1.25))
                ctx.fillEllipse(in: CGRect(x: p.x - 0.9, y: p.y - 0.9, width: 1.8, height: 1.8))

            case .splash:
                ctx.setFillColor(red: p.r, green: p.g, blue: p.b, alpha: alpha)
                let r = p.size * 0.65
                ctx.fillEllipse(in: CGRect(x: p.x - r, y: p.y - r, width: r * 2, height: r * 2))

            case .leaf:
                drawLeaf(ctx: ctx, p: p, alpha: alpha)

            case .petal:
                drawSakuraPetal(ctx: ctx, p: p, alpha: alpha)

            case .firefly:
                let pulse = 0.25 + 0.75 * (0.5 + 0.5 * sin(time * 2.8 + p.phase))
                let fa = alpha * pulse
                drawRadialGlow(ctx: ctx, center: CGPoint(x: p.x, y: p.y), radius: p.size * 3.8, r: p.r, g: p.g, b: p.b, centerAlpha: fa * 0.55)
                ctx.setFillColor(red: 1.0, green: 1.0, blue: 0.84, alpha: min(1.0, fa * 1.15))
                let cr = p.size * 0.55
                ctx.fillEllipse(in: CGRect(x: p.x - cr, y: p.y - cr, width: cr * 2, height: cr * 2))

            case .meteor:
                drawMeteor(ctx: ctx, p: p, alpha: alpha)

            case .mistPuff:
                drawRadialGlow(
                    ctx: ctx,
                    center: CGPoint(x: p.x, y: p.y),
                    radius: p.size,
                    r: p.r * tint.r,
                    g: p.g * tint.g,
                    b: p.b * tint.b,
                    centerAlpha: alpha
                )

            case .cloudPuff:
                drawCloudPuff(ctx: ctx, p: p, tint: tint, alpha: alpha)

            case .confetti:
                let flip = max(0.18, abs(cos(p.phase)))
                ctx.saveGState()
                ctx.translateBy(x: p.x, y: p.y)
                ctx.rotate(by: p.rotation)
                ctx.setFillColor(red: p.r, green: p.g, blue: p.b, alpha: alpha)
                let w = p.size * 1.25
                let h = p.size * 0.56 * flip
                ctx.fill(CGRect(x: -w * 0.5, y: -h * 0.5, width: w, height: h))
                ctx.restoreGState()

            case .matrixGlyph:
                drawMatrixGlyph(ctx: ctx, p: p, alpha: alpha)

            case .clump:
                let r = min(1.0, p.r * tint.r + warmBoost * 0.20)
                let g = min(1.0, p.g * tint.g)
                let b = max(0.55, p.b * tint.b - warmBoost * 0.22)
                ctx.saveGState()
                ctx.translateBy(x: p.x, y: p.y)
                ctx.rotate(by: p.rotation)
                ctx.setFillColor(red: r, green: g, blue: b, alpha: alpha)
                let s = p.size
                ctx.fillEllipse(in: CGRect(x: -s * 0.6, y: -s * 0.45, width: s * 1.2, height: s * 0.9))
                ctx.fillEllipse(in: CGRect(x: -s * 0.25, y: -s * 0.15, width: s * 0.85, height: s * 0.72))
                ctx.restoreGState()

            case .smoke:
                drawRadialGlow(
                    ctx: ctx,
                    center: CGPoint(x: p.x, y: p.y),
                    radius: p.size,
                    r: p.r,
                    g: p.g,
                    b: p.b,
                    centerAlpha: alpha * 0.85
                )

            case .sparkle:
                let tw = 0.55 + 0.45 * sin(p.phase)
                drawSparkle4(ctx: ctx, x: p.x, y: p.y, radius: p.size * (0.85 + 0.35 * tw), r: p.r, g: p.g, b: p.b, alpha: alpha * tw)

            case .cursorParticle:
                drawCursorParticle(ctx: ctx, p: p, alpha: alpha)

            case .fish:
                drawAquariumFish(ctx: ctx, p: p, alpha: alpha)

            case .bubble:
                drawWaterBubble(ctx: ctx, p: p, alpha: alpha)

            case .windowCat:
                drawWindowCat(ctx: ctx, p: p, alpha: alpha)

            case .fireworkRocket:
                drawFireworkRocket(ctx: ctx, p: p, alpha: alpha)

            case .fireworkSpark:
                drawFireworkSpark(ctx: ctx, p: p, alpha: alpha)

            case .musicNote:
                drawMusicNote(ctx: ctx, p: p, alpha: alpha)
            }
        }
    }

    // MARK: - Aquarium, Window Cat, Fireworks & Music-Reactive Vector Renderers

    private func drawAquariumCaustics(ctx: CGContext, bounds: CGRect, time: CGFloat) {
        ctx.saveGState()
        for i in 0..<5 {
            let frac = CGFloat(i) / 4.5 + 0.08
            let sway = sin(time * 0.45 + CGFloat(i) * 1.3) * 38.0
            let topX = bounds.width * frac + sway
            let beamWidth: CGFloat = 58.0 + CGFloat(i % 2) * 26.0
            let beamPath = CGMutablePath()
            beamPath.move(to: CGPoint(x: topX - beamWidth * 0.35, y: bounds.height))
            beamPath.addLine(to: CGPoint(x: topX + beamWidth * 0.35, y: bounds.height))
            beamPath.addLine(to: CGPoint(x: topX + beamWidth * 1.15 + 40, y: bounds.height * 0.25))
            beamPath.addLine(to: CGPoint(x: topX - beamWidth * 0.75 + 40, y: bounds.height * 0.25))
            beamPath.closeSubpath()
            ctx.addPath(beamPath)
            ctx.setFillColor(red: 0.12, green: 0.78, blue: 0.96, alpha: 0.045 + 0.02 * sin(time * 0.9 + CGFloat(i)))
            ctx.fillPath()
        }
        ctx.restoreGState()
    }

    private func drawMusicReactiveEqualizer(ctx: CGContext, bounds: CGRect, time: CGFloat, bottomOffset: CGFloat) {
        ctx.saveGState()
        let barCount = 36
        let totalW = bounds.width * 0.72
        let startX = (bounds.width - totalW) * 0.5
        let gap: CGFloat = 5.0
        let barW = max(4.0, (totalW - gap * CGFloat(barCount - 1)) / CGFloat(barCount))
        let baseY = bottomOffset + 4.0

        for i in 0..<barCount {
            let fi = CGFloat(i)
            let wave1 = abs(sin(time * 4.8 + fi * 0.42))
            let wave2 = abs(cos(time * 7.2 - fi * 0.27))
            let centerEnvelope = 1.0 - abs((fi / CGFloat(barCount - 1)) * 2.0 - 1.0) * 0.45
            let barH = (12.0 + (wave1 * 0.6 + wave2 * 0.4) * 52.0) * centerEnvelope
            let x = startX + fi * (barW + gap)
            let t = fi / CGFloat(max(1, barCount - 1))
            let r = 0.25 + 0.70 * t
            let g = 0.85 - 0.45 * abs(t - 0.5) * 2.0
            let b = 1.00 - 0.35 * t

            let rect = CGRect(x: x, y: baseY, width: barW, height: barH)
            let path = CGPath(roundedRect: rect, cornerWidth: barW * 0.45, cornerHeight: barW * 0.45, transform: nil)
            ctx.addPath(path)
            ctx.setFillColor(red: r, green: g, blue: b, alpha: 0.34)
            ctx.fillPath()

            // Bright peak cap
            let capRect = CGRect(x: x, y: baseY + barH + 2.5, width: barW, height: 3.0)
            ctx.setFillColor(red: min(1.0, r + 0.25), green: min(1.0, g + 0.25), blue: 1.0, alpha: 0.72)
            ctx.fill(capRect)
        }
        ctx.restoreGState()
    }

    private func drawAquariumFish(ctx: CGContext, p: DesktopParticle, alpha: CGFloat) {
        let s = p.size
        let facingRight: CGFloat = p.vx >= 0 ? 1.0 : -1.0
        let tailWag = sin(p.phase) * s * 0.22

        ctx.saveGState()
        ctx.translateBy(x: p.x, y: p.y)
        ctx.scaleBy(x: facingRight, y: 1.0)

        // Tail fin
        let tail = CGMutablePath()
        tail.move(to: CGPoint(x: -s * 0.58, y: 0))
        tail.addLine(to: CGPoint(x: -s * 1.15, y: s * 0.46 + tailWag))
        tail.addLine(to: CGPoint(x: -s * 0.96, y: tailWag * 0.4))
        tail.addLine(to: CGPoint(x: -s * 1.15, y: -s * 0.46 + tailWag))
        tail.closeSubpath()
        ctx.addPath(tail)
        ctx.setFillColor(red: min(1.0, p.r * 1.15), green: min(1.0, p.g * 0.92), blue: p.b, alpha: alpha * 0.88)
        ctx.fillPath()

        // Dorsal fin
        let dorsal = CGMutablePath()
        dorsal.move(to: CGPoint(x: -s * 0.32, y: s * 0.34))
        dorsal.addQuadCurve(to: CGPoint(x: s * 0.24, y: s * 0.36), control: CGPoint(x: -s * 0.04, y: s * 0.78))
        dorsal.closeSubpath()
        ctx.addPath(dorsal)
        ctx.setFillColor(red: p.r * 0.82, green: p.g * 0.82, blue: min(1.0, p.b * 1.1), alpha: alpha * 0.85)
        ctx.fillPath()

        // Main oval body
        let bodyRect = CGRect(x: -s * 0.68, y: -s * 0.44, width: s * 1.42, height: s * 0.88)
        ctx.setFillColor(red: p.r, green: p.g, blue: p.b, alpha: alpha)
        ctx.fillEllipse(in: bodyRect)

        // Clownfish / tropical accent stripes
        if p.secondaryHint == 0 || p.secondaryHint == 2 {
            ctx.saveGState()
            ctx.addEllipse(in: bodyRect)
            ctx.clip()
            ctx.setFillColor(red: 1.0, green: 1.0, blue: 1.0, alpha: alpha * 0.86)
            ctx.fill(CGRect(x: -s * 0.08, y: -s * 0.5, width: s * 0.18, height: s * 1.0))
            ctx.fill(CGRect(x: -s * 0.42, y: -s * 0.5, width: s * 0.12, height: s * 1.0))
            ctx.restoreGState()
        }

        // Specular gloss highlight
        ctx.setFillColor(red: 1.0, green: 1.0, blue: 1.0, alpha: alpha * 0.26)
        ctx.fillEllipse(in: CGRect(x: -s * 0.34, y: s * 0.08, width: s * 0.72, height: s * 0.22))

        // Eye
        let eyeX = s * 0.38
        let eyeY = s * 0.10
        ctx.setFillColor(red: 1.0, green: 1.0, blue: 1.0, alpha: alpha)
        ctx.fillEllipse(in: CGRect(x: eyeX - s * 0.12, y: eyeY - s * 0.12, width: s * 0.24, height: s * 0.24))
        ctx.setFillColor(red: 0.06, green: 0.08, blue: 0.12, alpha: alpha)
        ctx.fillEllipse(in: CGRect(x: eyeX - s * 0.05, y: eyeY - s * 0.06, width: s * 0.13, height: s * 0.13))

        ctx.restoreGState()
    }

    private func drawWaterBubble(ctx: CGContext, p: DesktopParticle, alpha: CGFloat) {
        let r = p.size
        ctx.saveGState()
        ctx.translateBy(x: p.x, y: p.y)
        ctx.setFillColor(red: 0.65, green: 0.94, blue: 1.0, alpha: alpha * 0.22)
        ctx.fillEllipse(in: CGRect(x: -r, y: -r, width: r * 2, height: r * 2))
        ctx.setStrokeColor(red: 0.80, green: 0.98, blue: 1.0, alpha: alpha * 0.85)
        ctx.setLineWidth(1.0)
        ctx.strokeEllipse(in: CGRect(x: -r, y: -r, width: r * 2, height: r * 2))
        // Gloss dot
        ctx.setFillColor(red: 1.0, green: 1.0, blue: 1.0, alpha: alpha * 0.92)
        ctx.fillEllipse(in: CGRect(x: -r * 0.45, y: r * 0.15, width: r * 0.36, height: r * 0.36))
        ctx.restoreGState()
    }

    private func drawWindowCat(ctx: CGContext, p: DesktopParticle, alpha: CGFloat) {
        let s = p.size
        let facingRight: CGFloat = p.vx >= 0 ? 1.0 : -1.0
        let walkBounce = abs(sin(p.phase)) * 2.2
        let tailSway = sin(p.phase * 0.7) * s * 0.26
        let pawSwing = sin(p.phase) * s * 0.16

        ctx.saveGState()
        ctx.translateBy(x: p.x, y: p.y + walkBounce)
        ctx.scaleBy(x: facingRight, y: 1.0)

        // Swishing curved tail
        ctx.setStrokeColor(red: p.r, green: p.g, blue: p.b, alpha: alpha)
        ctx.setLineWidth(max(2.6, s * 0.16))
        ctx.setLineCap(.round)
        ctx.move(to: CGPoint(x: -s * 0.55, y: s * 0.46))
        ctx.addQuadCurve(
            to: CGPoint(x: -s * 0.92 + tailSway, y: s * 1.12),
            control: CGPoint(x: -s * 0.96, y: s * 0.58)
        )
        ctx.strokePath()

        // Walking paws
        ctx.setFillColor(red: p.r * 0.86, green: p.g * 0.86, blue: p.b * 0.86, alpha: alpha)
        ctx.fillEllipse(in: CGRect(x: -s * 0.46 - pawSwing, y: 0, width: s * 0.24, height: s * 0.30))
        ctx.fillEllipse(in: CGRect(x: s * 0.18 + pawSwing, y: 0, width: s * 0.24, height: s * 0.30))

        // Body
        ctx.setFillColor(red: p.r, green: p.g, blue: p.b, alpha: alpha)
        ctx.fillEllipse(in: CGRect(x: -s * 0.62, y: s * 0.16, width: s * 1.12, height: s * 0.64))

        // Head
        let headCX = s * 0.42
        let headCY = s * 0.74
        let headR = s * 0.36
        ctx.fillEllipse(in: CGRect(x: headCX - headR, y: headCY - headR, width: headR * 2, height: headR * 2))

        // Pointy cat ears
        let leftEar = CGMutablePath()
        leftEar.move(to: CGPoint(x: headCX - headR * 0.72, y: headCY + headR * 0.45))
        leftEar.addLine(to: CGPoint(x: headCX - headR * 0.42, y: headCY + headR * 1.38))
        leftEar.addLine(to: CGPoint(x: headCX - headR * 0.04, y: headCY + headR * 0.78))
        leftEar.closeSubpath()
        ctx.addPath(leftEar)
        ctx.fillPath()

        let rightEar = CGMutablePath()
        rightEar.move(to: CGPoint(x: headCX + headR * 0.06, y: headCY + headR * 0.78))
        rightEar.addLine(to: CGPoint(x: headCX + headR * 0.46, y: headCY + headR * 1.38))
        rightEar.addLine(to: CGPoint(x: headCX + headR * 0.76, y: headCY + headR * 0.42))
        rightEar.closeSubpath()
        ctx.addPath(rightEar)
        ctx.fillPath()

        // Cute eyes & pink nose
        ctx.setFillColor(red: 0.98, green: 0.94, blue: 0.35, alpha: alpha)
        ctx.fillEllipse(in: CGRect(x: headCX + headR * 0.14, y: headCY + headR * 0.02, width: s * 0.13, height: s * 0.13))
        ctx.setFillColor(red: 0.08, green: 0.08, blue: 0.10, alpha: alpha)
        ctx.fillEllipse(in: CGRect(x: headCX + headR * 0.22, y: headCY + headR * 0.05, width: s * 0.06, height: s * 0.09))
        ctx.setFillColor(red: 1.0, green: 0.62, blue: 0.68, alpha: alpha)
        ctx.fillEllipse(in: CGRect(x: headCX + headR * 0.72, y: headCY - headR * 0.16, width: s * 0.10, height: s * 0.08))

        ctx.restoreGState()
    }

    private func drawFireworkRocket(ctx: CGContext, p: DesktopParticle, alpha: CGFloat) {
        ctx.saveGState()
        let tailX = p.x - p.vx * 0.065
        let tailY = p.y - p.vy * 0.065
        ctx.setStrokeColor(red: 1.0, green: 0.88, blue: 0.55, alpha: alpha * 0.85)
        ctx.setLineWidth(max(1.8, p.size * 0.65))
        ctx.setLineCap(.round)
        ctx.move(to: CGPoint(x: tailX, y: tailY))
        ctx.addLine(to: CGPoint(x: p.x, y: p.y))
        ctx.strokePath()
        drawRadialGlow(ctx: ctx, center: CGPoint(x: p.x, y: p.y), radius: p.size * 3.0, r: p.r, g: p.g, b: p.b, centerAlpha: alpha * 0.9)
        ctx.restoreGState()
    }

    private func drawFireworkSpark(ctx: CGContext, p: DesktopParticle, alpha: CGFloat) {
        ctx.saveGState()
        let twinkle = 0.68 + 0.32 * sin(p.phase)
        let a = alpha * twinkle
        let tailX = p.x - p.vx * 0.085
        let tailY = p.y - p.vy * 0.085
        ctx.setStrokeColor(red: p.r, green: p.g, blue: p.b, alpha: a * 0.88)
        ctx.setLineWidth(max(1.4, p.size * 0.55))
        ctx.setLineCap(.round)
        ctx.move(to: CGPoint(x: tailX, y: tailY))
        ctx.addLine(to: CGPoint(x: p.x, y: p.y))
        ctx.strokePath()

        ctx.setFillColor(red: 1.0, green: 1.0, blue: 1.0, alpha: a)
        let dotR = p.size * 0.45
        ctx.fillEllipse(in: CGRect(x: p.x - dotR, y: p.y - dotR, width: dotR * 2, height: dotR * 2))
        ctx.restoreGState()
    }

    private func drawMusicNote(ctx: CGContext, p: DesktopParticle, alpha: CGFloat) {
        let s = p.size
        let pulse = 0.88 + 0.18 * sin(p.phase * 1.4)
        let r = s * pulse

        ctx.saveGState()
        ctx.translateBy(x: p.x, y: p.y)
        drawRadialGlow(ctx: ctx, center: .zero, radius: r * 1.4, r: p.r, g: p.g, b: p.b, centerAlpha: alpha * 0.38)

        ctx.setFillColor(red: p.r, green: p.g, blue: p.b, alpha: alpha)
        ctx.setStrokeColor(red: p.r, green: p.g, blue: p.b, alpha: alpha)
        ctx.setLineWidth(max(1.8, r * 0.14))
        ctx.setLineCap(.round)

        // First notehead + stem
        ctx.fillEllipse(in: CGRect(x: -r * 0.42, y: -r * 0.35, width: r * 0.46, height: r * 0.34))
        ctx.move(to: CGPoint(x: -r * 0.02, y: -r * 0.18))
        ctx.addLine(to: CGPoint(x: -r * 0.02, y: r * 0.68))

        if p.secondaryHint == 0 {
            // Single eighth note flag
            ctx.addQuadCurve(to: CGPoint(x: r * 0.44, y: r * 0.25), control: CGPoint(x: r * 0.40, y: r * 0.56))
            ctx.strokePath()
        } else {
            // Beamed double eighth note (♫)
            ctx.addLine(to: CGPoint(x: r * 0.56, y: r * 0.82))
            ctx.addLine(to: CGPoint(x: r * 0.56, y: -r * 0.02))
            ctx.strokePath()
            ctx.fillEllipse(in: CGRect(x: r * 0.16, y: -r * 0.20, width: r * 0.46, height: r * 0.34))
        }
        ctx.restoreGState()
    }

    private func drawSnowCrystal(
        ctx: CGContext,
        x: CGFloat,
        y: CGFloat,
        radius: CGFloat,
        rotation: CGFloat,
        r: CGFloat,
        g: CGFloat,
        b: CGFloat,
        alpha: CGFloat
    ) {
        ctx.saveGState()
        ctx.translateBy(x: x, y: y)
        ctx.rotate(by: rotation)
        ctx.setStrokeColor(red: r, green: g, blue: b, alpha: alpha)
        ctx.setLineWidth(max(0.75, radius * 0.16))
        ctx.setLineCap(.round)

        for i in 0..<3 {
            let angle = CGFloat(i) * (.pi / 3.0)
            let dx = cos(angle) * radius
            let dy = sin(angle) * radius
            ctx.move(to: CGPoint(x: -dx, y: -dy))
            ctx.addLine(to: CGPoint(x: dx, y: dy))
        }
        ctx.strokePath()

        // Tiny bright center dot
        ctx.setFillColor(red: r, green: g, blue: b, alpha: alpha)
        let c = radius * 0.25
        ctx.fillEllipse(in: CGRect(x: -c, y: -c, width: c * 2, height: c * 2))
        ctx.restoreGState()
    }

    private func drawLeaf(ctx: CGContext, p: DesktopParticle, alpha: CGFloat) {
        let tumble = max(0.24, abs(cos(p.phase)))
        let s = p.size
        ctx.saveGState()
        ctx.translateBy(x: p.x, y: p.y)
        ctx.rotate(by: p.rotation)
        ctx.scaleBy(x: tumble, y: 1.0)

        let leafPath = CGMutablePath()
        leafPath.move(to: CGPoint(x: 0, y: s))
        leafPath.addQuadCurve(to: CGPoint(x: 0, y: -s * 0.78), control: CGPoint(x: s * 0.92, y: s * 0.12))
        leafPath.addQuadCurve(to: CGPoint(x: 0, y: s), control: CGPoint(x: -s * 0.92, y: s * 0.12))
        leafPath.closeSubpath()

        ctx.setFillColor(red: p.r, green: p.g, blue: p.b, alpha: alpha)
        ctx.addPath(leafPath)
        ctx.fillPath()

        // Central vein & little stem
        ctx.setStrokeColor(red: p.r * 0.62, green: p.g * 0.55, blue: p.b * 0.50, alpha: alpha * 0.8)
        ctx.setLineWidth(0.9)
        ctx.move(to: CGPoint(x: 0, y: s * 0.82))
        ctx.addLine(to: CGPoint(x: 0, y: -s * 1.15))
        ctx.strokePath()

        ctx.restoreGState()
    }

    private func drawSakuraPetal(ctx: CGContext, p: DesktopParticle, alpha: CGFloat) {
        let tumble = max(0.28, abs(cos(p.phase)))
        let s = p.size
        ctx.saveGState()
        ctx.translateBy(x: p.x, y: p.y)
        ctx.rotate(by: p.rotation)
        ctx.scaleBy(x: tumble, y: 1.0)

        // Delicate notched heart-like sakura petal
        let petal = CGMutablePath()
        petal.move(to: CGPoint(x: 0, y: -s * 0.85))
        petal.addCurve(
            to: CGPoint(x: -s * 0.25, y: s * 0.88),
            control1: CGPoint(x: -s * 0.95, y: -s * 0.25),
            control2: CGPoint(x: -s * 0.85, y: s * 0.75)
        )
        petal.addLine(to: CGPoint(x: 0, y: s * 0.62))
        petal.addLine(to: CGPoint(x: s * 0.25, y: s * 0.88))
        petal.addCurve(
            to: CGPoint(x: 0, y: -s * 0.85),
            control1: CGPoint(x: s * 0.85, y: s * 0.75),
            control2: CGPoint(x: s * 0.95, y: -s * 0.25)
        )
        petal.closeSubpath()

        ctx.setFillColor(red: p.r, green: p.g, blue: p.b, alpha: alpha)
        ctx.addPath(petal)
        ctx.fillPath()

        // Soft rose inner tint near petal base
        ctx.setFillColor(red: 0.98, green: 0.52, blue: 0.68, alpha: alpha * 0.35)
        ctx.fillEllipse(in: CGRect(x: -s * 0.22, y: -s * 0.55, width: s * 0.44, height: s * 0.50))

        ctx.restoreGState()
    }

    private func drawMeteor(ctx: CGContext, p: DesktopParticle, alpha: CGFloat) {
        let speed = max(1.0, hypot(p.vx, p.vy))
        let ux = p.vx / speed
        let uy = p.vy / speed
        let tailLen = min(155, speed * 0.20)
        let tailX = p.x - ux * tailLen
        let tailY = p.y - uy * tailLen

        // Multi-segment tapered luminous tail
        let segments = 4
        ctx.setLineCap(.round)
        for seg in 0..<segments {
            let t0 = CGFloat(seg) / CGFloat(segments)
            let t1 = CGFloat(seg + 1) / CGFloat(segments)
            let x0 = tailX + (p.x - tailX) * t0
            let y0 = tailY + (p.y - tailY) * t0
            let x1 = tailX + (p.x - tailX) * t1
            let y1 = tailY + (p.y - tailY) * t1
            let segAlpha = alpha * t1 * t1 * 0.85
            let segWidth = p.size * (0.28 + 0.82 * t1)
            ctx.setStrokeColor(red: p.r, green: p.g, blue: p.b, alpha: segAlpha)
            ctx.setLineWidth(segWidth)
            ctx.move(to: CGPoint(x: x0, y: y0))
            ctx.addLine(to: CGPoint(x: x1, y: y1))
            ctx.strokePath()
        }

        // Glowing comet head
        drawRadialGlow(ctx: ctx, center: CGPoint(x: p.x, y: p.y), radius: p.size * 4.2, r: p.r, g: p.g, b: p.b, centerAlpha: alpha * 0.72)
        ctx.setFillColor(red: 1.0, green: 1.0, blue: 1.0, alpha: alpha)
        ctx.fillEllipse(in: CGRect(x: p.x - p.size * 0.7, y: p.y - p.size * 0.7, width: p.size * 1.4, height: p.size * 1.4))
    }

    private func drawCloudPuff(
        ctx: CGContext,
        p: DesktopParticle,
        tint: (r: CGFloat, g: CGFloat, b: CGFloat),
        alpha: CGFloat
    ) {
        let r = p.r * tint.r
        let g = p.g * tint.g
        let b = p.b * tint.b
        let s = p.size

        // Soft 3-lobe volumetric cloud silhouette
        drawRadialGlow(ctx: ctx, center: CGPoint(x: p.x - s * 0.30, y: p.y - s * 0.04), radius: s * 0.44, r: r, g: g, b: b, centerAlpha: alpha * 0.85)
        drawRadialGlow(ctx: ctx, center: CGPoint(x: p.x, y: p.y + s * 0.08), radius: s * 0.56, r: r, g: g, b: b, centerAlpha: alpha)
        drawRadialGlow(ctx: ctx, center: CGPoint(x: p.x + s * 0.32, y: p.y - s * 0.05), radius: s * 0.42, r: r, g: g, b: b, centerAlpha: alpha * 0.82)
    }

    private func drawMatrixGlyph(ctx: CGContext, p: DesktopParticle, alpha: CGFloat) {
        let glyph = p.glyph ?? "1"
        let isHead = p.secondaryHint == 1

        if isHead {
            drawRadialGlow(ctx: ctx, center: CGPoint(x: p.x, y: p.y + 4), radius: p.size * 1.15, r: 0.25, g: 1.0, b: 0.55, centerAlpha: alpha * 0.40)
        }

        let line = cachedMatrixLine(for: glyph, isHead: isHead)
        ctx.saveGState()
        ctx.setAlpha(alpha)
        ctx.textMatrix = .identity
        let scale = max(0.65, p.size / 13.0)
        ctx.translateBy(x: p.x - 4.0 * scale, y: p.y)
        ctx.scaleBy(x: scale, y: scale)
        CTLineDraw(line, ctx)
        ctx.restoreGState()
    }

    private func cachedMatrixLine(for glyph: String, isHead: Bool) -> CTLine {
        if isHead {
            if let existing = matrixHeadLines[glyph] { return existing }
            let color = NSColor(red: 0.86, green: 1.0, blue: 0.90, alpha: 1.0)
            let attrs: [NSAttributedString.Key: Any] = [
                .font: matrixFont,
                .foregroundColor: color
            ]
            let line = CTLineCreateWithAttributedString(NSAttributedString(string: glyph, attributes: attrs))
            matrixHeadLines[glyph] = line
            return line
        } else {
            if let existing = matrixNormalLines[glyph] { return existing }
            let color = NSColor(red: 0.10, green: 0.96, blue: 0.42, alpha: 1.0)
            let attrs: [NSAttributedString.Key: Any] = [
                .font: matrixFont,
                .foregroundColor: color
            ]
            let line = CTLineCreateWithAttributedString(NSAttributedString(string: glyph, attributes: attrs))
            matrixNormalLines[glyph] = line
            return line
        }
    }

    private func drawCursorParticle(ctx: CGContext, p: DesktopParticle, alpha: CGFloat) {
        switch p.secondaryHint {
        case 1:
            // Luminous comet stardust
            drawRadialGlow(ctx: ctx, center: CGPoint(x: p.x, y: p.y), radius: p.size * 2.4, r: p.r, g: p.g, b: p.b, centerAlpha: alpha * 0.52)
            drawSparkle4(ctx: ctx, x: p.x, y: p.y, radius: p.size * 1.1, r: 1.0, g: 0.98, b: 0.94, alpha: alpha)
        case 2:
            // Crisp cyan electric storm micro-spark
            ctx.saveGState()
            ctx.translateBy(x: p.x, y: p.y)
            ctx.rotate(by: p.rotation)
            let len = p.size
            ctx.setStrokeColor(red: p.r, green: p.g, blue: p.b, alpha: alpha)
            ctx.setLineWidth(1.3)
            ctx.setLineCap(.round)
            ctx.move(to: CGPoint(x: -len * 0.7, y: 0))
            ctx.addLine(to: CGPoint(x: -len * 0.15, y: len * 0.25))
            ctx.addLine(to: CGPoint(x: len * 0.22, y: -len * 0.25))
            ctx.addLine(to: CGPoint(x: len * 0.75, y: 0))
            ctx.strokePath()
            ctx.restoreGState()
        case 3:
            // Soft ethereal vapor wisp
            drawRadialGlow(ctx: ctx, center: CGPoint(x: p.x, y: p.y), radius: p.size, r: p.r, g: p.g, b: p.b, centerAlpha: alpha)
        case 4:
            // Iridescent aurora shimmer mote
            drawRadialGlow(ctx: ctx, center: CGPoint(x: p.x, y: p.y), radius: p.size * 2.6, r: p.r, g: p.g, b: p.b, centerAlpha: alpha * 0.55)
            ctx.setFillColor(red: 1.0, green: 1.0, blue: 1.0, alpha: alpha * 0.85)
            let cr = p.size * 0.42
            ctx.fillEllipse(in: CGRect(x: p.x - cr, y: p.y - cr, width: cr * 2, height: cr * 2))
        default:
            // Sparkling ice crystal / mini snowflake
            drawSparkle4(ctx: ctx, x: p.x, y: p.y, radius: p.size, r: p.r, g: p.g, b: p.b, alpha: alpha)
        }
    }

    private func drawOrbitingFireflies(ctx: CGContext, fireflies: [OrbitingFirefly], time: CGFloat) {
        for ff in fireflies {
            let pulse = 0.45 + 0.55 * (0.5 + 0.5 * sin(ff.pulsePhase))
            drawRadialGlow(ctx: ctx, center: CGPoint(x: ff.x, y: ff.y), radius: ff.size * 4.2, r: 0.86, g: 1.0, b: 0.36, centerAlpha: 0.58 * pulse)
            ctx.setFillColor(red: 1.0, green: 1.0, blue: 0.86, alpha: 0.96 * pulse)
            let r = ff.size * 0.58
            ctx.fillEllipse(in: CGRect(x: ff.x - r, y: ff.y - r, width: r * 2, height: r * 2))
        }
    }

    // MARK: - Cute Animated Snowcat Plough

    private func drawSnowplough(ctx: CGContext, plough: SnowploughState) {
        ctx.saveGState()
        ctx.translateBy(x: plough.x, y: plough.y)

        // Volumetric warm headlight beam illuminating the drift ahead
        let beam = CGMutablePath()
        beam.move(to: CGPoint(x: 24, y: 20))
        beam.addLine(to: CGPoint(x: 126, y: 42))
        beam.addLine(to: CGPoint(x: 126, y: 0))
        beam.addLine(to: CGPoint(x: 24, y: 12))
        beam.closeSubpath()

        ctx.saveGState()
        ctx.addPath(beam)
        ctx.clip()
        let beamColors = [
            CGColor(colorSpace: colorSpace, components: [1.0, 0.95, 0.68, 0.42])!,
            CGColor(colorSpace: colorSpace, components: [1.0, 0.95, 0.68, 0.0])!
        ] as CFArray
        if let grad = CGGradient(colorsSpace: colorSpace, colors: beamColors, locations: [0.0, 1.0]) {
            ctx.drawLinearGradient(grad, start: CGPoint(x: 24, y: 18), end: CGPoint(x: 126, y: 18), options: [])
        }
        ctx.restoreGState()

        // Rubber treads chassis
        let trackRect = CGRect(x: -28, y: 1, width: 54, height: 13)
        let trackPath = CGPath(roundedRect: trackRect, cornerWidth: 6.5, cornerHeight: 6.5, transform: nil)
        ctx.setFillColor(red: 0.16, green: 0.18, blue: 0.21, alpha: 0.98)
        ctx.addPath(trackPath)
        ctx.fillPath()

        // Rolling inner track wheels & tread notches
        ctx.setFillColor(red: 0.92, green: 0.72, blue: 0.16, alpha: 0.95)
        for wx in [CGFloat(-20), -8, 4, 16] {
            ctx.fillEllipse(in: CGRect(x: wx - 4.0, y: 3.5, width: 8.0, height: 8.0))
            // Animated rotating spoke dot
            let sx = wx + cos(plough.wheelPhase) * 2.1
            let sy = 7.5 + sin(plough.wheelPhase) * 2.1
            ctx.setFillColor(red: 0.22, green: 0.24, blue: 0.28, alpha: 0.95)
            ctx.fillEllipse(in: CGRect(x: sx - 1.1, y: sy - 1.1, width: 2.2, height: 2.2))
            ctx.setFillColor(red: 0.92, green: 0.72, blue: 0.16, alpha: 0.95)
        }

        // Bold crimson snowcat lower body & engine deck
        let bodyRect = CGRect(x: -26, y: 12, width: 50, height: 12)
        ctx.setFillColor(red: 0.86, green: 0.18, blue: 0.18, alpha: 0.98)
        ctx.addPath(CGPath(roundedRect: bodyRect, cornerWidth: 3.5, cornerHeight: 3.5, transform: nil))
        ctx.fillPath()

        // Yellow safety stripe
        ctx.setFillColor(red: 0.98, green: 0.80, blue: 0.18, alpha: 0.98)
        ctx.fill(CGRect(x: -25, y: 15, width: 48, height: 2.8))

        // Cabin enclosure
        let cab = CGMutablePath()
        cab.move(to: CGPoint(x: -16, y: 23))
        cab.addLine(to: CGPoint(x: -12, y: 37))
        cab.addLine(to: CGPoint(x: 11, y: 37))
        cab.addLine(to: CGPoint(x: 18, y: 23))
        cab.closeSubpath()
        ctx.setFillColor(red: 0.88, green: 0.20, blue: 0.20, alpha: 0.98)
        ctx.addPath(cab)
        ctx.fillPath()

        // Warm lit cabin glass window
        let winPath = CGMutablePath()
        winPath.move(to: CGPoint(x: -10, y: 25))
        winPath.addLine(to: CGPoint(x: -7.5, y: 34.5))
        winPath.addLine(to: CGPoint(x: 9, y: 34.5))
        winPath.addLine(to: CGPoint(x: 14, y: 25))
        winPath.closeSubpath()
        ctx.setFillColor(red: 0.82, green: 0.94, blue: 1.0, alpha: 0.92)
        ctx.addPath(winPath)
        ctx.fillPath()

        // Flashing amber roof beacon
        let beaconGlow = 0.50 + 0.50 * sin(plough.beaconPhase)
        drawRadialGlow(ctx: ctx, center: CGPoint(x: -1, y: 40), radius: 14, r: 1.0, g: 0.68, b: 0.10, centerAlpha: 0.65 * beaconGlow)
        ctx.setFillColor(red: 1.0, green: 0.72, blue: 0.12, alpha: 0.98)
        ctx.fillEllipse(in: CGRect(x: -4, y: 37, width: 6, height: 5.5))

        // Headlight lens
        ctx.setFillColor(red: 1.0, green: 0.98, blue: 0.78, alpha: 0.98)
        ctx.fillEllipse(in: CGRect(x: 21, y: 17, width: 4.5, height: 5.0))

        // Curved steel front plow blade + hydraulic arm
        ctx.setStrokeColor(red: 0.34, green: 0.38, blue: 0.44, alpha: 0.98)
        ctx.setLineWidth(3.0)
        ctx.move(to: CGPoint(x: 22, y: 12))
        ctx.addLine(to: CGPoint(x: 36, y: 10))
        ctx.strokePath()

        let blade = CGMutablePath()
        blade.move(to: CGPoint(x: 34, y: 25))
        blade.addQuadCurve(to: CGPoint(x: 45, y: 2), control: CGPoint(x: 32, y: 10))
        blade.addLine(to: CGPoint(x: 40, y: 1))
        blade.addQuadCurve(to: CGPoint(x: 30, y: 24), control: CGPoint(x: 28, y: 10))
        blade.closeSubpath()
        ctx.setFillColor(red: 0.98, green: 0.78, blue: 0.16, alpha: 0.98)
        ctx.addPath(blade)
        ctx.fillPath()

        ctx.restoreGState()
    }

    // MARK: - Formula 1 Race Cars Vector Renderer

    private func drawFormula1Cars(
        ctx: CGContext,
        cars: [Formula1CarState],
        windows: [TrackedDesktopWindow],
        bounds: CGRect,
        time: CGFloat
    ) {
        for car in cars {
            if car.isOnWindow && !car.isAirborne, let winIdx = windows.firstIndex(where: { $0.id == car.targetWindowID }), winIdx > 0 {
                ctx.saveGState()
                let clipPath = CGMutablePath()
                clipPath.addRect(bounds)
                for frontIdx in 0..<winIdx {
                    clipPath.addRect(windows[frontIdx].frameInScreenLocal)
                }
                ctx.addPath(clipPath)
                ctx.clip(using: .evenOdd)
                drawSingleFormula1Car(ctx: ctx, car: car, time: time)
                ctx.restoreGState()
            } else {
                drawSingleFormula1Car(ctx: ctx, car: car, time: time)
            }
        }
    }

    private func drawSingleFormula1Car(ctx: CGContext, car: Formula1CarState, time: CGFloat) {
        let p = car.livery.primaryRGB
        let a = car.livery.accentRGB
        let h = car.livery.helmetRGB
        let tRing = car.livery.tyreRingRGB

        ctx.saveGState()
        ctx.translateBy(x: car.x, y: car.y)
        ctx.scaleBy(x: (car.facingRight ? 1.0 : -1.0) * car.scale, y: car.scale)

        if car.isAirborne {
            let pitch = max(-0.32, min(0.32, atan2(car.vy, max(80, abs(car.vx))) * 0.65))
            ctx.rotate(by: pitch)
        }

        // Ground contact shadow
        ctx.setFillColor(red: 0.0, green: 0.0, blue: 0.0, alpha: car.isAirborne ? 0.16 : 0.34)
        ctx.fillEllipse(in: CGRect(x: -29, y: -2.0, width: 58, height: 4.5))

        // Speed streaks behind car when DRS boost is active
        let speedRatio = car.boostTimer > 0 ? 1.0 : 0.55
        ctx.setStrokeColor(red: 0.94, green: 0.97, blue: 1.0, alpha: 0.28 * speedRatio)
        ctx.setLineWidth(1.1)
        ctx.setLineCap(.round)
        for lineIdx in 0..<3 {
            let ly = 4.5 + CGFloat(lineIdx) * 4.2
            let len: CGFloat = (car.boostTimer > 0 ? 28.0 : 15.0) - CGFloat(lineIdx) * 3.5
            let xOff: CGFloat = -32.0 - CGFloat(lineIdx) * 4.0
            ctx.move(to: CGPoint(x: xOff, y: ly))
            ctx.addLine(to: CGPoint(x: xOff - len, y: ly))
        }
        ctx.strokePath()

        // Titanium under-floor spark flash when boosting
        if car.boostTimer > 0 {
            drawRadialGlow(
                ctx: ctx,
                center: CGPoint(x: -14, y: 2.5),
                radius: 12.0,
                r: 1.0,
                g: 0.68,
                b: 0.16,
                centerAlpha: 0.45
            )
        }

        // Carbon floor plank
        ctx.setFillColor(red: 0.11, green: 0.12, blue: 0.15, alpha: 0.98)
        ctx.fill(CGRect(x: -24, y: 2.2, width: 49, height: 2.0))

        // Rear wing assembly (with DRS animated flap)
        ctx.setFillColor(red: 0.12, green: 0.13, blue: 0.16, alpha: 0.98)
        ctx.fill(CGRect(x: -28.5, y: 5.5, width: 2.6, height: 10.5)) // Endplate pillar
        ctx.fill(CGRect(x: -29.5, y: 12.5, width: 6.5, height: 2.2)) // Main plane
        ctx.saveGState()
        ctx.translateBy(x: -26.5, y: 14.5)
        ctx.rotate(by: car.drsOpen ? -0.34 : 0.12)
        ctx.setFillColor(red: a.0, green: a.1, blue: a.2, alpha: 0.98)
        ctx.fill(CGRect(x: -3.2, y: 0.0, width: 6.2, height: 1.9))
        ctx.restoreGState()

        // Blinking red ERS / Rain taillight
        let tailBlink = 0.45 + 0.55 * sin(time * 16.0 + CGFloat(car.targetWindowID % 7))
        ctx.setFillColor(red: 1.0, green: 0.14, blue: 0.12, alpha: tailBlink)
        ctx.fillEllipse(in: CGRect(x: -28.5, y: 4.5, width: 2.6, height: 2.6))

        // Sculpted F1 monocoque, sidepod, airbox & nosecone
        let body = CGMutablePath()
        body.move(to: CGPoint(x: -26, y: 4.0))
        body.addLine(to: CGPoint(x: -22, y: 9.2))
        body.addLine(to: CGPoint(x: -10, y: 11.4)) // Engine cover
        body.addLine(to: CGPoint(x: -4, y: 13.5))  // Airbox intake
        body.addLine(to: CGPoint(x: 1, y: 13.5))
        body.addLine(to: CGPoint(x: 3, y: 9.8))    // Cockpit rim
        body.addLine(to: CGPoint(x: 10, y: 9.2))
        body.addQuadCurve(to: CGPoint(x: 30, y: 4.4), control: CGPoint(x: 21, y: 8.6)) // Nosecone drop
        body.addLine(to: CGPoint(x: 29, y: 3.3))
        body.addLine(to: CGPoint(x: -26, y: 3.3))
        body.closeSubpath()

        ctx.setFillColor(red: p.0, green: p.1, blue: p.2, alpha: 0.99)
        ctx.addPath(body)
        ctx.fillPath()

        // Livery sidepod accent stripe
        let stripe = CGMutablePath()
        stripe.move(to: CGPoint(x: -17, y: 5.4))
        stripe.addLine(to: CGPoint(x: 10, y: 6.4))
        stripe.addLine(to: CGPoint(x: 18, y: 5.0))
        stripe.addLine(to: CGPoint(x: -16, y: 4.1))
        stripe.closeSubpath()
        ctx.setFillColor(red: a.0, green: a.1, blue: a.2, alpha: 0.96)
        ctx.addPath(stripe)
        ctx.fillPath()

        // Driver helmet inside cockpit
        ctx.setFillColor(red: h.0, green: h.1, blue: h.2, alpha: 0.98)
        ctx.fillEllipse(in: CGRect(x: 1.5, y: 9.0, width: 4.8, height: 4.6))
        // Dark visor slit
        ctx.setFillColor(red: 0.08, green: 0.10, blue: 0.14, alpha: 0.95)
        ctx.fill(CGRect(x: 4.0, y: 10.7, width: 2.2, height: 1.2))

        // Halo cockpit protection bar
        ctx.setStrokeColor(red: 0.12, green: 0.13, blue: 0.16, alpha: 0.98)
        ctx.setLineWidth(1.6)
        ctx.move(to: CGPoint(x: -1.5, y: 11.4))
        ctx.addQuadCurve(to: CGPoint(x: 9.5, y: 9.2), control: CGPoint(x: 5.2, y: 13.8))
        ctx.strokePath()

        // Front wing assembly
        let frontWing = CGMutablePath()
        frontWing.move(to: CGPoint(x: 23, y: 2.2))
        frontWing.addLine(to: CGPoint(x: 32.5, y: 2.2))
        frontWing.addLine(to: CGPoint(x: 31.0, y: 5.2))
        frontWing.addLine(to: CGPoint(x: 24.5, y: 4.6))
        frontWing.closeSubpath()
        ctx.setFillColor(red: 0.12, green: 0.13, blue: 0.16, alpha: 0.98)
        ctx.addPath(frontWing)
        ctx.fillPath()
        ctx.setFillColor(red: a.0, green: a.1, blue: a.2, alpha: 0.96)
        ctx.fill(CGRect(x: 25.0, y: 3.7, width: 6.2, height: 1.1))

        // Front & Rear Wide Slick Tires with Pirelli Compound Rings
        drawF1Wheel(ctx: ctx, center: CGPoint(x: -19.0, y: 5.8), radius: 5.8, phase: car.wheelPhase, ringRGB: tRing)
        drawF1Wheel(ctx: ctx, center: CGPoint(x: 17.5, y: 5.5), radius: 5.5, phase: car.wheelPhase, ringRGB: tRing)

        ctx.restoreGState()
    }

    private func drawF1Wheel(
        ctx: CGContext,
        center: CGPoint,
        radius: CGFloat,
        phase: CGFloat,
        ringRGB: (CGFloat, CGFloat, CGFloat)
    ) {
        let rect = CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2)
        ctx.setFillColor(red: 0.08, green: 0.09, blue: 0.11, alpha: 0.99)
        ctx.fillEllipse(in: rect)

        // Colored tire compound sidewall stripe
        let ringR = radius * 0.72
        ctx.setStrokeColor(red: ringRGB.0, green: ringRGB.1, blue: ringRGB.2, alpha: 0.92)
        ctx.setLineWidth(1.1)
        ctx.strokeEllipse(in: CGRect(x: center.x - ringR, y: center.y - ringR, width: ringR * 2, height: ringR * 2))

        // Wheel hub + rotating spoke highlights
        let hubR = radius * 0.44
        ctx.setFillColor(red: 0.24, green: 0.26, blue: 0.30, alpha: 0.98)
        ctx.fillEllipse(in: CGRect(x: center.x - hubR, y: center.y - hubR, width: hubR * 2, height: hubR * 2))

        ctx.setStrokeColor(red: 0.72, green: 0.75, blue: 0.80, alpha: 0.85)
        ctx.setLineWidth(0.9)
        for s in 0..<2 {
            let ang = phase + CGFloat(s) * (.pi * 0.5)
            ctx.move(to: CGPoint(x: center.x - cos(ang) * hubR, y: center.y - sin(ang) * hubR))
            ctx.addLine(to: CGPoint(x: center.x + cos(ang) * hubR, y: center.y + sin(ang) * hubR))
        }
        ctx.strokePath()
    }

    private func drawFormula1Debris(ctx: CGContext, debris: [Formula1DebrisPiece]) {
        for piece in debris {
            let remaining = piece.maxLife - piece.age
            guard remaining > 0 else { continue }
            let alpha = min(1.0, remaining / 0.65)
            let p = piece.livery.primaryRGB
            let a = piece.livery.accentRGB
            let tRing = piece.livery.tyreRingRGB

            ctx.saveGState()
            ctx.translateBy(x: piece.x, y: piece.y)
            ctx.rotate(by: piece.rotation)
            ctx.scaleBy(x: piece.scale, y: piece.scale)
            ctx.setAlpha(alpha)

            switch piece.kind {
            case .wheel:
                drawF1Wheel(ctx: ctx, center: .zero, radius: 5.6, phase: piece.rotation * 2.0, ringRGB: tRing)

            case .frontWing:
                let wing = CGMutablePath()
                wing.move(to: CGPoint(x: -7, y: -2.2))
                wing.addLine(to: CGPoint(x: 7.5, y: -1.8))
                wing.addLine(to: CGPoint(x: 6.0, y: 2.4))
                wing.addLine(to: CGPoint(x: -5.5, y: 1.8))
                wing.closeSubpath()
                ctx.setFillColor(red: 0.12, green: 0.13, blue: 0.16, alpha: 0.98)
                ctx.addPath(wing)
                ctx.fillPath()
                ctx.setFillColor(red: a.0, green: a.1, blue: a.2, alpha: 0.96)
                ctx.fill(CGRect(x: -4.5, y: 0.2, width: 9.0, height: 1.3))

            case .rearWing:
                ctx.setFillColor(red: 0.12, green: 0.13, blue: 0.16, alpha: 0.98)
                ctx.fill(CGRect(x: -4.5, y: -5.0, width: 2.4, height: 10.0))
                ctx.fill(CGRect(x: -5.5, y: 1.8, width: 8.0, height: 2.2))
                ctx.setFillColor(red: a.0, green: a.1, blue: a.2, alpha: 0.96)
                ctx.fill(CGRect(x: -4.5, y: 4.2, width: 7.2, height: 1.8))

            case .nosecone:
                let nose = CGMutablePath()
                nose.move(to: CGPoint(x: -8, y: -2.5))
                nose.addLine(to: CGPoint(x: -6, y: 3.2))
                nose.addQuadCurve(to: CGPoint(x: 9.5, y: -0.5), control: CGPoint(x: 3.5, y: 2.4))
                nose.addLine(to: CGPoint(x: 8.5, y: -2.5))
                nose.closeSubpath()
                ctx.setFillColor(red: p.0, green: p.1, blue: p.2, alpha: 0.98)
                ctx.addPath(nose)
                ctx.fillPath()
                ctx.setFillColor(red: a.0, green: a.1, blue: a.2, alpha: 0.95)
                ctx.fill(CGRect(x: -5.0, y: -1.4, width: 9.5, height: 1.2))

            case .sidepod:
                let pod = CGMutablePath()
                pod.move(to: CGPoint(x: -9, y: -3.2))
                pod.addLine(to: CGPoint(x: -6, y: 4.2))
                pod.addLine(to: CGPoint(x: 7, y: 3.4))
                pod.addLine(to: CGPoint(x: 9.5, y: -2.6))
                pod.closeSubpath()
                ctx.setFillColor(red: p.0, green: p.1, blue: p.2, alpha: 0.98)
                ctx.addPath(pod)
                ctx.fillPath()
                ctx.setFillColor(red: a.0, green: a.1, blue: a.2, alpha: 0.94)
                ctx.fill(CGRect(x: -5.5, y: -0.8, width: 11.5, height: 1.7))

            case .carbonShard:
                let shard = CGMutablePath()
                shard.move(to: CGPoint(x: -5.5, y: -1.4))
                shard.addLine(to: CGPoint(x: 0.5, y: 2.2))
                shard.addLine(to: CGPoint(x: 5.5, y: -0.6))
                shard.addLine(to: CGPoint(x: -1.5, y: -2.2))
                shard.closeSubpath()
                ctx.setFillColor(red: 0.14, green: 0.15, blue: 0.18, alpha: 0.95)
                ctx.addPath(shard)
                ctx.fillPath()
            }

            ctx.restoreGState()
        }
    }

    private func drawFormula1Explosions(ctx: CGContext, explosions: [Formula1Explosion]) {
        for exp in explosions {
            let progress = min(1.0, max(0, exp.age / exp.maxLife))
            let fade = 1.0 - progress
            let grow = min(1.0, progress / 0.24)
            let radius = exp.maxRadius * (0.35 + 0.65 * grow)

            ctx.saveGState()
            ctx.translateBy(x: exp.x, y: exp.y)

            // 1. Billowing dark smoke ring behind fireball
            if progress > 0.08 {
                let smokeAlpha = min(0.55, (progress - 0.08) * 1.4) * fade
                for lobe in 0..<5 {
                    let ang = CGFloat(lobe) * (2.0 * .pi / 5.0) + CGFloat(exp.seed % 11) * 0.4
                    let dist = radius * (0.28 + progress * 0.34)
                    drawRadialGlow(
                        ctx: ctx,
                        center: CGPoint(x: cos(ang) * dist, y: sin(ang) * dist + progress * 14.0),
                        radius: radius * 0.52,
                        r: 0.16,
                        g: 0.14,
                        b: 0.14,
                        centerAlpha: smokeAlpha
                    )
                }
            }

            // 2. Fiery orange-red multi-lobe explosion fireball
            if progress < 0.78 {
                let fireFade = max(0, 1.0 - progress / 0.78)
                drawRadialGlow(
                    ctx: ctx,
                    center: .zero,
                    radius: radius * 1.05,
                    r: 1.0,
                    g: 0.32,
                    b: 0.06,
                    centerAlpha: 0.85 * fireFade
                )
                for lobe in 0..<4 {
                    let ang = CGFloat(lobe) * (.pi * 0.5) + CGFloat(exp.seed % 7) * 0.6
                    let dist = radius * 0.24 * grow
                    drawRadialGlow(
                        ctx: ctx,
                        center: CGPoint(x: cos(ang) * dist, y: sin(ang) * dist + 3.0),
                        radius: radius * 0.62,
                        r: 1.0,
                        g: 0.62,
                        b: 0.10,
                        centerAlpha: 0.82 * fireFade
                    )
                }
            }

            // 3. Blinding incandescent white-yellow flash core at moment of impact
            if progress < 0.32 {
                let coreFade = max(0, 1.0 - progress / 0.32)
                drawRadialGlow(
                    ctx: ctx,
                    center: .zero,
                    radius: radius * 0.72,
                    r: 1.0,
                    g: 0.96,
                    b: 0.74,
                    centerAlpha: 0.96 * coreFade * coreFade
                )
            }

            ctx.restoreGState()
        }
    }

    // MARK: - Low-Level Vector Helpers

    private func drawRadialGlow(
        ctx: CGContext,
        center: CGPoint,
        radius: CGFloat,
        r: CGFloat,
        g: CGFloat,
        b: CGFloat,
        centerAlpha: CGFloat
    ) {
        guard radius > 0.5 && centerAlpha > 0.005 else { return }
        let colors = [
            CGColor(colorSpace: colorSpace, components: [r, g, b, centerAlpha])!,
            CGColor(colorSpace: colorSpace, components: [r, g, b, centerAlpha * 0.35])!,
            CGColor(colorSpace: colorSpace, components: [r, g, b, 0.0])!
        ] as CFArray
        let locs: [CGFloat] = [0.0, 0.45, 1.0]
        if let gradient = CGGradient(colorsSpace: colorSpace, colors: colors, locations: locs) {
            ctx.drawRadialGradient(
                gradient,
                startCenter: center,
                startRadius: 0,
                endCenter: center,
                endRadius: radius,
                options: []
            )
        }
    }

    private func drawSparkle4(
        ctx: CGContext,
        x: CGFloat,
        y: CGFloat,
        radius: CGFloat,
        r: CGFloat,
        g: CGFloat,
        b: CGFloat,
        alpha: CGFloat
    ) {
        let inner = radius * 0.24
        let path = CGMutablePath()
        path.move(to: CGPoint(x: x, y: y + radius))
        path.addLine(to: CGPoint(x: x + inner, y: y + inner))
        path.addLine(to: CGPoint(x: x + radius, y: y))
        path.addLine(to: CGPoint(x: x + inner, y: y - inner))
        path.addLine(to: CGPoint(x: x, y: y - radius))
        path.addLine(to: CGPoint(x: x - inner, y: y - inner))
        path.addLine(to: CGPoint(x: x - radius, y: y))
        path.addLine(to: CGPoint(x: x - inner, y: y + inner))
        path.closeSubpath()

        ctx.setFillColor(red: r, green: g, blue: b, alpha: alpha)
        ctx.addPath(path)
        ctx.fillPath()
    }

    private func drawStar5(ctx: CGContext, center: CGPoint, outerR: CGFloat, innerR: CGFloat) {
        let path = CGMutablePath()
        for i in 0..<10 {
            let angle = CGFloat(i) * (.pi / 5.0) + (.pi * 0.5)
            let rad = (i % 2 == 0) ? outerR : innerR
            let pt = CGPoint(x: center.x + cos(angle) * rad, y: center.y + sin(angle) * rad)
            if i == 0 {
                path.move(to: pt)
            } else {
                path.addLine(to: pt)
            }
        }
        path.closeSubpath()
        ctx.addPath(path)
    }
}
