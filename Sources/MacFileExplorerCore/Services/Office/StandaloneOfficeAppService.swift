import AppKit
import Foundation
import UniformTypeIdentifiers

// MARK: - Identidad y Lanzador de Aplicaciones Independientes (MacDocs / MacSheets / MacSlides)

public enum StandaloneOfficeAppKind: String, CaseIterable, Identifiable, Sendable {
    case macDocs
    case macSheets
    case macSlides

    public var id: String { rawValue }

    public var appName: String {
        switch self {
        case .macDocs: return "MacDocs"
        case .macSheets: return "MacSheets"
        case .macSlides: return "MacSlides"
        }
    }

    public var bundleIdentifier: String {
        switch self {
        case .macDocs: return "com.macfileexplorer.macdocs"
        case .macSheets: return "com.macfileexplorer.macsheets"
        case .macSlides: return "com.macfileexplorer.macslides"
        }
    }

    public var bundleFileName: String { "\(appName).app" }

    public var supportedExtensions: [String] {
        switch self {
        case .macDocs: return ["doc", "docx", "rtf", "odt"]
        case .macSheets: return ["xls", "xlsx", "ods", "csv", "tsv"]
        case .macSlides: return ["ppt", "pptx", "odp"]
        }
    }

    public var defaultNewFileExtension: String {
        switch self {
        case .macDocs: return "docx"
        case .macSheets: return "xlsx"
        case .macSlides: return "pptx"
        }
    }

    @MainActor
    public var untitledDefaultFileName: String {
        let loc = LocalizationManager.shared
        switch self {
        case .macDocs: return loc.text(es: "Documento sin título.docx", en: "Untitled Document.docx")
        case .macSheets: return loc.text(es: "Hoja de cálculo sin título.xlsx", en: "Untitled Spreadsheet.xlsx")
        case .macSlides: return loc.text(es: "Presentación sin título.pptx", en: "Untitled Presentation.pptx")
        }
    }

    public var googleWorkspaceIconKind: FileIconProvider.GoogleWorkspaceIconKind {
        switch self {
        case .macDocs: return .docs
        case .macSheets: return .sheets
        case .macSlides: return .slides
        }
    }

    @MainActor
    public var openInAppTitle: String {
        let loc = LocalizationManager.shared
        switch self {
        case .macDocs: return loc.text(es: "Abrir en MacDocs", en: "Open in MacDocs")
        case .macSheets: return loc.text(es: "Abrir en MacSheets", en: "Open in MacSheets")
        case .macSlides: return loc.text(es: "Abrir en MacSlides", en: "Open in MacSlides")
        }
    }

    @MainActor
    public var openInDriveTitle: String {
        let loc = LocalizationManager.shared
        switch self {
        case .macDocs: return loc.text(es: "Abrir en Google Docs", en: "Open in Google Docs")
        case .macSheets: return loc.text(es: "Abrir en Google Sheets", en: "Open in Google Sheets")
        case .macSlides: return loc.text(es: "Abrir en Google Slides", en: "Open in Google Slides")
        }
    }

    public static func kind(for url: URL) -> StandaloneOfficeAppKind? {
        kind(forExtension: url.pathExtension)
    }

    public static func kind(forExtension rawExt: String) -> StandaloneOfficeAppKind? {
        let ext = rawExt.lowercased()
        if Self.macDocs.supportedExtensions.contains(ext) { return .macDocs }
        if Self.macSheets.supportedExtensions.contains(ext) { return .macSheets }
        if Self.macSlides.supportedExtensions.contains(ext) { return .macSlides }
        return nil
    }
}

@MainActor
public enum StandaloneOfficeAppLauncher {
    /// Localiza el `.app` instalado (`/Applications`, junto a `MacFileExplorer.app`, en `Contents/Applications` o en el workspace).
    public static func installedAppURL(for kind: StandaloneOfficeAppKind) -> URL? {
        let fm = FileManager.default
        let bundleName = kind.bundleFileName
        var candidates: [URL] = []

        if let mainBundleURL = Bundle.main.bundleURL as URL? {
            let parentDir = mainBundleURL.deletingLastPathComponent()
            candidates.append(parentDir.appendingPathComponent(bundleName, isDirectory: true))
            candidates.append(mainBundleURL.appendingPathComponent("Contents/Applications/\(bundleName)", isDirectory: true))
        }
        candidates.append(URL(fileURLWithPath: "/Applications/\(bundleName)", isDirectory: true))
        candidates.append(fm.homeDirectoryForCurrentUser.appendingPathComponent("Applications/\(bundleName)", isDirectory: true))

        let cwd = URL(fileURLWithPath: fm.currentDirectoryPath, isDirectory: true)
        candidates.append(cwd.appendingPathComponent(bundleName, isDirectory: true))
        candidates.append(cwd.appendingPathComponent("dist/\(bundleName)", isDirectory: true))

        if let urlByID = NSWorkspace.shared.urlForApplication(withBundleIdentifier: kind.bundleIdentifier) {
            candidates.append(urlByID)
        }

        for candidate in candidates {
            if fm.fileExists(atPath: candidate.path(percentEncoded: false)) {
                return candidate
            }
        }
        return nil
    }

    public static func isAppInstalled(for url: URL) -> Bool {
        guard let kind = StandaloneOfficeAppKind.kind(for: url) else { return false }
        return installedAppURL(for: kind) != nil
    }

    /// Abre un archivo directamente en `MacDocs.app`, `MacSheets.app` o `MacSlides.app`.
    @discardableResult
    public static func openFile(_ fileURL: URL, completion: (@MainActor (Bool) -> Void)? = nil) -> Bool {
        guard let kind = StandaloneOfficeAppKind.kind(for: fileURL),
              let appURL = installedAppURL(for: kind) else {
            completion?(false)
            return false
        }

        let config = NSWorkspace.OpenConfiguration()
        config.activates = true
        config.createsNewApplicationInstance = false

        NSWorkspace.shared.open([fileURL], withApplicationAt: appURL, configuration: config) { _, error in
            Task { @MainActor in
                completion?(error == nil)
            }
        }
        return true
    }

    /// Abre la app independiente sin archivo (para crear un documento nuevo o abrir diálogo).
    @discardableResult
    public static func launchApp(_ kind: StandaloneOfficeAppKind) -> Bool {
        guard let appURL = installedAppURL(for: kind) else { return false }
        let config = NSWorkspace.OpenConfiguration()
        config.activates = true
        NSWorkspace.shared.openApplication(at: appURL, configuration: config) { _, _ in }
        return true
    }

    /// Registra `MacDocs`, `MacSheets` y `MacSlides` como aplicaciones predeterminadas de macOS para sus extensiones.
    public static func registerAllAsDefaultApplications() async -> (succeeded: Int, failed: Int) {
        var succeeded = 0
        var failed = 0
        for kind in StandaloneOfficeAppKind.allCases {
            guard let appURL = installedAppURL(for: kind) else {
                failed += kind.supportedExtensions.count
                continue
            }
            for ext in kind.supportedExtensions {
                guard let utType = UTType(filenameExtension: ext) else { continue }
                let ok = await setDefaultApp(appURL: appURL, for: utType)
                if ok { succeeded += 1 } else { failed += 1 }
            }
        }
        return (succeeded, failed)
    }

    private static func setDefaultApp(appURL: URL, for contentType: UTType) async -> Bool {
        do {
            try await NSWorkspace.shared.setDefaultApplication(at: appURL, toOpen: contentType)
            return true
        } catch {
            return false
        }
    }
}

/// `UserDefaults` compartido con `MacFileExplorer.app` (`com.macfileexplorer.app`) para que
/// `MacDocs`, `MacSheets` y `MacSlides` lean exactamente la misma configuración de Google Drive,
/// cuentas de Google y preferencias de Office que configuró el usuario en `MacFileExplorer`.
public enum SharedSuiteDefaults {
    public static let mainAppBundleID = "com.macfileexplorer.app"

    public static var isMainExplorerApp: Bool {
        Bundle.main.bundleIdentifier == mainAppBundleID
    }

    public static var shared: UserDefaults {
        if isMainExplorerApp {
            return .standard
        }
        return UserDefaults(suiteName: mainAppBundleID) ?? .standard
    }
}

/// Notificaciones internas compartidas entre la barra de menú de macOS, la barra estilo Google Workspace y el editor activo.
public extension Notification.Name {
    static let standaloneOfficeAction = Notification.Name("com.macfileexplorer.standaloneOfficeAction")
    static let externalSendToDriveRequest = Notification.Name("com.macfileexplorer.app.externalSendToDriveRequest")
    static let externalSendToDriveStatus = Notification.Name("com.macfileexplorer.app.externalSendToDriveStatus")
}

public enum StandaloneOfficeMenuAction: String, Sendable {
    case save
    case saveAs
    case undo
    case redo
    case find
    case printDoc
    case zoomIn
    case zoomOut
    case zoomReset
    case openInDrive
    case newDocument
    case openDocument
    case toggleBold
    case toggleItalic
    case toggleUnderline
    case toggleStrikethrough
    case clearFormatting
    case insertLink
    case insertCommentOrNote
    case insertChart
    case insertImage
    case insertRowOrSlide
    case insertColumn
    case toggleFilter
    case sortAscending
    case sortDescending
    case freezeRow
    case showStats
}
