import AppKit
import Foundation
import UniformTypeIdentifiers

/// Exporta e importa toda la configuración de MacFileExplorer en un único archivo `.mfeprofile` (#50).
@MainActor
public enum ProfileBackupService {

    public struct ProfileArchive: Codable {
        public let formatVersion: Int
        public let appVersion: String
        public let exportedAtISO: String
        public let hostName: String
        /// Plist XML codificado en Base64 para preservar 100% de los tipos (`Bool`, `Int`, `Double`, `Array`, `Data`, `Dictionary`).
        public let defaultsPlistBase64: String
        public let keyCount: Int
    }

    public static func exportProfileWithPanel() {
        let loc = LocalizationManager.shared
        let panel = NSSavePanel()
        panel.title = loc.text(es: "Exportar perfil de MacFileExplorer", en: "Export MacFileExplorer Profile")
        panel.nameFieldStringValue = "MacFileExplorer-Profile.mfeprofile"
        if let utType = UTType(filenameExtension: "mfeprofile") {
            panel.allowedContentTypes = [utType, .json]
        }
        panel.canCreateDirectories = true

        guard panel.runModal() == .OK, let destURL = panel.url else { return }
        do {
            let count = try exportProfile(to: destURL)
            let alert = NSAlert()
            alert.alertStyle = .informational
            alert.messageText = loc.text(es: "Perfil exportado", en: "Profile Exported")
            alert.informativeText = loc.text(
                es: "Se guardaron \(count) configuraciones en «\(destURL.lastPathComponent)».",
                en: "Saved \(count) settings to «\(destURL.lastPathComponent)»."
            )
            alert.runModal()
        } catch {
            presentError(error)
        }
    }

    public static func importProfileWithPanel() {
        let loc = LocalizationManager.shared
        let panel = NSOpenPanel()
        panel.title = loc.text(es: "Importar perfil de MacFileExplorer", en: "Import MacFileExplorer Profile")
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        if let utType = UTType(filenameExtension: "mfeprofile") {
            panel.allowedContentTypes = [utType, .json]
        }

        guard panel.runModal() == .OK, let sourceURL = panel.url else { return }
        do {
            let count = try importProfile(from: sourceURL)
            let alert = NSAlert()
            alert.alertStyle = .informational
            alert.messageText = loc.text(es: "Perfil importado", en: "Profile Imported")
            alert.informativeText = loc.text(
                es: "Se restauraron \(count) configuraciones. Reiniciá MacFileExplorer si querés aplicar todos los módulos al instante.",
                en: "Restored \(count) settings. Relaunch MacFileExplorer to ensure every module reloads with the new profile."
            )
            alert.addButton(withTitle: loc.text(es: "Reiniciar ahora", en: "Relaunch Now"))
            alert.addButton(withTitle: loc.text(es: "Más tarde", en: "Later"))
            if alert.runModal() == .alertFirstButtonReturn {
                relaunchApplication()
            }
        } catch {
            presentError(error)
        }
    }

    @discardableResult
    public static func exportProfile(to url: URL) throws -> Int {
        let domain = Bundle.main.bundleIdentifier ?? "com.macfileexplorer.app"
        let rawDict = UserDefaults.standard.persistentDomain(forName: domain) ?? [:]
        // Filtrar claves efímeras de sistema macOS (`NSWindow Frame`, `AppleLanguages`, etc.)
        let filtered = rawDict.filter { key, _ in
            !key.hasPrefix("NSWindow Frame") && !key.hasPrefix("NSTableView") && !key.hasPrefix("NSNavPanel")
        }
        let plistData = try PropertyListSerialization.data(fromPropertyList: filtered, format: .xml, options: 0)
        let archive = ProfileArchive(
            formatVersion: 1,
            appVersion: AppVersionInfo.currentVersion,
            exportedAtISO: ISO8601DateFormatter().string(from: Date()),
            hostName: ProcessInfo.processInfo.hostName,
            defaultsPlistBase64: plistData.base64EncodedString(),
            keyCount: filtered.count
        )
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try encoder.encode(archive)
        try data.write(to: url, options: .atomic)
        return filtered.count
    }

    @discardableResult
    public static func importProfile(from url: URL) throws -> Int {
        let data = try Data(contentsOf: url)
        let archive = try JSONDecoder().decode(ProfileArchive.self, from: data)
        guard let plistData = Data(base64Encoded: archive.defaultsPlistBase64) else {
            throw NSError(domain: "MacFileExplorer.Profile", code: 1, userInfo: [
                NSLocalizedDescriptionKey: LocalizationManager.shared.text(
                    es: "El archivo de perfil está dañado o no es válido.",
                    en: "The profile file is corrupted or invalid."
                )
            ])
        }
        let obj = try PropertyListSerialization.propertyList(from: plistData, options: [], format: nil)
        guard let importedDict = obj as? [String: Any] else {
            throw NSError(domain: "MacFileExplorer.Profile", code: 2, userInfo: [
                NSLocalizedDescriptionKey: LocalizationManager.shared.text(
                    es: "Formato de perfil no reconocido.",
                    en: "Unrecognized profile format."
                )
            ])
        }
        let domain = Bundle.main.bundleIdentifier ?? "com.macfileexplorer.app"
        var merged = UserDefaults.standard.persistentDomain(forName: domain) ?? [:]
        for (k, v) in importedDict {
            merged[k] = v
        }
        UserDefaults.standard.setPersistentDomain(merged, forName: domain)
        UserDefaults.standard.synchronize()
        return importedDict.count
    }

    private static func relaunchApplication() {
        let appURL = Bundle.main.bundleURL
        let config = NSWorkspace.OpenConfiguration()
        config.createsNewApplicationInstance = true
        NSWorkspace.shared.openApplication(at: appURL, configuration: config) { _, _ in
            Task { @MainActor in
                NSApp.terminate(nil)
            }
        }
    }

    private static func presentError(_ error: Error) {
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = LocalizationManager.shared.text(es: "Error de perfil", en: "Profile Error")
        alert.informativeText = error.localizedDescription
        alert.runModal()
    }
}
