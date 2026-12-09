import AppKit
import Foundation
import Observation

/// Comportamiento al hacer clic en un enlace `mailto:` o dirección de correo (en PDFs, web o macOS).
public enum MailtoLinkBehavior: String, CaseIterable, Identifiable, Sendable {
    case systemDefault
    case doNothing
    case openInGmail

    public var id: String { rawValue }

    @MainActor
    public func localizedTitle(using loc: LocalizationManager = .shared) -> String {
        switch self {
        case .systemDefault:
            return loc.text(es: "Predeterminado de macOS (App Mail)", en: "macOS Default (Mail App)")
        case .doNothing:
            return loc.text(es: "No hacer nada (bloquear enlaces mailto:)", en: "Do Nothing (Block mailto: links)")
        case .openInGmail:
            return loc.text(es: "Abrir en Gmail", en: "Open in Gmail")
        }
    }
}

/// Dónde abrir Gmail al interceptar un enlace `mailto:`.
public enum MailtoOpenTarget: String, CaseIterable, Identifiable, Sendable {
    case googleChrome
    case macFileExplorerTab
    case defaultBrowser

    public var id: String { rawValue }

    @MainActor
    public func localizedTitle(using loc: LocalizationManager = .shared) -> String {
        switch self {
        case .googleChrome:
            return "Google Chrome"
        case .macFileExplorerTab:
            return loc.text(es: "Pestaña Gmail en MacFileExplorer", en: "Gmail Tab in MacFileExplorer")
        case .defaultBrowser:
            return loc.text(es: "Navegador predeterminado", en: "Default Browser")
        }
    }
}

/// Preferencias reactivas para interceptar enlaces `mailto:` desde `Archivo → Herramientas`.
@MainActor
@Observable
public final class MailtoPreferences {
    public static let shared = MailtoPreferences()

    private let defaults = UserDefaults.standard

    private enum Keys {
        static let behavior = "com.macfileexplorer.tools.mailto.behavior"
        static let gmailTarget = "com.macfileexplorer.tools.mailto.gmailTarget"
        static let selectedGoogleAccountID = "com.macfileexplorer.tools.mailto.selectedGoogleAccountID"
    }

    public var behavior: MailtoLinkBehavior {
        didSet {
            guard behavior != oldValue else { return }
            defaults.set(behavior.rawValue, forKey: Keys.behavior)
            MailtoLinkHandlerService.shared.syncSystemDefaultHandler()
        }
    }

    public var gmailTarget: MailtoOpenTarget {
        didSet {
            guard gmailTarget != oldValue else { return }
            defaults.set(gmailTarget.rawValue, forKey: Keys.gmailTarget)
        }
    }

    public var selectedGoogleAccountID: String {
        didSet {
            guard selectedGoogleAccountID != oldValue else { return }
            defaults.set(selectedGoogleAccountID, forKey: Keys.selectedGoogleAccountID)
        }
    }

    private init() {
        self.behavior = (defaults.string(forKey: Keys.behavior).flatMap(MailtoLinkBehavior.init(rawValue:))) ?? .systemDefault
        self.gmailTarget = (defaults.string(forKey: Keys.gmailTarget).flatMap(MailtoOpenTarget.init(rawValue:))) ?? .googleChrome
        self.selectedGoogleAccountID = defaults.string(forKey: Keys.selectedGoogleAccountID) ?? ""
    }
}

/// Servicio encargado de registrar `MacFileExplorer` como manejador de `mailto:` en macOS
/// para bloquear la apertura automática de Apple Mail o redirigir a Gmail.
@MainActor
@Observable
public final class MailtoLinkHandlerService {
    public static let shared = MailtoLinkHandlerService()

    public private(set) var isMacFileExplorerDefaultHandler: Bool = false
    public private(set) var lastStatusMessage: String?

    private init() {
        refreshDefaultHandlerStatus()
    }

    public func refreshDefaultHandlerStatus() {
        guard let testURL = URL(string: "mailto:test@example.com"),
              let appURL = NSWorkspace.shared.urlForApplication(toOpen: testURL),
              let bundle = Bundle(url: appURL) else {
            isMacFileExplorerDefaultHandler = false
            return
        }
        isMacFileExplorerDefaultHandler = (bundle.bundleIdentifier == Bundle.main.bundleIdentifier)
    }

    /// Sincroniza el manejador predeterminado de `mailto:` en macOS según la preferencia del usuario.
    public func syncSystemDefaultHandler() {
        let prefs = MailtoPreferences.shared
        switch prefs.behavior {
        case .doNothing, .openInGmail:
            setMacFileExplorerAsDefaultMailtoHandler()
        case .systemDefault:
            restoreAppleMailAsDefaultHandler()
        }
    }

    public func setMacFileExplorerAsDefaultMailtoHandler() {
        let bundleURL = Bundle.main.bundleURL
        NSWorkspace.shared.setDefaultApplication(at: bundleURL, toOpenURLsWithScheme: "mailto") { [weak self] error in
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.refreshDefaultHandlerStatus()
                if let error {
                    self.lastStatusMessage = error.localizedDescription
                } else {
                    self.lastStatusMessage = nil
                }
            }
        }
    }

    public func restoreAppleMailAsDefaultHandler() {
        guard let mailURL = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.mail") else {
            refreshDefaultHandlerStatus()
            return
        }
        NSWorkspace.shared.setDefaultApplication(at: mailURL, toOpenURLsWithScheme: "mailto") { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.refreshDefaultHandlerStatus()
            }
        }
    }

    /// Procesa un enlace `mailto:` entrante (desde macOS o desde un clic dentro de un PDF).
    /// Devuelve `true` si fue manejado por MacFileExplorer.
    @discardableResult
    public func handleIncomingMailtoURL(_ url: URL) -> Bool {
        guard url.scheme?.lowercased() == "mailto" else { return false }
        let prefs = MailtoPreferences.shared

        switch prefs.behavior {
        case .doNothing:
            return true
        case .openInGmail:
            openInGmail(mailtoURL: url)
            return true
        case .systemDefault:
            return false
        }
    }

    private func openInGmail(mailtoURL: URL) {
        let gmailURL = buildGmailComposeURL(from: mailtoURL)
        let prefs = MailtoPreferences.shared
        let accounts = GoogleAccountsManager.shared.accounts
        let preferredAccount = accounts.first { $0.id.uuidString == prefs.selectedGoogleAccountID }
            ?? accounts.first(where: { $0.isAuthenticated })
            ?? accounts.first

        let finalURL = GoogleDriveUploadService.urlWithAuthUser(gmailURL, email: preferredAccount?.email)

        switch prefs.gmailTarget {
        case .googleChrome:
            if let chromeURL = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.google.Chrome") {
                let cfg = NSWorkspace.OpenConfiguration()
                cfg.activates = true
                NSWorkspace.shared.open([finalURL], withApplicationAt: chromeURL, configuration: cfg, completionHandler: nil)
            } else {
                NSWorkspace.shared.open(finalURL)
            }
        case .macFileExplorerTab:
            if let account = preferredAccount {
                NSApplication.shared.activate(ignoringOtherApps: true)
                _ = GoogleAccountsManager.shared.openURLInAccountTab(finalURL, for: account.id, service: .gmail)
            } else {
                NSWorkspace.shared.open(finalURL)
            }
        case .defaultBrowser:
            NSWorkspace.shared.open(finalURL)
        }
    }

    private func buildGmailComposeURL(from mailtoURL: URL) -> URL {
        var comps = URLComponents(string: "https://mail.google.com/mail/")!
        var queryItems: [URLQueryItem] = [
            URLQueryItem(name: "view", value: "cm"),
            URLQueryItem(name: "fs", value: "1")
        ]

        if let parsed = URLComponents(url: mailtoURL, resolvingAgainstBaseURL: false) {
            let toAddress = parsed.path.trimmingCharacters(in: .whitespacesAndNewlines)
            if !toAddress.isEmpty {
                queryItems.append(URLQueryItem(name: "to", value: toAddress))
            }
            for item in parsed.queryItems ?? [] {
                switch item.name.lowercased() {
                case "subject":
                    if let val = item.value { queryItems.append(URLQueryItem(name: "su", value: val)) }
                case "body":
                    if let val = item.value { queryItems.append(URLQueryItem(name: "body", value: val)) }
                case "cc":
                    if let val = item.value { queryItems.append(URLQueryItem(name: "cc", value: val)) }
                case "bcc":
                    if let val = item.value { queryItems.append(URLQueryItem(name: "bcc", value: val)) }
                default:
                    break
                }
            }
        }

        comps.queryItems = queryItems
        return comps.url ?? URL(string: "https://mail.google.com/mail/u/0/#inbox?compose=new")!
    }
}
