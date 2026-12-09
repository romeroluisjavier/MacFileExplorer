import AppKit
import Foundation
import SwiftUI

/// Barra de menú superior estilo Google Workspace (`File  Edit  View  Insert  Format  [Data/Slide/Arrange]  Tools  Help`)
/// inspirada en Google Docs / Google Sheets / Google Slides, compartida entre las apps independientes y los previews en modo Google Drive.
public struct GoogleWorkspaceMenuBar: View {
    public let kind: StandaloneOfficeAppKind
    public let fileURL: URL?
    public let showAppTitleAndHeader: Bool
    public let showOpenInAppButton: Bool
    public let onOpenInDrive: () -> Void
    public let onOpenInStandaloneApp: (() -> Void)?
    public let onNewDocument: (() -> Void)?
    public let onOpenDocument: (() -> Void)?

    @Bindable private var loc = LocalizationManager.shared
    @ViewState private var showAboutPopover: Bool = false

    public static var isInsideStandaloneApp: Bool {
        let bundleID = Bundle.main.bundleIdentifier ?? ""
        return StandaloneOfficeAppKind.allCases.contains { $0.bundleIdentifier == bundleID }
    }

    public init(
        kind: StandaloneOfficeAppKind,
        fileURL: URL?,
        showAppTitleAndHeader: Bool = true,
        showOpenInAppButton: Bool = false,
        onOpenInDrive: @escaping () -> Void,
        onOpenInStandaloneApp: (() -> Void)? = nil,
        onNewDocument: (() -> Void)? = nil,
        onOpenDocument: (() -> Void)? = nil
    ) {
        self.kind = kind
        self.fileURL = fileURL
        self.showAppTitleAndHeader = showAppTitleAndHeader
        self.showOpenInAppButton = showOpenInAppButton
        self.onOpenInDrive = onOpenInDrive
        self.onOpenInStandaloneApp = onOpenInStandaloneApp
        self.onNewDocument = onNewDocument
        self.onOpenDocument = onOpenDocument
    }

    private var brandAccent: Color {
        switch kind {
        case .macDocs: return Color(red: 0.102, green: 0.451, blue: 0.910)
        case .macSheets: return Color(red: 0.059, green: 0.569, blue: 0.318)
        case .macSlides: return Color(red: 0.890, green: 0.455, blue: 0.000)
        }
    }

    private var displayTitle: String {
        guard let fileURL else { return kind.untitledDefaultFileName }
        let base = fileURL.deletingPathExtension().lastPathComponent
        return base.isEmpty ? fileURL.lastPathComponent : base
    }

    private var formatBadgeText: String? {
        guard let ext = fileURL?.pathExtension.trimmingCharacters(in: .whitespacesAndNewlines),
              !ext.isEmpty else { return nil }
        return ext.uppercased()
    }

    public var body: some View {
        HStack(spacing: 10) {
            if showAppTitleAndHeader {
                Image(nsImage: FileIconProvider.shared.renderGoogleWorkspaceIcon(kind: kind.googleWorkspaceIconKind, size: 32))
                    .resizable()
                    .interpolation(.high)
                    .frame(width: 28, height: 28)
            }

            VStack(alignment: .leading, spacing: showAppTitleAndHeader ? 2 : 0) {
                if showAppTitleAndHeader {
                    HStack(spacing: 7) {
                        Text(displayTitle)
                            .font(.system(size: 15, weight: .regular))
                            .foregroundStyle(Color(red: 0.12, green: 0.12, blue: 0.13))
                            .lineLimit(1)

                        if let badge = formatBadgeText {
                            Text(badge)
                                .font(.system(size: 9.5, weight: .bold))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 5.5)
                                .padding(.vertical, 1.5)
                                .background(brandAccent, in: RoundedRectangle(cornerRadius: 4, style: .continuous))
                        }
                    }
                }

                // En las apps independientes (MacDocs/MacSheets/MacSlides) los menús viven en la barra nativa superior de macOS,
                // así que NO duplicamos la tira de menús dentro de la ventana. En Quick Look sí se muestra.
                if !Self.isInsideStandaloneApp {
                    // Tira de menús Google Workspace (`File  Edit  View  Insert  Format  [Data/Slide/Arrange]  Tools  Help`)
                    HStack(spacing: 2) {
                    googleMenu(loc.text(es: "Archivo", en: "File")) {
                        if let onNewDocument {
                            Button { onNewDocument() } label: {
                                Label(loc.text(es: "Nuevo", en: "New"), systemImage: "doc.badge.plus")
                            }
                        }
                        if let onOpenDocument {
                            Button { onOpenDocument() } label: {
                                Label(loc.text(es: "Abrir…", en: "Open…"), systemImage: "folder")
                            }
                        }
                        if onNewDocument != nil || onOpenDocument != nil { Divider() }
                        Button { post(.save) } label: {
                            Label(loc.text(es: "Guardar (⌘S)", en: "Save (⌘S)"), systemImage: "square.and.arrow.down")
                        }
                        Button { post(.saveAs) } label: {
                            Label(loc.text(es: "Guardar copia… (⇧⌘S)", en: "Make a copy… (⇧⌘S)"), systemImage: "doc.on.doc")
                        }
                        Divider()
                        Button { onOpenInDrive() } label: {
                            Label(kind.openInDriveTitle, systemImage: "externaldrive.badge.icloud")
                        }
                        if showOpenInAppButton, let onOpenInStandaloneApp {
                            Button { onOpenInStandaloneApp() } label: {
                                Label(kind.openInAppTitle, systemImage: "macwindow.badge.plus")
                            }
                        }
                        Divider()
                        Button { post(.printDoc) } label: {
                            Label(loc.text(es: "Imprimir (⌘P)", en: "Print (⌘P)"), systemImage: "printer")
                        }
                    }

                    googleMenu(loc.text(es: "Editar", en: "Edit")) {
                        Button { post(.undo) } label: {
                            Label(loc.text(es: "Deshacer (⌘Z)", en: "Undo (⌘Z)"), systemImage: "arrow.uturn.backward")
                        }
                        Button { post(.redo) } label: {
                            Label(loc.text(es: "Rehacer (⇧⌘Z)", en: "Redo (⇧⌘Z)"), systemImage: "arrow.uturn.forward")
                        }
                        Divider()
                        Button { post(.find) } label: {
                            Label(loc.text(es: "Buscar y reemplazar (⌘F)", en: "Find and replace (⌘F)"), systemImage: "magnifyingglass")
                        }
                    }

                    googleMenu(loc.text(es: "Ver", en: "View")) {
                        Button { post(.zoomIn) } label: {
                            Label(loc.text(es: "Acercar (⌘+)", en: "Zoom in (⌘+)"), systemImage: "plus.magnifyingglass")
                        }
                        Button { post(.zoomOut) } label: {
                            Label(loc.text(es: "Alejar (⌘-)", en: "Zoom out (⌘-)"), systemImage: "minus.magnifyingglass")
                        }
                        Button { post(.zoomReset) } label: {
                            Label(loc.text(es: "Zoom 100% (⌘0)", en: "100% Zoom (⌘0)"), systemImage: "arrow.up.left.and.arrow.down.right")
                        }
                        if kind == .macDocs {
                            Divider()
                            Button {
                                OfficePreferences.shared.wordShowRuler.toggle()
                            } label: {
                                Label(
                                    OfficePreferences.shared.wordShowRuler
                                        ? loc.text(es: "Ocultar reglas", en: "Hide rulers")
                                        : loc.text(es: "Mostrar reglas", en: "Show rulers"),
                                    systemImage: "ruler"
                                )
                            }
                        }
                    }

                    googleMenu(loc.text(es: "Insertar", en: "Insert")) {
                        switch kind {
                        case .macDocs:
                            Text(loc.text(es: "Usá la barra o el menú Herramientas para insertar imágenes, enlaces, tablas, encabezados, marcas de agua y notas.", en: "Use the toolbar or Tools menu to insert images, links, headers/footers, watermarks, and footnotes."))
                        case .macSheets:
                            Text(loc.text(es: "Usá la barra de Google Sheets para insertar gráficos, enlaces, notas en celdas y nuevas hojas.", en: "Use the Google Sheets toolbar to insert charts, links, cell notes, and new sheets."))
                        case .macSlides:
                            Text(loc.text(es: "Usá la barra de Google Slides para insertar cuadros de texto, formas, tablas, imágenes y diapositivas.", en: "Use the Google Slides toolbar to insert text boxes, shapes, tables, images, and new slides."))
                        }
                    }

                    googleMenu(loc.text(es: "Formato", en: "Format")) {
                        Button {
                            OfficePreferences.shared.ribbonVisualStyle = .googleDrive
                        } label: {
                            Label(loc.text(es: "Estilo Google Drive", en: "Google Drive Style"), systemImage: "checkmark.circle")
                        }
                        Button {
                            OfficePreferences.shared.ribbonVisualStyle = .microsoftOffice
                        } label: {
                            Label(loc.text(es: "Estilo Microsoft Office", en: "Microsoft Office Style"), systemImage: "square.grid.2x2")
                        }
                    }

                    if kind == .macSheets {
                        googleMenu(loc.text(es: "Datos", en: "Data")) {
                            Text(loc.text(es: "Ordenamiento, autofiltro por valores únicos, texto en columnas, duplicados y estadísticas en la barra inferior.", en: "Sorting, unique-value auto-filter, split text to columns, duplicate highlight, and column stats are active in the toolbar."))
                        }
                    } else if kind == .macSlides {
                        googleMenu(loc.text(es: "Diapositiva", en: "Slide")) {
                            Text(loc.text(es: "Diseños de diapositiva, fondos degradados, transiciones, omitir diapositiva y secciones disponibles en la barra.", en: "Slide layouts, gradient backgrounds, transitions, skip slide, and section headers are active in the toolbar."))
                        }
                        googleMenu(loc.text(es: "Organizar", en: "Arrange")) {
                            Text(loc.text(es: "Orden Z, alineación, rotación y guías de ajuste disponibles en la barra de diapositivas.", en: "Z-order, object alignment, rotation, and snap guides are active in the slides toolbar."))
                        }
                    }

                    googleMenu(loc.text(es: "Herramientas", en: "Tools")) {
                        Button { onOpenInDrive() } label: {
                            Label(kind.openInDriveTitle, systemImage: "externaldrive.badge.icloud")
                        }
                        if let fileURL {
                            Button {
                                NSWorkspace.shared.activateFileViewerSelecting([fileURL])
                            } label: {
                                Label(loc.text(es: "Mostrar archivo en Finder", en: "Reveal File in Finder"), systemImage: "finder")
                            }
                        }
                    }

                    googleMenu(loc.text(es: "Ayuda", en: "Help")) {
                        Button {
                            showAboutPopover = true
                        } label: {
                            Label(loc.text(es: "Acerca de \(kind.appName)", en: "About \(kind.appName)"), systemImage: "info.circle")
                        }
                    }
                    .popover(isPresented: $showAboutPopover, arrowEdge: .bottom) {
                        VStack(alignment: .leading, spacing: 8) {
                            HStack(spacing: 10) {
                                Image(nsImage: FileIconProvider.shared.renderGoogleWorkspaceIcon(kind: kind.googleWorkspaceIconKind, size: 36))
                                    .resizable()
                                    .frame(width: 36, height: 36)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(kind.appName)
                                        .font(.system(size: 14, weight: .bold))
                                    Text(loc.text(
                                        es: "Parte de MacFileExplorer Suite • Formatos: .\(kind.supportedExtensions.joined(separator: ", ."))",
                                        en: "Part of MacFileExplorer Suite • Formats: .\(kind.supportedExtensions.joined(separator: ", ."))"
                                    ))
                                    .font(.system(size: 11))
                                    .foregroundStyle(.secondary)
                                }
                            }
                        }
                        .padding(14)
                        .frame(width: 310)
                        .environment(\.colorScheme, .light)
                    }
                    }
                }
            }

            Spacer(minLength: 8)

            if Self.isInsideStandaloneApp {
                Button {
                    post(.save)
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "square.and.arrow.down")
                            .font(.system(size: 11, weight: .semibold))
                        Text(loc.text(es: "Guardar", en: "Save"))
                            .font(.system(size: 11.5, weight: .medium))
                    }
                    .foregroundStyle(Color(red: 0.14, green: 0.16, blue: 0.20))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(Color(red: 0.94, green: 0.955, blue: 0.985), in: Capsule())
                }
                .buttonStyle(.plain)
                .help(loc.text(es: "Guardar (⌘S)", en: "Save (⌘S)"))

                Button {
                    post(.saveAs)
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "doc.on.doc")
                            .font(.system(size: 11, weight: .medium))
                        Text(loc.text(es: "Guardar como…", en: "Save As…"))
                            .font(.system(size: 11.5, weight: .medium))
                    }
                    .foregroundStyle(Color(red: 0.24, green: 0.26, blue: 0.30))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(Color(white: 0.95), in: Capsule())
                }
                .buttonStyle(.plain)
                .help(loc.text(es: "Hacer una copia / Guardar como… (⇧⌘S)", en: "Make a copy / Save As… (⇧⌘S)"))
            }

            if showOpenInAppButton, let onOpenInStandaloneApp {
                Button {
                    onOpenInStandaloneApp()
                } label: {
                    HStack(spacing: 5) {
                        Image(nsImage: FileIconProvider.shared.renderGoogleWorkspaceIcon(kind: kind.googleWorkspaceIconKind, size: 15))
                            .resizable()
                            .frame(width: 15, height: 15)
                        Text(kind.openInAppTitle)
                            .font(.system(size: 11.5, weight: .semibold))
                    }
                    .foregroundStyle(Color(red: 0.12, green: 0.14, blue: 0.18))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(Color(red: 0.945, green: 0.961, blue: 0.988), in: Capsule())
                    .overlay(Capsule().strokeBorder(brandAccent.opacity(0.30), lineWidth: 0.8))
                }
                .buttonStyle(.plain)
            }

            // En Quick Look ya existe el botón oficial de Google Drive en la barra superior;
            // en las apps independientes mostramos un único botón consistente con el ícono oficial de Google Drive.
            if Self.isInsideStandaloneApp {
                Button {
                    onOpenInDrive()
                } label: {
                    HStack(spacing: 6) {
                        GoogleServiceIconView(service: .drive, size: 14)
                        Text(loc.text(es: "Abrir en Drive", en: "Open in Drive"))
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundStyle(Color(red: 0.12, green: 0.14, blue: 0.18))
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 5.5)
                    .background(Color(red: 0.929, green: 0.949, blue: 0.980), in: Capsule())
                    .overlay(Capsule().strokeBorder(Color(red: 0.80, green: 0.85, blue: 0.92), lineWidth: 0.85))
                }
                .buttonStyle(.plain)
                .help(loc.text(
                    es: "Copia el archivo a tu carpeta configurada de Google Drive y lo abre directamente",
                    en: "Copies the file to your configured Google Drive folder and opens it directly"
                ))
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, showAppTitleAndHeader ? 7 : 4)
        .background(Color.white)
        .overlay(alignment: .bottom) {
            Rectangle().fill(Color(white: 0.88)).frame(height: 0.75)
        }
        .environment(\.colorScheme, .light)
    }

    private func googleMenu<Content: View>(
        _ title: String,
        @ViewBuilder content: () -> Content
    ) -> some View {
        Menu {
            content()
        } label: {
            Text(title)
                .font(.system(size: 12.5, weight: .regular))
                .foregroundStyle(Color(red: 0.13, green: 0.14, blue: 0.16))
                .padding(.horizontal, 7)
                .padding(.vertical, 3)
                .contentShape(Rectangle())
        }
        .menuStyle(.borderlessButton)
        .fixedSize()
    }

    private func post(_ action: StandaloneOfficeMenuAction) {
        NotificationCenter.default.post(name: .standaloneOfficeAction, object: action.rawValue)
    }
}
