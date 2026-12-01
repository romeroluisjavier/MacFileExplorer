import AppKit
import Observation
import SwiftUI

// MARK: - Panel Flotante No Activable Anclado al Notch

/// Panel transparente y no activable que emerge exactamente desde el **Notch** superior de la pantalla.
/// Nunca roba el foco, nunca intercepta clics (`ignoresMouseEvents = true`) y libera su contenido SwiftUI al finalizar.
public final class TapNotchEffectPanel: NSPanel {
    public override var canBecomeKey: Bool { false }
    public override var canBecomeMain: Bool { false }

    public init(contentRect: NSRect) {
        super.init(
            contentRect: contentRect,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        isFloatingPanel = true
        level = NSWindow.Level(rawValue: NSWindow.Level.statusBar.rawValue + 2)
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        backgroundColor = .clear
        isOpaque = false
        hasShadow = false
        ignoresMouseEvents = true
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
    }
}

// MARK: - Payloads de Efecto en el Notch

public enum TapNotchEffectPayload: Equatable, Sendable {
    case tap(
        style: TapNotchAnimationStyle,
        side: TapSide,
        tapCount: Int,
        gestureLabel: String,
        actionLabel: String,
        symbolName: String,
        peakMagnitude: Double
    )
    case welcome(
        style: TapLidWelcomeStyle,
        message: String,
        subtitle: String
    )
}

@MainActor
@Observable
public final class TapNotchEffectState {
    public var payload: TapNotchEffectPayload?
    public var startedAt: Date = Date()
    public var duration: TimeInterval = 1.65
    public var notchBaseWidth: CGFloat = 210
    public var notchTopHeight: CGFloat = 32
    public var triggerToken: UUID = UUID()
}

// MARK: - Controlador Singleton de Efectos en el Notch

@MainActor
public final class TapNotchEffectWindowController {
    public static let shared = TapNotchEffectWindowController()

    private let state = TapNotchEffectState()
    private var panel: TapNotchEffectPanel?
    private var dismissWorkItem: DispatchWorkItem?

    private init() {}

    public var windowNumber: Int? {
        panel?.windowNumber
    }

    public func showTapAnimation(
        style: TapNotchAnimationStyle,
        side: TapSide,
        tapCount: Int,
        gestureLabel: String,
        actionLabel: String,
        symbolName: String,
        peakMagnitude: Double = 0.10,
        duration: TimeInterval = 1.65
    ) {
        present(
            payload: .tap(
                style: style,
                side: side,
                tapCount: tapCount,
                gestureLabel: gestureLabel,
                actionLabel: actionLabel,
                symbolName: symbolName,
                peakMagnitude: peakMagnitude
            ),
            panelSize: CGSize(width: 460, height: 155),
            duration: duration
        )
    }

    public func showWelcomeAnimation(
        style: TapLidWelcomeStyle,
        message: String,
        subtitle: String,
        duration: TimeInterval = 3.6
    ) {
        present(
            payload: .welcome(
                style: style,
                message: message,
                subtitle: subtitle
            ),
            panelSize: CGSize(width: 560, height: 220),
            duration: duration
        )
    }

    public func hideImmediately() {
        dismissWorkItem?.cancel()
        dismissWorkItem = nil
        state.payload = nil
        panel?.orderOut(nil)
        panel?.contentView = nil
    }

    private func present(payload: TapNotchEffectPayload, panelSize: CGSize, duration: TimeInterval) {
        dismissWorkItem?.cancel()

        let targetScreen = preferredNotchScreen()
        let topBarHeight = resolvedTopNotchHeight(for: targetScreen)
        let baseNotchWidth = resolvedBaseNotchWidth(for: targetScreen)

        state.payload = payload
        state.startedAt = Date()
        state.duration = duration
        state.notchBaseWidth = baseNotchWidth
        state.notchTopHeight = topBarHeight
        state.triggerToken = UUID()

        let effectPanel = ensurePanel(size: panelSize)
        positionTopCenter(effectPanel, on: targetScreen, size: panelSize)

        if effectPanel.contentView == nil {
            effectPanel.contentView = NSHostingView(rootView: TapNotchEffectCanvasView(state: state))
        }
        effectPanel.alphaValue = 1.0
        effectPanel.orderFrontRegardless()

        let expectedToken = state.triggerToken
        let work = DispatchWorkItem { [weak self] in
            guard let self, self.state.triggerToken == expectedToken else { return }
            self.hideImmediately()
        }
        dismissWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + duration + 0.08, execute: work)
    }

    private func ensurePanel(size: CGSize) -> TapNotchEffectPanel {
        if let existing = panel {
            return existing
        }
        let created = TapNotchEffectPanel(contentRect: NSRect(origin: .zero, size: size))
        panel = created
        return created
    }

    private func preferredNotchScreen() -> NSScreen? {
        // 1. Si el cursor está sobre un monitor que muestra el Notch (ej. monitor secundario), priorizar ese monitor
        let mouse = NSEvent.mouseLocation
        if let underCursor = NSScreen.screens.first(where: { $0.frame.contains(mouse) }) {
            return underCursor
        }
        // 2. Fallback: pantalla con notch físico o principal
        if let notched = NSScreen.screens.first(where: { $0.safeAreaInsets.top > 0 }) {
            return notched
        }
        return NSScreen.main ?? NSScreen.screens.first
    }

    private func resolvedTopNotchHeight(for screen: NSScreen?) -> CGFloat {
        guard let screen else { return 32 }
        if screen.safeAreaInsets.top > 0 {
            return max(28, screen.safeAreaInsets.top)
        }
        let menuBar = screen.frame.maxY - screen.visibleFrame.maxY
        return max(24, min(menuBar > 0 ? menuBar : 28, 38))
    }

    private func resolvedBaseNotchWidth(for screen: NSScreen?) -> CGFloat {
        guard let screen else { return 210 }
        // Si el reproductor Notch está activo en esta pantalla, usar su ancho visible real para abrazarlo por fuera
        if NotchPreferences.shared.isEnabled,
           let geo = NotchManager.shared.connectedDisplays.first(where: { abs($0.screenFrame.midX - screen.frame.midX) < 4 && abs($0.screenFrame.maxY - screen.frame.maxY) < 4 }) {
            let phase = NotchManager.shared.phase(for: geo.displayID)
            let metrics = NotchSilhouetteMetrics.compute(
                phase: phase == .hidden ? .collapsed : phase,
                geometry: geo,
                prefs: NotchPreferences.shared,
                hasActiveTrack: NotchMediaService.shared.hasActiveTrack
            )
            if metrics.width > 120 {
                return min(metrics.width, 420)
            }
        }
        if let left = screen.auxiliaryTopLeftArea, let right = screen.auxiliaryTopRightArea {
            let gap = right.minX - left.maxX
            if gap > 100 && gap < 340 {
                return gap
            }
        }
        return 210
    }

    private func positionTopCenter(_ panel: TapNotchEffectPanel, on screen: NSScreen?, size: CGSize) {
        guard let screen else { return }
        let x = screen.frame.midX - (size.width / 2.0)
        let y = screen.frame.maxY - size.height
        panel.setFrame(NSRect(x: x, y: y, width: size.width, height: size.height), display: true)
    }
}

// MARK: - Vista Animada Principal (TimelineView activo solo durante el efecto)

private struct TapNotchEffectCanvasView: View {
    @Bindable var state: TapNotchEffectState

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 60.0)) { timeline in
            let elapsed = max(0, timeline.date.timeIntervalSince(state.startedAt))
            let progress = min(max(elapsed / max(state.duration, 0.2), 0.0), 1.0)

            ZStack(alignment: .top) {
                if let payload = state.payload {
                    switch payload {
                    case let .tap(style, side, tapCount, gestureLabel, actionLabel, symbolName, peakMagnitude):
                        TapKnockNotchFXView(
                            style: style,
                            side: side,
                            tapCount: tapCount,
                            gestureLabel: gestureLabel,
                            actionLabel: actionLabel,
                            symbolName: symbolName,
                            peakMagnitude: peakMagnitude,
                            progress: progress,
                            elapsed: elapsed,
                            baseWidth: state.notchBaseWidth,
                            topHeight: state.notchTopHeight
                        )
                    case let .welcome(style, message, subtitle):
                        LidWelcomeNotchFXView(
                            style: style,
                            message: message,
                            subtitle: subtitle,
                            progress: progress,
                            elapsed: elapsed,
                            baseWidth: state.notchBaseWidth,
                            topHeight: state.notchTopHeight
                        )
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
    }
}

// MARK: - 1. Animaciones Flotantes y Transparentes de Tap alrededor del Notch (7 estilos, SIN fondo negro)

private struct TapKnockNotchFXView: View {
    let style: TapNotchAnimationStyle
    let side: TapSide
    let tapCount: Int
    let gestureLabel: String
    let actionLabel: String
    let symbolName: String
    let peakMagnitude: Double
    let progress: Double
    let elapsed: Double
    let baseWidth: CGFloat
    let topHeight: CGFloat

    private var enterCurve: Double {
        let t = min(progress / 0.14, 1.0)
        return 1.0 - pow(1.0 - t, 3.0)
    }

    private var exitCurve: Double {
        guard progress > 0.72 else { return 1.0 }
        let t = min((progress - 0.72) / 0.28, 1.0)
        return 1.0 - (t * t * (3.0 - 2.0 * t))
    }

    private var visibility: Double {
        enterCurve * exitCurve
    }

    private var accentColor: Color {
        switch style {
        case .sideRipple:
            return side == .left ? Color(red: 0.22, green: 0.66, blue: 1.0) : Color(red: 0.78, green: 0.42, blue: 1.0)
        case .pulseWave:
            return Color(red: 0.14, green: 0.88, blue: 0.98)
        case .neonBorder:
            return Color(red: 0.98, green: 0.30, blue: 0.84)
        case .sparkBurst:
            return Color(red: 1.0, green: 0.82, blue: 0.28)
        case .seismicBars:
            return Color(red: 0.24, green: 0.94, blue: 0.58)
        case .laserScan:
            return Color(red: 0.10, green: 0.96, blue: 0.90)
        case .floatingBadge:
            return Color(red: 0.46, green: 0.74, blue: 1.0)
        }
    }

    var body: some View {
        let rimWidth: CGFloat = baseWidth + 12.0
        let rimHeight: CGFloat = topHeight + 2.0
        let enterDrift: Double = (1.0 - enterCurve) * -10.0
        let exitDrift: Double = max(0.0, progress - 0.72) * 14.0
        let floatDriftY = CGFloat(10.0 + enterDrift + exitDrift)

        ZStack(alignment: .top) {
            // Capa 1: Efectos orgánicos 100% transparentes y sin ningún recuadro ni contorno rectangular
            transparentEffectLayer(rimWidth: rimWidth, rimHeight: rimHeight)

            // Capa 2: Etiqueta flotante libre (solo ícono, puntos y texto con sombra, cero recuadro)
            floatingTransparentCaption
                .offset(y: rimHeight + floatDriftY)
                .opacity(visibility)
                .scaleEffect(0.90 + 0.10 * enterCurve)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    /// Etiqueta flotante ultraliviana sin fondo ni recuadro: ícono luminoso + puntos de golpe + texto con sombra nítida.
    private var floatingTransparentCaption: some View {
        HStack(spacing: 7) {
            Image(systemName: symbolName)
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(accentColor)
                .shadow(color: Color.black.opacity(0.92), radius: 3, y: 1)
                .shadow(color: accentColor.opacity(0.90), radius: 8)

            HStack(spacing: 3.5) {
                ForEach(0..<tapCount, id: \.self) { _ in
                    Circle()
                        .fill(accentColor)
                        .frame(width: 5.5, height: 5.5)
                        .shadow(color: Color.black.opacity(0.85), radius: 2)
                        .shadow(color: accentColor.opacity(0.95), radius: 5)
                }
            }

            Text(actionLabel)
                .font(.system(size: 13.5, weight: .bold, design: .rounded))
                .foregroundStyle(Color.white)
                .lineLimit(1)
                .shadow(color: Color.black.opacity(0.95), radius: 3, y: 1)
                .shadow(color: Color.black.opacity(0.78), radius: 7, y: 2)
                .shadow(color: accentColor.opacity(0.65), radius: 10)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 3)
    }

    @ViewBuilder
    private func transparentEffectLayer(rimWidth: CGFloat, rimHeight: CGFloat) -> some View {
        switch style {
        case .sideRipple:
            // 1. Arcos abiertos de impacto lateral + destello direccional suave (SIN recuadro)
            ZStack {
                let sideDir: CGFloat = (side == .left) ? -1.0 : 1.0
                let edgeX: CGFloat = sideDir * (rimWidth / 2.0 + 6.0)

                // Resplandor radial abierto en el costado golpeado
                Circle()
                    .fill(
                        RadialGradient(
                            colors: [accentColor.opacity(0.45 * exitCurve), Color.clear],
                            center: .center,
                            startRadius: 2,
                            endRadius: 34
                        )
                    )
                    .frame(width: 68, height: 68)
                    .offset(x: edgeX, y: rimHeight * 0.45)

                // 3 arcos curvos expansivos hacia afuera
                ForEach(0..<3, id: \.self) { idx in
                    let wave = max(0, min(1, progress * 1.45 - Double(idx) * 0.16))
                    let drift = CGFloat(wave) * 58.0
                    let xPos = edgeX + sideDir * drift
                    let arcSize = 20.0 + CGFloat(wave) * 42.0
                    Circle()
                        .trim(from: side == .left ? 0.32 : 0.82, to: side == .left ? 0.68 : 1.0)
                        .stroke(
                            accentColor.opacity((1.0 - wave) * 0.92 * exitCurve),
                            style: StrokeStyle(lineWidth: 2.8 - CGFloat(wave) * 1.6, lineCap: .round)
                        )
                        .frame(width: arcSize, height: arcSize)
                        .shadow(color: accentColor.opacity(0.75), radius: 6)
                        .offset(x: xPos, y: rimHeight * 0.45)
                }
            }

        case .pulseWave:
            // 2. 3 ondas semicirculares suaves descendiendo del centro superior (SIN recuadro rectangular)
            Canvas { ctx, size in
                let centerX: CGFloat = size.width / 2.0
                let originY: CGFloat = rimHeight * 0.65
                for idx in 0..<3 {
                    let wave = max(0.0, min(1.0, progress * 1.35 - Double(idx) * 0.18))
                    let rx: CGFloat = rimWidth * 0.42 + CGFloat(wave) * 115.0
                    let ry: CGFloat = 14.0 + CGFloat(wave) * 62.0
                    let alpha = (1.0 - wave) * 0.82 * exitCurve
                    let arcRect = CGRect(x: centerX - rx, y: originY - ry, width: rx * 2.0, height: ry * 2.0)
                    var path = Path()
                    path.addArc(
                        center: CGPoint(x: centerX, y: originY),
                        radius: 1.0,
                        startAngle: .degrees(8),
                        endAngle: .degrees(172),
                        clockwise: false
                    )
                    // Transformar arco unitario a elipse semicircular inferior abierta
                    let transform = CGAffineTransform(translationX: centerX, y: originY)
                        .scaledBy(x: rx, y: ry)
                        .translatedBy(x: -centerX, y: -originY)
                    _ = arcRect
                    ctx.stroke(
                        path.applying(transform),
                        with: .linearGradient(
                            Gradient(colors: [Color.clear, accentColor.opacity(alpha), Color.white.opacity(alpha * 0.7), accentColor.opacity(alpha), Color.clear]),
                            startPoint: CGPoint(x: centerX - rx, y: originY),
                            endPoint: CGPoint(x: centerX + rx, y: originY)
                        ),
                        style: StrokeStyle(lineWidth: CGFloat(2.6 - wave * 1.6), lineCap: .round)
                    )
                }
            }
            .frame(width: 460, height: 145)

        case .neonBorder:
            // 3. Cinta luminosa neón fluida y difuminada debajo del borde inferior (SIN marco ni líneas verticales)
            Canvas { ctx, size in
                let centerX: CGFloat = size.width / 2.0
                let y: CGFloat = rimHeight + 2.0
                let halfW: CGFloat = min(rimWidth * 0.56, 200.0)
                let shift = CGFloat(sin(elapsed * 4.5) * 28.0)

                // Brillo difuminado neón tipo aurora en arco suave
                let glowRect = CGRect(x: centerX - halfW + shift * 0.4, y: y - 10, width: halfW * 2.0, height: 52)
                ctx.fill(
                    Path(ellipseIn: glowRect),
                    with: .radialGradient(
                        Gradient(colors: [
                            Color.pink.opacity(0.28 * visibility),
                            Color.cyan.opacity(0.18 * visibility),
                            Color.clear
                        ]),
                        center: CGPoint(x: centerX + shift * 0.4, y: y + 6),
                        startRadius: 4,
                        endRadius: halfW
                    )
                )

                // Haz curvo neón multicolor abierto (sin bordes laterales ni techo)
                var ribbon = Path()
                ribbon.move(to: CGPoint(x: centerX - halfW, y: y - 2))
                ribbon.addQuadCurve(
                    to: CGPoint(x: centerX + halfW, y: y - 2),
                    control: CGPoint(x: centerX + shift, y: y + 10)
                )
                ctx.stroke(
                    ribbon,
                    with: .linearGradient(
                        Gradient(colors: [Color.clear, .cyan.opacity(visibility), .pink.opacity(visibility), .yellow.opacity(visibility), .purple.opacity(visibility), Color.clear]),
                        startPoint: CGPoint(x: centerX - halfW, y: y),
                        endPoint: CGPoint(x: centerX + halfW, y: y)
                    ),
                    style: StrokeStyle(lineWidth: 3.2, lineCap: .round)
                )
            }
            .frame(width: 460, height: 130)

        case .sparkBurst:
            // 4. Chispas estelares flotantes saliendo del borde inferior del Notch (SIN recuadro)
            Canvas { ctx, size in
                let centerX = size.width / 2.0
                let originY = rimHeight * 0.85
                let colors: [Color] = [.yellow, .cyan, .pink, .orange, .white, .mint]
                for i in 0..<28 {
                    let seed = Double(i) * 1.6180339
                    let angle = (Double(i) / 27.0) * .pi
                    let speed = 52.0 + (sin(seed * 7.7) * 0.5 + 0.5) * 90.0
                    let p = min(progress * 1.28, 1.0)
                    let dx = cos(angle) * speed * p * 1.45
                    let dy = sin(angle) * speed * p * 0.58 + (p * p * 30.0)
                    let px = centerX + CGFloat(dx)
                    let py = originY + CGFloat(dy)
                    let twinkle = 0.55 + 0.45 * abs(sin(elapsed * 14.0 + seed))
                    let alpha = max(0, (1.0 - p) * exitCurve * twinkle)
                    let r = CGFloat(2.0 + (i % 3 == 0 ? 2.2 : 0.8)) * CGFloat(1.0 - p * 0.45)

                    let color = colors[i % colors.count].opacity(alpha)
                    if i % 4 == 0 {
                        var star = Path()
                        star.move(to: CGPoint(x: px - r * 1.9, y: py))
                        star.addLine(to: CGPoint(x: px + r * 1.9, y: py))
                        star.move(to: CGPoint(x: px, y: py - r * 1.9))
                        star.addLine(to: CGPoint(x: px, y: py + r * 1.9))
                        ctx.stroke(star, with: .color(color), lineWidth: 1.5)
                    } else {
                        ctx.fill(
                            Path(ellipseIn: CGRect(x: px - r, y: py - r, width: r * 2, height: r * 2)),
                            with: .color(color)
                        )
                    }
                }
            }
            .frame(width: 450, height: 145)

        case .seismicBars:
            // 5. Alas sísmicas flotantes a izquierda y derecha por fuera del Notch visible (SIN recuadro)
            HStack(spacing: rimWidth + 16) {
                seismicWing(reverse: true)
                seismicWing(reverse: false)
            }
            .frame(height: rimHeight)
            .opacity(visibility)

        case .laserScan:
            // 6. Cometa láser abierto deslizando por debajo del Notch (SIN recuadro)
            let sweep = sin(elapsed * 5.8) * 0.5 + 0.5
            let xOffset = CGFloat(sweep - 0.5) * (rimWidth + 20)
            ZStack(alignment: .top) {
                // Halo suave de estela
                Capsule()
                    .fill(
                        LinearGradient(
                            colors: [Color.clear, accentColor.opacity(0.95), Color.white, accentColor.opacity(0.95), Color.clear],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                    .frame(width: 88, height: 3.5)
                    .shadow(color: accentColor, radius: 10)
                    .offset(x: xOffset, y: rimHeight)
                    .opacity(visibility)

                // Chispa central del cometa
                Circle()
                    .fill(Color.white)
                    .frame(width: 6, height: 6)
                    .shadow(color: accentColor, radius: 8)
                    .offset(x: xOffset, y: rimHeight - 1.5)
                    .opacity(visibility)
            }

        case .floatingBadge:
            // 7. Orbes flotantes translúcidos emergiendo suavemente desde ambos lados (SIN recuadro)
            Canvas { ctx, size in
                let centerX = size.width / 2.0
                let baseY = rimHeight * 0.72
                let orbColors: [Color] = [accentColor, .cyan, .purple, .white]
                for i in 0..<12 {
                    let seed = Double(i) * 2.31
                    let dir: Double = (i % 2 == 0) ? -1.0 : 1.0
                    let p: Double = min(progress * 1.2, 1.0)
                    let radialSpread: Double = Double(rimWidth) * 0.34 + Double(i / 2) * 18.0 + p * 42.0
                    let x: CGFloat = centerX + CGFloat(dir * radialSpread)
                    let verticalWave: Double = sin(elapsed * 4.0 + seed) * 8.0 + p * 36.0
                    let y: CGFloat = baseY + CGFloat(verticalWave)
                    let baseR: Double = 5.5 + Double(i % 3) * 3.0
                    let r: CGFloat = CGFloat(baseR * (0.6 + 0.4 * enterCurve))
                    let alpha = max(0, (1.0 - p * 0.72) * visibility * 0.72)
                    let c = orbColors[i % orbColors.count]
                    ctx.fill(
                        Path(ellipseIn: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)),
                        with: .radialGradient(
                            Gradient(colors: [c.opacity(alpha), c.opacity(0)]),
                            center: CGPoint(x: x, y: y),
                            startRadius: 0,
                            endRadius: r
                        )
                    )
                }
            }
            .frame(width: 450, height: 135)
        }
    }

    private func seismicWing(reverse: Bool) -> some View {
        let boost = min(max(peakMagnitude * 7.0, 0.55), 1.0)
        return HStack(alignment: .center, spacing: 3.5) {
            ForEach(0..<6, id: \.self) { idx in
                let order = reverse ? (5 - idx) : idx
                let damp = exp(-elapsed * 2.1)
                let wave = abs(sin(elapsed * 20.0 - Double(order) * 0.65))
                let falloff = 1.0 - Double(order) * 0.12
                let h = max(5.0, (5.0 + 22.0 * wave * damp * boost * falloff))
                Capsule()
                    .fill(
                        LinearGradient(
                            colors: [accentColor, Color.cyan],
                            startPoint: .bottom,
                            endPoint: .top
                        )
                    )
                    .frame(width: 3.5, height: CGFloat(h))
                    .shadow(color: accentColor.opacity(0.8), radius: 5)
            }
        }
    }
}

// MARK: - 2. Mensaje de Bienvenida Flotante con Efectos Especiales saliendo del Notch (5 estilos, SIN recuadro)

private struct LidWelcomeNotchFXView: View {
    let style: TapLidWelcomeStyle
    let message: String
    let subtitle: String
    let progress: Double
    let elapsed: Double
    let baseWidth: CGFloat
    let topHeight: CGFloat

    private var enterCurve: Double {
        let t = min(progress / 0.14, 1.0)
        return 1.0 - pow(1.0 - t, 3.0)
    }

    private var exitCurve: Double {
        guard progress > 0.80 else { return 1.0 }
        let t = min((progress - 0.80) / 0.20, 1.0)
        return 1.0 - (t * t * (3.0 - 2.0 * t))
    }

    private var visibility: Double {
        enterCurve * exitCurve
    }

    private var palette: [Color] {
        switch style {
        case .auroraWave:
            return [Color(red: 0.12, green: 0.92, blue: 0.72), Color(red: 0.30, green: 0.52, blue: 1.0), Color(red: 0.74, green: 0.30, blue: 0.98)]
        case .confettiParty:
            return [.pink, .yellow, .cyan, .orange, .green]
        case .cyberHologram:
            return [Color(red: 0.05, green: 0.95, blue: 0.98), Color(red: 0.20, green: 0.60, blue: 1.0)]
        case .goldenSpotlight:
            return [Color(red: 1.0, green: 0.84, blue: 0.38), Color(red: 0.98, green: 0.56, blue: 0.18)]
        case .retroArcade:
            return [Color(red: 1.0, green: 0.18, blue: 0.62), Color(red: 1.0, green: 0.72, blue: 0.12), Color(red: 0.18, green: 0.88, blue: 1.0)]
        }
    }

    private var primaryColor: Color {
        palette.first ?? .cyan
    }

    var body: some View {
        let rimWidth: CGFloat = baseWidth + 10.0
        let rimHeight: CGFloat = topHeight + 2.0
        let driftY = CGFloat(14.0 + (1.0 - enterCurve) * -14.0)

        ZStack(alignment: .top) {
            // Capa 1: Efectos de luz, haces y partículas 100% transparentes descendiendo del Notch real (SIN ningún recuadro)
            welcomeAmbientCanvas(rimWidth: rimWidth, rimHeight: rimHeight)

            // Capa 2: Saludo animado flotando libremente en el haz de luz (SIN recuadro ni caja negra)
            VStack(spacing: 5) {
                HStack(spacing: 11) {
                    ZStack {
                        Circle()
                            .fill(
                                RadialGradient(
                                    colors: [primaryColor.opacity(0.55), primaryColor.opacity(0.0)],
                                    center: .center,
                                    startRadius: 2,
                                    endRadius: 24
                                )
                            )
                            .frame(width: 44, height: 44)
                            .scaleEffect(1.0 + 0.10 * sin(elapsed * 5.5))

                        Image(systemName: style.symbolName)
                            .font(.system(size: 20, weight: .bold))
                            .foregroundStyle(
                                LinearGradient(colors: palette, startPoint: .topLeading, endPoint: .bottomTrailing)
                            )
                            .shadow(color: Color.black.opacity(0.85), radius: 3, y: 1)
                            .shadow(color: primaryColor.opacity(0.9), radius: 10)
                    }

                    VStack(alignment: .leading, spacing: 2) {
                        Text(revealedMessage)
                            .font(.system(size: 17, weight: .heavy, design: style == .cyberHologram || style == .retroArcade ? .monospaced : .rounded))
                            .foregroundStyle(.white)
                            .lineLimit(2)
                            .minimumScaleFactor(0.82)
                            .shadow(color: Color.black.opacity(0.95), radius: 3, y: 1)
                            .shadow(color: Color.black.opacity(0.80), radius: 9, y: 2)
                            .shadow(color: primaryColor.opacity(0.65), radius: 14)

                        Text(subtitle)
                            .font(.system(size: 11.5, weight: .bold))
                            .foregroundStyle(primaryColor)
                            .lineLimit(1)
                            .shadow(color: Color.black.opacity(0.95), radius: 3, y: 1)
                            .shadow(color: Color.black.opacity(0.75), radius: 7, y: 1)
                    }
                }
            }
            .padding(.horizontal, 24)
            .offset(y: rimHeight + driftY)
            .opacity(visibility)
            .scaleEffect(0.92 + 0.08 * enterCurve)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    /// Para estilo Holograma revela el texto letra por letra estilo futurista; en el resto muestra el texto completo con brillo.
    private var revealedMessage: String {
        guard style == .cyberHologram else { return message }
        let frac = min(max(elapsed / 0.75, 0.0), 1.0)
        let count = max(1, Int(Double(message.count) * frac))
        return String(message.prefix(count))
    }

    @ViewBuilder
    private func welcomeAmbientCanvas(rimWidth: CGFloat, rimHeight: CGFloat) -> some View {
        Canvas { ctx, size in
            let midX: CGFloat = size.width / 2.0
            let originY: CGFloat = rimHeight

            switch style {
            case .goldenSpotlight:
                // Haz de reflector cálido saliendo directo del Notch visible + 26 chispas doradas flotantes
                var cone = Path()
                cone.move(to: CGPoint(x: midX - rimWidth * 0.48, y: originY))
                cone.addLine(to: CGPoint(x: midX + rimWidth * 0.48, y: originY))
                cone.addLine(to: CGPoint(x: midX + rimWidth * 1.25, y: size.height))
                cone.addLine(to: CGPoint(x: midX - rimWidth * 1.25, y: size.height))
                cone.closeSubpath()
                ctx.fill(
                    cone,
                    with: .linearGradient(
                        Gradient(colors: [
                            palette[0].opacity(0.32 * visibility),
                            palette[1].opacity(0.14 * visibility),
                            Color.clear
                        ]),
                        startPoint: CGPoint(x: midX, y: originY),
                        endPoint: CGPoint(x: midX, y: size.height)
                    )
                )

                for i in 0..<26 {
                    let seed = Double(i) * 2.13
                    let spread = sin(seed * 5.0 + elapsed * 0.75) * Double(rimWidth * 0.95)
                    let x = midX + CGFloat(spread)
                    let fallY = (elapsed * 28.0 + seed * 19.0).truncatingRemainder(dividingBy: Double(size.height - originY))
                    let y = originY + CGFloat(fallY)
                    let r = CGFloat(1.8 + (i % 3 == 0 ? 1.8 : 0.6))
                    let alpha = (0.35 + 0.60 * abs(sin(elapsed * 4.2 + seed))) * visibility * (1.0 - fallY / Double(size.height))
                    ctx.fill(
                        Path(ellipseIn: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)),
                        with: .color(palette[0].opacity(max(0, alpha)))
                    )
                }

            case .confettiParty:
                // 36 papelitos de confeti explotando directo desde el borde del Notch (sin fondo)
                for i in 0..<36 {
                    let seed = Double(i) * 1.37 + 0.5
                    let spreadX = sin(seed * 9.3) * 245.0
                    let launchSpeed = 36.0 + (cos(seed * 5.1) * 0.5 + 0.5) * 52.0
                    let t = min(elapsed, 3.5)
                    let x = midX + CGFloat(spreadX * min(t * 0.85, 1.0) + sin(t * 4.2 + seed) * 12.0)
                    let y = originY + CGFloat(launchSpeed * t * 0.50 + t * t * 14.0)
                    guard y < size.height - 4 else { continue }
                    let alpha = max(0, (1.0 - progress * 0.82) * exitCurve)
                    let color = palette[i % palette.count].opacity(alpha)
                    let w: CGFloat = (i % 2 == 0) ? 7.5 : 5.0
                    let h: CGFloat = (i % 3 == 0) ? 4.0 : 7.5
                    ctx.fill(
                        Path(roundedRect: CGRect(x: x - w / 2, y: y - h / 2, width: w, height: h), cornerRadius: 1.5),
                        with: .color(color)
                    )
                }

            case .auroraWave:
                // Velo suave de Aurora Boreal difuminado sin bordes + estrellas flotantes
                for band in 0..<3 {
                    let phase = elapsed * (1.4 + Double(band) * 0.4)
                    let offsetX = CGFloat(sin(phase) * 48.0)
                    let cx = midX + offsetX + CGFloat(band - 1) * 75.0
                    let cy = originY + 52.0 + CGFloat(band * 8)
                    let rx: CGFloat = 165.0
                    let ry: CGFloat = 78.0
                    let rect = CGRect(x: cx - rx, y: cy - ry, width: rx * 2, height: ry * 2)
                    let c = palette[band % palette.count]
                    ctx.fill(
                        Path(ellipseIn: rect),
                        with: .radialGradient(
                            Gradient(colors: [c.opacity(0.26 * visibility), Color.clear]),
                            center: CGPoint(x: cx, y: cy),
                            startRadius: 4,
                            endRadius: rx
                        )
                    )
                }

                for i in 0..<22 {
                    let seed = Double(i) * 1.91
                    let x = midX + CGFloat(sin(seed * 6.2) * 220.0)
                    let fallY = (elapsed * 22.0 + seed * 16.0).truncatingRemainder(dividingBy: 145.0)
                    let y = originY + CGFloat(fallY)
                    let r = CGFloat(1.5 + Double(i % 3) * 0.9)
                    let twinkle = (0.35 + 0.65 * abs(sin(elapsed * 5.2 + seed))) * visibility * (1.0 - fallY / 160.0)
                    ctx.fill(
                        Path(ellipseIn: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)),
                        with: .color(palette[i % palette.count].opacity(max(0, twinkle)))
                    )
                }

            case .cyberHologram:
                // Cono de proyección holográfico cian transparente + línea de escaneo flotante
                var cone = Path()
                cone.move(to: CGPoint(x: midX - rimWidth * 0.45, y: originY))
                cone.addLine(to: CGPoint(x: midX + rimWidth * 0.45, y: originY))
                cone.addLine(to: CGPoint(x: midX + 235.0, y: originY + 135.0))
                cone.addLine(to: CGPoint(x: midX - 235.0, y: originY + 135.0))
                cone.closeSubpath()
                ctx.fill(
                    cone,
                    with: .linearGradient(
                        Gradient(colors: [primaryColor.opacity(0.24 * visibility), Color.clear]),
                        startPoint: CGPoint(x: midX, y: originY),
                        endPoint: CGPoint(x: midX, y: originY + 140.0)
                    )
                )

                let scanFrac = (elapsed * 0.85).truncatingRemainder(dividingBy: 1.0)
                let scanY = originY + CGFloat(scanFrac) * 115.0
                let halfW: CGFloat = 110.0 + CGFloat(scanFrac) * 95.0
                var scanLine = Path()
                scanLine.move(to: CGPoint(x: midX - halfW, y: scanY))
                scanLine.addLine(to: CGPoint(x: midX + halfW, y: scanY))
                ctx.stroke(
                    scanLine,
                    with: .linearGradient(
                        Gradient(colors: [Color.clear, primaryColor.opacity(0.85 * visibility), Color.clear]),
                        startPoint: CGPoint(x: midX - halfW, y: scanY),
                        endPoint: CGPoint(x: midX + halfW, y: scanY)
                    ),
                    lineWidth: 2.0
                )

            case .retroArcade:
                // Resplandor synthwave flotante sin recuadro + líneas neón pulsantes
                let glowRect = CGRect(x: midX - 210, y: originY - 10, width: 420, height: 135)
                ctx.fill(
                    Path(ellipseIn: glowRect),
                    with: .radialGradient(
                        Gradient(colors: [palette[0].opacity(0.24 * visibility), palette[2].opacity(0.10 * visibility), Color.clear]),
                        center: CGPoint(x: midX, y: originY + 42),
                        startRadius: 8,
                        endRadius: 210
                    )
                )

                for idx in 0..<4 {
                    let y = originY + 86.0 + CGFloat(idx) * 9.0
                    let halfW = CGFloat(150 - idx * 24)
                    let alpha = (0.30 + 0.35 * abs(sin(elapsed * 7.5 + Double(idx)))) * visibility
                    var bar = Path()
                    bar.move(to: CGPoint(x: midX - halfW, y: y))
                    bar.addLine(to: CGPoint(x: midX + halfW, y: y))
                    ctx.stroke(
                        bar,
                        with: .linearGradient(
                            Gradient(colors: [Color.clear, palette[idx % palette.count].opacity(alpha), Color.clear]),
                            startPoint: CGPoint(x: midX - halfW, y: y),
                            endPoint: CGPoint(x: midX + halfW, y: y)
                        ),
                        lineWidth: 2.2
                    )
                }
            }
        }
        .frame(width: 550, height: 215)
    }
}
