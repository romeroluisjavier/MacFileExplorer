import AppKit
import QuickLookUI
import SwiftUI

/// Panel fijo de vista previa lateral derecha (#4) tipo Finder / Windows Explorer.
public struct InlinePreviewPaneView: View {
    @Bindable public var viewModel: ExplorerViewModel
    @Bindable private var loc = LocalizationManager.shared
    @ViewState private var asyncFolderChildCount: Int? = nil

    public init(viewModel: ExplorerViewModel) {
        self.viewModel = viewModel
    }

    private var activeItem: FileItem? {
        if let firstID = viewModel.selectedItemIDs.first {
            return viewModel.displayedItems.first(where: { $0.id == firstID })
        }
        return nil
    }

    public var body: some View {
        VStack(spacing: 0) {
            headerBar
            Divider()
            if let item = activeItem {
                previewContent(for: item)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                Divider()
                metadataFooter(for: item)
            } else {
                emptyState
            }
        }
        .background(Color(nsColor: .controlBackgroundColor))
    }

    private var headerBar: some View {
        HStack(spacing: 8) {
            Image(systemName: "sidebar.right")
                .foregroundStyle(Color.accentColor)
            Text(loc.text(es: "Vista previa", en: "Preview Pane"))
                .font(.system(size: 12, weight: .semibold))
            Spacer()
            if activeItem != nil {
                Button {
                    viewModel.isQuickLookPresented = true
                } label: {
                    Image(systemName: "arrow.up.left.and.arrow.down.right")
                        .font(.system(size: 11))
                }
                .buttonStyle(.borderless)
                .help(loc.text(es: "Abrir en Quick Look (Espacio)", en: "Open in Quick Look (Space)"))
            }
            Button {
                viewModel.isInlinePreviewPaneVisible = false
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 11))
            }
            .buttonStyle(.borderless)
            .help(loc.text(es: "Cerrar panel de vista previa", en: "Close Preview Pane"))
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
    }

    @ViewBuilder
    private func previewContent(for item: FileItem) -> some View {
        let url = item.url
        if item.isNavigableFolder {
            folderSummaryView(for: item)
        } else if let officeKind = OfficePreviewSupport.documentKind(for: url) {
            switch officeKind {
            case .csv:
                CSVSpreadsheetPreviewView(fileURL: url)
                    .id(item.id)
            case .word:
                OfficeWordPreviewView(fileURL: url)
                    .id(item.id)
            case .excel:
                OfficeExcelPreviewView(fileURL: url)
                    .id(item.id)
            case .powerpoint:
                OfficePowerPointPreviewView(fileURL: url)
                    .id(item.id)
            }
        } else if RichCodePreviewSupport.supportsRichPreview(for: url) {
            RichCodePreviewView(fileURL: url)
                .id(item.id)
        } else if QuickActionsService.isPDFURL(url) {
            PDFPreviewView(fileURL: url)
                .id(item.id)
        } else if QuickActionsService.isImageURL(url) {
            ImagePreviewEditorView(fileURL: url)
                .id(item.id)
        } else {
            genericFileView(for: item)
        }
    }

    private func folderSummaryView(for item: FileItem) -> some View {
        VStack(spacing: 12) {
            Spacer()
            Image(nsImage: NSWorkspace.shared.icon(forFile: item.url.path(percentEncoded: false)))
                .resizable()
                .aspectRatio(contentMode: .fit)
                .frame(width: 72, height: 72)
            Text(item.name)
                .font(.headline)
                .lineLimit(2)
                .multilineTextAlignment(.center)
            if let childCount = asyncFolderChildCount {
                Text(loc.text(es: "\(childCount) elementos en la carpeta", en: "\(childCount) items in folder"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                Text(loc.text(es: "Contando elementos…", en: "Counting items…"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Button(loc.text(es: "Analizar espacio…", en: "Analyze Space…")) {
                viewModel.openDiskAnalyzer(at: item.url, tabRaw: "sunburst")
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
            Spacer()
        }
        .padding(16)
        .task(id: item.id) {
            asyncFolderChildCount = nil
            let folderURL = item.url
            let count = await Task.detached(priority: .utility) {
                (try? FileManager.default.contentsOfDirectory(atPath: folderURL.path(percentEncoded: false)).count) ?? 0
            }.value
            if !Task.isCancelled {
                asyncFolderChildCount = count
            }
        }
    }

    private func genericFileView(for item: FileItem) -> some View {
        VStack(spacing: 12) {
            Spacer()
            Image(nsImage: NSWorkspace.shared.icon(forFile: item.url.path(percentEncoded: false)))
                .resizable()
                .aspectRatio(contentMode: .fit)
                .frame(width: 72, height: 72)
            Text(item.name)
                .font(.headline)
                .lineLimit(2)
                .multilineTextAlignment(.center)
            Text(item.url.pathExtension.isEmpty ? loc.text(es: "Archivo", en: "File") : item.url.pathExtension.uppercased())
                .font(.caption)
                .foregroundStyle(.secondary)
            Button(loc.text(es: "Abrir con Quick Look", en: "Open Quick Look")) {
                viewModel.isQuickLookPresented = true
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.small)
            Spacer()
        }
        .padding(16)
    }

    private func metadataFooter(for item: FileItem) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(item.name)
                .font(.system(size: 11.5, weight: .semibold))
                .lineLimit(1)
            HStack(spacing: 10) {
                if !item.isNavigableFolder, let size = item.size {
                    Text(ByteCountFormatter.string(fromByteCount: size, countStyle: .file))
                        .font(.system(size: 10.5))
                        .foregroundStyle(.secondary)
                }
                Text(item.modificationDate.formatted(date: .abbreviated, time: .shortened))
                    .font(.system(size: 10.5))
                    .foregroundStyle(.secondary)
                Spacer()
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
    }

    private var emptyState: some View {
        VStack(spacing: 10) {
            Spacer()
            Image(systemName: "doc.text.magnifyingglass")
                .font(.system(size: 36))
                .foregroundStyle(.tertiary)
            Text(loc.text(
                es: "Seleccioná un archivo o carpeta para ver su vista previa aquí",
                en: "Select a file or folder to preview it here"
            ))
            .font(.caption)
            .foregroundStyle(.secondary)
            .multilineTextAlignment(.center)
            Spacer()
        }
        .padding(20)
    }
}
