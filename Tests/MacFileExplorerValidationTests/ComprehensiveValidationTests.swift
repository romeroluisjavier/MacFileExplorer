import AppKit
import Foundation
import Testing
import UniformTypeIdentifiers
@testable import MacFileExplorer

@MainActor
@Suite(.serialized)
struct ComprehensiveValidationTests {

    private var repoRootURL: URL {
        // Tests/MacFileExplorerValidationTests/ComprehensiveValidationTests.swift -> repo root
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
    }

    private func makeSandbox() throws -> URL {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(
            "MFE_ComprehensiveValidation_\(UUID().uuidString)",
            isDirectory: true
        )
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    // MARK: - 1. Folder Navigation & Performance (5 tests)

    @Test("01. Large directory (550+ files) enumeration speed & completeness")
    func test01_LargeDirectoryEnumerationSpeedAndCompleteness() async throws {
        let sandboxRoot = try makeSandbox()
        defer { try? FileManager.default.removeItem(at: sandboxRoot) }

        let fm = FileManager.default
        let largeDir = sandboxRoot.appendingPathComponent("LargeDir", isDirectory: true)
        try fm.createDirectory(at: largeDir, withIntermediateDirectories: true)

        let fileCount = 550
        let folderCount = 5
        for i in 0..<fileCount {
            let fileURL = largeDir.appendingPathComponent(String(format: "item_%04d.txt", i))
            try Data("payload-\(i)".utf8).write(to: fileURL)
        }
        for i in 0..<folderCount {
            let subDir = largeDir.appendingPathComponent("Subfolder_\(i)", isDirectory: true)
            try fm.createDirectory(at: subDir, withIntermediateDirectories: true)
        }
        // Internal cache files must be filtered out automatically by FileSystemService.
        try Data("cache".utf8).write(
            to: largeDir.appendingPathComponent(DirectoryIndexCacheService.hiddenCacheFileName)
        )

        let start = CFAbsoluteTimeGetCurrent()
        let items = try await FileSystemService.shared.fetchDirectoryContents(at: largeDir)
        let elapsed = CFAbsoluteTimeGetCurrent() - start

        #expect(items.count == fileCount + folderCount)
        #expect(elapsed < 5.0, "Enumerating 555 items took unexpectedly long: \(elapsed)s")
        #expect(!items.contains { $0.name == DirectoryIndexCacheService.hiddenCacheFileName })

        let names = Set(items.map(\.name))
        #expect(names.contains("item_0000.txt"))
        #expect(names.contains("item_0549.txt"))
        #expect(names.contains("Subfolder_0"))
        #expect(names.contains("Subfolder_4"))
    }

    @Test("02. Folder cache hit/miss/invalidation & sorting stability")
    func test02_FolderCacheHitMissInvalidationAndSortingStability() async throws {
        let sandboxRoot = try makeSandbox()
        defer { try? FileManager.default.removeItem(at: sandboxRoot) }
        await DirectoryIndexCacheService.shared.clearAllCaches()

        let fm = FileManager.default
        let dir = sandboxRoot.appendingPathComponent("CacheSortDir", isDirectory: true)
        try fm.createDirectory(at: dir, withIntermediateDirectories: true)

        // Initial lookup must be a cache miss.
        #expect(DirectoryIndexCacheService.shared.synchronousMemorySnapshot(for: dir) == nil)

        let folderA = FileItem(
            url: dir.appendingPathComponent("AlphaFolder", isDirectory: true),
            name: "AlphaFolder",
            isDirectory: true,
            modificationDate: Date(timeIntervalSince1970: 1_700_000_200)
        )
        let fileSmall = FileItem(
            url: dir.appendingPathComponent("b_notes.txt"),
            name: "b_notes.txt",
            isDirectory: false,
            modificationDate: Date(timeIntervalSince1970: 1_700_000_100),
            size: 120,
            kindDescription: "Plain Text"
        )
        let fileLarge = FileItem(
            url: dir.appendingPathComponent("a_archive.pdf"),
            name: "a_archive.pdf",
            isDirectory: false,
            modificationDate: Date(timeIntervalSince1970: 1_700_000_300),
            size: 95_000,
            kindDescription: "PDF Document"
        )
        let rawItems = [fileSmall, fileLarge, folderA]

        // Verify deterministic sorting across name, date, size, and kind.
        let byNameAsc = FileItem.sort(rawItems, by: .name, ascending: true, foldersFirst: true)
        #expect(byNameAsc.map(\.name) == ["AlphaFolder", "a_archive.pdf", "b_notes.txt"])

        let byNameDesc = FileItem.sort(rawItems, by: .name, ascending: false, foldersFirst: true)
        #expect(byNameDesc.map(\.name) == ["AlphaFolder", "b_notes.txt", "a_archive.pdf"])

        let byDateDesc = FileItem.sort(rawItems, by: .modificationDate, ascending: false, foldersFirst: true)
        #expect(byDateDesc.map(\.name) == ["AlphaFolder", "a_archive.pdf", "b_notes.txt"])

        let bySizeAsc = FileItem.sort(rawItems, by: .size, ascending: true, foldersFirst: true)
        #expect(bySizeAsc.map(\.name) == ["AlphaFolder", "b_notes.txt", "a_archive.pdf"])

        let byKindAsc = FileItem.sort(rawItems, by: .kind, ascending: true, foldersFirst: true)
        #expect(byKindAsc.map(\.name) == ["AlphaFolder", "a_archive.pdf", "b_notes.txt"])

        // Store in synchronous memory cache and confirm hit + sortKey preservation.
        let sortKey = DirectorySortCacheKey(showHiddenFiles: false, sortField: .name, sortAscending: true)
        DirectoryIndexCacheService.shared.storeInSynchronousMemoryCache(
            rawItems,
            sortedItems: byNameAsc,
            sortKey: sortKey,
            for: dir
        )

        let hit = try #require(DirectoryIndexCacheService.shared.synchronousMemorySnapshot(for: dir))
        #expect(hit.items.count == 3)
        #expect(hit.sortedItems?.map(\.name) == ["AlphaFolder", "a_archive.pdf", "b_notes.txt"])
        #expect(hit.sortKey == sortKey)
        #expect(hit.isFolderTimestampFresh == true)

        // Invalidate caches and verify miss.
        await DirectoryIndexCacheService.shared.clearAllCaches()
        #expect(DirectoryIndexCacheService.shared.synchronousMemorySnapshot(for: dir) == nil)
    }

    @Test("03. Hidden files filtering & search query filtering")
    func test03_HiddenFilesFilteringAndSearchQueryFiltering() async throws {
        let sandboxRoot = try makeSandbox()
        defer { try? FileManager.default.removeItem(at: sandboxRoot) }

        let fm = FileManager.default
        let dir = sandboxRoot.appendingPathComponent("FilterDir", isDirectory: true)
        try fm.createDirectory(at: dir.appendingPathComponent("Projects", isDirectory: true), withIntermediateDirectories: true)
        try Data("SECRET=1".utf8).write(to: dir.appendingPathComponent(".env"))
        try Data("PDF".utf8).write(to: dir.appendingPathComponent("QuarterlyReport.pdf"))
        try Data("Notes".utf8).write(to: dir.appendingPathComponent("notes.txt"))

        let savedLastDir = PersistenceService.shared.loadLastDirectory()
        let savedShowHidden = PersistenceService.shared.loadShowHiddenFiles()
        let savedSort = PersistenceService.shared.loadSort()
        defer {
            PersistenceService.shared.saveLastDirectory(savedLastDir)
            PersistenceService.shared.saveShowHiddenFiles(savedShowHidden)
            PersistenceService.shared.saveSort(field: savedSort.field, ascending: savedSort.ascending)
        }

        await DirectoryIndexCacheService.shared.clearAllCaches()
        let vm = ExplorerViewModel(initialDirectoryURL: dir)
        vm.sortField = .name
        vm.sortAscending = true
        vm.showHiddenFiles = false
        vm.navigate(to: dir, recordHistory: false)

        // Wait for async directory load to complete
        let deadline = Date().addingTimeInterval(3.0)
        while Date() < deadline && (vm.isLoading || vm.allItems.count < 4) {
            try await Task.sleep(for: .milliseconds(15))
        }
        #expect(vm.allItems.count == 4)

        // Hidden files excluded when showHiddenFiles == false
        #expect(vm.displayedItems.map(\.name) == ["Projects", "notes.txt", "QuarterlyReport.pdf"])

        // Search query respects hidden file visibility
        vm.searchQuery = ".env"
        #expect(vm.displayedItems.isEmpty)

        // Hidden files included when showHiddenFiles == true
        vm.searchQuery = ""
        vm.showHiddenFiles = true
        #expect(vm.displayedItems.count == 4)
        #expect(vm.displayedItems.contains { $0.name == ".env" })

        // Case-insensitive search query on name
        vm.searchQuery = "quarterly"
        #expect(vm.displayedItems.map(\.name) == ["QuarterlyReport.pdf"])

        await DirectoryIndexCacheService.shared.clearAllCaches()
    }

    @Test("04. Rapid navigation history back/forward stack consistency")
    func test04_RapidNavigationHistoryBackForwardStackConsistency() async throws {
        let sandboxRoot = try makeSandbox()
        defer { try? FileManager.default.removeItem(at: sandboxRoot) }

        let fm = FileManager.default
        let dir1 = sandboxRoot.appendingPathComponent("Nav1", isDirectory: true)
        let dir2 = sandboxRoot.appendingPathComponent("Nav2", isDirectory: true)
        let dir3 = sandboxRoot.appendingPathComponent("Nav3", isDirectory: true)
        let dir4 = sandboxRoot.appendingPathComponent("Nav4", isDirectory: true)
        for dir in [dir1, dir2, dir3, dir4] {
            try fm.createDirectory(at: dir, withIntermediateDirectories: true)
        }

        let savedLastDir = PersistenceService.shared.loadLastDirectory()
        defer { PersistenceService.shared.saveLastDirectory(savedLastDir) }

        let vm = ExplorerViewModel(initialDirectoryURL: dir1)
        #expect(vm.currentDirectoryURL == dir1.standardizedFileURL)
        #expect(vm.backStack.isEmpty)
        #expect(vm.forwardStack.isEmpty)

        vm.navigate(to: dir2, recordHistory: true)
        vm.navigate(to: dir3, recordHistory: true)
        #expect(vm.currentDirectoryURL == dir3.standardizedFileURL)
        #expect(vm.backStack == [dir1.standardizedFileURL, dir2.standardizedFileURL])
        #expect(vm.forwardStack.isEmpty)

        // Rapid back navigation
        vm.goBack()
        #expect(vm.currentDirectoryURL == dir2.standardizedFileURL)
        #expect(vm.backStack == [dir1.standardizedFileURL])
        #expect(vm.forwardStack == [dir3.standardizedFileURL])

        vm.goBack()
        #expect(vm.currentDirectoryURL == dir1.standardizedFileURL)
        #expect(vm.backStack.isEmpty)
        #expect(vm.forwardStack == [dir3.standardizedFileURL, dir2.standardizedFileURL])

        // Rapid forward navigation
        vm.goForward()
        #expect(vm.currentDirectoryURL == dir2.standardizedFileURL)
        #expect(vm.backStack == [dir1.standardizedFileURL])
        #expect(vm.forwardStack == [dir3.standardizedFileURL])

        // Navigating to a fresh branch must clear forwardStack
        vm.navigate(to: dir4, recordHistory: true)
        #expect(vm.currentDirectoryURL == dir4.standardizedFileURL)
        #expect(vm.backStack == [dir1.standardizedFileURL, dir2.standardizedFileURL])
        #expect(vm.forwardStack.isEmpty)

        await DirectoryIndexCacheService.shared.clearAllCaches()
    }

    @Test("05. FileItem metadata & kind classification edge cases")
    func test05_FileItemMetadataAndKindClassificationEdgeCases() throws {
        let sandboxRoot = try makeSandbox()
        defer { try? FileManager.default.removeItem(at: sandboxRoot) }

        let fm = FileManager.default
        let dirURL = sandboxRoot.appendingPathComponent("EdgeFolder", isDirectory: true)
        try fm.createDirectory(at: dirURL, withIntermediateDirectories: true)

        let emptyFileURL = sandboxRoot.appendingPathComponent("empty.txt")
        try Data().write(to: emptyFileURL)

        let zipFileURL = sandboxRoot.appendingPathComponent("bundle.ZIP")
        try Data([0x50, 0x4B, 0x05, 0x06]).write(to: zipFileURL)

        let dotFileURL = sandboxRoot.appendingPathComponent(".hidden_config")
        try Data("key=value".utf8).write(to: dotFileURL)

        let symlinkURL = sandboxRoot.appendingPathComponent("link_to_empty.txt")
        try fm.createSymbolicLink(at: symlinkURL, withDestinationURL: emptyFileURL)

        let dirItem = try FileItem(url: dirURL)
        #expect(dirItem.isDirectory)
        #expect(dirItem.isNavigableFolder)
        #expect(dirItem.size == nil)
        #expect(dirItem.sortableSize == -1)
        #expect(dirItem.formattedSize == "")
        #expect(!dirItem.isZipArchive)

        let emptyItem = try FileItem(url: emptyFileURL)
        #expect(!emptyItem.isDirectory)
        #expect(emptyItem.size == 0)
        #expect(emptyItem.formattedSize == "0 KB")
        #expect(emptyItem.fileExtension == "txt")

        let zipItem = try FileItem(url: zipFileURL)
        #expect(zipItem.fileExtension == "zip")
        #expect(zipItem.isZipArchive)

        let dotItem = try FileItem(url: dotFileURL)
        #expect(dotItem.isHidden)

        let symlinkItem = try FileItem(url: symlinkURL)
        #expect(symlinkItem.isSymbolicLink)

        // Package bundle behaves as non-navigable item and preserves byte size
        let packageItem = FileItem(
            url: sandboxRoot.appendingPathComponent("Sample.app", isDirectory: true),
            name: "Sample.app",
            isDirectory: true,
            isPackage: true,
            size: 4096
        )
        #expect(!packageItem.isNavigableFolder)
        #expect(packageItem.size == 4096)
    }

    // MARK: - 2. First-Run Onboarding, Versioning & Release Notes (4 tests)

    @Test("06. Fresh install vs upgrade detection logic")
    func test06_FreshInstallVsUpgradeDetectionLogic() throws {
        let suiteName = "com.macfileexplorer.tests.onboarding.\(UUID().uuidString)"
        let isolatedDefaults = try #require(UserDefaults(suiteName: suiteName))
        defer { isolatedDefaults.removePersistentDomain(forName: suiteName) }

        // Comparator sanity checks
        #expect(AppVersionComparator.compare("v2.7.0", "2.7.0") == .orderedSame)
        #expect(AppVersionComparator.normalizedString(of: "v1.3") == "1.3.0")
        #expect(AppVersionComparator.isNewer("2.7.0", than: "2.6.9"))
        #expect(AppVersionComparator.isNewer("2.7.0", than: "2.7.0-beta.1"))
        #expect(!AppVersionComparator.isNewer("2.7.0", than: "2.7.0"))

        // 1. Fresh install -> showFirstInstallWizard
        let freshManager = AppOnboardingManager(
            defaults: isolatedDefaults,
            currentVersionProvider: { "2.7.0" },
            launchArgumentsProvider: { [] }
        )
        #expect(freshManager.evaluateLaunchAction(commitState: false) == .showFirstInstallWizard)

        // 2. Existing user upgrading from 2.5.0 -> 2.7.0
        isolatedDefaults.set(true, forKey: AppOnboardingManager.DefaultsKeys.hasCompletedOnboarding)
        isolatedDefaults.set("2.5.0", forKey: AppOnboardingManager.DefaultsKeys.lastLaunchedVersion)
        let upgradeManager = AppOnboardingManager(
            defaults: isolatedDefaults,
            currentVersionProvider: { "2.7.0" },
            launchArgumentsProvider: { [] }
        )
        #expect(
            upgradeManager.evaluateLaunchAction(commitState: true)
                == .showUpgradeNotes(previousVersion: "2.5.0", currentVersion: "2.7.0")
        )
        #expect(upgradeManager.lastLaunchedVersion == "2.7.0")

        // 3. Subsequent launch on same version -> .none
        let steadyManager = AppOnboardingManager(
            defaults: isolatedDefaults,
            currentVersionProvider: { "2.7.0" },
            launchArgumentsProvider: { [] }
        )
        #expect(steadyManager.evaluateLaunchAction(commitState: false) == .none)

        // 4. ReleaseNotesCatalog.sectionsNewer filters strictly newer releases
        let newerThan250 = ReleaseNotesCatalog.sectionsNewer(than: "2.5.0")
        #expect(!newerThan250.isEmpty)
        #expect(newerThan250.allSatisfy { AppVersionComparator.isNewer($0.semanticVersion, than: "2.5.0") })
        #expect(ReleaseNotesCatalog.sectionsNewer(than: "99.0.0").isEmpty)
    }

    @Test("07. Release notes catalog integrity & descending semantic versions")
    func test07_ReleaseNotesCatalogIntegrityAndDescendingSemanticVersions() throws {
        let sections = ReleaseNotesCatalog.sections
        #expect(!sections.isEmpty)

        var seenSectionIDs = Set<String>()
        var seenItemIDs = Set<String>()
        var previousVersion: SemanticVersion?

        for section in sections {
            #expect(seenSectionIDs.insert(section.id).inserted, "Duplicate section ID: \(section.id)")
            #expect(!section.versionLabelES.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            #expect(!section.versionLabelEN.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            #expect(!section.dateLabelES.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            #expect(!section.dateLabelEN.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            #expect(!section.items.isEmpty)

            let parsedVersion = try #require(
                SemanticVersion(string: section.semanticVersion),
                "Invalid semantic version: \(section.semanticVersion)"
            )
            if let prev = previousVersion {
                #expect(
                    prev >= parsedVersion,
                    "Sections must be descending: \(prev.canonicalString) before \(parsedVersion.canonicalString)"
                )
            }
            previousVersion = parsedVersion

            for item in section.items {
                #expect(seenItemIDs.insert(item.id).inserted, "Duplicate item ID: \(item.id)")
                #expect(!item.icon.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                #expect(!item.titleES.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                #expect(!item.titleEN.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                #expect(!item.summaryES.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                #expect(!item.summaryEN.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
    }

    @Test("08. Startup defaults snapshot & wizard trigger conditions")
    func test08_StartupDefaultsSnapshotAndWizardTriggerConditions() throws {
        let suiteName = "com.macfileexplorer.tests.snapshot.\(UUID().uuidString)"
        let isolatedDefaults = try #require(UserDefaults(suiteName: suiteName))
        defer { isolatedDefaults.removePersistentDomain(forName: suiteName) }

        // Snapshot taken on clean defaults must remain false even if a legacy key is written later during boot.
        let freshManager = AppOnboardingManager(
            defaults: isolatedDefaults,
            currentVersionProvider: { "2.7.0" },
            launchArgumentsProvider: { [] }
        )
        freshManager.captureStartupDefaultsSnapshot()
        isolatedDefaults.set("es", forKey: "com.macfileexplorer.languagePreference")
        #expect(!freshManager.hasLegacyInstallationSignals())
        #expect(freshManager.evaluateLaunchAction(commitState: false) == .showFirstInstallWizard)

        // When a legacy key exists BEFORE snapshot, manager detects upgrade migration rather than fresh install.
        let legacyManager = AppOnboardingManager(
            defaults: isolatedDefaults,
            currentVersionProvider: { "2.7.0" },
            launchArgumentsProvider: { [] }
        )
        legacyManager.captureStartupDefaultsSnapshot()
        #expect(legacyManager.hasLegacyInstallationSignals())
        let legacyAction = legacyManager.evaluateLaunchAction(commitState: false)
        if case let .showUpgradeNotes(_, current) = legacyAction {
            #expect(current == "2.7.0")
        } else {
            Issue.record("Expected legacy user without lastLaunchedVersion to trigger .showUpgradeNotes, got \(legacyAction)")
        }

        // Explicit launch arguments override normal flow deterministically.
        let wizardArgManager = AppOnboardingManager(
            defaults: isolatedDefaults,
            currentVersionProvider: { "2.7.0" },
            launchArgumentsProvider: { ["--wizard"] }
        )
        #expect(wizardArgManager.evaluateLaunchAction(commitState: false) == .showFirstInstallWizard)

        let previewStepManager = AppOnboardingManager(
            defaults: isolatedDefaults,
            currentVersionProvider: { "2.7.0" },
            launchArgumentsProvider: { ["--preview-wizard=notch"] }
        )
        #expect(previewStepManager.evaluateLaunchAction(commitState: false) == .showPreviewWizard(step: .notch))

        let previewTourManager = AppOnboardingManager(
            defaults: isolatedDefaults,
            currentVersionProvider: { "2.7.0" },
            launchArgumentsProvider: { ["--preview-tour"] }
        )
        #expect(previewTourManager.evaluateLaunchAction(commitState: false) == .startPreviewTour)

        let previewUpgradeManager = AppOnboardingManager(
            defaults: isolatedDefaults,
            currentVersionProvider: { "2.7.0" },
            launchArgumentsProvider: { ["--preview-upgrade=2.5.1"] }
        )
        #expect(
            previewUpgradeManager.evaluateLaunchAction(commitState: false)
                == .showUpgradeNotes(previousVersion: "2.5.1", currentVersion: "2.7.0")
        )
    }

    @Test("09. Update checker release notes sanitization & display formatting")
    func test09_UpdateCheckerReleaseNotesSanitizationAndFormatting() {
        let rawMarkdown = """
        ### Novedades de la versión 2.7.0
        ---
        - **Asistente de instalación** con [guía interactiva](https://example.com/guide)
        * Columna `Fecha` en el historial del portapapeles
        https://raw.githubusercontent.com/romeroluisjavier/MacFileExplorer/main/releases/test.dmg
        ## Instalación
        xattr -dr com.apple.quarantine /Applications/MacFileExplorer.app
        SHA-256: abcdef123456
        Sitio web y demos: https://example.com
        """

        let cleaned = GitHubUpdateParser.sanitizeReleaseNotesForDisplay(rawMarkdown)
        let lines = cleaned.components(separatedBy: .newlines)

        #expect(lines.count == 3)
        #expect(lines[0] == "Novedades de la versión 2.7.0")
        #expect(lines[1] == "• Asistente de instalación con guía interactiva")
        #expect(lines[2] == "• Columna Fecha en el historial del portapapeles")
        #expect(!cleaned.contains("**"))
        #expect(!cleaned.contains("###"))
        #expect(!cleaned.contains("https://"))
        #expect(!cleaned.contains("xattr"))
        #expect(!cleaned.contains("SHA-256"))

        let swiftSnippet = """
        ReleaseNoteSection(
            id: "v2.7.0",
            items: [
                ReleaseNoteItem(titleES: "Primera novedad", titleEN: "First Feature"),
                ReleaseNoteItem(titleES: "Segunda novedad", titleEN: "Second Feature")
            ]
        )
        ReleaseNoteSection(
            id: "v2.6.0",
            items: [
                ReleaseNoteItem(titleES: "Vieja", titleEN: "Old")
            ]
        )
        """
        #expect(
            GitHubUpdateParser.extractLatestSectionTitles(fromReleaseNotesSwift: swiftSnippet, isSpanish: true)
                == "• Primera novedad\n• Segunda novedad"
        )
        #expect(
            GitHubUpdateParser.extractLatestSectionTitles(fromReleaseNotesSwift: swiftSnippet, isSpanish: false)
                == "• First Feature\n• Second Feature"
        )
    }

    // MARK: - 3. Clipboard History (Date Column & Sorting) (4 tests)

    @Test("10. Clipboard entry deduplication & copyCount increment")
    func test10_ClipboardEntryDeduplicationAndCopyCountIncrement() throws {
        let sandboxRoot = try makeSandbox()
        defer { try? FileManager.default.removeItem(at: sandboxRoot) }

        let prefs = ClipboardHistoryPreferences.shared
        let savedEnabled = prefs.isEnabled
        prefs.isEnabled = true
        defer { prefs.isEnabled = savedEnabled }

        let storageDir = sandboxRoot.appendingPathComponent("ClipboardDedup", isDirectory: true)
        let manager = ClipboardHistoryManager(storageDirectoryURL: storageDir, startMonitoringImmediately: false)

        let t1 = Date(timeIntervalSince1970: 1_750_000_100)
        let t2 = Date(timeIntervalSince1970: 1_750_000_200)
        let t3 = Date(timeIntervalSince1970: 1_750_000_300)

        let first = try #require(manager.recordText("Hello MacFileExplorer", sourceAppName: "Notes", now: t1))
        let second = try #require(
            manager.recordText("https://github.com/romeroluisjavier/MacFileExplorer", sourceAppName: "Safari", now: t2)
        )
        let bumped = try #require(manager.recordText("Hello MacFileExplorer", sourceAppName: "Terminal", now: t3))

        #expect(second.kind == .link)
        #expect(manager.items.count == 2)
        #expect(bumped.id == first.id)
        #expect(bumped.copyCount == 2)
        #expect(bumped.lastCopiedAt == t3)
    }

    @Test("11. Clipboard date column compact labels & time formatting")
    func test11_ClipboardDateColumnCompactLabelsAndTimeFormatting() throws {
        let loc = LocalizationManager.shared
        let savedPref = loc.preference
        defer { loc.preference = savedPref }

        let now = Date()
        let yesterday = try #require(Calendar.current.date(byAdding: .day, value: -1, to: now))
        let priorYear = try #require(Calendar.current.date(byAdding: .year, value: -1, to: now))

        let todayEntry = ClipboardHistoryEntry(kind: .text, contentHash: "h1", textContent: "Today", lastCopiedAt: now)
        let yesterdayEntry = ClipboardHistoryEntry(kind: .text, contentHash: "h2", textContent: "Yesterday", lastCopiedAt: yesterday)
        let olderEntry = ClipboardHistoryEntry(kind: .text, contentHash: "h3", textContent: "Older", lastCopiedAt: priorYear)

        loc.preference = .spanish
        #expect(todayEntry.compactDateDayLabel(using: loc) == "Hoy")
        #expect(yesterdayEntry.compactDateDayLabel(using: loc) == "Ayer")

        loc.preference = .english
        #expect(todayEntry.compactDateDayLabel(using: loc) == "Today")
        #expect(yesterdayEntry.compactDateDayLabel(using: loc) == "Yesterday")

        let olderLabel = olderEntry.compactDateDayLabel(using: loc)
        #expect(!olderLabel.isEmpty)
        #expect(olderLabel != "Today")
        #expect(olderLabel != "Yesterday")

        #expect(!todayEntry.compactTimeLabel.isEmpty)
        #expect(todayEntry.compactTimeLabel == now.formatted(date: .omitted, time: .shortened))
    }

    @Test("12. Clipboard sorting by Date, Name, Kind, Size, SourceApp, CopyCount")
    func test12_ClipboardSortingByAllFieldsAscendingAndDescending() throws {
        let sandboxRoot = try makeSandbox()
        defer { try? FileManager.default.removeItem(at: sandboxRoot) }

        let prefs = ClipboardHistoryPreferences.shared
        let savedEnabled = prefs.isEnabled
        let savedSortField = prefs.sortField
        let savedSortAscending = prefs.sortAscending
        let savedKeepPinned = prefs.keepPinnedOnTop
        defer {
            prefs.isEnabled = savedEnabled
            prefs.sortField = savedSortField
            prefs.sortAscending = savedSortAscending
            prefs.keepPinnedOnTop = savedKeepPinned
        }

        prefs.isEnabled = true
        prefs.keepPinnedOnTop = false

        let storageDir = sandboxRoot.appendingPathComponent("ClipboardSort", isDirectory: true)
        let manager = ClipboardHistoryManager(storageDirectoryURL: storageDir, startMonitoringImmediately: false)

        let t1 = Date(timeIntervalSince1970: 1_750_001_000)
        let t2 = Date(timeIntervalSince1970: 1_750_002_000)
        let t3 = Date(timeIntervalSince1970: 1_750_003_000)
        let t4 = Date(timeIntervalSince1970: 1_750_004_000)

        let alpha = try #require(manager.recordText("Alpha short", sourceAppName: "Xcode", now: t1))
        let zeta = try #require(manager.recordText("Zeta much longer payload string for size test", sourceAppName: "Chrome", now: t2))
        let link = try #require(manager.recordText("https://example.org", sourceAppName: nil, now: t3))
        // Bump alpha so copyCount == 3 (highest) and lastCopiedAt == t4 (newest)
        _ = manager.recordText("Alpha short", sourceAppName: "Xcode", now: t4)
        _ = manager.recordText("Alpha short", sourceAppName: "Xcode", now: t4)

        // Date
        prefs.sortField = .date
        prefs.sortAscending = false
        #expect(manager.filteredItems.map(\.id) == [alpha.id, link.id, zeta.id])
        prefs.sortAscending = true
        #expect(manager.filteredItems.map(\.id) == [zeta.id, link.id, alpha.id])

        // Name
        prefs.sortField = .name
        prefs.sortAscending = true
        #expect(manager.filteredItems.map(\.id) == [alpha.id, link.id, zeta.id])
        prefs.sortAscending = false
        #expect(manager.filteredItems.map(\.id) == [zeta.id, link.id, alpha.id])

        // Kind (.text sortRank 0 < .link sortRank 1)
        prefs.sortField = .kind
        prefs.sortAscending = true
        #expect(manager.filteredItems.last?.id == link.id)
        prefs.sortAscending = false
        #expect(manager.filteredItems.first?.id == link.id)

        // Size (alpha: 11 bytes, link: 19 bytes, zeta: 45 bytes)
        prefs.sortField = .size
        prefs.sortAscending = true
        #expect(manager.filteredItems.map(\.id) == [alpha.id, link.id, zeta.id])
        prefs.sortAscending = false
        #expect(manager.filteredItems.map(\.id) == [zeta.id, link.id, alpha.id])

        // SourceApp (empty/nil always stays at the end regardless of direction)
        prefs.sortField = .sourceApp
        prefs.sortAscending = true
        #expect(manager.filteredItems.map(\.id) == [zeta.id, alpha.id, link.id])
        prefs.sortAscending = false
        #expect(manager.filteredItems.map(\.id) == [alpha.id, zeta.id, link.id])

        // CopyCount (alpha has 3, others have 1)
        prefs.sortField = .copyCount
        prefs.sortAscending = false
        #expect(manager.filteredItems.first?.id == alpha.id)
        prefs.sortAscending = true
        #expect(manager.filteredItems.last?.id == alpha.id)

        // toggleSort switches to defaultAscending and flips on second call
        manager.toggleSort(by: .name)
        #expect(prefs.sortField == .name)
        #expect(prefs.sortAscending == true)
        manager.toggleSort(by: .name)
        #expect(prefs.sortAscending == false)
    }

    @Test("13. Clipboard pinned items stay on top when keepPinnedOnTop enabled vs disabled")
    func test13_ClipboardPinnedItemsStayOnTopWhenKeepPinnedEnabledVsDisabled() throws {
        let sandboxRoot = try makeSandbox()
        defer { try? FileManager.default.removeItem(at: sandboxRoot) }

        let prefs = ClipboardHistoryPreferences.shared
        let savedEnabled = prefs.isEnabled
        let savedSortField = prefs.sortField
        let savedSortAscending = prefs.sortAscending
        let savedKeepPinned = prefs.keepPinnedOnTop
        defer {
            prefs.isEnabled = savedEnabled
            prefs.sortField = savedSortField
            prefs.sortAscending = savedSortAscending
            prefs.keepPinnedOnTop = savedKeepPinned
        }

        prefs.isEnabled = true
        prefs.sortField = .date
        prefs.sortAscending = false

        let storageDir = sandboxRoot.appendingPathComponent("ClipboardPin", isDirectory: true)
        let manager = ClipboardHistoryManager(storageDirectoryURL: storageDir, startMonitoringImmediately: false)

        let oldest = try #require(manager.recordText("Oldest pinned item", now: Date(timeIntervalSince1970: 1_750_010_000)))
        let middle = try #require(manager.recordText("Middle item", now: Date(timeIntervalSince1970: 1_750_020_000)))
        let newest = try #require(manager.recordText("Newest item", now: Date(timeIntervalSince1970: 1_750_030_000)))

        manager.togglePin(oldest.id)
        #expect(manager.pinnedCount == 1)

        // keepPinnedOnTop = true -> pinned oldest item is placed first
        prefs.keepPinnedOnTop = true
        #expect(manager.filteredItems.map(\.id) == [oldest.id, newest.id, middle.id])

        // keepPinnedOnTop = false -> strict date descending order
        prefs.keepPinnedOnTop = false
        #expect(manager.filteredItems.map(\.id) == [newest.id, middle.id, oldest.id])
    }

    // MARK: - 4. Notch, Calendar & Music Decoy (4 tests)

    @Test("14. NotchCalendarEvent meeting URL extraction & countdown/time formatting")
    func test14_NotchCalendarEventMeetingURLExtractionAndCountdownFormatting() {
        let loc = LocalizationManager.shared
        let savedPref = loc.preference
        defer { loc.preference = savedPref }

        // Meeting URL extraction for Google Meet, Zoom, and Teams
        let meetURL = NotchCalendarEvent.extractMeetingURL(from: [nil, "Join here: https://meet.google.com/abc-defg-hij today"])
        #expect(meetURL?.absoluteString == "https://meet.google.com/abc-defg-hij")

        let zoomURL = NotchCalendarEvent.extractMeetingURL(from: ["Room: https://us02web.zoom.us/j/1234567890?pwd=abc"])
        #expect(zoomURL?.absoluteString == "https://us02web.zoom.us/j/1234567890?pwd=abc")

        let teamsURL = NotchCalendarEvent.extractMeetingURL(from: ["https://teams.microsoft.com/l/meetup-join/19%3ameeting_xyz"])
        #expect(teamsURL?.absoluteString == "https://teams.microsoft.com/l/meetup-join/19%3ameeting_xyz")

        #expect(NotchCalendarEvent.extractMeetingURL(from: [nil, "", "Coffee catchup in room 3B"]) == nil)

        // Countdown & time formatting
        let baseNow = Date(timeIntervalSince1970: 1_760_000_000)

        let allDay = NotchCalendarEvent(
            id: "allday", title: "Holiday", startDate: baseNow, endDate: baseNow.addingTimeInterval(86_400),
            isAllDay: true, isGoogleCalendar: true, calendarName: "Personal"
        )
        let liveNow = NotchCalendarEvent(
            id: "live", title: "Standup", startDate: baseNow.addingTimeInterval(-300), endDate: baseNow.addingTimeInterval(1500),
            isAllDay: false, isGoogleCalendar: true, calendarName: "Work", meetingURL: meetURL
        )
        let in15m = NotchCalendarEvent(
            id: "15m", title: "Sync", startDate: baseNow.addingTimeInterval(15 * 60), endDate: baseNow.addingTimeInterval(45 * 60),
            isAllDay: false, isGoogleCalendar: true, calendarName: "Work"
        )
        let in90m = NotchCalendarEvent(
            id: "90m", title: "Review", startDate: baseNow.addingTimeInterval(90 * 60), endDate: baseNow.addingTimeInterval(120 * 60),
            isAllDay: false, isGoogleCalendar: true, calendarName: "Work"
        )

        #expect(liveNow.hasMeetingLink)
        #expect(allDay.formattedTimeRange == "—")
        #expect(allDay.formattedStartTime == "—")
        #expect(in15m.formattedTimeRange.contains("–"))

        loc.preference = .english
        #expect(allDay.countdownLabel(from: baseNow, using: loc) == "All day")
        #expect(liveNow.countdownLabel(from: baseNow, using: loc) == "Live now")
        #expect(in15m.countdownLabel(from: baseNow, using: loc) == "In 15m")
        #expect(in90m.countdownLabel(from: baseNow, using: loc) == "In 1h 30m")

        loc.preference = .spanish
        #expect(allDay.countdownLabel(from: baseNow, using: loc) == "Todo el día")
        #expect(liveNow.countdownLabel(from: baseNow, using: loc) == "En curso")
        #expect(in15m.countdownLabel(from: baseNow, using: loc) == "En 15 min")
        #expect(in90m.countdownLabel(from: baseNow, using: loc) == "En 1h 30m")
    }

    @Test("15. Notch calendar preferences persistence & defaults")
    func test15_NotchCalendarPreferencesPersistenceAndDefaults() throws {
        let suiteName = "com.macfileexplorer.tests.notchcal.\(UUID().uuidString)"
        let isolatedDefaults = try #require(UserDefaults(suiteName: suiteName))
        defer { isolatedDefaults.removePersistentDomain(forName: suiteName) }

        let prefs = NotchPreferences(defaults: isolatedDefaults)

        // Verify defaults
        #expect(prefs.calendarEnabled)
        #expect(prefs.calendarSource == .googleCalendar)
        #expect(prefs.calendarRangeMode == .daily)
        #expect(prefs.calendarDisplayFormat == .googleAgenda)
        #expect(prefs.calendarIconStyle == .microCircle)
        #expect(prefs.calendarIconPosition == .rightBeforeControls)
        #expect(prefs.calendarIconSize == .medium)
        #expect(prefs.calendarIconShowEventBadge)
        #expect(!prefs.calendarIconShowDayNumber)
        #expect(prefs.calendarUseNativeEventColors)

        // Mutate the 5 calendar icon/color preferences & range/format
        prefs.calendarIconStyle = .pillWithNextEvent
        prefs.calendarIconPosition = .leftNextToMusic
        prefs.calendarIconSize = .large
        prefs.calendarIconShowEventBadge = false
        prefs.calendarIconShowDayNumber = true
        prefs.calendarUseNativeEventColors = false
        prefs.calendarRangeMode = .weekly
        prefs.calendarDisplayFormat = .googleTimeline

        // Reload from the same isolated UserDefaults to verify persistence
        let reloaded = NotchPreferences(defaults: isolatedDefaults)
        #expect(reloaded.calendarIconStyle == .pillWithNextEvent)
        #expect(reloaded.calendarIconPosition == .leftNextToMusic)
        #expect(reloaded.calendarIconSize == .large)
        #expect(!reloaded.calendarIconShowEventBadge)
        #expect(reloaded.calendarIconShowDayNumber)
        #expect(!reloaded.calendarUseNativeEventColors)
        #expect(reloaded.calendarRangeMode == .weekly)
        #expect(reloaded.calendarDisplayFormat == .googleTimeline)
    }

    @Test("16. NotchMediaService stored hasActiveTrack & isPlaying stability")
    func test16_NotchMediaServiceStoredHasActiveTrackAndIsPlayingStability() throws {
        let service = NotchMediaService.shared
        defer { service.stopDemoPreview() }

        service.stopDemoPreview()
        #expect(!service.isDemoMode)

        service.startDemoPreview()
        #expect(service.isDemoMode)
        #expect(service.currentTrack != nil)
        #expect(service.hasActiveTrack)
        #expect(service.isPlaying)

        // Seeking updates elapsedTime without flipping hasActiveTrack or isPlaying
        service.seek(to: 42)
        #expect(service.hasActiveTrack)
        #expect(service.isPlaying)
        let elapsed = try #require(service.currentTrack?.elapsedTime)
        #expect(abs(elapsed - 42) < 0.5)

        // Toggling play/pause flips only isPlaying while keeping hasActiveTrack stable
        service.togglePlayPause()
        #expect(service.hasActiveTrack)
        #expect(!service.isPlaying)

        service.togglePlayPause()
        #expect(service.hasActiveTrack)
        #expect(service.isPlaying)

        // Stopping demo preview cleanly resets both stored flags
        service.stopDemoPreview()
        #expect(!service.isDemoMode)
        #expect(service.currentTrack == nil)
        #expect(!service.hasActiveTrack)
        #expect(!service.isPlaying)
    }

    @Test("17. NotchPreferences resetDefaults restores calendar & notch defaults")
    func test17_NotchPreferencesResetDefaultsRestoresCalendarAndNotchDefaults() throws {
        let suiteName = "com.macfileexplorer.tests.notchreset.\(UUID().uuidString)"
        let isolatedDefaults = try #require(UserDefaults(suiteName: suiteName))
        defer { isolatedDefaults.removePersistentDomain(forName: suiteName) }

        let prefs = NotchPreferences(defaults: isolatedDefaults)

        // Mutate Notch & Calendar settings (avoiding system-daemon side effects)
        prefs.pillSize = .spacious
        prefs.artworkStyle = .roundedSquare
        prefs.animationStyle = .bouncySpring
        prefs.animationSpeed = 1.75
        prefs.backgroundOpacity = 0.78
        prefs.ambientGlowIntensity = 0.90
        prefs.showAlbumArtwork = false
        prefs.calendarRangeMode = .weekly
        prefs.calendarDisplayFormat = .compactList
        prefs.calendarOpenTarget = .defaultBrowser
        prefs.calendarAlertLeadMinutes = 15
        prefs.calendarAlertSound = .hero
        prefs.calendarIconStyle = .dateBadgeTile
        prefs.calendarIconPosition = .center
        prefs.calendarIconSize = .small
        prefs.calendarIconShowEventBadge = false
        prefs.calendarIconShowDayNumber = true
        prefs.calendarUseNativeEventColors = false

        prefs.resetDefaults()

        #expect(prefs.pillSize == .normal)
        #expect(prefs.artworkStyle == .circleWithRing)
        #expect(prefs.animationStyle == .smoothFluid)
        #expect(abs(prefs.animationSpeed - NotchPreferences.defaultAnimationSpeed) < 0.001)
        #expect(abs(prefs.backgroundOpacity - NotchPreferences.defaultBackgroundOpacity) < 0.001)
        #expect(abs(prefs.ambientGlowIntensity - NotchPreferences.defaultAmbientGlowIntensity) < 0.001)
        #expect(prefs.showAlbumArtwork)
        #expect(prefs.calendarEnabled)
        #expect(prefs.calendarSource == .googleCalendar)
        #expect(prefs.calendarRangeMode == .daily)
        #expect(prefs.calendarDisplayFormat == .googleAgenda)
        #expect(prefs.calendarOpenTarget == .googleChrome)
        #expect(prefs.calendarAlertLeadMinutes == 5)
        #expect(prefs.calendarAlertSound == .glass)
        #expect(prefs.calendarIconStyle == .microCircle)
        #expect(prefs.calendarIconPosition == .rightBeforeControls)
        #expect(prefs.calendarIconSize == .medium)
        #expect(prefs.calendarIconShowEventBadge)
        #expect(!prefs.calendarIconShowDayNumber)
        #expect(prefs.calendarUseNativeEventColors)
    }

    // MARK: - 5. Installer & Packaging Integrity (3 tests)

    @Test("18. Installer & packaging scripts pass bash -n and contain required steps")
    func test18_InstallerAndPackagingScriptsSyntaxAndRequiredSteps() throws {
        let packageScript = repoRootURL.appendingPathComponent("package_release.sh")
        let installerScript = repoRootURL.appendingPathComponent("Config/Installer/Instalar MacFileExplorer.command")

        #expect(FileManager.default.fileExists(atPath: packageScript.path(percentEncoded: false)))
        #expect(FileManager.default.fileExists(atPath: installerScript.path(percentEncoded: false)))

        for script in [packageScript, installerScript] {
            let bashCheck = Process()
            bashCheck.executableURL = URL(fileURLWithPath: "/bin/bash")
            bashCheck.arguments = ["-n", script.path(percentEncoded: false)]
            try bashCheck.run()
            bashCheck.waitUntilExit()
            #expect(bashCheck.terminationStatus == 0, "bash -n failed for \(script.lastPathComponent)")
        }

        let packageText = try String(contentsOf: packageScript, encoding: .utf8)
        #expect(packageText.contains("MacFileExplorerMusicDecoy.app"))
        #expect(packageText.contains("xattr -cr"))
        #expect(packageText.contains("codesign --force --sign - --identifier \"com.apple.Music\""))
        #expect(packageText.contains("codesign --force --sign - --identifier \"com.macfileexplorer.app\""))
        #expect(packageText.contains("codesign --verify --deep --strict"))
        #expect(packageText.contains("Instalar MacFileExplorer.command"))
        #expect(packageText.contains("hdiutil verify"))

        let installerText = try String(contentsOf: installerScript, encoding: .utf8)
        #expect(installerText.contains("ditto"))
        #expect(installerText.contains("xattr -dr com.apple.quarantine"))
        #expect(installerText.contains("--wizard"))
    }

    @Test("19. Config/Info.plist and Config/MusicDecoy/Info.plist are valid XML with required keys")
    func test19_InfoPlistsAreValidXMLWithRequiredKeys() throws {
        let mainPlistURL = repoRootURL.appendingPathComponent("Config/Info.plist")
        let decoyPlistURL = repoRootURL.appendingPathComponent("Config/MusicDecoy/Info.plist")

        let mainData = try Data(contentsOf: mainPlistURL)
        let mainObj = try PropertyListSerialization.propertyList(from: mainData, options: [], format: nil)
        let mainDict = try #require(mainObj as? [String: Any])

        #expect(mainDict["CFBundleIdentifier"] as? String == "com.macfileexplorer.app")
        #expect(mainDict["CFBundleExecutable"] as? String == "MacFileExplorer")
        #expect(mainDict["LSMinimumSystemVersion"] as? String == "14.0")
        let shortVersion = try #require(mainDict["CFBundleShortVersionString"] as? String)
        #expect(SemanticVersion(string: shortVersion) != nil)
        #expect(!(mainDict["NSCalendarsUsageDescription"] as? String ?? "").isEmpty)
        #expect(!(mainDict["NSCalendarsFullAccessUsageDescription"] as? String ?? "").isEmpty)
        #expect(!(mainDict["NSAudioCaptureUsageDescription"] as? String ?? "").isEmpty)

        let decoyData = try Data(contentsOf: decoyPlistURL)
        let decoyObj = try PropertyListSerialization.propertyList(from: decoyData, options: [], format: nil)
        let decoyDict = try #require(decoyObj as? [String: Any])

        #expect(decoyDict["CFBundleIdentifier"] as? String == "com.apple.Music")
        #expect(decoyDict["CFBundleExecutable"] as? String == "MacFileExplorerMusicDecoy")
        #expect(decoyDict["LSBackgroundOnly"] as? Bool == true)
        #expect(decoyDict["NSAppleScriptEnabled"] as? Bool == true)
        #expect(decoyDict["OSAScriptingDefinition"] as? String == "MusicDecoy.sdef")
    }

    @Test("20. Sources/ obeys zero @State property wrapper rule")
    func test20_SourcesObeyZeroAtStatePropertyWrapperRule() throws {
        let sourcesURL = repoRootURL.appendingPathComponent("Sources", isDirectory: true)
        let enumerator = try #require(
            FileManager.default.enumerator(
                at: sourcesURL,
                includingPropertiesForKeys: [.isRegularFileKey],
                options: [.skipsHiddenFiles]
            )
        )
        let regex = try NSRegularExpression(pattern: #"@State\b"#)

        var swiftFileCount = 0
        var violations: [String] = []

        while let url = enumerator.nextObject() as? URL {
            guard url.pathExtension == "swift" else { continue }
            swiftFileCount += 1
            let content = try String(contentsOf: url, encoding: .utf8)
            let lines = content.components(separatedBy: .newlines)
            for (idx, line) in lines.enumerated() {
                let range = NSRange(line.startIndex..<line.endIndex, in: line)
                if regex.firstMatch(in: line, range: range) != nil {
                    violations.append("\(url.lastPathComponent):\(idx + 1): \(line.trimmingCharacters(in: .whitespaces))")
                }
            }
        }

        #expect(swiftFileCount > 0, "Expected to scan Swift files under Sources/")
        #expect(
            violations.isEmpty,
            "Found forbidden @State usage in Sources/ (must use @ViewState): \(violations.joined(separator: "; "))"
        )
    }

    // MARK: - 6. GitHub Issues #1 & #2 Regression Validation (2 Tests)

    @Test("21. Issue #2: mailto: URL scheme in Info.plist & MailtoLinkHandlerService blocking/routing")
    @MainActor
    func test21_MailtoLinkHandlingAndInfoPlistRegistration() throws {
        // 1. Verify Config/Info.plist registers the `mailto` URL scheme
        let mainPlistURL = repoRootURL.appendingPathComponent("Config/Info.plist")
        let data = try Data(contentsOf: mainPlistURL)
        let dict = try #require(PropertyListSerialization.propertyList(from: data, options: [], format: nil) as? [String: Any])
        let urlTypes = try #require(dict["CFBundleURLTypes"] as? [[String: Any]])
        let hasMailtoScheme = urlTypes.contains { entry in
            (entry["CFBundleURLSchemes"] as? [String])?.contains("mailto") == true
        }
        #expect(hasMailtoScheme, "Config/Info.plist must register mailto in CFBundleURLTypes")

        // 2. Snapshot & restore MailtoPreferences around test
        let prefs = MailtoPreferences.shared
        let savedBehavior = prefs.behavior
        let savedTarget = prefs.gmailTarget
        defer {
            UserDefaults.standard.set(savedBehavior.rawValue, forKey: "com.macfileexplorer.tools.mailto.behavior")
            UserDefaults.standard.set(savedTarget.rawValue, forKey: "com.macfileexplorer.tools.mailto.gmailTarget")
        }

        let sampleMailto = try #require(URL(string: "mailto:hello@example.com?subject=Test&body=Hola"))
        let sampleHTTP = try #require(URL(string: "https://example.com"))

        // `.doNothing` must intercept and return true without opening Apple Mail
        prefs.behavior = .doNothing
        #expect(MailtoLinkHandlerService.shared.handleIncomingMailtoURL(sampleMailto) == true)
        #expect(MailtoLinkHandlerService.shared.handleIncomingMailtoURL(sampleHTTP) == false)

        // `.systemDefault` must return false (defer to system)
        prefs.behavior = .systemDefault
        #expect(MailtoLinkHandlerService.shared.handleIncomingMailtoURL(sampleMailto) == false)
    }

    @Test("22. Issues #1 & #2: InternalErrorLogger skips disk logging under tests and sanitizes paths")
    func test22_InternalErrorLoggerTestIsolationAndSanitization() {
        #expect(InternalErrorLogger.isRunningUnderTests == true)

        let raw = "The path '/var/folders/nx/kw9yrpgn7rj76w4ldlc21mhh0000gn/T/MFE_Test_123' for /Users/alice/Desktop/secret.pdf from alice@example.com"
        let sanitized = InternalErrorLogger.sanitizeForPublicReport(raw)
        #expect(!sanitized.contains("/var/folders/nx/"))
        #expect(!sanitized.contains("/Users/alice"))
        #expect(!sanitized.contains("alice@example.com"))
        #expect(sanitized.contains("<redacted-email>"))
    }

    @Test("23. Notch external display appearance: Simulated Top Notch vs Floating Pill geometry & metrics")
    @MainActor
    func test23_NotchExternalDisplayStyleGeometryAndMetrics() {
        let externalGeo = NotchDisplayGeometry(
            displayID: "ext-1",
            localizedName: "External 27\" Display",
            screenFrame: CGRect(x: 0, y: 0, width: 2560, height: 1440),
            visibleFrame: CGRect(x: 0, y: 0, width: 2560, height: 1415),
            hasHardwareNotch: false,
            physicalNotchWidth: 0,
            physicalNotchHeight: 0,
            menuBarHeight: 25
        )

        let prefs = NotchPreferences.shared
        let savedStyle = prefs.externalDisplayStyle
        let savedSize = prefs.pillSize
        defer {
            prefs.externalDisplayStyle = savedStyle
            prefs.pillSize = savedSize
        }

        prefs.pillSize = .normal

        // 1. Simulated Notch mode: flush top bezel shape (topFlareRadius > 0), matches menu bar height when collapsed
        prefs.externalDisplayStyle = .simulatedNotch
        #expect(externalGeo.isBuiltIn == false)
        #expect(externalGeo.usesFloatingIsland(using: prefs) == false)
        #expect(externalGeo.isSimulatedNotch(using: prefs) == true)
        #expect(NotchDisplayMode.allCases.contains(.secondaryDisplayOnly))

        let simCollapsed = NotchSilhouetteMetrics.compute(
            phase: .collapsed,
            geometry: externalGeo,
            prefs: prefs,
            hasActiveTrack: true
        )
        #expect(simCollapsed.topFlareRadius > 0)
        #expect(simCollapsed.height == 25)

        let simExpanded = NotchSilhouetteMetrics.compute(
            phase: .expandedCompact,
            geometry: externalGeo,
            prefs: prefs,
            hasActiveTrack: true
        )
        #expect(simExpanded.topFlareRadius > 0)
        #expect(simExpanded.topSafeInset >= 12)

        // 2. Floating Pill mode: rounded capsule below menu bar (topFlareRadius == 0)
        prefs.externalDisplayStyle = .floatingIsland
        #expect(externalGeo.usesFloatingIsland(using: prefs) == true)
        #expect(externalGeo.isSimulatedNotch(using: prefs) == false)

        let floatCollapsed = NotchSilhouetteMetrics.compute(
            phase: .collapsed,
            geometry: externalGeo,
            prefs: prefs,
            hasActiveTrack: true
        )
        #expect(floatCollapsed.topFlareRadius == 0)
    }

    // MARK: - 7. Notch Parallel Threads, Non-Disruptive Windows & Low Resource Overhead (4 Tests)

    @Test("24. Notch parallel music updates remain thread-safe without spurious menu/state churn")
    @MainActor
    func test24_NotchConcurrentMusicUpdatesThreadSafetyAndZeroSpuriousStateChurn() async {
        let media = NotchMediaService.shared
        let manager = NotchManager.shared
        let initialExpanded = manager.isAnyPanelExpanded

        // Run parallel background tasks reading/computing track progress & formatting concurrently
        let baseTrack = NotchTrackInfo(
            id: "track-force-theme",
            title: "The Force Theme",
            artist: "Mofjell",
            album: "Epic Covers",
            duration: 179,
            elapsedTime: 15,
            isPlaying: true,
            sourceApp: .youtubeMusic,
            sourceAppName: "YouTube Music"
        )

        await withTaskGroup(of: Int.self) { group in
            for worker in 0..<8 {
                group.addTask {
                    var validTicks = 0
                    for step in 0..<50 {
                        let sampleDate = Date().addingTimeInterval(Double(step) * 0.25)
                        let p = baseTrack.progress(at: sampleDate)
                        let formatted = NotchTrackInfo.formatTime(Double(step + worker))
                        if p >= 0.0 && p <= 1.0 && !formatted.isEmpty {
                            validTicks += 1
                        }
                    }
                    return validTicks
                }
            }
            var total = 0
            for await count in group {
                total += count
            }
            #expect(total == 400)
        }

        // Stored properties must remain consistent without spurious expansion/invalidation churn
        #expect(manager.isAnyPanelExpanded == initialExpanded)
        #expect(media.hasActiveTrack == (media.currentTrack != nil))
    }

    @Test("25. Notch overlay panel never steals key/main window focus or closes user windows")
    @MainActor
    func test25_NotchPlaybackDoesNotCloseWindowsOrStealFocus() {
        let panel = NotchOverlayPanel(displayID: "test-display-1", contentRect: NSRect(x: 0, y: 0, width: 420, height: 220))
        defer { panel.close() }

        // Strictly non-activating so music updates never steal focus or dismiss user menus/windows
        #expect(panel.canBecomeKey == false)
        #expect(panel.canBecomeMain == false)
        #expect(panel.styleMask.contains(.nonactivatingPanel))
        #expect(panel.hidesOnDeactivate == false)
        #expect(panel.ignoresMouseEvents == true)

        // Calling collapse on an idle/non-expanded manager must not flip isAnyPanelExpanded
        let manager = NotchManager.shared
        let wasExpanded = manager.isAnyPanelExpanded
        if !wasExpanded {
            manager.collapse(displayID: "test-display-1", forceUnpin: false)
            #expect(manager.isAnyPanelExpanded == false)
        }
    }

    @Test("26. Notch visual metrics & progress updates consume minimal CPU and avoid redundant redraws")
    @MainActor
    func test26_NotchVisualMetricsAndProgressComputationLowCPUOverhead() {
        let geo = NotchDisplayGeometry(
            displayID: "perf-display",
            localizedName: "External 4K",
            screenFrame: CGRect(x: 0, y: 0, width: 2560, height: 1440),
            visibleFrame: CGRect(x: 0, y: 0, width: 2560, height: 1415),
            hasHardwareNotch: false,
            isBuiltIn: false,
            physicalNotchWidth: 0,
            physicalNotchHeight: 0,
            menuBarHeight: 25
        )
        let prefs = NotchPreferences.shared
        let track = NotchTrackInfo(
            id: "track-marry-me",
            title: "Marry Me Suite - At World's End",
            artist: "Adam Richard",
            duration: 431,
            elapsedTime: 159,
            isPlaying: true,
            sourceApp: .youtubeMusic,
            sourceAppName: "YouTube Music"
        )

        let baseline = NotchSilhouetteMetrics.compute(phase: .collapsed, geometry: geo, prefs: prefs, hasActiveTrack: true)
        let start = Date()
        for i in 0..<2000 {
            let mCollapsed = NotchSilhouetteMetrics.compute(phase: .collapsed, geometry: geo, prefs: prefs, hasActiveTrack: true)
            let mExpanded = NotchSilhouetteMetrics.compute(phase: .expandedCompact, geometry: geo, prefs: prefs, hasActiveTrack: true)
            _ = track.progress(at: start.addingTimeInterval(Double(i % 60)))
            _ = NotchTrackInfo.formatTime(Double(i % 431))
            if i == 0 {
                // Identical inputs must yield exact Equatable equality so SwiftUI avoids infinite layout loops
                #expect(mCollapsed == baseline)
                #expect(mExpanded.width <= geo.screenFrame.width - 24)
            }
        }
        let elapsedMs = Date().timeIntervalSince(start) * 1000.0
        #expect(elapsedMs < 250.0, "2000 visual Notch metric computations took \(elapsedMs)ms (expected < 250ms)")
    }

    @Test("27. Main thread stays responsive (<100ms) under parallel Notch & error-logger background work")
    @MainActor
    func test27_MainThreadResponsivenessDuringParallelNotchAndLoggerWork() async {
        #expect(InternalErrorLogger.isRunningUnderTests == true)

        // Launch 6 parallel background workers simulating Notch telemetry + error sanitization load
        let bgTask = Task.detached(priority: .utility) {
            await withTaskGroup(of: Void.self) { group in
                for w in 0..<6 {
                    group.addTask {
                        for i in 0..<150 {
                            _ = InternalErrorLogger.sanitizeForPublicReport("/Users/tester\(w)/Music/track_\(i).mp3 user@test.com")
                            _ = NotchTrackInfo.formatTime(Double(i))
                        }
                    }
                }
            }
        }

        // Measure 15 consecutive MainActor hops while background workers are active
        var maxHopMs: Double = 0
        for _ in 0..<15 {
            let hopStart = ProcessInfo.processInfo.systemUptime
            await Task.yield()
            let hopMs = (ProcessInfo.processInfo.systemUptime - hopStart) * 1000.0
            maxHopMs = max(maxHopMs, hopMs)
        }

        await bgTask.value
        #expect(maxHopMs < 100.0, "Main thread hop stalled for \(maxHopMs)ms during parallel Notch work")
    }

    @Test("28. Tap preferences, 6 presets, 47 actions, and custom keyboard shortcut parser")
    @MainActor
    func test28_TapPreferencesPresetsAndShortcutParser() {
        let suiteName = "com.macfileexplorer.tests.tap.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let prefs = TapPreferences(defaults: defaults)
        #expect(prefs.slots.count == 6)
        #expect(TapActionType.allCases.count >= 45)
        #expect(TapPreset.allCases.count == 6)

        // Default daily preset: Left x1 = Copy, Right x1 = Play/Pause
        #expect(prefs.slot(side: .left, tapCount: 1).actionType == .copy)
        #expect(prefs.slot(side: .right, tapCount: 1).actionType == .mediaPlayPause)

        // Switching to anySide maps both sides to the unified 1/2/3 slots
        prefs.layout = .anySide
        #expect(prefs.slot(side: .right, tapCount: 2).actionType == prefs.slot(side: .left, tapCount: 2).actionType)

        // Applying MacFileExplorer preset configures native tools
        prefs.layout = .sides
        prefs.applyPreset(.macFileExplorer)
        #expect(prefs.slot(side: .left, tapCount: 1).actionType == .toggleClipboardHistory)
        #expect(prefs.slot(side: .right, tapCount: 1).actionType == .toggleNotchExpanded)

        // Updating a custom parameter slot persists cleanly
        prefs.updateSlot(side: .right, tapCount: 3, actionType: .openURL, parameter: "https://example.com")
        let reloaded = TapPreferences(defaults: defaults)
        #expect(reloaded.slot(side: .right, tapCount: 3).actionType == .openURL)
        #expect(reloaded.slot(side: .right, tapCount: 3).parameter == "https://example.com")

        // Custom keyboard shortcut parser handles text and symbols
        let parsed1 = TapActionExecutor.parseKeyboardShortcut("cmd+shift+p")
        #expect(parsed1?.keyCode == 35)
        #expect(parsed1?.cgFlags.contains(.maskCommand) == true)
        #expect(parsed1?.cgFlags.contains(.maskShift) == true)

        let parsed2 = TapActionExecutor.parseKeyboardShortcut("⌘⇧K")
        #expect(parsed2?.keyCode == 40)
        #expect(parsed2?.cgFlags.contains(.maskCommand) == true)

        #expect(TapActionExecutor.parseKeyboardShortcut("invalid_unknown_key_xyz") == nil)
    }

    @Test("29. TapDetectorEngine classifies 1/2/3 knocks, Left vs Right sides, invertSides, and typing suppression")
    func test29_TapDetectorEngineKnocksSidesAndTypingRejection() {
        func feedQuiet(engine: TapDetectorEngine, start: Double, duration: Double) -> Double {
            var t = start
            let dt = 0.002 // 500 Hz synthetic cadence
            while t < start + duration {
                _ = engine.processSync(TapSensorSample(timestamp: t, x: 0.0005, y: 0, z: 0.0005, magnitude: 0.001, rawMagnitude: 1.0))
                t += dt
            }
            return t
        }

        func feedKnock(engine: TapDetectorEngine, start: Double, sideX: Double, peakMag: Double = 0.12) -> (Double, TapDetectedGesture?) {
            var t = start
            let dt = 0.002
            var emitted: TapDetectedGesture?
            // Sharp attack in first 30 ms, then quick decay
            for i in 0..<45 {
                let elapsed = Double(i) * dt
                let decay = exp(-elapsed / 0.012)
                let x = sideX * decay
                let mag = peakMag * decay
                if let g = engine.processSync(TapSensorSample(timestamp: t, x: x, y: 0, z: mag * 0.6, magnitude: mag, rawMagnitude: 1.0 + mag * 0.2)) {
                    emitted = g
                }
                t += dt
            }
            return (t, emitted)
        }

        let engine = TapDetectorEngine(config: TapDetectorConfig(
            sensitivity: 0.70,
            snrStrictness: 1.8,
            groupingWindow: 0.32,
            invertSides: false,
            sideBias: 0.0,
            ignoreWhileTyping: true,
            layout: .sides
        ))
        engine.keyIdleSecondsProvider = { 5.0 } // User not typing

        // 1) Single knock on LEFT (-X)
        var t = feedQuiet(engine: engine, start: 1.0, duration: 0.15)
        let (tAfterL1, gImmediate1) = feedKnock(engine: engine, start: t, sideX: -0.09)
        #expect(gImmediate1 == nil)
        t = feedQuiet(engine: engine, start: tAfterL1, duration: 0.40)
        let g1 = engine.flushPendingSync(at: t)
        // Either emitted during quiet tail or at flush
        var captured1: TapDetectedGesture? = g1
        if captured1 == nil {
            // Re-run with callback capture to verify emission happened during quiet tail
            let e2 = TapDetectorEngine(config: engine.currentConfig())
            e2.keyIdleSecondsProvider = { 5.0 }
            var found: [TapDetectedGesture] = []
            e2.onGesture = { found.append($0) }
            var t2 = feedQuiet(engine: e2, start: 1.0, duration: 0.15)
            (t2, _) = feedKnock(engine: e2, start: t2, sideX: -0.09)
            t2 = feedQuiet(engine: e2, start: t2, duration: 0.40)
            _ = e2.flushPendingSync(at: t2)
            captured1 = found.first
        }
        #expect(captured1?.side == .left)
        #expect(captured1?.tapCount == 1)

        // 2) Double knock on RIGHT (+X)
        let eDouble = TapDetectorEngine(config: engine.currentConfig())
        eDouble.keyIdleSecondsProvider = { 5.0 }
        var doubleGestures: [TapDetectedGesture] = []
        eDouble.onGesture = { doubleGestures.append($0) }
        var td = feedQuiet(engine: eDouble, start: 10.0, duration: 0.15)
        (td, _) = feedKnock(engine: eDouble, start: td, sideX: +0.09)
        td = feedQuiet(engine: eDouble, start: td, duration: 0.08)
        (td, _) = feedKnock(engine: eDouble, start: td, sideX: +0.09)
        td = feedQuiet(engine: eDouble, start: td, duration: 0.42)
        _ = eDouble.flushPendingSync(at: td)
        #expect(doubleGestures.count == 1)
        #expect(doubleGestures.first?.side == .right)
        #expect(doubleGestures.first?.tapCount == 2)

        // 3) Triple knock on LEFT (-X) with invertSides = true -> emits RIGHT x3 immediately
        var invCfg = engine.currentConfig()
        invCfg.invertSides = true
        let eTriple = TapDetectorEngine(config: invCfg)
        eTriple.keyIdleSecondsProvider = { 5.0 }
        var tripleGestures: [TapDetectedGesture] = []
        eTriple.onGesture = { tripleGestures.append($0) }
        var tt = feedQuiet(engine: eTriple, start: 20.0, duration: 0.15)
        (tt, _) = feedKnock(engine: eTriple, start: tt, sideX: -0.09)
        tt = feedQuiet(engine: eTriple, start: tt, duration: 0.07)
        (tt, _) = feedKnock(engine: eTriple, start: tt, sideX: -0.09)
        tt = feedQuiet(engine: eTriple, start: tt, duration: 0.07)
        (tt, _) = feedKnock(engine: eTriple, start: tt, sideX: -0.09)
        tt = feedQuiet(engine: eTriple, start: tt, duration: 0.05)
        #expect(tripleGestures.count == 1)
        #expect(tripleGestures.first?.side == .right)
        #expect(tripleGestures.first?.tapCount == 3)

        // 4) Typing suppression rejects knock when last keyDown was 0.08s ago
        let eTyping = TapDetectorEngine(config: engine.currentConfig())
        eTyping.keyIdleSecondsProvider = { 0.08 }
        var typingGestures: [TapDetectedGesture] = []
        eTyping.onGesture = { typingGestures.append($0) }
        var tk = feedQuiet(engine: eTyping, start: 30.0, duration: 0.15)
        (tk, _) = feedKnock(engine: eTyping, start: tk, sideX: -0.10)
        tk = feedQuiet(engine: eTyping, start: tk, duration: 0.45)
        _ = eTyping.flushPendingSync(at: tk)
        #expect(typingGestures.isEmpty)
    }

    @Test("30. TapHUDPanel is non-activating and TapDetectorEngine processes 4000 high-rate samples quickly")
    @MainActor
    func test30_TapHUDPanelNonActivatingAndDetectorPerformance() {
        let panel = TapHUDPanel(contentRect: NSRect(x: 0, y: 0, width: 320, height: 64))
        #expect(panel.canBecomeKey == false)
        #expect(panel.canBecomeMain == false)
        #expect(panel.ignoresMouseEvents == true)

        let engine = TapDetectorEngine()
        engine.keyIdleSecondsProvider = { 5.0 }
        let start = Date()
        for i in 0..<4000 {
            let t = Double(i) * 0.00125 // 800 Hz for 5 seconds
            _ = engine.processSync(TapSensorSample(timestamp: t, x: 0.0004, y: 0.0002, z: 0.0003, magnitude: 0.0012, rawMagnitude: 1.0))
        }
        let elapsedMs = Date().timeIntervalSince(start) * 1000.0
        #expect(elapsedMs < 200.0, "4000 SPU samples took \(elapsedMs)ms (expected < 200ms)")
    }

    @Test("31. Issue #4: TaskbarWindowOrderEngine deduplicates repeated window IDs without FATAL_SIGNAL_5 crash")
    func test31_TaskbarWindowOrderEngineHandlesDuplicateWindowIDsSafely() {
        var engine = TaskbarWindowOrderEngine()
        let win1 = TaskbarWindowItem(
            id: "dup-win-100",
            windowID: 100,
            pid: 4242,
            bundleIdentifier: "com.apple.finder",
            appName: "Finder",
            appBundleURL: nil,
            title: "Desktop",
            frameAX: CGRect(x: 0, y: 0, width: 800, height: 600),
            screenID: "main",
            isFocused: true,
            isMinimized: false,
            isAppHidden: false,
            isFullScreen: false,
            badgeLabel: nil
        )
        let win1Duplicate = TaskbarWindowItem(
            id: "dup-win-100",
            windowID: 100,
            pid: 4242,
            bundleIdentifier: "com.apple.finder",
            appName: "Finder",
            appBundleURL: nil,
            title: "Desktop Duplicate",
            frameAX: CGRect(x: 0, y: 0, width: 800, height: 600),
            screenID: "main",
            isFocused: false,
            isMinimized: false,
            isAppHidden: false,
            isFullScreen: false,
            badgeLabel: nil
        )
        let win2 = TaskbarWindowItem(
            id: "win-200",
            windowID: 200,
            pid: 4243,
            bundleIdentifier: "com.apple.Safari",
            appName: "Safari",
            appBundleURL: nil,
            title: "Start",
            frameAX: CGRect(x: 100, y: 100, width: 900, height: 700),
            screenID: "main",
            isFocused: false,
            isMinimized: false,
            isAppHidden: false,
            isFullScreen: false,
            badgeLabel: nil
        )

        // Antes esto provocaba FATAL_SIGNAL_5 (SIGTRAP) en Dictionary(uniqueKeysWithValues:)
        let ordered = engine.orderedWindows(
            from: [win1, win1Duplicate, win2],
            groupByApp: true
        )
        #expect(ordered.count == 2)
        #expect(ordered.map(\.id) == ["dup-win-100", "win-200"])

        engine.moveWindow(
            sourceID: "win-200",
            toTargetID: "dup-win-100",
            visibleWindows: [win1, win1Duplicate, win2],
            groupByApp: true
        )
        #expect(engine.orderedWindowIDs == ["win-200", "dup-win-100"])
    }

    @Test("32. Issue #4: InternalErrorLogger & BugReportService prioritize fatal crash stacks, timestamps, and wake context")
    @MainActor
    func test32_GitHubBugReportIncludesFatalCrashStacksAndTimestamps() {
        let fatalGroup = InternalErrorSummaryGroup(
            id: "fp-fatal-5",
            category: "FATAL_SIGNAL_5",
            sampleMessage: "FATAL_SIGNAL_5",
            count: 1,
            firstSeen: "2026-12-02T10:09:10Z",
            lastSeen: "2026-12-02T10:09:10Z",
            sanitizedContext: "postWakeSec=3.2",
            sampleStack: "0 MacFileExplorer 0x105 TaskbarWindowOrderEngine.orderedWindows\n1 libswiftCore _assertionFailure"
        )
        let hangGroup = InternalErrorSummaryGroup(
            id: "fp-hang-main",
            category: "MAIN_THREAD_HANG",
            sampleMessage: "El hilo principal tardó más de 3.05s",
            count: 9,
            firstSeen: "2026-12-01T19:13:00Z",
            lastSeen: "2026-12-01T19:13:32Z",
            sanitizedContext: "durationMs=3050, postWakeSec=2.1",
            sampleStack: "0 MacFileExplorer InternalErrorLogger watchdog"
        )
        let scan = InternalErrorScanReport(
            groups: [fatalGroup, hangGroup],
            totalOccurrences: 10,
            logByteSize: 4096,
            scannedAt: Date()
        )
        let md = BugReportService.shared.formattedSanitizedLogMarkdown(for: scan)
        #expect(md.contains("FATAL_SIGNAL_5"))
        #expect(md.contains("2026-12-02T10:09:10"))
        #expect(md.contains("Stack trace: FATAL_SIGNAL_5"))
        #expect(md.contains("TaskbarWindowOrderEngine.orderedWindows"))
        #expect(md.contains("Stack trace: MAIN_THREAD_HANG"))
        #expect(md.contains("postWakeSec=3.2"))
    }

    @Test("33. Calendar day-to-day rollover updates currentDayKey, preserves today events on transient errors, and flags auth")
    @MainActor
    func test33_CalendarDayToDayRolloverWakeAndTransientFailurePreservation() {
        let service = NotchCalendarService.shared
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: -3 * 3600) ?? .current

        let day1 = cal.date(from: DateComponents(year: 2026, month: 12, day: 1, hour: 23, minute: 50))!
        let day2 = cal.date(from: DateComponents(year: 2026, month: 12, day: 2, hour: 0, minute: 2))!
        let accountID = UUID()

        #expect(NotchCalendarService.dayKey(for: day1, calendar: cal) == "2026-12-01")
        #expect(NotchCalendarService.dayKey(for: day2, calendar: cal) == "2026-12-02")

        // Forzar día 1 y luego simular cruce de medianoche al día 2
        _ = service.handleCalendarDayChangeIfNeeded(now: day1, calendar: cal, triggerSyncIfChanged: false)
        #expect(service.currentDayKey == "2026-12-01")
        let didRollover = service.handleCalendarDayChangeIfNeeded(now: day2, calendar: cal, triggerSyncIfChanged: false)
        #expect(didRollover == true)
        #expect(service.currentDayKey == "2026-12-02")
        // Misma fecha no vuelve a disparar rollover
        #expect(service.handleCalendarDayChangeIfNeeded(now: day2, calendar: cal, triggerSyncIfChanged: false) == false)

        // Cargar evento de ayer y evento de hoy
        let yesterdayEvent = NotchCalendarEvent(
            id: "ev-yday",
            title: "Yesterday Meeting",
            startDate: cal.date(from: DateComponents(year: 2026, month: 12, day: 1, hour: 10, minute: 0))!,
            endDate: cal.date(from: DateComponents(year: 2026, month: 12, day: 1, hour: 11, minute: 0))!,
            isAllDay: false,
            isGoogleCalendar: true,
            accountEmail: "user@example.com",
            calendarName: "Work",
            color: NotchRGBColor(r: 0.2, g: 0.5, b: 0.9),
            eventURL: nil,
            meetingURL: nil,
            location: nil
        )
        let todayEvent = NotchCalendarEvent(
            id: "ev-today",
            title: "Today Daily",
            startDate: cal.date(from: DateComponents(year: 2026, month: 12, day: 2, hour: 10, minute: 30))!,
            endDate: cal.date(from: DateComponents(year: 2026, month: 12, day: 2, hour: 11, minute: 0))!,
            isAllDay: false,
            isGoogleCalendar: true,
            accountEmail: "user@example.com",
            calendarName: "Work",
            color: NotchRGBColor(r: 0.2, g: 0.7, b: 0.4),
            eventURL: nil,
            meetingURL: URL(string: "https://meet.google.com/abc-defg-hij"),
            location: "Google Meet"
        )

        service.applyGoogleSyncOutcome(
            accountID: accountID,
            parsedEvents: [yesterdayEvent, todayEvent],
            errorMessage: nil,
            needsAuth: false,
            now: day2,
            calendar: cal
        )
        #expect(service.events.contains { $0.id == "ev-today" })
        #expect(service.lastSyncNeedsAuth == false)

        // Fallo transitorio post-wake debe podar ayer pero preservar evento de hoy
        service.applyGoogleSyncOutcome(
            accountID: accountID,
            parsedEvents: nil,
            errorMessage: "Temporary network error",
            needsAuth: false,
            now: day2,
            calendar: cal
        )
        #expect(!service.events.contains { $0.id == "ev-yday" })
        #expect(service.events.contains { $0.id == "ev-today" })
        #expect(service.lastSyncNeedsAuth == false)

        // Redirección a login / workspace.google.com debe marcar needsAuth = true
        service.applyGoogleSyncOutcome(
            accountID: accountID,
            parsedEvents: nil,
            errorMessage: "Sign in required",
            needsAuth: true,
            now: day2,
            calendar: cal
        )
        #expect(service.lastSyncNeedsAuth == true)

        // Limpiar cuenta de prueba sin contaminar estado real
        service.applyGoogleSyncOutcome(
            accountID: accountID,
            parsedEvents: [],
            errorMessage: nil,
            needsAuth: false,
            now: day2,
            calendar: cal
        )
        _ = service.handleCalendarDayChangeIfNeeded(now: Date(), calendar: .current, triggerSyncIfChanged: false)
    }

    @Test("34. Google Calendar DOM parser extracts multi-day agenda formats (YYYYMMDD, packed dateKey, DIC MAR 2, Hoy)")
    @MainActor
    func test34_GoogleCalendarDOMParsingHandlesMultiDayAndSpanishAgendaFormats() {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: -3 * 3600) ?? .current
        let refNow = cal.date(from: DateComponents(year: 2026, month: 12, day: 2, hour: 9, minute: 0))!
        let dec3PackedKey = String(((2026 - 1970) << 9) | (12 << 5) | 3)

        let rawItems: [[String: Any]] = [
            [
                "dataDate": "20261202",
                "lines": ["10:00 – 10:30am", "Standup Equipo"],
                "aria": "10:00 – 10:30am, Standup Equipo, Work",
                "meetUrl": "https://meet.google.com/aaa-bbbb-ccc"
            ],
            [
                "dateKey": dec3PackedKey,
                "lines": ["2:30 – 3:00pm", "Revisión Sprint"],
                "aria": "2:30 – 3:00pm, Revisión Sprint, Work"
            ],
            [
                "dayHeaderText": "DIC, MAR 2",
                "lines": ["16:00 – 17:00", "Demo Cliente"],
                "aria": "16:00 – 17:00, Demo Cliente"
            ],
            [
                "dayHeaderText": "Hoy",
                "lines": ["18:30 – 19:00", "1:1 Sync"],
                "aria": "18:30 – 19:00, 1:1 Sync"
            ]
        ]

        let parsed = NotchCalendarService.parseGoogleCalendarItemsForTesting(rawItems, now: refNow, calendar: cal)
        #expect(parsed.count == 4)

        let standup = parsed.first { $0.title == "Standup Equipo" }
        #expect(standup != nil)
        #expect(standup?.meetingURL?.absoluteString == "https://meet.google.com/aaa-bbbb-ccc")
        #expect(cal.component(.day, from: standup!.startDate) == 2)
        #expect(cal.component(.hour, from: standup!.startDate) == 10)

        let sprint = parsed.first { $0.title == "Revisión Sprint" }
        #expect(sprint != nil)
        #expect(cal.component(.day, from: sprint!.startDate) == 3)
        #expect(cal.component(.hour, from: sprint!.startDate) == 14)
        #expect(cal.component(.minute, from: sprint!.startDate) == 30)

        let demo = parsed.first { $0.title == "Demo Cliente" }
        #expect(demo != nil)
        #expect(cal.component(.month, from: demo!.startDate) == 12)
        #expect(cal.component(.day, from: demo!.startDate) == 2)
        #expect(cal.component(.hour, from: demo!.startDate) == 16)

        let oneOnOne = parsed.first { $0.title == "1:1 Sync" }
        #expect(oneOnOne != nil)
        #expect(cal.component(.day, from: oneOnOne!.startDate) == 2)
    }

    // MARK: - 11. Unified Preview Ribbon & Preview Document Engines (4 tests)

    @Test("35. PreviewUnifiedToolbar exposes 42 Office/Google fonts, catalog/resolver, size stepping, zoom presets, and color swatches")
    @MainActor
    func test35_PreviewUnifiedToolbarHelpersAndPalettes() {
        // 1) PreviewFontFamily completeness (42 cases), categories, catalog, and metric-compatible resolver
        #expect(PreviewFontFamily.allCases.count == 42)
        #expect(PreviewFontCategory.allCases.count == 4)
        #expect(PreviewFontCatalog.curatedSections.count == 4)
        #expect(!PreviewFontCatalog.allInstalledMacFonts.isEmpty)
        #expect(PreviewFontFamily.matching(familyName: "Georgia") == .georgia)
        #expect(PreviewFontFamily.matching(familyName: "  helvetica neue ") == .helveticaNeue)
        #expect(PreviewFontFamily.matching(familyName: "Calibri") == .calibri)
        #expect(PreviewFontFamily.matching(familyName: "Aptos") == .aptos)
        #expect(PreviewFontFamily.matching(familyName: "Sistema") == .system)
        #expect(PreviewFontFamily.matching(familyName: ".AppleSystemUIFont") == .system)
        #expect(PreviewFontFamily.matching(familyName: "UnknownCustomFont") == .system)
        #expect(PreviewFontFamily.menlo.isMonospaced == true)
        #expect(PreviewFontFamily.sfMono.isMonospaced == true)
        #expect(PreviewFontFamily.courierNew.isMonospaced == true)
        #expect(PreviewFontFamily.consolas.isMonospaced == true)
        #expect(PreviewFontFamily.georgia.isMonospaced == false)
        #expect(PreviewFontFamily.arial.nsFont(size: 14, weight: .bold).pointSize == 14)
        #expect(!PreviewFontFamily.system.displayName.isEmpty)

        // Metric-compatible Windows/Office/Google font resolution
        for fam in ["Calibri", "Aptos", "Cambria", "Segoe UI", "Consolas", "Roboto", "Inter", "Garamond"] {
            let resolved = PreviewFontResolver.resolveNSFont(familyName: fam, size: 13, weight: .regular, italic: false)
            #expect(abs(resolved.pointSize - 13) < 0.5, "Expected 13pt resolved font for \(fam)")
            let boldItalic = PreviewFontResolver.resolveNSFont(familyName: fam, size: 15, weight: .bold, italic: true)
            #expect(abs(boldItalic.pointSize - 15) < 0.5)
        }

        // 2) PreviewFontControls.previousSize / nextSize stepping and clamping
        #expect(PreviewFontControls.standardSizes.first == 8)
        #expect(PreviewFontControls.standardSizes.last == 64)
        #expect(PreviewFontControls.nextSize(from: 12) == 13)
        #expect(PreviewFontControls.nextSize(from: 14) == 16)
        #expect(PreviewFontControls.previousSize(from: 16) == 14)
        #expect(PreviewFontControls.previousSize(from: 8, minSize: 8) == 8)
        #expect(PreviewFontControls.nextSize(from: 72, maxSize: 72) == 72)
        #expect(PreviewFontControls.previousSize(from: 15) == 14)
        #expect(PreviewFontControls.nextSize(from: 15) == 16)

        // 3) PreviewZoomControls.defaultPresets
        #expect(PreviewZoomControls.defaultPresets == [50, 75, 100, 125, 150, 200, 250])

        // 4) PreviewColorSwatch normalization & palettes
        let custom = PreviewColorSwatch(nameES: "Azul prueba", nameEN: "Test Blue", hex: " #1d4ed8 ", alpha: 0.5)
        #expect(custom.hex == "1D4ED8")
        #expect(custom.alpha == 0.5)
        #expect(abs(custom.nsColor.alphaComponent - 0.5) < 0.02)
        #expect(PreviewColorSwatch.textPalette.count >= 12)
        #expect(PreviewColorSwatch.highlightPalette.count >= 6)
        #expect(PreviewColorSwatch.fillPalette.count >= 8)
        #expect(PreviewColorSwatch.highlightPalette.allSatisfy { $0.alpha < 1.0 })

        // 5) Unified identifying edit accent color shared across all 8 preview types
        let unified = PreviewRibbonPalette.unifiedEditAccent
        #expect(PreviewRibbonPalette.pdfAccent == unified)
        #expect(PreviewRibbonPalette.imageAccent == unified)
        #expect(PreviewRibbonPalette.wordAccent == unified)
        #expect(PreviewRibbonPalette.excelAccent == unified)
        #expect(PreviewRibbonPalette.powerPointAccent == unified)
        #expect(PreviewRibbonPalette.csvAccent == unified)
        #expect(PreviewRibbonPalette.markdownAccent == unified)
        #expect(PreviewRibbonPalette.jsonAccent == unified)
    }

    @Test("36. CSVDocumentEngine & XLSXDocumentEngine re-index styles/formulas, evaluate formulas, and persist xl/styles.xml")
    func test36_SpreadsheetEnginesReindexingFormulasAndXLSXStyleRoundTrip() throws {
        let sandbox = try makeSandbox()
        defer { try? FileManager.default.removeItem(at: sandbox) }

        // 1) Structural mutations re-indexing styles & formulas + cleanup/transpose/formulas
        let headerStyle = SpreadsheetCellStyle(
            isBold: true,
            isItalic: false,
            isUnderline: true,
            alignment: .center,
            textColorHex: "FFFFFF",
            fillColorHex: "1D4ED8",
            fontFamily: "Georgia",
            fontSize: 13
        )
        let currencyStyle = SpreadsheetCellStyle(
            isBold: false,
            isItalic: true,
            alignment: .trailing,
            textColorHex: "15803D",
            fillColorHex: "DCFCE7",
            fontFamily: "Helvetica Neue",
            fontSize: 12,
            numberFormat: .currency
        )

        var table = SpreadsheetTableData(
            sheetName: "Sales",
            rows: [
                ["  Item  ", " Amount "],
                ["  Zebra ", "30"],
                ["  Alpha ", "10"],
                ["  Alpha ", "10"],
                ["  Beta  ", "20"]
            ],
            formulas: [SpreadsheetCellCoord(row: 4, col: 1): "=SUM(B2:B3)"],
            styles: [
                SpreadsheetCellCoord(row: 0, col: 0): headerStyle,
                SpreadsheetCellCoord(row: 1, col: 1): currencyStyle
            ]
        )

        let trimmedCount = table.trimAllWhitespace()
        #expect(trimmedCount >= 5)
        #expect(table.value(at: 0, col: 0) == "Item")
        #expect(table.value(at: 1, col: 0) == "Zebra")

        // Remove duplicate row (row 3 duplicates row 2) -> row 4 ("Beta") shifts up to row 3 along with its formula
        let removed = table.removeDuplicateRows(startRow: 1)
        #expect(removed == 1)
        #expect(table.rows.count == 4)
        #expect(table.value(at: 3, col: 0) == "Beta")
        #expect(table.formulas[SpreadsheetCellCoord(row: 3, col: 1)] == "=SUM(B2:B3)")
        #expect(table.styles[SpreadsheetCellCoord(row: 1, col: 1)] == currencyStyle)

        // Insert row at index 1 -> row 1 style shifts to row 2, row 3 formula shifts to row 4
        table.insertRow(at: 1, values: ["Delta", "40"])
        #expect(table.styles[SpreadsheetCellCoord(row: 2, col: 1)] == currencyStyle)
        #expect(table.formulas[SpreadsheetCellCoord(row: 4, col: 1)] == "=SUM(B2:B3)")

        // Delete inserted row at index 1 -> shifts back to row 1 and row 3
        table.deleteRow(at: 1)
        #expect(table.styles[SpreadsheetCellCoord(row: 1, col: 1)] == currencyStyle)
        #expect(table.formulas[SpreadsheetCellCoord(row: 3, col: 1)] == "=SUM(B2:B3)")

        // Sort ascending by column 0 starting at row 1: Alpha(10), Beta(20), Zebra(30)
        // Zebra's currencyStyle moves from row 1 -> row 3; Beta's formula moves from row 3 -> row 2
        table.sortRows(byColumn: 0, direction: .ascending, startRow: 1)
        #expect(table.value(at: 1, col: 0) == "Alpha")
        #expect(table.value(at: 2, col: 0) == "Beta")
        #expect(table.value(at: 3, col: 0) == "Zebra")
        #expect(table.styles[SpreadsheetCellCoord(row: 3, col: 1)] == currencyStyle)
        #expect(table.formulas[SpreadsheetCellCoord(row: 2, col: 1)] == "=SUM(B2:B3)")

        // Evaluate SUM & AVERAGE formulas against rows 1..3 (10, 20, 30)
        #expect(table.evaluateSimpleFormula("=SUM(B2:B4)") == "60")
        #expect(table.evaluateSimpleFormula("=AVERAGE(B2:B4)") == "20")
        #expect(table.evaluateSimpleFormula("=MIN(B2:B4)") == "10")
        #expect(table.evaluateSimpleFormula("=MAX(B2:B4)") == "30")
        #expect(table.evaluateSimpleFormula("=COUNT(B2:B4)") == "3")

        // Transpose swaps (row, col) -> (col, row) for values and styles
        var transposeTable = table
        transposeTable.transpose()
        #expect(transposeTable.rows.count == 2)
        #expect(transposeTable.columnCount == 4)
        #expect(transposeTable.value(at: 0, col: 1) == "Alpha")
        #expect(transposeTable.styles[SpreadsheetCellCoord(row: 1, col: 3)] == currencyStyle)

        // 2) Real .xlsx createNew -> load -> modify -> save -> load style round-trip into xl/styles.xml
        let xlsxURL = sandbox.appendingPathComponent("styled_workbook.xlsx")
        var exportTable = SpreadsheetTableData(
            sheetName: "Budget",
            rows: [
                ["Category", "Total", "Share"],
                ["Hosting", "1250.5", "0.25"],
                ["Summary", "1250.5", ""]
            ],
            formulas: [SpreadsheetCellCoord(row: 2, col: 1): "=SUM(B2:B2)"],
            styles: [
                SpreadsheetCellCoord(row: 0, col: 0): headerStyle,
                SpreadsheetCellCoord(row: 1, col: 1): currencyStyle,
                SpreadsheetCellCoord(row: 1, col: 2): SpreadsheetCellStyle(
                    isBold: true,
                    alignment: .center,
                    numberFormat: .percent
                )
            ]
        )
        let workbook = XLSXWorkbookModel(
            sourceURL: xlsxURL,
            sheets: [
                XLSXSheetModel(
                    name: "Budget",
                    archivePath: "xl/worksheets/sheet1.xml",
                    table: exportTable,
                    isModified: true
                )
            ]
        )
        try XLSXDocumentEngine.createNew(workbook: workbook, to: xlsxURL)

        // Verify xl/styles.xml was created inside the package
        let inspectDir = sandbox.appendingPathComponent("inspect_xlsx", isDirectory: true)
        try OOXMLArchiveUtility.unzip(archiveURL: xlsxURL, to: inspectDir)
        let stylesXMLPath = inspectDir.appendingPathComponent("xl/styles.xml").path(percentEncoded: false)
        #expect(FileManager.default.fileExists(atPath: stylesXMLPath))

        // Reload and verify styles persisted
        var reloaded = try XLSXDocumentEngine.load(from: xlsxURL)
        #expect(reloaded.sheets.count == 1)
        let loadedHeader = reloaded.sheets[0].table.styles[SpreadsheetCellCoord(row: 0, col: 0)]
        #expect(loadedHeader?.isBold == true)
        #expect(loadedHeader?.isUnderline == true)
        #expect(loadedHeader?.alignment == .center)
        #expect(loadedHeader?.textColorHex == "FFFFFF")
        #expect(loadedHeader?.fillColorHex == "1D4ED8")
        #expect(loadedHeader?.fontFamily == "Georgia")
        #expect(loadedHeader?.fontSize == 13)

        let loadedCurrency = reloaded.sheets[0].table.styles[SpreadsheetCellCoord(row: 1, col: 1)]
        #expect(loadedCurrency?.isItalic == true)
        #expect(loadedCurrency?.alignment == .trailing)
        #expect(loadedCurrency?.numberFormat == .currency)

        // Mutate a cell style and test XLSXDocumentEngine.save(workbook:to:)
        let editedStyle = SpreadsheetCellStyle(
            isBold: true,
            isUnderline: true,
            alignment: .trailing,
            textColorHex: "DC2626",
            fillColorHex: "FEE2E2",
            fontFamily: "Arial",
            fontSize: 15
        )
        reloaded.sheets[0].table.styles[SpreadsheetCellCoord(row: 2, col: 0)] = editedStyle
        reloaded.sheets[0].isModified = true
        let resavedURL = sandbox.appendingPathComponent("styled_workbook_resaved.xlsx")
        try XLSXDocumentEngine.save(workbook: reloaded, to: resavedURL)

        let reloadedAgain = try XLSXDocumentEngine.load(from: resavedURL)
        let persistedEdited = reloadedAgain.sheets[0].table.styles[SpreadsheetCellCoord(row: 2, col: 0)]
        #expect(persistedEdited?.isBold == true)
        #expect(persistedEdited?.isUnderline == true)
        #expect(persistedEdited?.textColorHex == "DC2626")
        #expect(persistedEdited?.fillColorHex == "FEE2E2")
        #expect(persistedEdited?.fontFamily == "Arial")
        #expect(persistedEdited?.fontSize == 15)

        // Verify Markdown/JSON/HTML/CSV serializers work cleanly
        exportTable.normalizeDimensions()
        let mdOut = CSVDocumentEngine.formatAsMarkdownTable(rows: exportTable.rows, firstRowIsHeader: true)
        let jsonOut = CSVDocumentEngine.formatAsJSON(rows: exportTable.rows, firstRowIsHeader: true)
        let htmlOut = CSVDocumentEngine.formatAsHTMLTable(
            rows: exportTable.rows,
            title: "Budget",
            firstRowIsHeader: true,
            styles: exportTable.styles
        )
        let quotedCSV = CSVDocumentEngine.serialize(rows: exportTable.rows, delimiter: ",", alwaysQuote: true)
        #expect(mdOut.contains("| Category | Total | Share |"))
        #expect(jsonOut.contains("\"Category\""))
        #expect(htmlOut.contains("font-weight:700"))
        #expect(quotedCSV.contains("\"Category\",\"Total\",\"Share\""))
    }

    @Test("37. PPTXDocumentEngine persists fontFamily, strikethrough, slide background, speaker notes, and slide reorder")
    func test37_PPTXDocumentEngineRoundTripOnTempArchive() throws {
        let sandbox = try makeSandbox()
        defer { try? FileManager.default.removeItem(at: sandbox) }

        // Build a minimal valid 2-slide .pptx archive on disk
        let rawDir = sandbox.appendingPathComponent("raw_pptx", isDirectory: true)
        let fm = FileManager.default
        func writePart(_ relPath: String, _ xml: String) throws {
            let url = rawDir.appendingPathComponent(relPath)
            try fm.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data(xml.utf8).write(to: url, options: .atomic)
        }

        try writePart("[Content_Types].xml", """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">
          <Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>
          <Default Extension="xml" ContentType="application/xml"/>
          <Override PartName="/ppt/presentation.xml" ContentType="application/vnd.openxmlformats-officedocument.presentationml.presentation.main+xml"/>
          <Override PartName="/ppt/slides/slide1.xml" ContentType="application/vnd.openxmlformats-officedocument.presentationml.slide+xml"/>
          <Override PartName="/ppt/slides/slide2.xml" ContentType="application/vnd.openxmlformats-officedocument.presentationml.slide+xml"/>
        </Types>
        """)
        try writePart("_rels/.rels", """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
          <Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="ppt/presentation.xml"/>
        </Relationships>
        """)
        try writePart("ppt/presentation.xml", """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <p:presentation xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships" xmlns:p="http://schemas.openxmlformats.org/presentationml/2006/main">
          <p:sldIdLst>
            <p:sldId id="256" r:id="rId1"/>
            <p:sldId id="257" r:id="rId2"/>
          </p:sldIdLst>
          <p:sldSz cx="9144000" cy="5143500"/>
        </p:presentation>
        """)
        try writePart("ppt/_rels/presentation.xml.rels", """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
          <Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/slide" Target="slides/slide1.xml"/>
          <Relationship Id="rId2" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/slide" Target="slides/slide2.xml"/>
        </Relationships>
        """)

        func minimalSlide(title: String) -> String {
            """
            <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
            <p:sld xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships" xmlns:p="http://schemas.openxmlformats.org/presentationml/2006/main">
              <p:cSld>
                <p:spTree>
                  <p:nvGrpSpPr><p:cNvPr id="1" name=""/><p:cNvGrpSpPr/><p:nvPr/></p:nvGrpSpPr>
                  <p:grpSpPr><a:xfrm><a:off x="0" y="0"/><a:ext cx="0" cy="0"/><a:chOff x="0" y="0"/><a:chExt cx="0" cy="0"/></a:xfrm></p:grpSpPr>
                  <p:sp>
                    <p:nvSpPr><p:cNvPr id="2" name="Title 1"/><p:cNvSpPr/><p:nvPr><p:ph type="title"/></p:nvPr></p:nvSpPr>
                    <p:spPr><a:xfrm><a:off x="457200" y="274638"/><a:ext cx="8229600" cy="1143000"/></a:xfrm></p:spPr>
                    <p:txBody>
                      <a:bodyPr/>
                      <a:lstStyle/>
                      <a:p><a:r><a:rPr lang="en-US" sz="2800"/><a:t>\(title)</a:t></a:r></a:p>
                    </p:txBody>
                  </p:sp>
                </p:spTree>
              </p:cSld>
            </p:sld>
            """
        }
        try writePart("ppt/slides/slide1.xml", minimalSlide(title: "First Slide"))
        try writePart("ppt/slides/slide2.xml", minimalSlide(title: "Second Slide"))

        let sourcePPTX = sandbox.appendingPathComponent("deck_source.pptx")
        try OOXMLArchiveUtility.zip(directory: rawDir, to: sourcePPTX)

        // Load deck and verify initial order
        var deck = try PPTXDocumentEngine.load(from: sourcePPTX)
        #expect(deck.slides.count == 2)
        #expect(deck.slides[0].summaryTitle == "First Slide")
        #expect(deck.slides[1].summaryTitle == "Second Slide")

        // Mutate slide 0 typography, background, speaker notes, then reorder slides [0, 1] -> [1, 0]
        deck.slides[0].textBoxes[0].text = "Updated First Slide"
        deck.slides[0].textBoxes[0].fontFamily = "Georgia"
        deck.slides[0].textBoxes[0].isStrikethrough = true
        deck.slides[0].textBoxes[0].isBold = true
        deck.slides[0].textBoxes[0].fontSizePt = 32
        deck.slides[0].backgroundColorHex = "1E3A8A"
        deck.slides[0].didModifyBackground = true
        deck.slides[0].speakerNotes = "Explain roadmap milestones clearly."
        deck.slides[0].isModified = true
        deck.slides.swapAt(0, 1)

        let savedPPTX = sandbox.appendingPathComponent("deck_saved.pptx")
        try PPTXDocumentEngine.save(presentation: deck, to: savedPPTX)

        // Reload and verify every single persisted field + slide reorder
        let reloaded = try PPTXDocumentEngine.load(from: savedPPTX)
        #expect(reloaded.slides.count == 2)
        #expect(reloaded.slides[0].summaryTitle == "Second Slide")
        #expect(reloaded.slides[1].summaryTitle == "Updated First Slide")

        let reloadedBox = try #require(reloaded.slides[1].textBoxes.first)
        #expect(reloadedBox.fontFamily == "Georgia")
        #expect(reloadedBox.isStrikethrough == true)
        #expect(reloadedBox.isBold == true)
        #expect(abs(reloadedBox.fontSizePt - 32.0) < 0.5)
        #expect(reloaded.slides[1].backgroundColorHex?.uppercased() == "1E3A8A")
        #expect(reloaded.slides[1].speakerNotes.contains("Explain roadmap milestones clearly."))
    }

    @Test("38. ImagePreviewSupport, RichCodePreviewSupport, ReleaseNotes, and zero @State architecture rule")
    @MainActor
    func test38_PreviewFormatSupportReleaseNotesAndZeroStateRule() throws {
        // 1) ImagePreviewSupport coverage
        for ext in ["png", "jpg", "JPEG", "gif", "webp", "heic", "heif", "tiff", "tif", "bmp", "avif"] {
            let url = URL(fileURLWithPath: "/tmp/sample.\(ext)")
            #expect(ImagePreviewSupport.supportsNativeImagePreview(for: url), "Expected native image preview for .\(ext)")
        }
        for nonImageExt in ["pdf", "mp4", "docx", "xlsx", "md", "json"] {
            let url = URL(fileURLWithPath: "/tmp/sample.\(nonImageExt)")
            #expect(!ImagePreviewSupport.supportsNativeImagePreview(for: url), "Did not expect native image preview for .\(nonImageExt)")
        }
        #expect(ImageExportFormat.from(url: URL(fileURLWithPath: "/tmp/a.jpg")) == .jpeg)
        #expect(ImageExportFormat.jpeg.supportsLossyQuality == true)
        #expect(ImageExportFormat.png.supportsLossyQuality == false)

        // 2) RichCodePreviewSupport coverage
        for ext in ["md", "MARKDOWN", "json", "swift", "py", "ts", "yaml", "sql"] {
            let url = URL(fileURLWithPath: "/tmp/code.\(ext)")
            #expect(RichCodePreviewSupport.supportsRichPreview(for: url), "Expected rich preview for .\(ext)")
        }
        for unsupportedExt in ["png", "pdf", "xlsx", "pptx", "mp4"] {
            let url = URL(fileURLWithPath: "/tmp/file.\(unsupportedExt)")
            #expect(!RichCodePreviewSupport.supportsRichPreview(for: url), "Did not expect rich preview for .\(unsupportedExt)")
        }

        // 3) OfficePreferences defaults to interactive Editor mode so .docx/.xlsx/.pptx open with the unified ribbon
        let isolatedSuiteName = "com.macfileexplorer.test.officeprefs.\(UUID().uuidString)"
        let isolatedDefaults = try #require(UserDefaults(suiteName: isolatedSuiteName))
        defer { isolatedDefaults.removePersistentDomain(forName: isolatedSuiteName) }
        let freshOfficePrefs = OfficePreferences(defaults: isolatedDefaults)
        #expect(freshOfficePrefs.defaultOpenMode == .editor)
        #expect(freshOfficePrefs.shouldOpenInOriginalView == false)
        #expect(freshOfficePrefs.isDefaultConfiguration == true)
        freshOfficePrefs.defaultOpenMode = .originalView
        #expect(freshOfficePrefs.shouldOpenInOriginalView == true)
        freshOfficePrefs.resetToDefaults()
        #expect(freshOfficePrefs.defaultOpenMode == .editor)
        #expect(freshOfficePrefs.shouldOpenInOriginalView == false)

        // 4) ReleaseNotesCatalog includes latest v3.1.0 & v3.0.3 unified Quick Look ribbon entries in ES & EN
        let latestSection = try #require(ReleaseNotesCatalog.sections.first)
        #expect(latestSection.semanticVersion == "3.1.0")
        let v303Section = try #require(ReleaseNotesCatalog.sections.first { $0.semanticVersion == "3.0.3" })
        #expect(v303Section.items.contains { $0.id == "quicklook-white-office-or-google-drive-ribbon" })
        #expect(v303Section.items.contains { $0.id == "double-click-copy-and-open-in-google-drive" })
        let allItemIDs = Set(ReleaseNotesCatalog.sections.flatMap(\.items).map(\.id))
        #expect(allItemIDs.contains("quicklook-unified-office-ribbon"))
        #expect(allItemIDs.contains("quicklook-native-image-editor"))

        // 5) Zero @State rule across all Swift sources under Sources/
        let sourcesDir = repoRootURL.appendingPathComponent("Sources", isDirectory: true)
        let enumerator = FileManager.default.enumerator(
            at: sourcesDir,
            includingPropertiesForKeys: [.isRegularFileKey],
            options: [.skipsHiddenFiles]
        )
        let stateRegex = try NSRegularExpression(pattern: #"@State\b"#)
        var violations: [String] = []
        while let fileURL = enumerator?.nextObject() as? URL {
            guard fileURL.pathExtension == "swift" else { continue }
            let contents = try String(contentsOf: fileURL, encoding: .utf8)
            let range = NSRange(contents.startIndex..<contents.endIndex, in: contents)
            if stateRegex.firstMatch(in: contents, options: [], range: range) != nil {
                violations.append(fileURL.lastPathComponent)
            }
        }
        #expect(violations.isEmpty, "Found forbidden @State usage in: \(violations.joined(separator: ", "))")
    }

    @Test("39. Spreadsheet virtual empty bounds, trimmed export, and lossless .xlsx theme/date/border/style round-trip")
    func test39_SpreadsheetEmptyBoundsAndLosslessXLSXFidelityRoundTrip() throws {
        let sandbox = try makeSandbox()
        defer { try? FileManager.default.removeItem(at: sandbox) }

        // 1) Virtual empty-cell expansion via ensureBounds / setValue and clean trimming via trimmedForExport()
        var scratchTable = SpreadsheetTableData(
            sheetName: "Scratch",
            rows: [
                ["Name", "Score"],
                ["Ada", "100"]
            ]
        )
        #expect(scratchTable.rows.count == 2)
        #expect(scratchTable.columnCount == 2)

        scratchTable.ensureBounds(row: 12, col: 18)
        #expect(scratchTable.rows.count == 13)
        #expect(scratchTable.columnCount == 19)

        // Write into row 7, col 14 (0-based) and leave rows 8..12 & cols 15..18 empty
        scratchTable.setValue("RemoteCell", at: 7, col: 14)
        let styledOnlyCoord = SpreadsheetCellCoord(row: 8, col: 3)
        scratchTable.styles[styledOnlyCoord] = SpreadsheetCellStyle(fillColorHex: "FEF3C7")

        let trimmed = scratchTable.trimmedForExport()
        #expect(trimmed.rows.count == 9)        // keeps up through row 8 (styledOnlyCoord)
        #expect(trimmed.columnCount == 15)      // keeps up through col 14 ("RemoteCell")
        #expect(trimmed.value(at: 7, col: 14) == "RemoteCell")
        #expect(trimmed.styles[styledOnlyCoord]?.fillColorHex == "FEF3C7")

        // 2) Real .xlsx archive with xl/theme/theme1.xml, theme colors, borders, Excel serial date, col widths & row heights
        let rawDir = sandbox.appendingPathComponent("raw_fidelity_xlsx", isDirectory: true)
        let fm = FileManager.default
        func writePart(_ relPath: String, _ xml: String) throws {
            let url = rawDir.appendingPathComponent(relPath)
            try fm.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data(xml.utf8).write(to: url, options: .atomic)
        }

        try writePart("[Content_Types].xml", """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">
          <Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>
          <Default Extension="xml" ContentType="application/xml"/>
          <Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/>
          <Override PartName="/xl/worksheets/sheet1.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/>
          <Override PartName="/xl/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.styles+xml"/>
          <Override PartName="/xl/theme/theme1.xml" ContentType="application/vnd.openxmlformats-officedocument.theme+xml"/>
        </Types>
        """)
        try writePart("_rels/.rels", """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
          <Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="xl/workbook.xml"/>
        </Relationships>
        """)
        try writePart("xl/workbook.xml", """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">
          <sheets>
            <sheet name="Roadmap" sheetId="1" r:id="rId1"/>
          </sheets>
        </workbook>
        """)
        try writePart("xl/_rels/workbook.xml.rels", """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
          <Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet1.xml"/>
          <Relationship Id="rId2" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles" Target="styles.xml"/>
          <Relationship Id="rId3" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/theme" Target="theme/theme1.xml"/>
        </Relationships>
        """)
        try writePart("xl/theme/theme1.xml", """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <a:theme xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" name="Office Theme">
          <a:themeElements>
            <a:clrScheme name="Office">
              <a:dk1><a:srgbClr val="000000"/></a:dk1>
              <a:lt1><a:srgbClr val="FFFFFF"/></a:lt1>
              <a:dk2><a:srgbClr val="44546A"/></a:dk2>
              <a:lt2><a:srgbClr val="E7E6E6"/></a:lt2>
              <a:accent1><a:srgbClr val="4472C4"/></a:accent1>
              <a:accent2><a:srgbClr val="ED7D31"/></a:accent2>
              <a:accent3><a:srgbClr val="A5A5A5"/></a:accent3>
              <a:accent4><a:srgbClr val="FFC000"/></a:accent4>
              <a:accent5><a:srgbClr val="5B9BD5"/></a:accent5>
              <a:accent6><a:srgbClr val="70AD47"/></a:accent6>
            </a:clrScheme>
          </a:themeElements>
        </a:theme>
        """)
        try writePart("xl/styles.xml", """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <styleSheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">
          <fonts count="3">
            <font><sz val="11"/><name val="Calibri"/></font>
            <font><b/><sz val="14"/><color theme="0"/><name val="Verdana"/></font>
            <font><sz val="12"/><color rgb="FF1F2937"/><name val="Georgia"/></font>
          </fonts>
          <fills count="3">
            <fill><patternFill patternType="none"/></fill>
            <fill><patternFill patternType="gray125"/></fill>
            <fill><patternFill patternType="solid"><fgColor theme="4"/><bgColor indexed="64"/></patternFill></fill>
          </fills>
          <borders count="2">
            <border><left/><right/><top/><bottom/><diagonal/></border>
            <border><left style="thin"/><right style="thin"/><top style="thin"/><bottom style="thin"/><diagonal/></border>
          </borders>
          <cellXfs count="3">
            <xf numFmtId="0" fontId="0" fillId="0" borderId="0"/>
            <xf numFmtId="0" fontId="1" fillId="2" borderId="1" applyFont="1" applyFill="1" applyBorder="1" applyAlignment="1"><alignment horizontal="center"/></xf>
            <xf numFmtId="14" fontId="2" fillId="0" borderId="1" applyNumberFormat="1" applyFont="1" applyBorder="1"/>
          </cellXfs>
        </styleSheet>
        """)
        try writePart("xl/worksheets/sheet1.xml", """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">
          <cols>
            <col min="1" max="1" width="24" customWidth="1"/>
          </cols>
          <sheetData>
            <row r="1" ht="26" customHeight="1">
              <c r="A1" s="1" t="inlineStr"><is><t>Header</t></is></c>
              <c r="B1" s="1" t="inlineStr"><is><t>Due Date</t></is></c>
            </row>
            <row r="2">
              <c r="A2" t="inlineStr"><is><t>Task A</t></is></c>
              <c r="B2" s="2"><v>46213</v></c>
            </row>
          </sheetData>
        </worksheet>
        """)

        let sourceURL = sandbox.appendingPathComponent("fidelity_source.xlsx")
        try OOXMLArchiveUtility.zip(directory: rawDir, to: sourceURL)

        var workbook = try XLSXDocumentEngine.load(from: sourceURL)
        #expect(workbook.sheets.count == 1)
        let loadedTable = workbook.sheets[0].table

        // Verify initial theme colors, borders, font, date display, column width & row height
        let headerStyle = try #require(loadedTable.styles[SpreadsheetCellCoord(row: 0, col: 0)])
        #expect(headerStyle.isBold == true)
        #expect(headerStyle.fontFamily == "Verdana")
        #expect(headerStyle.fontSize == 14)
        #expect(headerStyle.textColorHex?.uppercased() == "FFFFFF")
        #expect(headerStyle.fillColorHex?.uppercased() == "4472C4")
        #expect(headerStyle.hasBorders == true)
        #expect(headerStyle.alignment == .center)
        #expect(loadedTable.originalStyleIndices[SpreadsheetCellCoord(row: 0, col: 0)] == 1)

        let dateStyle = try #require(loadedTable.styles[SpreadsheetCellCoord(row: 1, col: 1)])
        #expect(dateStyle.numberFormat == .date)
        #expect(dateStyle.fontFamily == "Georgia")
        #expect(dateStyle.fontSize == 12)
        #expect(dateStyle.hasBorders == true)
        #expect(loadedTable.originalStyleIndices[SpreadsheetCellCoord(row: 1, col: 1)] == 2)
        #expect(loadedTable.value(at: 1, col: 1) == "2026-07-10")
        #expect(loadedTable.columnWidths[0] != nil)
        #expect(loadedTable.rowHeights[0] != nil)

        // Edit: write into previously empty Row 5 (row index 4), and restyle A2 (row 1, col 0)
        workbook.sheets[0].table.setValue("Added Row 5", at: 4, col: 0)
        workbook.sheets[0].table.styles[SpreadsheetCellCoord(row: 1, col: 0)] = SpreadsheetCellStyle(
            isBold: true,
            textColorHex: "DC2626",
            fillColorHex: "FEF3C7",
            fontFamily: "Arial",
            fontSize: 13
        )
        workbook.sheets[0].isModified = true

        let savedURL = sandbox.appendingPathComponent("fidelity_saved.xlsx")
        try XLSXDocumentEngine.save(workbook: workbook, to: savedURL)

        // Reload and verify (a) new row persisted, (b) untouched cells kept exact original s="..." & styles, (c) newly styled cell persisted
        let reloaded = try XLSXDocumentEngine.load(from: savedURL)
        let savedTable = reloaded.sheets[0].table

        #expect(savedTable.rows.count == 5)
        #expect(savedTable.value(at: 4, col: 0) == "Added Row 5")

        // Untouched A1 & B2 keep exact original style indices and fidelity
        #expect(savedTable.originalStyleIndices[SpreadsheetCellCoord(row: 0, col: 0)] == 1)
        let savedHeader = try #require(savedTable.styles[SpreadsheetCellCoord(row: 0, col: 0)])
        #expect(savedHeader.textColorHex?.uppercased() == "FFFFFF")
        #expect(savedHeader.fillColorHex?.uppercased() == "4472C4")
        #expect(savedHeader.fontFamily == "Verdana")
        #expect(savedHeader.fontSize == 14)
        #expect(savedHeader.hasBorders == true)

        #expect(savedTable.originalStyleIndices[SpreadsheetCellCoord(row: 1, col: 1)] == 2)
        let savedDateStyle = try #require(savedTable.styles[SpreadsheetCellCoord(row: 1, col: 1)])
        #expect(savedDateStyle.numberFormat == .date)
        #expect(savedDateStyle.fontFamily == "Georgia")
        #expect(savedDateStyle.hasBorders == true)
        #expect(savedTable.value(at: 1, col: 1) == "2026-07-10")

        // Newly styled A2 persisted via appended xl/styles.xml entries
        let savedEdited = try #require(savedTable.styles[SpreadsheetCellCoord(row: 1, col: 0)])
        #expect(savedEdited.isBold == true)
        #expect(savedEdited.textColorHex?.uppercased() == "DC2626")
        #expect(savedEdited.fillColorHex?.uppercased() == "FEF3C7")
        #expect(savedEdited.fontFamily == "Arial")
        #expect(savedEdited.fontSize == 13)
    }

    @Test("40. DOCXDocumentEngine preserves theme fonts/colors, asymmetric margins, dark tables, lists, images, and nested TOC fields on round-trip")
    @MainActor
    func test40_DOCXDocumentEngineFullFidelityLoadAndSaveRoundTrip() throws {
        let sandbox = try makeSandbox()
        defer { try? FileManager.default.removeItem(at: sandbox) }

        // Create a real valid 4x4 PNG in memory for word/media/badge.png
        let rep = try #require(NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: 4,
            pixelsHigh: 4,
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .deviceRGB,
            bytesPerRow: 0,
            bitsPerPixel: 0
        ))
        NSGraphicsContext.saveGraphicsState()
        if let ctx = NSGraphicsContext(bitmapImageRep: rep) {
            NSGraphicsContext.current = ctx
            NSColor.systemBlue.setFill()
            NSRect(x: 0, y: 0, width: 4, height: 4).fill()
        }
        NSGraphicsContext.restoreGraphicsState()
        let pngData = try #require(rep.representation(using: .png, properties: [:]))

        let rawDir = sandbox.appendingPathComponent("raw_fidelity_docx", isDirectory: true)
        let fm = FileManager.default
        func writePart(_ relPath: String, _ xml: String) throws {
            let url = rawDir.appendingPathComponent(relPath)
            try fm.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data(xml.utf8).write(to: url, options: .atomic)
        }
        let imgURL = rawDir.appendingPathComponent("word/media/badge.png")
        try fm.createDirectory(at: imgURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try pngData.write(to: imgURL, options: .atomic)

        try writePart("[Content_Types].xml", """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">
          <Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>
          <Default Extension="xml" ContentType="application/xml"/>
          <Default Extension="png" ContentType="image/png"/>
          <Override PartName="/word/document.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml"/>
          <Override PartName="/word/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.styles+xml"/>
          <Override PartName="/word/numbering.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.numbering+xml"/>
          <Override PartName="/word/theme/theme1.xml" ContentType="application/vnd.openxmlformats-officedocument.theme+xml"/>
        </Types>
        """)
        try writePart("_rels/.rels", """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
          <Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="word/document.xml"/>
        </Relationships>
        """)
        try writePart("word/_rels/document.xml.rels", """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
          <Relationship Id="rIdStyles" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles" Target="styles.xml"/>
          <Relationship Id="rIdNum" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/numbering" Target="numbering.xml"/>
          <Relationship Id="rIdTheme" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/theme" Target="theme/theme1.xml"/>
          <Relationship Id="rIdImg" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/image" Target="media/badge.png"/>
        </Relationships>
        """)
        try writePart("word/theme/theme1.xml", """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <a:theme xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" name="Custom Theme">
          <a:themeElements>
            <a:clrScheme name="CustomColors">
              <a:dk1><a:srgbClr val="000000"/></a:dk1>
              <a:lt1><a:srgbClr val="FFFFFF"/></a:lt1>
              <a:dk2><a:srgbClr val="334155"/></a:dk2>
              <a:lt2><a:srgbClr val="F1F5F9"/></a:lt2>
              <a:accent1><a:srgbClr val="1B4F72"/></a:accent1>
              <a:accent2><a:srgbClr val="B91C1C"/></a:accent2>
              <a:accent3><a:srgbClr val="64748B"/></a:accent3>
              <a:accent4><a:srgbClr val="D97706"/></a:accent4>
              <a:accent5><a:srgbClr val="0284C7"/></a:accent5>
              <a:accent6><a:srgbClr val="15803D"/></a:accent6>
              <a:hlink><a:srgbClr val="0563C1"/></a:hlink>
              <a:folHlink><a:srgbClr val="954F72"/></a:folHlink>
            </a:clrScheme>
            <a:fontScheme name="CustomFonts">
              <a:majorFont><a:latin typeface="Georgia"/></a:majorFont>
              <a:minorFont><a:latin typeface="Verdana"/></a:minorFont>
            </a:fontScheme>
          </a:themeElements>
        </a:theme>
        """)
        try writePart("word/styles.xml", """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <w:styles xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main">
          <w:docDefaults>
            <w:rPrDefault>
              <w:rPr>
                <w:rFonts w:asciiTheme="minorHAnsi" w:hAnsiTheme="minorHAnsi"/>
                <w:sz w:val="22"/>
              </w:rPr>
            </w:rPrDefault>
          </w:docDefaults>
          <w:style w:type="paragraph" w:default="1" w:styleId="Normal">
            <w:name w:val="Normal"/>
          </w:style>
          <w:style w:type="paragraph" w:styleId="Heading1">
            <w:name w:val="heading 1"/>
            <w:basedOn w:val="Normal"/>
            <w:rPr>
              <w:rFonts w:ascii="+mj-lt" w:hAnsi="+mj-lt"/>
              <w:b/>
              <w:color w:themeColor="accent1"/>
              <w:sz w:val="36"/>
            </w:rPr>
          </w:style>
        </w:styles>
        """)
        try writePart("word/numbering.xml", """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <w:numbering xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main">
          <w:abstractNum w:abstractNumId="1">
            <w:lvl w:ilvl="0">
              <w:start w:val="1"/>
              <w:numFmt w:val="bullet"/>
              <w:lvlText w:val="•"/>
              <w:pPr><w:ind w:left="720" w:hanging="360"/></w:pPr>
            </w:lvl>
          </w:abstractNum>
          <w:num w:numId="1">
            <w:abstractNumId w:val="1"/>
          </w:num>
        </w:numbering>
        """)
        try writePart("word/document.xml", """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <w:document xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main"
                    xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships"
                    xmlns:wp="http://schemas.openxmlformats.org/drawingml/2006/wordprocessingDrawing"
                    xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main"
                    xmlns:pic="http://schemas.openxmlformats.org/drawingml/2006/picture">
          <w:body>
            <w:p>
              <w:pPr><w:pStyle w:val="Heading1"/></w:pPr>
              <w:r><w:t>Architecture Review</w:t></w:r>
            </w:p>
            <w:p>
              <w:pPr>
                <w:numPr><w:ilvl w:val="0"/><w:numId w:val="1"/></w:numPr>
              </w:pPr>
              <w:r><w:t>Bullet Item One</w:t></w:r>
            </w:p>
            <w:p>
              <w:r><w:fldChar w:fldCharType="begin"/></w:r>
              <w:r><w:instrText xml:space="preserve"> HYPERLINK "https://example.com/section-1" </w:instrText></w:r>
              <w:r><w:fldChar w:fldCharType="separate"/></w:r>
              <w:r><w:t>Section One Title</w:t></w:r>
              <w:r><w:tab/></w:r>
              <w:r><w:fldChar w:fldCharType="begin"/></w:r>
              <w:r><w:instrText xml:space="preserve"> PAGEREF _Toc123 \\h </w:instrText></w:r>
              <w:r><w:fldChar w:fldCharType="separate"/></w:r>
              <w:r><w:t>12</w:t></w:r>
              <w:r><w:fldChar w:fldCharType="end"/></w:r>
              <w:r><w:fldChar w:fldCharType="end"/></w:r>
            </w:p>
            <w:tbl>
              <w:tblPr>
                <w:tblBorders>
                  <w:top w:val="single" w:sz="8" w:color="CBD5E1"/>
                  <w:left w:val="single" w:sz="8" w:color="CBD5E1"/>
                  <w:bottom w:val="single" w:sz="8" w:color="CBD5E1"/>
                  <w:right w:val="single" w:sz="8" w:color="CBD5E1"/>
                  <w:insideH w:val="single" w:sz="4" w:color="CBD5E1"/>
                  <w:insideV w:val="single" w:sz="4" w:color="CBD5E1"/>
                </w:tblBorders>
              </w:tblPr>
              <w:tblGrid>
                <w:gridCol w:w="4500"/>
                <w:gridCol w:w="4500"/>
              </w:tblGrid>
              <w:tr>
                <w:tc>
                  <w:tcPr><w:shd w:val="clear" w:fill="1E293B"/></w:tcPr>
                  <w:p><w:r><w:t>Dark Header</w:t></w:r></w:p>
                </w:tc>
                <w:tc>
                  <w:tcPr><w:shd w:val="clear" w:fill="FFFFFF"/></w:tcPr>
                  <w:p><w:r><w:t>Metric 99</w:t></w:r></w:p>
                </w:tc>
              </w:tr>
            </w:tbl>
            <w:p>
              <w:r>
                <w:drawing>
                  <wp:inline>
                    <wp:extent cx="914400" cy="457200"/>
                    <a:graphic>
                      <a:graphicData uri="http://schemas.openxmlformats.org/drawingml/2006/picture">
                        <pic:pic>
                          <pic:blipFill><a:blip r:embed="rIdImg"/></pic:blipFill>
                        </pic:pic>
                      </a:graphicData>
                    </a:graphic>
                  </wp:inline>
                </w:drawing>
              </w:r>
            </w:p>
            <w:sectPr>
              <w:pgSz w:w="11906" w:h="16838"/>
              <w:pgMar w:top="1080" w:right="720" w:bottom="1440" w:left="1800"/>
            </w:sectPr>
          </w:body>
        </w:document>
        """)

        let sourceURL = sandbox.appendingPathComponent("fidelity_source.docx")
        try OOXMLArchiveUtility.zip(directory: rawDir, to: sourceURL)

        // 1) Load and verify exact page layout, themes, styles, dark-cell ink, list, image, and nested TOC field
        let loaded = try DOCXDocumentEngine.load(url: sourceURL)
        #expect(abs(loaded.pageLayout.pageWidthPt - 595.3) < 0.2)
        #expect(abs(loaded.pageLayout.pageHeightPt - 841.9) < 0.2)
        #expect(abs(loaded.pageLayout.marginTopPt - 54.0) < 0.2)
        #expect(abs(loaded.pageLayout.marginRightPt - 36.0) < 0.2)
        #expect(abs(loaded.pageLayout.marginBottomPt - 72.0) < 0.2)
        #expect(abs(loaded.pageLayout.marginLeftPt - 90.0) < 0.2)
        #expect(loaded.themeFonts.majorLatin == "Georgia")
        #expect(loaded.themeFonts.minorLatin == "Verdana")

        let text = loaded.attributedString.string as NSString
        // Heading1: +mj-lt -> Georgia, 18pt, accent1 -> 1B4F72
        let headingRange = text.range(of: "Architecture Review")
        #expect(headingRange.location != NSNotFound)
        let headingAttrs = loaded.attributedString.attributes(at: headingRange.location, effectiveRange: nil)
        #expect((headingAttrs[.docxOriginalFontFamily] as? String) == "Georgia")
        let headingFont = try #require(headingAttrs[.font] as? NSFont)
        #expect(abs(headingFont.pointSize - 18.0) < 0.5)
        let headingColor = try #require(headingAttrs[.foregroundColor] as? NSColor)
        #expect(DOCXDocumentEngine.hexRGBCompositedOverWhite(from: headingColor)?.uppercased() == "1B4F72")

        // List item prefix
        #expect(loaded.attributedString.string.contains("•"))
        #expect(loaded.attributedString.string.contains("Bullet Item One"))

        // Nested TOC HYPERLINK + PAGEREF field: instrText hidden, display text & link preserved across both runs
        #expect(!loaded.attributedString.string.contains("HYPERLINK"))
        #expect(!loaded.attributedString.string.contains("PAGEREF"))
        #expect(!loaded.attributedString.string.contains("_Toc123"))
        let tocTitleRange = text.range(of: "Section One Title")
        let tocPageRange = text.range(of: "12")
        #expect(tocTitleRange.location != NSNotFound)
        #expect(tocPageRange.location != NSNotFound)
        let tocTitleLink = loaded.attributedString.attribute(.link, at: tocTitleRange.location, effectiveRange: nil)
        let tocPageLink = loaded.attributedString.attribute(.link, at: tocPageRange.location, effectiveRange: nil)
        #expect((tocTitleLink as? URL)?.absoluteString == "https://example.com/section-1" || (tocTitleLink as? String) == "https://example.com/section-1")
        #expect((tocPageLink as? URL)?.absoluteString == "https://example.com/section-1" || (tocPageLink as? String) == "https://example.com/section-1")

        // Dark table cell: NSTextTableBlock present, dark background 1E293B, auto contrast light ink (luminance > 0.7)
        let darkCellRange = text.range(of: "Dark Header")
        #expect(darkCellRange.location != NSNotFound)
        let darkCellAttrs = loaded.attributedString.attributes(at: darkCellRange.location, effectiveRange: nil)
        let darkParagraph = try #require(darkCellAttrs[.paragraphStyle] as? NSParagraphStyle)
        let darkBlock = try #require(darkParagraph.textBlocks.first as? NSTextTableBlock)
        let darkBg = try #require(darkBlock.backgroundColor)
        #expect(DOCXDocumentEngine.hexRGBCompositedOverWhite(from: darkBg)?.uppercased() == "1E293B")
        let darkInk = try #require(darkCellAttrs[.foregroundColor] as? NSColor)
        let darkInkLum = try #require(DOCXDocumentEngine.perceivedLuminance(of: darkInk))
        #expect(darkInkLum > 0.7, "Expected light contrast ink on dark table cell, got luminance \(darkInkLum)")

        // Embedded NSTextAttachment image
        var loadedAttachmentCount = 0
        loaded.attributedString.enumerateAttribute(.attachment, in: NSRange(location: 0, length: loaded.attributedString.length)) { value, _, _ in
            if let att = value as? NSTextAttachment, att.image != nil || att.fileWrapper?.regularFileContents != nil {
                loadedAttachmentCount += 1
            }
        }
        #expect(loadedAttachmentCount >= 1)

        // 2) Lossless save -> reload round-trip preserving margins, fonts, colors, table, hyperlink, and image
        let savedURL = sandbox.appendingPathComponent("fidelity_saved.docx")
        try DOCXDocumentEngine.save(
            attributedString: loaded.attributedString,
            pageLayout: loaded.pageLayout,
            themeFonts: loaded.themeFonts,
            sourceURL: sourceURL,
            to: savedURL
        )

        let reloaded = try DOCXDocumentEngine.load(url: savedURL)
        #expect(abs(reloaded.pageLayout.pageWidthPt - 595.3) < 0.5)
        #expect(abs(reloaded.pageLayout.marginTopPt - 54.0) < 0.5)
        #expect(abs(reloaded.pageLayout.marginRightPt - 36.0) < 0.5)
        #expect(abs(reloaded.pageLayout.marginBottomPt - 72.0) < 0.5)
        #expect(abs(reloaded.pageLayout.marginLeftPt - 90.0) < 0.5)

        let reloadedText = reloaded.attributedString.string as NSString
        let reloadedHeadingRange = reloadedText.range(of: "Architecture Review")
        #expect(reloadedHeadingRange.location != NSNotFound)
        let reloadedHeadingAttrs = reloaded.attributedString.attributes(at: reloadedHeadingRange.location, effectiveRange: nil)
        #expect((reloadedHeadingAttrs[.docxOriginalFontFamily] as? String) == "Georgia")
        let reloadedHeadingColor = try #require(reloadedHeadingAttrs[.foregroundColor] as? NSColor)
        #expect(DOCXDocumentEngine.hexRGBCompositedOverWhite(from: reloadedHeadingColor)?.uppercased() == "1B4F72")

        let reloadedDarkRange = reloadedText.range(of: "Dark Header")
        #expect(reloadedDarkRange.location != NSNotFound)
        let reloadedDarkAttrs = reloaded.attributedString.attributes(at: reloadedDarkRange.location, effectiveRange: nil)
        let reloadedDarkPara = try #require(reloadedDarkAttrs[.paragraphStyle] as? NSParagraphStyle)
        let reloadedDarkBlock = try #require(reloadedDarkPara.textBlocks.first as? NSTextTableBlock)
        let reloadedDarkBg = try #require(reloadedDarkBlock.backgroundColor)
        #expect(DOCXDocumentEngine.hexRGBCompositedOverWhite(from: reloadedDarkBg)?.uppercased() == "1E293B")
        let reloadedDarkInk = try #require(reloadedDarkAttrs[.foregroundColor] as? NSColor)
        #expect((DOCXDocumentEngine.perceivedLuminance(of: reloadedDarkInk) ?? 0) > 0.7)

        let reloadedTocRange = reloadedText.range(of: "Section One Title")
        #expect(reloadedTocRange.location != NSNotFound)
        let reloadedTocLink = reloaded.attributedString.attribute(.link, at: reloadedTocRange.location, effectiveRange: nil)
        #expect((reloadedTocLink as? URL)?.absoluteString == "https://example.com/section-1" || (reloadedTocLink as? String) == "https://example.com/section-1")

        var reloadedAttachmentCount = 0
        reloaded.attributedString.enumerateAttribute(.attachment, in: NSRange(location: 0, length: reloaded.attributedString.length)) { value, _, _ in
            if let att = value as? NSTextAttachment, att.image != nil || att.fileWrapper?.regularFileContents != nil {
                reloadedAttachmentCount += 1
            }
        }
        #expect(reloadedAttachmentCount >= 1)
    }

    // MARK: - 12. White Office/Drive Ribbon, Ruler, Double-Click Drive & Pro Engine Tests (4 tests)

    @Test("41. OfficePreferences persists ribbon style, Word ruler settings, and per-type Double-Click to Google Drive rules")
    @MainActor
    func test41_OfficePreferencesRibbonRulerAndDoubleClickGoogleDrive() throws {
        let suiteName = "com.macfileexplorer.test.officeprefs.v303.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let prefs = OfficePreferences(defaults: defaults)
        #expect(prefs.ribbonVisualStyle == .microsoftOffice)
        #expect(prefs.wordShowRuler == true)
        #expect(prefs.wordRulerUnit == .centimeters)
        #expect(prefs.doubleClickOpensInGoogleDrive == false)
        #expect(prefs.doubleClickDriveWord == true)
        #expect(prefs.doubleClickDriveExcel == true)
        #expect(prefs.doubleClickDrivePowerPoint == true)
        #expect(prefs.doubleClickDrivePDF == true)
        #expect(prefs.isDefaultConfiguration == true)

        // When master switch is OFF, double-click never redirects to Drive
        let docxURL = URL(fileURLWithPath: "/tmp/report.docx")
        let xlsxURL = URL(fileURLWithPath: "/tmp/budget.xlsx")
        let csvURL = URL(fileURLWithPath: "/tmp/data.csv")
        let pptxURL = URL(fileURLWithPath: "/tmp/slides.pptx")
        let pdfURL = URL(fileURLWithPath: "/tmp/contract.pdf")
        let pngURL = URL(fileURLWithPath: "/tmp/photo.png")
        let txtURL = URL(fileURLWithPath: "/tmp/notes.txt")

        #expect(prefs.shouldOpenInGoogleDriveOnDoubleClick(url: docxURL) == false)
        #expect(prefs.shouldOpenInGoogleDriveOnDoubleClick(url: pdfURL) == false)

        // Enable master switch & switch ribbon/ruler settings
        prefs.ribbonVisualStyle = .googleDrive
        prefs.wordShowRuler = false
        prefs.wordRulerUnit = .inches
        prefs.doubleClickOpensInGoogleDrive = true
        #expect(prefs.isDefaultConfiguration == false)

        // Positive cases across all 4 supported categories
        #expect(prefs.shouldOpenInGoogleDriveOnDoubleClick(url: docxURL) == true)
        #expect(prefs.shouldOpenInGoogleDriveOnDoubleClick(url: xlsxURL) == true)
        #expect(prefs.shouldOpenInGoogleDriveOnDoubleClick(url: csvURL) == true)
        #expect(prefs.shouldOpenInGoogleDriveOnDoubleClick(url: pptxURL) == true)
        #expect(prefs.shouldOpenInGoogleDriveOnDoubleClick(url: pdfURL) == true)

        // Negative cases: non-Office/PDF files never redirect
        #expect(prefs.shouldOpenInGoogleDriveOnDoubleClick(url: pngURL) == false)
        #expect(prefs.shouldOpenInGoogleDriveOnDoubleClick(url: txtURL) == false)

        // Per-category toggles respected independently
        prefs.doubleClickDrivePDF = false
        prefs.doubleClickDriveExcel = false
        #expect(prefs.shouldOpenInGoogleDriveOnDoubleClick(url: pdfURL) == false)
        #expect(prefs.shouldOpenInGoogleDriveOnDoubleClick(url: xlsxURL) == false)
        #expect(prefs.shouldOpenInGoogleDriveOnDoubleClick(url: csvURL) == false)
        #expect(prefs.shouldOpenInGoogleDriveOnDoubleClick(url: docxURL) == true)
        #expect(prefs.shouldOpenInGoogleDriveOnDoubleClick(url: pptxURL) == true)

        // Persistence across fresh instance backed by the same UserDefaults suite
        let reloaded = OfficePreferences(defaults: defaults)
        #expect(reloaded.ribbonVisualStyle == .googleDrive)
        #expect(reloaded.wordShowRuler == false)
        #expect(reloaded.wordRulerUnit == .inches)
        #expect(reloaded.doubleClickOpensInGoogleDrive == true)
        #expect(reloaded.doubleClickDrivePDF == false)
        #expect(reloaded.doubleClickDriveExcel == false)

        // Reset restores defaults cleanly
        reloaded.resetToDefaults()
        #expect(reloaded.ribbonVisualStyle == .microsoftOffice)
        #expect(reloaded.wordShowRuler == true)
        #expect(reloaded.wordRulerUnit == .centimeters)
        #expect(reloaded.doubleClickOpensInGoogleDrive == false)
        #expect(reloaded.doubleClickDrivePDF == true)

        // Google Workspace file icons (Docs, Sheets, Slides, Drive PDF)
        #expect(FileIconProvider.shared.googleWorkspaceIcon(forExtension: "docx", size: 24) != nil)
        #expect(FileIconProvider.shared.googleWorkspaceIcon(forExtension: "xlsx", size: 24) != nil)
        #expect(FileIconProvider.shared.googleWorkspaceIcon(forExtension: "pptx", size: 24) != nil)
        #expect(FileIconProvider.shared.googleWorkspaceIcon(forExtension: "pdf", size: 24) != nil)
        #expect(FileIconProvider.shared.googleWorkspaceIcon(forExtension: "txt", size: 24) == nil)
        let savedMaster = OfficePreferences.shared.doubleClickOpensInGoogleDrive
        let savedWord = OfficePreferences.shared.doubleClickDriveWord
        let savedExcel = OfficePreferences.shared.doubleClickDriveExcel
        let savedPPT = OfficePreferences.shared.doubleClickDrivePowerPoint
        defer {
            OfficePreferences.shared.doubleClickOpensInGoogleDrive = savedMaster
            OfficePreferences.shared.doubleClickDriveWord = savedWord
            OfficePreferences.shared.doubleClickDriveExcel = savedExcel
            OfficePreferences.shared.doubleClickDrivePowerPoint = savedPPT
        }
        OfficePreferences.shared.doubleClickOpensInGoogleDrive = true
        OfficePreferences.shared.doubleClickDriveWord = true
        OfficePreferences.shared.doubleClickDriveExcel = true
        OfficePreferences.shared.doubleClickDrivePowerPoint = false
        #expect(FileIconProvider.shared.googleWorkspaceIconIfConfigured(for: docxURL, size: 24) != nil)
        #expect(FileIconProvider.shared.googleWorkspaceIconIfConfigured(for: xlsxURL, size: 24) != nil)
        #expect(FileIconProvider.shared.googleWorkspaceIconIfConfigured(for: pptxURL, size: 24) == nil)
        #expect(reloaded.isDefaultConfiguration == true)
    }

    @Test("42. DOCXDocumentEngine resolves Office fonts and persists updated margins, headers/footers, and multi-column layout")
    @MainActor
    func test42_DOCXDocumentEngineOfficeFontsMarginsHeadersFootersAndColumns() throws {
        let sandbox = try makeSandbox()
        defer { try? FileManager.default.removeItem(at: sandbox) }

        // 1) Office font metric-compatible resolution
        for family in ["Calibri", "Aptos", "Cambria", "Segoe UI", "Consolas"] {
            let font = DOCXDocumentEngine.resolveNSFont(family: family, size: 12, bold: true, italic: false)
            #expect(abs(font.pointSize - 12.0) < 0.5, "Expected 12pt resolved NSFont for \(family)")
        }

        // 2) Create & save .docx with custom asymmetric margins, header, footer, watermark, and 2-column layout
        let bodyAttrs: [NSAttributedString.Key: Any] = [
            .font: DOCXDocumentEngine.resolveNSFont(family: "Calibri", size: 12, bold: false, italic: false),
            .docxOriginalFontFamily: "Calibri",
            .foregroundColor: NSColor.black
        ]
        let content = NSAttributedString(
            string: "Quarterly Strategy Brief\nSecond paragraph inside multi-column document.",
            attributes: bodyAttrs
        )
        let customLayout = DOCXPageLayout(
            pageWidthPt: 612,
            pageHeightPt: 792,
            marginTopPt: 60,
            marginRightPt: 54,
            marginBottomPt: 64,
            marginLeftPt: 108,
            isLandscape: false,
            headerText: "Confidential Board Memo",
            footerText: "Page Footer 2026",
            columnCount: 2,
            watermarkText: "DRAFT"
        )
        let docURL = sandbox.appendingPathComponent("columns_headers_margins.docx")
        try DOCXDocumentEngine.save(
            attributedString: content,
            pageLayout: customLayout,
            themeFonts: DOCXThemeFonts(majorLatin: "Aptos", minorLatin: "Calibri"),
            sourceURL: nil,
            to: docURL
        )

        let loaded = try DOCXDocumentEngine.load(url: docURL)
        #expect(abs(loaded.pageLayout.marginLeftPt - 108.0) < 0.5)
        #expect(abs(loaded.pageLayout.marginRightPt - 54.0) < 0.5)
        #expect(abs(loaded.pageLayout.marginTopPt - 60.0) < 0.5)
        #expect(abs(loaded.pageLayout.marginBottomPt - 64.0) < 0.5)
        #expect(loaded.pageLayout.columnCount == 2)
        #expect(loaded.pageLayout.headerText?.contains("Confidential Board Memo") == true)
        #expect(loaded.pageLayout.footerText?.contains("Page Footer 2026") == true)

        // Verify original Calibri family metadata survived round-trip
        let textNS = loaded.attributedString.string as NSString
        let range = textNS.range(of: "Quarterly Strategy Brief")
        #expect(range.location != NSNotFound)
        let savedFamily = loaded.attributedString.attribute(.docxOriginalFontFamily, at: range.location, effectiveRange: nil) as? String
        #expect(savedFamily == "Calibri")
    }

    @Test("43. CSVDocumentEngine & XLSXDocumentEngine support merges, borders, split/fill/stats/conditionals, and full XLSX round-trip")
    func test43_SpreadsheetProHelpersAndXLSXRoundTrip() throws {
        let sandbox = try makeSandbox()
        defer { try? FileManager.default.removeItem(at: sandbox) }

        // 1) Model helpers: merge/unmerge, borders, splitColumnToColumns, seriesFillDown, duplicates, conditionals, stats, adjustDecimals
        var table = SpreadsheetTableData(
            sheetName: "Overview",
            rows: [
                ["FullName", "Metric", "Series"],
                ["Ada,Lovelace", "10", "1"],
                ["Alan,Turing", "-5", "2"],
                ["Grace,Hopper", "10", ""],
                ["Linus,Torvalds", "30", ""]
            ]
        )

        // Merge & unmerge
        let mergeRange = SpreadsheetCellRange(startRow: 0, startCol: 0, endRow: 0, endCol: 1)
        #expect(table.mergeCells(in: mergeRange) == true)
        #expect(table.mergedRanges.contains(mergeRange))
        #expect(table.unmergeCells(overlapping: mergeRange) == 1)
        #expect(table.mergedRanges.isEmpty)

        // Re-apply a merge to test XLSX persistence later
        let titleMerge = SpreadsheetCellRange(startRow: 0, startCol: 0, endRow: 0, endCol: 1)
        _ = table.mergeCells(in: titleMerge)

        // Border preset
        let borderedCoords: Set<SpreadsheetCellCoord> = [
            SpreadsheetCellCoord(row: 1, col: 1),
            SpreadsheetCellCoord(row: 2, col: 1)
        ]
        table.applyBorderPreset(.topAndDoubleBottom, to: borderedCoords, colorHex: "1E3A8A")
        #expect(table.styles[SpreadsheetCellCoord(row: 1, col: 1)]?.borders?.top == .thin)
        #expect(table.styles[SpreadsheetCellCoord(row: 2, col: 1)]?.borders?.bottom == .double)

        // Series fill down (1, 2 -> 3, 4)
        let seriesCoords: Set<SpreadsheetCellCoord> = [
            SpreadsheetCellCoord(row: 1, col: 2),
            SpreadsheetCellCoord(row: 2, col: 2),
            SpreadsheetCellCoord(row: 3, col: 2),
            SpreadsheetCellCoord(row: 4, col: 2)
        ]
        let filled = table.seriesFillDown(in: seriesCoords)
        #expect(filled == 2)
        #expect(table.value(at: 3, col: 2) == "3")
        #expect(table.value(at: 4, col: 2) == "4")

        // Duplicates & conditional overlays
        let metricCoords = (1...4).map { SpreadsheetCellCoord(row: $0, col: 1) }
        let dupes = table.duplicateCoords(in: metricCoords)
        #expect(dupes.contains(SpreadsheetCellCoord(row: 1, col: 1)))
        #expect(dupes.contains(SpreadsheetCellCoord(row: 3, col: 1)))
        #expect(!dupes.contains(SpreadsheetCellCoord(row: 2, col: 1)))

        table.conditionalRules = [
            SpreadsheetConditionalRule(kind: .positiveNegative, columnIndex: 1)
        ]
        let overlays = table.evaluateConditionalOverlays(startRow: 1)
        #expect(overlays[SpreadsheetCellCoord(row: 1, col: 1)] != nil)
        #expect(overlays[SpreadsheetCellCoord(row: 2, col: 1)] != nil)
        #expect(overlays[SpreadsheetCellCoord(row: 1, col: 1)]?.fillHex != overlays[SpreadsheetCellCoord(row: 2, col: 1)]?.fillHex)

        // Advanced stats & adjustDecimals
        let advStats = SpreadsheetTableData.computeAdvancedStats(for: ["10", "-5", "10", "30"])
        #expect(advStats.numericCount == 4)
        #expect(advStats.uniqueCount == 3)
        #expect(abs(advStats.sum - 45.0) < 0.001)
        #expect(abs(advStats.median - 10.0) < 0.001)
        #expect(advStats.stdDev > 0)
        #expect(SpreadsheetNumberFormat.adjustDecimals(raw: "12.5", delta: 1) == "12.50")
        #expect(SpreadsheetNumberFormat.adjustDecimals(raw: "12.50", delta: -1) == "12.5")

        // Split column to columns on a copy
        var splitTable = SpreadsheetTableData(rows: [["Name"], ["Ada,Lovelace"], ["Alan,Turing"]])
        let addedCols = splitTable.splitColumnToColumns(colIdx: 0, delimiter: ",", startRow: 1)
        #expect(addedCols == 1)
        #expect(splitTable.value(at: 1, col: 0) == "Ada")
        #expect(splitTable.value(at: 1, col: 1) == "Lovelace")

        // 2) Full XLSX round-trip: freeze panes, merged ranges, borders, tabColor, protection, hyperlinks, notes, structural sheet edits
        table.frozenRows = 1
        table.frozenColumns = 1
        table.tabColorHex = "107C41"
        table.isProtected = true
        table.hyperlinks[SpreadsheetCellCoord(row: 1, col: 0)] = "https://example.com/ada"
        table.notes[SpreadsheetCellCoord(row: 2, col: 1)] = "Verify negative adjustment"

        let initialURL = sandbox.appendingPathComponent("pro_features_initial.xlsx")
        let initialWB = XLSXWorkbookModel(
            sourceURL: initialURL,
            sheets: [
                XLSXSheetModel(
                    name: "Overview",
                    archivePath: "xl/worksheets/sheet1.xml",
                    table: table,
                    isModified: true
                )
            ]
        )
        try XLSXDocumentEngine.createNew(workbook: initialWB, to: initialURL)

        var loadedWB = try XLSXDocumentEngine.load(from: initialURL)
        #expect(loadedWB.sheets.count == 1)
        let s0 = loadedWB.sheets[0].table
        #expect(s0.frozenRows == 1)
        #expect(s0.frozenColumns == 1)
        #expect(s0.mergedRanges.contains(titleMerge))
        #expect(s0.tabColorHex?.uppercased() == "107C41")
        #expect(s0.isProtected == true)
        #expect(s0.hyperlinks[SpreadsheetCellCoord(row: 1, col: 0)] == "https://example.com/ada")
        #expect(s0.notes[SpreadsheetCellCoord(row: 2, col: 1)]?.contains("Verify negative adjustment") == true)
        #expect(s0.styles[SpreadsheetCellCoord(row: 2, col: 1)]?.borders?.bottom == .double)

        // Structural sheet edit: rename Sheet 1 & append a new Sheet 2 via save(workbook:to:)
        loadedWB.sheets[0].name = "Renamed Main"
        loadedWB.sheets[0].isModified = true
        loadedWB.sheets.append(
            XLSXSheetModel(
                name: "Summary Tab",
                archivePath: "xl/worksheets/sheet2.xml",
                table: SpreadsheetTableData(sheetName: "Summary Tab", rows: [["KPI", "Value"], ["ARR", "500"]]),
                isModified: true
            )
        )
        loadedWB.hasStructuralSheetChanges = true

        let resavedURL = sandbox.appendingPathComponent("pro_features_resaved.xlsx")
        try XLSXDocumentEngine.save(workbook: loadedWB, to: resavedURL)

        let reloadedWB = try XLSXDocumentEngine.load(from: resavedURL)
        #expect(reloadedWB.sheets.count == 2)
        #expect(reloadedWB.sheets[0].name == "Renamed Main")
        #expect(reloadedWB.sheets[1].name == "Summary Tab")
        #expect(reloadedWB.sheets[1].table.value(at: 1, col: 1) == "500")
        #expect(reloadedWB.sheets[0].table.frozenRows == 1)
        #expect(reloadedWB.sheets[0].table.mergedRanges.contains(titleMerge))
        #expect(reloadedWB.sheets[0].table.isProtected == true)
        #expect(reloadedWB.sheets[0].table.hyperlinks[SpreadsheetCellCoord(row: 1, col: 0)] == "https://example.com/ada")
        #expect(reloadedWB.sheets[0].table.notes[SpreadsheetCellCoord(row: 2, col: 1)]?.contains("Verify negative adjustment") == true)
    }

    @Test("44. PPTXDocumentEngine persists shapes, rotation, gradients, transitions, hidden slides, sections, mini tables, and Office fonts")
    func test44_PPTXDocumentEngineProFeaturesRoundTrip() throws {
        let sandbox = try makeSandbox()
        defer { try? FileManager.default.removeItem(at: sandbox) }

        // Minimal 1-slide base .pptx archive
        let rawDir = sandbox.appendingPathComponent("raw_pro_pptx", isDirectory: true)
        let fm = FileManager.default
        func writePart(_ relPath: String, _ xml: String) throws {
            let url = rawDir.appendingPathComponent(relPath)
            try fm.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data(xml.utf8).write(to: url, options: .atomic)
        }
        try writePart("[Content_Types].xml", """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">
          <Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>
          <Default Extension="xml" ContentType="application/xml"/>
          <Override PartName="/ppt/presentation.xml" ContentType="application/vnd.openxmlformats-officedocument.presentationml.presentation.main+xml"/>
          <Override PartName="/ppt/slides/slide1.xml" ContentType="application/vnd.openxmlformats-officedocument.presentationml.slide+xml"/>
        </Types>
        """)
        try writePart("_rels/.rels", """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
          <Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="ppt/presentation.xml"/>
        </Relationships>
        """)
        try writePart("ppt/presentation.xml", """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <p:presentation xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships" xmlns:p="http://schemas.openxmlformats.org/presentationml/2006/main">
          <p:sldIdLst><p:sldId id="256" r:id="rId1"/></p:sldIdLst>
          <p:sldSz cx="9144000" cy="5143500"/>
        </p:presentation>
        """)
        try writePart("ppt/_rels/presentation.xml.rels", """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
          <Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/slide" Target="slides/slide1.xml"/>
        </Relationships>
        """)
        try writePart("ppt/slides/slide1.xml", """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <p:sld xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships" xmlns:p="http://schemas.openxmlformats.org/presentationml/2006/main">
          <p:cSld>
            <p:spTree>
              <p:nvGrpSpPr><p:cNvPr id="1" name=""/><p:cNvGrpSpPr/><p:nvPr/></p:nvGrpSpPr>
              <p:grpSpPr><a:xfrm><a:off x="0" y="0"/><a:ext cx="0" cy="0"/><a:chOff x="0" y="0"/><a:chExt cx="0" cy="0"/></a:xfrm></p:grpSpPr>
              <p:sp>
                <p:nvSpPr><p:cNvPr id="2" name="Title 1"/><p:cNvSpPr/><p:nvPr><p:ph type="title"/></p:nvPr></p:nvSpPr>
                <p:spPr><a:xfrm><a:off x="457200" y="274638"/><a:ext cx="8229600" cy="1143000"/></a:xfrm></p:spPr>
                <p:txBody><a:bodyPr/><a:lstStyle/><a:p><a:r><a:rPr lang="en-US" sz="2800"><a:latin typeface="Calibri"/></a:rPr><a:t>Executive Deck</a:t></a:r></a:p></p:txBody>
              </p:sp>
            </p:spTree>
          </p:cSld>
        </p:sld>
        """)

        let sourcePPTX = sandbox.appendingPathComponent("pro_deck_source.pptx")
        try OOXMLArchiveUtility.zip(directory: rawDir, to: sourcePPTX)

        var deck = try PPTXDocumentEngine.load(from: sourcePPTX)
        #expect(deck.slides.count == 1)
        #expect(deck.slides[0].textBoxes.first?.fontFamily == "Calibri")

        // Mutate Slide 1: Office font Aptos, rotated roundedRectangle shape, gradient background, fade transition, section header, hidden flag, and mini table
        deck.slides[0].textBoxes[0].fontFamily = "Aptos"
        deck.slides[0].textBoxes.append(
            PPTXTextBox(
                normRect: CGRect(x: 0.10, y: 0.30, width: 0.35, height: 0.20),
                text: "Key Milestone",
                fontFamily: "Calibri",
                fontSizePt: 16,
                isBold: true,
                textColorHex: "FFFFFF",
                fillColorHex: "1D4ED8",
                didModifyFill: true,
                shapeKind: .roundedRectangle,
                borderColorHex: "93C5FD",
                borderWidthPt: 2,
                rotationDegrees: 15,
                didModifyStyleOrGeometry: true
            )
        )
        deck.slides[0].gradientBackground = PPTXGradientBackground(startHex: "0F172A", endHex: "1E3A8A", angleDegrees: 135)
        deck.slides[0].didModifyBackground = true
        deck.slides[0].transition = .fade
        deck.slides[0].isHidden = true
        deck.slides[0].sectionTitle = "Executive Summary"
        deck.slides[0].tables.append(
            PPTXSlideTable(
                normRect: CGRect(x: 0.50, y: 0.30, width: 0.42, height: 0.35),
                rows: [["Quarter", "Revenue"], ["Q3", "$1.2M"], ["Q4", "$1.8M"]],
                headerFillHex: "1D4ED8",
                fontFamily: "Calibri",
                isNewlyAdded: true
            )
        )
        deck.slides[0].isModified = true

        let savedPPTX = sandbox.appendingPathComponent("pro_deck_saved.pptx")
        try PPTXDocumentEngine.save(presentation: deck, to: savedPPTX)

        let reloaded = try PPTXDocumentEngine.load(from: savedPPTX)
        #expect(reloaded.slides.count == 1)
        let s = reloaded.slides[0]
        #expect(s.isHidden == true)
        #expect(s.transition == .fade)
        #expect(s.sectionTitle == "Executive Summary")
        #expect(s.gradientBackground?.startHex.uppercased() == "0F172A")
        #expect(s.gradientBackground?.endHex.uppercased() == "1E3A8A")
        #expect(s.textBoxes.first?.fontFamily == "Aptos")

        let reloadedShape = try #require(s.textBoxes.first(where: { $0.text.contains("Key Milestone") }))
        #expect(reloadedShape.shapeKind == .roundedRectangle)
        #expect(reloadedShape.fontFamily == "Calibri")
        #expect(abs(reloadedShape.rotationDegrees - 15.0) < 1.0)

        let reloadedTable = try #require(s.tables.first)
        #expect(reloadedTable.rowCount == 3)
        #expect(reloadedTable.rows[2][1] == "$1.8M")
    }

    @Test("Test 45: Validación integral de archivos .xls (BIFF8 multi-hoja, estilos, celdas vacías, combinadas, paneles inmovilizados, HTML-XLS y SpreadsheetML)")
    func xlsEngineRoundTripAndVariants() throws {
        let sandbox = FileManager.default.temporaryDirectory
            .appendingPathComponent("MacFileExplorer_XLS_Test45_\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: sandbox, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: sandbox) }

        // 1. Round-trip BIFF8 (.xls) multi-hoja con estilos, fuentes, colores, celdas combinadas, filas vacías con estilo y freeze panes
        let c00 = SpreadsheetCellCoord(row: 0, col: 0)
        let c10 = SpreadsheetCellCoord(row: 1, col: 0)
        let c11 = SpreadsheetCellCoord(row: 1, col: 1)
        let c12 = SpreadsheetCellCoord(row: 1, col: 2)
        let c20 = SpreadsheetCellCoord(row: 2, col: 0) // celda vacía con formato de fondo

        let sheet0Table = SpreadsheetTableData(
            sheetName: "Resumen 2026",
            rows: [
                ["Reporte Financiero", "", ""],
                ["Concepto", "1250.5", "TRUE"],
                ["", "0042", ""]
            ],
            styles: [
                c00: SpreadsheetCellStyle(
                    isBold: true,
                    isItalic: false,
                    alignment: .center,
                    textColorHex: "FFFFFF",
                    fillColorHex: "0066CC",
                    fontFamily: "Calibri",
                    fontSize: 14,
                    verticalAlignment: .middle
                ),
                c10: SpreadsheetCellStyle(
                    isBold: false,
                    isItalic: true,
                    alignment: .leading,
                    fontFamily: "Arial",
                    fontSize: 11,
                    isStrikethrough: true
                ),
                c11: SpreadsheetCellStyle(
                    alignment: .trailing
                ),
                c20: SpreadsheetCellStyle(
                    fillColorHex: "FFFF99"
                )
            ],
            mergedRanges: [SpreadsheetCellRange(startRow: 0, startCol: 0, endRow: 0, endCol: 2)],
            frozenRows: 1,
            frozenColumns: 1
        )

        let sheet1Table = SpreadsheetTableData(
            sheetName: "Detalle",
            rows: [
                ["ID", "Estado"],
                ["A-1", "OK"]
            ]
        )

        let wb = XLSXWorkbookModel(
            sourceURL: sandbox.appendingPathComponent("input.xls"),
            sheets: [
                XLSXSheetModel(id: "s0", name: "Resumen 2026", archivePath: "xls/sheet0", table: sheet0Table, isModified: true),
                XLSXSheetModel(id: "s1", name: "Detalle", archivePath: "xls/sheet1", table: sheet1Table, isModified: true)
            ]
        )

        let xlsURL = sandbox.appendingPathComponent("validacion.xls")
        try XLSDocumentEngine.save(workbook: wb, to: xlsURL)

        let source = XLSDocumentEngine.resolveOriginalPreviewSource(for: xlsURL)
        if case .nativeQuickLook(let resolvedURL) = source {
            #expect(resolvedURL == xlsURL)
        } else {
            Issue.record("Se esperaba .nativeQuickLook para archivo BIFF8 .xls válido")
        }

        let reloaded = try XLSDocumentEngine.load(from: xlsURL)
        #expect(reloaded.sheets.count == 2)
        #expect(reloaded.sheets[0].name == "Resumen 2026")
        #expect(reloaded.sheets[1].name == "Detalle")

        let t0 = reloaded.sheets[0].table
        #expect(t0.rows[0][0] == "Reporte Financiero")
        #expect(t0.rows[1][0] == "Concepto")
        #expect(t0.rows[1][1] == "1250.5")
        #expect(t0.rows[1][2] == "TRUE")
        #expect(t0.rows[2][1] == "0042")
        #expect(t0.mergedRanges == [SpreadsheetCellRange(startRow: 0, startCol: 0, endRow: 0, endCol: 2)])
        #expect(t0.frozenRows == 1)
        #expect(t0.frozenColumns == 1)

        let s00 = try #require(t0.styles[c00])
        #expect(s00.isBold == true)
        #expect(s00.alignment == .center)
        #expect(s00.verticalAlignment == .middle)
        #expect(s00.fontFamily == "Calibri")
        #expect(abs((s00.fontSize ?? 0) - 14.0) < 0.1)
        #expect(s00.textColorHex?.uppercased() == "FFFFFF")
        #expect(s00.fillColorHex?.uppercased() == "0066CC")

        let s10 = try #require(t0.styles[c10])
        #expect(s10.isItalic == true)
        #expect(s10.isStrikethrough == true)

        let s20 = try #require(t0.styles[c20])
        #expect(s20.fillColorHex?.uppercased() == "FFFF99")

        // 2. HTML table exportado con extensión .xls (bancos / ERPs)
        let htmlXLS = sandbox.appendingPathComponent("erp_export.xls")
        let htmlContent = """
        <html><body><table>
          <tr><th>Cuenta</th><th>Monto</th></tr>
          <tr><td>Caja</td><td>500</td></tr>
        </table></body></html>
        """
        try htmlContent.write(to: htmlXLS, atomically: true, encoding: .utf8)
        let htmlLoaded = try XLSDocumentEngine.load(from: htmlXLS)
        #expect(htmlLoaded.sheets.count == 1)
        #expect(htmlLoaded.sheets[0].table.rows[0] == ["Cuenta", "Monto"])
        #expect(htmlLoaded.sheets[0].table.rows[1] == ["Caja", "500"])

        // 3. XML SpreadsheetML 2003 con extensión .xls
        let xmlXLS = sandbox.appendingPathComponent("legacy_2003.xls")
        let xmlContent = """
        <?xml version="1.0"?>
        <Workbook xmlns="urn:schemas-microsoft-com:office:spreadsheet" xmlns:ss="urn:schemas-microsoft-com:office:spreadsheet">
          <Worksheet ss:Name="Ventas">
            <Table>
              <Row><Cell><Data ss:Type="String">Producto</Data></Cell><Cell><Data ss:Type="Number">99</Data></Cell></Row>
            </Table>
          </Worksheet>
        </Workbook>
        """
        try xmlContent.write(to: xmlXLS, atomically: true, encoding: .utf8)
        let xmlLoaded = try XLSDocumentEngine.load(from: xmlXLS)
        #expect(xmlLoaded.sheets.count == 1)
        #expect(xmlLoaded.sheets[0].name == "Ventas")
        #expect(xmlLoaded.sheets[0].table.rows[0] == ["Producto", "99"])
    }

    @Test("Test 46: Validación de sintaxis, indentado y formateo para .xml y .json (XMLDocumentEngine + JSONIndentationValidator)")
    func xmlAndJSONFormatAndIndentationValidation() throws {
        // 1. Routing enriquecido para .xml y .json
        #expect(RichCodePreviewSupport.xmlExtensions.contains("xml"))
        #expect(RichCodePreviewSupport.supportsRichPreview(for: URL(fileURLWithPath: "/tmp/config.xml")))
        #expect(RichCodePreviewSupport.supportsRichPreview(for: URL(fileURLWithPath: "/tmp/data.json")))

        // 2. JSON: validación de indentado (2 espacios vs 4 espacios vs tabs mezclados)
        let valid2Spaces = "{\n  \"name\": \"MacFileExplorer\",\n  \"version\": 3\n}"
        #expect(JSONIndentationValidator.validate(text: valid2Spaces, canonicalFormattedText: valid2Spaces, style: .twoSpaces) == nil)

        let badIndentJSON = "{\n    \"name\": \"MacFileExplorer\",\n\t  \"version\": 3\n}"
        let jsonIndentErr = try #require(JSONIndentationValidator.validate(
            text: badIndentJSON,
            canonicalFormattedText: valid2Spaces,
            style: .twoSpaces
        ))
        #expect(jsonIndentErr.usesMixedTabsAndSpaces == true)
        #expect(jsonIndentErr.line == 3)
        #expect(jsonIndentErr.misindentedLineCount >= 1)

        // 3. XML: validación de sintaxis con línea/columna exacta
        let brokenXML = """
        <config>
          <server port="8080">
            <host>localhost
          </server>
        </config>
        """
        let brokenReport = XMLDocumentEngine.validate(xmlString: brokenXML, expectedIndent: .twoSpaces)
        #expect(brokenReport.isValidSyntax == false)
        let xmlErr = try #require(brokenReport.syntaxError)
        #expect(xmlErr.line >= 3)

        // 4. XML bien formado pero con indentado inconsistente -> detecta y formatea limpio
        let messyXML = """
        <?xml version="1.0" encoding="UTF-8"?>
        <config env="prod">
        <database host="db.local">
        \t  <port>5432</port>
        </database>
        </config>
        """
        let messyReport = XMLDocumentEngine.validate(xmlString: messyXML, expectedIndent: .twoSpaces)
        #expect(messyReport.isValidSyntax == true)
        #expect(messyReport.isValidIndentation == false)
        let indentIssue = try #require(messyReport.indentationIssue)
        #expect(indentIssue.usesMixedTabsAndSpaces == true)
        #expect(indentIssue.line == 4)

        let tree = try #require(messyReport.rootTree)
        #expect(tree.name == "config")
        #expect(tree.children.first?.name == "database")
        #expect(messyReport.stats?.elementCount == 3)

        let formatted2 = try XMLDocumentEngine.formatPretty(messyXML, indent: .twoSpaces)
        let cleanReport2 = XMLDocumentEngine.validate(xmlString: formatted2, expectedIndent: .twoSpaces)
        #expect(cleanReport2.isValidSyntax == true)
        #expect(cleanReport2.isValidIndentation == true)

        let formattedTab = try XMLDocumentEngine.formatPretty(messyXML, indent: .tab)
        let cleanReportTab = XMLDocumentEngine.validate(xmlString: formattedTab, expectedIndent: .tab)
        #expect(cleanReportTab.isValidSyntax == true)
        #expect(cleanReportTab.isValidIndentation == true)

        let minifiedXML = try XMLDocumentEngine.formatPretty(messyXML, indent: .minified)
        #expect(!minifiedXML.contains("\n"))
        let cleanReportMin = XMLDocumentEngine.validate(xmlString: minifiedXML, expectedIndent: .minified)
        #expect(cleanReportMin.isValidSyntax == true)
        #expect(cleanReportMin.isValidIndentation == true)
    }

    @Test("Test 47: PPTXDocumentEngine resuelve esquema de colores (schemeClr), herencia de slideLayout/slideMaster, defRPr y formas agrupadas (grpSp)")
    func pptxThemeColorsLayoutInheritanceAndGroupedShapes() throws {
        let sandbox = FileManager.default.temporaryDirectory
            .appendingPathComponent("MacFileExplorer_PPTX_Test47_\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: sandbox, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: sandbox) }

        let rootDir = sandbox.appendingPathComponent("deck", isDirectory: true)
        let dirs = [
            "_rels",
            "ppt/_rels",
            "ppt/theme",
            "ppt/slideMasters/_rels",
            "ppt/slideLayouts/_rels",
            "ppt/slides/_rels"
        ]
        for d in dirs {
            try FileManager.default.createDirectory(at: rootDir.appendingPathComponent(d), withIntermediateDirectories: true)
        }

        try """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">
          <Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>
          <Default Extension="xml" ContentType="application/xml"/>
          <Override PartName="/ppt/presentation.xml" ContentType="application/vnd.openxmlformats-officedocument.presentationml.presentation.main+xml"/>
          <Override PartName="/ppt/slides/slide1.xml" ContentType="application/vnd.openxmlformats-officedocument.presentationml.slide+xml"/>
          <Override PartName="/ppt/slideLayouts/slideLayout1.xml" ContentType="application/vnd.openxmlformats-officedocument.presentationml.slideLayout+xml"/>
          <Override PartName="/ppt/slideMasters/slideMaster1.xml" ContentType="application/vnd.openxmlformats-officedocument.presentationml.slideMaster+xml"/>
          <Override PartName="/ppt/theme/theme1.xml" ContentType="application/vnd.openxmlformats-officedocument.theme+xml"/>
        </Types>
        """.write(to: rootDir.appendingPathComponent("[Content_Types].xml"), atomically: true, encoding: .utf8)

        try """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
          <Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="ppt/presentation.xml"/>
        </Relationships>
        """.write(to: rootDir.appendingPathComponent("_rels/.rels"), atomically: true, encoding: .utf8)

        try """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <p:presentation xmlns:p="http://schemas.openxmlformats.org/presentationml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">
          <p:sldIdLst><p:sldId id="256" r:id="rId1"/></p:sldIdLst>
          <p:sldSz cx="12192000" cy="6858000"/>
        </p:presentation>
        """.write(to: rootDir.appendingPathComponent("ppt/presentation.xml"), atomically: true, encoding: .utf8)

        try """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
          <Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/slide" Target="slides/slide1.xml"/>
          <Relationship Id="rId2" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/theme" Target="theme/theme1.xml"/>
        </Relationships>
        """.write(to: rootDir.appendingPathComponent("ppt/_rels/presentation.xml.rels"), atomically: true, encoding: .utf8)

        try """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <a:theme xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" name="GoogleSlidesTheme">
          <a:themeElements>
            <a:clrScheme name="GoogleColors">
              <a:dk1><a:srgbClr val="202124"/></a:dk1>
              <a:lt1><a:srgbClr val="F8F9FA"/></a:lt1>
              <a:dk2><a:srgbClr val="3C4043"/></a:dk2>
              <a:lt2><a:srgbClr val="E8EAED"/></a:lt2>
              <a:accent1><a:srgbClr val="1A73E8"/></a:accent1>
              <a:accent2><a:srgbClr val="EA4335"/></a:accent2>
              <a:accent3><a:srgbClr val="FBBC04"/></a:accent3>
              <a:accent4><a:srgbClr val="34A853"/></a:accent4>
              <a:accent5><a:srgbClr val="A142F4"/></a:accent5>
              <a:accent6><a:srgbClr val="24C1E0"/></a:accent6>
              <a:hlink><a:srgbClr val="1967D2"/></a:hlink>
              <a:folHlink><a:srgbClr val="8430CE"/></a:folHlink>
            </a:clrScheme>
            <a:fontScheme name="GoogleFonts">
              <a:majorFont><a:latin typeface="Roboto"/></a:majorFont>
              <a:minorFont><a:latin typeface="Open Sans"/></a:minorFont>
            </a:fontScheme>
          </a:themeElements>
        </a:theme>
        """.write(to: rootDir.appendingPathComponent("ppt/theme/theme1.xml"), atomically: true, encoding: .utf8)

        try """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <p:sldMaster xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" xmlns:p="http://schemas.openxmlformats.org/presentationml/2006/main">
          <p:cSld>
            <p:bg><p:bgPr><a:solidFill><a:schemeClr val="lt1"/></a:solidFill></p:bgPr></p:bg>
            <p:spTree><p:nvGrpSpPr><p:cNvPr id="1" name=""/><p:cNvGrpSpPr/><p:nvPr/></p:nvGrpSpPr><p:grpSpPr/></p:spTree>
          </p:cSld>
          <p:clrMap bg1="lt1" tx1="dk1" bg2="lt2" tx2="dk2" accent1="accent1" accent2="accent2" accent3="accent3" accent4="accent4" accent5="accent5" accent6="accent6" hlink="hlink" folHlink="folHlink"/>
          <p:txStyles>
            <p:titleStyle>
              <a:lvl1pPr algn="ctr"><a:defRPr sz="4000" b="1"><a:solidFill><a:schemeClr val="accent1"/></a:solidFill></a:defRPr></a:lvl1pPr>
            </p:titleStyle>
          </p:txStyles>
        </p:sldMaster>
        """.write(to: rootDir.appendingPathComponent("ppt/slideMasters/slideMaster1.xml"), atomically: true, encoding: .utf8)

        try """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <p:sldLayout xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" xmlns:p="http://schemas.openxmlformats.org/presentationml/2006/main">
          <p:cSld>
            <p:spTree>
              <p:sp>
                <p:nvSpPr><p:cNvPr id="2" name="Title"/><p:cNvSpPr/><p:nvPr><p:ph type="title"/></p:nvPr></p:nvSpPr>
                <p:spPr><a:xfrm><a:off x="609600" y="342900"/><a:ext cx="10972800" cy="1371600"/></a:xfrm></p:spPr>
              </p:sp>
            </p:spTree>
          </p:cSld>
        </p:sldLayout>
        """.write(to: rootDir.appendingPathComponent("ppt/slideLayouts/slideLayout1.xml"), atomically: true, encoding: .utf8)

        try """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
          <Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/slideMaster" Target="../slideMasters/slideMaster1.xml"/>
        </Relationships>
        """.write(to: rootDir.appendingPathComponent("ppt/slideLayouts/_rels/slideLayout1.xml.rels"), atomically: true, encoding: .utf8)

        try """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <p:sld xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" xmlns:p="http://schemas.openxmlformats.org/presentationml/2006/main">
          <p:cSld>
            <p:spTree>
              <p:sp>
                <p:nvSpPr><p:cNvPr id="2" name="Title 1"/><p:cNvSpPr/><p:nvPr><p:ph type="title"/></p:nvPr></p:nvSpPr>
                <p:spPr/>
                <p:txBody><a:bodyPr/><a:lstStyle/><a:p><a:r><a:t>Título Google Slides</a:t></a:r></a:p></p:txBody>
              </p:sp>
              <p:grpSp>
                <p:nvGrpSpPr><p:cNvPr id="10" name="Group"/><p:cNvGrpSpPr/><p:nvPr/></p:nvGrpSpPr>
                <p:grpSpPr>
                  <a:xfrm>
                    <a:off x="1219200" y="2743200"/><a:ext cx="6096000" cy="2057400"/>
                    <a:chOff x="0" y="0"/><a:chExt cx="6096000" cy="2057400"/>
                  </a:xfrm>
                </p:grpSpPr>
                <p:sp>
                  <p:nvSpPr><p:cNvPr id="11" name="Card"/><p:cNvSpPr/><p:nvPr/></p:nvSpPr>
                  <p:spPr>
                    <a:xfrm><a:off x="0" y="0"/><a:ext cx="6096000" cy="2057400"/></a:xfrm>
                    <a:prstGeom prst="roundRect"><a:avLst/></a:prstGeom>
                    <a:solidFill><a:schemeClr val="accent1"/></a:solidFill>
                  </p:spPr>
                  <p:txBody><a:bodyPr/><a:lstStyle/>
                    <a:p><a:pPr algn="ctr"><a:defRPr sz="2000" b="0"><a:solidFill><a:schemeClr val="lt1"/></a:solidFill></a:defRPr></a:pPr>
                      <a:r><a:t>Tarjeta Agrupada</a:t></a:r>
                    </a:p>
                  </p:txBody>
                </p:sp>
              </p:grpSp>
            </p:spTree>
          </p:cSld>
        </p:sld>
        """.write(to: rootDir.appendingPathComponent("ppt/slides/slide1.xml"), atomically: true, encoding: .utf8)

        try """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
          <Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/slideLayout" Target="../slideLayouts/slideLayout1.xml"/>
        </Relationships>
        """.write(to: rootDir.appendingPathComponent("ppt/slides/_rels/slide1.xml.rels"), atomically: true, encoding: .utf8)

        let pptxURL = sandbox.appendingPathComponent("google_slides_export.pptx")
        try OOXMLArchiveUtility.zip(directory: rootDir, to: pptxURL)

        let pres = try PPTXDocumentEngine.load(from: pptxURL)
        #expect(abs(pres.slideWidthPt - 960.0) < 0.5)
        let s0 = try #require(pres.slides.first)
        // Fondo heredado desde slideMaster1 via schemeClr lt1 -> F8F9FA
        #expect(s0.backgroundColorHex == "F8F9FA")

        // Título heredó frame de slideLayout1 y tamaño/alineación/color de slideMaster1
        let titleBox = try #require(s0.textBoxes.first(where: { $0.text == "Título Google Slides" }))
        #expect(abs(titleBox.normRect.minX - 0.05) < 0.01)
        #expect(abs(titleBox.fontSizePt - 40.0) < 0.5)
        #expect(titleBox.alignment == .center)
        #expect(titleBox.textColorHex == "1A73E8")
        #expect(titleBox.fontFamily == "Roboto")

        // Forma agrupada dentro de <p:grpSp> con coordenadas mapeadas y schemeClr
        let cardBox = try #require(s0.textBoxes.first(where: { $0.text == "Tarjeta Agrupada" }))
        #expect(cardBox.shapeKind == .roundedRectangle)
        #expect(abs(cardBox.normRect.minX - 0.10) < 0.01)
        #expect(abs(cardBox.normRect.minY - 0.40) < 0.01)
        #expect(cardBox.fillColorHex == "1A73E8")
        #expect(cardBox.textColorHex == "F8F9FA")
        #expect(abs(cardBox.fontSizePt - 20.0) < 0.5)
    }

    @Test("Test 48: Aplicaciones independientes MacDocs, MacSheets y MacSlides (tipos, íconos, Info.plist y preferencia doble clic)")
    func standaloneOfficeAppsConfigurationAndAssets() throws {
        #expect(StandaloneOfficeAppKind.kind(for: URL(fileURLWithPath: "/tmp/a.docx")) == .macDocs)
        #expect(StandaloneOfficeAppKind.kind(for: URL(fileURLWithPath: "/tmp/a.doc")) == .macDocs)
        #expect(StandaloneOfficeAppKind.kind(for: URL(fileURLWithPath: "/tmp/a.rtf")) == .macDocs)
        #expect(StandaloneOfficeAppKind.kind(for: URL(fileURLWithPath: "/tmp/a.odt")) == .macDocs)

        #expect(StandaloneOfficeAppKind.kind(for: URL(fileURLWithPath: "/tmp/b.xlsx")) == .macSheets)
        #expect(StandaloneOfficeAppKind.kind(for: URL(fileURLWithPath: "/tmp/b.xls")) == .macSheets)
        #expect(StandaloneOfficeAppKind.kind(for: URL(fileURLWithPath: "/tmp/b.ods")) == .macSheets)
        #expect(StandaloneOfficeAppKind.kind(for: URL(fileURLWithPath: "/tmp/b.csv")) == .macSheets)
        #expect(StandaloneOfficeAppKind.kind(for: URL(fileURLWithPath: "/tmp/b.tsv")) == .macSheets)

        #expect(StandaloneOfficeAppKind.kind(for: URL(fileURLWithPath: "/tmp/c.pptx")) == .macSlides)
        #expect(StandaloneOfficeAppKind.kind(for: URL(fileURLWithPath: "/tmp/c.ppt")) == .macSlides)
        #expect(StandaloneOfficeAppKind.kind(for: URL(fileURLWithPath: "/tmp/c.odp")) == .macSlides)

        #expect(StandaloneOfficeAppKind.kind(for: URL(fileURLWithPath: "/tmp/d.pdf")) == nil)
        #expect(StandaloneOfficeAppKind.kind(for: URL(fileURLWithPath: "/tmp/d.txt")) == nil)

        // Íconos vectoriales de las 3 apps
        for kind in StandaloneOfficeAppKind.allCases {
            let icon = FileIconProvider.shared.renderGoogleWorkspaceIcon(kind: kind.googleWorkspaceIconKind, size: 64)
            #expect(icon.size.width == 64)
            #expect(icon.size.height == 64)
        }

        // Preferencia doble clic -> app independiente
        let suiteName = "com.macfileexplorer.test48.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let prefs = OfficePreferences(defaults: defaults)
        #expect(prefs.doubleClickOpensStandaloneOfficeApp == true)
        prefs.doubleClickOpensStandaloneOfficeApp = false
        let reloaded = OfficePreferences(defaults: defaults)
        #expect(reloaded.doubleClickOpensStandaloneOfficeApp == false)
        reloaded.resetToDefaults()
        #expect(reloaded.doubleClickOpensStandaloneOfficeApp == true)

        // Verificar existencia de .icns e Info.plist de las 3 apps en el repo
        let cwd = URL(fileURLWithPath: FileManager.default.currentDirectoryPath, isDirectory: true)
        for name in ["MacDocs", "MacSheets", "MacSlides"] {
            let icns = cwd.appendingPathComponent("Sources/MacFileExplorerCore/Resources/\(name).icns")
            let plist = cwd.appendingPathComponent("Config/\(name)/Info.plist")
            #expect(FileManager.default.fileExists(atPath: icns.path(percentEncoded: false)))
            #expect(FileManager.default.fileExists(atPath: plist.path(percentEncoded: false)))
        }
    }

    // MARK: - Suite de Performance (Tests 49–58: Clics, Menús, Loops y Animaciones)

    @Test("Test 49: Performance motor de animaciones 60 FPS (Snow + Ventanas + Desktop Toys)")
    @MainActor
    func test49_AnimationPhysicsEngine60FPSBudget() {
        let bounds = CGRect(x: 0, y: 0, width: 1920, height: 1080)
        let engine = DesktopAnimationPhysicsEngine(initialBounds: bounds)
        let prefs = DesktopAnimationsPreferences.shared
        let prevEnabled = prefs.isEnabled
        let prevScene = prefs.weatherScene
        let prevToys = prefs.desktopToysEnabled
        defer {
            prefs.isEnabled = prevEnabled
            prefs.weatherScene = prevScene
            prefs.desktopToysEnabled = prevToys
        }
        prefs.weatherScene = .snow
        prefs.desktopToysEnabled = true

        let fakeWin = TrackedDesktopWindow(
            id: 9001,
            ownerPID: 1001,
            ownerName: "Finder",
            frameInScreenLocal: CGRect(x: 240, y: 220, width: 920, height: 620),
            velocity: CGVector(dx: 90, dy: 0),
            deltaX: 1.5,
            deltaY: 0,
            shakeImpulse: 0.15,
            joltImpulse: 0,
            isFrontmost: true
        )

        let start = CFAbsoluteTimeGetCurrent()
        for f in 0..<600 {
            let mouse = CGPoint(x: 300 + CGFloat(f % 400), y: 120 + CGFloat((f * 3) % 300))
            engine.step(
                dt: 1.0 / 60.0,
                bounds: bounds,
                windows: [fakeWin],
                mouseLocation: mouse,
                mouseVelocity: CGVector(dx: 120, dy: 40),
                prefs: prefs,
                clockHour: 14.0,
                allowDesktopToys: true,
                allowGlobalEffects: true
            )
        }
        let elapsedMs = (CFAbsoluteTimeGetCurrent() - start) * 1000.0
        let avgFrameMs = elapsedMs / 600.0
        #expect(avgFrameMs < 5.0, "Snow + Toys avg frame \(avgFrameMs)ms exceeded 5ms budget (total \(elapsedMs)ms)")
    }

    @Test("Test 50: Performance y aislamiento de las 4 escenas nuevas (Aquarium, Window Cat, Fireworks, Music-Reactive)")
    @MainActor
    func test50_NewAnimationScenesPerformanceAndNoMatrixLeak() {
        let bounds = CGRect(x: 0, y: 0, width: 1920, height: 1080)
        let prefs = DesktopAnimationsPreferences.shared
        let prevScene = prefs.weatherScene
        let prevWeather = prefs.weatherEnabled
        defer {
            prefs.weatherScene = prevScene
            prefs.weatherEnabled = prevWeather
        }
        prefs.weatherEnabled = true

        let fakeWin = TrackedDesktopWindow(
            id: 9002,
            ownerPID: 1002,
            ownerName: "Safari",
            frameInScreenLocal: CGRect(x: 180, y: 180, width: 1040, height: 680),
            isFrontmost: true
        )

        let newScenes: [DesktopWeatherScene] = [.aquarium, .windowCat, .fireworks, .musicReactive]
        for scene in newScenes {
            let engine = DesktopAnimationPhysicsEngine(initialBounds: bounds)
            prefs.weatherScene = scene
            let start = CFAbsoluteTimeGetCurrent()
            for _ in 0..<180 {
                engine.step(
                    dt: 1.0 / 60.0,
                    bounds: bounds,
                    windows: [fakeWin],
                    mouseLocation: CGPoint(x: 640, y: 420),
                    mouseVelocity: CGVector(dx: 60, dy: 0),
                    prefs: prefs,
                    clockHour: 20.0,
                    allowDesktopToys: false,
                    allowGlobalEffects: true
                )
            }
            let elapsedMs = (CFAbsoluteTimeGetCurrent() - start) * 1000.0
            let avgMs = elapsedMs / 180.0
            #expect(avgMs < 4.0, "Scene \(scene.rawValue) avg frame \(avgMs)ms exceeded 4ms budget")
            // Ninguna de las 4 escenas nuevas debe emitir partículas `.matrixGlyph`
            let leakedMatrix = engine.particles.contains { $0.kind == .matrixGlyph }
            #expect(!leakedMatrix, "Scene \(scene.rawValue) leaked .matrixGlyph particles!")
            #expect(!engine.particles.isEmpty, "Scene \(scene.rawValue) should spawn active particles")
        }
    }

    @Test("Test 51: Performance arrastre horizontal con botón derecho de Desktop Toys (300 frames)")
    @MainActor
    func test51_DesktopToysRightClickDragLoopPerformance() {
        let bounds = CGRect(x: 0, y: 0, width: 2560, height: 1440)
        let engine = DesktopAnimationPhysicsEngine(initialBounds: bounds)
        let prefs = DesktopAnimationsPreferences.shared
        let prevToys = prefs.desktopToysEnabled
        let prevEnabledToys = prefs.enabledToys
        defer {
            prefs.desktopToysEnabled = prevToys
            prefs.enabledToys = prevEnabledToys
        }
        prefs.desktopToysEnabled = true
        prefs.enabledToys = Set(DesktopAnimationToyKind.allCases)

        // Frame inicial para inicializar toyStates
        engine.step(dt: 1.0 / 60.0, bounds: bounds, windows: [], mouseLocation: nil, mouseVelocity: .zero, prefs: prefs, clockHour: 12.0, allowDesktopToys: true, allowGlobalEffects: false, isRightMouseDown: false)

        let pineStartX = engine.toyStates[.pineTree]?.x ?? (bounds.width * 0.12)
        let start = CFAbsoluteTimeGetCurrent()
        for f in 0..<300 {
            let dragX = min(bounds.width - 80, pineStartX + CGFloat(f) * 3.0)
            engine.step(
                dt: 1.0 / 60.0,
                bounds: bounds,
                windows: [],
                mouseLocation: CGPoint(x: dragX, y: 36),
                mouseVelocity: CGVector(dx: 180, dy: 0),
                prefs: prefs,
                clockHour: 12.0,
                allowDesktopToys: true,
                allowGlobalEffects: false,
                isRightMouseDown: true
            )
        }
        let elapsedMs = (CFAbsoluteTimeGetCurrent() - start) * 1000.0
        #expect(elapsedMs / 300.0 < 3.0, "Right-click toy drag avg frame \(elapsedMs / 300.0)ms exceeded 3ms")
        if let finalPineX = engine.toyStates[.pineTree]?.x {
            #expect(finalPineX >= 36 && finalPineX <= bounds.width - 36)
        }
    }

    @Test("Test 52: Latencia de clic/selección en carpeta masiva de 6,500 archivos")
    @MainActor
    func test52_LargeDirectory6500ItemsClickSelectionLatency() {
        let vm = ExplorerViewModel(initialDirectoryURL: FileManager.default.temporaryDirectory)
        let baseURL = FileManager.default.temporaryDirectory
        var synthetic: [FileItem] = []
        synthetic.reserveCapacity(6500)
        let now = Date()
        for i in 0..<6500 {
            let url = baseURL.appendingPathComponent("invoice_\(i).pdf")
            synthetic.append(FileItem(
                url: url,
                name: "invoice_\(i).pdf",
                fileExtension: "pdf",
                isDirectory: false,
                isPackage: false,
                isHidden: false,
                modificationDate: now,
                creationDate: now,
                size: Int64((i % 900 + 1) * 1024),
                kindDescription: "PDF document"
            ))
        }
        vm.loadSyntheticItemsForTesting(synthetic)

        let start = CFAbsoluteTimeGetCurrent()
        for step in 0..<200 {
            let target = synthetic[(step * 31) % synthetic.count]
            vm.selectedItemIDs = [target.id]
            _ = vm.selectedItems
            _ = vm.formattedSelectedTotalSize
        }
        let elapsedMs = (CFAbsoluteTimeGetCurrent() - start) * 1000.0
        let avgClickMs = elapsedMs / 200.0
        #expect(avgClickMs < 2.5, "Avg selection click over 6,500 items took \(avgClickMs)ms (expected < 2.5ms)")
    }

    @Test("Test 53: Latencia de precalentamiento de menú contextual Open-With y toggle Simplified/Advanced")
    @MainActor
    func test53_ContextMenuPrewarmAndStyleTogglePerformance() {
        let sampleURL = URL(fileURLWithPath: "/tmp/sample_perf_doc.pdf")
        let startPrewarm = CFAbsoluteTimeGetCurrent()
        ExplorerItemContextMenu.prewarmOpenWithCache(for: sampleURL, isFolder: false)
        let prewarmDispatchMs = (CFAbsoluteTimeGetCurrent() - startPrewarm) * 1000.0
        #expect(prewarmDispatchMs < 15.0, "Async Open-With prewarm blocked main thread for \(prewarmDispatchMs)ms")

        let prefs = ContextMenuStylePreferences.shared
        let prev = prefs.mode
        defer { prefs.mode = prev }

        let startReads = CFAbsoluteTimeGetCurrent()
        var simplifiedHits = 0
        for _ in 0..<1000 {
            if prefs.isSimplified { simplifiedHits += 1 }
        }
        let readsMs = (CFAbsoluteTimeGetCurrent() - startReads) * 1000.0
        #expect(readsMs < 10.0, "1000 context menu mode checks took \(readsMs)ms")
        #expect(simplifiedHits >= 0)
    }

    @Test("Test 54: Capacidad de respuesta del hilo principal (<60ms) bajo carga paralela de loops")
    func test54_MainThreadResponsivenessUnderParallelLoops() async {
        let worker = Task.detached(priority: .userInitiated) {
            for _ in 0..<8 {
                _ = SystemHealthMonitorService.captureSnapshot()
                _ = DesktopWindowTracker.captureRawWindowSnapshot()
            }
        }

        var maxHopMs: Double = 0
        for _ in 0..<15 {
            let t0 = CFAbsoluteTimeGetCurrent()
            await MainActor.run {
                _ = Date().timeIntervalSince1970
            }
            let hopMs = (CFAbsoluteTimeGetCurrent() - t0) * 1000.0
            maxHopMs = max(maxHopMs, hopMs)
            try? await Task.sleep(for: .milliseconds(8))
        }
        await worker.value
        #expect(maxHopMs < 60.0, "Main thread hop stalled for \(maxHopMs)ms under background window/health polling")
    }

    @Test("Test 55: Performance de KDiff lado a lado en archivos de 2,000 líneas")
    func test55_KDiffSideBySide2000LinesPerformance() {
        var left: [String] = []
        var right: [String] = []
        left.reserveCapacity(2000)
        right.reserveCapacity(2000)
        for i in 0..<2000 {
            let line = "\"FA-B 00002-\(i)\",\"Cliente \(i)\",\"2026-12-14\",\"Publicado\",\"\(i * 125).00\""
            left.append(line)
            if i % 25 == 0 {
                right.append("\"FA-B 00002-\(i)\",\"Cliente \(i) Mod\",\"2026-12-14\",\"Pagado\",\"\(i * 125).00\"")
            } else {
                right.append(line)
            }
        }

        let start = CFAbsoluteTimeGetCurrent()
        let diff = DocumentDiffService.buildResult(
            leftLines: left,
            rightLines: right,
            leftTitle: "A.csv",
            rightTitle: "B.csv",
            ignoreWhitespace: false
        )
        let elapsedMs = (CFAbsoluteTimeGetCurrent() - start) * 1000.0
        #expect(diff.addedCount == 80)
        #expect(diff.removedCount == 80)
        #expect(diff.pairedRows.filter { $0.kind == .modified }.count == 80)
        #expect(elapsedMs < 450.0, "2000-line KDiff took \(elapsedMs)ms (expected < 450ms)")
    }

    @Test("Test 56: Performance del motor de fórmulas en vivo de MacSheets (500 filas con fórmulas)")
    func test56_LiveSpreadsheetFormulaEngine500RowsPerformance() {
        var rows: [[String]] = [["Item", "Qty", "Price", "Total", "Flag"]]
        var formulas: [SpreadsheetCellCoord: String] = [:]
        for r in 1...500 {
            rows.append(["SKU-\(r)", "\(r % 10 + 1)", "\(r * 2)", "", ""])
            formulas[SpreadsheetCellCoord(row: r, col: 3)] = "=B\(r + 1)*C\(r + 1)"
            formulas[SpreadsheetCellCoord(row: r, col: 4)] = "=IF(D\(r + 1)>500,\"HIGH\",\"LOW\")"
        }
        rows.append(["TOTAL", "", "", "", ""])
        formulas[SpreadsheetCellCoord(row: 501, col: 3)] = "=SUM(D2:D501)"

        var table = SpreadsheetTableData(sheetName: "Perf", rows: rows, formulas: formulas)
        let start = CFAbsoluteTimeGetCurrent()
        for _ in 0..<5 {
            SpreadsheetFormulaEngine.recalculateAllFormulas(in: &table)
        }
        let elapsedMs = (CFAbsoluteTimeGetCurrent() - start) * 1000.0
        #expect(table.rows[1][3] == "4")
        #expect(table.rows[1][4] == "LOW")
        #expect(elapsedMs < 350.0, "5x recalculation of 1,001 live formulas took \(elapsedMs)ms (expected < 350ms)")
    }

    @Test("Test 57: Performance del Monitor de Salud del Mac (50 snapshots) y escaneo de disco (300 archivos)")
    func test57_SystemHealthAndDiskAnalyzerLoopPerformance() async throws {
        let startHealth = CFAbsoluteTimeGetCurrent()
        for _ in 0..<50 {
            let snap = SystemHealthMonitorService.captureSnapshot()
            #expect(snap.ramTotalBytes > 0)
            #expect(snap.diskTotalBytes > 0)
        }
        let healthMs = (CFAbsoluteTimeGetCurrent() - startHealth) * 1000.0
        #expect(healthMs < 250.0, "50 SystemHealth snapshots took \(healthMs)ms (expected < 250ms)")

        let tmpRoot = FileManager.default.temporaryDirectory.appendingPathComponent("mfe_perf_disk_\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tmpRoot, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tmpRoot) }

        let payload = Data(repeating: 0x41, count: 2048)
        for i in 0..<300 {
            let file = tmpRoot.appendingPathComponent("f_\(i).dat")
            try payload.write(to: file)
        }

        let startScan = CFAbsoluteTimeGetCurrent()
        let report = await DiskAnalyzerService.analyzeDirectory(at: tmpRoot)
        let scanMs = (CFAbsoluteTimeGetCurrent() - startScan) * 1000.0
        #expect(report.scannedItemCount >= 300)
        #expect(scanMs < 600.0, "DiskAnalyzer scan of 300 files took \(scanMs)ms (expected < 600ms)")
    }

    @Test("Test 58: Performance de apertura del Tray Icon (StatusBarManager.rebuildMenu x50) y MenuBarOrganizer")
    @MainActor
    func test58_StatusBarTrayMenuRebuildAndOrganizerLoopPerformance() {
        let start = CFAbsoluteTimeGetCurrent()
        for _ in 0..<50 {
            StatusBarManager.shared.rebuildMenu()
        }
        let trayMs = (CFAbsoluteTimeGetCurrent() - start) * 1000.0
        #expect(trayMs < 350.0, "50 StatusBarManager.rebuildMenu() calls took \(trayMs)ms (expected < 350ms)")

        let startOrg = CFAbsoluteTimeGetCurrent()
        for _ in 0..<25 {
            MenuBarOrganizerManager.shared.evaluateAutomaticProfiles()
        }
        let orgMs = (CFAbsoluteTimeGetCurrent() - startOrg) * 1000.0
        #expect(orgMs < 200.0, "25 MenuBarOrganizerManager profile checks took \(orgMs)ms (expected < 200ms)")
    }

    @Test("Test 59: Excel contrato complejo (27 cols, 50 merges, fórmulas $H$5) render/cálculo")
    func test59_ComplexContractExcel27Cols50MergesPerformance() {
        var rows = Array(repeating: Array(repeating: "", count: 27), count: 40)
        rows[4][7] = "2026.12.16"   // H5
        rows[12][5] = "39600"       // F13
        rows[12][13] = "6.66"       // N13
        rows[12][14] = "7.8"        // O13
        rows[12][17] = "1.0963504"  // R13
        rows[12][18] = "0"          // S13

        let formulas: [SpreadsheetCellCoord: String] = [
            SpreadsheetCellCoord(row: 12, col: 15): "=F13*O13",
            SpreadsheetCellCoord(row: 12, col: 16): "=P13/N13",
            SpreadsheetCellCoord(row: 12, col: 19): "=(P13/R13+S13)/N13",
            SpreadsheetCellCoord(row: 12, col: 7): "=T13",
            SpreadsheetCellCoord(row: 12, col: 6): "=H13/F13",
            SpreadsheetCellCoord(row: 33, col: 3): "=$H$5",
            SpreadsheetCellCoord(row: 36, col: 3): "=$H$5"
        ]
        var table = SpreadsheetTableData(sheetName: "美金合同", rows: rows, formulas: formulas)
        let start = CFAbsoluteTimeGetCurrent()
        for _ in 0..<20 {
            SpreadsheetFormulaEngine.recalculateAllFormulas(in: &table)
        }
        let elapsedMs = (CFAbsoluteTimeGetCurrent() - start) * 1000.0
        #expect(table.rows[33][3] == "2026.12.16")
        #expect(table.rows[36][3] == "2026.12.16")
        #expect(elapsedMs < 150.0, "20x contract Excel formula passes took \(elapsedMs)ms (expected < 150ms)")
    }

    @Test("Test 60: Fórmulas con referencias absolutas $A$1 x200")
    func test60_AbsoluteReferenceFormulasPerformance() {
        var rows = Array(repeating: ["10", "20", ""], count: 205)
        var formulas: [SpreadsheetCellCoord: String] = [:]
        for r in 0..<200 {
            formulas[SpreadsheetCellCoord(row: r, col: 2)] = "=$A$1+$B$1"
        }
        var table = SpreadsheetTableData(sheetName: "Abs", rows: rows, formulas: formulas)
        let start = CFAbsoluteTimeGetCurrent()
        SpreadsheetFormulaEngine.recalculateAllFormulas(in: &table)
        let elapsedMs = (CFAbsoluteTimeGetCurrent() - start) * 1000.0
        #expect(table.rows[199][2] == "30")
        #expect(elapsedMs < 120.0, "200 absolute-ref formulas took \(elapsedMs)ms (expected < 120ms)")
    }

    @Test("Test 61: Todas las 17 escenas de animación (510 frames totales)")
    @MainActor
    func test61_All17AnimationScenesPerformance() {
        let bounds = CGRect(x: 0, y: 0, width: 1440, height: 900)
        let prefs = DesktopAnimationsPreferences.shared
        let prevScene = prefs.weatherScene
        let prevWeather = prefs.weatherEnabled
        defer {
            prefs.weatherScene = prevScene
            prefs.weatherEnabled = prevWeather
        }
        prefs.weatherEnabled = true

        let start = CFAbsoluteTimeGetCurrent()
        for scene in DesktopWeatherScene.allCases {
            let engine = DesktopAnimationPhysicsEngine(initialBounds: bounds)
            prefs.weatherScene = scene
            for _ in 0..<30 {
                engine.step(dt: 1.0 / 60.0, bounds: bounds, windows: [], mouseLocation: nil, mouseVelocity: .zero, prefs: prefs, clockHour: 12.0, allowDesktopToys: false, allowGlobalEffects: true)
            }
        }
        let elapsedMs = (CFAbsoluteTimeGetCurrent() - start) * 1000.0
        #expect(elapsedMs < 800.0, "510 frames across all 17 scenes took \(elapsedMs)ms (expected < 800ms)")
    }

    @Test("Test 62: DesktopWindowTracker.pollWindows con snapshot precargado x100")
    @MainActor
    func test62_WindowTrackerPreloadedSnapshotPerformance() {
        let tracker = DesktopWindowTracker()
        guard let screen = NSScreen.screens.first else { return }
        let raw = DesktopWindowTracker.captureRawWindowSnapshot() ?? []
        let start = CFAbsoluteTimeGetCurrent()
        for _ in 0..<100 {
            _ = tracker.pollWindows(for: screen, excludingWindowNumbers: [], preloadedWindowList: raw)
        }
        let elapsedMs = (CFAbsoluteTimeGetCurrent() - start) * 1000.0
        #expect(elapsedMs < 250.0, "100 preloaded pollWindows calls took \(elapsedMs)ms (expected < 250ms)")
    }

    @Test("Test 63: FolderSyncService.compare en 2 carpetas de 250 archivos")
    func test63_FolderSyncCompare250FilesPerformance() async throws {
        let fm = FileManager.default
        let root = fm.temporaryDirectory.appendingPathComponent("mfe_sync_perf_\(UUID().uuidString)", isDirectory: true)
        let left = root.appendingPathComponent("L", isDirectory: true)
        let right = root.appendingPathComponent("R", isDirectory: true)
        try fm.createDirectory(at: left, withIntermediateDirectories: true)
        try fm.createDirectory(at: right, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: root) }

        let data = Data("hello".utf8)
        for i in 0..<250 {
            try data.write(to: left.appendingPathComponent("file_\(i).txt"))
            if i % 5 != 0 {
                try data.write(to: right.appendingPathComponent("file_\(i).txt"))
            }
        }

        let start = CFAbsoluteTimeGetCurrent()
        let entries = try await FolderSyncService.compare(leftRoot: left, rightRoot: right)
        let elapsedMs = (CFAbsoluteTimeGetCurrent() - start) * 1000.0
        #expect(entries.count == 250)
        #expect(elapsedMs < 600.0, "FolderSync 250-file compare took \(elapsedMs)ms (expected < 600ms)")
    }

    @Test("Test 64: NewItemTemplateService creación de las 6 plantillas")
    func test64_NewItemTemplatesCreationPerformance() throws {
        let fm = FileManager.default
        let dir = fm.temporaryDirectory.appendingPathComponent("mfe_tpl_perf_\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: dir) }

        let start = CFAbsoluteTimeGetCurrent()
        for kind in NewItemTemplateKind.allCases {
            let created = try NewItemTemplateService.createTemplate(kind, in: dir)
            #expect(fm.fileExists(atPath: created.path(percentEncoded: false)))
        }
        let elapsedMs = (CFAbsoluteTimeGetCurrent() - start) * 1000.0
        #expect(elapsedMs < 500.0, "Creating all 6 templates took \(elapsedMs)ms (expected < 500ms)")
    }

    @Test("Test 65: FileItem.sort en 6,500 archivos (nombre, fecha, tamaño)")
    func test65_FileItemSort6500Performance() {
        let baseURL = FileManager.default.temporaryDirectory
        let now = Date()
        var items: [FileItem] = []
        items.reserveCapacity(6500)
        for i in 0..<6500 {
            items.append(FileItem(
                url: baseURL.appendingPathComponent("doc_\(6500 - i).pdf"),
                name: "doc_\(6500 - i).pdf",
                fileExtension: "pdf",
                isDirectory: false,
                modificationDate: now.addingTimeInterval(TimeInterval(-i)),
                size: Int64(i * 128),
                kindDescription: "PDF"
            ))
        }
        let start = CFAbsoluteTimeGetCurrent()
        _ = FileItem.sort(items, by: .name, ascending: true)
        _ = FileItem.sort(items, by: .modificationDate, ascending: false)
        _ = FileItem.sort(items, by: .size, ascending: false)
        let elapsedMs = (CFAbsoluteTimeGetCurrent() - start) * 1000.0
        #expect(elapsedMs < 900.0, "3x FileItem.sort on 6,500 items took \(elapsedMs)ms (expected < 900ms)")
    }

    @Test("Test 66: ThumbnailCacheService lookup en memoria x10,000")
    @MainActor
    func test66_ThumbnailCacheLookup10000Performance() {
        let item = FileItem(
            url: URL(fileURLWithPath: "/tmp/thumb_perf.png"),
            name: "thumb_perf.png",
            fileExtension: "png",
            isDirectory: false
        )
        let start = CFAbsoluteTimeGetCurrent()
        for _ in 0..<10000 {
            _ = ThumbnailCacheService.shared.supportsThumbnail(for: item)
            _ = ThumbnailCacheService.shared.memoryCachedThumbnail(for: item)
        }
        let elapsedMs = (CFAbsoluteTimeGetCurrent() - start) * 1000.0
        #expect(elapsedMs < 150.0, "10,000 thumbnail cache lookups took \(elapsedMs)ms (expected < 150ms)")
    }

    @Test("Test 67: MenuBarPreferences per-display lookup x5,000")
    @MainActor
    func test67_MenuBarPerDisplayLookupPerformance() {
        let prefs = MenuBarPreferences.shared
        let start = CFAbsoluteTimeGetCurrent()
        for i in 0..<5000 {
            _ = prefs.perDisplayMaxVisibleIcons(for: UInt32(i % 4 + 1))
        }
        let elapsedMs = (CFAbsoluteTimeGetCurrent() - start) * 1000.0
        #expect(elapsedMs < 120.0, "5,000 per-display lookups took \(elapsedMs)ms (expected < 120ms)")
    }

    @Test("Test 68: PrivacyPresentationManager toggle x10")
    @MainActor
    func test68_PrivacyPresentationTogglePerformance() {
        let mgr = PrivacyPresentationManager.shared
        let prev = mgr.isPrivacyModeActive
        defer {
            if mgr.isPrivacyModeActive != prev { mgr.toggle() }
        }
        let start = CFAbsoluteTimeGetCurrent()
        for _ in 0..<10 {
            mgr.toggle()
        }
        let elapsedMs = (CFAbsoluteTimeGetCurrent() - start) * 1000.0
        #expect(elapsedMs < 150.0, "10 PrivacyPresentationManager toggles took \(elapsedMs)ms (expected < 150ms)")
    }
}
