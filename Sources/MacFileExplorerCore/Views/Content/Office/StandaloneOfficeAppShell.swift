import AppKit
import Foundation
import Observation
import SwiftUI
import UniformTypeIdentifiers

// MARK: - Sesión Multi-Documento de App Independiente (MacDocs / MacSheets / MacSlides)

public struct StandaloneDriveUploadBannerState: Equatable, Sendable {
    public let message: String
    public let isTerminal: Bool
    public let isCompleted: Bool
    public let isFailed: Bool
}

@MainActor
@Observable
public final class StandaloneOfficeAppSession {
    public let kind: StandaloneOfficeAppKind
    public var openDocumentURLs: [URL] = []
    public var activeDocumentURL: URL? = nil
    public var statusBannerMessage: String? = nil
    public var driveUploadBanner: StandaloneDriveUploadBannerState? = nil

    private var untitledCounter: Int = 1
    private var isDriveStatusObserverInstalled = false

    public init(kind: StandaloneOfficeAppKind) {
        self.kind = kind
        // Asegura que los previews en las apps independientes usen estilo Google Drive por defecto
        if OfficePreferences.shared.ribbonVisualStyle != .googleDrive {
            OfficePreferences.shared.ribbonVisualStyle = .googleDrive
        }
        installDriveStatusObserver()
    }

    private func installDriveStatusObserver() {
        guard !isDriveStatusObserverInstalled else { return }
        isDriveStatusObserverInstalled = true
        DistributedNotificationCenter.default().addObserver(
            forName: .externalSendToDriveStatus,
            object: nil,
            queue: .main
        ) { [weak self] note in
            let cleared = (note.userInfo?["cleared"] as? String) == "1"
            let message = (note.userInfo?["message"] as? String) ?? ""
            let isTerminal = (note.userInfo?["isTerminal"] as? String) == "1"
            let isCompleted = (note.userInfo?["isCompleted"] as? String) == "1"
            let isFailed = (note.userInfo?["isFailed"] as? String) == "1"
            Task { @MainActor [weak self] in
                guard let self else { return }
                if cleared {
                    self.driveUploadBanner = nil
                } else if !message.isEmpty {
                    self.driveUploadBanner = StandaloneDriveUploadBannerState(
                        message: message,
                        isTerminal: isTerminal,
                        isCompleted: isCompleted,
                        isFailed: isFailed
                    )
                }
            }
        }
    }

    public func openFiles(_ urls: [URL]) {
        let valid = urls.compactMap { rawURL -> URL? in
            guard rawURL.isFileURL else { return nil }
            let url = rawURL.standardizedFileURL
            let ext = url.pathExtension.lowercased()
            guard kind.supportedExtensions.contains(ext) || OfficePreviewSupport.isEditableOrPreviewable(ext: ext) else {
                return nil
            }
            return url
        }
        for url in valid {
            if !openDocumentURLs.contains(where: { $0.standardizedFileURL == url }) {
                openDocumentURLs.append(url)
            }
            activeDocumentURL = url
        }
    }

    public func ensureAtLeastOneDocument() {
        if activeDocumentURL == nil || openDocumentURLs.isEmpty {
            createNewBlankDocument()
        }
    }

    public func createNewBlankDocument() {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("\(kind.appName)_Drafts", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)

        let numSuffix = untitledCounter > 1 ? " \(untitledCounter)" : ""
        untitledCounter += 1
        let baseName = kind.untitledDefaultFileName.replacingOccurrences(
            of: ".\(kind.defaultNewFileExtension)",
            with: "\(numSuffix).\(kind.defaultNewFileExtension)"
        )
        let targetURL = dir.appendingPathComponent(baseName)

        do {
            switch kind {
            case .macDocs:
                let attr = NSAttributedString(
                    string: "",
                    attributes: [.font: PreviewFontResolver.resolveNSFont(familyName: "Calibri", size: 12)]
                )
                let data = try attr.data(
                    from: NSRange(location: 0, length: attr.length),
                    documentAttributes: [.documentType: NSAttributedString.DocumentType.officeOpenXML]
                )
                try data.write(to: targetURL, options: .atomic)

            case .macSheets:
                let table = SpreadsheetTableData(
                    sheetName: "Sheet1",
                    rows: Array(repeating: Array(repeating: "", count: 8), count: 20)
                )
                let wb = XLSXWorkbookModel(
                    sourceURL: targetURL,
                    sheets: [
                        XLSXSheetModel(
                            id: "xl/worksheets/sheet1.xml",
                            name: "Sheet1",
                            archivePath: "xl/worksheets/sheet1.xml",
                            table: table,
                            isModified: true
                        )
                    ]
                )
                try XLSXDocumentEngine.createNew(workbook: wb, to: targetURL)

            case .macSlides:
                let loc = LocalizationManager.shared
                let titleBox = PPTXTextBox(
                    id: "ppt/slides/slide1.xml-sp-0",
                    shapeIndex: 0,
                    isTitle: true,
                    normRect: CGRect(x: 0.08, y: 0.30, width: 0.84, height: 0.20),
                    text: loc.text(es: "Hacé clic para agregar título", en: "Click to add title"),
                    fontFamily: "Aptos",
                    fontSizePt: 34,
                    isBold: true,
                    alignment: .center
                )
                let subBox = PPTXTextBox(
                    id: "ppt/slides/slide1.xml-sp-1",
                    shapeIndex: 1,
                    isTitle: false,
                    normRect: CGRect(x: 0.14, y: 0.54, width: 0.72, height: 0.14),
                    text: loc.text(es: "Subtítulo de la presentación", en: "Presentation subtitle"),
                    fontFamily: "Aptos",
                    fontSizePt: 18,
                    isBold: false,
                    alignment: .center
                )
                let slide = PPTXSlideModel(
                    id: "ppt/slides/slide1.xml",
                    archivePath: "ppt/slides/slide1.xml",
                    textBoxes: [titleBox, subBox],
                    isModified: true
                )
                let pres = PPTXPresentationModel(sourceURL: targetURL, slides: [slide])
                try PPTXDocumentEngine.save(presentation: pres, to: targetURL)
            }
            openDocumentURLs.append(targetURL)
            activeDocumentURL = targetURL
        } catch {
            statusBannerMessage = error.localizedDescription
        }
    }

    public func presentOpenPanel() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = true
        panel.allowedContentTypes = kind.supportedExtensions.compactMap { UTType(filenameExtension: $0) }
        if panel.runModal() == .OK {
            openFiles(panel.urls)
        }
    }

    public func closeDocument(_ url: URL) {
        openDocumentURLs.removeAll { $0 == url }
        if activeDocumentURL == url {
            activeDocumentURL = openDocumentURLs.last
        }
        ensureAtLeastOneDocument()
    }

    public func openActiveInGoogleDrive() {
        guard let url = activeDocumentURL else { return }
        let loc = LocalizationManager.shared
        driveUploadBanner = StandaloneDriveUploadBannerState(
            message: loc.text(
                es: "Subiendo «\(url.lastPathComponent)» a Google Drive…",
                en: "Uploading \"\(url.lastPathComponent)\" to Google Drive…"
            ),
            isTerminal: false,
            isCompleted: false,
            isFailed: false
        )
        GoogleDriveUploadService.shared.sendFileToDriveAndOpen(url)
    }
}

private enum OfficePreviewSupportBridge {
    static func isSupported(_ ext: String) -> Bool {
        StandaloneOfficeAppKind.kind(forExtension: ext) != nil
    }
}

private extension OfficePreviewSupport {
    static func isEditableOrPreviewable(ext: String) -> Bool {
        OfficePreviewSupportBridge.isSupported(ext)
    }
}

// MARK: - AppDelegate Compartido de MacDocs / MacSheets / MacSlides

@MainActor
public final class StandaloneOfficeAppDelegate: NSObject, NSApplicationDelegate {
    public static var sharedKind: StandaloneOfficeAppKind = .macDocs
    public static weak var activeSession: StandaloneOfficeAppSession?

    public func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        NSApp.applicationIconImage = FileIconProvider.shared.renderGoogleWorkspaceIcon(
            kind: Self.sharedKind.googleWorkspaceIconKind,
            size: 512
        )

        let cliURLs = CommandLine.arguments.dropFirst().compactMap { arg -> URL? in
            guard !arg.hasPrefix("-") else { return nil }
            let url = URL(fileURLWithPath: arg)
            return FileManager.default.fileExists(atPath: url.path(percentEncoded: false)) ? url : nil
        }
        if !cliURLs.isEmpty {
            Self.activeSession?.openFiles(cliURLs)
        } else {
            // Espera un instante para permitir que macOS entregue el evento `application(_:open:)` en arranque en frío
            // antes de crear un documento en blanco, evitando pestañas o ventanas duplicadas.
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(160))
                if Self.activeSession?.openDocumentURLs.isEmpty == true {
                    Self.activeSession?.ensureAtLeastOneDocument()
                }
            }
        }

        Task { @MainActor in
            NSApp.activate(ignoringOtherApps: true)
            NSApp.windows.first?.makeKeyAndOrderFront(nil)
        }
    }

    public func application(_ application: NSApplication, open urls: [URL]) {
        Self.activeSession?.openFiles(urls)
        NSApp.activate(ignoringOtherApps: true)
    }

    public func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag {
            Self.activeSession?.ensureAtLeastOneDocument()
        }
        NSApp.activate(ignoringOtherApps: true)
        return true
    }
}

// MARK: - Ventana Principal de MacDocs / MacSheets / MacSlides

public struct StandaloneOfficeRootView: View {
    @Bindable public var session: StandaloneOfficeAppSession
    @Bindable private var loc = LocalizationManager.shared
    @Bindable private var uploadService = GoogleDriveUploadService.shared

    public init(session: StandaloneOfficeAppSession) {
        self.session = session
    }

    public var body: some View {
        VStack(spacing: 0) {
            GoogleWorkspaceMenuBar(
                kind: session.kind,
                fileURL: session.activeDocumentURL,
                showAppTitleAndHeader: true,
                showOpenInAppButton: false,
                onOpenInDrive: { session.openActiveInGoogleDrive() },
                onOpenInStandaloneApp: nil,
                onNewDocument: { session.createNewBlankDocument() },
                onOpenDocument: { session.presentOpenPanel() }
            )

            if session.openDocumentURLs.count > 1 {
                documentTabsBar
            }

            if let url = session.activeDocumentURL {
                editorContent(for: url)
                    .id(url)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ProgressView()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .background(Color.white)
        .environment(\.colorScheme, .light)
        .onAppear {
            session.ensureAtLeastOneDocument()
        }
        .onDrop(of: [.fileURL], isTargeted: nil) { providers in
            for provider in providers {
                _ = provider.loadObject(ofClass: URL.self) { url, _ in
                    guard let url else { return }
                    Task { @MainActor in
                        session.openFiles([url])
                    }
                }
            }
            return true
        }
        .onReceive(NotificationCenter.default.publisher(for: .standaloneOfficeAction)) { note in
            guard let raw = note.object as? String,
                  let action = StandaloneOfficeMenuAction(rawValue: raw) else { return }
            switch action {
            case .newDocument:
                session.createNewBlankDocument()
            case .openDocument:
                session.presentOpenPanel()
            case .openInDrive:
                session.openActiveInGoogleDrive()
            default:
                break
            }
        }
    }

    private var documentTabsBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 4) {
                ForEach(session.openDocumentURLs, id: \.self) { url in
                    let isActive = (url == session.activeDocumentURL)
                    HStack(spacing: 6) {
                        Button {
                            session.activeDocumentURL = url
                        } label: {
                            Text(url.lastPathComponent)
                                .font(.system(size: 11.5, weight: isActive ? .semibold : .regular))
                                .foregroundStyle(isActive ? Color(white: 0.12) : Color(white: 0.40))
                                .lineLimit(1)
                        }
                        .buttonStyle(.plain)

                        Button {
                            session.closeDocument(url)
                        } label: {
                            Image(systemName: "xmark")
                                .font(.system(size: 9, weight: .semibold))
                                .foregroundStyle(Color(white: 0.45))
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(isActive ? Color.white : Color(white: 0.94), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .strokeBorder(Color(white: isActive ? 0.78 : 0.88), lineWidth: 0.75)
                    )
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
        }
        .background(Color(white: 0.96))
        .overlay(alignment: .bottom) {
            Rectangle().fill(Color(white: 0.86)).frame(height: 0.75)
        }
    }

    @ViewBuilder
    private func editorContent(for url: URL) -> some View {
        let ext = url.pathExtension.lowercased()
        switch session.kind {
        case .macDocs:
            OfficeWordPreviewView(fileURL: url)
        case .macSheets:
            if ext == "csv" || ext == "tsv" {
                CSVSpreadsheetPreviewView(fileURL: url)
            } else {
                OfficeExcelPreviewView(fileURL: url)
            }
        case .macSlides:
            OfficePowerPointPreviewView(fileURL: url)
        }
    }
}

// MARK: - Barra de Menú Nativa Independiente de macOS para MacDocs / MacSheets / MacSlides

public struct StandaloneOfficeCommands: Commands {
    public let session: StandaloneOfficeAppSession
    private var loc: LocalizationManager { LocalizationManager.shared }

    public init(session: StandaloneOfficeAppSession) {
        self.session = session
    }

    private func send(_ action: StandaloneOfficeMenuAction) {
        NotificationCenter.default.post(name: .standaloneOfficeAction, object: action.rawValue)
    }

    public var body: some Commands {
        CommandGroup(replacing: .newItem) {
            Button(loc.text(es: "Nuevo", en: "New")) {
                session.createNewBlankDocument()
            }
            .keyboardShortcut("n", modifiers: .command)

            Button(loc.text(es: "Abrir…", en: "Open…")) {
                session.presentOpenPanel()
            }
            .keyboardShortcut("o", modifiers: .command)

            Divider()

            Button(session.kind.openInDriveTitle) {
                session.openActiveInGoogleDrive()
            }
            .keyboardShortcut("g", modifiers: [.command, .shift])

            Divider()

            Button(loc.text(es: "Guardar", en: "Save")) {
                send(.save)
            }
            .keyboardShortcut("s", modifiers: .command)

            Button(loc.text(es: "Hacer una copia / Guardar como…", en: "Make a copy / Save As…")) {
                send(.saveAs)
            }
            .keyboardShortcut("s", modifiers: [.command, .shift])

            Divider()

            Button(loc.text(es: "Imprimir…", en: "Print…")) {
                send(.printDoc)
            }
            .keyboardShortcut("p", modifiers: .command)
        }

        CommandGroup(replacing: .undoRedo) {
            Button(loc.text(es: "Deshacer", en: "Undo")) {
                send(.undo)
            }
            .keyboardShortcut("z", modifiers: .command)

            Button(loc.text(es: "Rehacer", en: "Redo")) {
                send(.redo)
            }
            .keyboardShortcut("z", modifiers: [.command, .shift])

            Divider()

            Button(loc.text(es: "Buscar y reemplazar…", en: "Find and replace…")) {
                send(.find)
            }
            .keyboardShortcut("f", modifiers: .command)
        }

        // Reemplaza la sección estándar de View sin crear un menú "View" duplicado
        CommandGroup(replacing: .toolbar) {
            Button(loc.text(es: "Acercar", en: "Zoom in")) {
                send(.zoomIn)
            }
            .keyboardShortcut("=", modifiers: .command)

            Button(loc.text(es: "Alejar", en: "Zoom out")) {
                send(.zoomOut)
            }
            .keyboardShortcut("-", modifiers: .command)

            Button(loc.text(es: "Zoom 100%", en: "100% Zoom")) {
                send(.zoomReset)
            }
            .keyboardShortcut("0", modifiers: .command)

            if session.kind == .macDocs {
                Divider()
                Button(loc.text(es: "Mostrar / ocultar reglas", en: "Show / hide rulers")) {
                    OfficePreferences.shared.wordShowRuler.toggle()
                }
            }

            Divider()

            Button(loc.text(es: "Estilo Google Workspace", en: "Google Workspace Style")) {
                OfficePreferences.shared.ribbonVisualStyle = .googleDrive
            }
            Button(loc.text(es: "Estilo Microsoft Office", en: "Microsoft Office Style")) {
                OfficePreferences.shared.ribbonVisualStyle = .microsoftOffice
            }
        }

        CommandMenu(loc.text(es: "Insertar", en: "Insert")) {
            switch session.kind {
            case .macSheets:
                Button(loc.text(es: "Insertar fila", en: "Insert row")) { send(.insertRowOrSlide) }
                Button(loc.text(es: "Insertar columna", en: "Insert column")) { send(.insertColumn) }
                Divider()
                Button(loc.text(es: "Gráfico…", en: "Chart…")) { send(.insertChart) }
                Button(loc.text(es: "Enlace…", en: "Link…")) { send(.insertLink) }
                Button(loc.text(es: "Nota en celda…", en: "Comment / Note…")) { send(.insertCommentOrNote) }
            case .macDocs:
                Button(loc.text(es: "Imagen…", en: "Image…")) { send(.insertImage) }
                Button(loc.text(es: "Enlace…", en: "Link…")) { send(.insertLink) }
                Button(loc.text(es: "Nota / Comentario…", en: "Comment…")) { send(.insertCommentOrNote) }
            case .macSlides:
                Button(loc.text(es: "Nueva diapositiva", en: "New slide")) { send(.insertRowOrSlide) }
                Button(loc.text(es: "Imagen…", en: "Image…")) { send(.insertImage) }
                Button(loc.text(es: "Enlace…", en: "Link…")) { send(.insertLink) }
            }
        }

        CommandMenu(loc.text(es: "Formato", en: "Format")) {
            Button(loc.text(es: "Negrita", en: "Bold")) { send(.toggleBold) }
                .keyboardShortcut("b", modifiers: .command)
            Button(loc.text(es: "Cursiva", en: "Italic")) { send(.toggleItalic) }
                .keyboardShortcut("i", modifiers: .command)
            Button(loc.text(es: "Subrayado", en: "Underline")) { send(.toggleUnderline) }
                .keyboardShortcut("u", modifiers: .command)
            Button(loc.text(es: "Tachado", en: "Strikethrough")) { send(.toggleStrikethrough) }
            Divider()
            Button(loc.text(es: "Borrar formato", en: "Clear formatting")) { send(.clearFormatting) }
        }

        if session.kind == .macSheets {
            CommandMenu(loc.text(es: "Datos", en: "Data")) {
                Button(loc.text(es: "Ordenar A → Z", en: "Sort sheet A → Z")) { send(.sortAscending) }
                Button(loc.text(es: "Ordenar Z → A", en: "Sort sheet Z → A")) { send(.sortDescending) }
                Divider()
                Button(loc.text(es: "Crear / quitar filtro", en: "Create / remove filter")) { send(.toggleFilter) }
                Button(loc.text(es: "Inmovilizar fila superior", en: "Freeze top row")) { send(.freezeRow) }
            }
        } else if session.kind == .macSlides {
            CommandMenu(loc.text(es: "Diapositiva", en: "Slide")) {
                Button(loc.text(es: "Nueva diapositiva", en: "New slide")) { send(.insertRowOrSlide) }
            }
        }

        CommandMenu(loc.text(es: "Herramientas", en: "Tools")) {
            Button(loc.text(es: "Buscar y reemplazar…", en: "Find and replace…")) { send(.find) }
            Button(loc.text(es: "Estadísticas del documento", en: "Document statistics")) { send(.showStats) }
        }

        CommandGroup(replacing: .help) {
            Button(loc.text(es: "Acerca de \(session.kind.appName)", en: "About \(session.kind.appName)")) {
                NSApp.orderFrontStandardAboutPanel(nil)
            }
        }
    }
}
