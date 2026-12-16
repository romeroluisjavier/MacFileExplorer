import AppKit
import SwiftUI

@MainActor
public final class DocumentDiffWindowController {
    public static let shared = DocumentDiffWindowController()
    private var window: NSWindow?

    public func show(leftURL: URL, rightURL: URL? = nil) {
        let loc = LocalizationManager.shared
        let rootView = DocumentDiffModalView(leftURL: leftURL, rightURL: rightURL) { [weak self] in
            self?.window?.close()
        }
        if let existing = window {
            existing.contentView = NSHostingView(rootView: rootView)
            existing.title = loc.text(es: "Comparador Visual de Documentos (KDiff)", en: "Visual Document Diff (KDiff)")
            existing.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            return
        }
        let created = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 1120, height: 700),
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered,
            defer: false
        )
        created.minSize = NSSize(width: 740, height: 480)
        created.title = loc.text(es: "Comparador Visual de Documentos (KDiff)", en: "Visual Document Diff (KDiff)")
        created.isReleasedWhenClosed = false
        created.center()
        created.contentView = NSHostingView(rootView: rootView)
        created.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        window = created
    }
}

public enum DocumentDiffDisplayMode: String, CaseIterable, Identifiable {
    case sideBySide
    case unified

    public var id: String { rawValue }
}

/// Comparador Visual de Documentos estilo KDiff (#37) con vista Lado a Lado, Merge A↔B, navegación de cambios y guardado.
public struct DocumentDiffModalView: View {
    @Bindable private var loc = LocalizationManager.shared
    @Environment(\.dismiss) private var dismiss

    private let onCloseWindow: (() -> Void)?

    @ViewState private var leftURL: URL
    @ViewState private var rightURL: URL
    @ViewState private var leftLines: [String] = []
    @ViewState private var rightLines: [String] = []
    @ViewState private var isLeftDirty: Bool = false
    @ViewState private var isRightDirty: Bool = false
    @ViewState private var result: DocumentDiffResult? = nil
    @ViewState private var isLoading: Bool = false
    @ViewState private var onlyChanges: Bool = false
    @ViewState private var ignoreWhitespace: Bool = false
    @ViewState private var displayMode: DocumentDiffDisplayMode = .sideBySide
    @ViewState private var focusedDiffIndex: Int = 0
    @ViewState private var scrollTargetRowID: Int? = nil
    @ViewState private var statusBanner: String? = nil

    public init(leftURL: URL, rightURL: URL? = nil, onCloseWindow: (() -> Void)? = nil) {
        _leftURL = ViewState(initialValue: leftURL)
        _rightURL = ViewState(initialValue: rightURL ?? leftURL)
        self.onCloseWindow = onCloseWindow
    }

    private var visibleUnifiedRows: [DocumentDiffRow] {
        guard let result else { return [] }
        return onlyChanges ? result.rows.filter { $0.kind != .unchanged } : result.rows
    }

    private var visiblePairedRows: [DocumentDiffPairedRow] {
        guard let result else { return [] }
        return onlyChanges ? result.pairedRows.filter { $0.kind != .unchanged } : result.pairedRows
    }

    private var changeRowIDs: [Int] {
        if displayMode == .sideBySide {
            return visiblePairedRows.filter { $0.kind != .unchanged }.map(\.id)
        } else {
            return visibleUnifiedRows.filter { $0.kind != .unchanged }.map(\.id)
        }
    }

    public var body: some View {
        VStack(spacing: 0) {
            topHeaderBar
            Divider()
            toolbarRow
            Divider()

            if isLoading {
                VStack {
                    Spacer()
                    ProgressView(loc.text(es: "Comparando documentos…", en: "Comparing documents…"))
                    Spacer()
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                HStack(spacing: 0) {
                    if displayMode == .sideBySide {
                        sideBySideDiffView
                    } else {
                        unifiedDiffView
                    }

                    diffOverviewMinimap
                }
            }

            if let statusBanner {
                Divider()
                HStack(spacing: 8) {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(.green)
                    Text(statusBanner)
                        .font(.system(size: 11.5))
                    Spacer()
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 6)
                .background(.bar)
            }
        }
        .frame(minWidth: 740, minHeight: 480)
        .task {
            await loadAndCompareBoth()
        }
    }

    private var topHeaderBar: some View {
        HStack(spacing: 10) {
            Image(systemName: "doc.on.doc.fill")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Color.accentColor)
            Text(loc.text(es: "Comparador Visual de Documentos (KDiff)", en: "Visual Document Diff (KDiff)"))
                .font(.system(size: 14, weight: .bold))

            Picker("", selection: $displayMode) {
                Text(loc.text(es: "Lado a lado", en: "Side-by-Side")).tag(DocumentDiffDisplayMode.sideBySide)
                Text(loc.text(es: "Unificado", en: "Unified")).tag(DocumentDiffDisplayMode.unified)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .frame(width: 210)

            Spacer()

            if let result {
                HStack(spacing: 8) {
                    Text("+\(result.addedCount)")
                        .font(.system(size: 11.5, weight: .bold).monospacedDigit())
                        .foregroundStyle(.green)
                    Text("-\(result.removedCount)")
                        .font(.system(size: 11.5, weight: .bold).monospacedDigit())
                        .foregroundStyle(.red)
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(Capsule().fill(Color.primary.opacity(0.06)))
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

    private var toolbarRow: some View {
        VStack(spacing: 6) {
            HStack(spacing: 10) {
                fileSelector(
                    title: "A:",
                    url: leftURL,
                    isDirty: isLeftDirty,
                    onChoose: {
                        if let u = pickFile(near: leftURL) {
                            leftURL = u
                            Task { await loadAndCompareBoth() }
                        }
                    },
                    onSave: { saveFile(isLeft: true, saveAs: false) },
                    onSaveAs: { saveFile(isLeft: true, saveAs: true) }
                )

                Button {
                    swapFiles()
                } label: {
                    Image(systemName: "arrow.left.arrow.right")
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .help(loc.text(es: "Intercambiar A ↔ B", en: "Swap A ↔ B"))

                fileSelector(
                    title: "B:",
                    url: rightURL,
                    isDirty: isRightDirty,
                    onChoose: {
                        if let u = pickFile(near: rightURL) {
                            rightURL = u
                            Task { await loadAndCompareBoth() }
                        }
                    },
                    onSave: { saveFile(isLeft: false, saveAs: false) },
                    onSaveAs: { saveFile(isLeft: false, saveAs: true) }
                )
            }

            HStack(spacing: 12) {
                Toggle(loc.text(es: "Solo cambios", en: "Changes only"), isOn: $onlyChanges)
                    .toggleStyle(.checkbox)
                    .font(.system(size: 11.5))

                Toggle(loc.text(es: "Ignorar espacios", en: "Ignore whitespace"), isOn: $ignoreWhitespace)
                    .toggleStyle(.checkbox)
                    .font(.system(size: 11.5))
                    .onChange(of: ignoreWhitespace) { _, _ in
                        recomputeInMemory()
                    }

                Spacer()

                HStack(spacing: 6) {
                    Button {
                        jumpToDiff(delta: -1)
                    } label: {
                        Label(loc.text(es: "Anterior", en: "Prev Diff"), systemImage: "chevron.up")
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .disabled(changeRowIDs.isEmpty)

                    Text(changeRowIDs.isEmpty
                         ? loc.text(es: "0 cambios", en: "0 diffs")
                         : "\(min(focusedDiffIndex + 1, changeRowIDs.count)) / \(changeRowIDs.count)")
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(.secondary)
                        .frame(minWidth: 56)

                    Button {
                        jumpToDiff(delta: 1)
                    } label: {
                        Label(loc.text(es: "Siguiente", en: "Next Diff"), systemImage: "chevron.down")
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .disabled(changeRowIDs.isEmpty)
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
    }

    private var sideBySideDiffView: some View {
        ScrollViewReader { proxy in
            ScrollView([.vertical, .horizontal]) {
                LazyVStack(alignment: .leading, spacing: 0) {
                    ForEach(visiblePairedRows) { row in
                        HStack(spacing: 0) {
                            // Panel Izquierdo (A)
                            HStack(spacing: 6) {
                                Text(row.leftLineNumber.map(String.init) ?? "")
                                    .font(.system(size: 10.5, design: .monospaced))
                                    .foregroundStyle(.secondary)
                                    .frame(width: 38, alignment: .trailing)

                                inlineHighlightedText(
                                    primary: row.leftText,
                                    other: row.rightText,
                                    highlightColor: .red,
                                    shouldHighlight: row.kind == .modified
                                )
                                .font(.system(size: 11.5, design: .monospaced))
                                .textSelection(.enabled)
                                .frame(minWidth: 420, maxWidth: .infinity, alignment: .leading)
                            }
                            .padding(.horizontal, 8)
                            .padding(.vertical, 2)
                            .background(leftPaneBackground(for: row.kind))

                            // Columna central de Merge estilo KDiff (→ / ←)
                            HStack(spacing: 2) {
                                if row.kind != .unchanged {
                                    Button {
                                        copyRow(row, leftToRight: true)
                                    } label: {
                                        Image(systemName: "arrow.right")
                                            .font(.system(size: 9.5, weight: .bold))
                                    }
                                    .buttonStyle(.borderless)
                                    .help(loc.text(es: "Copiar línea A → B", en: "Copy line A → B"))

                                    Button {
                                        copyRow(row, leftToRight: false)
                                    } label: {
                                        Image(systemName: "arrow.left")
                                            .font(.system(size: 9.5, weight: .bold))
                                    }
                                    .buttonStyle(.borderless)
                                    .help(loc.text(es: "Copiar línea B → A", en: "Copy line B → A"))
                                }
                            }
                            .frame(width: 38)
                            .background(Color.primary.opacity(0.04))

                            // Panel Derecho (B)
                            HStack(spacing: 6) {
                                Text(row.rightLineNumber.map(String.init) ?? "")
                                    .font(.system(size: 10.5, design: .monospaced))
                                    .foregroundStyle(.secondary)
                                    .frame(width: 38, alignment: .trailing)

                                inlineHighlightedText(
                                    primary: row.rightText,
                                    other: row.leftText,
                                    highlightColor: .green,
                                    shouldHighlight: row.kind == .modified
                                )
                                .font(.system(size: 11.5, design: .monospaced))
                                .textSelection(.enabled)
                                .frame(minWidth: 420, maxWidth: .infinity, alignment: .leading)
                            }
                            .padding(.horizontal, 8)
                            .padding(.vertical, 2)
                            .background(rightPaneBackground(for: row.kind))
                        }
                        .id(row.id)
                    }
                }
            }
            .background(Color(nsColor: .textBackgroundColor))
            .onChange(of: scrollTargetRowID) { _, newID in
                if let newID {
                    withAnimation(.easeInOut(duration: 0.18)) {
                        proxy.scrollTo(newID, anchor: .center)
                    }
                }
            }
        }
    }

    private var unifiedDiffView: some View {
        ScrollViewReader { proxy in
            ScrollView([.vertical, .horizontal]) {
                LazyVStack(alignment: .leading, spacing: 0) {
                    ForEach(visibleUnifiedRows) { row in
                        HStack(spacing: 8) {
                            Text(row.leftLineNumber.map(String.init) ?? "")
                                .font(.system(size: 10.5, design: .monospaced))
                                .foregroundStyle(.secondary)
                                .frame(width: 38, alignment: .trailing)
                            Text(row.rightLineNumber.map(String.init) ?? "")
                                .font(.system(size: 10.5, design: .monospaced))
                                .foregroundStyle(.secondary)
                                .frame(width: 38, alignment: .trailing)
                            Text(prefixSymbol(for: row.kind))
                                .font(.system(size: 11.5, weight: .bold, design: .monospaced))
                                .foregroundStyle(prefixColor(for: row.kind))
                                .frame(width: 12)
                            Text(row.text.isEmpty ? " " : row.text)
                                .font(.system(size: 11.5, design: .monospaced))
                                .textSelection(.enabled)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 2)
                        .background(rowBackground(for: row.kind))
                        .id(row.id)
                    }
                }
            }
            .background(Color(nsColor: .textBackgroundColor))
            .onChange(of: scrollTargetRowID) { _, newID in
                if let newID {
                    withAnimation(.easeInOut(duration: 0.18)) {
                        proxy.scrollTo(newID, anchor: .center)
                    }
                }
            }
        }
    }

    private var diffOverviewMinimap: some View {
        GeometryReader { geo in
            let rows = result?.pairedRows ?? []
            let total = max(1, rows.count)
            ZStack(alignment: .topLeading) {
                Color.primary.opacity(0.04)
                Canvas { ctx, size in
                    for (idx, row) in rows.enumerated() where row.kind != .unchanged {
                        let y = (CGFloat(idx) / CGFloat(total)) * size.height
                        let h = max(2.0, size.height / CGFloat(total))
                        let color: Color = switch row.kind {
                        case .modified: .orange
                        case .leftOnly: .red
                        case .rightOnly: .green
                        case .unchanged: .clear
                        }
                        ctx.fill(Path(CGRect(x: 2, y: y, width: size.width - 4, height: h)), with: .color(color.opacity(0.85)))
                    }
                }
            }
        }
        .frame(width: 14)
    }

    private func fileSelector(
        title: String,
        url: URL,
        isDirty: Bool,
        onChoose: @escaping () -> Void,
        onSave: @escaping () -> Void,
        onSaveAs: @escaping () -> Void
    ) -> some View {
        HStack(spacing: 6) {
            Text(title)
                .font(.system(size: 11.5, weight: .bold))
            Text((isDirty ? "• " : "") + url.lastPathComponent)
                .font(.system(size: 11.5, weight: isDirty ? .semibold : .regular))
                .foregroundStyle(isDirty ? Color.accentColor : .primary)
                .lineLimit(1)
                .truncationMode(.middle)
            Spacer(minLength: 4)
            Button(loc.text(es: "Cambiar…", en: "Choose…"), action: onChoose)
                .buttonStyle(.bordered)
                .controlSize(.mini)
            Button(loc.text(es: "Guardar", en: "Save"), action: onSave)
                .buttonStyle(.borderedProminent)
                .controlSize(.mini)
                .disabled(!isDirty)
            Button(loc.text(es: "Guardar como…", en: "Save As…"), action: onSaveAs)
                .buttonStyle(.bordered)
                .controlSize(.mini)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(RoundedRectangle(cornerRadius: 6).fill(Color.primary.opacity(0.05)))
    }

    private func inlineHighlightedText(
        primary: String,
        other: String,
        highlightColor: Color,
        shouldHighlight: Bool
    ) -> Text {
        let display = primary.isEmpty ? " " : primary
        guard shouldHighlight, !primary.isEmpty, !other.isEmpty, primary != other else {
            return Text(display)
        }
        let pChars = Array(primary)
        let oChars = Array(other)
        var prefixLen = 0
        while prefixLen < pChars.count && prefixLen < oChars.count && pChars[prefixLen] == oChars[prefixLen] {
            prefixLen += 1
        }
        var suffixLen = 0
        while suffixLen < (pChars.count - prefixLen) &&
                suffixLen < (oChars.count - prefixLen) &&
                pChars[pChars.count - 1 - suffixLen] == oChars[oChars.count - 1 - suffixLen] {
            suffixLen += 1
        }
        let head = String(pChars[0..<prefixLen])
        let mid = String(pChars[prefixLen..<(pChars.count - suffixLen)])
        let tail = String(pChars[(pChars.count - suffixLen)..<pChars.count])
        return Text(head) + Text(mid).bold().foregroundColor(highlightColor) + Text(tail)
    }

    private func leftPaneBackground(for kind: DocumentDiffPairedKind) -> Color {
        switch kind {
        case .unchanged: return .clear
        case .modified: return Color.orange.opacity(0.13)
        case .leftOnly: return Color.red.opacity(0.16)
        case .rightOnly: return Color.primary.opacity(0.03)
        }
    }

    private func rightPaneBackground(for kind: DocumentDiffPairedKind) -> Color {
        switch kind {
        case .unchanged: return .clear
        case .modified: return Color.orange.opacity(0.13)
        case .leftOnly: return Color.primary.opacity(0.03)
        case .rightOnly: return Color.green.opacity(0.16)
        }
    }

    private func prefixSymbol(for kind: DocumentDiffLineKind) -> String {
        switch kind {
        case .added: return "+"
        case .removed: return "-"
        case .unchanged: return " "
        }
    }

    private func prefixColor(for kind: DocumentDiffLineKind) -> Color {
        switch kind {
        case .added: return .green
        case .removed: return .red
        case .unchanged: return .secondary
        }
    }

    private func rowBackground(for kind: DocumentDiffLineKind) -> Color {
        switch kind {
        case .added: return Color.green.opacity(0.12)
        case .removed: return Color.red.opacity(0.12)
        case .unchanged: return Color.clear
        }
    }

    private func pickFile(near url: URL) -> URL? {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.directoryURL = url.deletingLastPathComponent()
        return panel.runModal() == .OK ? panel.url : nil
    }

    private func loadAndCompareBoth() async {
        isLoading = true
        let lURL = leftURL
        let rURL = rightURL
        let ignoreWS = ignoreWhitespace
        let computed = try? await DocumentDiffService.compare(
            leftURL: lURL,
            rightURL: rURL,
            ignoreWhitespace: ignoreWS
        )
        if let computed {
            leftLines = computed.leftLines
            rightLines = computed.rightLines
            result = computed
            isLeftDirty = false
            isRightDirty = false
            focusedDiffIndex = 0
        }
        isLoading = false
    }

    private func recomputeInMemory() {
        result = DocumentDiffService.buildResult(
            leftLines: leftLines,
            rightLines: rightLines,
            leftTitle: leftURL.lastPathComponent,
            rightTitle: rightURL.lastPathComponent,
            ignoreWhitespace: ignoreWhitespace
        )
    }

    private func swapFiles() {
        let tmpURL = leftURL
        leftURL = rightURL
        rightURL = tmpURL
        let tmpLines = leftLines
        leftLines = rightLines
        rightLines = tmpLines
        let tmpDirty = isLeftDirty
        isLeftDirty = isRightDirty
        isRightDirty = tmpDirty
        recomputeInMemory()
    }

    private func jumpToDiff(delta: Int) {
        let ids = changeRowIDs
        guard !ids.isEmpty else { return }
        let next = (focusedDiffIndex + delta + ids.count) % ids.count
        focusedDiffIndex = next
        scrollTargetRowID = ids[next]
    }

    private func copyRow(_ row: DocumentDiffPairedRow, leftToRight: Bool) {
        if leftToRight {
            if let rLine = row.rightLineNumber, rLine - 1 < rightLines.count {
                if row.leftLineNumber != nil {
                    rightLines[rLine - 1] = row.leftText
                } else {
                    rightLines.remove(at: rLine - 1)
                }
            } else if row.leftLineNumber != nil {
                let insertIdx = min(rightLines.count, max(0, (row.leftLineNumber ?? 1) - 1))
                rightLines.insert(row.leftText, at: insertIdx)
            }
            isRightDirty = true
        } else {
            if let lLine = row.leftLineNumber, lLine - 1 < leftLines.count {
                if row.rightLineNumber != nil {
                    leftLines[lLine - 1] = row.rightText
                } else {
                    leftLines.remove(at: lLine - 1)
                }
            } else if row.rightLineNumber != nil {
                let insertIdx = min(leftLines.count, max(0, (row.rightLineNumber ?? 1) - 1))
                leftLines.insert(row.rightText, at: insertIdx)
            }
            isLeftDirty = true
        }
        recomputeInMemory()
    }

    private func saveFile(isLeft: Bool, saveAs: Bool) {
        let sourceURL = isLeft ? leftURL : rightURL
        let linesToWrite = isLeft ? leftLines : rightLines
        let content = linesToWrite.joined(separator: "\n")

        var destination = sourceURL
        if saveAs {
            let panel = NSSavePanel()
            panel.directoryURL = sourceURL.deletingLastPathComponent()
            panel.nameFieldStringValue = sourceURL.lastPathComponent
            guard panel.runModal() == .OK, let chosen = panel.url else { return }
            destination = chosen
        }

        do {
            try Data(content.utf8).write(to: destination, options: .atomic)
            if isLeft {
                leftURL = destination
                isLeftDirty = false
            } else {
                rightURL = destination
                isRightDirty = false
            }
            statusBanner = loc.text(
                es: "Guardado: \(destination.lastPathComponent)",
                en: "Saved: \(destination.lastPathComponent)"
            )
            recomputeInMemory()
        } catch {
            statusBanner = error.localizedDescription
        }
    }
}
