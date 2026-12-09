import AppKit
import ApplicationServices
import Carbon
import Foundation

/// Resultado de ejecutar una acción disparada por un gesto de **Tap**.
public struct TapActionExecutionResult: Sendable {
    public let succeeded: Bool
    public let summary: String
    public let errorMessage: String?

    public init(succeeded: Bool, summary: String, errorMessage: String? = nil) {
        self.succeeded = succeeded
        self.summary = summary
        self.errorMessage = errorMessage
    }
}

/// Ejecutor central de las 47 acciones del catálogo **Tap** (Edición/IA, Capturas, Multimedia, Sistema, Ventanas, MacFileExplorer y Personalizadas).
///
/// Todas las operaciones externas (`osascript`, `/bin/zsh`, `/usr/bin/shortcuts`, `pmset`) corren en una cola
/// de fondo para nunca bloquear el hilo principal de la interfaz.
@MainActor
public final class TapActionExecutor {
    public static let shared = TapActionExecutor()

    private let backgroundQueue = DispatchQueue(label: "com.macfileexplorer.tap.executor", qos: .userInitiated)

    // Constantes NX_KEYTYPE_* para teclas multimedia y volumen
    private enum MediaKey: Int32 {
        case soundUp = 0
        case soundDown = 1
        case mute = 7
        case play = 16
        case next = 17
        case previous = 18
    }

    private init() {}

    /// Verifica si MacFileExplorer tiene permiso de Accesibilidad (requerido para sintetizar atajos en otras apps).
    public var hasAccessibilityPermission: Bool {
        AXIsProcessTrusted()
    }

    /// Solicita o abre Preferencias del Sistema > Privacidad y Seguridad > Accesibilidad.
    public func requestAccessibilityPermission() {
        let promptKey = "AXTrustedCheckOptionPrompt" as CFString
        let options = [promptKey: true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(options)
    }

    public func openAccessibilitySettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }

    /// Ejecuta la acción configurada en un `TapGestureSlot`.
    public func execute(
        slot: TapGestureSlot,
        completion: (@MainActor (TapActionExecutionResult) -> Void)? = nil
    ) {
        let action = slot.actionType
        let param = slot.parameter.trimmingCharacters(in: .whitespacesAndNewlines)
        let title = slot.actionSummary()

        switch action {
        case .none:
            completion?(TapActionExecutionResult(succeeded: true, summary: title))

        case .soundFX:
            playSoundFX()
            completion?(TapActionExecutionResult(succeeded: true, summary: title))

        // MARK: - Edición e IA
        case .copy:
            sendKeyComboAsync(keyCode: 8, modifiers: ["command down"], cgFlags: .maskCommand, title: title, completion: completion)
        case .paste:
            sendKeyComboAsync(keyCode: 9, modifiers: ["command down"], cgFlags: .maskCommand, title: title, completion: completion)
        case .cut:
            sendKeyComboAsync(keyCode: 7, modifiers: ["command down"], cgFlags: .maskCommand, title: title, completion: completion)
        case .undo:
            sendKeyComboAsync(keyCode: 6, modifiers: ["command down"], cgFlags: .maskCommand, title: title, completion: completion)
        case .redo:
            sendKeyComboAsync(keyCode: 6, modifiers: ["command down", "shift down"], cgFlags: [.maskCommand, .maskShift], title: title, completion: completion)
        case .save:
            sendKeyComboAsync(keyCode: 1, modifiers: ["command down"], cgFlags: .maskCommand, title: title, completion: completion)
        case .selectAll:
            sendKeyComboAsync(keyCode: 0, modifiers: ["command down"], cgFlags: .maskCommand, title: title, completion: completion)
        case .aiAccept:
            sendKeyComboAsync(keyCode: 36, modifiers: [], cgFlags: [], title: title, completion: completion)
        case .aiReject:
            sendKeyComboAsync(keyCode: 53, modifiers: [], cgFlags: [], title: title, completion: completion)
        case .newTab:
            sendKeyComboAsync(keyCode: 17, modifiers: ["command down"], cgFlags: .maskCommand, title: title, completion: completion)
        case .closeTab:
            sendKeyComboAsync(keyCode: 13, modifiers: ["command down"], cgFlags: .maskCommand, title: title, completion: completion)

        // MARK: - Capturas y Voz
        case .screenshot:
            sendKeyComboAsync(keyCode: 20, modifiers: ["command down", "shift down"], cgFlags: [.maskCommand, .maskShift], title: title, completion: completion)
        case .screenshotSelection:
            sendKeyComboAsync(keyCode: 21, modifiers: ["command down", "shift down"], cgFlags: [.maskCommand, .maskShift], title: title, completion: completion)
        case .dictation:
            triggerDictationAsync(title: title, completion: completion)

        // MARK: - Multimedia y Volumen
        case .mediaPlayPause:
            sendMediaKey(.play)
            completion?(TapActionExecutionResult(succeeded: true, summary: title))
        case .mediaNext:
            sendMediaKey(.next)
            completion?(TapActionExecutionResult(succeeded: true, summary: title))
        case .mediaPrevious:
            sendMediaKey(.previous)
            completion?(TapActionExecutionResult(succeeded: true, summary: title))
        case .mute:
            sendMediaKey(.mute)
            completion?(TapActionExecutionResult(succeeded: true, summary: title))
        case .volumeUp:
            sendMediaKey(.soundUp)
            completion?(TapActionExecutionResult(succeeded: true, summary: title))
        case .volumeDown:
            sendMediaKey(.soundDown)
            completion?(TapActionExecutionResult(succeeded: true, summary: title))

        // MARK: - Sistema macOS
        case .lockScreen:
            sendKeyComboAsync(keyCode: 12, modifiers: ["command down", "control down"], cgFlags: [.maskCommand, .maskControl], title: title, completion: completion)
        case .sleepDisplay:
            runProcessAsync(executable: "/usr/bin/pmset", arguments: ["displaysleepnow"], title: title, completion: completion)
        case .missionControl:
            runProcessAsync(executable: "/usr/bin/open", arguments: ["-a", "Mission Control"], title: title, completion: completion)
        case .spotlight:
            sendKeyComboAsync(keyCode: 49, modifiers: ["command down"], cgFlags: .maskCommand, title: title, completion: completion)
        case .showDesktop:
            sendKeyComboAsync(keyCode: 103, modifiers: [], cgFlags: [], title: title, completion: completion)
        case .hideFrontApp:
            sendKeyComboAsync(keyCode: 4, modifiers: ["command down"], cgFlags: .maskCommand, title: title, completion: completion)
        case .hideOthers:
            sendKeyComboAsync(keyCode: 4, modifiers: ["command down", "option down"], cgFlags: [.maskCommand, .maskAlternate], title: title, completion: completion)
        case .notificationCenter:
            runAppleScriptAsync(
                source: """
                tell application "System Events"
                    tell process "ControlCenter"
                        click (first menu bar item of menu bar 1 whose description contains "Clock" or description contains "Reloj" or title contains ":")
                    end tell
                end tell
                """,
                title: title,
                completion: completion
            )
        case .startScreensaver:
            runProcessAsync(executable: "/usr/bin/open", arguments: ["-a", "ScreenSaverEngine"], title: title, completion: completion)
        case .toggleDarkMode:
            runAppleScriptAsync(
                source: "tell application \"System Events\" to tell appearance preferences to set dark mode to not dark mode",
                title: title,
                completion: completion
            )

        // MARK: - Ventanas y Escritorios
        case .switchDesktopLeft:
            sendKeyComboAsync(keyCode: 123, modifiers: ["control down"], cgFlags: .maskControl, title: title, completion: completion)
        case .switchDesktopRight:
            sendKeyComboAsync(keyCode: 124, modifiers: ["control down"], cgFlags: .maskControl, title: title, completion: completion)
        case .tileLeft:
            let ok = tileFrontmostWindow(leftHalf: true)
            completion?(TapActionExecutionResult(
                succeeded: ok,
                summary: title,
                errorMessage: ok ? nil : LocalizationManager.shared.text(
                    es: "Requiere permiso de Accesibilidad y una ventana activa redimensionable.",
                    en: "Requires Accessibility permission and a resizable active window."
                )
            ))
        case .tileRight:
            let ok = tileFrontmostWindow(leftHalf: false)
            completion?(TapActionExecutionResult(
                succeeded: ok,
                summary: title,
                errorMessage: ok ? nil : LocalizationManager.shared.text(
                    es: "Requiere permiso de Accesibilidad y una ventana activa redimensionable.",
                    en: "Requires Accessibility permission and a resizable active window."
                )
            ))

        // MARK: - Acciones Nativas de MacFileExplorer
        case .openExplorerWindow:
            GoogleAccountsManager.shared.openStandaloneFileExplorerWindow()
            completion?(TapActionExecutionResult(succeeded: true, summary: title))
        case .toggleClipboardHistory:
            ClipboardQuickPopupController.shared.showPopup()
            completion?(TapActionExecutionResult(succeeded: true, summary: title))
        case .toggleNotchExpanded:
            if !NotchPreferences.shared.isEnabled {
                NotchManager.shared.setEnabled(true)
            }
            NotchManager.shared.toggleExpanded()
            completion?(TapActionExecutionResult(succeeded: true, summary: title))
        case .toggleAltTab:
            AltTabManager.shared.openInteractiveTestSwitcher()
            completion?(TapActionExecutionResult(succeeded: true, summary: title))
        case .toggleViewDesktop:
            ToolsShortcutManager.shared.triggerViewDesktop()
            completion?(TapActionExecutionResult(succeeded: true, summary: title))

        // MARK: - Personalizado
        case .openApp:
            openApp(spec: param, title: title, completion: completion)
        case .openURL:
            openURL(spec: param, title: title, completion: completion)
        case .runShortcut:
            guard !param.isEmpty else {
                completion?(TapActionExecutionResult(succeeded: false, summary: title, errorMessage: "Falta el nombre del Atajo."))
                return
            }
            runProcessAsync(executable: "/usr/bin/shortcuts", arguments: ["run", param], title: title, completion: completion)
        case .keyboardShortcut:
            if let parsed = Self.parseKeyboardShortcut(param) {
                sendKeyComboAsync(
                    keyCode: parsed.keyCode,
                    modifiers: parsed.modifiers,
                    cgFlags: parsed.cgFlags,
                    title: title,
                    completion: completion
                )
            } else {
                completion?(TapActionExecutionResult(
                    succeeded: false,
                    summary: title,
                    errorMessage: LocalizationManager.shared.text(
                        es: "Formato inválido. Ejemplo: cmd+shift+p",
                        en: "Invalid format. Example: cmd+shift+p"
                    )
                ))
            }
        case .shellCommand:
            guard !param.isEmpty else {
                completion?(TapActionExecutionResult(succeeded: false, summary: title, errorMessage: "Falta el comando de terminal."))
                return
            }
            runProcessAsync(executable: "/bin/zsh", arguments: ["-lc", param], title: title, completion: completion)
        case .appleScript:
            guard !param.isEmpty else {
                completion?(TapActionExecutionResult(succeeded: false, summary: title, errorMessage: "Falta el código AppleScript."))
                return
            }
            runAppleScriptAsync(source: param, title: title, completion: completion)
        }
    }

    // MARK: - Parser de Atajos de Teclado Personalizados

    /// Parsea especificaciones como `"cmd+shift+p"`, `"ctrl+alt+left"`, `"⌘⇧K"` o `"space"`.
    public static func parseKeyboardShortcut(
        _ spec: String
    ) -> (keyCode: UInt16, modifiers: [String], cgFlags: CGEventFlags)? {
        let trimmed = spec.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        // Normalizar símbolos unicode de modificadores si vienen pegados (ej. "⌘⇧P")
        var normalized = trimmed
            .replacingOccurrences(of: "⌘", with: "cmd+")
            .replacingOccurrences(of: "⇧", with: "shift+")
            .replacingOccurrences(of: "⌥", with: "opt+")
            .replacingOccurrences(of: "⌃", with: "ctrl+")

        // Colapsar ++
        while normalized.contains("++") {
            normalized = normalized.replacingOccurrences(of: "++", with: "+")
        }

        let parts = normalized
            .split(whereSeparator: { $0 == "+" || $0 == " " || $0 == "-" })
            .map { $0.trimmingCharacters(in: .whitespaces).lowercased() }
            .filter { !$0.isEmpty }

        guard !parts.isEmpty else { return nil }

        var modifiers: [String] = []
        var cgFlags: CGEventFlags = []
        var keyToken: String?

        for token in parts {
            switch token {
            case "cmd", "command", "super", "meta":
                if !modifiers.contains("command down") { modifiers.append("command down") }
                cgFlags.insert(.maskCommand)
            case "shift":
                if !modifiers.contains("shift down") { modifiers.append("shift down") }
                cgFlags.insert(.maskShift)
            case "opt", "option", "alt":
                if !modifiers.contains("option down") { modifiers.append("option down") }
                cgFlags.insert(.maskAlternate)
            case "ctrl", "control":
                if !modifiers.contains("control down") { modifiers.append("control down") }
                cgFlags.insert(.maskControl)
            default:
                keyToken = token
            }
        }

        guard let token = keyToken, let code = keyCodeMap[token] else {
            return nil
        }
        return (code, modifiers, cgFlags)
    }

    private static let keyCodeMap: [String: UInt16] = [
        "a": 0, "s": 1, "d": 2, "f": 3, "h": 4, "g": 5, "z": 6, "x": 7, "c": 8, "v": 9,
        "b": 11, "q": 12, "w": 13, "e": 14, "r": 15, "y": 16, "t": 17, "1": 18, "2": 19,
        "3": 20, "4": 21, "6": 22, "5": 23, "=": 24, "9": 25, "7": 26, "-": 27, "8": 28,
        "0": 29, "]": 30, "o": 31, "u": 32, "[": 33, "i": 34, "p": 35, "return": 36, "enter": 36,
        "l": 37, "j": 38, "'": 39, "k": 40, ";": 41, "\\": 42, ",": 43, "/": 44, "n": 45,
        "m": 46, ".": 47, "tab": 48, "space": 49, "`": 50, "delete": 51, "backspace": 51,
        "esc": 53, "escape": 53,
        "f1": 122, "f2": 120, "f3": 99, "f4": 118, "f5": 96, "f6": 97, "f7": 98, "f8": 100,
        "f9": 101, "f10": 109, "f11": 103, "f12": 111,
        "left": 123, "right": 124, "down": 125, "up": 126,
        "home": 115, "end": 119, "pageup": 116, "pagedown": 121
    ]

    // MARK: - Implementaciones de Síntesis y Sistema

    private func sendKeyComboAsync(
        keyCode: UInt16,
        modifiers: [String],
        cgFlags: CGEventFlags,
        title: String,
        completion: (@MainActor (TapActionExecutionResult) -> Void)?
    ) {
        backgroundQueue.async {
            let scriptSuccess = Self.runSystemEventsKeyCode(keyCode: keyCode, modifiers: modifiers)
            let ok = scriptSuccess || Self.postCGKeyCombo(keyCode: keyCode, flags: cgFlags)

            DispatchQueue.main.async {
                completion?(TapActionExecutionResult(
                    succeeded: ok,
                    summary: title,
                    errorMessage: ok ? nil : LocalizationManager.shared.text(
                        es: "Concedé permiso de Accesibilidad a MacFileExplorer para enviar atajos de teclado.",
                        en: "Grant Accessibility permission to MacFileExplorer to send keyboard shortcuts."
                    )
                ))
            }
        }
    }

    private nonisolated static func runSystemEventsKeyCode(keyCode: UInt16, modifiers: [String]) -> Bool {
        let usingClause: String
        if modifiers.isEmpty {
            usingClause = ""
        } else {
            usingClause = " using {\(modifiers.joined(separator: ", "))}"
        }
        let source = "tell application \"System Events\" to key code \(keyCode)\(usingClause)"
        return runProcessSync(executable: "/usr/bin/osascript", arguments: ["-e", source]).exitCode == 0
    }

    private nonisolated static func postCGKeyCombo(keyCode: UInt16, flags: CGEventFlags) -> Bool {
        guard let source = CGEventSource(stateID: .hidSystemState),
              let keyDown = CGEvent(keyboardEventSource: source, virtualKey: CGKeyCode(keyCode), keyDown: true),
              let keyUp = CGEvent(keyboardEventSource: source, virtualKey: CGKeyCode(keyCode), keyDown: false) else {
            return false
        }
        keyDown.flags = flags
        keyUp.flags = flags
        keyDown.post(tap: .cghidEventTap)
        keyUp.post(tap: .cghidEventTap)
        return true
    }

    private func sendMediaKey(_ key: MediaKey) {
        func post(down: Bool) {
            let flags = NSEvent.ModifierFlags(rawValue: down ? 0xA00 : 0xB00)
            let data1 = Int((key.rawValue << 16) | (down ? 0xA00 : 0xB00))
            if let event = NSEvent.otherEvent(
                with: .systemDefined,
                location: .zero,
                modifierFlags: flags,
                timestamp: 0,
                windowNumber: 0,
                context: nil,
                subtype: 8,
                data1: data1,
                data2: -1
            ) {
                event.cgEvent?.post(tap: .cghidEventTap)
            }
        }
        post(down: true)
        post(down: false)
    }

    private func triggerDictationAsync(
        title: String,
        completion: (@MainActor (TapActionExecutionResult) -> Void)?
    ) {
        // En macOS, el menú Editar > Iniciar dictado funciona en casi cualquier app de texto; fallback: tecla Dictation (176)
        let script = """
        tell application "System Events"
            set frontProc to first application process whose frontmost is true
            try
                click menu item "Start Dictation…" of menu 1 of menu bar item "Edit" of menu bar 1 of frontProc
            on error
                try
                    click menu item "Iniciar dictado…" of menu 1 of menu bar item "Edición" of menu bar 1 of frontProc
                on error
                    key code 176
                end try
            end try
        end tell
        """
        runAppleScriptAsync(source: script, title: title, completion: completion)
    }

    private func tileFrontmostWindow(leftHalf: Bool) -> Bool {
        guard AXIsProcessTrusted() else { return false }
        guard let frontApp = NSWorkspace.shared.frontmostApplication else { return false }

        let appElement = AXUIElementCreateApplication(frontApp.processIdentifier)
        var focusedWindowRef: CFTypeRef?
        guard AXUIElementCopyAttributeValue(appElement, kAXFocusedWindowAttribute as CFString, &focusedWindowRef) == .success,
              let windowRef = focusedWindowRef else {
            return false
        }
        let windowElement = windowRef as! AXUIElement

        // Determinar la pantalla que contiene la ventana (fallback: pantalla principal)
        let screen = NSScreen.main ?? NSScreen.screens.first
        guard let targetScreen = screen else { return false }

        let visible = targetScreen.visibleFrame
        let fullPrimaryHeight = (NSScreen.screens.first?.frame.height ?? targetScreen.frame.height)
        // Convertir coordenadas Cocoa (origen abajo-izquierda) a AX (origen arriba-izquierda)
        let axTopY = fullPrimaryHeight - (visible.origin.y + visible.height)
        let halfWidth = floor(visible.width / 2.0)
        let targetOrigin = CGPoint(
            x: leftHalf ? visible.origin.x : (visible.origin.x + halfWidth),
            y: axTopY
        )
        let targetSize = CGSize(width: halfWidth, height: visible.height)

        var pos = targetOrigin
        var size = targetSize
        guard let posVal = AXValueCreate(.cgPoint, &pos),
              let sizeVal = AXValueCreate(.cgSize, &size) else {
            return false
        }

        let r1 = AXUIElementSetAttributeValue(windowElement, kAXPositionAttribute as CFString, posVal)
        let r2 = AXUIElementSetAttributeValue(windowElement, kAXSizeAttribute as CFString, sizeVal)
        return r1 == .success || r2 == .success
    }

    private func openApp(
        spec: String,
        title: String,
        completion: (@MainActor (TapActionExecutionResult) -> Void)?
    ) {
        guard !spec.isEmpty else {
            completion?(TapActionExecutionResult(succeeded: false, summary: title, errorMessage: "Indicá el nombre de la app."))
            return
        }

        if let bundleURL = NSWorkspace.shared.urlForApplication(withBundleIdentifier: spec) {
            NSWorkspace.shared.openApplication(at: bundleURL, configuration: NSWorkspace.OpenConfiguration()) { _, error in
                DispatchQueue.main.async {
                    completion?(TapActionExecutionResult(
                        succeeded: error == nil,
                        summary: title,
                        errorMessage: error?.localizedDescription
                    ))
                }
            }
            return
        }

        runProcessAsync(executable: "/usr/bin/open", arguments: ["-a", spec], title: title, completion: completion)
    }

    private func openURL(
        spec: String,
        title: String,
        completion: (@MainActor (TapActionExecutionResult) -> Void)?
    ) {
        var raw = spec
        if !raw.contains("://") && !raw.isEmpty {
            raw = "https://\(raw)"
        }
        guard let url = URL(string: raw), !raw.isEmpty else {
            completion?(TapActionExecutionResult(succeeded: false, summary: title, errorMessage: "URL inválida."))
            return
        }
        let ok = NSWorkspace.shared.open(url)
        completion?(TapActionExecutionResult(succeeded: ok, summary: title, errorMessage: ok ? nil : "No se pudo abrir la URL."))
    }

    private func runAppleScriptAsync(
        source: String,
        title: String,
        completion: (@MainActor (TapActionExecutionResult) -> Void)?
    ) {
        runProcessAsync(executable: "/usr/bin/osascript", arguments: ["-e", source], title: title, completion: completion)
    }

    private func runProcessAsync(
        executable: String,
        arguments: [String],
        title: String,
        completion: (@MainActor (TapActionExecutionResult) -> Void)?
    ) {
        backgroundQueue.async {
            let res = Self.runProcessSync(executable: executable, arguments: arguments)
            DispatchQueue.main.async {
                if res.exitCode != 0 {
                    InternalErrorLogger.shared.logError(
                        category: "TapActionExecutor",
                        message: "Acción Tap '\(title)' finalizó con código \(res.exitCode): \(res.stderr)"
                    )
                }
                completion?(TapActionExecutionResult(
                    succeeded: res.exitCode == 0,
                    summary: title,
                    errorMessage: res.exitCode == 0 ? nil : (res.stderr.isEmpty ? "Error código \(res.exitCode)" : res.stderr)
                ))
            }
        }
    }

    private nonisolated static func runProcessSync(
        executable: String,
        arguments: [String],
        timeoutSeconds: Double = 8.0
    ) -> (exitCode: Int32, stderr: String) {
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: executable)
        proc.arguments = arguments

        let errPipe = Pipe()
        proc.standardError = errPipe
        proc.standardOutput = Pipe()

        do {
            try proc.run()
        } catch {
            return (-1, error.localizedDescription)
        }

        let deadline = Date().addingTimeInterval(timeoutSeconds)
        while proc.isRunning && Date() < deadline {
            Thread.sleep(forTimeInterval: 0.02)
        }
        if proc.isRunning {
            proc.terminate()
            return (-2, "Tiempo de espera agotado.")
        }

        let errData = errPipe.fileHandleForReading.readDataToEndOfFile()
        let stderr = String(data: errData, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return (proc.terminationStatus, stderr)
    }

    private func playSoundFX() {
        if let sound = NSSound(named: NSSound.Name("Pop")) ?? NSSound(named: NSSound.Name("Tink")) {
            sound.volume = 0.65
            sound.play()
        } else {
            NSSound.beep()
        }
    }
}
