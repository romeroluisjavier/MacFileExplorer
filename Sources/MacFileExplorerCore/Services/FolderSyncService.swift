import CryptoKit
import Foundation

public enum FolderDiffStatus: String, CaseIterable, Sendable {
    case onlyLeft
    case onlyRight
    case leftNewer
    case rightNewer
    case differentSameDate
    case identical
}

public struct FolderDiffEntry: Identifiable, Sendable {
    public let id: String
    public let relativePath: String
    public let isDirectory: Bool
    public let status: FolderDiffStatus
    public let leftURL: URL?
    public let rightURL: URL?
    public let leftSize: Int64?
    public let rightSize: Int64?
    public let leftDate: Date?
    public let rightDate: Date?
}

public enum FolderSyncDirection: Sendable {
    case leftToRightMirror
    case rightToLeftMirror
    case twoWayNewestWins
}

/// Servicio para comparar dos carpetas recursivamente y sincronizar diferencias con seguridad (#3).
public enum FolderSyncService {

    private struct ScannedEntry {
        let relativePath: String
        let url: URL
        let isDirectory: Bool
        let size: Int64
        let modifiedDate: Date?
    }

    public static func compare(
        leftRoot: URL,
        rightRoot: URL,
        verifyChecksums: Bool = false
    ) async throws -> [FolderDiffEntry] {
        await Task.detached(priority: .userInitiated) {
            let leftMap = scanDirectory(root: leftRoot)
            let rightMap = scanDirectory(root: rightRoot)
            let allPaths = Set(leftMap.keys).union(rightMap.keys).sorted()

            var results: [FolderDiffEntry] = []
            results.reserveCapacity(allPaths.count)

            for rel in allPaths {
                let l = leftMap[rel]
                let r = rightMap[rel]

                if let l, r == nil {
                    results.append(FolderDiffEntry(
                        id: rel, relativePath: rel, isDirectory: l.isDirectory,
                        status: .onlyLeft, leftURL: l.url, rightURL: nil,
                        leftSize: l.size, rightSize: nil, leftDate: l.modifiedDate, rightDate: nil
                    ))
                } else if let r, l == nil {
                    results.append(FolderDiffEntry(
                        id: rel, relativePath: rel, isDirectory: r.isDirectory,
                        status: .onlyRight, leftURL: nil, rightURL: r.url,
                        leftSize: nil, rightSize: r.size, leftDate: nil, rightDate: r.modifiedDate
                    ))
                } else if let l, let r {
                    if l.isDirectory && r.isDirectory {
                        results.append(FolderDiffEntry(
                            id: rel, relativePath: rel, isDirectory: true,
                            status: .identical, leftURL: l.url, rightURL: r.url,
                            leftSize: 0, rightSize: 0, leftDate: l.modifiedDate, rightDate: r.modifiedDate
                        ))
                        continue
                    }

                    let sameSize = l.size == r.size
                    let lTime = l.modifiedDate?.timeIntervalSince1970 ?? 0
                    let rTime = r.modifiedDate?.timeIntervalSince1970 ?? 0
                    let diffSec = lTime - rTime

                    let status: FolderDiffStatus
                    if sameSize && abs(diffSec) <= 2.0 {
                        if verifyChecksums && l.size <= 50 * 1024 * 1024 {
                            status = (sha256Hex(of: l.url) == sha256Hex(of: r.url)) ? .identical : .differentSameDate
                        } else {
                            status = .identical
                        }
                    } else if diffSec > 2.0 {
                        status = .leftNewer
                    } else if diffSec < -2.0 {
                        status = .rightNewer
                    } else {
                        status = .differentSameDate
                    }

                    results.append(FolderDiffEntry(
                        id: rel, relativePath: rel, isDirectory: l.isDirectory || r.isDirectory,
                        status: status, leftURL: l.url, rightURL: r.url,
                        leftSize: l.size, rightSize: r.size, leftDate: l.modifiedDate, rightDate: r.modifiedDate
                    ))
                }
            }
            return results
        }.value
    }

    public static func synchronize(
        entries: [FolderDiffEntry],
        leftRoot: URL,
        rightRoot: URL,
        direction: FolderSyncDirection,
        moveReplacedToTrash: Bool = true
    ) async throws -> Int {
        try await Task.detached(priority: .userInitiated) {
            let fm = FileManager.default
            var applied = 0

            // Ordenar directorios antes que archivos al copiar
            let sorted = entries.sorted { a, b in
                if a.isDirectory != b.isDirectory { return a.isDirectory && !b.isDirectory }
                return a.relativePath < b.relativePath
            }

            func copyItem(from src: URL, to dst: URL, isDirectory: Bool) throws {
                if isDirectory {
                    try fm.createDirectory(at: dst, withIntermediateDirectories: true)
                    return
                }
                try fm.createDirectory(at: dst.deletingLastPathComponent(), withIntermediateDirectories: true)
                if fm.fileExists(atPath: dst.path(percentEncoded: false)) {
                    if moveReplacedToTrash {
                        try fm.trashItem(at: dst, resultingItemURL: nil)
                    } else {
                        try fm.removeItem(at: dst)
                    }
                }
                try fm.copyItem(at: src, to: dst)
            }

            for entry in sorted where entry.status != .identical {
                let targetLeft = leftRoot.appendingPathComponent(entry.relativePath)
                let targetRight = rightRoot.appendingPathComponent(entry.relativePath)

                switch direction {
                case .leftToRightMirror:
                    if let src = entry.leftURL,
                       entry.status == .onlyLeft || entry.status == .leftNewer || entry.status == .rightNewer || entry.status == .differentSameDate {
                        try copyItem(from: src, to: targetRight, isDirectory: entry.isDirectory)
                        applied += 1
                    }
                case .rightToLeftMirror:
                    if let src = entry.rightURL,
                       entry.status == .onlyRight || entry.status == .rightNewer || entry.status == .leftNewer || entry.status == .differentSameDate {
                        try copyItem(from: src, to: targetLeft, isDirectory: entry.isDirectory)
                        applied += 1
                    }
                case .twoWayNewestWins:
                    switch entry.status {
                    case .onlyLeft, .leftNewer:
                        if let src = entry.leftURL {
                            try copyItem(from: src, to: targetRight, isDirectory: entry.isDirectory)
                            applied += 1
                        }
                    case .onlyRight, .rightNewer:
                        if let src = entry.rightURL {
                            try copyItem(from: src, to: targetLeft, isDirectory: entry.isDirectory)
                            applied += 1
                        }
                    case .differentSameDate, .identical:
                        break
                    }
                }
            }
            return applied
        }.value
    }

    private static func scanDirectory(root: URL) -> [String: ScannedEntry] {
        let fm = FileManager.default
        let keys: [URLResourceKey] = [.isDirectoryKey, .fileSizeKey, .contentModificationDateKey]
        guard let enumerator = fm.enumerator(
            at: root,
            includingPropertiesForKeys: keys,
            options: [.skipsHiddenFiles, .skipsPackageDescendants]
        ) else {
            return [:]
        }

        let basePath = root.standardizedFileURL.path(percentEncoded: false)
        var map: [String: ScannedEntry] = [:]

        for case let url as URL in enumerator {
            let fullPath = url.standardizedFileURL.path(percentEncoded: false)
            guard fullPath.hasPrefix(basePath) else { continue }
            var rel = String(fullPath.dropFirst(basePath.count))
            if rel.hasPrefix("/") { rel.removeFirst() }
            guard !rel.isEmpty else { continue }

            let vals = try? url.resourceValues(forKeys: Set(keys))
            let isDir = vals?.isDirectory ?? false
            let size = Int64(vals?.fileSize ?? 0)
            map[rel] = ScannedEntry(
                relativePath: rel,
                url: url,
                isDirectory: isDir,
                size: size,
                modifiedDate: vals?.contentModificationDate
            )
        }
        return map
    }

    private static func sha256Hex(of url: URL) -> String? {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? handle.close() }
        var hasher = SHA256()
        while autoreleasepool(invoking: {
            let chunk = (try? handle.read(upToCount: 256 * 1024)) ?? Data()
            if chunk.isEmpty { return false }
            hasher.update(data: chunk)
            return true
        }) {}
        let digest = hasher.finalize()
        return digest.map { String(format: "%02x", $0) }.joined()
    }
}
