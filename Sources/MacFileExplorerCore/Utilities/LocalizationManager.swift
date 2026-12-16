import AppKit
import Foundation
import Observation

/// Idiomas soportados por la aplicación (con detección automática del idioma del sistema por defecto).
public enum AppLanguagePreference: String, CaseIterable, Identifiable, Sendable {
    case system = "system"
    case spanish = "es"
    case english = "en"

    public var id: String { rawValue }
}

/// Idioma efectivo resuelto (`es` o `en`).
public enum EffectiveLanguage: String, Sendable {
    case spanish = "es"
    case english = "en"
}

/// Proxy ligero de `NSMenuDelegate` que preserva el delegado original de SwiftUI/AppKit
/// y aplica la traducción + iconos **después** de que SwiftUI reconstruya o actualice cada menú.
@MainActor
private final class MenuLocalizationDelegateProxy: NSObject, NSMenuDelegate {
    nonisolated(unsafe) let originalDelegate: (any NSMenuDelegate)?

    init(originalDelegate: (any NSMenuDelegate)?) {
        self.originalDelegate = originalDelegate
        super.init()
    }

    nonisolated override func responds(to aSelector: Selector!) -> Bool {
        if super.responds(to: aSelector) {
            return true
        }
        return originalDelegate?.responds(to: aSelector) ?? false
    }

    nonisolated override func forwardingTarget(for aSelector: Selector!) -> Any? {
        if let original = originalDelegate, original.responds(to: aSelector) {
            return original
        }
        return super.forwardingTarget(for: aSelector)
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        originalDelegate?.menuNeedsUpdate?(menu)
        LocalizationManager.shared.translateMenuTree(menu, toSpanish: LocalizationManager.shared.isSpanish, installDelegateProxy: true)
    }

    func menuWillOpen(_ menu: NSMenu) {
        originalDelegate?.menuWillOpen?(menu)
        LocalizationManager.shared.translateMenuTree(menu, toSpanish: LocalizationManager.shared.isSpanish, installDelegateProxy: true)
    }

    func menuDidClose(_ menu: NSMenu) {
        originalDelegate?.menuDidClose?(menu)
    }

    func menu(_ menu: NSMenu, willHighlight item: NSMenuItem?) {
        originalDelegate?.menu?(menu, willHighlight: item)
    }
}

/// Gestor reactivo (`@Observable`) de internacionalización (Inglés y Español).
/// Por defecto toma la configuración de idioma del sistema macOS (`Locale.preferredLanguages`),
/// persiste la preferencia y traduce en tiempo real tanto la UI como la barra de menús y submenús de macOS (`NSMenu`).
@MainActor
@Observable
public final class LocalizationManager: NSObject, NSMenuDelegate {

    public static let shared = LocalizationManager()

    private let preferenceKey = "com.macfileexplorer.languagePreference"
    private var menuTrackingObserverInstalled = false
    private var isApplyingMainMenuLocalization = false
    private var pendingMainMenuSyncWorkItem: DispatchWorkItem?
    private let menuDelegateProxies = NSMapTable<NSMenu, MenuLocalizationDelegateProxy>.weakToStrongObjects()

    /// Idioma original del sistema capturado antes de sobreescribir `AppleLanguages`.
    private nonisolated static let initialSystemLanguage: EffectiveLanguage = {
        if let globalLangs = CFPreferencesCopyAppValue("AppleLanguages" as CFString, kCFPreferencesAnyApplication) as? [String] {
            for identifier in globalLangs {
                let lower = identifier.lowercased()
                if lower.hasPrefix("es") { return .spanish }
                if lower.hasPrefix("en") { return .english }
            }
        }
        for identifier in Locale.preferredLanguages {
            let lower = identifier.lowercased()
            if lower.hasPrefix("es") { return .spanish }
            if lower.hasPrefix("en") { return .english }
        }
        return .english
    }()

    /// Preferencia seleccionada (`.system` por defecto).
    public var preference: AppLanguagePreference {
        didSet {
            UserDefaults.standard.set(preference.rawValue, forKey: preferenceKey)
            syncAppleLanguagesDefault()
            applyLanguageToMainMenu()
            scheduleMainMenuLocalizationSync(delay: 0.04)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { [weak self] in
                self?.applyLanguageToMainMenu()
            }
            StatusBarManager.shared.refreshTooltipAndMenu()
            TaskbarManager.shared.refreshLocalizedUI()
            NotchManager.shared.refreshLocalizedUI()
            AppIconPickerWindowController.shared.refreshLocalizedTitle()
            TaskbarSettingsWindowController.shared.refreshLocalizedTitle()
            TaskbarSetupWizardWindowController.shared.refreshLocalizedTitle()
            AltTabSettingsWindowController.shared.refreshLocalizedTitle()
            NotchSettingsWindowController.shared.refreshLocalizedTitle()
            AboutWindowController.shared.refreshLocalizedTitle()
            HelpWindowController.shared.refreshLocalizedTitle()
            UpdateWindowController.shared.refreshLocalizedTitle()
            AppShortcutsWindowController.shared.refreshLocalizedTitle()
            ToolsSettingsWindowController.shared.refreshLocalizedTitle()
            ClipboardShortcutsWindowController.shared.refreshLocalizedTitle()
            SetupWizardWindowController.shared.refreshLocalizedTitle()
            GoogleDriveSettingsWindowController.shared.refreshLocalizedTitle()
        }
    }

    private override init() {
        if let raw = UserDefaults.standard.string(forKey: preferenceKey),
           let saved = AppLanguagePreference(rawValue: raw) {
            self.preference = saved
        } else {
            self.preference = .system
        }
        super.init()
        syncAppleLanguagesDefault()
        installMenuTrackingObserverIfNeeded()
    }

    /// Idioma efectivo actual (`spanish` o `english`).
    public var effectiveLanguage: EffectiveLanguage {
        switch preference {
        case .spanish:
            return .spanish
        case .english:
            return .english
        case .system:
            return Self.detectSystemLanguage()
        }
    }

    public var isSpanish: Bool {
        effectiveLanguage == .spanish
    }

    /// Detecta si el idioma preferido global de macOS es español o inglés.
    public nonisolated static func detectSystemLanguage() -> EffectiveLanguage {
        initialSystemLanguage
    }

    /// Consulta thread-safe del idioma activo para mensajes de error generados fuera de `@MainActor`.
    public nonisolated static func currentLanguageIsSpanish() -> Bool {
        if let raw = UserDefaults.standard.string(forKey: "com.macfileexplorer.languagePreference") {
            if raw == AppLanguagePreference.spanish.rawValue { return true }
            if raw == AppLanguagePreference.english.rawValue { return false }
        }
        return initialSystemLanguage == .spanish
    }

    /// Devuelve la cadena localizada según el idioma efectivo activo.
    public func text(es: String, en: String) -> String {
        isSpanish ? es : en
    }

    /// Nombre visible para cada opción de preferencia de idioma.
    public func displayName(for option: AppLanguagePreference) -> String {
        switch option {
        case .system:
            let sysCode = Self.detectSystemLanguage() == .spanish ? "ES" : "EN"
            return text(es: "Automático del sistema (\(sysCode))", en: "System Default (\(sysCode))")
        case .spanish:
            return "Español"
        case .english:
            return "English"
        }
    }

    // MARK: - Sincronización de Barra de Menú Principal y Submenús de macOS (`NSMenu`)

    private func syncAppleLanguagesDefault() {
        switch preference {
        case .system:
            UserDefaults.standard.removeObject(forKey: "AppleLanguages")
        case .spanish:
            UserDefaults.standard.set(["es"], forKey: "AppleLanguages")
        case .english:
            UserDefaults.standard.set(["en"], forKey: "AppleLanguages")
        }
    }

    public func installMenuTrackingObserverIfNeeded() {
        guard !menuTrackingObserverInstalled else { return }
        menuTrackingObserverInstalled = true

        let nc = NotificationCenter.default
        nc.addObserver(
            self,
            selector: #selector(handleMenuDidBeginTracking(_:)),
            name: NSMenu.didBeginTrackingNotification,
            object: nil
        )
        nc.addObserver(
            self,
            selector: #selector(handleMainMenuDidMutate(_:)),
            name: NSMenu.didAddItemNotification,
            object: nil
        )
        nc.addObserver(
            self,
            selector: #selector(handleMainMenuDidMutate(_:)),
            name: NSMenu.didChangeItemNotification,
            object: nil
        )
        nc.addObserver(
            self,
            selector: #selector(handleMainMenuDidMutate(_:)),
            name: NSMenu.didRemoveItemNotification,
            object: nil
        )
    }

    @objc private func handleMenuDidBeginTracking(_ notification: Notification) {
        applyLanguageToMainMenu()
        if let trackedMenu = notification.object as? NSMenu,
           trackedMenu !== NSApplication.shared.mainMenu,
           belongsToMainMenu(trackedMenu) {
            isApplyingMainMenuLocalization = true
            defer { isApplyingMainMenuLocalization = false }
            translateMenuTree(trackedMenu, toSpanish: isSpanish, installDelegateProxy: false)
        }
    }

    @objc private func handleMainMenuDidMutate(_ notification: Notification) {
        guard !isApplyingMainMenuLocalization else { return }
        guard let menu = notification.object as? NSMenu, belongsToMainMenu(menu) else { return }
        scheduleMainMenuLocalizationSync(delay: 0.02)
    }

    private func belongsToMainMenu(_ menu: NSMenu) -> Bool {
        guard let mainMenu = NSApplication.shared.mainMenu else { return false }
        var current: NSMenu? = menu
        var depth = 0
        while let candidate = current, depth < 12 {
            if candidate === mainMenu {
                return true
            }
            current = candidate.supermenu
            depth += 1
        }
        return false
    }

    private func scheduleMainMenuLocalizationSync(delay: TimeInterval) {
        pendingMainMenuSyncWorkItem?.cancel()
        let work = DispatchWorkItem { [weak self] in
            MainActor.assumeIsolated {
                self?.pendingMainMenuSyncWorkItem = nil
                self?.applyLanguageToMainMenu()
            }
        }
        pendingMainMenuSyncWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
    }

    // MARK: - NSMenuDelegate

    public func menuWillOpen(_ menu: NSMenu) {
        guard !isApplyingMainMenuLocalization else { return }
        isApplyingMainMenuLocalization = true
        defer { isApplyingMainMenuLocalization = false }
        translateMenuTree(menu, toSpanish: isSpanish, installDelegateProxy: true)
    }

    public func menuNeedsUpdate(_ menu: NSMenu) {
        guard !isApplyingMainMenuLocalization else { return }
        isApplyingMainMenuLocalization = true
        defer { isApplyingMainMenuLocalization = false }
        translateMenuTree(menu, toSpanish: isSpanish, installDelegateProxy: true)
    }

    private func ensureDelegateInstalled(on menu: NSMenu) {
        // No interferir con el delegado privado de macOS del menú Servicios
        if menu === NSApplication.shared.servicesMenu {
            return
        }
        if menu.delegate is MenuLocalizationDelegateProxy || menu.delegate === self {
            return
        }
        if let existingDelegate = menu.delegate {
            let proxy = MenuLocalizationDelegateProxy(originalDelegate: existingDelegate)
            menuDelegateProxies.setObject(proxy, forKey: menu)
            menu.delegate = proxy
        } else {
            menu.delegate = self
        }
    }

    /// Traduce en vivo todos los menús principales de la barra superior de macOS y todos sus submenús.
    public func applyLanguageToMainMenu() {
        guard !isApplyingMainMenuLocalization else { return }
        guard let mainMenu = NSApplication.shared.mainMenu else { return }
        isApplyingMainMenuLocalization = true
        defer { isApplyingMainMenuLocalization = false }

        let targetSpanish = isSpanish

        // Quitar el menú superior "Window / Ventana" redundante porque ahora vive como submenú dentro de Archivo / File
        let topWindowItems = mainMenu.items.filter { item in
            let t = item.title
            let st = item.submenu?.title ?? ""
            return t == "Window" || t == "Ventana" || st == "Window" || st == "Ventana"
        }
        for windowTopItem in topWindowItems {
            mainMenu.removeItem(windowTopItem)
        }

        for topItem in mainMenu.items {
            if let submenu = topItem.submenu {
                ensureDelegateInstalled(on: submenu)
                let translatedTopTitle = Self.translateMenuTitle(submenu.title, toSpanish: targetSpanish)
                    ?? Self.translateMenuTitle(topItem.title, toSpanish: targetSpanish)
                if let translatedTopTitle {
                    if topItem.title != translatedTopTitle {
                        topItem.title = translatedTopTitle
                    }
                    if submenu.title != translatedTopTitle {
                        submenu.title = translatedTopTitle
                    }
                }
                translateMenuTree(submenu, toSpanish: targetSpanish, installDelegateProxy: true)
            }
        }
    }

    fileprivate func translateMenuTree(_ menu: NSMenu, toSpanish: Bool, installDelegateProxy: Bool) {
        let wasApplying = isApplyingMainMenuLocalization
        isApplyingMainMenuLocalization = true
        defer { isApplyingMainMenuLocalization = wasApplying }

        if installDelegateProxy {
            ensureDelegateInstalled(on: menu)
        }
        if let translatedMenuTitle = Self.translateMenuTitle(menu.title, toSpanish: toSpanish),
           menu.title != translatedMenuTitle {
            menu.title = translatedMenuTitle
        }

        for item in menu.items {
            if item.isSeparatorItem { continue }

            // 1. Traducir por selector de acción estándar de AppKit si aplica
            if let action = item.action,
               let bySelector = Self.translateBySelector(action, currentTitle: item.title, toSpanish: toSpanish) {
                if item.title != bySelector {
                    item.attributedTitle = nil
                    item.title = bySelector
                }
            } else if let byTitle = Self.translateMenuItemTitle(item.title, toSpanish: toSpanish),
                      item.title != byTitle {
                item.attributedTitle = nil
                item.title = byTitle
            }

            // 2. Aplicar icono representativo si corresponde
            Self.applyIconToMenuItem(item, parentMenuTitle: menu.title)

            // 3. Si el ítem tiene un submenú anidado, traducirlo recursivamente
            if let childMenu = item.submenu {
                if installDelegateProxy {
                    ensureDelegateInstalled(on: childMenu)
                }
                if let translatedSubTitle = Self.translateMenuTitle(childMenu.title, toSpanish: toSpanish)
                    ?? Self.translateMenuItemTitle(item.title, toSpanish: toSpanish) {
                    if item.title != translatedSubTitle {
                        item.title = translatedSubTitle
                    }
                    if childMenu.title != translatedSubTitle {
                        childMenu.title = translatedSubTitle
                    }
                }
                translateMenuTree(childMenu, toSpanish: toSpanish, installDelegateProxy: installDelegateProxy)
            }
        }
    }

    private static func translateMenuTitle(_ rawTitle: String, toSpanish: Bool) -> String? {
        let pairs: [(es: String, en: String)] = [
            ("Archivo", "File"),
            ("Edición", "Edit"),
            ("Editar", "Edit"),
            ("Visualización", "View"),
            ("Ver", "View"),
            ("Ir", "Go"),
            ("Portapapeles", "Clipboard"),
            ("Barra de tareas", "Taskbar"),
            ("AltTab", "AltTab"),
            ("Notch", "Notch"),
            ("Office", "Office"),
            ("Idioma", "Language"),
            ("Ventana", "Window"),
            ("Ayuda", "Help"),
            ("Servicios", "Services"),
            ("Buscar", "Find"),
            ("Ortografía y gramática", "Spelling and Grammar"),
            ("Sustituciones", "Substitutions"),
            ("Transformaciones", "Transformations"),
            ("Habla", "Speech"),
            (" Voz", "Speech"),
            ("Mover y redimensionar", "Move & Resize"),
            ("Mosaico en pantalla completa", "Full Screen Tile"),
            ("Ícono de la aplicación", "App Icon"),
            ("Iconos en vista Lista", "List View Icons"),
            ("Tamaño de iconos (Cuadrícula)", "Grid Icon Size"),
            ("Abrir marcadores web en...", "Open web bookmarks in..."),
            ("Carpetas en Acceso rápido", "Quick Access Folders"),
            ("Tiempo de guardado", "Retention Time"),
            ("Cantidad máxima", "Maximum Items"),
            ("Elementos en menú desplegable (últimos 10)", "Items in Quick Dropdown (Last 10)"),
            ("Configuración de atajos (Shortcuts)", "Shortcuts Configuration"),
            ("Monitores y Espacios", "Displays & Spaces"),
            ("Tema y tamaño", "Theme & Size"),
            ("Ícono del botón Inicio", "Start Button Icon"),
            ("Animación de notificaciones", "Notification Animation"),
            ("Animación de vista previa", "Hover Preview Animation"),
            ("Gestión del Dock de macOS", "macOS Dock Management"),
            ("Estilo de visualización", "Display Style"),
            ("Etiquetas y controles", "Badges & Controls"),
            ("Estilo de carátula", "Artwork Style"),
            ("Animación al cambiar de tema", "Track Change Animation"),
            ("Animación al pausar", "Pause Animation"),
            ("Reproductor al presionar ▶ Play", "Default ▶ Play Music App"),
            ("Pantallas", "Displays"),
            ("Herramientas", "Tools"),
            ("Modo de «Ver Escritorio»", "View Desktop Mode"),
            ("Autorrelleno", "AutoFill"),
            ("Autorrellenar", "AutoFill"),
            ("Animación del Menú Inicio", "Start Menu Animation"),
            ("Estilo visual de la barra", "Bar Visual Style"),
            ("Modo de apertura por defecto", "Default Preview Mode"),
            ("Formatos habilitados", "Enabled Formats"),
            ("Opciones de planillas (CSV / Excel)", "Spreadsheet Options (CSV / Excel)"),
            ("Abrir Google Sheets / Docs / Slides en...", "Open Google Sheets / Docs / Slides In..."),
            ("Cuenta de Google para «Enviar a Drive»", "Google Account for \"Send to Drive\"")
        ]
        for pair in pairs {
            if rawTitle.caseInsensitiveCompare(pair.es) == .orderedSame ||
               rawTitle.caseInsensitiveCompare(pair.en) == .orderedSame {
                return toSpanish ? pair.es : pair.en
            }
        }
        return nil
    }

    private static func translateBySelector(_ selector: Selector, currentTitle: String, toSpanish: Bool) -> String? {
        let selName = NSStringFromSelector(selector)
        switch selName {
        case "newWindowForTab:":
            return toSpanish ? "Nueva ventana" : "New Window"
        case "performClose:":
            if currentTitle.lowercased().contains("pestaña") || currentTitle.lowercased().contains("tab") {
                return toSpanish ? "Cerrar pestaña" : "Close Tab"
            }
            return toSpanish ? "Cerrar ventana" : "Close Window"
        case "closeAll:":
            return toSpanish ? "Cerrar todo" : "Close All"
        case "undo:":
            return toSpanish ? "Deshacer" : "Undo"
        case "redo:":
            return toSpanish ? "Rehacer" : "Redo"
        case "cut:":
            return toSpanish ? "Cortar" : "Cut"
        case "copy:":
            return toSpanish ? "Copiar" : "Copy"
        case "paste:":
            return toSpanish ? "Pegar" : "Paste"
        case "pasteAsPlainText:":
            return toSpanish ? "Pegar con el mismo estilo" : "Paste and Match Style"
        case "delete:":
            return toSpanish ? "Eliminar" : "Delete"
        case "selectAll:":
            return toSpanish ? "Seleccionar todo" : "Select All"
        case "hide:":
            return toSpanish ? "Ocultar MacFileExplorer" : "Hide MacFileExplorer"
        case "hideOtherApplications:":
            return toSpanish ? "Ocultar otros" : "Hide Others"
        case "unhideAllApplications:":
            return toSpanish ? "Mostrar todo" : "Show All"
        case "terminate:":
            let lower = currentTitle.lowercased()
            if lower.contains("close all") || lower.contains("cerrar todas") {
                return toSpanish ? "Salir y cerrar todas las ventanas" : "Quit and Close All Windows"
            }
            if lower.contains("keep") || lower.contains("mantener") {
                return toSpanish ? "Salir y mantener ventanas" : "Quit and Keep Windows"
            }
            return toSpanish ? "Salir de MacFileExplorer" : "Quit MacFileExplorer"
        case "performMiniaturize:":
            return toSpanish ? "Minimizar" : "Minimize"
        case "miniaturizeAll:":
            return toSpanish ? "Minimizar todo" : "Minimize All"
        case "performZoom:":
            return "Zoom"
        case "arrangeInFront:":
            let lower = currentTitle.lowercased()
            if lower.contains("arrange") || lower.contains("organizar") {
                return toSpanish ? "Organizar al frente" : "Arrange in Front"
            }
            return toSpanish ? "Traer todo al frente" : "Bring All to Front"
        case "toggleTabBar:":
            let isHide = currentTitle.lowercased().contains("ocultar") || currentTitle.lowercased().contains("hide")
            if isHide {
                return toSpanish ? "Ocultar barra de pestañas" : "Hide Tab Bar"
            }
            return toSpanish ? "Mostrar barra de pestañas" : "Show Tab Bar"
        case "toggleTabOverview:":
            return toSpanish ? "Mostrar todas las pestañas" : "Show All Tabs"
        case "toggleToolbarShown:":
            let isHide = currentTitle.lowercased().contains("ocultar") || currentTitle.lowercased().contains("hide")
            if isHide {
                return toSpanish ? "Ocultar barra de herramientas" : "Hide Toolbar"
            }
            return toSpanish ? "Mostrar barra de herramientas" : "Show Toolbar"
        case "runToolbarCustomizationPalette:":
            return toSpanish ? "Personalizar barra de herramientas…" : "Customize Toolbar…"
        case "toggleSidebar:":
            let isHide = currentTitle.lowercased().contains("ocultar") || currentTitle.lowercased().contains("hide")
            if isHide {
                return toSpanish ? "Ocultar barra lateral" : "Hide Sidebar"
            }
            return toSpanish ? "Mostrar barra lateral" : "Show Sidebar"
        case "toggleFullScreen:":
            let isExit = currentTitle.lowercased().contains("salir") || currentTitle.lowercased().contains("exit")
            if isExit {
                return toSpanish ? "Salir de pantalla completa" : "Exit Full Screen"
            }
            return toSpanish ? "Usar pantalla completa" : "Enter Full Screen"
        case "selectPreviousTabViewItem:":
            return toSpanish ? "Mostrar pestaña anterior" : "Show Previous Tab"
        case "selectNextTabViewItem:":
            return toSpanish ? "Mostrar pestaña siguiente" : "Show Next Tab"
        case "moveTabToNewWindow:":
            return toSpanish ? "Mover pestaña a una ventana nueva" : "Move Tab to New Window"
        case "mergeAllWindows:":
            return toSpanish ? "Fusionar todas las ventanas" : "Merge All Windows"
        case "showHelp:":
            return toSpanish ? "Ayuda de MacFileExplorer" : "MacFileExplorer Help"
        case "orderFrontCharacterPalette:":
            return toSpanish ? "Emoji y símbolos" : "Emoji & Symbols"
        default:
            return nil
        }
    }

    private static func translateMenuItemTitle(_ rawTitle: String, toSpanish: Bool) -> String? {
        if rawTitle.hasPrefix("Nueva ventana") || (rawTitle.hasPrefix("New ") && rawTitle.hasSuffix("Window")) {
            return toSpanish ? "Nueva ventana" : "New Window"
        }
        if rawTitle.hasPrefix("Move All to ") {
            let target = String(rawTitle.dropFirst("Move All to ".count))
            return toSpanish ? "Mover todo a \(target)" : rawTitle
        }
        if rawTitle.hasPrefix("Mover todo a ") {
            let target = String(rawTitle.dropFirst("Mover todo a ".count))
            return toSpanish ? rawTitle : "Move All to \(target)"
        }
        if rawTitle.hasPrefix("Move to ") {
            let target = String(rawTitle.dropFirst("Move to ".count))
            return toSpanish ? "Mover a \(target)" : rawTitle
        }
        if rawTitle.hasPrefix("Mover a ") {
            let target = String(rawTitle.dropFirst("Mover a ".count))
            return toSpanish ? rawTitle : "Move to \(target)"
        }

        let lowerRaw = rawTitle.lowercased()
        if lowerRaw == "hide explorador de archivos"
            || lowerRaw == "ocultar explorador de archivos"
            || lowerRaw == "hide macfileexplorer"
            || lowerRaw == "ocultar macfileexplorer" {
            return toSpanish ? "Ocultar MacFileExplorer" : "Hide MacFileExplorer"
        }
        if lowerRaw == "quit explorador de archivos"
            || lowerRaw == "salir de explorador de archivos"
            || lowerRaw == "quit macfileexplorer"
            || lowerRaw == "salir de macfileexplorer" {
            return toSpanish ? "Salir de MacFileExplorer" : "Quit MacFileExplorer"
        }

        let exactPairs: [(es: String, en: String)] = [
            ("Acerca de MacFileExplorer", "About MacFileExplorer"),
            ("Buscar actualizaciones…", "Check for Updates…"),
            ("Buscar actualizaciones", "Check for Updates"),
            ("Buscar actualizaciones…", "Check Upgrades…"),
            ("Buscar actualizaciones", "Check Upgrades"),
            ("Ícono de la aplicación", "App Icon"),
            ("Elegir ícono con vista previa…", "Choose Icon with Preview…"),
            ("Idioma", "Language"),
            ("Nueva pestaña de carpetas", "New Folder Tab"),
            ("Cerrar pestaña actual", "Close Current Tab"),
            ("Mostrar barra de marcadores", "Show Bookmarks Bar"),
            ("Mostrar botón Nuevo", "Show New Button"),
            ("Iconos en vista Lista", "List View Icons"),
            ("Tamaño de iconos (Cuadrícula)", "Grid Icon Size"),
            ("Pequeño (48 px)", "Small (48 px)"),
            ("Mediano (64 px - Predeterminado)", "Medium (64 px - Default)"),
            ("Grande (96 px)", "Large (96 px)"),
            ("Muy grande (144 px)", "Extra Large (144 px)"),
            ("Máximo (192 px)", "Maximum (192 px)"),
            ("Restablecer tamaño predeterminado", "Reset to Default Size"),
            ("Abrir marcadores web en...", "Open web bookmarks in..."),
            ("Modificados hoy (24h)", "Modified Today (24h)"),
            ("Restablecer predeterminadas", "Reset to Defaults"),
            ("Carpetas en Acceso rápido", "Quick Access Folders"),
            ("Acercar página web", "Zoom In Web Page"),
            ("Alejar página web", "Zoom Out Web Page"),
            ("Restablecer zoom web (100%)", "Reset Web Zoom (100%)"),
            ("Activar Historial del Portapapeles", "Enable Clipboard History"),
            ("Tiempo de guardado", "Retention Time"),
            ("Cantidad máxima", "Maximum Items"),
            ("Elementos en menú desplegable (últimos 10)", "Items in Quick Dropdown (Last 10)"),
            ("Personalizar todos los atajos de teclado…", "Customize All Keyboard Shortcuts…"),
            ("Restablecer atajos predeterminados (Maccy)", "Reset Shortcuts to Defaults (Maccy)"),
            ("Configuración de atajos (Shortcuts)", "Shortcuts Configuration"),
            ("Configuración del Portapapeles…", "Clipboard Settings…"),
            ("Abrir panel de atajos y ajustes…", "Open Shortcuts & Settings Panel…"),
            ("Pegar automáticamente al elegir del menú desplegable", "Auto-paste on dropdown selection"),
            ("Activar barra de tareas", "Enable Taskbar"),
            ("Activar por defecto al iniciar MacFileExplorer", "Enable by Default on Launch"),
            ("Abrir Menú Inicio", "Open Start Menu"),
            ("Configuración de la barra de tareas…", "Taskbar Settings…"),
            ("Asistente de permisos y configuración…", "Setup & Permissions Assistant…"),
            ("Vista previa al pasar el cursor", "Hover Window Previews"),
            ("Mantener ventanas de la misma app juntas (lado a lado)", "Keep Same-App Windows Side by Side"),
            ("Apps fijadas primero en la barra (en su mismo orden)", "Pinned Apps' Windows First (in Pinned Order)"),
            ("Ajustar ancho sin scroll horizontal", "Auto-Shrink Buttons (No Scroll)"),
            ("Mostrar títulos de ventanas", "Show Window Titles"),
            ("Redimensionar ventanas superpuestas", "Auto-Resize Overlapping Windows"),
            ("Sincronizar con Espacios (Spaces)", "Sync with macOS Spaces"),
            ("Mostrar todas las pantallas ocultas", "Show All Hidden Displays"),
            ("Monitores y Espacios", "Displays & Spaces"),
            ("Tema y tamaño", "Theme & Size"),
            ("Ícono del botón Inicio", "Start Button Icon"),
            ("Animación de notificaciones", "Notification Animation"),
            ("Animación de vista previa", "Hover Preview Animation"),
            ("Tamaño Compacto (36 px)", "Compact Size (36 px)"),
            ("Tamaño Normal (42 px)", "Normal Size (42 px)"),
            ("Tamaño Grande (50 px)", "Large Size (50 px)"),
            ("Tamaño Extra grande (58 px)", "Extra Large Size (58 px)"),
            ("Gestión del Dock de macOS", "macOS Dock Management"),
            ("Emergencia: Restaurar Dock original de macOS", "Emergency: Restore Original macOS Dock"),
            ("Forzar Dock de fábrica (Abajo y visible)", "Force Factory macOS Dock (Bottom & Visible)"),
            ("Probar selector de ventanas ahora", "Test Window Switcher Now"),
            ("Configuración de AltTab…", "AltTab Settings…"),
            ("Estilo de visualización", "Display Style"),
            ("Ajuste de tamaño automático", "Automatic Sizing"),
            ("Vista previa a tamaño completo", "Full-Size Window Preview"),
            ("Mostrar buscador en el selector", "Show Search Bar in Switcher"),
            ("Personalizar atajos y filtros…", "Customize Shortcuts & Filters…"),
            ("Mostrar etiquetas de Spaces (Space 2, 3…)", "Show Space Badges (Space 2, 3…)"),
            ("Mostrar etiquetas de minimizadas y ocultas", "Show Minimized & Hidden Badges"),
            ("Botones rápidos al pasar el mouse", "Hover Quick Actions"),
            ("Etiquetas y controles", "Badges & Controls"),
            // Menú Notch
            ("Activar Notch (Reproductor de música)", "Enable Notch (Now Playing)"),
            ("Activar Notch", "Enable Notch"),
            ("Reproducir / Pausar", "Play / Pause"),
            ("Siguiente canción", "Next Track"),
            ("Canción anterior", "Previous Track"),
            ("Expandir / Contraer Notch", "Expand / Collapse Notch"),
            ("Probar con canción demo", "Preview with Demo Track"),
            ("Detener canción demo", "Stop Demo Track"),
            ("Mostrar letras sincronizadas", "Show Synced Lyrics"),
            ("Anunciar nuevas canciones", "Announce New Tracks"),
            ("Animación al cambiar de tema", "Track Change Animation"),
            ("Animación al pausar", "Pause Animation"),
            ("Cambiar ondas por símbolo «⏸»", "Swap Waves for \"⏸\" Icon"),
            ("Animar al pausar", "Animate When Paused"),
            ("Efecto de brillo del álbum", "Ambient Album Glow"),
            ("Ocultar en pantalla completa", "Hide in Full Screen"),
            ("Reproductor al presionar ▶ Play", "Default ▶ Play Music App"),
            ("Apple Music (predeterminado de macOS)", "Apple Music (macOS Default)"),
            ("No abrir nada (solo bloquear Apple Music)", "Do Nothing (Just Block Apple Music)"),
            ("YouTube Music (Web)", "YouTube Music (Web)"),
            ("Elegir otra app…", "Choose Another App…"),
            ("Bloquear apertura automática de Apple Music", "Block Apple Music Auto-Launch"),
            ("Estilo de carátula", "Artwork Style"),
            ("Circular con anillo de progreso", "Circle with Progress Ring"),
            ("Circular con anillo", "Circle with Ring"),
            ("Cuadrada redondeada", "Rounded Square"),
            ("Pantallas", "Displays"),
            ("Solo pantalla con Notch", "Notch Display Only"),
            ("Solo pantalla principal", "Primary Display Only"),
            ("Todas las pantallas", "All Displays"),
            ("Configuración de Notch…", "Notch Settings…"),
            // Menú Office
            ("Activar modo edición en Vista Rápida", "Enable Editing Mode in Quick Look"),
            ("Modo de apertura por defecto", "Default Preview Mode"),
            ("Vista original (Quick Look)", "Original View (Quick Look)"),
            ("Editor rápido", "Quick Editor"),
            ("Formatos habilitados", "Enabled Formats"),
            ("Planillas CSV / TSV interactivas", "Interactive CSV / TSV Spreadsheets"),
            ("Opciones de planillas (CSV / Excel)", "Spreadsheet Options (CSV / Excel)"),
            ("Primera fila como encabezado fijo en CSV", "Freeze First Row as Header in CSV"),
            ("Ajustar texto en varias líneas (Wrap)", "Wrap Text in Cells by Default"),
            ("Activar «Enviar a Drive»", "Enable \"Send to Drive\""),
            ("Abrir Google Sheets / Docs / Slides en...", "Open Google Sheets / Docs / Slides In..."),
            ("Pestaña de MacFileExplorer (misma cuenta)", "MacFileExplorer Tab (Same Session)"),
            ("Google Chrome externo", "External Google Chrome"),
            ("Cuenta de Google para «Enviar a Drive»", "Google Account for \"Send to Drive\""),
            ("Conectar cuenta de Google…", "Sign in to Google Account…"),
            ("Agregar otra cuenta de Google…", "Add Another Google Account…"),
            ("Configuración de «Enviar a Drive»…", "Send to Drive Settings…"),
            ("Configurar «Enviar a Drive» y carpeta…", "Configure \"Send to Drive\" & Folder…"),
            ("Restablecer carpeta destino a Mi unidad", "Reset Target Folder to My Drive"),
            ("Restablecer ajustes de Office", "Reset Office Settings"),
            ("Ajustes…", "Settings…"),
            ("Preferencias…", "Preferences…"),
            ("Servicios", "Services"),
            ("Ocultar MacFileExplorer", "Hide MacFileExplorer"),
            ("Ocultar otros", "Hide Others"),
            ("Mostrar todo", "Show All"),
            ("Salir de MacFileExplorer", "Quit MacFileExplorer"),
            ("Nueva ventana", "New Window"),
            ("Buscar archivos duplicados…", "Find Duplicate Files…"),
            ("Caché oculta (.macfileexplorer)…", "Hidden Cache (.macfileexplorer)…"),
            ("Administrar todos los atajos de teclado…", "Manage All Keyboard Shortcuts…"),
            ("Administrar todos los atajos…", "Manage All Shortcuts…"),
            ("Herramientas", "Tools"),
            ("Ver Escritorio ahora", "View Desktop Now"),
            ("Modo de «Ver Escritorio»", "View Desktop Mode"),
            ("Mostrar Escritorio (Mission Control de macOS)", "Show Desktop (macOS Mission Control)"),
            ("Ocultar ventanas y enfocar Escritorio (Estilo Win+D)", "Hide Windows & Focus Desktop (Win+D Style)"),
            ("Configuración de Herramientas…", "Tools Settings…"),
            ("Configurar «View Desktop Shortcut»…", "Configure \"View Desktop Shortcut\"…"),
            ("Guía del Menú Lateral…", "Sidebar Menu Guide…"),
            ("Guía de Búsqueda y OCR…", "Search & OCR Guide…"),
            ("Atajos de teclado…", "Keyboard Shortcuts…"),
            ("Configuraciones posibles…", "Available Settings…"),
            ("Permisos de macOS y Privacidad…", "macOS Permissions & Privacy…"),
            ("Historial de releases…", "Release History…"),
            ("Cerrar", "Close"),
            ("Cerrar ventana", "Close Window"),
            ("Cerrar pestaña", "Close Tab"),
            ("Cerrar todo", "Close All"),
            ("Deshacer", "Undo"),
            ("Rehacer", "Redo"),
            ("Cortar", "Cut"),
            ("Copiar", "Copy"),
            ("Pegar", "Paste"),
            ("Pegar con el mismo estilo", "Paste and Match Style"),
            ("Eliminar", "Delete"),
            ("Seleccionar todo", "Select All"),
            ("Buscar", "Find"),
            ("Buscar…", "Find…"),
            ("Buscar y reemplazar…", "Find and Replace…"),
            ("Buscar siguiente", "Find Next"),
            ("Buscar anterior", "Find Previous"),
            ("Usar selección para buscar", "Use Selection for Find"),
            ("Ir a la selección", "Jump to Selection"),
            ("Ortografía y gramática", "Spelling and Grammar"),
            ("Mostrar ortografía y gramática", "Show Spelling and Grammar"),
            ("Comprobar documento ahora", "Check Document Now"),
            ("Comprobar ortografía mientras se escribe", "Check Spelling While Typing"),
            ("Comprobar gramática con la ortografía", "Check Grammar With Spelling"),
            ("Corregir ortografía automáticamente", "Correct Spelling Automatically"),
            ("Sustituciones", "Substitutions"),
            ("Mostrar sustituciones", "Show Substitutions"),
            ("Copiado y pegado inteligente", "Smart Copy/Paste"),
            ("Comillas tipográficas", "Smart Quotes"),
            ("Guiones inteligentes", "Smart Dashes"),
            ("Enlaces inteligentes", "Smart Links"),
            ("Detectores de datos", "Data Detectors"),
            ("Reemplazo de texto", "Text Replacement"),
            ("Transformaciones", "Transformations"),
            ("Convertir en mayúsculas", "Make Upper Case"),
            ("Convertir en minúsculas", "Make Lower Case"),
            ("Poner mayúsculas iniciales", "Capitalize"),
            ("Habla", "Speech"),
            ("Iniciar locución", "Start Speaking"),
            ("Detener locución", "Stop Speaking"),
            ("Autorrelleno", "AutoFill"),
            ("Iniciar dictado…", "Start Dictation…"),
            ("Emoji y símbolos", "Emoji & Symbols"),
            ("Mostrar barra de pestañas", "Show Tab Bar"),
            ("Ocultar barra de pestañas", "Hide Tab Bar"),
            ("Mostrar todas las pestañas", "Show All Tabs"),
            ("Mostrar barra de herramientas", "Show Toolbar"),
            ("Ocultar barra de herramientas", "Hide Toolbar"),
            ("Personalizar barra de herramientas…", "Customize Toolbar…"),
            ("Mostrar barra lateral", "Show Sidebar"),
            ("Ocultar barra lateral", "Hide Sidebar"),
            ("Usar pantalla completa", "Enter Full Screen"),
            ("Entrar en pantalla completa", "Enter Full Screen"),
            ("Salir de pantalla completa", "Exit Full Screen"),
            ("Minimizar", "Minimize"),
            ("Minimizar todo", "Minimize All"),
            ("Zoom todo", "Zoom All"),
            ("Zoom en todas", "Zoom All"),
            ("Rellenar", "Fill"),
            ("Centrar", "Center"),
            ("Mover y redimensionar", "Move & Resize"),
            ("Mitad izquierda", "Left Half"),
            ("Mitad derecha", "Right Half"),
            ("Mitad superior", "Top Half"),
            ("Mitad inferior", "Bottom Half"),
            ("Mosaico en pantalla completa", "Full Screen Tile"),
            ("Quitar ventana del conjunto", "Remove Window from Set"),
            ("Cambiar entre ventanas", "Cycle Through Windows"),
            ("Mostrar pestaña anterior", "Show Previous Tab"),
            ("Mostrar pestaña siguiente", "Show Next Tab"),
            ("Mover pestaña a una ventana nueva", "Move Tab to New Window"),
            ("Fusionar todas las ventanas", "Merge All Windows"),
            ("Traer todo al frente", "Bring All to Front"),
            ("Ayuda de MacFileExplorer", "MacFileExplorer Help"),
            ("Añadir a Slack", "Add to Slack"),
            ("Compartir con Slack", "Share with Slack"),
            ("Mostrar «Añadir a Slack» (Compartir con Slack)", "Show «Add to Slack» (Share with Slack)"),
            ("Mostrar opción «Añadir a Slack»", "Show «Add to Slack» option"),
            ("Invertir botones laterales del ratón (Atrás/Adelante)", "Swap mouse side buttons (Back/Forward)"),
            ("Recordar carpetas y pestañas abiertas al iniciar", "Remember open folders & tabs on launch"),
            ("Mostrar icono en la barra de menús (Tray Icon)", "Show icon in menu bar (Tray Icon)"),
            ("Mostrar Historial del Portapapeles (Maccy)", "Show Clipboard History (Maccy)"),
            ("Atrás", "Back"),
            ("Adelante", "Forward"),
            ("Subir un nivel", "Enclosing Folder"),
            ("Inicio", "Home"),
            // Ítems del sistema de macOS (App, Edit, Window) y menús recientes
            ("Salir y cerrar todas las ventanas", "Quit and Close All Windows"),
            ("Salir y mantener ventanas", "Quit and Keep Windows"),
            ("No hay servicios aplicables", "No Services Apply"),
            ("Configuración de Servicios…", "Services Settings…"),
            ("Iniciar dictado", "Start Dictation"),
            ("Autorrellenar", "AutoFill"),
            ("Contacto…", "Contact…"),
            ("Contraseñas…", "Passwords…"),
            ("Tarjeta de crédito…", "Credit Card…"),
            ("Organizar al frente", "Arrange in Front"),
            ("Mitades", "Halves"),
            ("Izquierda", "Left"),
            ("Derecha", "Right"),
            ("Superior", "Top"),
            ("Inferior", "Bottom"),
            ("Cuartos", "Quarters"),
            ("Superior izquierda", "Top Left"),
            ("Superior derecha", "Top Right"),
            ("Inferior izquierda", "Bottom Left"),
            ("Inferior derecha", "Bottom Right"),
            ("Organizar", "Arrange"),
            ("Izquierda y derecha", "Left & Right"),
            ("Izquierda y cuartos", "Left & Quarters"),
            ("Derecha e izquierda", "Right & Left"),
            ("Derecha y cuartos", "Right & Quarters"),
            ("Superior e inferior", "Top & Bottom"),
            ("Superior y cuartos", "Top & Quarters"),
            ("Inferior y superior", "Bottom & Top"),
            ("Inferior y cuartos", "Bottom & Quarters"),
            ("Volver al tamaño anterior", "Return to Previous Size"),
            ("Mosaico a la izquierda de la pantalla", "Left of Screen"),
            ("Mosaico a la derecha de la pantalla", "Right of Screen"),
            ("Mosaico de ventana a la izquierda de la pantalla", "Tile Window to Left of Screen"),
            ("Mosaico de ventana a la derecha de la pantalla", "Tile Window to Right of Screen"),
            ("Reemplazar ventana en mosaico", "Replace Tiled Window"),
            ("Apoyar proyecto (Propina Ko-fi)…", "Support Project (Ko-fi Tip)…"),
            ("Mostrar solo íconos", "Show Icons Only"),
            ("Solo ícono en ventanas minimizadas", "Icon Only for Minimized Windows"),
            ("Animación del Menú Inicio", "Start Menu Animation"),
            ("Mostrar línea divisoria superior", "Show Top Divider Line"),
            ("Estilo visual de la barra", "Bar Visual Style"),
            ("Asistente de instalación inicial…", "Setup Wizard…"),
            ("Iniciar tour interactivo…", "Start Interactive Tour…"),
            ("Reportar un error o sugerencia…", "Report a Bug or Suggestion…")
        ]

        for pair in exactPairs {
            if rawTitle.caseInsensitiveCompare(pair.es) == .orderedSame ||
               rawTitle.caseInsensitiveCompare(pair.en) == .orderedSame {
                return toSpanish ? pair.es : pair.en
            }
        }
        return nil
    }

    // MARK: - Iconos Representativos en la Barra de Menús (`NSMenuItem`)

    private static var symbolImageCache: [String: NSImage] = [:]
    private static let defaultMenuSymbolConfig = NSImage.SymbolConfiguration(pointSize: 13, weight: .regular)

    public static func symbolImage(named symbolName: String) -> NSImage? {
        if let cached = symbolImageCache[symbolName] {
            return cached
        }
        guard let image = NSImage(systemSymbolName: symbolName, accessibilityDescription: nil) else {
            return nil
        }
        let configured = image.withSymbolConfiguration(defaultMenuSymbolConfig) ?? image
        symbolImageCache[symbolName] = configured
        return configured
    }

    public static func applyIconToMenuItem(_ item: NSMenuItem, parentMenuTitle: String = "") {
        if item.image != nil {
            return
        }

        if let action = item.action,
           let symbolName = symbolNameBySelector(action, title: item.title) {
            item.image = symbolImage(named: symbolName)
            return
        }

        if let symbolName = symbolNameByTitle(item.title, parentMenuTitle: parentMenuTitle, target: item.target, action: item.action) {
            item.image = symbolImage(named: symbolName)
        }
    }

    public static func symbolNameBySelector(_ selector: Selector, title: String) -> String? {
        let selName = NSStringFromSelector(selector)
        switch selName {
        case "newWindowForTab:":
            return "macwindow.badge.plus"
        case "performClose:":
            let lower = title.lowercased()
            if lower.contains("pestaña") || lower.contains("tab") {
                return "xmark.circle"
            }
            return "xmark.rectangle"
        case "closeAll:":
            return "rectangle.badge.xmark"
        case "undo:":
            return "arrow.uturn.backward"
        case "redo:":
            return "arrow.uturn.forward"
        case "cut:":
            return "scissors"
        case "copy:":
            return "doc.on.doc"
        case "paste:":
            return "doc.on.clipboard"
        case "pasteAsPlainText:":
            return "doc.badge.arrow.up"
        case "delete:":
            return "trash"
        case "selectAll:":
            return "checkmark.circle"
        case "hide:":
            return "eye.slash"
        case "hideOtherApplications:":
            return "circle.slash"
        case "unhideAllApplications:":
            return "eye"
        case "terminate:":
            return "power"
        case "performMiniaturize:":
            return "minus.circle"
        case "miniaturizeAll:":
            return "arrow.down.right.and.arrow.up.left"
        case "performZoom:":
            return "arrow.up.left.and.arrow.down.right"
        case "zoomAll:":
            return "arrow.up.left.and.down.right.and.arrow.up.right.and.down.left"
        case "arrangeInFront:":
            return "square.3.layers.3d.top.filled"
        case "toggleTabBar:":
            return "menubar.rectangle"
        case "toggleTabOverview:":
            return "square.grid.2x2"
        case "toggleToolbarShown:":
            return "hammer"
        case "runToolbarCustomizationPalette:":
            return "slider.horizontal.3"
        case "toggleSidebar:":
            return "sidebar.left"
        case "toggleFullScreen:":
            return "arrow.up.left.and.arrow.down.right"
        case "selectPreviousTabViewItem:":
            return "chevron.left"
        case "selectNextTabViewItem:":
            return "chevron.right"
        case "moveTabToNewWindow:":
            return "macwindow.badge.plus"
        case "mergeAllWindows:":
            return "macwindow.on.rectangle"
        case "showHelp:":
            return "questionmark.circle"
        case "orderFrontCharacterPalette:":
            return "face.smiling"
        case "startDictation:":
            return "mic"
        case "startSpeaking:":
            return "play.circle"
        case "stopSpeaking:":
            return "stop.circle"
        case "checkSpelling:":
            return "checkmark.bubble"
        case "showGuessPanel:":
            return "character.cursor.ibeam"
        default:
            return nil
        }
    }

    public static func symbolNameByTitle(_ rawTitle: String, parentMenuTitle: String = "", target: AnyObject? = nil, action: Selector? = nil) -> String? {
        let trimmed = rawTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        let lower = trimmed.lowercased()

        if parentMenuTitle.lowercased().contains("window") || parentMenuTitle.lowercased().contains("ventana") {
            if target is NSWindow || (action != nil && NSStringFromSelector(action!) == "makeKeyAndOrderFront:") {
                return "macwindow"
            }
        }

        switch lower {
        // App
        case "acerca de macfileexplorer", "about macfileexplorer":
            return "info.circle"
        case "buscar actualizaciones…", "buscar actualizaciones", "check for updates…", "check for updates", "check upgrades…", "check upgrades":
            return "arrow.down.circle"
        case "ajustes…", "preferencias…", "settings…", "preferences…":
            return "gearshape"
        case "servicios", "services":
            return "gearshape.2"
        case "ocultar macfileexplorer", "hide macfileexplorer":
            return "eye.slash"
        case "ocultar otros", "hide others":
            return "circle.slash"
        case "mostrar todo", "show all":
            return "eye"
        case "salir de macfileexplorer", "quit macfileexplorer":
            return "power"

        // File / Archivo
        case "nueva ventana", "new window":
            return "macwindow.badge.plus"
        case "nueva pestaña de carpetas", "new folder tab":
            return "folder.badge.plus"
        case "buscar archivos duplicados…", "find duplicate files…":
            return "doc.on.doc"
        case "caché oculta (.macfileexplorer)…", "hidden cache (.macfileexplorer)…":
            return "internaldrive"
        case "administrar todos los atajos de teclado…", "manage all keyboard shortcuts…",
             "administrar todos los atajos…", "manage all shortcuts…":
            return "keyboard"
        case "herramientas", "tools":
            return "wrench.and.screwdriver"
        case "ver escritorio ahora", "view desktop now":
            return "menubar.dock.rectangle"
        case "modo de «ver escritorio»", "view desktop mode":
            return "rectangle.inset.bottomleft.filled"
        case "configuración de herramientas…", "tools settings…",
             "configuración del portapapeles…", "clipboard settings…",
             "configuración de «enviar a drive»…", "send to drive settings…",
             "configurar «view desktop shortcut»…", "configure \"view desktop shortcut\"…":
            return "slider.horizontal.3"
        case "permisos de macos y privacidad…", "macos permissions & privacy…":
            return "lock.shield"
        case "cerrar", "close":
            return "xmark.circle"
        case "cerrar ventana", "close window":
            return "xmark.rectangle"
        case "cerrar pestaña", "cerrar pestaña actual", "close tab", "close current tab":
            return "xmark.circle"
        case "cerrar todo", "close all":
            return "rectangle.badge.xmark"

        // Edit / Edición
        case "deshacer", "undo":
            return "arrow.uturn.backward"
        case "rehacer", "redo":
            return "arrow.uturn.forward"
        case "cortar", "cut":
            return "scissors"
        case "copiar", "copy":
            return "doc.on.doc"
        case "pegar", "paste":
            return "doc.on.clipboard"
        case "pegar con el mismo estilo", "paste and match style":
            return "doc.badge.arrow.up"
        case "eliminar", "delete":
            return "trash"
        case "seleccionar todo", "select all":
            return "checkmark.circle"

        // Buscar / Find
        case "buscar", "find", "buscar…", "find…":
            return "magnifyingglass"
        case "buscar y reemplazar…", "find and replace…":
            return "doc.text.magnifyingglass"
        case "buscar siguiente", "find next":
            return "chevron.down"
        case "buscar anterior", "find previous":
            return "chevron.up"
        case "usar selección para buscar", "use selection for find":
            return "selection.pin.in.out"
        case "ir a la selección", "jump to selection":
            return "arrow.right.to.line"

        // Ortografía / Spelling
        case "ortografía y gramática", "spelling and grammar":
            return "textformat.abc.dottedunderline"
        case "mostrar ortografía y gramática", "show spelling and grammar":
            return "character.cursor.ibeam"
        case "comprobar documento ahora", "check document now":
            return "checkmark.bubble"
        case "comprobar ortografía mientras se escribe", "check spelling while typing":
            return "checkmark.circle"
        case "comprobar gramática con la ortografía", "check grammar with spelling":
            return "text.badge.checkmark"
        case "corregir ortografía automáticamente", "correct spelling automatically":
            return "wand.and.stars"

        // Sustituciones / Substitutions
        case "sustituciones", "substitutions":
            return "arrow.left.arrow.right"
        case "mostrar sustituciones", "show substitutions":
            return "list.bullet.rectangle"
        case "copiado y pegado inteligente", "smart copy/paste":
            return "doc.on.clipboard"
        case "comillas tipográficas", "smart quotes":
            return "quote.bubble"
        case "guiones inteligentes", "smart dashes":
            return "minus"
        case "enlaces inteligentes", "smart links":
            return "link"
        case "detectores de datos", "data detectors":
            return "binoculars"
        case "reemplazo de texto", "text replacement":
            return "character.textbox"

        // Transformaciones / Transformations
        case "transformaciones", "transformations":
            return "character.circle"
        case "convertir en mayúsculas", "make upper case":
            return "textformat.size.larger"
        case "convertir en minúsculas", "make lower case":
            return "textformat.size.smaller"
        case "poner mayúsculas iniciales", "capitalize":
            return "textformat"

        // Habla / Speech
        case "habla", "speech", "voz":
            return "waveform"
        case "iniciar locución", "start speaking":
            return "play.circle"
        case "detener locución", "stop speaking":
            return "stop.circle"

        // Dictado / Dictation & Emoji
        case "iniciar dictado…", "start dictation…", "iniciar dictado", "start dictation":
            return "mic"
        case "emoji y símbolos", "emoji & symbols":
            return "face.smiling"

        // AutoFill / Autorrelleno
        case "autorrelleno", "autorrellenar", "autofill":
            return "person.text.rectangle"
        case "contraseñas", "passwords", "contraseñas…", "passwords…":
            return "key"
        case "contactos", "contacts", "contacto…", "contact…":
            return "person.crop.circle"
        case "tarjeta de crédito…", "credit card…":
            return "creditcard"
        case "configuración de servicios…", "services settings…":
            return "gearshape"
        case "volver al tamaño anterior", "return to previous size":
            return "arrow.uturn.backward"
        case "organizar al frente":
            return "square.3.layers.3d.top.filled"
        case "apoyar proyecto (propina ko-fi)…", "support project (ko-fi tip)…":
            return "heart.circle"
        case "asistente de instalación inicial…", "setup wizard…":
            return "wand.and.stars"
        case "iniciar tour interactivo…", "start interactive tour…":
            return "map"
        case "reportar un error o sugerencia…", "report a bug or suggestion…":
            return "ladybug"

        // View / Visualización
        case "mostrar barra de pestañas", "show tab bar", "ocultar barra de pestañas", "hide tab bar":
            return "menubar.rectangle"
        case "mostrar todas las pestañas", "show all tabs":
            return "square.grid.2x2"
        case "mostrar barra de herramientas", "show toolbar", "ocultar barra de herramientas", "hide toolbar":
            return "hammer"
        case "personalizar barra de herramientas…", "customize toolbar…":
            return "slider.horizontal.3"
        case "mostrar barra lateral", "show sidebar", "ocultar barra lateral", "hide sidebar":
            return "sidebar.left"
        case "usar pantalla completa", "enter full screen", "entrar en pantalla completa", "salir de pantalla completa", "exit full screen":
            return "arrow.up.left.and.arrow.down.right"

        // Custom View options
        case "iconos en vista lista", "list view icons":
            return "app.badge.checkmark"
        case "básico", "basic":
            return "app"
        case "icono de app (app icon)", "app icon":
            return "app.badge.checkmark"
        case "miniatura (thumbnail)", "thumbnail":
            return "photo"
        case "tamaño de iconos (cuadrícula)", "icon size (grid)", "grid icon size":
            return "photo"
        case "pequeño", "small":
            return "circle.grid.2x2"
        case "mediano", "medium":
            return "square.grid.2x2"
        case "grande", "large":
            return "square.grid.3x3"
        case "extra grande", "extra large":
            return "square.grid.3x3.fill"
        case "abrir marcadores web en...", "open bookmarks in...", "open web bookmarks in...":
            return "arrow.up.right.square"
        case "navegador web por defecto del sistema", "system default web browser":
            return "safari"
        case "pestaña interna de macfileexplorer", "macfileexplorer tab":
            return "macwindow"
        case "carpetas en acceso rápido", "quick access folders":
            return "star"
        case "descargas", "downloads":
            return "arrow.down.circle"
        case "documentos", "documents":
            return "doc"
        case "escritorio", "desktop":
            return "desktopcomputer"
        case "aplicaciones", "applications":
            return "app.gift"
        case "música", "music":
            return "music.note"
        case "películas", "movies":
            return "film"
        case "imágenes", "pictures":
            return "photo"
        case "papelera", "trash":
            return "trash"
        case "añadir a slack", "add to slack", "compartir con slack", "share with slack":
            return "bubble.left.and.bubble.right.fill"
        case "mostrar «añadir a slack» (compartir con slack)", "show «add to slack» (share with slack)", "mostrar opción «añadir a slack»", "show «add to slack» option":
            return "bubble.left.and.bubble.right"
        case "invertir botones laterales del ratón (atrás/adelante)", "swap mouse side buttons (back/forward)":
            return "computermouse"
        case "recordar carpetas y pestañas abiertas al iniciar", "remember open folders & tabs on launch":
            return "clock.arrow.circlepath"
        case "mostrar icono en la barra de menús (tray icon)", "show icon in menu bar (tray icon)":
            return "menubar.rectangle"
        case "mostrar historial del portapapeles (maccy)", "show clipboard history (maccy)":
            return "doc.on.clipboard"
        case "mostrar barra de marcadores", "show bookmarks bar":
            return "bookmark"
        case "mostrar botón nuevo", "show new button":
            return "plus.circle"
        case "atrás", "back":
            return "chevron.backward"
        case "adelante", "forward":
            return "chevron.forward"
        case "subir un nivel", "enclosing folder":
            return "arrow.up"
        case "inicio", "home":
            return "house"

        // Window / Ventana
        case "minimizar", "minimize":
            return "minus.circle"
        case "minimizar todo", "minimize all":
            return "arrow.down.right.and.arrow.up.left"
        case "zoom":
            return "arrow.up.left.and.arrow.down.right"
        case "zoom all", "zoom todo", "zoom en todas":
            return "arrow.up.left.and.down.right.and.arrow.up.right.and.down.left"
        case "rellenar", "fill":
            return "rectangle.inset.filled"
        case "centrar", "center":
            return "scope"
        case "mover y redimensionar", "move & resize":
            return "arrow.up.and.down.and.arrow.left.and.right"
        case "mitad izquierda", "left half", "izquierda", "left":
            return "rectangle.leadinghalf.filled"
        case "mitad derecha", "right half", "derecha", "right":
            return "rectangle.trailinghalf.filled"
        case "mitad superior", "top half", "superior", "top":
            return "rectangle.tophalf.filled"
        case "mitad inferior", "bottom half", "inferior", "bottom":
            return "rectangle.bottomhalf.filled"
        case "superior izquierda", "top left":
            return "rectangle.split.2x2"
        case "superior derecha", "top right":
            return "rectangle.split.2x2"
        case "inferior izquierda", "bottom left":
            return "rectangle.split.2x2"
        case "inferior derecha", "bottom right":
            return "rectangle.split.2x2"
        case "mosaico en pantalla completa", "full screen tile":
            return "square.split.2x1"
        case "quitar ventana del conjunto", "remove window from set":
            return "minus.rectangle"
        case "cambiar entre ventanas", "cycle through windows":
            return "arrow.2.squarepath"
        case "mostrar pestaña anterior", "show previous tab":
            return "chevron.left"
        case "mostrar pestaña siguiente", "show next tab":
            return "chevron.right"
        case "mover pestaña a una ventana nueva", "move tab to new window":
            return "macwindow.badge.plus"
        case "fusionar todas las ventanas", "merge all windows":
            return "macwindow.on.rectangle"
        case "traer todo al frente", "bring all to front", "arrange in front":
            return "square.3.layers.3d.top.filled"

        // Help / Ayuda
        case "ayuda de macfileexplorer", "macfileexplorer help":
            return "questionmark.circle"
        case "guía del menú lateral…", "sidebar menu guide…":
            return "sidebar.left"
        case "guía de búsqueda y ocr…", "search & ocr guide…":
            return "magnifyingglass"
        case "atajos de teclado…", "keyboard shortcuts…":
            return "keyboard"
        case "configuraciones posibles…", "available settings…":
            return "slider.horizontal.3"
        case "historial de releases…", "release history…":
            return "sparkles"

        // Language / Idioma
        case "idioma", "language":
            return "globe"
        case "español":
            return "globe.americas.fill"
        case "english":
            return "globe.europe.africa.fill"

        // Taskbar / Barra de tareas
        case "barra de tareas", "taskbar", "activar barra de tareas", "enable taskbar", "gestión del dock de macos", "macos dock management":
            return "dock.rectangle"
        case "activar por defecto al iniciar macfileexplorer", "enable by default on launch":
            return "power.circle"
        case "abrir menú inicio", "open start menu":
            return "square.grid.2x2"
        case "configuración de la barra de tareas…", "taskbar settings…":
            return "slider.horizontal.3"
        case "asistente de permisos y configuración…", "setup & permissions assistant…":
            return "lock.shield"
        case "vista previa al pasar el cursor", "hover window previews":
            return "rectangle.on.rectangle.angled"
        case "agrupar ventanas por aplicación", "group windows by application":
            return "square.stack.3d.up"
        case "mostrar títulos de ventanas", "show window titles":
            return "textformat"
        case "redimensionar ventanas superpuestas", "auto-resize overlapping windows":
            return "arrow.up.left.and.arrow.down.right"
        case "monitores y espacios", "displays & spaces":
            return "display.2"
        case "tema y tamaño", "theme & size":
            return "paintbrush"
        case "ícono de la aplicación":
            return "app.badge.checkmark"
        case "elegir ícono con vista previa…", "choose icon with preview…":
            return "app.dashed"
        case "ícono del botón inicio", "start button icon":
            return "sparkles.square.filled.on.square"
        case "animación de notificaciones", "notification animation":
            return "bell.badge.fill"
        case "animación de vista previa", "hover preview animation":
            return "rectangle.on.rectangle.angled"
        case "emergencia: restaurar dock original de macos", "emergency: restore original macos dock":
            return "arrow.uturn.backward.circle"
        case "forzar dock de fábrica (abajo y visible)", "force factory macos dock (bottom & visible)":
            return "exclamationmark.shield"

        // AltTab
        case "alttab":
            return "rectangle.stack.fill"
        case "probar selector de ventanas ahora", "test window switcher now":
            return "play.rectangle"
        case "configuración de alttab…", "alttab settings…":
            return "slider.horizontal.3"
        case "estilo de visualización", "display style":
            return "rectangle.grid.2x2"
        case "vista previa a tamaño completo", "full-size window preview":
            return "macwindow.on.rectangle"
        case "mostrar buscador en el selector", "show search bar in switcher":
            return "magnifyingglass"
        case "etiquetas y controles", "badges & controls":
            return "tag"
        case "ajuste de tamaño automático", "automatic sizing":
            return "arrow.up.left.and.arrow.down.right"
        case "personalizar atajos y filtros…", "customize shortcuts & filters…":
            return "keyboard"

        // Notch
        case "notch", "activar notch (reproductor de música)", "enable notch (now playing)", "activar notch", "enable notch":
            return "waveform"
        case "reproducir / pausar", "play / pause":
            return "play.fill"
        case "siguiente canción", "next track":
            return "forward.fill"
        case "canción anterior", "previous track":
            return "backward.fill"
        case "expandir / contraer notch", "expand / collapse notch":
            return "chevron.down.circle"
        case "probar con canción demo", "preview with demo track":
            return "sparkles"
        case "detener canción demo", "stop demo track":
            return "stop.circle"
        case "mostrar letras sincronizadas", "show synced lyrics":
            return "quote.bubble"
        case "anunciar nuevas canciones", "announce new tracks":
            return "bell.badge"
        case "efecto de brillo del álbum", "ambient album glow":
            return "sun.max"
        case "ocultar en pantalla completa", "hide in full screen":
            return "rectangle.dashed"
        case "estilo de carátula", "artwork style":
            return "photo.circle"
        case "circular con anillo de progreso", "circle with progress ring", "circular con anillo", "circle with ring":
            return "record.circle"
        case "cuadrada redondeada", "rounded square":
            return "square.fill"
        case "pantallas", "displays", "todas las pantallas", "all displays":
            return "display.2"
        case "solo pantalla con notch", "notch display only":
            return "laptopcomputer"
        case "solo pantalla principal", "primary display only":
            return "display"
        case "configuración de notch…", "notch settings…":
            return "slider.horizontal.3"

        default:
            if lower.hasPrefix("automático del sistema") || lower.hasPrefix("system default") {
                return "gearshape.2"
            }
            if lower.hasPrefix("nueva ventana") || (lower.hasPrefix("new ") && lower.hasSuffix("window")) {
                return "macwindow.badge.plus"
            }
            if lower.contains("pestaña") || lower.contains("tab") {
                return "macwindow"
            }
            if lower.contains("ventana") || lower.contains("window") {
                return "macwindow"
            }
            return nil
        }
    }

    // MARK: - Traducciones de Columnas y Modos de Vista

    public func sortFieldTitle(_ field: FileItem.SortField) -> String {
        switch field {
        case .name:
            return text(es: "Nombre", en: "Name")
        case .modificationDate:
            return text(es: "Fecha de modificación", en: "Date modified")
        case .modificationDateMix:
            return text(es: "Fecha de modificación mix", en: "Date modified mix")
        case .kind:
            return text(es: "Tipo", en: "Type")
        case .size:
            return text(es: "Tamaño", en: "Size")
        }
    }

    public func viewModeTitle(_ mode: ExplorerViewMode) -> String {
        switch mode {
        case .details:
            return text(es: "Detalles", en: "Details")
        case .largeIcons:
            return text(es: "Iconos grandes", en: "Large icons")
        }
    }

    public func listIconDisplayModeTitle(_ mode: ListIconDisplayMode) -> String {
        switch mode {
        case .basic:
            return text(es: "Básico", en: "Basic")
        case .appIcon:
            return text(es: "Icono de app (App Icon)", en: "App Icon")
        case .thumbnail:
            return text(es: "Miniatura (Thumbnail)", en: "Thumbnail")
        }
    }

    // MARK: - Traducciones de Nodos del Panel Lateral

    public func sidebarNodeTitle(for node: NavigationNode) -> String {
        guard node.section == .quickAccess, !node.isCustomQuickAccessFavorite else {
            return node.title
        }
        let path = node.url.standardizedFileURL.path(percentEncoded: false)
        for folder in QuickAccessFolder.allCases {
            if let folderPath = folder.directoryURL?.path(percentEncoded: false), folderPath == path {
                return folder.localizedTitle(using: self)
            }
            if folder == .applications && (path == "/Applications" || path == "/Applications/" || node.title == "Aplicaciones") {
                return folder.localizedTitle(using: self)
            }
        }
        return node.title
    }

    public func localizedKindDescription(for item: FileItem) -> String {
        if item.isNavigableFolder {
            return text(es: "Carpeta de archivos", en: "File folder")
        }
        if item.isPackage && item.fileExtension == "app" {
            return text(es: "Aplicación", en: "Application")
        }
        let raw = item.kindDescription
        if raw == "Carpeta de archivos" || raw == "File folder" || raw == "Folder" {
            return text(es: "Carpeta de archivos", en: "File folder")
        }
        if raw == "Aplicación" || raw == "Application" {
            return text(es: "Aplicación", en: "Application")
        }
        if raw == "Archivo" || raw == "File" {
            return text(es: "Archivo", en: "File")
        }
        if raw.hasPrefix("Archivo ") {
            let ext = String(raw.dropFirst("Archivo ".count))
            return text(es: raw, en: "\(ext) File")
        }
        return raw
    }
}
