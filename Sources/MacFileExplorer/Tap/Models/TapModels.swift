import Foundation
import SwiftUI

// MARK: - Lado del Chasis y Modo de Detección

/// Lado del chasis del MacBook donde se detectó el golpe (izquierda o derecha del reposamanos).
public enum TapSide: String, Codable, CaseIterable, Identifiable, Sendable {
    case left
    case right

    public var id: String { rawValue }

    public var opposite: TapSide {
        self == .left ? .right : .left
    }

    public var symbolName: String {
        switch self {
        case .left: return "hand.tap.fill"
        case .right: return "hand.tap.fill"
        }
    }

    @MainActor
    public func localizedTitle(using loc: LocalizationManager = .shared) -> String {
        switch self {
        case .left: return loc.text(es: "Izquierda", en: "Left")
        case .right: return loc.text(es: "Derecha", en: "Right")
        }
    }
}

/// Modo de clasificación de golpes: distinguir Izquierda/Derecha (6 gestos) o cualquier lado (3 gestos).
public enum TapDetectionLayout: String, Codable, CaseIterable, Identifiable, Sendable {
    case sides
    case anySide

    public var id: String { rawValue }

    public var symbolName: String {
        switch self {
        case .sides: return "rectangle.split.2x1"
        case .anySide: return "laptopcomputer"
        }
    }

    @MainActor
    public func localizedTitle(using loc: LocalizationManager = .shared) -> String {
        switch self {
        case .sides:
            return loc.text(es: "Izquierda y Derecha (6 gestos)", en: "Left & Right Sides (6 Gestures)")
        case .anySide:
            return loc.text(es: "Cualquier lado (3 gestos)", en: "Any Side (3 Gestures)")
        }
    }
}

// MARK: - Categorías y Catálogo Completo de Acciones (estilo MacTap + MacFileExplorer)

public enum TapActionCategory: String, CaseIterable, Identifiable, Codable, Sendable {
    case none
    case editing
    case capture
    case media
    case system
    case windows
    case macFileExplorer
    case custom

    public var id: String { rawValue }

    public var symbolName: String {
        switch self {
        case .none: return "circle.dashed"
        case .editing: return "pencil.and.outline"
        case .capture: return "camera.viewfinder"
        case .media: return "music.note"
        case .system: return "gearshape.fill"
        case .windows: return "macwindow.on.rectangle"
        case .macFileExplorer: return "folder.fill"
        case .custom: return "terminal.fill"
        }
    }

    @MainActor
    public func localizedTitle(using loc: LocalizationManager = .shared) -> String {
        switch self {
        case .none: return loc.text(es: "Sin acción / Sonido", en: "None / Sound")
        case .editing: return loc.text(es: "Edición e IA", en: "Editing & AI")
        case .capture: return loc.text(es: "Capturas y Voz", en: "Capture & Voice")
        case .media: return loc.text(es: "Multimedia y Volumen", en: "Media & Volume")
        case .system: return loc.text(es: "Sistema macOS", en: "macOS System")
        case .windows: return loc.text(es: "Ventanas y Escritorios", en: "Windows & Spaces")
        case .macFileExplorer: return loc.text(es: "MacFileExplorer", en: "MacFileExplorer")
        case .custom: return loc.text(es: "Personalizado", en: "Custom & Automation")
        }
    }

    public var actions: [TapActionType] {
        TapActionType.allCases.filter { $0.category == self }
    }
}

public enum TapActionType: String, CaseIterable, Codable, Identifiable, Sendable {
    // None / Feedback
    case none
    case soundFX

    // Editing & AI
    case copy
    case paste
    case cut
    case undo
    case redo
    case save
    case selectAll
    case aiAccept
    case aiReject
    case newTab
    case closeTab

    // Capture & Voice
    case screenshot
    case screenshotSelection
    case dictation

    // Media & Volume
    case mediaPlayPause
    case mediaNext
    case mediaPrevious
    case mute
    case volumeUp
    case volumeDown

    // macOS System
    case lockScreen
    case sleepDisplay
    case missionControl
    case spotlight
    case showDesktop
    case hideFrontApp
    case hideOthers
    case notificationCenter
    case startScreensaver
    case toggleDarkMode

    // Windows & Spaces
    case switchDesktopLeft
    case switchDesktopRight
    case tileLeft
    case tileRight

    // MacFileExplorer Native
    case openExplorerWindow
    case toggleClipboardHistory
    case toggleNotchExpanded
    case toggleAltTab
    case toggleViewDesktop

    // Custom / Power User
    case openApp
    case openURL
    case runShortcut
    case keyboardShortcut
    case shellCommand
    case appleScript

    public var id: String { rawValue }

    public var category: TapActionCategory {
        switch self {
        case .none, .soundFX:
            return .none
        case .copy, .paste, .cut, .undo, .redo, .save, .selectAll, .aiAccept, .aiReject, .newTab, .closeTab:
            return .editing
        case .screenshot, .screenshotSelection, .dictation:
            return .capture
        case .mediaPlayPause, .mediaNext, .mediaPrevious, .mute, .volumeUp, .volumeDown:
            return .media
        case .lockScreen, .sleepDisplay, .missionControl, .spotlight, .showDesktop, .hideFrontApp, .hideOthers, .notificationCenter, .startScreensaver, .toggleDarkMode:
            return .system
        case .switchDesktopLeft, .switchDesktopRight, .tileLeft, .tileRight:
            return .windows
        case .openExplorerWindow, .toggleClipboardHistory, .toggleNotchExpanded, .toggleAltTab, .toggleViewDesktop:
            return .macFileExplorer
        case .openApp, .openURL, .runShortcut, .keyboardShortcut, .shellCommand, .appleScript:
            return .custom
        }
    }

    public var symbolName: String {
        switch self {
        case .none: return "circle.dashed"
        case .soundFX: return "speaker.wave.2.fill"
        case .copy: return "doc.on.doc"
        case .paste: return "doc.on.clipboard"
        case .cut: return "scissors"
        case .undo: return "arrow.uturn.backward"
        case .redo: return "arrow.uturn.forward"
        case .save: return "square.and.arrow.down"
        case .selectAll: return "selection.pin.in.out"
        case .aiAccept: return "checkmark.circle.fill"
        case .aiReject: return "xmark.circle.fill"
        case .newTab: return "plus.square.on.square"
        case .closeTab: return "xmark.square"
        case .screenshot: return "camera.viewfinder"
        case .screenshotSelection: return "camera.metering.center.weighted"
        case .dictation: return "mic.fill"
        case .mediaPlayPause: return "playpause.fill"
        case .mediaNext: return "forward.fill"
        case .mediaPrevious: return "backward.fill"
        case .mute: return "speaker.slash.fill"
        case .volumeUp: return "speaker.plus.fill"
        case .volumeDown: return "speaker.minus.fill"
        case .lockScreen: return "lock.fill"
        case .sleepDisplay: return "moon.zzz.fill"
        case .missionControl: return "squares.below.rectangle"
        case .spotlight: return "magnifyingglass"
        case .showDesktop: return "menubar.dock.rectangle"
        case .hideFrontApp: return "eye.slash"
        case .hideOthers: return "eye.slash.fill"
        case .notificationCenter: return "bell.badge"
        case .startScreensaver: return "sparkles.tv"
        case .toggleDarkMode: return "circle.lefthalf.filled"
        case .switchDesktopLeft: return "arrow.left.to.line"
        case .switchDesktopRight: return "arrow.right.to.line"
        case .tileLeft: return "rectangle.lefthalf.filled"
        case .tileRight: return "rectangle.righthalf.filled"
        case .openExplorerWindow: return "folder.badge.plus"
        case .toggleClipboardHistory: return "clipboard.fill"
        case .toggleNotchExpanded: return "waveform"
        case .toggleAltTab: return "rectangle.stack.fill"
        case .toggleViewDesktop: return "macwindow.on.rectangle"
        case .openApp: return "app.badge"
        case .openURL: return "safari.fill"
        case .runShortcut: return "arrow.triangle.branch"
        case .keyboardShortcut: return "keyboard"
        case .shellCommand: return "terminal.fill"
        case .appleScript: return "applescript"
        }
    }

    public var needsAccessibility: Bool {
        switch self {
        case .none, .soundFX, .openApp, .openURL, .runShortcut, .shellCommand,
             .appleScript, .toggleDarkMode, .notificationCenter, .startScreensaver,
             .sleepDisplay, .openExplorerWindow, .toggleClipboardHistory, .toggleNotchExpanded, .toggleAltTab:
            return false
        default:
            return true
        }
    }

    public var needsParameter: Bool {
        switch self {
        case .openApp, .openURL, .runShortcut, .keyboardShortcut, .shellCommand, .appleScript:
            return true
        default:
            return false
        }
    }

    @MainActor
    public func localizedTitle(using loc: LocalizationManager = .shared) -> String {
        switch self {
        case .none: return loc.text(es: "Sin acción", en: "No Action")
        case .soundFX: return loc.text(es: "Solo sonido de aviso", en: "Sound FX Only")
        case .copy: return loc.text(es: "Copiar (⌘C)", en: "Copy (⌘C)")
        case .paste: return loc.text(es: "Pegar (⌘V)", en: "Paste (⌘V)")
        case .cut: return loc.text(es: "Cortar (⌘X)", en: "Cut (⌘X)")
        case .undo: return loc.text(es: "Deshacer (⌘Z)", en: "Undo (⌘Z)")
        case .redo: return loc.text(es: "Rehacer (⇧⌘Z)", en: "Redo (⇧⌘Z)")
        case .save: return loc.text(es: "Guardar (⌘S)", en: "Save (⌘S)")
        case .selectAll: return loc.text(es: "Seleccionar todo (⌘A)", en: "Select All (⌘A)")
        case .aiAccept: return loc.text(es: "Aceptar sugerencia IA (Enter)", en: "AI Accept (Enter)")
        case .aiReject: return loc.text(es: "Rechazar sugerencia IA (Esc)", en: "AI Reject (Esc)")
        case .newTab: return loc.text(es: "Nueva pestaña (⌘T)", en: "New Tab (⌘T)")
        case .closeTab: return loc.text(es: "Cerrar pestaña (⌘W)", en: "Close Tab (⌘W)")
        case .screenshot: return loc.text(es: "Captura de pantalla completa", en: "Full Screenshot")
        case .screenshotSelection: return loc.text(es: "Captura de selección", en: "Screenshot Selection")
        case .dictation: return loc.text(es: "Iniciar dictado por voz", en: "Start Dictation")
        case .mediaPlayPause: return loc.text(es: "Reproducir / Pausar", en: "Play / Pause")
        case .mediaNext: return loc.text(es: "Siguiente canción", en: "Next Track")
        case .mediaPrevious: return loc.text(es: "Canción anterior", en: "Previous Track")
        case .mute: return loc.text(es: "Silenciar audio", en: "Toggle Mute")
        case .volumeUp: return loc.text(es: "Subir volumen", en: "Volume Up")
        case .volumeDown: return loc.text(es: "Bajar volumen", en: "Volume Down")
        case .lockScreen: return loc.text(es: "Bloquear pantalla", en: "Lock Screen")
        case .sleepDisplay: return loc.text(es: "Apagar pantalla", en: "Sleep Display")
        case .missionControl: return loc.text(es: "Mission Control", en: "Mission Control")
        case .spotlight: return loc.text(es: "Spotlight", en: "Spotlight")
        case .showDesktop: return loc.text(es: "Mostrar Escritorio (macOS)", en: "Show Desktop (macOS)")
        case .hideFrontApp: return loc.text(es: "Ocultar app activa (⌘H)", en: "Hide Front App (⌘H)")
        case .hideOthers: return loc.text(es: "Ocultar otras apps (⌥⌘H)", en: "Hide Other Apps (⌥⌘H)")
        case .notificationCenter: return loc.text(es: "Centro de notificaciones", en: "Notification Center")
        case .startScreensaver: return loc.text(es: "Iniciar salvapantallas", en: "Start Screensaver")
        case .toggleDarkMode: return loc.text(es: "Alternar Modo Oscuro", en: "Toggle Dark Mode")
        case .switchDesktopLeft: return loc.text(es: "Escritorio anterior (←)", en: "Previous Space (←)")
        case .switchDesktopRight: return loc.text(es: "Escritorio siguiente (→)", en: "Next Space (→)")
        case .tileLeft: return loc.text(es: "Acoplar ventana izquierda", en: "Tile Window Left")
        case .tileRight: return loc.text(es: "Acoplar ventana derecha", en: "Tile Window Right")
        case .openExplorerWindow: return loc.text(es: "Abrir Explorador de archivos", en: "Open File Explorer Window")
        case .toggleClipboardHistory: return loc.text(es: "Abrir Historial de Portapapeles", en: "Toggle Clipboard History")
        case .toggleNotchExpanded: return loc.text(es: "Expandir / Contraer Notch", en: "Expand / Collapse Notch")
        case .toggleAltTab: return loc.text(es: "Abrir selector AltTab", en: "Open AltTab Switcher")
        case .toggleViewDesktop: return loc.text(es: "Ver Escritorio MacFileExplorer", en: "View Desktop (MacFileExplorer)")
        case .openApp: return loc.text(es: "Abrir aplicación…", en: "Open App…")
        case .openURL: return loc.text(es: "Abrir enlace web (URL)…", en: "Open URL…")
        case .runShortcut: return loc.text(es: "Ejecutar Atajo de Apple…", en: "Run Apple Shortcut…")
        case .keyboardShortcut: return loc.text(es: "Atajo de teclado personalizado…", en: "Custom Keyboard Shortcut…")
        case .shellCommand: return loc.text(es: "Comando de Terminal (Shell)…", en: "Shell Command…")
        case .appleScript: return loc.text(es: "Ejecutar AppleScript…", en: "Run AppleScript…")
        }
    }

    @MainActor
    public func parameterLabel(using loc: LocalizationManager = .shared) -> String {
        switch self {
        case .openApp: return loc.text(es: "Nombre de app o Bundle ID", en: "App name or bundle ID")
        case .openURL: return loc.text(es: "URL a abrir", en: "URL to open")
        case .runShortcut: return loc.text(es: "Nombre del Atajo", en: "Shortcut name")
        case .keyboardShortcut: return loc.text(es: "Combinación de teclas", en: "Key combo")
        case .shellCommand: return loc.text(es: "Comando zsh", en: "Shell command")
        case .appleScript: return loc.text(es: "Código AppleScript", en: "AppleScript code")
        default: return ""
        }
    }

    public var parameterPlaceholder: String {
        switch self {
        case .openApp: return "Google Chrome  /  com.apple.Safari"
        case .openURL: return "https://mail.google.com"
        case .runShortcut: return "Focus Mode"
        case .keyboardShortcut: return "cmd+shift+p"
        case .shellCommand: return "screencapture -i ~/Desktop/shot.png"
        case .appleScript: return "tell application \"Finder\" to activate"
        default: return ""
        }
    }
}

// MARK: - Slots y Presets

public struct TapGestureSlot: Codable, Identifiable, Hashable, Sendable {
    public var id: String { "\(side.rawValue)_\(tapCount)" }
    public var side: TapSide
    public var tapCount: Int // 1, 2 o 3
    public var actionType: TapActionType
    public var parameter: String

    public init(side: TapSide, tapCount: Int, actionType: TapActionType, parameter: String = "") {
        self.side = side
        self.tapCount = min(max(tapCount, 1), 3)
        self.actionType = actionType
        self.parameter = parameter
    }

    @MainActor
    public func knockLabel(using loc: LocalizationManager = .shared) -> String {
        switch tapCount {
        case 1: return loc.text(es: "1 golpe", en: "1 Knock")
        case 2: return loc.text(es: "2 golpes", en: "2 Knocks")
        default: return loc.text(es: "3 golpes", en: "3 Knocks")
        }
    }

    @MainActor
    public func fullLabel(layout: TapDetectionLayout, using loc: LocalizationManager = .shared) -> String {
        switch layout {
        case .anySide:
            return knockLabel(using: loc)
        case .sides:
            return "\(side.localizedTitle(using: loc)) · \(knockLabel(using: loc))"
        }
    }

    @MainActor
    public func actionSummary(using loc: LocalizationManager = .shared) -> String {
        if actionType == .none {
            return loc.text(es: "Desactivado", en: "Off")
        }
        let title = actionType.localizedTitle(using: loc)
        if actionType.needsParameter && !parameter.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return "\(title) (\(parameter))"
        }
        return title
    }
}

public enum TapPreset: String, CaseIterable, Identifiable, Codable, Sendable {
    case daily
    case coding
    case capture
    case media
    case focus
    case macFileExplorer

    public var id: String { rawValue }

    public var symbolName: String {
        switch self {
        case .daily: return "star.fill"
        case .coding: return "chevron.left.forwardslash.chevron.right"
        case .capture: return "camera.viewfinder"
        case .media: return "playpause.fill"
        case .focus: return "moon.fill"
        case .macFileExplorer: return "folder.fill"
        }
    }

    @MainActor
    public func localizedTitle(using loc: LocalizationManager = .shared) -> String {
        switch self {
        case .daily: return loc.text(es: "Diario", en: "Daily")
        case .coding: return loc.text(es: "Programación / IA", en: "Coding / AI")
        case .capture: return loc.text(es: "Capturas", en: "Capture")
        case .media: return loc.text(es: "Multimedia", en: "Media")
        case .focus: return loc.text(es: "Enfoque y Ventanas", en: "Focus & Windows")
        case .macFileExplorer: return loc.text(es: "MacFileExplorer", en: "MacFileExplorer")
        }
    }

    @MainActor
    public func localizedSubtitle(using loc: LocalizationManager = .shared) -> String {
        switch self {
        case .daily:
            return loc.text(es: "Copiar, Pegar, Deshacer / Play, Captura, Bloquear", en: "Copy, Paste, Undo / Play, Screenshot, Lock")
        case .coding:
            return loc.text(es: "Aceptar IA, Rechazar IA, Guardar / Copiar, Pegar, Deshacer", en: "AI Accept, AI Reject, Save / Copy, Paste, Undo")
        case .capture:
            return loc.text(es: "Captura completa, Selección, Bloquear / Play, Siguiente, Silencio", en: "Full shot, Selection, Lock / Play, Next, Mute")
        case .media:
            return loc.text(es: "Anterior, Bajar vol., Silencio / Play, Siguiente, Subir vol.", en: "Previous, Vol Down, Mute / Play, Next, Vol Up")
        case .focus:
            return loc.text(es: "Ocultar, Acoplar izq., Bloquear / Mission Control, Acoplar der., Apagar pantalla", en: "Hide, Tile Left, Lock / Mission Control, Tile Right, Sleep")
        case .macFileExplorer:
            return loc.text(es: "Portapapeles, Explorador, Ver Escritorio / Notch, AltTab, Captura", en: "Clipboard, Explorer, View Desktop / Notch, AltTab, Screenshot")
        }
    }

    public var slots: [TapGestureSlot] {
        switch self {
        case .daily:
            return [
                TapGestureSlot(side: .left, tapCount: 1, actionType: .copy),
                TapGestureSlot(side: .left, tapCount: 2, actionType: .paste),
                TapGestureSlot(side: .left, tapCount: 3, actionType: .undo),
                TapGestureSlot(side: .right, tapCount: 1, actionType: .mediaPlayPause),
                TapGestureSlot(side: .right, tapCount: 2, actionType: .screenshotSelection),
                TapGestureSlot(side: .right, tapCount: 3, actionType: .lockScreen)
            ]
        case .coding:
            return [
                TapGestureSlot(side: .left, tapCount: 1, actionType: .aiAccept),
                TapGestureSlot(side: .left, tapCount: 2, actionType: .aiReject),
                TapGestureSlot(side: .left, tapCount: 3, actionType: .save),
                TapGestureSlot(side: .right, tapCount: 1, actionType: .copy),
                TapGestureSlot(side: .right, tapCount: 2, actionType: .paste),
                TapGestureSlot(side: .right, tapCount: 3, actionType: .undo)
            ]
        case .capture:
            return [
                TapGestureSlot(side: .left, tapCount: 1, actionType: .screenshot),
                TapGestureSlot(side: .left, tapCount: 2, actionType: .screenshotSelection),
                TapGestureSlot(side: .left, tapCount: 3, actionType: .lockScreen),
                TapGestureSlot(side: .right, tapCount: 1, actionType: .mediaPlayPause),
                TapGestureSlot(side: .right, tapCount: 2, actionType: .mediaNext),
                TapGestureSlot(side: .right, tapCount: 3, actionType: .mute)
            ]
        case .media:
            return [
                TapGestureSlot(side: .left, tapCount: 1, actionType: .mediaPrevious),
                TapGestureSlot(side: .left, tapCount: 2, actionType: .volumeDown),
                TapGestureSlot(side: .left, tapCount: 3, actionType: .mute),
                TapGestureSlot(side: .right, tapCount: 1, actionType: .mediaPlayPause),
                TapGestureSlot(side: .right, tapCount: 2, actionType: .mediaNext),
                TapGestureSlot(side: .right, tapCount: 3, actionType: .volumeUp)
            ]
        case .focus:
            return [
                TapGestureSlot(side: .left, tapCount: 1, actionType: .hideFrontApp),
                TapGestureSlot(side: .left, tapCount: 2, actionType: .tileLeft),
                TapGestureSlot(side: .left, tapCount: 3, actionType: .lockScreen),
                TapGestureSlot(side: .right, tapCount: 1, actionType: .missionControl),
                TapGestureSlot(side: .right, tapCount: 2, actionType: .tileRight),
                TapGestureSlot(side: .right, tapCount: 3, actionType: .sleepDisplay)
            ]
        case .macFileExplorer:
            return [
                TapGestureSlot(side: .left, tapCount: 1, actionType: .toggleClipboardHistory),
                TapGestureSlot(side: .left, tapCount: 2, actionType: .openExplorerWindow),
                TapGestureSlot(side: .left, tapCount: 3, actionType: .toggleViewDesktop),
                TapGestureSlot(side: .right, tapCount: 1, actionType: .toggleNotchExpanded),
                TapGestureSlot(side: .right, tapCount: 2, actionType: .toggleAltTab),
                TapGestureSlot(side: .right, tapCount: 3, actionType: .screenshotSelection)
            ]
        }
    }
}

// MARK: - Muestras y Eventos del Sensor SPU IMU

public struct TapSensorSample: Sendable {
    public let timestamp: Double
    public let x: Double
    public let y: Double
    public let z: Double
    public let magnitude: Double
    public let rawMagnitude: Double
    public let gx: Double
    public let gy: Double
    public let gz: Double
    public let gyroMagnitude: Double
    public let isSimulated: Bool

    public init(
        timestamp: Double,
        x: Double,
        y: Double,
        z: Double,
        magnitude: Double,
        rawMagnitude: Double,
        gx: Double = 0,
        gy: Double = 0,
        gz: Double = 0,
        gyroMagnitude: Double = 0,
        isSimulated: Bool = false
    ) {
        self.timestamp = timestamp
        self.x = x
        self.y = y
        self.z = z
        self.magnitude = magnitude
        self.rawMagnitude = rawMagnitude
        self.gx = gx
        self.gy = gy
        self.gz = gz
        self.gyroMagnitude = gyroMagnitude
        self.isSimulated = isSimulated
    }
}

public struct TapDetectedGesture: Equatable, Sendable {
    public let side: TapSide
    public let tapCount: Int
    public let timestamp: Double
    public let peakMagnitude: Double
    public let peakX: Double
    public let isSimulated: Bool

    public init(
        side: TapSide,
        tapCount: Int,
        timestamp: Double,
        peakMagnitude: Double,
        peakX: Double,
        isSimulated: Bool = false
    ) {
        self.side = side
        self.tapCount = tapCount
        self.timestamp = timestamp
        self.peakMagnitude = peakMagnitude
        self.peakX = peakX
        self.isSimulated = isSimulated
    }
}

public enum TapSensorHardwareState: Equatable, Sendable {
    case available
    case streaming
    case unavailable(String)

    public var isReady: Bool {
        switch self {
        case .available, .streaming: return true
        case .unavailable: return false
        }
    }
}

// MARK: - Animaciones de Tap en el Notch

/// Estilos visuales de animación flotante y transparente alrededor del **Notch** al detectar un golpe (Tap).
public enum TapNotchAnimationStyle: String, CaseIterable, Codable, Identifiable, Sendable {
    case sideRipple
    case pulseWave
    case neonBorder
    case sparkBurst
    case seismicBars
    case laserScan
    case floatingBadge

    public var id: String { rawValue }

    public var symbolName: String {
        switch self {
        case .sideRipple: return "arrow.left.and.right.circle.fill"
        case .pulseWave: return "dot.radiowaves.left.and.right"
        case .neonBorder: return "sparkles.rectangle.stack.fill"
        case .sparkBurst: return "sparkle"
        case .seismicBars: return "waveform.path.ecg"
        case .laserScan: return "rays"
        case .floatingBadge: return "bubbles.and.sparkles.fill"
        }
    }

    @MainActor
    public func localizedTitle(using loc: LocalizationManager = .shared) -> String {
        switch self {
        case .sideRipple: return loc.text(es: "1. Arcos de impacto lateral", en: "1. Side Impact Arcs")
        case .pulseWave: return loc.text(es: "2. Halo expansivo", en: "2. Transparent Pulse Halo")
        case .neonBorder: return loc.text(es: "3. Contorno Neón", en: "3. Floating Neon Rim")
        case .sparkBurst: return loc.text(es: "4. Chispas estelares", en: "4. Floating Star Sparks")
        case .seismicBars: return loc.text(es: "5. Alas sísmicas", en: "5. Floating Seismic Wings")
        case .laserScan: return loc.text(es: "6. Cometa láser", en: "6. Orbital Laser Comet")
        case .floatingBadge: return loc.text(es: "7. Orbes flotantes", en: "7. Floating Glow Orbs")
        }
    }

    @MainActor
    public func localizedSubtitle(using loc: LocalizationManager = .shared) -> String {
        switch self {
        case .sideRipple:
            return loc.text(es: "Arcos luminosos sin fondo que salen del costado izquierdo o derecho del Notch.", en: "Background-free glowing arcs radiating from the left or right edge of the Notch.")
        case .pulseWave:
            return loc.text(es: "Anillos transparentes de luz que se expanden desde el borde visible del Notch.", en: "Transparent glowing rings expanding outward from the visible Notch edge.")
        case .neonBorder:
            return loc.text(es: "Resplandor neón multicolor que recorre únicamente el contorno actual del Notch.", en: "Multicolor neon glow sweeping cleanly around the existing Notch outline.")
        case .sparkBurst:
            return loc.text(es: "Lluvia liviana de estrellas y destellos flotantes sin ningún recuadro.", en: "Airy burst of floating stars and sparkles with zero background box.")
        case .seismicBars:
            return loc.text(es: "Barras luminosas flotantes a ambos costados del Notch que vibran con el golpe.", en: "Glowing equalizer wings floating beside the Notch reacting to impact.")
        case .laserScan:
            return loc.text(es: "Un haz de luz estilo cometa que barre el borde inferior del Notch.", en: "A crisp luminous laser comet gliding cleanly along the bottom Notch rim.")
        case .floatingBadge:
            return loc.text(es: "Orbes de energía y el ícono de la acción flotando suavemente sin fondo negro.", en: "Soft glowing orbs and the action icon floating cleanly with no dark slab.")
        }
    }
}

// MARK: - Efectos de Apertura / Cierre de la Tapa (Monitor del MacBook)

/// Sonido gracioso de puerta o bisagra reproducido al abrir o cerrar la pantalla del MacBook.
public enum TapLidSoundEffect: String, CaseIterable, Codable, Identifiable, Sendable {
    case none
    case creakyDoor
    case sciFiAirlock
    case saloonDoor
    case castleGate
    case squeakyToy

    public var id: String { rawValue }

    public var symbolName: String {
        switch self {
        case .none: return "speaker.slash"
        case .creakyDoor: return "door.left.hand.open"
        case .sciFiAirlock: return "sparkles.tv.fill"
        case .saloonDoor: return "waveform.badge.plus"
        case .castleGate: return "building.columns.fill"
        case .squeakyToy: return "face.smiling.inverse"
        }
    }

    @MainActor
    public func localizedTitle(using loc: LocalizationManager = .shared) -> String {
        switch self {
        case .none: return loc.text(es: "Sin sonido de puerta", en: "No Door Sound")
        case .creakyDoor: return loc.text(es: "Puerta vieja chirriante", en: "Creaky Haunted Door")
        case .sciFiAirlock: return loc.text(es: "Compuerta espacial Sci-Fi", en: "Sci-Fi Spaceship Airlock")
        case .saloonDoor: return loc.text(es: "Puerta con resorte (Boing)", en: "Cartoon Spring Door (Boing)")
        case .castleGate: return loc.text(es: "Portón medieval pesado", en: "Heavy Castle Gate")
        case .squeakyToy: return loc.text(es: "Pato de goma / Juguete", en: "Rubber Duck Squeak")
        }
    }

    @MainActor
    public func localizedSubtitle(using loc: LocalizationManager = .shared) -> String {
        switch self {
        case .none:
            return loc.text(es: "Desactivado (solo mensaje visual si está encendido).", en: "Disabled (visual welcome only if enabled).")
        case .creakyDoor:
            return loc.text(es: "Chirrido de puerta embrujada que acompaña en vivo la velocidad con que movés la tapa.", en: "Spooky haunted door creak modulated live by how fast you move the lid.")
        case .sciFiAirlock:
            return loc.text(es: "Siseo neumático + tono futurista de compuerta de nave espacial.", en: "Pneumatic hiss + futuristic spaceship hatch chime.")
        case .saloonDoor:
            return loc.text(es: "Efecto cómico de resorte elástico al abrir o cerrar la pantalla.", en: "Playful cartoon spring boing when opening or closing the lid.")
        case .castleGate:
            return loc.text(es: "Crujido profundo de madera antigua y cerrojo de castillo.", en: "Deep ancient wooden groan and heavy iron latch.")
        case .squeakyToy:
            return loc.text(es: "Chillido gracioso de patito de goma proporcional al movimiento.", en: "Hilarious rubber duck squeak reacting to lid movement.")
        }
    }
}

/// Estilo de efectos especiales para el mensaje animado de bienvenida que sale del **Notch** al abrir la Mac.
public enum TapLidWelcomeStyle: String, CaseIterable, Codable, Identifiable, Sendable {
    case auroraWave
    case confettiParty
    case cyberHologram
    case goldenSpotlight
    case retroArcade

    public var id: String { rawValue }

    public var symbolName: String {
        switch self {
        case .auroraWave: return "rainbow"
        case .confettiParty: return "party.popper.fill"
        case .cyberHologram: return "cpu.fill"
        case .goldenSpotlight: return "sun.max.fill"
        case .retroArcade: return "gamecontroller.fill"
        }
    }

    @MainActor
    public func localizedTitle(using loc: LocalizationManager = .shared) -> String {
        switch self {
        case .auroraWave: return loc.text(es: "Aurora Boreal", en: "Aurora Glow")
        case .confettiParty: return loc.text(es: "Fiesta y Confeti", en: "Confetti Party")
        case .cyberHologram: return loc.text(es: "Holograma Futurista", en: "Cyber Hologram")
        case .goldenSpotlight: return loc.text(es: "Reflector Dorado", en: "Golden Spotlight")
        case .retroArcade: return loc.text(es: "Arcade Retro", en: "Retro Arcade")
        }
    }

    @MainActor
    public func localizedSubtitle(using loc: LocalizationManager = .shared) -> String {
        switch self {
        case .auroraWave:
            return loc.text(es: "Onda luminosa multicolor con estrellas cayendo suavemente desde el Notch.", en: "Flowing multicolor aurora ribbon with gentle starlight from the Notch.")
        case .confettiParty:
            return loc.text(es: "Lluvia animada de confeti y destellos celebrando al abrir tu Mac.", en: "Animated burst of colorful confetti and sparkles on wake/open.")
        case .cyberHologram:
            return loc.text(es: "Escaneo neón cian y entrada holográfica con líneas de energía.", en: "Cyan neon scanlines and futuristic holographic reveal.")
        case .goldenSpotlight:
            return loc.text(es: "Haz de luz cálido dorado con partículas brillantes descendiendo del Notch.", en: "Warm cinematic golden spotlight beam with floating embers.")
        case .retroArcade:
            return loc.text(es: "Barras vibrantes magenta/ámbar con saludo estilo consola retro.", en: "Vivid magenta/amber neon bars with a bouncy retro greeting.")
        }
    }
}

public enum TapLidMovementDirection: String, Equatable, Sendable {
    case idle
    case opening
    case closing
}

public enum TapLidHardwareState: Equatable, Sendable {
    case available
    case streaming(angleDegrees: Double)
    case wakeFallbackOnly

    public var supportsLiveAngle: Bool {
        switch self {
        case .available, .streaming: return true
        case .wakeFallbackOnly: return false
        }
    }
}
