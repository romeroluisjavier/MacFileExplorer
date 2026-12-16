import AppKit
import SwiftUI

public enum DiskAnalyzerTab: String, CaseIterable, Identifiable {
    case sunburst
    case largeFiles
    case caches
    case smartTrash
    case systemHealth

    public var id: String { rawValue }

    @MainActor
    public func title(using loc: LocalizationManager) -> String {
        switch self {
        case .sunburst: return loc.text(es: "Mapa Radial", en: "Sunburst Map")
        case .largeFiles: return loc.text(es: "Top 100 y Olvidados", en: "Top 100 & Forgotten")
        case .caches: return loc.text(es: "Limpiador", en: "Safe Cleaner")
        case .smartTrash: return loc.text(es: "Papelera", en: "Smart Trash")
        case .systemHealth: return loc.text(es: "Salud del Mac", en: "Mac Health")
        }
    }

    public var icon: String {
        switch self {
        case .sunburst: return "chart.pie.fill"
        case .largeFiles: return "flame.fill"
        case .caches: return "sparkles"
        case .smartTrash: return "trash.fill"
        case .systemHealth: return "heart.text.square.fill"
        }
    }
}

@MainActor
public final class DiskAnalyzerWindowController {
    public static let shared = DiskAnalyzerWindowController()
    private var window: NSWindow?

    public func show(viewModel: ExplorerViewModel, initialURL: URL, initialTab: DiskAnalyzerTab = .sunburst) {
        let loc = LocalizationManager.shared
        let rootView = DiskAnalyzerModalView(viewModel: viewModel, initialURL: initialURL, initialTab: initialTab) { [weak self] in
            self?.window?.close()
        }
        if let existing = window {
            existing.contentView = NSHostingView(rootView: rootView)
            existing.title = loc.text(es: "Analizador de Disco y Salud (DaisyDisk)", en: "Disk Analyzer & Health (DaisyDisk)")
            existing.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            return
        }
        let created = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 1060, height: 700),
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered,
            defer: false
        )
        created.minSize = NSSize(width: 820, height: 580)
        created.title = loc.text(es: "Analizador de Disco y Salud (DaisyDisk)", en: "Disk Analyzer & Health (DaisyDisk)")
        created.isReleasedWhenClosed = false
        created.center()
        created.contentView = NSHostingView(rootView: rootView)
        created.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        window = created
    }
}

/// Suite de Análisis Visual de Disco tipo DaisyDisk + Limpiador + Papelera Inteligente + Salud del Mac (#11–#15).
public struct DiskAnalyzerModalView: View {
    @Bindable var viewModel: ExplorerViewModel
    @Bindable private var loc = LocalizationManager.shared
    @Environment(\.dismiss) private var dismiss

    private let onCloseWindow: (() -> Void)?

    @ViewState private var selectedTab: DiskAnalyzerTab
    @ViewState private var rootURL: URL
    @ViewState private var isScanning: Bool = false
    @ViewState private var report: DiskAnalysisReport? = nil
    @ViewState private var navigationStack: [DiskUsageNode] = []
    @ViewState private var hoveredNode: DiskUsageNode? = nil
    @ViewState private var collectorTray: [DiskUsageNode] = []
    @ViewState private var showForgottenOnly: Bool = false

    @ViewState private var cacheCategories: [SafeCacheCategory] = []
    @ViewState private var selectedCacheIDs: Set<String> = []
    @ViewState private var isScanningCaches: Bool = false

    @ViewState private var trashItems: [SmartTrashItem] = []
    @ViewState private var trashOldOnly: Bool = false
    @ViewState private var isScanningTrash: Bool = false

    @ViewState private var healthSnapshot: SystemHealthSnapshot = SystemHealthMonitorService.captureSnapshot()
    @ViewState private var statusBanner: String? = nil

    public init(
        viewModel: ExplorerViewModel,
        initialURL: URL,
        initialTab: DiskAnalyzerTab = .sunburst,
        onCloseWindow: (() -> Void)? = nil
    ) {
        self.viewModel = viewModel
        _rootURL = ViewState(initialValue: initialURL)
        _selectedTab = ViewState(initialValue: initialTab)
        self.onCloseWindow = onCloseWindow
    }

    private var activeNode: DiskUsageNode? {
        navigationStack.last ?? report?.rootNode
    }

    public var body: some View {
        VStack(spacing: 0) {
            topHeader
            Divider()
            tabContent
        }
        .frame(minWidth: 820, minHeight: 580)
        .background(Color(nsColor: .windowBackgroundColor))
        .task {
            await runDiskScan()
            await loadCaches()
            await loadTrash()
        }
    }

    private var topHeader: some View {
        HStack(spacing: 12) {
            Image(systemName: "internaldrive.fill")
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(Color.accentColor)

            Picker("", selection: $selectedTab) {
                ForEach(DiskAnalyzerTab.allCases) { tab in
                    Label(tab.title(using: loc), systemImage: tab.icon).tag(tab)
                }
            }
            .pickerStyle(.segmented)
            .frame(maxWidth: 620)

            Spacer()

            if let statusBanner {
                Text(statusBanner)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.green)
            }

            Button(loc.text(es: "Cerrar", en: "Close")) {
                if let onCloseWindow { onCloseWindow() } else { dismiss() }
            }
                .buttonStyle(.bordered)
                .controlSize(.small)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(.bar)
    }

    @ViewBuilder
    private var tabContent: some View {
        switch selectedTab {
        case .sunburst:
            sunburstTab
        case .largeFiles:
            largeFilesTab
        case .caches:
            cachesTab
        case .smartTrash:
            smartTrashTab
        case .systemHealth:
            systemHealthTab
        }
    }

    // MARK: - 1. Mapa Radial tipo DaisyDisk (#11)

    private var sunburstTab: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Text(loc.text(es: "Carpeta:", en: "Folder:"))
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(.secondary)
                Text(rootURL.path(percentEncoded: false))
                    .font(.system(size: 11.5, weight: .medium))
                    .lineLimit(1)
                    .truncationMode(.middle)
                Button(loc.text(es: "Elegir…", en: "Browse…")) {
                    let panel = NSOpenPanel()
                    panel.canChooseDirectories = true
                    panel.canChooseFiles = false
                    panel.directoryURL = rootURL
                    if panel.runModal() == .OK, let u = panel.url {
                        rootURL = u
                        Task { await runDiskScan() }
                    }
                }
                .buttonStyle(.bordered)
                .controlSize(.mini)

                Spacer()

                if navigationStack.count > 1 {
                    Button {
                        navigationStack.removeLast()
                    } label: {
                        Label(loc.text(es: "Subir nivel", en: "Level Up"), systemImage: "chevron.left")
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }

                Button {
                    Task { await runDiskScan() }
                } label: {
                    Label(loc.text(es: "Reescanear", en: "Rescan"), systemImage: "arrow.clockwise")
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
                .disabled(isScanning)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)

            Divider()

            if isScanning {
                VStack(spacing: 12) {
                    Spacer()
                    ProgressView()
                    Text(loc.text(es: "Analizando espacio en disco…", en: "Analyzing disk space…"))
                        .font(.system(size: 13))
                        .foregroundStyle(.secondary)
                    Spacer()
                }
            } else if let current = activeNode {
                HSplitView {
                    ZStack {
                        SunburstCanvasView(
                            root: current,
                            hoveredNode: $hoveredNode,
                            onSelectNode: { node in
                                if node.isDirectory && !node.children.isEmpty {
                                    navigationStack.append(node)
                                } else {
                                    stageInCollector(node)
                                }
                            }
                        )
                        .padding(16)

                        VStack(spacing: 3) {
                            Text(hoveredNode?.name ?? current.name)
                                .font(.system(size: 13, weight: .bold))
                                .lineLimit(2)
                                .multilineTextAlignment(.center)
                                .frame(maxWidth: 120)
                            Text(ByteCountFormatter.string(fromByteCount: hoveredNode?.sizeBytes ?? current.sizeBytes, countStyle: .file))
                                .font(.system(size: 11.5, weight: .semibold).monospacedDigit())
                                .foregroundStyle(.secondary)
                            if let hovered = hoveredNode, current.sizeBytes > 0 {
                                let pct = (Double(hovered.sizeBytes) / Double(current.sizeBytes)) * 100.0
                                Text(String(format: "%.1f%%", pct))
                                    .font(.system(size: 10.5, weight: .bold).monospacedDigit())
                                    .foregroundStyle(Color.accentColor)
                            }
                        }
                        .allowsHitTesting(false)
                    }
                    .frame(minWidth: 380, maxWidth: .infinity, maxHeight: .infinity)

                    List(current.children.prefix(80)) { child in
                        HStack(spacing: 8) {
                            Image(systemName: child.isDirectory ? "folder.fill" : "doc")
                                .foregroundStyle(child.isDirectory ? Color.accentColor : Color.secondary)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(child.name)
                                    .font(.system(size: 12, weight: .medium))
                                    .lineLimit(1)
                                Text(ByteCountFormatter.string(fromByteCount: child.sizeBytes, countStyle: .file))
                                    .font(.system(size: 10.5).monospacedDigit())
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            if child.isDirectory && !child.children.isEmpty {
                                Button {
                                    navigationStack.append(child)
                                } label: {
                                    Image(systemName: "chevron.right")
                                        .font(.system(size: 11))
                                }
                                .buttonStyle(.borderless)
                            }
                            Button {
                                stageInCollector(child)
                            } label: {
                                Image(systemName: "trash")
                                    .font(.system(size: 11))
                                    .foregroundStyle(.red)
                            }
                            .buttonStyle(.borderless)
                            .help(loc.text(es: "Agregar a bandeja de borrado", en: "Stage for Trash"))
                        }
                    }
                    .listStyle(.inset)
                    .frame(minWidth: 300, maxWidth: 380)
                }
            }

            Divider()

            // Bandeja de borrado seguro
            HStack(spacing: 10) {
                Image(systemName: "tray.full.fill")
                    .foregroundStyle(.red)
                let stagedBytes = collectorTray.reduce(Int64(0)) { $0 + $1.sizeBytes }
                Text(loc.text(
                    es: "Bandeja de borrado: \(collectorTray.count) ítems (\(ByteCountFormatter.string(fromByteCount: stagedBytes, countStyle: .file)))",
                    en: "Delete Tray: \(collectorTray.count) items (\(ByteCountFormatter.string(fromByteCount: stagedBytes, countStyle: .file)))"
                ))
                .font(.system(size: 11.5, weight: .medium))
                Spacer()
                if !collectorTray.isEmpty {
                    Button(loc.text(es: "Vaciar bandeja", en: "Clear Tray")) {
                        collectorTray.removeAll()
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)

                    Button(loc.text(es: "Mover a Papelera", en: "Move to Trash")) {
                        trashStagedItems()
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.red)
                    .controlSize(.small)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 9)
            .background(.bar)
        }
    }

    // MARK: - 2. Top 100 Más Pesados y Archivos Olvidados (#12)

    private var largeFilesTab: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                Toggle(loc.text(es: "Solo olvidados (> 50 MB y > 3 meses sin abrir)", en: "Forgotten only (> 50 MB & unopened > 3 mo)"), isOn: $showForgottenOnly)
                    .toggleStyle(.checkbox)
                    .font(.system(size: 12))
                Spacer()
                let items = showForgottenOnly ? (report?.forgottenFiles ?? []) : (report?.topLargestFiles ?? [])
                Text(loc.text(es: "\(items.count) archivos", en: "\(items.count) files"))
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 9)

            Divider()

            let items = showForgottenOnly ? (report?.forgottenFiles ?? []) : (report?.topLargestFiles ?? [])
            List(items) { item in
                HStack(spacing: 10) {
                    Image(systemName: "doc.fill")
                        .foregroundStyle(Color.accentColor)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(item.name)
                            .font(.system(size: 12, weight: .semibold))
                            .lineLimit(1)
                        Text(item.url.deletingLastPathComponent().path(percentEncoded: false))
                            .font(.system(size: 10.5))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .truncationMode(.head)
                    }
                    Spacer()
                    if let acc = item.lastAccessedDate {
                        Text(acc.formatted(date: .abbreviated, time: .omitted))
                            .font(.system(size: 10.5))
                            .foregroundStyle(.tertiary)
                    }
                    Text(ByteCountFormatter.string(fromByteCount: item.sizeBytes, countStyle: .file))
                        .font(.system(size: 11.5, weight: .bold).monospacedDigit())
                        .frame(width: 80, alignment: .trailing)

                    Button {
                        NSWorkspace.shared.activateFileViewerSelecting([item.url])
                    } label: {
                        Image(systemName: "magnifyingglass")
                    }
                    .buttonStyle(.borderless)
                    .help(loc.text(es: "Mostrar en Finder", en: "Reveal in Finder"))

                    Button {
                        try? FileManager.default.trashItem(at: item.url, resultingItemURL: nil)
                        Task { await runDiskScan() }
                    } label: {
                        Image(systemName: "trash")
                            .foregroundStyle(.red)
                    }
                    .buttonStyle(.borderless)
                }
            }
            .listStyle(.inset)
        }
    }

    // MARK: - 3. Limpiador Seguro de Cachés (#13)

    private var cachesTab: some View {
        VStack(spacing: 0) {
            if isScanningCaches {
                Spacer()
                ProgressView(loc.text(es: "Buscando cachés seguras…", en: "Scanning safe caches…"))
                Spacer()
            } else {
                List(cacheCategories) { cat in
                    HStack(spacing: 10) {
                        Toggle("", isOn: Binding(
                            get: { selectedCacheIDs.contains(cat.id) },
                            set: { on in
                                if on { selectedCacheIDs.insert(cat.id) } else { selectedCacheIDs.remove(cat.id) }
                            }
                        ))
                        .toggleStyle(.checkbox)
                        .labelsHidden()

                        VStack(alignment: .leading, spacing: 2) {
                            Text(loc.text(es: cat.titleES, en: cat.titleEN))
                                .font(.system(size: 12.5, weight: .semibold))
                            Text(loc.text(es: cat.detailES, en: cat.detailEN))
                                .font(.system(size: 11))
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Text(ByteCountFormatter.string(fromByteCount: cat.totalBytes, countStyle: .file))
                            .font(.system(size: 12, weight: .bold).monospacedDigit())
                            .foregroundStyle(Color.accentColor)
                    }
                    .padding(.vertical, 3)
                }
                .listStyle(.inset)

                Divider()

                HStack {
                    let reclaimable = cacheCategories.filter { selectedCacheIDs.contains($0.id) }.reduce(Int64(0)) { $0 + $1.totalBytes }
                    Text(loc.text(
                        es: "Seleccionado para liberar: \(ByteCountFormatter.string(fromByteCount: reclaimable, countStyle: .file))",
                        en: "Selected to free: \(ByteCountFormatter.string(fromByteCount: reclaimable, countStyle: .file))"
                    ))
                    .font(.system(size: 12, weight: .semibold))
                    Spacer()
                    Button(loc.text(es: "Mover cachés seleccionadas a Papelera", en: "Move Selected Caches to Trash")) {
                        cleanSelectedCaches()
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.red)
                    .controlSize(.small)
                    .disabled(selectedCacheIDs.isEmpty)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .background(.bar)
            }
        }
    }

    // MARK: - 4. Papelera Inteligente (#15)

    private var smartTrashTab: some View {
        let cutoff = Date().addingTimeInterval(-30 * 86_400)
        let displayed = trashOldOnly
            ? trashItems.filter { ($0.modifiedDate ?? Date()) < cutoff }
            : trashItems
        let totalBytes = displayed.reduce(Int64(0)) { $0 + $1.sizeBytes }

        return VStack(spacing: 0) {
            HStack(spacing: 12) {
                Toggle(loc.text(es: "Solo archivos de más de 30 días", en: "Items older than 30 days only"), isOn: $trashOldOnly)
                    .toggleStyle(.checkbox)
                    .font(.system(size: 12))
                Spacer()
                Text(loc.text(
                    es: "Recuperable: \(ByteCountFormatter.string(fromByteCount: totalBytes, countStyle: .file))",
                    en: "Recoverable: \(ByteCountFormatter.string(fromByteCount: totalBytes, countStyle: .file))"
                ))
                .font(.system(size: 12, weight: .bold).monospacedDigit())
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 9)

            Divider()

            List(displayed) { item in
                HStack(spacing: 10) {
                    Image(systemName: item.isDirectory ? "folder.fill" : "doc")
                        .foregroundStyle(.secondary)
                    Text(item.name)
                        .font(.system(size: 12))
                        .lineLimit(1)
                    Spacer()
                    if let d = item.modifiedDate {
                        Text(d.formatted(date: .abbreviated, time: .omitted))
                            .font(.system(size: 10.5))
                            .foregroundStyle(.tertiary)
                    }
                    Text(ByteCountFormatter.string(fromByteCount: item.sizeBytes, countStyle: .file))
                        .font(.system(size: 11.5, weight: .semibold).monospacedDigit())
                        .frame(width: 80, alignment: .trailing)
                    Button {
                        try? FileManager.default.removeItem(at: item.url)
                        Task { await loadTrash() }
                    } label: {
                        Image(systemName: "xmark.bin.fill")
                            .foregroundStyle(.red)
                    }
                    .buttonStyle(.borderless)
                    .help(loc.text(es: "Eliminar permanentemente", en: "Delete permanently"))
                }
            }
            .listStyle(.inset)

            Divider()

            HStack {
                Spacer()
                Button(loc.text(es: "Vaciar mostrados permanentemente", en: "Permanently Delete Shown")) {
                    for item in displayed {
                        try? FileManager.default.removeItem(at: item.url)
                    }
                    statusBanner = loc.text(es: "Papelera limpiada", en: "Trash cleaned")
                    Task { await loadTrash() }
                }
                .buttonStyle(.borderedProminent)
                .tint(.red)
                .controlSize(.small)
                .disabled(displayed.isEmpty)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(.bar)
        }
    }

    // MARK: - 5. Salud del Mac (#14)

    private var systemHealthTab: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Text(loc.text(es: "Estado en vivo del sistema", en: "Live System Health"))
                        .font(.system(size: 15, weight: .bold))
                    Spacer()
                    Button {
                        healthSnapshot = SystemHealthMonitorService.captureSnapshot()
                    } label: {
                        Label(loc.text(es: "Actualizar", en: "Refresh"), systemImage: "arrow.clockwise")
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }

                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
                    healthCard(
                        title: "CPU",
                        icon: "cpu",
                        value: String(format: "%.1f%%", healthSnapshot.cpuUsagePercent),
                        subtitle: loc.text(es: "Uso instantáneo del procesador", en: "Current processor load"),
                        progress: healthSnapshot.cpuUsagePercent / 100.0,
                        tint: healthSnapshot.cpuUsagePercent > 80 ? .red : .blue
                    )
                    healthCard(
                        title: "RAM",
                        icon: "memorychip",
                        value: "\(ByteCountFormatter.string(fromByteCount: Int64(healthSnapshot.ramUsedBytes), countStyle: .memory)) / \(ByteCountFormatter.string(fromByteCount: Int64(healthSnapshot.ramTotalBytes), countStyle: .memory))",
                        subtitle: loc.text(es: "Memoria activa + cableada + comprimida", en: "Active + wired + compressed memory"),
                        progress: healthSnapshot.ramUsageFraction,
                        tint: healthSnapshot.ramUsageFraction > 0.85 ? .orange : .green
                    )
                    healthCard(
                        title: loc.text(es: "Disco SSD", en: "SSD Storage"),
                        icon: "internaldrive",
                        value: "\(ByteCountFormatter.string(fromByteCount: healthSnapshot.diskFreeBytes, countStyle: .file)) \(loc.text(es: "libres", en: "free"))",
                        subtitle: "\(ByteCountFormatter.string(fromByteCount: healthSnapshot.diskUsedBytes, countStyle: .file)) / \(ByteCountFormatter.string(fromByteCount: healthSnapshot.diskTotalBytes, countStyle: .file))",
                        progress: healthSnapshot.diskUsageFraction,
                        tint: healthSnapshot.diskUsageFraction > 0.90 ? .red : .indigo
                    )
                    healthCard(
                        title: loc.text(es: "Temperatura y SMART", en: "Thermal & SMART"),
                        icon: "thermometer.medium",
                        value: thermalLabel(healthSnapshot.thermalState),
                        subtitle: "SMART: \(healthSnapshot.smartStatus) · Uptime: \(Int(healthSnapshot.uptimeSeconds / 3600))h",
                        progress: thermalFraction(healthSnapshot.thermalState),
                        tint: healthSnapshot.thermalState == .nominal ? .green : .orange
                    )
                }
            }
            .padding(20)
        }
    }

    private func healthCard(title: String, icon: String, value: String, subtitle: String, progress: Double, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Image(systemName: icon)
                    .foregroundStyle(tint)
                Text(title)
                    .font(.system(size: 13, weight: .bold))
                Spacer()
                Text(value)
                    .font(.system(size: 12.5, weight: .semibold).monospacedDigit())
            }
            ProgressView(value: min(1, max(0, progress)))
                .tint(tint)
            Text(subtitle)
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 12).fill(Color.primary.opacity(0.04)))
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.7))
    }

    private func thermalLabel(_ state: ProcessInfo.ThermalState) -> String {
        switch state {
        case .nominal: return loc.text(es: "Normal (Fresco)", en: "Nominal (Cool)")
        case .fair: return loc.text(es: "Tibio", en: "Fair")
        case .serious: return loc.text(es: "Alto", en: "Serious")
        case .critical: return loc.text(es: "Crítico", en: "Critical")
        @unknown default: return "Nominal"
        }
    }

    private func thermalFraction(_ state: ProcessInfo.ThermalState) -> Double {
        switch state {
        case .nominal: return 0.25
        case .fair: return 0.55
        case .serious: return 0.80
        case .critical: return 1.0
        @unknown default: return 0.25
        }
    }

    // MARK: - Actions

    private func runDiskScan() async {
        isScanning = true
        let rep = await DiskAnalyzerService.analyzeDirectory(at: rootURL)
        report = rep
        navigationStack = [rep.rootNode]
        isScanning = false
    }

    private func loadCaches() async {
        isScanningCaches = true
        cacheCategories = await DiskAnalyzerService.scanSafeCaches()
        selectedCacheIDs = Set(cacheCategories.map(\.id))
        isScanningCaches = false
    }

    private func loadTrash() async {
        isScanningTrash = true
        trashItems = await DiskAnalyzerService.scanTrash()
        isScanningTrash = false
    }

    private func stageInCollector(_ node: DiskUsageNode) {
        if !collectorTray.contains(where: { $0.id == node.id }) {
            collectorTray.append(node)
        }
    }

    private func trashStagedItems() {
        let fm = FileManager.default
        var moved = 0
        for item in collectorTray {
            if (try? fm.trashItem(at: item.url, resultingItemURL: nil)) != nil {
                moved += 1
            }
        }
        collectorTray.removeAll()
        statusBanner = loc.text(es: "\(moved) ítems movidos a Papelera", en: "\(moved) items moved to Trash")
        viewModel.refresh(preservingSelection: true)
        Task {
            await runDiskScan()
            await loadTrash()
        }
    }

    private func cleanSelectedCaches() {
        let fm = FileManager.default
        let targets = cacheCategories.filter { selectedCacheIDs.contains($0.id) }.flatMap(\.targetURLs)
        var cleaned = 0
        for url in targets {
            if (try? fm.trashItem(at: url, resultingItemURL: nil)) != nil {
                cleaned += 1
            }
        }
        statusBanner = loc.text(es: "Limpiados \(cleaned) elementos de caché", en: "Cleaned \(cleaned) cache items")
        Task {
            await loadCaches()
            await loadTrash()
        }
    }
}

// MARK: - Gráfico Sunburst Interactivo tipo DaisyDisk

private struct SunburstCanvasView: View {
    let root: DiskUsageNode
    @Binding var hoveredNode: DiskUsageNode?
    let onSelectNode: (DiskUsageNode) -> Void

    private struct ArcSegment {
        let node: DiskUsageNode
        let startAngle: Double
        let endAngle: Double
        let innerR: CGFloat
        let outerR: CGFloat
        let color: Color
    }

    @ViewState private var segments: [ArcSegment] = []

    private let palette: [Color] = [
        .blue, .teal, .orange, .purple, .pink, .green, .indigo, .cyan, .mint, .yellow
    ]

    var body: some View {
        GeometryReader { geo in
            let size = min(geo.size.width, geo.size.height)
            let center = CGPoint(x: geo.size.width / 2, y: geo.size.height / 2)
            let computed = buildSegments(maxRadius: max(80, size * 0.46))

            Canvas { ctx, _ in
                for seg in computed {
                    var path = Path()
                    path.addArc(center: center, radius: seg.outerR, startAngle: .radians(seg.startAngle), endAngle: .radians(seg.endAngle), clockwise: false)
                    path.addArc(center: center, radius: seg.innerR, startAngle: .radians(seg.endAngle), endAngle: .radians(seg.startAngle), clockwise: true)
                    path.closeSubpath()

                    let isHovered = hoveredNode?.id == seg.node.id
                    ctx.fill(path, with: .color(seg.color.opacity(isHovered ? 0.95 : 0.78)))
                    ctx.stroke(path, with: .color(.white.opacity(0.65)), lineWidth: 1.0)
                }
            }
            .contentShape(Rectangle())
            .onContinuousHover { phase in
                switch phase {
                case .active(let pt):
                    hoveredNode = hitTest(point: pt, center: center, segments: computed)
                case .ended:
                    hoveredNode = nil
                }
            }
            .onTapGesture { pt in
                if let hit = hitTest(point: pt, center: center, segments: computed) {
                    onSelectNode(hit)
                }
            }
        }
    }

    private func buildSegments(maxRadius: CGFloat) -> [ArcSegment] {
        guard root.sizeBytes > 0 else { return [] }
        let innerStart: CGFloat = 66
        let ringWidth = max(24, (maxRadius - innerStart) / 3.0)
        var result: [ArcSegment] = []

        func addRing(parent: DiskUsageNode, start: Double, end: Double, depth: Int, colorOffset: Int) {
            guard depth < 3, !parent.children.isEmpty else { return }
            let totalBytes = max(parent.sizeBytes, parent.children.reduce(Int64(0)) { $0 + $1.sizeBytes })
            guard totalBytes > 0 else { return }

            let inner = innerStart + CGFloat(depth) * ringWidth
            let outer = inner + ringWidth - 3
            var cursor = start
            let span = end - start
            let minSweep = 0.035

            var visibleChildren: [DiskUsageNode] = []
            var otherBytes: Int64 = 0
            var otherCount = 0

            for (idx, child) in parent.children.enumerated() {
                let frac = Double(child.sizeBytes) / Double(totalBytes)
                let sweep = span * frac
                if idx < 14 && sweep >= minSweep {
                    visibleChildren.append(child)
                } else {
                    otherBytes += child.sizeBytes
                    otherCount += 1
                }
            }

            for (idx, child) in visibleChildren.enumerated() {
                let frac = Double(child.sizeBytes) / Double(totalBytes)
                let sweep = span * frac
                let col = palette[(colorOffset + idx) % palette.count]
                result.append(ArcSegment(
                    node: child,
                    startAngle: cursor,
                    endAngle: cursor + sweep,
                    innerR: inner,
                    outerR: outer,
                    color: depth == 0 ? col : col.opacity(0.84)
                ))
                addRing(parent: child, start: cursor, end: cursor + sweep, depth: depth + 1, colorOffset: colorOffset + idx)
                cursor += sweep
            }

            if otherBytes > 0 {
                let remainingSweep = max(0, end - cursor)
                if remainingSweep > 0.005 {
                    let otherNode = DiskUsageNode(
                        url: parent.url,
                        name: "\(otherCount) otros ítems",
                        isDirectory: false,
                        sizeBytes: otherBytes,
                        children: []
                    )
                    result.append(ArcSegment(
                        node: otherNode,
                        startAngle: cursor,
                        endAngle: cursor + remainingSweep,
                        innerR: inner,
                        outerR: outer,
                        color: .gray.opacity(0.55)
                    ))
                }
            }
        }

        addRing(parent: root, start: -.pi / 2, end: 1.5 * .pi, depth: 0, colorOffset: 0)
        return result
    }

    private func hitTest(point: CGPoint, center: CGPoint, segments: [ArcSegment]) -> DiskUsageNode? {
        let dx = point.x - center.x
        let dy = point.y - center.y
        let r = hypot(dx, dy)
        var angle = atan2(dy, dx)
        if angle < -.pi / 2 { angle += 2 * .pi }
        for seg in segments {
            if r >= seg.innerR && r <= seg.outerR && angle >= seg.startAngle && angle <= seg.endAngle {
                return seg.node
            }
        }
        return nil
    }
}
