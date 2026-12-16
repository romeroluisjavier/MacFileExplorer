import Foundation

public struct DiskUsageNode: Identifiable, Sendable {
    public let id: String
    public let url: URL
    public let name: String
    public let isDirectory: Bool
    public let sizeBytes: Int64
    public var children: [DiskUsageNode]

    public init(url: URL, name: String, isDirectory: Bool, sizeBytes: Int64, children: [DiskUsageNode] = []) {
        self.id = url.path(percentEncoded: false)
        self.url = url
        self.name = name
        self.isDirectory = isDirectory
        self.sizeBytes = sizeBytes
        self.children = children
    }
}

public struct DiskLargeFileItem: Identifiable, Sendable {
    public let id: String
    public let url: URL
    public let name: String
    public let sizeBytes: Int64
    public let lastAccessedDate: Date?
    public let modifiedDate: Date?
}

public struct SafeCacheCategory: Identifiable, Sendable {
    public let id: String
    public let titleES: String
    public let titleEN: String
    public let detailES: String
    public let detailEN: String
    public let targetURLs: [URL]
    public let totalBytes: Int64
}

public struct SmartTrashItem: Identifiable, Sendable {
    public let id: String
    public let url: URL
    public let name: String
    public let isDirectory: Bool
    public let sizeBytes: Int64
    public let modifiedDate: Date?
}

public struct DiskAnalysisReport: Sendable {
    public let rootNode: DiskUsageNode
    public let topLargestFiles: [DiskLargeFileItem]
    public let forgottenFiles: [DiskLargeFileItem]
    public let scannedItemCount: Int
}

/// Motor de análisis de disco tipo DaisyDisk (#11), Top 100 / Olvidados (#12), Limpiador de cachés (#13) y Papelera inteligente (#15).
public enum DiskAnalyzerService {

    public static func analyzeDirectory(
        at rootURL: URL,
        maxDepth: Int = 5,
        forgottenMinBytes: Int64 = 50 * 1024 * 1024,
        forgottenMonths: Int = 3
    ) async -> DiskAnalysisReport {
        await Task.detached(priority: .userInitiated) {
            var allFiles: [DiskLargeFileItem] = []
            var scannedCount = 0

            func scan(url: URL, depth: Int) -> DiskUsageNode {
                let fm = FileManager.default
                let keys: [URLResourceKey] = [
                    .isDirectoryKey,
                    .isSymbolicLinkKey,
                    .totalFileAllocatedSizeKey,
                    .fileSizeKey,
                    .contentAccessDateKey,
                    .contentModificationDateKey
                ]
                let vals = try? url.resourceValues(forKeys: Set(keys))
                if vals?.isSymbolicLink == true {
                    return DiskUsageNode(url: url, name: url.lastPathComponent, isDirectory: false, sizeBytes: 0)
                }
                let isDir = vals?.isDirectory ?? false
                scannedCount += 1

                if !isDir {
                    let sz = Int64(vals?.totalFileAllocatedSize ?? vals?.fileSize ?? 0)
                    let item = DiskLargeFileItem(
                        id: url.path(percentEncoded: false),
                        url: url,
                        name: url.lastPathComponent,
                        sizeBytes: sz,
                        lastAccessedDate: vals?.contentAccessDate ?? vals?.contentModificationDate,
                        modifiedDate: vals?.contentModificationDate
                    )
                    allFiles.append(item)
                    return DiskUsageNode(url: url, name: url.lastPathComponent, isDirectory: false, sizeBytes: sz)
                }

                guard let contents = try? fm.contentsOfDirectory(
                    at: url,
                    includingPropertiesForKeys: keys,
                    options: [.skipsPackageDescendants]
                ) else {
                    return DiskUsageNode(url: url, name: url.lastPathComponent, isDirectory: true, sizeBytes: 0)
                }

                var childNodes: [DiskUsageNode] = []
                var total: Int64 = 0

                if depth < maxDepth {
                    childNodes.reserveCapacity(contents.count)
                    for child in contents {
                        if Task.isCancelled { break }
                        let node = scan(url: child, depth: depth + 1)
                        total += node.sizeBytes
                        if node.sizeBytes > 0 {
                            childNodes.append(node)
                        }
                    }
                    childNodes.sort { $0.sizeBytes > $1.sizeBytes }
                } else {
                    // Sumar rápido más allá de maxDepth
                    if let en = fm.enumerator(at: url, includingPropertiesForKeys: [.totalFileAllocatedSizeKey, .fileSizeKey, .isDirectoryKey, .contentAccessDateKey, .contentModificationDateKey], options: [.skipsPackageDescendants]) {
                        for case let fURL as URL in en {
                            if Task.isCancelled { break }
                            let fv = try? fURL.resourceValues(forKeys: [.totalFileAllocatedSizeKey, .fileSizeKey, .isDirectoryKey, .contentAccessDateKey, .contentModificationDateKey])
                            if fv?.isDirectory != true {
                                let sz = Int64(fv?.totalFileAllocatedSize ?? fv?.fileSize ?? 0)
                                total += sz
                                scannedCount += 1
                                if sz >= 10 * 1024 * 1024 {
                                    allFiles.append(DiskLargeFileItem(
                                        id: fURL.path(percentEncoded: false),
                                        url: fURL,
                                        name: fURL.lastPathComponent,
                                        sizeBytes: sz,
                                        lastAccessedDate: fv?.contentAccessDate ?? fv?.contentModificationDate,
                                        modifiedDate: fv?.contentModificationDate
                                    ))
                                }
                            }
                        }
                    }
                }

                return DiskUsageNode(
                    url: url,
                    name: url.lastPathComponent.isEmpty ? url.path(percentEncoded: false) : url.lastPathComponent,
                    isDirectory: true,
                    sizeBytes: total,
                    children: childNodes
                )
            }

            let rootNode = scan(url: rootURL, depth: 0)
            let top100 = Array(allFiles.sorted { $0.sizeBytes > $1.sizeBytes }.prefix(100))

            let cutoff = Calendar.current.date(byAdding: .month, value: -forgottenMonths, to: Date()) ?? Date()
            let forgotten = Array(
                allFiles
                    .filter { item in
                        item.sizeBytes >= forgottenMinBytes &&
                        (item.lastAccessedDate ?? item.modifiedDate ?? Date()) < cutoff
                    }
                    .sorted { $0.sizeBytes > $1.sizeBytes }
                    .prefix(100)
            )

            return DiskAnalysisReport(
                rootNode: rootNode,
                topLargestFiles: top100,
                forgottenFiles: forgotten,
                scannedItemCount: scannedCount
            )
        }.value
    }

    public static func scanSafeCaches() async -> [SafeCacheCategory] {
        await Task.detached(priority: .userInitiated) {
            let fm = FileManager.default
            let home = fm.homeDirectoryForCurrentUser

            struct Spec {
                let id: String
                let es: String
                let en: String
                let dES: String
                let dEN: String
                let urls: [URL]
                let onlyExtensions: Set<String>?
            }

            let downloadsURL = home.appendingPathComponent("Downloads")
            let oldInstallers: [URL] = {
                guard let items = try? fm.contentsOfDirectory(at: downloadsURL, includingPropertiesForKeys: [.contentModificationDateKey], options: [.skipsHiddenFiles]) else { return [] }
                let cutoff = Date().addingTimeInterval(-7 * 86_400)
                return items.filter { u in
                    let ext = u.pathExtension.lowercased()
                    guard ext == "dmg" || ext == "pkg" else { return false }
                    let mod = (try? u.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? Date()
                    return mod < cutoff
                }
            }()

            let specs: [Spec] = [
                Spec(
                    id: "user_caches",
                    es: "Cachés de aplicaciones (~/Library/Caches)",
                    en: "Application Caches (~/Library/Caches)",
                    dES: "Archivos temporales que las apps regeneran solas si los necesitan.",
                    dEN: "Temporary files that apps safely regenerate whenever needed.",
                    urls: (try? fm.contentsOfDirectory(at: home.appendingPathComponent("Library/Caches"), includingPropertiesForKeys: nil, options: [.skipsHiddenFiles])) ?? [],
                    onlyExtensions: nil
                ),
                Spec(
                    id: "user_logs",
                    es: "Registros y logs antiguos (~/Library/Logs)",
                    en: "Old Diagnostic Logs (~/Library/Logs)",
                    dES: "Registros históricos de actividad de aplicaciones.",
                    dEN: "Historical application diagnostic log files.",
                    urls: (try? fm.contentsOfDirectory(at: home.appendingPathComponent("Library/Logs"), includingPropertiesForKeys: nil, options: [.skipsHiddenFiles])) ?? [],
                    onlyExtensions: nil
                ),
                Spec(
                    id: "old_installers",
                    es: "Instaladores viejos en Descargas (.dmg / .pkg > 7 días)",
                    en: "Old Installers in Downloads (.dmg / .pkg > 7d)",
                    dES: "Instaladores ya descargados hace más de una semana.",
                    dEN: "Installer images older than 7 days sitting in Downloads.",
                    urls: oldInstallers,
                    onlyExtensions: nil
                ),
                Spec(
                    id: "xcode_derived",
                    es: "Xcode DerivedData y Cachés de compilación",
                    en: "Xcode DerivedData & Build Caches",
                    dES: "Artefactos de compilación reutilizables de Xcode.",
                    dEN: "Rebuildable Xcode compilation artifacts.",
                    urls: [home.appendingPathComponent("Library/Developer/Xcode/DerivedData")].filter { fm.fileExists(atPath: $0.path(percentEncoded: false)) },
                    onlyExtensions: nil
                ),
                Spec(
                    id: "dev_pkg_caches",
                    es: "Cachés de paquetes (npm / Homebrew / pip)",
                    en: "Package Manager Caches (npm / Homebrew / pip)",
                    dES: "Paquetes descargados guardados localmente.",
                    dEN: "Locally cached package downloads.",
                    urls: [
                        home.appendingPathComponent(".npm/_cacache"),
                        home.appendingPathComponent("Library/Caches/Homebrew"),
                        home.appendingPathComponent("Library/Caches/pip")
                    ].filter { fm.fileExists(atPath: $0.path(percentEncoded: false)) },
                    onlyExtensions: nil
                )
            ]

            var categories: [SafeCacheCategory] = []
            for spec in specs {
                var total: Int64 = 0
                for u in spec.urls {
                    total += directoryOrFileSize(at: u)
                }
                if total > 0 {
                    categories.append(SafeCacheCategory(
                        id: spec.id,
                        titleES: spec.es,
                        titleEN: spec.en,
                        detailES: spec.dES,
                        detailEN: spec.dEN,
                        targetURLs: spec.urls,
                        totalBytes: total
                    ))
                }
            }
            return categories.sorted { $0.totalBytes > $1.totalBytes }
        }.value
    }

    public static func scanTrash() async -> [SmartTrashItem] {
        await Task.detached(priority: .userInitiated) {
            let fm = FileManager.default
            let trashURL = fm.homeDirectoryForCurrentUser.appendingPathComponent(".Trash")
            guard let items = try? fm.contentsOfDirectory(
                at: trashURL,
                includingPropertiesForKeys: [.isDirectoryKey, .contentModificationDateKey],
                options: [.skipsHiddenFiles]
            ) else {
                return []
            }
            var result: [SmartTrashItem] = []
            for url in items {
                let vals = try? url.resourceValues(forKeys: [.isDirectoryKey, .contentModificationDateKey])
                let isDir = vals?.isDirectory ?? false
                let sz = directoryOrFileSize(at: url)
                result.append(SmartTrashItem(
                    id: url.path(percentEncoded: false),
                    url: url,
                    name: url.lastPathComponent,
                    isDirectory: isDir,
                    sizeBytes: sz,
                    modifiedDate: vals?.contentModificationDate
                ))
            }
            return result.sorted { $0.sizeBytes > $1.sizeBytes }
        }.value
    }

    public static func directoryOrFileSize(at url: URL) -> Int64 {
        let fm = FileManager.default
        let vals = try? url.resourceValues(forKeys: [.isDirectoryKey, .totalFileAllocatedSizeKey, .fileSizeKey])
        if vals?.isDirectory != true {
            return Int64(vals?.totalFileAllocatedSize ?? vals?.fileSize ?? 0)
        }
        var total: Int64 = 0
        if let en = fm.enumerator(at: url, includingPropertiesForKeys: [.totalFileAllocatedSizeKey, .fileSizeKey, .isDirectoryKey], options: [.skipsPackageDescendants]) {
            for case let fURL as URL in en {
                let fv = try? fURL.resourceValues(forKeys: [.totalFileAllocatedSizeKey, .fileSizeKey, .isDirectoryKey])
                if fv?.isDirectory != true {
                    total += Int64(fv?.totalFileAllocatedSize ?? fv?.fileSize ?? 0)
                }
            }
        }
        return total
    }
}
