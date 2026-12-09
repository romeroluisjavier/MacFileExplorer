import AppKit
import Observation
import SwiftUI

/// Controlador singleton para la ventana de configuración del menú **Office y Vista Rápida**
/// (estilo de cinta Microsoft Office vs Google Drive, regla de Word y apertura por doble clic en Google Drive).
@MainActor
public final class OfficeSettingsWindowController: NSObject, NSWindowDelegate {
    public static let shared = OfficeSettingsWindowController()

    private var window: NSWindow?

    private override init() {
        super.init()
    }

    public func show() {
        let loc = LocalizationManager.shared
        let title = localizedWindowTitle(using: loc)
        NSApplication.shared.activate(ignoringOtherApps: true)

        if let existing = window {
            existing.title = title
            existing.contentView = NSHostingView(rootView: OfficeSettingsView(onClose: { [weak existing] in
                existing?.close()
            }))
            existing.makeKeyAndOrderFront(nil)
            return
        }

        let created = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 640, height: 640),
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered,
            defer: false
        )
        created.minSize = NSSize(width: 580, height: 540)
        created.title = title
        created.isReleasedWhenClosed = false
        created.tabbingMode = .disallowed
        created.delegate = self
        created.center()
        created.contentView = NSHostingView(rootView: OfficeSettingsView(onClose: { [weak created] in
            created?.close()
        }))
        window = created
        created.makeKeyAndOrderFront(nil)
    }

    public func refreshLocalizedTitle() {
        window?.title = localizedWindowTitle(using: .shared)
    }

    public func close() {
        window?.close()
    }

    public func windowWillClose(_ notification: Notification) {
        window?.contentView = nil
    }

    private func localizedWindowTitle(using loc: LocalizationManager) -> String {
        loc.text(
            es: "Configuración de Office y Vista Rápida",
            en: "Office & Quick Look Settings"
        )
    }
}

/// Ventana nativa de preferencias para los visores/editores Office y PDF:
/// 1. Estilo visual de la cinta blanca (`Microsoft Office` vs `Google Drive / Docs`).
/// 2. Regla horizontal de márgenes y sangrías en Word (`cm` / `in`).
/// 3. Doble clic en archivos Office y PDF para copiar y abrir directamente en Google Drive.
public struct OfficeSettingsView: View {
    public let onClose: () -> Void

    @Bindable private var loc = LocalizationManager.shared
    @Bindable private var officePrefs = OfficePreferences.shared
    @Bindable private var drivePrefs = GoogleDriveUploadPreferences.shared
    @Bindable private var googleManager = GoogleAccountsManager.shared
    @ViewState private var defaultAppsStatusMessage: String? = nil

    public init(onClose: @escaping () -> Void = {}) {
        self.onClose = onClose
    }

    public var body: some View {
        VStack(spacing: 0) {
            headerSection
                .padding(.horizontal, 22)
                .padding(.vertical, 16)

            Divider()

            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    ribbonStyleSection
                    wordRulerSection
                    doubleClickGoogleDriveSection
                }
                .padding(22)
            }

            Divider()

            footerSection
                .padding(.horizontal, 22)
                .padding(.vertical, 12)
        }
        .frame(minWidth: 580, minHeight: 540)
        .background(Color(nsColor: .windowBackgroundColor))
    }

    // MARK: - Encabezado

    private var headerSection: some View {
        HStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(PreviewRibbonPalette.officePrimaryBlue.opacity(0.14))
                    .frame(width: 40, height: 40)

                Image(systemName: "doc.richtext.fill")
                    .font(.system(size: 19, weight: .semibold))
                    .foregroundStyle(PreviewRibbonPalette.officePrimaryBlue)
            }

            VStack(alignment: .leading, spacing: 2) {
                Text(loc.text(
                    es: "Office, PDF y Google Drive",
                    en: "Office, PDF & Google Drive"
                ))
                .font(.system(size: 16, weight: .bold))

                Text(loc.text(
                    es: "Personalizá la barra blanca de Vista Rápida, la regla de Word y la apertura rápida en Google Drive.",
                    en: "Customize the white Quick Look ribbon, Word document ruler, and instant double-click opening in Google Drive."
                ))
                .font(.system(size: 11.5))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 0)
        }
    }

    // MARK: - 1. Estilo Visual de la Barra de Vista Rápida

    private var ribbonStyleSection: some View {
        settingsCard(
            icon: "paintbrush.pointed",
            title: loc.text(
                es: "Estilo de barra en Vista Rápida",
                en: "Preview Ribbon Style"
            ),
            subtitle: loc.text(
                es: "Elegí el diseño de la barra superior blanca al previsualizar o editar Word, Excel, PowerPoint y PDF. Siempre se mantiene blanca y nítida, incluso en modo oscuro de macOS.",
                en: "Choose the look of the white toolbar when previewing or editing Word, Excel, PowerPoint, and PDF files. Both styles stay crisp and white even in macOS Dark Mode."
            )
        ) {
            HStack(spacing: 12) {
                ribbonStyleOptionCard(
                    style: .microsoftOffice,
                    description: loc.text(
                        es: "Barra blanca estilo Microsoft 365 con tarjeta elevada, acento azul Office y control de tamaño clásico (A↑/A↓).",
                        en: "Classic Microsoft 365 white ribbon with an elevated command card, Office blue accents, and classic font size controls (A↑/A↓)."
                    )
                )

                ribbonStyleOptionCard(
                    style: .googleDrive,
                    description: loc.text(
                        es: "Barra blanca estilo Google Docs y Sheets con tira azul cielo redondeada, iconos livianos y selector - 12 +.",
                        en: "Clean Google Docs & Sheets white ribbon with a soft ice-blue pill bar, light iconography, and - 12 + font size controls."
                    )
                )
            }
        }
    }

    private func ribbonStyleOptionCard(
        style: OfficeRibbonVisualStyle,
        description: String
    ) -> some View {
        let isSelected = officePrefs.ribbonVisualStyle == style
        let accent = PreviewRibbonPalette.primaryAccent(for: style)

        return Button {
            officePrefs.ribbonVisualStyle = style
        } label: {
            VStack(alignment: .leading, spacing: 10) {
                miniRibbonPreview(for: style)

                HStack(spacing: 6) {
                    Image(systemName: style.systemImage)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(accent)

                    Text(style.localizedTitle(using: loc))
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(.primary)

                    Spacer()

                    Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(isSelected ? accent : Color.secondary.opacity(0.45))
                }

                Text(description)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .lineSpacing(1.5)
            }
            .padding(11)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(isSelected ? accent.opacity(0.08) : Color(nsColor: .controlBackgroundColor).opacity(0.65))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(isSelected ? accent : Color.primary.opacity(0.11), lineWidth: isSelected ? 1.6 : 0.8)
            )
            .contentShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    /// Miniatura realista en vivo (siempre clara) de cada estilo de cinta blanca.
    private func miniRibbonPreview(for style: OfficeRibbonVisualStyle) -> some View {
        let outer = PreviewRibbonPalette.outerBackground(for: style)
        let card = PreviewRibbonPalette.cardBackground(for: style)
        let border = PreviewRibbonPalette.cardBorder(for: style)
        let radius = style == .microsoftOffice ? CGFloat(6) : CGFloat(11)
        let accent = PreviewRibbonPalette.primaryAccent(for: style)
        let activeFill = PreviewRibbonPalette.activeFill(for: style)
        let ink = PreviewRibbonPalette.inkColor(for: style)

        return VStack(spacing: 0) {
            HStack(spacing: 5) {
                RoundedRectangle(cornerRadius: style == .microsoftOffice ? 3 : 7, style: .continuous)
                    .fill(accent)
                    .frame(width: 30, height: 15)
                    .overlay(
                        Image(systemName: "square.and.arrow.down")
                            .font(.system(size: 8, weight: .semibold))
                            .foregroundStyle(.white)
                    )

                RoundedRectangle(cornerRadius: style == .microsoftOffice ? 3 : 6, style: .continuous)
                    .fill(Color.white)
                    .overlay(
                        RoundedRectangle(cornerRadius: style == .microsoftOffice ? 3 : 6, style: .continuous)
                            .strokeBorder(border, lineWidth: 0.7)
                    )
                    .frame(width: 58, height: 15)
                    .overlay(
                        Text(style == .microsoftOffice ? "Calibri ▾" : "Arial ▾")
                            .font(.system(size: 7.5, weight: .medium))
                            .foregroundStyle(ink)
                    )

                if style == .microsoftOffice {
                    HStack(spacing: 2) {
                        Text("12")
                            .font(.system(size: 7.5, weight: .medium))
                            .foregroundStyle(ink)
                            .padding(.horizontal, 4)
                            .frame(height: 15)
                            .background(RoundedRectangle(cornerRadius: 3).fill(Color.white))
                            .overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(border, lineWidth: 0.7))
                        Text("A↑")
                            .font(.system(size: 7.5, weight: .semibold))
                            .foregroundStyle(ink)
                    }
                } else {
                    HStack(spacing: 3) {
                        Text("−")
                        Text("12")
                            .padding(.horizontal, 3)
                            .background(RoundedRectangle(cornerRadius: 3).fill(Color.white))
                        Text("+")
                    }
                    .font(.system(size: 7.5, weight: .semibold))
                    .foregroundStyle(ink)
                }

                Spacer(minLength: 2)

                HStack(spacing: 2.5) {
                    Text("B")
                        .font(.system(size: 8.5, weight: .bold))
                        .foregroundStyle(accent)
                        .frame(width: 15, height: 15)
                        .background(RoundedRectangle(cornerRadius: style == .microsoftOffice ? 3 : 6).fill(activeFill))
                    Text("I")
                        .font(.system(size: 8.5, weight: .medium).italic())
                        .foregroundStyle(ink)
                        .frame(width: 14, height: 15)
                    Text("U")
                        .font(.system(size: 8.5, weight: .medium))
                        .underline()
                        .foregroundStyle(ink)
                        .frame(width: 14, height: 15)
                }
            }
            .padding(.horizontal, 7)
            .padding(.vertical, 5)
            .background(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .fill(card)
            )
            .overlay(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .strokeBorder(border, lineWidth: 0.75)
            )
            .padding(5)
        }
        .frame(maxWidth: .infinity)
        .background(
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .fill(outer)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .strokeBorder(border, lineWidth: 0.75)
        )
        .environment(\.colorScheme, .light)
    }

    // MARK: - 2. Regla del Documento en Word

    private var wordRulerSection: some View {
        settingsCard(
            icon: "ruler",
            title: loc.text(
                es: "Regla del documento en Word",
                en: "Word Document Ruler"
            ),
            subtitle: loc.text(
                es: "Muestra la regla superior sobre la hoja para ver y ajustar márgenes y sangrías al editar archivos .docx y .doc.",
                en: "Shows the horizontal ruler above the page so you can see and adjust margins and indents while editing .docx and .doc files."
            )
        ) {
            VStack(alignment: .leading, spacing: 12) {
                Toggle(isOn: $officePrefs.wordShowRuler) {
                    Text(loc.text(
                        es: "Mostrar regla de márgenes y sangrías en documentos de Word",
                        en: "Show margin & indent ruler in Word documents"
                    ))
                    .font(.system(size: 12.5, weight: .medium))
                }
                .toggleStyle(.switch)

                HStack(spacing: 12) {
                    Text(loc.text(es: "Unidad de la regla:", en: "Ruler unit:"))
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(officePrefs.wordShowRuler ? .primary : .secondary)

                    Picker("", selection: $officePrefs.wordRulerUnit) {
                        ForEach(WordRulerUnit.allCases) { unit in
                            Text(unit.localizedTitle(using: loc)).tag(unit)
                        }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .frame(maxWidth: 260)
                    .disabled(!officePrefs.wordShowRuler)

                    Spacer(minLength: 0)
                }
            }
        }
    }

    // MARK: - 3. Doble Clic → Copiar y Abrir Directamente en Google Drive

    private var doubleClickGoogleDriveSection: some View {
        let preferredAccount = GoogleDriveUploadService.shared.resolvePreferredAccount()

        return settingsCard(
            icon: "cursorarrow.click.2",
            title: loc.text(
                es: "Abrir Office y PDF en Google Drive al hacer doble clic",
                en: "Double-Click Opens Office & PDF in Google Drive"
            ),
            subtitle: loc.text(
                es: "Copia automáticamente el archivo a tu carpeta configurada de Google Drive y lo abre directo en Drive, Docs, Sheets o Slides en lugar de la app local. Las carpetas, Vista Rápida (Espacio) y «Abrir con…» funcionan normalmente.",
                en: "Copies the file to your configured Google Drive folder and opens it directly in Drive, Docs, Sheets, or Slides instead of the local app. Folders, Quick Look (Space), and \"Open With…\" are never affected."
            )
        ) {
            VStack(alignment: .leading, spacing: 12) {
                Toggle(isOn: $officePrefs.doubleClickOpensStandaloneOfficeApp) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(loc.text(
                            es: "Abrir Word, Excel y PowerPoint en MacDocs / MacSheets / MacSlides al hacer doble clic",
                            en: "Open Word, Excel & PowerPoint in MacDocs / MacSheets / MacSlides on double-click"
                        ))
                        .font(.system(size: 12.5, weight: .semibold))
                        Text(loc.text(
                            es: "Cuando «Abrir directo en Google Drive» está desactivado, abre el archivo en su aplicación independiente con barra de menú propia.",
                            en: "When \"Open directly in Google Drive\" is off, opens the file in its standalone app with an independent menu bar."
                        ))
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                    }
                }
                .toggleStyle(.switch)

                HStack(spacing: 10) {
                    Button {
                        Task { @MainActor in
                            let result = await StandaloneOfficeAppLauncher.registerAllAsDefaultApplications()
                            if result.succeeded > 0 {
                                defaultAppsStatusMessage = loc.text(
                                    es: "✓ MacDocs, MacSheets y MacSlides configuradas como predeterminadas (\(result.succeeded) extensiones).",
                                    en: "✓ Set MacDocs, MacSheets & MacSlides as default apps (\(result.succeeded) extensions)."
                                )
                            } else {
                                defaultAppsStatusMessage = loc.text(
                                    es: "Instalá o ejecutá primero las apps desde /Applications.",
                                    en: "Install or launch the apps from /Applications first."
                                )
                            }
                        }
                    } label: {
                        Label(
                            loc.text(
                                es: "Configurar MacDocs, MacSheets y MacSlides como predeterminadas en macOS",
                                en: "Set MacDocs, MacSheets & MacSlides as macOS Default Apps"
                            ),
                            systemImage: "checkmark.seal"
                        )
                        .font(.system(size: 11.5, weight: .medium))
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)

                    if let defaultAppsStatusMessage {
                        Text(defaultAppsStatusMessage)
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                            .lineLimit(2)
                    }
                }

                Divider()

                Toggle(isOn: $officePrefs.doubleClickOpensInGoogleDrive) {
                    Text(loc.text(
                        es: "Copiar y abrir directamente en Google Drive al hacer doble clic",
                        en: "Copy & open directly in Google Drive on double-click"
                    ))
                    .font(.system(size: 12.5, weight: .semibold))
                }
                .toggleStyle(.switch)

                // Checkboxes por tipo de archivo
                VStack(alignment: .leading, spacing: 8) {
                    Text(loc.text(
                        es: "Tipos de archivo incluidos:",
                        en: "Included file types:"
                    ))
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(.secondary)

                    LazyVGrid(
                        columns: [
                            GridItem(.flexible(minimum: 200), alignment: .leading),
                            GridItem(.flexible(minimum: 200), alignment: .leading)
                        ],
                        alignment: .leading,
                        spacing: 8
                    ) {
                        fileTypeCheckbox(
                            isOn: $officePrefs.doubleClickDriveWord,
                            symbol: "doc.text.fill",
                            tint: Color(red: 0.16, green: 0.47, blue: 0.96),
                            title: "Word",
                            extensions: ".doc, .docx, .rtf, .odt"
                        )

                        fileTypeCheckbox(
                            isOn: $officePrefs.doubleClickDriveExcel,
                            symbol: "tablecells.fill",
                            tint: Color(red: 0.12, green: 0.62, blue: 0.34),
                            title: loc.text(es: "Excel y CSV", en: "Excel & CSV"),
                            extensions: ".xls, .xlsx, .ods, .csv, .tsv"
                        )

                        fileTypeCheckbox(
                            isOn: $officePrefs.doubleClickDrivePowerPoint,
                            symbol: "play.rectangle.fill",
                            tint: Color(red: 0.90, green: 0.56, blue: 0.12),
                            title: "PowerPoint",
                            extensions: ".ppt, .pptx, .odp"
                        )

                        fileTypeCheckbox(
                            isOn: $officePrefs.doubleClickDrivePDF,
                            symbol: "doc.richtext.fill",
                            tint: Color(red: 0.85, green: 0.22, blue: 0.20),
                            title: "PDF",
                            extensions: ".pdf"
                        )
                    }
                    .disabled(!officePrefs.doubleClickOpensInGoogleDrive)
                    .opacity(officePrefs.doubleClickOpensInGoogleDrive ? 1.0 : 0.52)
                }

                Divider()

                // Estado actual de carpeta y cuenta destino en Google Drive
                HStack(alignment: .center, spacing: 10) {
                    GoogleServiceIconView(service: .drive, size: 22)

                    if let account = preferredAccount {
                        let folderName = drivePrefs.displayFolderName(for: account.id, using: loc)
                        let openWhere = drivePrefs.openInExternalChrome
                            ? loc.text(es: "Google Chrome externo", en: "External Google Chrome")
                            : loc.text(es: "Pestaña de MacFileExplorer", en: "MacFileExplorer Tab")

                        VStack(alignment: .leading, spacing: 2) {
                            Text(loc.text(
                                es: "Destino configurado: «\(folderName)»",
                                en: "Configured folder: \"\(folderName)\""
                            ))
                            .font(.system(size: 12, weight: .semibold))

                            Text("\(account.displayLabel) · \(openWhere)")
                                .font(.system(size: 11))
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                                .truncationMode(.middle)
                        }

                        Spacer(minLength: 8)

                        Button {
                            GoogleDriveSettingsWindowController.shared.show()
                        } label: {
                            Label(
                                loc.text(es: "Cambiar carpeta…", en: "Change Folder…"),
                                systemImage: "folder.badge.gearshape"
                            )
                            .font(.system(size: 11.5, weight: .medium))
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                    } else {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(loc.text(
                                es: "Ninguna cuenta de Google conectada todavía",
                                en: "No Google account signed in yet"
                            ))
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(.orange)

                            Text(loc.text(
                                es: "Conectá tu cuenta para elegir la carpeta de destino en Drive.",
                                en: "Sign in to choose your destination folder in Drive."
                            ))
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                        }

                        Spacer(minLength: 8)

                        Button {
                            googleManager.startAddGoogleAccount()
                        } label: {
                            Label(
                                loc.text(es: "Conectar Google…", en: "Sign In…"),
                                systemImage: "person.badge.plus"
                            )
                            .font(.system(size: 11.5, weight: .medium))
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.small)
                    }
                }
                .padding(10)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(Color.primary.opacity(0.035))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.75)
                )
            }
        }
    }

    private func fileTypeCheckbox(
        isOn: Binding<Bool>,
        symbol: String,
        tint: Color,
        title: String,
        extensions: String
    ) -> some View {
        Toggle(isOn: isOn) {
            HStack(spacing: 7) {
                Image(systemName: symbol)
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(tint)
                    .frame(width: 16)

                VStack(alignment: .leading, spacing: 1) {
                    Text(title)
                        .font(.system(size: 12, weight: .semibold))
                    Text(extensions)
                        .font(.system(size: 10.5))
                        .foregroundStyle(.secondary)
                }
            }
        }
        .toggleStyle(.checkbox)
    }

    // MARK: - Contenedor Reutilizable & Pie

    private func settingsCard<Content: View>(
        icon: String,
        title: String,
        subtitle: String,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 9) {
                Image(systemName: icon)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Color.accentColor)
                    .frame(width: 20, height: 20)
                    .padding(.top, 1)

                VStack(alignment: .leading, spacing: 2.5) {
                    Text(title)
                        .font(.system(size: 13.5, weight: .bold))
                    Text(subtitle)
                        .font(.system(size: 11.5))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .lineSpacing(1.4)
                }
            }

            content()
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .fill(Color(nsColor: .controlBackgroundColor).opacity(0.55))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.09), lineWidth: 0.8)
        )
    }

    private var footerSection: some View {
        HStack {
            Button {
                officePrefs.resetToDefaults()
            } label: {
                Label(
                    loc.text(es: "Restablecer ajustes de Office", en: "Reset Office Settings"),
                    systemImage: "arrow.counterclockwise"
                )
                .font(.system(size: 11.5))
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
            .disabled(officePrefs.isDefaultConfiguration)

            Spacer()

            Button(loc.text(es: "Cerrar", en: "Done")) {
                onClose()
            }
            .buttonStyle(.borderedProminent)
            .keyboardShortcut(.defaultAction)
        }
    }
}
