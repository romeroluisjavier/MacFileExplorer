import AppKit
import Foundation
import SwiftUI

// MARK: - Presets de Estilo Visual de Barra de Menús (#18)

public enum MenuBarVisualStyle: String, CaseIterable, Identifiable, Sendable {
    case none
    case floatingCapsules
    case subtleGradient
    case bottomBorder

    public var id: String { rawValue }

    @MainActor
    public func localizedTitle(using loc: LocalizationManager = .shared) -> String {
        switch self {
        case .none: return loc.text(es: "Estándar de macOS", en: "Standard macOS")
        case .floatingCapsules: return loc.text(es: "Cápsulas flotantes", en: "Floating Capsules")
        case .subtleGradient: return loc.text(es: "Tinte / Degradado sutil", en: "Subtle Gradient Tint")
        case .bottomBorder: return loc.text(es: "Borde inferior + sombra", en: "Bottom Border + Shadow")
        }
    }
}

// MARK: - Presets de Espaciado entre Íconos (#19)

public enum MenuBarIconSpacingPreset: String, CaseIterable, Identifiable, Sendable {
    case systemDefault
    case compact
    case normal
    case comfortable

    public var id: String { rawValue }

    @MainActor
    public func localizedTitle(using loc: LocalizationManager = .shared) -> String {
        switch self {
        case .systemDefault: return loc.text(es: "Predeterminado macOS", en: "macOS Default")
        case .compact: return loc.text(es: "Compacto (más espacio)", en: "Compact (More Room)")
        case .normal: return loc.text(es: "Normal", en: "Normal")
        case .comfortable: return loc.text(es: "Cómodo (amplio)", en: "Comfortable (Wide)")
        }
    }

    public var spacingValue: Int? {
        switch self {
        case .systemDefault: return nil
        case .compact: return 2
        case .normal: return 10
        case .comfortable: return 22
        }
    }

    public var paddingValue: Int? {
        switch self {
        case .systemDefault: return nil
        case .compact: return 2
        case .normal: return 6
        case .comfortable: return 14
        }
    }
}

// MARK: - Temas Visuales Completos de la App (#23)

public enum AppVisualThemePreset: String, CaseIterable, Identifiable, Sendable {
    case system
    case micaWin11
    case liquidGlass
    case oledBlack
    case softPastel

    public var id: String { rawValue }

    @MainActor
    public func localizedTitle(using loc: LocalizationManager = .shared) -> String {
        switch self {
        case .system: return loc.text(es: "Sistema macOS", en: "macOS System")
        case .micaWin11: return loc.text(es: "Mica Windows 11", en: "Windows 11 Mica")
        case .liquidGlass: return loc.text(es: "Liquid Glass", en: "Liquid Glass")
        case .oledBlack: return loc.text(es: "OLED Negro Puro", en: "OLED Pure Black")
        case .softPastel: return loc.text(es: "Pastel Suave", en: "Soft Pastel")
        }
    }

    public var preferredColorScheme: ColorScheme? {
        switch self {
        case .system: return nil
        case .micaWin11: return nil
        case .liquidGlass: return nil
        case .oledBlack: return .dark
        case .softPastel: return .light
        }
    }
}

@MainActor
@Observable
public final class AppThemePreferences {
    public static let shared = AppThemePreferences()

    private let defaults = UserDefaults.standard
    private enum Keys {
        static let preset = "com.macfileexplorer.appTheme.preset"
        static let customAccentEnabled = "com.macfileexplorer.appTheme.customAccentEnabled"
        static let customAccentHex = "com.macfileexplorer.appTheme.customAccentHex"
    }

    public var preset: AppVisualThemePreset {
        didSet { defaults.set(preset.rawValue, forKey: Keys.preset) }
    }

    public var customAccentEnabled: Bool {
        didSet { defaults.set(customAccentEnabled, forKey: Keys.customAccentEnabled) }
    }

    public var customAccentHex: String {
        didSet { defaults.set(customAccentHex, forKey: Keys.customAccentHex) }
    }

    public var resolvedAccentColor: Color {
        if customAccentEnabled, let ns = OfficeColorCodec.nsColor(fromHex: customAccentHex) {
            return Color(nsColor: ns)
        }
        switch preset {
        case .system: return .accentColor
        case .micaWin11: return Color(red: 0.00, green: 0.47, blue: 0.84)
        case .liquidGlass: return Color(red: 0.16, green: 0.56, blue: 0.98)
        case .oledBlack: return Color(red: 0.28, green: 0.68, blue: 1.00)
        case .softPastel: return Color(red: 0.52, green: 0.42, blue: 0.86)
        }
    }

    public func backgroundTint(for scheme: ColorScheme) -> Color {
        switch preset {
        case .system: return .clear
        case .micaWin11:
            return scheme == .dark ? Color(red: 0.11, green: 0.13, blue: 0.17).opacity(0.55) : Color(red: 0.94, green: 0.96, blue: 0.99).opacity(0.65)
        case .liquidGlass:
            return scheme == .dark ? Color.cyan.opacity(0.06) : Color.blue.opacity(0.04)
        case .oledBlack:
            return Color.black
        case .softPastel:
            return Color(red: 0.98, green: 0.95, blue: 0.99)
        }
    }

    private init() {
        let raw = defaults.string(forKey: Keys.preset) ?? AppVisualThemePreset.system.rawValue
        self.preset = AppVisualThemePreset(rawValue: raw) ?? .system
        self.customAccentEnabled = defaults.bool(forKey: Keys.customAccentEnabled)
        self.customAccentHex = defaults.string(forKey: Keys.customAccentHex) ?? "0A84FF"
    }
}

// MARK: - Preferencias de Barra de Menús (#17–#20)

@MainActor
@Observable
public final class MenuBarPreferences {
    public static let shared = MenuBarPreferences()

    private let defaults = UserDefaults.standard
    private enum Keys {
        static let organizerEnabled = "com.macfileexplorer.menuBar.organizerEnabled"
        static let isCollapsed = "com.macfileexplorer.menuBar.isCollapsed"
        static let autoCollapseSeconds = "com.macfileexplorer.menuBar.autoCollapseSeconds"
        static let visualStyle = "com.macfileexplorer.menuBar.visualStyle"
        static let tintHex = "com.macfileexplorer.menuBar.tintHex"
        static let tintOpacity = "com.macfileexplorer.menuBar.tintOpacity"
        static let cornerRadius = "com.macfileexplorer.menuBar.cornerRadius"
        static let showShadow = "com.macfileexplorer.menuBar.showShadow"
        static let spacingPreset = "com.macfileexplorer.menuBar.spacingPreset"
        static let autoHideOnScreenShare = "com.macfileexplorer.menuBar.autoHideOnScreenShare"
        static let autoCompactOnBuiltIn = "com.macfileexplorer.menuBar.autoCompactOnBuiltIn"
    }

    public var isOrganizerEnabled: Bool {
        didSet {
            defaults.set(isOrganizerEnabled, forKey: Keys.organizerEnabled)
            MenuBarOrganizerManager.shared.syncState()
        }
    }

    public var isCollapsed: Bool {
        didSet { defaults.set(isCollapsed, forKey: Keys.isCollapsed) }
    }

    public var autoCollapseSeconds: Double {
        didSet { defaults.set(autoCollapseSeconds, forKey: Keys.autoCollapseSeconds) }
    }

    public var visualStyle: MenuBarVisualStyle {
        didSet { defaults.set(visualStyle.rawValue, forKey: Keys.visualStyle) }
    }

    public var tintHex: String {
        didSet { defaults.set(tintHex, forKey: Keys.tintHex) }
    }

    public var tintOpacity: Double {
        didSet { defaults.set(tintOpacity, forKey: Keys.tintOpacity) }
    }

    public var cornerRadius: Double {
        didSet { defaults.set(cornerRadius, forKey: Keys.cornerRadius) }
    }

    public var showShadow: Bool {
        didSet { defaults.set(showShadow, forKey: Keys.showShadow) }
    }

    public var spacingPreset: MenuBarIconSpacingPreset {
        didSet { defaults.set(spacingPreset.rawValue, forKey: Keys.spacingPreset) }
    }

    public var autoHideOnScreenShare: Bool {
        didSet { defaults.set(autoHideOnScreenShare, forKey: Keys.autoHideOnScreenShare) }
    }

    public var autoCompactOnBuiltIn: Bool {
        didSet { defaults.set(autoCompactOnBuiltIn, forKey: Keys.autoCompactOnBuiltIn) }
    }

    /// Cantidad máxima de íconos visibles por monitor (`0` = mostrar todos, `1...15` = colapsar secundarios dejando N visibles).
    public func perDisplayMaxVisibleIcons(for displayID: UInt32) -> Int {
        let key = "com.macfileexplorer.menuBar.displayMaxIcons.\(displayID)"
        guard defaults.object(forKey: key) != nil else { return 0 }
        return max(0, min(15, defaults.integer(forKey: key)))
    }

    public func setPerDisplayMaxVisibleIcons(_ count: Int, for displayID: UInt32) {
        let key = "com.macfileexplorer.menuBar.displayMaxIcons.\(displayID)"
        defaults.set(max(0, min(15, count)), forKey: key)
    }

    private init() {
        self.isOrganizerEnabled = defaults.bool(forKey: Keys.organizerEnabled)
        self.isCollapsed = defaults.bool(forKey: Keys.isCollapsed)
        if defaults.object(forKey: Keys.autoCollapseSeconds) != nil {
            self.autoCollapseSeconds = max(0, defaults.double(forKey: Keys.autoCollapseSeconds))
        } else {
            self.autoCollapseSeconds = 8.0
        }
        let rawStyle = defaults.string(forKey: Keys.visualStyle) ?? MenuBarVisualStyle.none.rawValue
        self.visualStyle = MenuBarVisualStyle(rawValue: rawStyle) ?? .none
        self.tintHex = defaults.string(forKey: Keys.tintHex) ?? "0A84FF"
        let op = defaults.object(forKey: Keys.tintOpacity) as? Double
        self.tintOpacity = op ?? 0.18
        let cr = defaults.object(forKey: Keys.cornerRadius) as? Double
        self.cornerRadius = cr ?? 12.0
        self.showShadow = defaults.object(forKey: Keys.showShadow) as? Bool ?? true
        let rawSpacing = defaults.string(forKey: Keys.spacingPreset) ?? MenuBarIconSpacingPreset.systemDefault.rawValue
        self.spacingPreset = MenuBarIconSpacingPreset(rawValue: rawSpacing) ?? .systemDefault
        self.autoHideOnScreenShare = defaults.bool(forKey: Keys.autoHideOnScreenShare)
        self.autoCompactOnBuiltIn = defaults.bool(forKey: Keys.autoCompactOnBuiltIn)
    }
}

// MARK: - Modo Privacidad / Presentación en 1 Clic (#24)

@MainActor
@Observable
public final class PrivacyPresentationManager {
    public static let shared = PrivacyPresentationManager()

    public private(set) var isPrivacyModeActive: Bool = false
    private var previousAnimationsPaused: Bool = false
    private var previousMenuBarCollapsed: Bool = false

    private init() {}

    public func toggle() {
        if isPrivacyModeActive {
            deactivate()
        } else {
            activate()
        }
    }

    public func activate() {
        guard !isPrivacyModeActive else { return }
        isPrivacyModeActive = true

        let animPrefs = DesktopAnimationsPreferences.shared
        previousAnimationsPaused = animPrefs.isPaused
        if animPrefs.isEnabled && !animPrefs.isPaused {
            animPrefs.isPaused = true
        }

        let menuPrefs = MenuBarPreferences.shared
        previousMenuBarCollapsed = menuPrefs.isCollapsed
        if menuPrefs.isOrganizerEnabled {
            menuPrefs.isCollapsed = true
            MenuBarOrganizerManager.shared.syncState()
        }

        ClipboardQuickPopupController.shared.closePopup(restorePreviousApp: false)
    }

    public func deactivate() {
        guard isPrivacyModeActive else { return }
        isPrivacyModeActive = false

        let animPrefs = DesktopAnimationsPreferences.shared
        if animPrefs.isEnabled {
            animPrefs.isPaused = previousAnimationsPaused
        }

        let menuPrefs = MenuBarPreferences.shared
        if menuPrefs.isOrganizerEnabled {
            menuPrefs.isCollapsed = previousMenuBarCollapsed
            MenuBarOrganizerManager.shared.syncState()
        }
    }
}
