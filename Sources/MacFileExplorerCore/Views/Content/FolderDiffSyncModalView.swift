import AppKit
import SwiftUI

/// Modal de Comparador y Sincronizador de Carpetas (#3).
public struct FolderDiffSyncModalView: View {
    @Bindable var viewModel: ExplorerViewModel
    @Bindable private var loc = LocalizationManager.shared
    @Environment(\.dismiss) private var dismiss

    @ViewState private var leftFolderURL: URL
    @ViewState private var rightFolderURL: URL
    @ViewState private var verifyChecksums: Bool = false
    @ViewState private var showIdentical: Bool = false
    @ViewState private var isScanning: Bool = false
    @ViewState private var isSyncing: Bool = false
    @ViewState private var entries: [FolderDiffEntry] = []
    @ViewState private var statusMessage: String? = nil

    public init(viewModel: ExplorerViewModel, initialLeft: URL, initialRight: URL? = nil) {
        self.viewModel = viewModel
        _leftFolderURL = ViewState(initialValue: initialLeft)
        _rightFolderURL = ViewState(initialValue: initialRight ?? initialLeft)
    }

    private var filteredEntries: [FolderDiffEntry] {
        showIdentical ? entries : entries.filter { $0.status != .identical }
    }

    private var diffCount: Int {
        entries.filter { $0.status != .identical }.count
    }

    public var body: some View {
        VStack(spacing: 0) {
            headerBar
            Divider()
            folderPickersBar
            Divider()
            resultsTable
            Divider()
            footerBar
        }
        .frame(width: 820, height: 560)
        .background(Color(nsColor: .windowBackgroundColor))
        .task {
            if leftFolderURL != rightFolderURL {
                await runCompare()
            }
        }
    }

    private var headerBar: some View {
        HStack(spacing: 10) {
            Image(systemName: "arrow.triangle.2.circlepath.doc.on.clipboard")
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(Color.accentColor)
            VStack(alignment: .leading, spacing: 1) {
                Text(loc.text(es: "Comparar y Sincronizar Carpetas", en: "Compare & Sync Folders"))
                    .font(.system(size: 14, weight: .bold))
                Text(loc.text(
                    es: "Detectá archivos nuevos, modificados o faltantes antes de copiar",
                    en: "Spot added, newer, or missing files before syncing"
                ))
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
            }
            Spacer()
            Button(loc.text(es: "Cerrar", en: "Close")) {
                dismiss()
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 11)
        .background(.bar)
    }

    private var folderPickersBar: some View {
        VStack(spacing: 8) {
            HStack(spacing: 12) {
                folderChip(
                    label: loc.text(es: "Izquierda:", en: "Left:"),
                    url: leftFolderURL,
                    onPick: { if let u = pickFolder(initial: leftFolderURL) { leftFolderURL = u } }
                )
                folderChip(
                    label: loc.text(es: "Derecha:", en: "Right:"),
                    url: rightFolderURL,
                    onPick: { if let u = pickFolder(initial: rightFolderURL) { rightFolderURL = u } }
                )
                Button {
                    Task { await runCompare() }
                } label: {
                    Label(loc.text(es: "Comparar", en: "Compare"), systemImage: "magnifyingglass")
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
                .disabled(isScanning || isSyncing)
            }

            HStack(spacing: 14) {
                Toggle(loc.text(es: "Verificar contenido exacto (SHA-256)", en: "Verify exact content (SHA-256)"), isOn: $verifyChecksums)
                    .toggleStyle(.checkbox)
                    .font(.system(size: 11.5))
                Toggle(loc.text(es: "Mostrar idénticos", en: "Show identical"), isOn: $showIdentical)
                    .toggleStyle(.checkbox)
                    .font(.system(size: 11.5))
                Spacer()
                if isScanning {
                    ProgressView().controlSize(.small)
                } else {
                    Text(loc.text(
                        es: "\(diffCount) diferencias · \(entries.count) elementos analizados",
                        en: "\(diffCount) differences · \(entries.count) items scanned"
                    ))
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
    }

    private func folderChip(label: String, url: URL, onPick: @escaping () -> Void) -> some View {
        HStack(spacing: 6) {
            Text(label)
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(.secondary)
            Text(url.lastPathComponent)
                .font(.system(size: 11.5, weight: .medium))
                .lineLimit(1)
                .truncationMode(.middle)
                .help(url.path(percentEncoded: false))
            Spacer(minLength: 4)
            Button(loc.text(es: "Elegir…", en: "Browse…"), action: onPick)
                .buttonStyle(.bordered)
                .controlSize(.mini)
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 5)
        .background(RoundedRectangle(cornerRadius: 7).fill(Color.primary.opacity(0.05)))
    }

    private var resultsTable: some View {
        List(filteredEntries) { entry in
            HStack(spacing: 10) {
                Image(systemName: entry.isDirectory ? "folder.fill" : "doc")
                    .foregroundStyle(entry.isDirectory ? Color.accentColor : Color.secondary)
                    .frame(width: 16)
                Text(entry.relativePath)
                    .font(.system(size: 12))
                    .lineLimit(1)
                    .truncationMode(.middle)
                Spacer()
                statusBadge(for: entry.status)
                Text(sizeLabel(entry))
                    .font(.system(size: 11).monospacedDigit())
                    .foregroundStyle(.secondary)
                    .frame(width: 120, alignment: .trailing)
            }
            .padding(.vertical, 2)
        }
        .listStyle(.inset)
    }

    private func statusBadge(for status: FolderDiffStatus) -> some View {
        let (text, color): (String, Color) = {
            switch status {
            case .onlyLeft: return (loc.text(es: "Solo izquierda", en: "Left only"), .blue)
            case .onlyRight: return (loc.text(es: "Solo derecha", en: "Right only"), .purple)
            case .leftNewer: return (loc.text(es: "Izq. más nuevo", en: "Left newer"), .green)
            case .rightNewer: return (loc.text(es: "Der. más nuevo", en: "Right newer"), .orange)
            case .differentSameDate: return (loc.text(es: "Distinto tamaño", en: "Different"), .red)
            case .identical: return (loc.text(es: "Idéntico", en: "Identical"), .gray)
            }
        }()
        return Text(text)
            .font(.system(size: 10.5, weight: .semibold))
            .foregroundStyle(color)
            .padding(.horizontal, 7)
            .padding(.vertical, 2)
            .background(Capsule().fill(color.opacity(0.14)))
    }

    private func sizeLabel(_ entry: FolderDiffEntry) -> String {
        let l = entry.leftSize.map { ByteCountFormatter.string(fromByteCount: $0, countStyle: .file) } ?? "—"
        let r = entry.rightSize.map { ByteCountFormatter.string(fromByteCount: $0, countStyle: .file) } ?? "—"
        return "\(l) ↔ \(r)"
    }

    private var footerBar: some View {
        HStack(spacing: 10) {
            if let statusMessage {
                Text(statusMessage)
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(.green)
            }
            Spacer()
            Button(loc.text(es: "Sincronizar Izq → Der", en: "Sync Left → Right")) {
                Task { await runSync(.leftToRightMirror) }
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
            .disabled(diffCount == 0 || isSyncing)

            Button(loc.text(es: "Sincronizar Der → Izq", en: "Sync Right → Left")) {
                Task { await runSync(.rightToLeftMirror) }
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
            .disabled(diffCount == 0 || isSyncing)

            Button(loc.text(es: "Sincronizar Ambos (Más nuevo gana)", en: "Two-Way Sync (Newest Wins)")) {
                Task { await runSync(.twoWayNewestWins) }
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.small)
            .disabled(diffCount == 0 || isSyncing)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(.bar)
    }

    private func pickFolder(initial: URL) -> URL? {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.directoryURL = initial
        return panel.runModal() == .OK ? panel.url : nil
    }

    private func runCompare() async {
        isScanning = true
        statusMessage = nil
        do {
            entries = try await FolderSyncService.compare(
                leftRoot: leftFolderURL,
                rightRoot: rightFolderURL,
                verifyChecksums: verifyChecksums
            )
        } catch {
            statusMessage = error.localizedDescription
        }
        isScanning = false
    }

    private func runSync(_ direction: FolderSyncDirection) async {
        isSyncing = true
        do {
            let count = try await FolderSyncService.synchronize(
                entries: entries,
                leftRoot: leftFolderURL,
                rightRoot: rightFolderURL,
                direction: direction,
                moveReplacedToTrash: true
            )
            statusMessage = loc.text(
                es: "Sincronizados \(count) elementos (reemplazados enviados a Papelera)",
                en: "Synced \(count) items (replaced files moved to Trash)"
            )
            viewModel.refresh(preservingSelection: true)
            await runCompare()
        } catch {
            statusMessage = error.localizedDescription
        }
        isSyncing = false
    }
}
