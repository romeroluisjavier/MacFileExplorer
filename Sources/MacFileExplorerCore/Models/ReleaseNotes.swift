import Foundation

/// Entrada individual de las Notas de la versión mostrada en "Acerca de MacFileExplorer".
public struct ReleaseNoteItem: Identifiable, Sendable {
    public let id: String
    public let icon: String
    public let titleES: String
    public let titleEN: String
    public let summaryES: String
    public let summaryEN: String

    public init(
        id: String,
        icon: String,
        titleES: String,
        titleEN: String,
        summaryES: String,
        summaryEN: String
    ) {
        self.id = id
        self.icon = icon
        self.titleES = titleES
        self.titleEN = titleEN
        self.summaryES = summaryES
        self.summaryEN = summaryEN
    }

    @MainActor
    public func localizedTitle(using loc: LocalizationManager) -> String {
        loc.text(es: titleES, en: titleEN)
    }

    @MainActor
    public func localizedSummary(using loc: LocalizationManager) -> String {
        loc.text(es: summaryES, en: summaryEN)
    }
}

/// Bloque cronológico de cambios (agrupado por etapa / fecha) dentro de las Notas de la versión.
public struct ReleaseNoteSection: Identifiable, Sendable {
    public let id: String
    public let semanticVersion: String
    public let versionLabelES: String
    public let versionLabelEN: String
    public let dateLabelES: String
    public let dateLabelEN: String
    public let items: [ReleaseNoteItem]

    public init(
        id: String,
        semanticVersion: String = "0.0.0",
        versionLabelES: String,
        versionLabelEN: String,
        dateLabelES: String,
        dateLabelEN: String,
        items: [ReleaseNoteItem]
    ) {
        self.id = id
        self.semanticVersion = semanticVersion
        self.versionLabelES = versionLabelES
        self.versionLabelEN = versionLabelEN
        self.dateLabelES = dateLabelES
        self.dateLabelEN = dateLabelEN
        self.items = items
    }

    /// Indica si esta sección corresponde a una versión estrictamente más reciente que `previousVersion`.
    public func isNewer(than previousVersion: String) -> Bool {
        AppVersionComparator.isNewer(semanticVersion, than: previousVersion)
    }

    @MainActor
    public func localizedVersionLabel(using loc: LocalizationManager) -> String {
        loc.text(es: versionLabelES, en: versionLabelEN)
    }

    @MainActor
    public func localizedDateLabel(using loc: LocalizationManager) -> String {
        loc.text(es: dateLabelES, en: dateLabelEN)
    }
}

/// Catálogo oficial de Release Notes de MacFileExplorer en lenguaje claro para cualquier usuario.
/// Nota para desarrolladores/agentes: agregar las novedades más recientes al principio del catálogo.
public enum ReleaseNotesCatalog {
    /// Devuelve todas las secciones con novedades posteriores a `previousVersion`.
    public static func sectionsNewer(than previousVersion: String) -> [ReleaseNoteSection] {
        sections.filter { $0.isNewer(than: previousVersion) }
    }

    /// Cantidad total de novedades individuales incorporadas después de `previousVersion`.
    public static func newItemsCount(since previousVersion: String) -> Int {
        sectionsNewer(than: previousVersion).reduce(0) { $0 + $1.items.count }
    }

    public static let sections: [ReleaseNoteSection] = [
        ReleaseNoteSection(
            id: "v5.1.0-productivity-disk-menubar-office-media-suite",
            semanticVersion: "5.1.0",
            versionLabelES: "Versión 5.1.0 — Doble panel, Analizador de disco, Barra de menús, Office con fórmulas, Multimedia Pro y más",
            versionLabelEN: "Version 5.1.0 — Dual-Pane, Disk Analyzer, Menu Bar Organizer, Live Formulas, Media Pro & More",
            dateLabelES: "16 de diciembre de 2026",
            dateLabelEN: "December 16, 2026",
            items: [
                ReleaseNoteItem(
                    id: "v5.1.0-performance-click-menus-loops",
                    icon: "bolt.fill",
                    titleES: "Mayor fluidez al hacer clic en archivos, menús y con animaciones activas",
                    titleEN: "Faster Clicks, Instant Menus & Smooth Animation Loops",
                    summaryES: "Se optimizó el hilo principal moviendo la detección de ventanas de las animaciones a segundo plano, precalentando el menú «Abrir con…», aislando el redibujado de filas en carpetas con miles de archivos y evitando bloqueos al consultar el estado del disco.",
                    summaryEN: "Optimized main-thread responsiveness by moving animation window tracking off the main thread, pre-warming the «Open with…» menu in the background, isolating row updates in 6,000+ item folders, and eliminating synchronous diskutil stalls."
                ),
                ReleaseNoteItem(
                    id: "v5.1.0-desktop-toys-right-drag",
                    icon: "hand.draw",
                    titleES: "Mover los Desktop Toys libremente con clic derecho",
                    titleEN: "Reposition Desktop Toys with Right-Click Drag",
                    summaryES: "Mantené presionado el botón derecho del mouse sobre cualquier Desktop Toy (pino, farol, cabaña, zorro, barco o muñeco de nieve) y arrastralo de izquierda a derecha para ubicarlo donde no moleste.",
                    summaryEN: "Hold right-click on any Desktop Toy (pine tree, lantern, cabin, fox, cargo ship, or snowman) and drag it left or right to position it anywhere along the screen."
                ),
                ReleaseNoteItem(
                    id: "v5.1.0-simplified-advanced-context-menu",
                    icon: "contextualmenu.and.cursorarrow",
                    titleES: "Menú contextual Simplificado o Avanzado desde el menú View",
                    titleEN: "Simplified / Advanced Context Menu Toggle in View Menu",
                    summaryES: "En la parte superior del menú View podés elegir entre «Simplified Context Menu» (deja solo las acciones esenciales al hacer clic derecho y oculta las que ya tienen atajo de teclado) o «Advanced Context Menu» (todas las opciones disponibles).",
                    summaryEN: "At the top of the View menu, switch between «Simplified Context Menu» (keeps only essential right-click actions and hides shortcut-covered items) and «Advanced Context Menu» (shows every option)."
                ),
                ReleaseNoteItem(
                    id: "v5.1.0-dual-pane-preview-templates",
                    icon: "rectangle.split.2x1",
                    titleES: "Doble panel, Vista previa lateral y Plantillas en «+ Nuevo»",
                    titleEN: "Dual-Pane Split View, Right Preview Pane & «+ New» Templates",
                    summaryES: "Trabajá con dos carpetas lado a lado, activá el panel fijo de vista previa a la derecha y creá documentos Word, Excel, PowerPoint, Markdown, texto o carpetas de proyecto con un clic desde «+ Nuevo».",
                    summaryEN: "Work with two folders side by side, toggle the fixed right-side preview pane, and create Word, Excel, PowerPoint, Markdown, text files, or project folders in one click from «+ New»."
                ),
                ReleaseNoteItem(
                    id: "v5.1.0-folder-and-document-diff",
                    icon: "arrow.left.arrow.right.square",
                    titleES: "Comparador de carpetas y Comparador Visual KDiff de documentos",
                    titleEN: "Folder Diff & Sync + KDiff Side-by-Side Document Diff",
                    summaryES: "Compará dos carpetas para sincronizar cambios y compará dos documentos lado a lado estilo KDiff en una ventana redimensionable, con resaltado de diferencias, flechas para copiar líneas entre archivos (A ↔ B), navegación entre cambios y guardado directo o Guardar como… en ambos archivos.",
                    summaryEN: "Compare two folders to sync changes, and compare two documents side by side (KDiff style) in a resizable window with inline highlights, line merge arrows (A ↔ B), next/prev diff navigation, and Save / Save As… for either file."
                ),
                ReleaseNoteItem(
                    id: "v5.1.0-disk-analyzer-health-cleaner",
                    icon: "chart.pie.fill",
                    titleES: "Analizador visual de disco, Limpiador seguro y Salud del sistema",
                    titleEN: "Interactive Disk Analyzer, Safe Cleaner & System Health Monitor",
                    summaryES: "Explorá qué ocupa tu espacio con un gráfico circular interactivo estilo DaisyDisk, revisá los 100 archivos más grandes u olvidados, limpiá cachés seguras, vaciá la Papelera de archivos antiguos (+30 días) y monitoreá disco, memoria, CPU y temperatura.",
                    summaryEN: "Explore what uses your storage with an interactive sunburst chart, find your top 100 largest or forgotten files, safely clean caches, purge Trash items older than 30 days, and monitor disk, RAM, CPU, and thermal status."
                ),
                ReleaseNoteItem(
                    id: "v5.1.0-menubar-themes-privacy",
                    icon: "menubar.rectangle",
                    titleES: "Organizador y estilo de Barra de Menús, Temas visuales y Modo Privacidad",
                    titleEN: "Menu Bar Organizer & Styling, App Themes & 1-Click Privacy Mode",
                    summaryES: "Ocultá o mostrá íconos de la barra superior con perfiles automáticos (pantalla integrada o videollamadas), aplicá cápsulas flotantes o espaciado cómodo, elegí temas completos (Mica, Liquid Glass, OLED negro o Pastel) y ocultá nombres sensibles en un clic.",
                    summaryEN: "Collapse and organize menu bar icons with automatic profiles (built-in display or video calls), customize bar style and icon spacing, pick full app themes (Mica, Liquid Glass, Pure OLED Black, Soft Pastel), and toggle Privacy Mode in one click."
                ),
                ReleaseNoteItem(
                    id: "v5.1.0-office-formulas-pdf-redaction",
                    icon: "function",
                    titleES: "Fórmulas en vivo en planillas, Exportación PDF avanzada y Censura real en PDF",
                    titleEN: "Live Spreadsheet Formulas, High-Fidelity PDF Export & True PDF Redaction",
                    summaryES: "Las hojas de cálculo recalculan fórmulas en vivo (SUMA, PROMEDIO, SI, BUSCARV y más), podés exportar a PDF con ajuste de página automático y censurar información sensible en PDF eliminando el texto oculto de forma permanente.",
                    summaryEN: "Spreadsheets recalculate formulas live (SUM, AVERAGE, IF, VLOOKUP, and more), export to properly paginated PDFs, and permanently redact sensitive PDF areas so hidden text can never be copied."
                ),
                ReleaseNoteItem(
                    id: "v5.1.0-media-pro-tools",
                    icon: "wand.and.stars",
                    titleES: "Compresor por tamaño objetivo, Extractor de audio y Transcripción local",
                    titleEN: "Target-Size Compressor, Audio Extractor & Local Transcription",
                    summaryES: "Desde Acciones rápidas podés comprimir PDFs, imágenes o videos por debajo de un límite exacto en MB, extraer audio a M4A/WAV y transcribir grabaciones o videos localmente a texto (.txt) o subtítulos (.srt).",
                    summaryEN: "From Quick Actions, compress PDFs, images, or videos under an exact MB limit, extract audio to M4A/WAV, and transcribe audio or video locally into text (.txt) or subtitles (.srt)."
                ),
                ReleaseNoteItem(
                    id: "v5.1.0-notch-animations-profile-backup",
                    icon: "sparkles",
                    titleES: "Pomodoro y Espejo de cámara en el Notch, 4 escenas nuevas y Respaldo de perfil",
                    titleEN: "Notch Pomodoro & Webcam Mirror, 4 New Animations & Profile Backup",
                    summaryES: "Sumamos temporizador Pomodoro y espejo rápido de cámara al Notch, 4 nuevas animaciones de escritorio (Acuario, Gato en ventanas, Fuegos artificiales y Reactivo a la música) y exportación/importación completa de tu configuración en un archivo .mfeprofile.",
                    summaryEN: "Added a Pomodoro focus timer and quick webcam mirror to the Notch, 4 new desktop animation scenes (Aquarium, Window Cat, Fireworks, and Music-Reactive), plus full settings export/import in a single .mfeprofile file."
                )
            ]
        ),
        ReleaseNoteSection(
            id: "v5.0.0-desktop-animations-suite-visual-crop-and-showcase",
            semanticVersion: "5.0.0",
            versionLabelES: "Versión 5.0.0 — Suite completa de Animaciones de escritorio, Recorte visual PNG/imágenes y mejoras multimedia",
            versionLabelEN: "Version 5.0.0 — Complete Desktop Animations Suite, Visual PNG/Image Crop Studio & Media Upgrades",
            dateLabelES: "15 de diciembre de 2026",
            dateLabelEN: "December 15, 2026",
            items: [
                ReleaseNoteItem(
                    id: "v5-desktop-animations-showcase-and-physics",
                    icon: "sparkles",
                    titleES: "Gran lanzamiento de «Ver → Animaciones» con física real, 13 climas, Fórmula 1, Meteoritos LCD y 6 Adornos",
                    titleEN: "Full Launch of «View → Animations» with Real Physics, 13 Weather Scenes, Formula 1, Cracked-LCD Meteors & 6 Toys",
                    summaryES: "MacFileExplorer 5.0 inaugura la experiencia completa de Animaciones de escritorio (apagada por defecto y con cada módulo independiente): nieve, hojas de otoño, pétalos de sakura, lluvia y confeti que se acumulan de forma gradual sobre tus ventanas y caen al agitarlas o barrerlas con el mouse, guirnaldas de luces en ventanas, estelas del cursor, carreras de Fórmula 1 con saltos y explosiones al chocar, meteoritos con 4 estilos de rotura en vidrio y monitor LCD (incluyendo línea verde de píxeles), y 6 Adornos interactivos con selector de monitor —incluyendo el Barco de contenedores arrastrables y rompibles.",
                    summaryEN: "MacFileExplorer 5.0 debuts the complete Desktop Animations experience (off by default with every module independently toggleable): snow, autumn leaves, sakura petals, rain, and confetti that naturally accumulate on open windows and spill when you shake windows or brush with your cursor, window string lights, cursor trails, Formula 1 racing with mid-air jumps and crash explosions, meteors with 4 glass/LCD fracture styles (including neon-green dead-pixel lines), and 6 mouse-interactive Desktop Toys with a monitor selector—including the Container Ship with draggable and breakable cargo."
                ),
                ReleaseNoteItem(
                    id: "v5-visual-image-crop-and-media-suite",
                    icon: "crop",
                    titleES: "Estudio de Recorte visual para PNG/imágenes, Trim Video con fotogramas, .ts → MP4 y Propiedades instantáneas de discos",
                    titleEN: "Visual PNG/Image Crop Studio, Trim Video Filmstrip, .ts → MP4 & Instant Drive Properties",
                    summaryES: "Consolidamos las herramientas multimedia de nueva generación: recorte visual interactivo con 8 manijas, regla de tercios, proporciones, formas (Rectángulo, Redondeado y Círculo manteniendo transparencia PNG) y Auto PNG en 1 clic; barra de fotogramas con marcas amarillas arrastrables al recortar videos; conversión nativa de videos .ts/.m2ts/.mts a MP4; propiedades instantáneas de discos con barra de almacenamiento de macOS; y log de diagnóstico rotativo (máx. 2 MB) en las 4 apps.",
                    summaryEN: "Consolidates our next-gen media & utility upgrades: interactive visual image cropping with 8 handles, rule-of-thirds grid, aspect ratios, shapes (Rectangle, Rounded, Circle keeping PNG alpha), and 1-click Trim PNG; QuickTime-style Trim Video filmstrip with draggable yellow cut markers; native .ts/.m2ts/.mts → MP4 conversion; instant macOS drive/volume properties with storage bar; and 2 MB rotating diagnostic logs across all 4 apps."
                )
            ]
        ),
        ReleaseNoteSection(
            id: "v4.1.0-desktop-animations-visual-crop-and-media-tools",
            semanticVersion: "4.1.0",
            versionLabelES: "Versión 4.1.0 — Animaciones de escritorio (Clima, F1, Meteoritos y Adornos), Recorte visual de PNG/imágenes y mejoras multimedia",
            versionLabelEN: "Version 4.1.0 — Desktop Animations (Weather, F1, Meteors & Toys), Visual PNG/Image Crop & Media Upgrades",
            dateLabelES: "15 de diciembre de 2026",
            dateLabelEN: "December 15, 2026",
            items: [
                ReleaseNoteItem(
                    id: "view-desktop-weather-animations",
                    icon: "sparkles",
                    titleES: "Animaciones de escritorio: 13 climas con física, Fórmula 1 con choques, meteoritos con rotura LCD/vidrio y 6 Adornos interactivos",
                    titleEN: "Desktop Animations: 13 Physics Weather Scenes, Formula 1 Crashes, LCD/Glass Meteor Cracks & 6 Interactive Desktop Toys",
                    summaryES: "Activá desde «Ver → Animaciones» 13 escenas climáticas con física simulada (nieve, lluvia, tormenta, hojas de otoño, pétalos de sakura, luciérnagas, meteoritos, niebla, nubes, confeti, Matrix, aurora y cielo despejado) con acumulación gradual sobre tus ventanas que cae al agitarlas de lado a lado o empujarla con el mouse. Incluye guirnaldas de luces en ventanas, estelas animadas en el cursor (encendido independiente), modo Fórmula 1 con autos corriendo y saltando entre ventanas que explotan al chocar, meteoritos que astillan ventanas o el monitor (con 4 estilos realistas, mancha de tinta LCD y línea vertical de píxeles verdes de monitor roto), y 6 Adornos interactivos con selector de monitor —incluyendo el nuevo Barco de contenedores arrastrables y rompibles con el mouse.",
                    summaryEN: "Enable from «View → Animations» 13 simulated-physics weather scenes (Snow, Rain, Storm, Autumn Leaves, Sakura Petals, Fireflies, Meteors, Mist, Clouds, Confetti, Matrix Rain, Aurora, and Clear Sky) with natural gradual window buildup you can shake off by dragging windows or brush away with your cursor. Includes window string lights, independent mouse cursor trails, Formula 1 mode with cars racing and leaping across windows that crash and explode on impact, meteors that crack windows or your display (4 realistic styles including dark LCD ink bleed and the iconic neon-green dead-pixel line), and 6 mouse-interactive Desktop Toys with a display picker—including the new Container Ship whose cargo containers you can drag, knock, or smash with your cursor."
                ),
                ReleaseNoteItem(
                    id: "interactive-visual-image-png-crop",
                    icon: "crop",
                    titleES: "Recorte visual interactivo de PNG e imágenes (área libre, formas y auto-recorte transparente)",
                    titleEN: "Interactive Visual Image & PNG Crop (Freeform Selection, Shapes & Transparent Auto-Trim)",
                    summaryES: "Al abrir cualquier PNG o imagen y tocar «Recortar», ahora elegís visualmente exactamente dónde y cómo recortar sobre la imagen: arrastrá las 8 manijas de esquinas y bordes, mové el recuadro o dibujá una selección nueva con regla de tercios y tamaño en píxeles en vivo. Elegí proporción libre u opciones fijas (Original, 1:1, 16:9, 4:3, 3:2, 9:16, 4:5), forma de recorte (Rectángulo, Esquinas redondeadas con radio ajustable o Círculo/Óvalo conservando transparencia PNG), ajustá píxeles exactos (X, Y, Ancho, Alto), mové con flechas del teclado o tocá «Auto PNG» para ajustar automáticamente quitando bordes transparentes.",
                    summaryEN: "Clicking «Crop» on any PNG or image now opens an interactive visual crop box right on the image: drag any of the 8 corner and edge handles, move the box, or draw a brand-new selection with a live rule-of-thirds grid and pixel readout. Pick Freeform or locked ratios (Original, 1:1, 16:9, 4:3, 3:2, 9:16, 4:5), choose a shape (Rectangle, Rounded corners with adjustable radius, or Circle/Oval keeping transparent PNG alpha), enter exact X/Y/Width/Height pixels, nudge with arrow keys, or click «Trim PNG» to snap tightly around non-transparent content automatically."
                ),
                ReleaseNoteItem(
                    id: "quick-actions-ts-video-to-mp4",
                    icon: "film.stack",
                    titleES: "Convertir videos .ts / .m2ts / .mts a MP4 desde Acciones rápidas",
                    titleEN: "Convert .ts / .m2ts / .mts Videos to MP4 in Quick Actions",
                    summaryES: "Ahora al hacer clic derecho sobre archivos de video MPEG-TS (.ts, .m2ts o .mts) aparece «Acciones rápidas → Convertir a MP4…» con conversión nativa rápida sin recodificar (o con compresión según calidad/peso), distinguiendo automáticamente videos .ts de archivos de código TypeScript.",
                    summaryEN: "Right-clicking MPEG-TS video files (.ts, .m2ts, or .mts) now offers «Quick Actions → Convert to MP4…» with fast native lossless remuxing (or quality/size compression), automatically distinguishing .ts video streams from TypeScript source files."
                ),
                ReleaseNoteItem(
                    id: "trim-video-visual-cut-markers-timeline",
                    icon: "scissors",
                    titleES: "Barra de reproducción con marcas visuales de corte en Recortar video (Trim)",
                    titleEN: "Visual Trim Cut Markers & Filmstrip Playback Bar in Trim Video",
                    summaryES: "Al usar «Recortar video…», ahora ves una barra de reproducción estilo QuickTime con tira de fotogramas del video, cabezal en vivo, zonas descartadas oscurecidas y marcas amarillas arrastrables para el corte de inicio y fin, sincronizadas en tiempo real con el reproductor.",
                    summaryEN: "When using «Trim Video…», you now get a QuickTime-style playback timeline with video frame thumbnails, a live playhead, dimmed trimmed-out regions, and draggable yellow start/end cut markers synced in real time with the video preview."
                ),
                ReleaseNoteItem(
                    id: "instant-volume-disk-properties",
                    icon: "internaldrive",
                    titleES: "Propiedades instantáneas de discos y volúmenes con barra de almacenamiento",
                    titleEN: "Instant Disk & Volume Properties with macOS-Style Storage Bar",
                    summaryES: "Al abrir Propiedades sobre Macintosh HD o cualquier disco externo/volumen montado, ahora se muestran al instante los datos reales de macOS —capacidad total, espacio usado, espacio disponible y purgable, sistema de archivos (APFS, ExFAT, etc.), punto de montaje y barra visual de uso— sin esperar a que recorra todos los archivos del disco, más acceso directo a Almacenamiento de macOS.",
                    summaryEN: "Opening Properties on Macintosh HD or any external drive/mounted volume now loads real macOS volume stats instantaneously—total capacity, used space, available & purgeable space, file system format (APFS, ExFAT, etc.), mount point, and a visual usage bar—without scanning every file on disk, plus a shortcut to macOS Storage Settings."
                ),
                ReleaseNoteItem(
                    id: "fix-lid-audio-sleep-wake-crash",
                    icon: "checkmark.shield",
                    titleES: "Estabilidad al cerrar y abrir la tapa del MacBook con sonidos de tapa activos",
                    titleEN: "Stability Fix When Closing or Opening the MacBook Lid with Lid Audio Enabled",
                    summaryES: "Corregimos un cierre inesperado que podía ocurrir al suspender o despertar la Mac mientras sonaba el efecto de puerta de la tapa: ahora el motor de audio se detiene limpiamente antes del reposo, espera a que el audio del sistema vuelva a estar listo al despertar y se reinicia ante cambios de salida sin cerrar la app.",
                    summaryEN: "Fixed a crash that could occur when putting your Mac to sleep or waking it while the lid door sound effect was active: the audio engine now tears down cleanly before sleep, waits briefly for macOS audio hardware on wake, and resets safely on output changes."
                ),
                ReleaseNoteItem(
                    id: "enhanced-rotating-diagnostic-logger",
                    icon: "doc.text.magnifyingglass",
                    titleES: "Registro de diagnóstico mejorado y rotativo (máx. 2 MB) en todas las apps",
                    titleEN: "Enhanced Rotating Diagnostic Log (2 MB Cap) Across All Companion Apps",
                    summaryES: "El registro interno de errores ahora también cubre MacDocs, MacSheets y MacSlides, guarda la versión de la app y de macOS más los últimos eventos del sistema (reposo, despertar, pantallas y audio) antes de cualquier fallo, y rota automáticamente al superar 2 MB para no ocupar espacio en disco.",
                    summaryEN: "The internal diagnostic log now also covers MacDocs, MacSheets, and MacSlides, records app/macOS version plus recent system breadcrumbs (sleep, wake, display, and audio events) before any crash, and rotates automatically at 2 MB so it never grows unbounded on disk."
                )
            ]
        ),
        ReleaseNoteSection(
            id: "v4.0.0-macdocs-macsheets-macslides-standalone-apps",
            semanticVersion: "4.0.0",
            versionLabelES: "Versión 4.0.0 — Apps independientes MacDocs, MacSheets y MacSlides + fidelidad Office y mejoras clave",
            versionLabelEN: "Version 4.0.0 — Standalone MacDocs, MacSheets & MacSlides Apps + Office Fidelity & Key Fixes",
            dateLabelES: "10 de diciembre de 2026",
            dateLabelEN: "December 10, 2026",
            items: [
                ReleaseNoteItem(
                    id: "standalone-macdocs-macsheets-macslides-apps",
                    icon: "macwindow.on.rectangle",
                    titleES: "Nuevas aplicaciones independientes: MacDocs, MacSheets y MacSlides",
                    titleEN: "New Standalone Apps: MacDocs, MacSheets & MacSlides",
                    summaryES: "Ahora se instalan junto con MacFileExplorer tres aplicaciones independientes con menú nativo en la barra superior de macOS e íconos estilo Google Workspace: MacDocs (azul, para .doc, .docx, .rtf y .odt), MacSheets (verde, para .xls, .xlsx, .ods, .csv y .tsv) y MacSlides (ámbar, para .ppt, .pptx y .odp). Al hacer doble clic en un archivo se abre una única ventana limpia directo en su app, o podés abrirlos desde Vista Rápida con el botón «Abrir en App».",
                    summaryEN: "Three standalone companion apps now install alongside MacFileExplorer with native macOS top-bar menus and Google Workspace-style icons: MacDocs (blue, for .doc, .docx, .rtf, .odt), MacSheets (green, for .xls, .xlsx, .ods, .csv, .tsv), and MacSlides (amber, for .ppt, .pptx, .odp). Double-clicking opens a single clean window right in the matching app, or launch them straight from Quick Look."
                ),
                ReleaseNoteItem(
                    id: "google-workspace-toolbar-context-menus-and-autofit",
                    icon: "menubar.rectangle",
                    titleES: "Barra estilo Google Workspace, menú contextual derecho y autoajuste de columnas",
                    titleEN: "Google Workspace Toolbar, Right-Click Context Menus & Column Auto-Fit",
                    summaryES: "Unificamos la iconografía y el orden de herramientas estilo Google Docs, Sheets y Slides sin menús duplicados, sumamos menús contextuales con clic derecho dentro de cada editor y agregamos doble clic en el separador de columnas de MacSheets para ajustar automáticamente el ancho al contenido más largo.",
                    summaryEN: "Unified Google Docs, Sheets, and Slides iconography and tool order with zero duplicate menus, added right-click context menus inside every editor, and added double-click on MacSheets column dividers to auto-fit column widths to the widest cell."
                ),
                ReleaseNoteItem(
                    id: "standalone-open-in-drive-and-status-loading",
                    icon: "arrow.up.forward.app",
                    titleES: "«Abrir en Drive» con indicador de subida en la barra de estado",
                    titleEN: "«Open in Drive» with Live Upload Progress in the Status Bar",
                    summaryES: "El botón unificado «Abrir en Drive» desde MacDocs, MacSheets y MacSlides respeta tu navegador configurado (Chrome o pestaña interna), copia el archivo a tu carpeta de Google Drive y muestra una píldora de progreso en vivo en la barra inferior mientras sube y abre el documento.",
                    summaryEN: "The unified «Open in Drive» button in MacDocs, MacSheets, and MacSlides respects your preferred browser setting (Chrome or internal tab), copies the file into your Google Drive folder, and displays a live upload progress pill right in the bottom status bar."
                ),
                ReleaseNoteItem(
                    id: "macsheets-editor-fidelity-and-merged-cells",
                    icon: "tablecells.badge.ellipsis",
                    titleES: "Fidelidad visual completa en el modo Editor de Excel (.xlsx)",
                    titleEN: "True-to-Original Visual Fidelity in Excel (.xlsx) Editor Mode",
                    summaryES: "Mejoramos el renderizado del modo Editor en MacSheets para que las planillas complejas se vean igual que en la vista Original y en Google Sheets: respeto de cuadrícula oculta, celdas combinadas en primer plano, anchos reales de columna, alturas automáticas para textos multilínea y bordes punteados o discontinuos.",
                    summaryEN: "Upgraded MacSheets Editor rendering so complex spreadsheets match Original view and Google Sheets: hidden gridline support, foreground merged cells, accurate column widths, automatic multi-line wrapped row heights, and dotted/dashed cell borders."
                ),
                ReleaseNoteItem(
                    id: "trim-video-fix-and-always-visible-scrollbars",
                    icon: "scissors",
                    titleES: "Recortar video estable y barra de scroll siempre visible en listas de archivos",
                    titleEN: "Stable Video Trimming & Always-Visible File List Scrollbar",
                    summaryES: "Corregimos el cierre inesperado al usar la acción rápida «Recortar video…» reemplazando el reproductor interno por uno nativo estable de macOS, y aseguramos que la barra de desplazamiento vertical del listado de archivos se mantenga siempre visible incluso en modo compacto.",
                    summaryEN: "Fixed the crash when opening the «Trim Video…» quick action by switching to a rock-solid native macOS video player, and ensured the vertical scrollbar in file lists stays consistently visible."
                )
            ]
        ),
        ReleaseNoteSection(
            id: "v3.0.3-office-google-drive-white-ribbon-and-pro-tools",
            semanticVersion: "3.0.3",
            versionLabelES: "Versión 3.0.3 — Barra blanca Office / Google Drive, regla de Word, abrir con doble clic en Drive y 80 herramientas nuevas",
            versionLabelEN: "Version 3.0.3 — Always-White Office / Google Drive Ribbon, Word Ruler, Double-Click to Drive & 80 New Tools",
            dateLabelES: "8 de diciembre de 2026",
            dateLabelEN: "December 8, 2026",
            items: [
                ReleaseNoteItem(
                    id: "quicklook-white-office-or-google-drive-ribbon",
                    icon: "paintbrush.pointed",
                    titleES: "Barra siempre blanca estilo Microsoft Office o Google Drive / Docs",
                    titleEN: "Always-White Microsoft Office or Google Drive / Docs Ribbon",
                    summaryES: "Todas las vistas previas de documentos ahora muestran una barra superior clara y limpia, incluso en Modo Oscuro. Podés cambiar al instante entre el estilo visual de Microsoft Office y el de Google Drive / Docs desde el botón directo en la barra o desde Ajustes de Office.",
                    summaryEN: "All document previews now feature a crisp, always-light ribbon even in Dark Mode. Switch instantly between Microsoft Office and Google Drive / Docs visual styles right from the ribbon switcher or Office Settings."
                ),
                ReleaseNoteItem(
                    id: "quicklook-expanded-office-google-mac-fonts",
                    icon: "textformat.alt",
                    titleES: "Más de 42 fuentes de Office y Google más todas las fuentes de tu Mac",
                    titleEN: "42+ Office & Google Fonts Plus Every Font Installed on Your Mac",
                    summaryES: "El selector de tipografías ahora muestra cada letra con su propio diseño e incluye fuentes clásicas de Microsoft Office (Aptos, Calibri, Cambria, Segoe UI, Consolas, Garamond), fuentes modernas de Google (Roboto, Inter, Lato, Open Sans) y un submenú con todas las fuentes instaladas en tu Mac.",
                    summaryEN: "The font picker now previews every typeface in its own style and includes classic Microsoft Office fonts (Aptos, Calibri, Cambria, Segoe UI, Consolas, Garamond), modern Google fonts (Roboto, Inter, Lato, Open Sans), plus a submenu with all fonts installed on your Mac."
                ),
                ReleaseNoteItem(
                    id: "word-interactive-margin-indent-tab-ruler",
                    icon: "ruler",
                    titleES: "Reglas horizontal y vertical interactivas en Word",
                    titleEN: "Interactive Horizontal & Vertical Rulers in Word Documents",
                    summaryES: "Ajustá márgenes izquierdo, derecho, superior e inferior, sangría de primera línea, sangría francesa y tabulaciones arrastrando directamente en las reglas horizontal y vertical de tus documentos de Word, con unidades configurables en centímetros o pulgadas y guardado fiel de márgenes, encabezados, pies y columnas.",
                    summaryEN: "Adjust left, right, top, and bottom page margins, first-line and hanging indents, and tab stops by dragging directly on the horizontal and vertical rulers of Word documents, with switchable centimeters or inches and faithful saving of margins, headers, footers, and columns."
                ),
                ReleaseNoteItem(
                    id: "double-click-copy-and-open-in-google-drive",
                    icon: "arrow.up.forward.app",
                    titleES: "Doble clic para copiar y abrir archivos Office y PDF directo en Google Drive",
                    titleEN: "Configurable Double-Click to Copy & Open Office and PDF Files in Google Drive",
                    summaryES: "Desde Ajustes de Office podés activar que al hacer doble clic en archivos de Word, Excel, PowerPoint o PDF se copien automáticamente a tu carpeta de Google Drive y se abran directo en Docs, Sheets, Slides o Drive, mostrando automáticamente el ícono de Google Docs, Sheets, Slides o PDF de Drive en tus listas y eligiendo exactamente qué formatos querés incluir.",
                    summaryEN: "In Office Settings, you can opt in to have double-clicking Word, Excel, PowerPoint, or PDF files automatically copy them to your Google Drive folder and open them right in Docs, Sheets, Slides, or Drive—with automatic Google Docs, Sheets, Slides, and Drive PDF file icons and individual checkboxes per file type."
                ),
                ReleaseNoteItem(
                    id: "quicklook-80-new-tools-word-excel-ppt-pdf",
                    icon: "sparkles.rectangle.stack",
                    titleES: "80 herramientas nuevas repartidas entre Word, Excel, PowerPoint y PDF",
                    titleEN: "80 New Practical Tools Across Word, Excel, PowerPoint, and PDF",
                    summaryES: "Sumamos 20 funciones reales en cada visor: en Word, copiar formato, encabezados y pies, marca de agua, columnas, esquema y modo foco; en Excel y CSV, inmovilizar paneles, combinar celdas, bordes, formato condicional, autofiltro, pestañas de hojas, gráficos rápidos, dividir texto, rellenar series, notas y enlaces; en PowerPoint, diseños de diapositiva, formas, degradados, transiciones, puntero láser y cronómetro de presentador, tablas, folletos PDF y mayor fidelidad visual con temas de color, diseños maestros y grupos de Google Slides; en PDF, reordenar/recortar/unir/dividir/comprimir/cifrar páginas, marcas de agua, numeración Bates, firma manuscrita, reconocimiento de texto (OCR), formas, panel de anotaciones, desplazamiento automático, escala de grises y exportación de páginas como imágenes; y en XML y JSON, edición completa con árbol interactivo, validación de sintaxis con línea/columna exacta, validación de indentado y formateo automático antes de guardar.",
                    summaryEN: "We added 20 real tools to each preview: in Word—Format Painter, headers/footers, watermarks, columns, document outline, and focus mode; in Excel & CSV—Freeze Panes, merged cells, borders, conditional formatting, column auto-filter, sheet tab management, quick charts, split text to columns, series fill down, notes, and hyperlinks; in PowerPoint—slide layouts, shapes, gradient backgrounds, transitions, presenter laser pointer & timer, mini tables, handout PDF/PNG export, and higher visual fidelity with theme colors, master/layout inheritance, and grouped shapes from Google Slides; in PDF—reorder/crop/merge/split/compress/password-protect pages, watermarks, Bates numbering, handwritten signature pad, text recognition (OCR), shapes, annotations sidebar, auto-scroll, grayscale mode, and PNG folder export; and in XML & JSON—full editing with interactive tree, exact line/column syntax validation, indentation checks, and auto-formatting before saving."
                )
            ]
        ),
        ReleaseNoteSection(
            id: "v3.0.2-calendar-day-to-day-auto-sync",
            semanticVersion: "3.0.2",
            versionLabelES: "Versión 3.0.2 — Nueva barra unificada en Vista Rápida y mejoras de calendario",
            versionLabelEN: "Version 3.0.2 — Unified Quick Look Ribbon & Calendar Improvements",
            dateLabelES: "2 dic 2026",
            dateLabelEN: "Dec 2, 2026",
            items: [
                ReleaseNoteItem(
                    id: "quicklook-unified-office-ribbon",
                    icon: "menubar.rectangle",
                    titleES: "Nueva barra unificada estilo Office y hoja blanca en todas las vistas previas",
                    titleEN: "Unified Office-Style Ribbon & Crisp White Paper Across All Quick Previews",
                    summaryES: "Al abrir cualquier archivo con Espacio (PDF, imágenes, Word, Excel, PowerPoint, Markdown, JSON o CSV), ahora encontrás Guardar, Guardar como…, Deshacer/Rehacer, Copiar, Zoom, Tipografía y Tamaño en exactamente la misma posición y con un mismo color identificador de edición. Además, los documentos de Word, Excel, CSV y PowerPoint se muestran siempre sobre papel blanco nítido incluso en Modo Oscuro.",
                    summaryEN: "When previewing any file with Space (PDF, images, Word, Excel, PowerPoint, Markdown, JSON, or CSV), Save, Save As…, Undo/Redo, Copy, Zoom, Font, and Size now stay in the exact same position with one unified editing accent color. Word, Excel, CSV, and PowerPoint documents also always open on crisp white paper—even in Dark Mode."
                ),
                ReleaseNoteItem(
                    id: "quicklook-native-image-editor",
                    icon: "photo.on.rectangle.angled",
                    titleES: "Editor de imágenes completo integrado en Vista Rápida",
                    titleEN: "Full Built-In Image Viewer & Editor in Quick Look",
                    summaryES: "Rotá, volteá, recortá en proporciones listas, cambiá tamaño, ajustá brillo y color, aplicá filtros, agregá texto o marcas de agua, quitá el fondo o extraé texto de la foto con deshacer/rehacer y sin sobrescribir tu archivo hasta que elijas Guardar o Guardar como…",
                    summaryEN: "Rotate, flip, crop to ready-made ratios, resize, adjust brightness and color, apply filters, add text or watermarks, remove backgrounds, or extract text from photos — with full Undo/Redo and without touching the original file until you choose Save or Save As…"
                ),
                ReleaseNoteItem(
                    id: "quicklook-pdf-word-pro-tools",
                    icon: "doc.richtext",
                    titleES: "Word fiel al original y más de 20 herramientas nuevas para PDF y Word",
                    titleEN: "True-to-Original Word Preview & 20+ New Editing Tools for PDF and Word",
                    summaryES: "En Word incorporamos un nuevo lector y editor de alta fidelidad que respeta fuentes, colores, márgenes reales de página, tablas, listas, enlaces e imágenes incrustadas al abrir y guardar, además de estilos de títulos, buscar y reemplazar, interlineado, cambio de mayúsculas, zoom real y exportación a PDF, HTML o Markdown. En PDF podés deshacer y rehacer cambios, agregar notas, sellos, recuadros y censura, gestionar páginas, ver marcadores y leer en modo noche o sepia.",
                    summaryEN: "Word now features a high-fidelity reader and editor that preserves original fonts, colors, exact page margins, tables, lists, hyperlinks, and embedded images when opening and saving—plus heading styles, find & replace, line spacing, text case transforms, smooth zoom, and export to PDF, HTML, or Markdown. In PDF you can undo/redo edits, add notes, stamps, boxes, and redactions, manage pages, browse bookmarks, and switch to night or sepia reading modes."
                ),
                ReleaseNoteItem(
                    id: "quicklook-excel-ppt-md-json-tools",
                    icon: "tablecells.badge.ellipsis",
                    titleES: "Edición avanzada para Excel, CSV, PowerPoint, Markdown y JSON",
                    titleEN: "Upgraded Editing for Excel, CSV, PowerPoint, Markdown, and JSON",
                    summaryES: "En Excel y CSV ahora podés hacer clic y escribir libremente en filas y columnas vacías, conservar fielmente colores, fuentes, tamaños, anchos, bordes y fechas originales al abrir y guardar, evaluar fórmulas rápidas (Suma, Promedio, Mín, Máx), limpiar duplicados y transponer tablas. PowerPoint suma modo presentación, notas del orador, temas, fondos y reordenar diapositivas. Markdown y JSON incorporan vista dividida en vivo, tabla interactiva, validación, comparación con portapapeles y exportación a múltiples formatos.",
                    summaryEN: "In Excel and CSV you can now click and type freely into empty rows and columns while preserving original colors, fonts, sizes, column widths, borders, and dates when viewing and saving—plus calculate quick formulas (Sum, Average, Min, Max), clean duplicates, and transpose tables. PowerPoint adds slideshow mode, speaker notes, themes, slide backgrounds, and slide reordering. Markdown and JSON gain live split preview, table view, validation, clipboard comparison, and multi-format export."
                ),
                ReleaseNoteItem(
                    id: "tap-lid-angle-modulated-door-audio",
                    icon: "door.left.hand.open",
                    titleES: "Sonido de puerta realista modulado en vivo por el ángulo de la pantalla",
                    titleEN: "Angle-Modulated Realistic Door Sound for Your MacBook Lid",
                    summaryES: "Al abrir o cerrar la tapa de tu MacBook, el chirrido y la resonancia cambian continuamente según el ángulo y la velocidad del movimiento — suena grave al cerrar y más agudo al abrir, igual que una puerta real.",
                    summaryEN: "As you open or close your MacBook lid, the door creak pitch and resonance continuously glide with your exact hinge angle and speed — deeper near closed and brighter as it opens, just like a real door."
                ),
                ReleaseNoteItem(
                    id: "notch-calendar-daily-rollover-wake-and-sync-fix",
                    icon: "calendar.badge.clock",
                    titleES: "Sincronización automática día a día y al despertar de reposo en Google Calendar",
                    titleEN: "Automatic Day-to-Day & Wake-From-Sleep Sync for Google Calendar",
                    summaryES: "El calendario del Notch ahora detecta automáticamente el cambio de día a medianoche y el despertar de tu Mac para actualizar tus eventos sin tocar nada. Además, evita quedarse tildado en «Sincronizando Google Calendar…», conserva tus eventos vigentes ante microcortes de red y te avisa con un botón directo si necesitás renovar sesión en MacFileExplorer.",
                    summaryEN: "Notch Calendar now automatically detects midnight day rollovers and Mac wake-from-sleep to refresh your events hands-free. It also prevents getting stuck on \"Syncing Google Calendar…\", preserves today's schedule through brief network hiccups, and shows a direct sign-in button if your Google session in MacFileExplorer needs refreshing."
                )
            ]
        ),
        ReleaseNoteSection(
            id: "v3.0.1-wake-stability-and-github-diagnostics",
            semanticVersion: "3.0.1",
            versionLabelES: "Versión 3.0.1 — Estabilidad al despertar sin batería y reportes de diagnóstico completos",
            versionLabelEN: "Version 3.0.1 — Wake-From-Hibernate Stability & Complete GitHub Diagnostics",
            dateLabelES: "2 dic 2026",
            dateLabelEN: "Dec 2, 2026",
            items: [
                ReleaseNoteItem(
                    id: "taskbar-duplicate-id-crash-and-github-diagnostics",
                    icon: "ladybug.fill",
                    titleES: "Mayor estabilidad al despertar sin batería y reportes de diagnóstico más completos",
                    titleEN: "Wake-From-Hibernate Stability Fix & Richer GitHub Diagnostic Reports",
                    summaryES: "Se corrigió un cierre inesperado poco frecuente al despertar la Mac tras quedarse sin batería cuando macOS restauraba ventanas duplicadas en la Barra de tareas. Además, los reportes hacia GitHub ahora incluyen siempre la hora exacta y el detalle técnico completo de cualquier error fatal.",
                    summaryEN: "Fixed a rare crash when waking your Mac from low-battery hibernation while macOS restored duplicate windows in the Taskbar. GitHub diagnostic reports now also always include exact timestamps and full stack traces for any fatal crash."
                )
            ]
        ),
        ReleaseNoteSection(
            id: "v3.0.0-tap-precision-lid-stability-and-silent-unassigned",
            semanticVersion: "3.0.0",
            versionLabelES: "Versión 3.0.0 — Tap sin avisos vacíos, protección al mover la pantalla y Wizard validado",
            versionLabelEN: "Version 3.0.0 — Silent Unassigned Taps, Lid-Motion Protection & Validated Setup Wizard",
            dateLabelES: "1 dic 2026",
            dateLabelEN: "Dec 1, 2026",
            items: [
                ReleaseNoteItem(
                    id: "tap-lid-sustained-and-silent-none",
                    icon: "hand.tap.fill",
                    titleES: "Tap silencioso sin acción asignada y detección inteligente al mover el monitor",
                    titleEN: "Silent Unassigned Taps & Smart Lid-Motion Protection",
                    summaryES: "Si un gesto de Tap no tiene ninguna acción asignada, ya no muestra avisos ni animaciones. Además, los sonidos de puerta al abrir o cerrar la pantalla ahora solo suenan ante un movimiento sostenido (≥ 10°) y bloquean falsos Taps mientras movés el monitor.",
                    summaryEN: "Unassigned Tap gestures no longer trigger any HUD or Notch notifications. In addition, MacBook lid door sounds now only trigger on sustained lid movement (≥ 10°) and automatically suppress false Tap detections while moving the screen."
                )
            ]
        ),
        ReleaseNoteSection(
            id: "v2.9.0-tap-chassis-knocks-notch-fx-and-lid-effects",
            semanticVersion: "2.9.0",
            versionLabelES: "Versión 2.9.0 — Nuevo menú «Tap» (golpes en el chasis), animaciones transparentes en el Notch y efectos al abrir/cerrar el Mac",
            versionLabelEN: "Version 2.9.0 — New «Tap» Menu (Chassis Knocks), Transparent Notch Animations & Mac Lid Open/Close FX",
            dateLabelES: "1 dic 2026",
            dateLabelEN: "Dec 1, 2026",
            items: [
                ReleaseNoteItem(
                    id: "language-menu-moved-inside-view",
                    icon: "menubar.rectangle",
                    titleES: "Barra de menús más compacta: «Ir» y «Ventana» dentro de «Archivo», e «Idioma» dentro de «Ver»",
                    titleEN: "Cleaner Menu Bar: «Go» & «Window» Inside «File», and «Language» Inside «View»",
                    summaryES: "Se reorganizó la barra superior para que quede más limpia y cómoda: los menús «Ir» y «Ventana» ahora están como submenús dentro de «Archivo», y el selector de «Idioma» dentro de «Ver».",
                    summaryEN: "Reorganized the top menu bar so it stays clean and uncluttered: «Go» and «Window» are now submenus inside «File», and «Language» lives inside «View»."
                ),
                ReleaseNoteItem(
                    id: "tap-notch-animations-and-lid-door-welcome-fx",
                    icon: "sparkles",
                    titleES: "7 animaciones transparentes de «Tap» alrededor del Notch y efectos al abrir/cerrar la pantalla",
                    titleEN: "7 Transparent Floating «Tap» Notch Animations & Funny Door / Welcome FX on Mac Lid",
                    summaryES: "En el menú «Tap» → «Notch y Tapa del Mac…» ahora podés elegir entre 7 animaciones flotantes con fondo transparente que animan el contorno visible del Notch sin bajar ningún recuadro negro (Arcos de impacto lateral, Halo expansivo, Contorno Neón, Chispas estelares, Alas sísmicas, Cometa láser y Orbes flotantes). Además, podés activar efectos en tiempo real al abrir o cerrar el monitor de tu MacBook: 5 sonidos graciosos de puerta y un mensaje de bienvenida animado con efectos especiales.",
                    summaryEN: "In «Tap» → «Notch & Mac Lid FX…» you can now pick from 7 transparent floating animations around the visible Notch rim without dropping a dark slab (Side Impact Arcs, Transparent Pulse Halo, Floating Neon Rim, Floating Star Sparks, Floating Seismic Wings, Orbital Laser Comet, and Floating Glow Orbs). Plus real-time funny door sounds and an animated special-effects welcome when opening or closing the MacBook lid."
                ),
                ReleaseNoteItem(
                    id: "tap-chassis-knock-gestures-menu",
                    icon: "hand.tap.fill",
                    titleES: "Nuevo menú «Tap»: ejecutá acciones golpeando el chasis de tu Mac",
                    titleEN: "New «Tap» Menu: Trigger Actions by Knocking Your Mac Chassis",
                    summaryES: "Se sumó el menú superior «Tap» para configurar 1, 2 o 3 golpes suaves en el chasis del MacBook, distinguiendo entre el lado izquierdo y el derecho (o cualquier lado). Incluye más de 45 acciones (Copiar, Pegar, Deshacer, aceptar/rechazar IA, Capturas, Dictado, Play/Pausa/Volumen, Mission Control, Bloquear pantalla, acoplar ventanas, abrir apps, URLs, Atajos de Apple, comandos de Terminal y acciones nativas de MacFileExplorer), 6 presets rápidos, calibración en vivo de sensibilidad/precisión y protección automática mientras escribís.",
                    summaryEN: "Added the top-level «Tap» menu to trigger actions with 1, 2, or 3 light knocks on your MacBook chassis, distinguishing between the left and right sides (or any side). Includes 45+ actions (Copy, Paste, Undo, AI Accept/Reject, Screenshots, Dictation, Media & Volume, Mission Control, Lock Screen, Window Tiling, Open App/URL, Apple Shortcuts, Shell commands, and native MacFileExplorer tools), 6 quick presets, live sensitivity/precision calibration, and automatic typing protection."
                )
            ]
        ),
        ReleaseNoteSection(
            id: "v2.8.3-notch-playback-styles-meet-alert-stability-and-sizing",
            semanticVersion: "2.8.3",
            versionLabelES: "Versión 2.8.3 — Estilos de botones de reproducción en el «Notch», avisos de Meet estables y ajuste multi-resolución",
            versionLabelEN: "Version 2.8.3 — Customizable Playback Controls in «Notch», Stable Meet Alerts & Multi-Resolution Sizing",
            dateLabelES: "1 dic 2026",
            dateLabelEN: "Dec 1, 2026",
            items: [
                ReleaseNoteItem(
                    id: "notch-transport-styles-alert-hold-and-join-meet-fallback",
                    icon: "play.rectangle.on.rectangle.fill",
                    titleES: "Estilos de botones de reproducción en el «Notch», avisos de Meet estables y apertura garantizada",
                    titleEN: "Customizable Playback Control Styles in «Notch», Stable Meet Alerts & Reliable Join Meet",
                    summaryES: "Ahora los avisos de Meet en el Notch se mantienen visibles 10 segundos sin cerrarse al mover el mouse, el botón «Join Meet» incorpora respaldo automático si Chrome rechaza la apertura directa, se ajustaron los límites de tamaño para cualquier resolución de pantalla y en Configuración del Notch → Apariencia podés elegir entre 4 formatos de botones de Play/Pausa/Siguiente (Clásico, Ancho completo con Play/Pausa grande, Completo con ±15 s o Cápsula de vidrio).",
                    summaryEN: "Meet alerts in the Notch now stay open for a full 10 seconds without collapsing on mouse movement, \"Join Meet\" falls back cleanly if Chrome rejects direct launch, expanded sizes clamp safely on any screen resolution, and Notch Settings → Appearance adds 4 playback button layouts (Classic, Full-Width Play/Pause bar, Full Row with ±15s, or Glass Capsule)."
                )
            ]
        ),
        ReleaseNoteSection(
            id: "v2.8.2-notch-external-taskbar-badges-mailto-and-permissions",
            semanticVersion: "2.8.2",
            versionLabelES: "Versión 2.8.2 — Notch en monitores externos, indicador de monitor en Barra de tareas, «mailto:» a Gmail y guía de permisos",
            versionLabelEN: "Version 2.8.2 — External Display Notch, Taskbar Monitor Indicator, \"mailto:\" Gmail Redirect & Permissions Guide",
            dateLabelES: "1 dic 2026",
            dateLabelEN: "Dec 1, 2026",
            items: [
                ReleaseNoteItem(
                    id: "notch-simulated-top-bezel-on-external-displays",
                    icon: "macbook",
                    titleES: "«Notch» simulado del alto exacto del menú y opción «Solo monitor secundario»",
                    titleEN: "Menu-Bar-Height Simulated Top Notch & \"Secondary Display Only\" Mode",
                    summaryES: "En Configuración del Notch → General podés elegir «Solo monitor secundario (externo)» para ver el Notch únicamente fuera de la Mac, y configurar en monitores sin notch entre «Simular Notch (pegado arriba)» (ajustado exactamente al alto de la barra de menú para no tapar las pestañas de tus apps) o «Píldora flotante (Isla Dinámica)».",
                    summaryEN: "In Notch Settings → General you can now select «Secondary Display Only (External)» to show the Notch exclusively on external monitors, and choose between «Simulate Notch (Top Bezel)» (sized cleanly to the macOS menu bar height so it doesn't overlap app tabs) or «Floating Pill (Dynamic Island)»."
                ),
                ReleaseNoteItem(
                    id: "transparent-macos-permissions-wizard-help-release",
                    icon: "checkmark.shield.fill",
                    titleES: "Guía transparente de cada permiso de macOS en el Asistente inicial, Ayuda y Notas de la versión",
                    titleEN: "Transparent Explanation of Every macOS Permission in Setup Wizard, Help & Release Info",
                    summaryES: "Se sumó el detalle claro de para qué se usa cada permiso que puede pedir la app (Archivos y Carpetas para navegar Escritorio/Documentos/Descargas/USB; Accesibilidad para Barra de tareas, AltTab, «Nueva ventana» y auto-pegado; Grabación de pantalla opcional solo para miniaturas en RAM sin grabar ni guardar capturas; Automatización solo para Finder/Slack/volumen/reproductor; Audio del sistema solo si encendés el Ecualizador 5 bandas; y Calendario de macOS solo si elegís el calendario nativo) dentro del Asistente inicial, Ayuda → Permisos de macOS y esta ventana.",
                    summaryEN: "Added a clear, plain-language breakdown of what every requested macOS permission is used for (Files & Folders for Desktop/Documents/Downloads/USB drives; Accessibility for Taskbar, AltTab, «New Window», and auto-paste; optional Screen Recording only for in-RAM window thumbnails without ever recording or saving captures; Automation only for Finder/Slack/volume/media; System Audio only if you turn on the 5-band Equalizer; and macOS Calendar only if you select native calendar) inside the Setup Wizard, Help → macOS Permissions, and Release Info."
                ),
                ReleaseNoteItem(
                    id: "notch-join-meet-opens-meet-directly",
                    icon: "video.fill",
                    titleES: "El botón «Join Meet» del «Notch» ahora abre Google Meet directamente (no Calendar)",
                    titleEN: "\"Join Meet\" Button in «Notch» Now Opens Google Meet Directly (Not Calendar)",
                    summaryES: "Se mejoró la sincronización de eventos de Google Calendar para extraer el enlace real de cada videollamada desde la ficha del evento y se ajustó el botón «Join Meet» del Notch para abrir siempre Google Meet directamente en Chrome (dejando el botón «Open Calendar» para abrir el calendario).",
                    summaryEN: "Improved Google Calendar event syncing to extract each meeting's real video link from its event details, and ensured the Notch \"Join Meet\" button always opens Google Meet directly in Chrome (leaving \"Open Calendar\" for opening the calendar)."
                ),
                ReleaseNoteItem(
                    id: "taskbar-new-window-context-menu-fix",
                    icon: "plus.rectangle.on.rectangle",
                    titleES: "«Nueva ventana» funcional al hacer clic derecho en Chrome y apps de la Barra de tareas",
                    titleEN: "Working \"New Window\" Right-Click Action for Chrome & Apps in Taskbar",
                    summaryES: "Se corrigió la opción «Nueva ventana» del menú contextual de la Barra de tareas para que apps que ya tienen ventanas abiertas (como Google Chrome, Edge, Brave, Safari, Finder o Terminal) abran realmente una ventana nueva en lugar de solo enfocarse.",
                    summaryEN: "Fixed the \"New Window\" right-click menu action in the Taskbar so apps that already have open windows (such as Google Chrome, Edge, Brave, Safari, Finder, and Terminal) actually open a brand-new window instead of only focusing the existing one."
                ),
                ReleaseNoteItem(
                    id: "taskbar-window-monitor-badge-mac-vs-extended",
                    icon: "display.2",
                    titleES: "Indicador de monitor configurable en la Barra de tareas (posición, íconos y colores)",
                    titleEN: "Customizable Monitor Indicator on Taskbar Buttons (Position, Icons & Colors)",
                    summaryES: "En Configuración de Barra de tareas → Apariencia ahora podés activar el indicador que muestra si cada ventana está en la pantalla de la Mac o en un monitor extendido, y elegir dónde ubicarlo (arriba a la derecha junto al pin, arriba a la izquierda, abajo a la derecha o al lado del nombre), 4 estilos de ícono (Laptop/Monitor, MacBook/Doble pantalla, Etiqueta M/E o Puntos) y 4 esquemas de color (Sutil monocromo por defecto, Azul/Verde, Ámbar/Cian o Índigo/Naranja).",
                    summaryEN: "In Taskbar Settings → Appearance you can now toggle an indicator showing whether each window is on your Mac's built-in screen or an extended monitor, and customize its position (top right next to pin, top left, bottom right, or inline beside title), 4 icon styles (Laptop/Display, MacBook/Dual Display, M/E Badge, or Minimalist Dots), and 4 color palettes (Subtle Monochrome by default, Blue/Green, Amber/Cyan, or Indigo/Orange)."
                ),
                ReleaseNoteItem(
                    id: "tools-mailto-blocker-and-gmail-redirect",
                    icon: "envelope.badge.shield.half.filled",
                    titleES: "Bloquear Apple Mail o abrir en Gmail al hacer clic en «mailto:» (Archivo → Herramientas)",
                    titleEN: "Block Apple Mail or Open in Gmail on \"mailto:\" Links (File → Tools)",
                    summaryES: "En Archivo → Herramientas → Enlaces de correo (mailto:) ahora podés elegir qué pasa cuando hacés clic en un correo o enlace mailto: (en PDFs, navegador o macOS): dejar el comportamiento de macOS, no hacer nada para que deje de abrir la app nativa de Mail, o abrirlo directamente en Gmail (en Chrome o en una pestaña de MacFileExplorer).",
                    summaryEN: "Under File → Tools → Email Links (mailto:) you can now choose what happens when clicking an email address or mailto: link (in PDFs, browsers, or macOS): keep macOS default, do nothing so Apple Mail stops popping up, or open directly in Gmail (in Chrome or a MacFileExplorer tab)."
                ),
                ReleaseNoteItem(
                    id: "notch-join-meet-always-visible-and-settings-preview",
                    icon: "video.fill",
                    titleES: "Botón «Unirse a Meet» siempre visible y vista previa en vivo en Configuración",
                    titleEN: "Always-Visible \"Join Meet\" Button & Live Notification Preview in Settings",
                    summaryES: "Se restauró el botón «Unirse a Meet» en todas las notificaciones de reunión del Notch (incluso cuando el evento no expone el enlace directo en la lista) y se agregó una vista previa en vivo dentro de Configuración de Notch → Calendario y Meet para ver al instante cómo queda la tarjeta con tus ajustes.",
                    summaryEN: "Restored the \"Join Meet\" button on all Notch meeting notifications (even when an event doesn't expose its direct link in the list) and added a live notification preview inside Notch Settings → Calendar & Meet so you can see changes in real time."
                ),
                ReleaseNoteItem(
                    id: "notch-futuristic-meet-drop-animations-and-size-picker-fix",
                    icon: "sparkles.tv",
                    titleES: "4 nuevas animaciones futuristas hacia abajo para avisos de Meet y ajuste limpio de Tamaño en «Notch»",
                    titleEN: "4 New Futuristic Fluid Drop-Down Meet Animations & Clean Size Picker in «Notch»",
                    summaryES: "En Configuración de Notch → Calendario y Meet se sumaron 4 animaciones futuristas con despliegue fluido hacia abajo cuando está por empezar una Meet (Cascada líquida fluida, Escaneo holográfico descendente, Despliegue cuántico con ondas y Cortina Aurora descendente, todas probables en vivo con «Probar alerta Meet») y se corrigió el selector de tamaño del ícono/cápsula para que nunca se recorte.",
                    summaryEN: "Added 4 futuristic fluid drop-down animations for upcoming Meet alerts under Notch Settings → Calendar & Meet (Liquid Glass Cascade, Holographic Scan Drop, Quantum Warp Drop, and Aurora Curtain Drop — all testable live via \"Test Meet Alert\") and fixed the Icon / Pill Size segmented control so labels fit cleanly without clipping."
                ),
                ReleaseNoteItem(
                    id: "notch-music-pill-switches-back-from-calendar",
                    icon: "music.note",
                    titleES: "Cambio en 1 clic de Calendario a Música tocando la cápsula de tu app musical en el «Notch»",
                    titleEN: "1-Click Switch From Calendar Back to Music via the Music App Pill in «Notch»",
                    summaryES: "Mientras estás viendo Google Calendar (o cualquier otro panel del Notch como Volumen, Ecualizador o aviso de Meet), hacer clic en el botón de tu app musical (por ejemplo, «YouTube Music») cambia al instante la vista del Notch de vuelta al reproductor de música. Si ya estás en la música, sigue abriendo la aplicación musical como siempre.",
                    summaryEN: "While viewing Google Calendar (or any other Notch overlay such as Volume, Equalizer, or a Meet alert), clicking your music app pill (such as \"YouTube Music\") immediately switches the Notch back to the music player. When already viewing the music player, clicking it still opens your music app."
                ),
                ReleaseNoteItem(
                    id: "notch-exclusive-meet-alert-card",
                    icon: "video.badge.checkmark",
                    titleES: "Aviso de Meet limpio y exclusivo en el «Notch» (sin recortar la música)",
                    titleEN: "Clean, Full-Card Meet Alert in «Notch» (Without Clipping Music Controls)",
                    summaryES: "Cuando está sonando música y llega una notificación de Meet próxima, el Notch ahora muestra únicamente la tarjeta completa de la reunión (con título, horario, botón destacado «Unirse a Meet», acceso a Calendar y botón «✕» para volver a la música) en lugar de superponerla y cortar el reproductor.",
                    summaryEN: "When music is playing and an upcoming Meet alert triggers, Notch now shows a clean, dedicated full-card meeting notification (with title, schedule, prominent \"Join Meet\" button, Calendar shortcut, and an \"✕\" button to return to music) instead of clipping the music player underneath."
                ),
                ReleaseNoteItem(
                    id: "v270-speed-stability-and-installer-improvements",
                    icon: "checkmark.shield.fill",
                    titleES: "Navegación más rápida, mayor estabilidad y mejoras en el instalador",
                    titleEN: "Faster Folder Navigation, Stability Fixes & Installer Improvements",
                    summaryES: "Se aceleró la apertura y el recorrido de carpetas grandes, se mejoró la estabilidad al copiar o mover archivos, guardar páginas PDF como imagen, usar el ecualizador del Notch, el historial del portapapeles y el foco de ventanas, y se reforzó el instalador y la verificación de descargas para una primera instalación más segura.",
                    summaryEN: "Sped up opening and browsing large folders, improved reliability for file transfers, saving PDF pages as images, the Notch equalizer, clipboard history, and window focus, and strengthened the installer, first-run wizard, and update download verification."
                ),
                ReleaseNoteItem(
                    id: "notch-calendar-icon-styles-positions-and-native-colors",
                    icon: "paintbrush.pointed.fill",
                    titleES: "5 ajustes nuevos para el ícono del Calendario en el «Notch» y colores reales de eventos/Meets",
                    titleEN: "5 New «Notch» Calendar Icon Styles/Positions & Native Calendar Colors for Events/Meets",
                    summaryES: "En Configuración de Notch → Calendario y Meet ahora podés elegir el estilo del botón de Calendario (circular, cápsula del mismo tamaño que «YouTube Music», mosaico con fecha o cápsula con próxima hora), su posición en la barra superior (junto a YouTube Music, centro, derecha o extremo derecho), su tamaño (Pequeño, Mediano o Grande), si mostrar el número del día actual y el contador de eventos, y si usar los mismos colores de eventos y Meets que tenés configurados en tu calendario.",
                    summaryEN: "In Notch Settings → Calendar & Meet you can now customize the Calendar button style (circle, pill matching \"YouTube Music\", date badge tile, or next-event pill), its position in the top bar (next to YouTube Music, center, right, or far right), its size (Small, Medium, or Large), day-number and event-counter badges, plus a toggle to use the exact event and Meet colors configured in your Google Calendar / macOS Calendar."
                ),
                ReleaseNoteItem(
                    id: "notch-calendar-date-time-dedup-fix",
                    icon: "calendar.badge.checkmark",
                    titleES: "Fechas exactas, horarios AM/PM y sin duplicados en el Calendario del «Notch»",
                    titleEN: "Exact Dates, Accurate AM/PM Times & Zero Duplicates in «Notch» Calendar",
                    summaryES: "Se corrigió la lectura de fechas y horarios desde Google Calendar en el Notch: ahora decodifica con exactitud el día, mes y año de cada evento (sin mezclar eventos de otros días en «Hoy»), hereda correctamente AM/PM en rangos como «2:30 – 3:00pm» (mostrando 14:30 – 15:00 en lugar de 02:30 – 15:00) y elimina filas duplicadas.",
                    summaryEN: "Fixed Google Calendar date and time parsing in Notch: it now accurately decodes each event's exact day, month, and year (preventing events from other days from leaking into \"Day\"), properly inherits AM/PM in ranges like \"2:30 – 3:00pm\" (showing 14:30 – 15:00 instead of 02:30 – 15:00), and removes duplicate event cards."
                ),
                ReleaseNoteItem(
                    id: "notch-menu-submenus-stability-fix",
                    icon: "menubar.rectangle",
                    titleES: "Submenús estables en la barra superior mientras suena el «Notch»",
                    titleEN: "Stable Menu Bar Submenus While «Notch» Is Playing",
                    summaryES: "Se corrigió un problema por el cual, mientras el Notch estaba activo reproduciendo música, los submenús desplegados en la barra de menús (como Animación al cambiar de tema, Animación al pausar o Pantallas) se cerraban solos cada segundo al actualizarse el progreso de la canción.",
                    summaryEN: "Fixed an issue where open menu bar submenus (such as Track Change Animation, Pause Animation, or Displays) would close on their own every second while Notch was actively playing music."
                ),
                ReleaseNoteItem(
                    id: "clipboard-history-date-column-and-sorting",
                    icon: "arrow.up.arrow.down.circle",
                    titleES: "Columna Fecha y ordenamiento en el Historial del Portapapeles",
                    titleEN: "Date Column & Sorting in Clipboard History",
                    summaryES: "La lista del Historial del Portapapeles ahora muestra una columna dedicada de Fecha y hora junto a cada elemento copiado, encabezados clicables («Elemento» y «Fecha») para ordenar al instante y un menú «Ordenar» que permite ordenar por Fecha, Contenido, Tipo, Tamaño, Aplicación de origen o Más usados (ascendente o descendente, con opción de mantener fijados arriba).",
                    summaryEN: "The Clipboard History list now displays a dedicated Date & time column next to every copied item, clickable column headers (\"Item\" and \"Date\") for instant sorting, and a \"Sort\" menu supporting Date, Content, Type, Size, Source App, and Most Used (ascending or descending, with an option to keep pinned items on top)."
                ),
                ReleaseNoteItem(
                    id: "notch-google-calendar-and-meet-alerts",
                    icon: "calendar.badge.clock",
                    titleES: "Google Calendar y alertas de Meet integradas en el «Notch» (con 10+ ajustes)",
                    titleEN: "Google Calendar & Live Meet Alerts Built Into «Notch» (With 10+ Settings)",
                    summaryES: "El Notch ahora integra tu Google Calendar (usando tu cuenta de Gmail logueada en MacFileExplorer, más opción de Calendario de macOS) con formato visual estilo Google Calendar (Agenda con barra de color, Línea de tiempo o Compacto) y vista Diaria o Semanal. Al hacer clic abre Google Calendar o tu reunión directamente en Google Chrome, convive de forma inteligente con la música avisando cuando está por empezar una Meet (con sonido, animación superior y botón directo «Unirse a Meet» en 1 clic) y trae más de 10 configuraciones dedicadas en Configuración de Notch → Calendario y Meet.",
                    summaryEN: "Notch now integrates your Google Calendar (using your signed-in Gmail account in MacFileExplorer, plus optional macOS Calendar) in authentic Google Calendar style (Color-striped Agenda, Hourly Timeline, or Compact) with Daily or Weekly views. Clicking opens Google Calendar or meetings directly in Google Chrome, coexists smoothly with playing music by alerting you before a Meet starts (with configurable sound, top animation, and a 1-click \"Join Meet\" button), and includes 10+ dedicated settings under Notch Settings → Calendar & Meet."
                ),
                ReleaseNoteItem(
                    id: "quicklook-interactive-pdf-preview",
                    icon: "doc.richtext",
                    titleES: "Visor PDF interactivo en Vista Rápida: seleccionar texto, copiar/pegar y copiar imágenes",
                    titleEN: "Interactive PDF Preview in Quick Look: Select Text, Copy/Paste & Image Capture",
                    summaryES: "Al previsualizar un PDF con la barra espaciadora ahora contás con un visor completo: podés seleccionar y copiar texto (⌘C), copiar la página entera o todo el texto del PDF, recortar cualquier gráfico o zona del documento como imagen en alta resolución, pegar texto o imágenes (⌘V) sobre la página con Deshacer y Guardar (⌘S), buscar texto (⌘F), hacer zoom, rotar páginas y ver miniaturas laterales.",
                    summaryEN: "Previewing a PDF with Spacebar now opens a rich interactive viewer: select and copy text (⌘C), copy the current page or entire document text, drag-capture any diagram or region as a crisp HD image (or copy the full page as an image), paste text or images (⌘V) onto the page with Undo and Save (⌘S), search text (⌘F), zoom, rotate pages, and toggle page thumbnails."
                ),
                ReleaseNoteItem(
                    id: "taskbar-single-window-focus-multimonitor",
                    icon: "macwindow.on.rectangle",
                    titleES: "Enfoque de una sola ventana en la Barra de tareas y AltTab (multi-monitor)",
                    titleEN: "Single-Window Focus in Taskbar & AltTab (Multi-Monitor)",
                    summaryES: "Al hacer clic en una ventana específica de una app con varias ventanas abiertas (por ejemplo, Chrome en la pantalla de la Mac y en un monitor externo), ahora solo se trae al frente y se enfoca exactamente la ventana que cliqueaste — sin levantar las demás ventanas de esa app en otros monitores y sin moverla jamás de pantalla.",
                    summaryEN: "Clicking a specific window of an app with multiple open windows (such as Chrome across your MacBook screen and an external display) now raises and focuses only the exact window you clicked — without bringing the app's other windows to the front on other monitors and without ever moving it to another display."
                ),
                ReleaseNoteItem(
                    id: "upgrade-dialog-redesign-and-dmg-wizard-installer",
                    icon: "arrow.down.circle.fill",
                    titleES: "Cartel de actualizaciones renovado, instalador en 1 doble clic y acceso directo al Asistente inicial",
                    titleEN: "Redesigned Update Dialog, 1-Double-Click DMG Installer & Quick Re-Run for Setup Wizard",
                    summaryES: "Se rediseñó por completo la ventana de descarga de actualizaciones para que nunca recorte textos ni botones, muestre un resumen limpio de novedades en tu idioma y explique en 2 pasos cómo instalar. Además, se corrigió el arranque automático del Asistente en instalaciones desde cero, se sumó «Instalar MacFileExplorer.command» dentro del .dmg para instalar en un doble clic abriendo el Asistente automáticamente, y ahora podés volver a ejecutar el Asistente cuando quieras desde el menú MacFileExplorer, el ícono de barra superior, Ayuda o Acerca de.",
                    summaryEN: "Completely redesigned the update download window so text and action buttons never clip, showing clean localized highlights and a 2-step install guide. Also fixed automatic Setup Wizard launching on fresh installs, added a double-click \"Instalar MacFileExplorer.command\" installer inside the .dmg that launches the Setup Wizard automatically on fresh installs, and added quick shortcuts to re-run the Setup Wizard anytime from the MacFileExplorer menu, menu bar tray icon, Help, or About."
                ),
                ReleaseNoteItem(
                    id: "notch-music-decoy-blocker",
                    icon: "hand.raised.slash",
                    titleES: "Elegir tu reproductor por defecto al presionar ▶ Play y bloquear Apple Music desde «Notch»",
                    titleEN: "Pick Your Default ▶ Play Music App & Block Apple Music Auto-Launch Inside «Notch»",
                    summaryES: "Ahora podés configurar desde Configuración de Notch (o el menú superior Notch → Reproductor al presionar ▶ Play) qué querés que pase cuando apretás ▶ Play en el teclado o conectás auriculares Bluetooth sin nada abierto: bloquear por completo la apertura automática de Apple Music (0% CPU, estilo Music Decoy) o abrir automáticamente tu reproductor favorito como YouTube Music (app instalada o versión Web), Spotify o cualquier otra app de tu Mac.",
                    summaryEN: "Inside Notch Settings (or the top Notch → Default ▶ Play Music App menu), you can now choose what happens when you press the ▶ Play key or connect Bluetooth headphones with nothing playing: silently block Apple Music from auto-launching (0% CPU, Music Decoy style) or automatically open your preferred player such as YouTube Music (installed app or Web), Spotify, or any other app on your Mac."
                ),
                ReleaseNoteItem(
                    id: "notch-header-volume-and-equalizer",
                    icon: "slider.vertical.3",
                    titleES: "Control de volumen y Ecualizador de sonido de 5 bandas directo en la barra superior del «Notch»",
                    titleEN: "System Volume Control & 5-Band Sound Equalizer Right in the «Notch» Top Bar",
                    summaryES: "Ahora la barra superior del reproductor Notch suma dos botones rápidos junto a la salida de audio: un control de Volumen en tiempo real (con barra deslizable, botón de silencio, ajustes finos y accesos rápidos 25%/50%/75%/100%) y un Ecualizador de sonido de 5 bandas (60 Hz a 12 kHz) con 8 perfiles prearmados (Plano, Graves, Voces, Rock, Pop, Electro, Acústico y Noche) que procesa el audio de tu Mac en vivo sin drivers adicionales.",
                    summaryEN: "The expanded Notch top bar now includes two new quick controls next to audio output: a live System Volume control (interactive slider, 1-click mute, fine step buttons, and 25%/50%/75%/100% quick presets) and a real-time 5-band Sound Equalizer (60 Hz to 12 kHz) with 8 ready-made presets (Flat, Bass, Vocal, Rock, Pop, Electro, Acoustic, and Night) that shapes your Mac's audio live with zero third-party drivers."
                )
            ]
        ),
        ReleaseNoteSection(
            id: "v2.7.0-setup-wizard-tour-notch-customization-bug-reporter",
            semanticVersion: "2.7.0",
            versionLabelES: "Versión 2.7.0 — Asistente de instalación, Tour interactivo, Novedades al actualizar, 10 ajustes nuevos del Notch y Reporte de errores",
            versionLabelEN: "Version 2.7.0 — Setup Wizard, Interactive Tour, Post-Upgrade What's New, 10 New Notch Settings & Built-In Bug Reporter",
            dateLabelES: "27 nov 2026",
            dateLabelEN: "Nov 27, 2026",
            items: [
                ReleaseNoteItem(
                    id: "notch-track-change-and-pause-animations",
                    icon: "forward.fill",
                    titleES: "5 formas de avisar el cambio de tema en el «Notch» + animaciones e ícono «⏸» al pausar",
                    titleEN: "5 Customizable Track-Change Animations + Pause Animations & \"⏸\" Icon in «Notch»",
                    summaryES: "Ahora podés activar o desactivar el aviso al cambiar de canción en el Notch y elegir entre 5 estilos distintos: desplegar hacia abajo, ensancharse a los costados sin bajar, solo hacer un destello de color, cambiar las ondas por el ícono «≫» o un impulso lateral suave. Además, al poner pausa las ondas musicales se cambian por el símbolo «⏸» (configurable) y podés elegir entre 5 animaciones breves de pausa y probar cada una en vivo desde Configuración de Notch.",
                    summaryEN: "You can now turn track-change notifications in Notch on or off and choose from 5 distinct visual styles: Drop Down, Expand Sideways (without dropping downward), Color Pulse Only, Swap Waves to \"≫\", or Slide Nudge. Plus, when you pause playback, the equalizer waves swap to a crisp \"⏸\" pause icon (toggleable) with 5 selectable subtle pause animations — all testable live inside Notch Settings."
                ),
                ReleaseNoteItem(
                    id: "menu-bar-and-bilingual-translation-completeness",
                    icon: "globe",
                    titleES: "Corrección de traducciones en el menú superior y revisión completa Español / Inglés",
                    titleEN: "Top Menu Bar Translation Fix & Complete Spanish / English Localization Audit",
                    summaryES: "Se corrigió el menú superior de la aplicación para que muestre siempre «Ocultar MacFileExplorer» / «Hide MacFileExplorer» y «Salir de MacFileExplorer» / «Quit MacFileExplorer» junto con todos los submenús del sistema (Edición, Ventana, Mover y redimensionar, Autorrelleno y Servicios) en el idioma elegido sin mezclar español e inglés. También se completaron traducciones faltantes en mensajes de error, propiedades de audio, atajos de la Ayuda y permisos de macOS.",
                    summaryEN: "Fixed the top application menu so it always displays «Hide MacFileExplorer» / «Ocultar MacFileExplorer» and «Quit MacFileExplorer» / «Salir de MacFileExplorer», along with all system submenus (Edit, Window, Move & Resize, AutoFill, and Services) in your selected language with zero mixed wording. Also filled in remaining untranslated error messages, audio properties, Help shortcut badges, and macOS permission prompts."
                ),
                ReleaseNoteItem(
                    id: "notch-10-new-customization-settings",
                    icon: "paintpalette.fill",
                    titleES: "10 nuevas opciones de personalización para el reproductor «Notch»",
                    titleEN: "10 New Customization Options for the «Notch» Music Player",
                    summaryES: "En Configuración de Notch → Apariencia y Animaciones (con vista previa en vivo al instante) ahora podés elegir el color de acento (automático de la carátula, color de tu app musical o un color propio), el tipo de animación (Elástico, Fluido, Preciso o Suave), la velocidad de las animaciones (de 0.5× a 2.0×), mostrar u ocultar la tapa del álbum, el nombre del álbum y la insignia de la app, cambiar el estilo del visualizador musical (Barras, Onda, Puntos o Pulso), regular la intensidad del brillo ambiental y la opacidad del fondo (vidrio translúcido o negro puro) y ajustar el tamaño de texto de las letras sincronizadas.",
                    summaryEN: "In Notch Settings → Appearance & Animations (with live instant preview) you can now customize the accent color (auto from album art, music app brand color, or your own custom color), animation style (Bouncy, Fluid, Snappy, or Gentle), animation speed (0.5× to 2.0×), toggle album cover art, album name, and app corner badge, switch between 4 animated visualizer styles (Bars, Wave, Dots, or Pulse), tune ambient glow intensity and background opacity (frosted glass to pure OLED black), and choose the font size for synced karaoke lyrics."
                ),
                ReleaseNoteItem(
                    id: "notch-interactive-youtube-music-progress-seek",
                    icon: "slider.horizontal.below.rectangle",
                    titleES: "Barra de avance clicable en el «Notch» para adelantar o retroceder canciones (incluyendo YouTube Music)",
                    titleEN: "Clickable Progress Bar Seeking in «Notch» (Including YouTube Music)",
                    summaryES: "Ahora podés hacer clic o arrastrar directamente sobre la barra de avance del reproductor Notch para saltar al instante a cualquier momento de la canción que estés escuchando en YouTube Music, Spotify o Apple Music, sin abrir la ventana del reproductor.",
                    summaryEN: "Click or drag directly along the Notch progress bar to jump instantly to any part of the current song in YouTube Music, Spotify, or Apple Music without switching windows."
                ),
                ReleaseNoteItem(
                    id: "onboarding-setup-wizard-guided-tour-and-upgrade-highlights",
                    icon: "sparkles",
                    titleES: "Nuevo asistente de instalación inicial, tour interactivo y novedades destacadas al actualizar",
                    titleEN: "New First-Install Setup Wizard, Interactive Guided Tour & Post-Upgrade What's New Highlights",
                    summaryES: "Al instalar MacFileExplorer por primera vez ahora te guía un asistente claro en 6 pasos para elegir tu idioma, ícono y qué módulos opcionales querés activar (Barra de tareas, AltTab, reproductor Notch, Portapapeles, acceso en la barra superior y Ver Escritorio con ⌘D), con un botón «Instalar por defecto» para empezar al instante en un clic. Luego podés recorrer un tour interactivo con globitos señalando cada zona de la ventana —que podés suspender o cerrar en cualquier momento con un clic o presionando Esc— y volver a abrir ambos cuando quieras desde el menú Ayuda. Además, cada vez que actualices a una nueva versión, la app abrirá automáticamente las Notas de la versión resaltando exactamente qué funciones se agregaron desde la versión que tenías instalada.",
                    summaryEN: "Installing MacFileExplorer for the first time now greets you with a friendly 6-step setup wizard to choose your language, app icon, and which optional modules you want enabled (Taskbar, AltTab, Notch music player, Clipboard History, menu bar tray icon, and View Desktop with ⌘D), plus an «Install by Default» button to start immediately in one click. Afterwards, an interactive guided tour highlights each area of the window with floating callout bubbles that you can suspend or close at any moment (or replay anytime from the Help menu). Plus, whenever you update to a newer version, MacFileExplorer automatically opens Release Notes highlighting every feature added since the version you previously had installed."
                ),
                ReleaseNoteItem(
                    id: "about-bug-report-and-monthly-log-diagnostics",
                    icon: "ladybug.fill",
                    titleES: "Reportar errores e ideas directo desde «Acerca de» + revisión mensual del log interno",
                    titleEN: "Report Bugs & Ideas Right Inside «About» + Monthly Internal Error Check",
                    summaryES: "La ventana «Acerca de MacFileExplorer» ahora incluye una pestaña simple y sin desplazamiento «Reportar error / Idea» (accesible también desde Ayuda → Reportar un error o sugerencia…) con botón «Enviar reporte» siempre visible para contarnos cualquier problema o sugerencia sin tecnicismos. Además, una vez al mes junto a la comprobación de actualizaciones, la app revisa si aparecieron errores nuevos en su registro interno (ocultando siempre tu usuario, nombres de archivos y datos personales) y te avisa para revisarlos y enviarlos en un clic.",
                    summaryEN: "The «About MacFileExplorer» window now features a clean, scroll-free «Report Bug / Idea» tab (also available via Help → Report a Bug or Suggestion…) with an always-visible «Send Report» button so you can share issues or ideas in plain words. Plus, during the monthly update check-in, the app scans its internal error log for new issues (automatically hiding your username, filenames, and personal info) and offers a 1-click option to review and send them."
                )
            ]
        ),
        ReleaseNoteSection(
            id: "v2.6.0-notch-player-taskbar-smart-layout-shortcuts-tools",
            semanticVersion: "2.6.0",
            versionLabelES: "Versión 2.6.0 — Reproductor «Notch», Barra inteligente, Atajos y «Tools» (⌘D)",
            versionLabelEN: "Version 2.6.0 — «Notch» Player, Smart Taskbar, All Shortcuts & «Tools» (⌘D)",
            dateLabelES: "26 nov 2026",
            dateLabelEN: "Nov 26, 2026",
            items: [
                ReleaseNoteItem(
                    id: "notch-music-player-now-playing",
                    icon: "waveform",
                    titleES: "Nuevo reproductor de música «Notch» con animaciones fluidas, YouTube Music, Spotify y letras sincronizadas",
                    titleEN: "New «Notch» Music Player with Fluid Animations, YouTube Music, Spotify & Synced Lyrics",
                    summaryES: "Se incorporó un nuevo menú «Notch» en la barra superior para transformar el Notch de tu MacBook (o la parte superior de cualquier monitor) en un reproductor de música interactivo y elegante sin robarte el foco. Mientras suena música en YouTube Music, Spotify, Apple Music o el navegador, verás la carátula exacta y un ecualizador animado a los costados del Notch, con breves avisos al cambiar de canción. Al pasar el cursor o hacer clic se despliega suavemente con brillo ambiental del color de la portada, controles para pausar o cambiar tema, barra de avance clicable y arrastrable para saltar al instante a cualquier minuto de la canción (también en YouTube Music), cambio rápido de parlantes o auriculares y letras sincronizadas en vivo. Cuando no suena música ofrece accesos directos para volver a abrir tu último reproductor (como YouTube Music), la cruz «✕» cierra y oculta el Notch por completo, y podés personalizar tamaño, estilo de carátula, pantallas y comportamiento desde «Configuración de Notch…».",
                    summaryEN: "Added a new «Notch» menu in the top bar that turns your MacBook's notch (or the top center of any display) into a sleek, interactive music player without stealing focus from your work. While listening on YouTube Music, Spotify, Apple Music, or your browser, exact album artwork and an animated equalizer sit cleanly beside the notch with brief track-change previews. Hover or click to smoothly expand with ambient artwork glow, playback controls, a clickable and draggable progress bar to jump instantly to any part of the song (including YouTube Music), a quick audio output switcher, and live time-synced lyrics. When nothing is playing it offers quick buttons to reopen your last music app (such as YouTube Music), the «✕» button completely closes and hides the Notch, and you can customize size, artwork style, displays, and behavior in «Notch Settings…»."
                ),
                ReleaseNoteItem(
                    id: "taskbar-overflow-shrink-to-fit-vs-scroll",
                    icon: "arrow.right.and.line.vertical.and.arrow.left",
                    titleES: "Barra de tareas con ajuste automático de ancho sin scroll (configurable)",
                    titleEN: "Auto-Shrinking Taskbar Buttons Without Horizontal Scroll (Configurable)",
                    summaryES: "Ahora podés elegir desde el menú Barra de tareas («Ajustar ancho sin scroll horizontal») o desde Configuración de la Barra de tareas cómo comportarse cuando abrís muchas ventanas: el modo automático (por defecto) reduce suavemente el ancho de los botones —y compacta a solo íconos si hay muchísimas— para que todas las apps entren completas a la vista sin cortes ni scroll, o podés volver al scroll horizontal con ancho mínimo fijo cuando prefieras.",
                    summaryEN: "Choose in the Taskbar menu («Auto-Shrink Buttons (No Scroll)») or Taskbar Settings how the bar handles many open windows: the new default mode smoothly shrinks button widths (and automatically collapses to icons-only when very crowded) so every app stays fully visible without clipping or scrolling, or switch back to fixed minimum width with horizontal scroll anytime."
                ),
                ReleaseNoteItem(
                    id: "taskbar-pinned-apps-first-in-pinned-order",
                    icon: "pin.circle.fill",
                    titleES: "Ventanas de apps fijadas primero en la Barra de tareas (con indicador sutil y aviso al arrastrar)",
                    titleEN: "Pinned Apps' Open Windows First in the Taskbar (with Subtle Indicator & Drag Hint)",
                    summaryES: "Ahora podés activar desde el menú Barra de tareas («Apps fijadas primero en la barra (en su mismo orden)») o desde Configuración que las ventanas abiertas de tus apps fijadas aparezcan primero respetando exactamente el orden en que están fijadas (identificadas con un pequeño ícono de pin sutil y un divisor fino antes de las apps no fijadas). Si reordenás un ícono fijado a la izquierda, las ventanas se reacomodan al instante; y si intentás arrastrar una ventana con orden fijo hacia otra app, aparece un breve aviso flotante explicando el motivo con opción de desactivarlo en un clic.",
                    summaryEN: "Toggle «Pinned Apps' Windows First (in Pinned Order)» from the Taskbar menu or Settings to show open windows of your pinned apps first in their exact pinned order, subtly marked with a tiny pin indicator and a slim divider before unpinned apps. Reordering pinned icons on the left updates open windows immediately, and trying to drag a pinned-order window across another app displays a clear floating hint explaining why with a 1-click option to disable the lock."
                ),
                ReleaseNoteItem(
                    id: "taskbar-instant-overlap-resize-on-maximize",
                    icon: "arrow.up.left.and.arrow.down.right",
                    titleES: "Ajuste instantáneo al maximizar ventanas (como Chrome) para no quedar detrás de la Barra de tareas",
                    titleEN: "Instant Window Maximize Adjustment Above the Taskbar (Chrome & All Apps)",
                    summaryES: "Se optimizó por completo el ajuste automático de ventanas superpuestas con la Barra de tareas: al hacer doble clic en la barra de título de Chrome o cualquier otra app para maximizarla (o al soltar un arrastre), la ventana se ajusta casi al instante sobre la barra sin la demora previa de 1 a 2 segundos.",
                    summaryEN: "Significantly accelerated automatic window overlap adjustment above the Taskbar: double-clicking the title bar of Chrome or any other app to maximize (or releasing a window resize/drag) now snaps the window cleanly above the Taskbar almost instantaneously instead of waiting 1–2 seconds."
                ),
                ReleaseNoteItem(
                    id: "taskbar-auto-hide-windowless-document-apps",
                    icon: "eye.slash.fill",
                    titleES: "Barra de tareas sin botones fantasma de Preview y apps de documentos sin ventanas",
                    titleEN: "No More Ghost Buttons in Taskbar for Windowless Preview & Document Apps",
                    summaryES: "Apps de documentos de macOS como Preview (Vista Previa), QuickTime Player, TextEdit, Pages, Numbers y Keynote ahora se ocultan automáticamente de la Barra de tareas apenas cerrás su última ventana, y vuelven a mostrarse normalmente cada vez que abrís un archivo en ellas. Además podés sumar o quitar cualquier otra app con clic derecho («Ocultar cuando no tenga ventanas») o desde Configuración de la Barra de tareas, y hacer clic medio sobre cualquier app sin ventanas para cerrarla directamente (configurable).",
                    summaryEN: "Document-centric macOS apps such as Preview, QuickTime Player, TextEdit, Pages, Numbers, and Keynote now disappear automatically from the Taskbar as soon as their last window closes, while reappearing normally whenever you open a file. You can also add or remove any other app via right-click («Hide When Windowless») or Taskbar Settings, and middle-click any remaining windowless app button to quit it right away (respecting your middle-click setting)."
                ),
                ReleaseNoteItem(
                    id: "file-shortcuts-manager-and-tools-view-desktop",
                    icon: "keyboard",
                    titleES: "Administrador central de atajos y submenú «Herramientas» con «View Desktop Shortcut» (⌘D)",
                    titleEN: "Central Keyboard Shortcuts Manager & «Tools» Submenu with «View Desktop Shortcut» (⌘D)",
                    summaryES: "En el menú Archivo ahora encontrás «Administrar todos los atajos de teclado…» para ver, buscar, activar, personalizar o restablecer todos los atajos de MacFileExplorer (Herramientas, Explorador, Portapapeles Maccy y AltTab) desde una sola ventana con detección automática de conflictos. Además se incorporó el nuevo submenú «Herramientas (Tools)» preparado para futuras utilidades: su primera configuración es «View Desktop Shortcut», que viene activado por defecto con ⌘D para mostrar y poner en foco el Escritorio de tu Mac desde cualquier app (y volver a tus ventanas al pulsarlo de nuevo), con presets rápidos (⌘D, ⌥D, ⌃⌘D, ⇧⌘D, F11) y elección entre modo nativo de macOS o estilo Windows Win+D.",
                    summaryEN: "The File menu now includes «Manage All Keyboard Shortcuts…» so you can search, toggle, customize, and reset every shortcut across MacFileExplorer (Tools, File Explorer, Maccy Clipboard, and AltTab) from one central window with live conflict detection. A new extensible «Tools» submenu was also added under File: its first setting is «View Desktop Shortcut», enabled by default with ⌘D to reveal and focus your Mac Desktop from any app (and press again to return to your windows), complete with quick presets (⌘D, ⌥D, ⌃⌘D, ⇧⌘D, F11) and choice between native macOS Show Desktop or Windows Win+D window hiding."
                ),
                ReleaseNoteItem(
                    id: "unified-feature-settings-naming",
                    icon: "slider.horizontal.3",
                    titleES: "Nombres de configuración unificados por módulo en todos los menús",
                    titleEN: "Unified Settings Naming Across All Feature Menus",
                    summaryES: "Se unificaron los nombres de acceso a las pantallas de configuración en todos los menús y ventanas para mantener coherencia entre funciones: «Clipboard Settings…» / «Configuración del Portapapeles…», «Taskbar Settings…», «AltTab Settings…», «Tools Settings…», «Notch Settings…» y «Send to Drive Settings…».",
                    summaryEN: "Unified settings menu items and window titles across every feature for a consistent experience: «Clipboard Settings…», «Taskbar Settings…», «AltTab Settings…», «Tools Settings…», «Notch Settings…», and «Send to Drive Settings…»."
                ),
                ReleaseNoteItem(
                    id: "help-macos-permissions-and-privacy-guide",
                    icon: "lock.shield.fill",
                    titleES: "Guía transparente de Permisos de macOS y Privacidad en la Ayuda",
                    titleEN: "Transparent macOS Permissions & Privacy Guide in Help",
                    summaryES: "La ventana de Ayuda de MacFileExplorer incorpora una nueva sección «Permisos de macOS» (accesible también desde Ayuda → Permisos de macOS y Privacidad…) donde se explica con claridad para qué función puntual se solicita cada permiso (Archivos y carpetas, Accesibilidad, Grabación de pantalla y Automatización), por qué solo se pide lo mínimo y necesario, qué funciones trabajan sin permisos especiales, qué permisos nunca se piden y el estado actual con accesos directos a Ajustes del Sistema.",
                    summaryEN: "MacFileExplorer Help now includes a dedicated «macOS Permissions» section (also reachable via Help → macOS Permissions & Privacy…) that clearly explains which exact feature needs each permission (Files & Folders, Accessibility, Screen Recording, and Automation), why only the strict minimum is requested, which features require zero special permissions, what permissions are never requested, and live status indicators with direct links to macOS System Settings."
                )
            ]
        ),
        ReleaseNoteSection(
            id: "v2.5.1-kofi-monthly-checkin-start-menu-focus-mono-dark",
            semanticVersion: "2.5.1",
            versionLabelES: "Versión 2.5.1 — Menú Inicio sin robar foco, aviso mensual con actualizaciones + Ko-fi, «Acerca de» renovado e ícono Mono Oscuro",
            versionLabelEN: "Version 2.5.1 — Non-Activating Start Menu, Monthly Update Check-In + Optional Ko-fi Tip, Wider About Window & Dark Mono Default Icon",
            dateLabelES: "26 nov 2026",
            dateLabelEN: "Nov 26, 2026",
            items: [
                ReleaseNoteItem(
                    id: "start-menu-nonactivating-keeps-current-app-focus",
                    icon: "macwindow.badge.plus",
                    titleES: "El botón Inicio ya no trae al frente la ventana de MacFileExplorer",
                    titleEN: "Start Button No Longer Brings MacFileExplorer Window to the Front",
                    summaryES: "Al abrir el Menú Inicio desde la Barra de tareas mientras trabajás en otra aplicación (como Chrome, Slack o tu editor), el Menú Inicio se despliega suavemente encima con el buscador listo para escribir pero manteniendo en primer plano la aplicación donde estabas, sin traer al frente las ventanas de carpetas de MacFileExplorer.",
                    summaryEN: "Clicking the Start button on the Taskbar while working in another app (such as Chrome, Slack, or your editor) now opens the Start Menu smoothly above it with instant search typing while keeping your current app in the foreground, without raising MacFileExplorer folder windows."
                ),
                ReleaseNoteItem(
                    id: "kofi-optional-tip-and-monthly-update-checkin",
                    icon: "heart.circle.fill",
                    titleES: "Propina opcional en Ko-fi y aviso mensual discreto con comprobación de actualizaciones",
                    titleEN: "Optional Ko-fi Tip Support & Non-Invasive Monthly Update Check-In",
                    summaryES: "MacFileExplorer sigue siendo 100% gratuito y sin anuncios. Se sumó una tarjeta con botón de Ko-fi y código QR grande de fácil escaneo (ampliable a 240 px en un clic) tanto en «Acerca de MacFileExplorer» (ahora con ventana más ancha, redimensionable y encabezado horizontal mucho más cómodo de leer) como en «Historial de releases» por si querés dejar una propina voluntaria. Además, el ícono Mono Oscuro pasa a ser el predeterminado de la app y la web, y una vez cada 30 días se muestra un aviso flotante discreto en la esquina inferior derecha que comprueba automáticamente si hay una versión nueva lista para actualizar.",
                    summaryEN: "MacFileExplorer remains 100% free and ad-free. Added an optional Ko-fi tip card with button and a large, easy-to-scan QR code (with 1-click 240 px zoom) in both «About MacFileExplorer» (now wider, resizable, with a spacious horizontal header) and «Release History» in case you want to support development. Dark Mono is now the default app and website icon, and once every 30 days a non-invasive floating corner card automatically checks for new updates right inside the card and can be snoozed or permanently dismissed in one click."
                )
            ]
        ),
        ReleaseNoteSection(
            id: "v2.5.0-office-quicklook-media-actions-taskbar-upgrades",
            semanticVersion: "2.5.0",
            versionLabelES: "Versión 2.5.0 — Editor Office y CSV con selección por arrastre, Vista Rápida libre con Acciones rápidas y Copiar, Barra de tareas avanzada e ícono rojo PDF",
            versionLabelEN: "Version 2.5.0 — Office & CSV Editor with Drag-Select, Free Quick Look with Media Quick Actions & Copy, Advanced Taskbar & Red PDF Icon",
            dateLabelES: "25 nov 2026",
            dateLabelEN: "Nov 25, 2026",
            items: [
                ReleaseNoteItem(
                    id: "quicklook-media-quick-actions-and-copy-bar",
                    icon: "wand.and.stars",
                    titleES: "Acciones rápidas y Copiar directo dentro de la Vista Rápida de imágenes y videos",
                    titleEN: "Quick Actions & Copy Directly Inside Image and Video Previews",
                    summaryES: "Al previsualizar una imagen o un video con Espacio ahora tenés una barra superior con las mismas Acciones rápidas del menú contextual y un botón de Copiar (también con ⌘C). En imágenes podés copiar imagen y archivo en un clic (o elegir solo imagen / solo archivo para pegar directo en chats, documentos o carpetas), eliminar el fondo a PNG transparente, convertir a JPG/PNG, rotar 90° a izquierda/derecha o 180° viendo el resultado al instante, y limpiar metadatos privados. En videos podés copiar el archivo, convertir a MP4, recortar (Trim) con vista previa, eliminar el audio (silenciar) y limpiar metadatos sin salir de la ventana de Vista Rápida.",
                    summaryEN: "When previewing an image or video with Space, you now get a dedicated bar with the exact same Quick Actions from the right-click menu plus a Copy button (and ⌘C shortcut). For images, copy both the image and file in one click (or choose image-only / file-only for chats, documents, or folders), remove the background into a transparent PNG, convert to JPG/PNG, rotate 90° left/right or 180° with instant live refresh, and strip private metadata. For videos, copy the file, convert to MP4, trim with live preview, mute audio, and strip metadata right inside the Quick Look window."
                ),
                ReleaseNoteItem(
                    id: "pdf-distinctive-red-acrobat-style-icon",
                    icon: "doc.richtext.fill",
                    titleES: "Nuevo ícono rojo estilo Acrobat para archivos PDF",
                    titleEN: "New Distinctive Red Acrobat-Style Icon for PDF Files",
                    summaryES: "Los archivos PDF ahora muestran un ícono rojo nítido estilo Acrobat Reader en lugar del ícono azul genérico de Vista Previa de macOS, permitiendo distinguir a simple vista tus documentos PDF de las imágenes PNG/JPG tanto en la lista de archivos como en la barra de Vista Rápida, Propiedades, historial del portapapeles y al arrastrar archivos.",
                    summaryEN: "PDF files now display a crisp, unmistakable red Acrobat-style icon instead of macOS Preview's generic blue icon, making it effortless to tell PDF documents apart from PNG/JPG images at a glance across file lists, the Quick Look header bar, Properties, clipboard history, and file dragging."
                ),
                ReleaseNoteItem(
                    id: "quicklook-free-independent-window-movement",
                    icon: "macwindow.on.rectangle",
                    titleES: "Movimiento libre de la ventana de Vista Rápida fuera de MacFileExplorer y entre monitores",
                    titleEN: "Move Quick Look Preview Freely Outside MacFileExplorer & Across Displays",
                    summaryES: "La ventana de Vista Rápida (Espacio) ahora es completamente independiente de la ventana principal de MacFileExplorer: podés arrastrarla con suavidad desde su barra superior hacia cualquier parte de la pantalla, colocarla al costado del explorador o llevarla a otro monitor sin que se frene ni quede atada a la ventana original, manteniendo todos los atajos (Espacio, Esc y flechas) y recordando su última ubicación.",
                    summaryEN: "The Quick Look preview window (Space) is now fully independent from the main MacFileExplorer window: drag it smoothly by its top bar anywhere on screen, place it side by side next to the explorer, or move it onto another display without getting stuck or tethered to the parent window, while keeping all shortcuts (Space, Esc, and arrow keys) and remembering its last position."
                ),
                ReleaseNoteItem(
                    id: "spreadsheet-mouse-drag-range-selection",
                    icon: "rectangle.dashed",
                    titleES: "Selección de múltiples filas y columnas arrastrando con el mouse en CSV y Excel",
                    titleEN: "Drag-Select Multiple Rows & Columns with the Mouse in CSV & Excel Previews",
                    summaryES: "Dentro de la vista previa y editor de planillas CSV y Excel (.xlsx / .xls) ahora podés hacer clic y arrastrar con el mouse sobre las celdas para seleccionar cualquier bloque rectangular de filas y columnas con desplazamiento automático en los bordes. También podés arrastrar sobre los números de fila (#) para seleccionar varias filas completas o sobre los encabezados de columna (A, B, C…) para seleccionar varias columnas enteras, ver el rango seleccionado (ej. D3:G14) y sus dimensiones junto a Conteo/Suma/Promedio en vivo, copiar directo a Excel o Google Sheets (⌘C) y rellenar el rango pegando un valor (⌘V).",
                    summaryEN: "Inside CSV and Excel (.xlsx / .xls) previews and editors, you can now click and drag with your mouse across cells to select any rectangular block of rows and columns with smooth edge auto-scrolling. You can also drag down row numbers (#) to select multiple entire rows or across column headers (A, B, C…) to select entire columns, see the active range (e.g. D3:G14) and dimensions alongside live Count/Sum/Avg stats, copy cleanly to Excel or Google Sheets (⌘C), and fill the range when pasting a single value (⌘V)."
                ),
                ReleaseNoteItem(
                    id: "taskbar-icons-only-and-compact-minimized-windows",
                    icon: "app.dashed",
                    titleES: "Modo «Solo íconos» y ventanas minimizadas compactas en la Barra de tareas",
                    titleEN: "Icons-Only Mode & Compact Icon-Only Minimized Windows on the Taskbar",
                    summaryES: "Ahora podés configurar fácilmente desde Configuración → Apariencia, el menú superior «Barra de tareas» o con clic derecho directo sobre la barra si querés ver todas las ventanas como «Solo íconos», o bien mantener el título en las ventanas abiertas y compactar únicamente las ventanas minimizadas u ocultas a solo su ícono — ahorrando espacio y dejando más lugar libre para los títulos de las ventanas que estás usando.",
                    summaryEN: "You can now easily choose from Taskbar Settings → Appearance, the top \"Taskbar\" menu, or right-clicking directly on the bar whether to show all windows as \"Icons Only\", or keep titles on open windows while collapsing minimized or hidden windows to icon-only buttons — saving space and giving more room to the windows you are actively using."
                ),
                ReleaseNoteItem(
                    id: "taskbar-drag-hover-spring-load-apps",
                    icon: "hand.point.up.left.and.text",
                    titleES: "Abrir apps desde la Barra de tareas mientras arrastrás un archivo",
                    titleEN: "Open Apps from the Taskbar While Dragging a File",
                    summaryES: "Al arrastrar uno o varios archivos (desde MacFileExplorer, Finder o cualquier otra app), solo tenés que apoyar el puntero sobre una aplicación o ventana de la barra inferior y quedarte quieto 1 segundo: verás una barra de progreso en el botón y automáticamente esa ventana pasará al frente — incluso si estaba minimizada u oculta — sin soltar el archivo, para que puedas subir el cursor y soltarlo directo adentro de esa app.",
                    summaryEN: "While dragging one or more files (from MacFileExplorer, Finder, or any other app), simply hover and hold still for 1 second over any app or window button on the bottom Taskbar: a subtle progress bar fills along the button and that window automatically comes to the front — even if minimized or hidden — without dropping your file, so you can move straight up and drop it right inside that app."
                ),
                ReleaseNoteItem(
                    id: "taskbar-keep-same-app-windows-side-by-side",
                    icon: "rectangle.split.2x1",
                    titleES: "Agrupación lado a lado de ventanas de la misma aplicación en la Barra de tareas",
                    titleEN: "Keep Same-App Windows Side by Side on the Taskbar",
                    summaryES: "Ahora podés activar en un clic (desde clic derecho en la Barra de tareas, el menú superior «Taskbar» o Configuración → General) la opción para mantener siempre juntas y una al lado de la otra todas las ventanas de una misma aplicación — por ejemplo, todas tus ventanas de Chrome. Cada ventana sigue teniendo su propio botón, las ventanas nuevas que abras más tarde se ubican automáticamente al lado de las existentes, las apps web (como Gemini o YouTube Music) se mantienen separadas, y al arrastrar una ventana hacia otra app se mueve todo el grupo junto.",
                    summaryEN: "You can now toggle with one click (from right-clicking the Taskbar, the top \"Taskbar\" menu, or Taskbar Settings → General) keeping all windows of the same application side by side — for example, keeping all your Chrome windows next to each other. Each window keeps its own button, new windows opened later automatically appear right beside existing ones, web apps (like Gemini or YouTube Music) stay distinct, and dragging a window past another app moves its whole group together."
                ),
                ReleaseNoteItem(
                    id: "office-menu-bar-settings-and-send-to-drive",
                    icon: "menubar.dock.rectangle",
                    titleES: "Nuevo menú superior «Office» para configurar edición en Vista Rápida y «Enviar a Drive»",
                    titleEN: "New \"Office\" Menu Bar Menu for Quick Look Editing & \"Send to Drive\" Settings",
                    summaryES: "Se agregó el menú «Office» en la barra superior de MacFileExplorer para centralizar todas las preferencias en un clic: activar o desactivar el modo edición en Vista Rápida, elegir si los documentos abren en Vista original o directo en Editor, habilitar o deshabilitar Word, Excel, PowerPoint y CSV por separado, configurar encabezados fijos y ajuste de texto en planillas, y controlar todo lo relacionado con «Enviar a Drive» (activarlo, elegir cuenta de Google, carpeta destino y si abrir Sheets/Docs/Slides dentro de la app o en Google Chrome externo).",
                    summaryEN: "Added an \"Office\" menu to MacFileExplorer's top menu bar to manage everything in one place: enable or disable editing mode in Quick Look, choose whether documents open in Original View or Quick Editor by default, toggle Word, Excel, PowerPoint, and interactive CSV previews individually, configure frozen CSV headers and text wrapping, and control all \"Send to Drive\" options (enable/disable, default Google account, target folder, and opening Sheets/Docs/Slides inside MacFileExplorer or in external Google Chrome)."
                ),
                ReleaseNoteItem(
                    id: "office-quicklook-libreoffice-editing-toolbar",
                    icon: "doc.richtext.fill",
                    titleES: "Edición rápida tipo Office / LibreOffice al previsualizar Word, Excel (.xlsx y .xls) y PowerPoint",
                    titleEN: "Quick Office / LibreOffice-Style Editing When Previewing Word, Excel (.xlsx & .xls) & PowerPoint",
                    summaryES: "Al tocar Espacio sobre documentos de Word, planillas de Excel (tanto modernas .xlsx como las versiones clásicas .xls, incluyendo exportaciones de bancos y sistemas) o presentaciones de PowerPoint ahora aparece una barra de herramientas práctica para editar sin salir del explorador: cambiar fuente, tamaño, negrita, cursiva, colores, alineación, listas, copiar y pegar texto o celdas, buscar y reemplazar, manejar hojas o diapositivas, editar notas del orador, convertir archivos .xls a .xlsx en un clic y elegir entre Guardar directamente (⌘S) o Guardar copia (⇧⌘S). Además podés alternar en un clic entre el modo Editor y la Vista original.",
                    summaryEN: "Pressing Space on Word documents, Excel spreadsheets (both modern .xlsx and classic .xls files, including bank/ERP table exports), or PowerPoint presentations now opens a handy editing toolbar right inside Quick Look: change font, size, bold, italic, colors, alignment, lists, copy and paste text or cells, find and replace, switch sheets or slides, edit speaker notes, convert .xls files to .xlsx in one click, and choose between Save (⌘S) or Save Copy (⇧⌘S). You can also toggle between Editor mode and Original View in one click."
                ),
                ReleaseNoteItem(
                    id: "interactive-csv-spreadsheet-preview",
                    icon: "tablecells.fill",
                    titleES: "Visor y editor interactivo de archivos CSV y TSV en Vista Rápida",
                    titleEN: "Interactive CSV & TSV Spreadsheet Viewer and Editor in Quick Look",
                    summaryES: "Los archivos CSV y TSV ahora se abren como una planilla interactiva completa sin necesidad de abrir otra aplicación: detecta automáticamente el separador (coma, punto y coma, tabulador o barra), congela los encabezados, permite filtrar filas en vivo, ordenar haciendo clic en cualquier columna, editar celdas con barra de valor, seleccionar rangos para copiar y pegar directo en Excel o Google Sheets, agregar o quitar filas y columnas, ver suma y promedio de lo seleccionado y guardar cambios o guardar una copia.",
                    summaryEN: "CSV and TSV files now open as a full interactive spreadsheet without launching another app: it automatically detects delimiters (comma, semicolon, tab, or pipe), freezes headers, filters rows live, sorts by clicking any column, lets you edit cells with a formula/value bar, copy and paste cell ranges directly to Excel or Google Sheets, insert or delete rows and columns, inspect live sum/average stats on selected numbers, and save changes or save a copy."
                ),
                ReleaseNoteItem(
                    id: "send-to-drive-auto-open-google-editors",
                    icon: "icloud.and.arrow.up.fill",
                    titleES: "«Enviar a Drive» automático con apertura en MacFileExplorer o Google Chrome externo",
                    titleEN: "Automatic \"Send to Drive\" Opening in MacFileExplorer or External Google Chrome",
                    summaryES: "Tanto desde Vista Rápida como haciendo clic derecho sobre cualquier archivo podés elegir «Enviar a Drive»: usa tu cuenta de Gmail conectada para subir automáticamente el archivo a la carpeta de Drive que elijas (incluso al volver a subir archivos varias veces seguidas sin abrir ventanas del Finder) y lo abre directo en Google Sheets, Docs o Slides. Si elegís «Google Chrome externo», el progreso y el aviso de apertura se muestran de forma discreta en la barra de estado inferior del Explorador sin mover la lista de archivos, y el documento se abre directo en una pestaña nueva de Chrome externo con tu misma cuenta.",
                    summaryEN: "From both Quick Look and the right-click menu on any file, choose \"Send to Drive\" to use your connected Gmail account to upload the file straight to your chosen Drive folder (reliably across repeated uploads without ever popping up Finder dialogs) and open it right away in Google Sheets, Docs, or Slides. When \"External Google Chrome\" is selected, upload progress and completion status appear neatly in the bottom status bar of your Explorer without shifting the file list, and the document opens straight in a new external Chrome tab under your same Google account."
                ),
                ReleaseNoteItem(
                    id: "taskbar-top-divider-and-5-visual-settings",
                    icon: "paintbrush.pointed.fill",
                    titleES: "Línea divisoria superior opcional y 5 nuevos ajustes visuales para la Barra de tareas",
                    titleEN: "Optional Top Divider Line & 5 New Visual Appearance Controls for the Taskbar",
                    summaryES: "En Configuración de la barra → Apariencia ahora podés activar o desactivar la línea divisoria que aparece arriba de la barra y personalizar 5 detalles visuales más en tiempo real: elegir entre barra acoplada al borde o Isla flotante redondeada, cambiar el material de fondo (Vidrio esmerilado, Cristal translúcido o Sólido), elegir el estilo de los botones (Tarjeta, Píldora o Sin borde), cambiar la forma del indicador de ventana activa (Píldora, Barra completa, Punto u Oculto) y personalizar su color entre 6 tonos.",
                    summaryEN: "In Taskbar Settings → Appearance you can now show or hide the top divider line above the taskbar and customize 5 additional visual details live: switch between Edge-to-Edge or rounded Floating Island bar style, choose the background material (Frosted Glass, Crystal Translucent, or Solid Matte), pick the window button shape (Card, Pill, or Borderless), customize the active window indicator style (Pill, Full Bar, Dot, or Hidden), and pick from 6 active indicator accent colors."
                )
            ]
        ),
        ReleaseNoteSection(
            id: "v2.0.0-start-menu-animations-instant-navigation-bilingual",
            semanticVersion: "2.0.0",
            versionLabelES: "Versión 2.0.0 — 8 animaciones en el Menú Inicio, carpetas instantáneas y traducción total",
            versionLabelEN: "Version 2.0.0 — 8 Start Menu Animations, Instant Folder Switching & Full Bilingual Polish",
            dateLabelES: "25 nov 2026",
            dateLabelEN: "Nov 25, 2026",
            items: [
                ReleaseNoteItem(
                    id: "start-menu-8-animations-and-instant-delay",
                    icon: "sparkles.rectangle.stack",
                    titleES: "8 animaciones y velocidad ajustable para el Menú Inicio (incluye modo 0 ms instantáneo)",
                    titleEN: "8 Start Menu Opening Animations & Adjustable Speed (Including 0 ms Instant Mode)",
                    summaryES: "Ahora podés elegir entre 8 formas distintas de desplegar el Menú Inicio: 4 estilos clásicos iguales a las vistas previas de la barra (Suave, Desde la barra, Rebote elástico y Giro 3D), 2 estilos profesionales (Cortina ejecutiva y Enfoque Spotlight) y 2 divertidos (Gelatina y Genio giratorio). Además podés regular la duración del despliegue con un control deslizante o elegir 0 ms para que abra al instante sin animación, con vista previa en vivo y botón «Probar ahora» desde Configuración de la barra o haciendo clic derecho sobre el botón Inicio.",
                    summaryEN: "Choose from 8 different ways to open the Start Menu: 4 classic styles matching the taskbar hover previews (Smooth Fade, Rise from Bar, Elastic Pop, and 3D Hinge), 2 professional styles (Executive Curtain and Spotlight Focus), and 2 fun styles (Jelly Bounce and Genie Twirl). You can also fine-tune the opening speed with a slider or pick 0 ms for an instant opening with zero animation — complete with live preview cards and a Test Now button in Taskbar Settings or by right-clicking the Start button."
                ),
                ReleaseNoteItem(
                    id: "instant-cached-folder-switching-no-loading-flash",
                    icon: "bolt.horizontal.circle.fill",
                    titleES: "Cambio instantáneo entre carpetas ya visitadas (sin pantalla de carga)",
                    titleEN: "Instant Switching Between Revisited Folders (Zero Loading Flash)",
                    summaryES: "Al moverte entre carpetas que ya habías abierto, ahora se muestran al instante sin que parpadee el indicador de «Cargando…» ni la pantalla de espera. Además se mejoró el arranque, se aceleró la búsqueda de duplicados y se optimizó el reconocimiento de texto en fotos para responder en milisegundos en cualquier Mac con Apple Silicon (M1, M2, M3 y M4).",
                    summaryEN: "Switching back to folders you already visited now renders instantaneously with zero 'Loading…' spinner flash. Startup, duplicate detection, and image text search were also tuned to respond in milliseconds across all Apple Silicon Macs (M1, M2, M3, and M4)."
                ),
                ReleaseNoteItem(
                    id: "bilingual-menus-context-menus-polish",
                    icon: "globe",
                    titleES: "Traducción completa Español / Inglés en todos los menús, submenús y menús contextuales",
                    titleEN: "Complete Spanish / English Localization Across All Menus, Submenus & Context Menus",
                    summaryES: "Se revisaron y tradujeron todos los menús superiores nuevos (Ícono de la aplicación, Barra de tareas, Animaciones, AltTab y Portapapeles), los menús contextuales (Abrir en Vista Previa, Acciones rápidas y opciones de resolución), los mensajes de error de archivos y los títulos de ventanas abiertas para que cambien en vivo entre Español e Inglés.",
                    summaryEN: "Audited and translated all new top-bar menus and submenus (App Icon, Taskbar, Animations, AltTab, and Clipboard), context menus (Open in Preview, Quick Actions, and resolution options), file operation error messages, and open window titles so everything updates live between Spanish and English."
                ),
                ReleaseNoteItem(
                    id: "fix-taskbar-notification-badge-animations",
                    icon: "bell.badge.fill",
                    titleES: "Corrección en las animaciones de notificaciones de la barra de tareas",
                    titleEN: "Fixed Taskbar Notification Badge Animations",
                    summaryES: "Se corrigió un problema que hacía que los globos rojos de notificaciones (como Slack, Mail o WhatsApp) aparecieran fijos sin reproducir su animación elegida. Ahora los 6 estilos (Salto, Campana, Latido, Destello, Onda expansiva y Bamboleo) vuelven a animarse con fluidez en las tres frecuencias (Periódica, Continua y Solo al llegar) manteniendo 0% de CPU en reposo.",
                    summaryEN: "Fixed an issue where red notification badges (such as Slack, Mail, or WhatsApp) appeared static instead of playing their selected animation. All 6 animation styles (Bounce, Bell Shake, Heartbeat, Glow Flash, Ripple Wave, and Swing Float) now animate smoothly across all three cadences (Periodic, Continuous, and Once on arrival) while keeping idle CPU usage at 0%."
                ),
                ReleaseNoteItem(
                    id: "start-button-brain-icon-names",
                    icon: "brain.head.profile",
                    titleES: "Íconos Brain simplificados para el botón Inicio",
                    titleEN: "Simplified Brain Icons for the Start Button",
                    summaryES: "Las tres opciones de ícono de cerebro para el botón Inicio de la barra de tareas ahora aparecen de forma más clara y directa como Brain, Brain Mono y Brain Sello tanto en Configuración → Apariencia como en el menú superior y el menú contextual.",
                    summaryEN: "The three brain icon options for the taskbar Start button now appear cleanly and directly as Brain, Brain Mono, and Brain Badge across Appearance settings, the top menu, and the right-click context menu."
                ),
                ReleaseNoteItem(
                    id: "legal-disclaimer-about-notice",
                    icon: "shield.lefthalf.filled",
                    titleES: "Aviso legal en «Acerca de MacFileExplorer»",
                    titleEN: "Legal Disclaimer in About MacFileExplorer",
                    summaryES: "Se incorporó un aviso legal breve y claro en la ventana «Acerca de MacFileExplorer» detallando los términos de uso bajo responsabilidad propia y la exención de responsabilidad ante errores del sistema, pérdida de datos o daños.",
                    summaryEN: "Added a concise, clear legal disclaimer inside the About MacFileExplorer window outlining the as-is terms of use and limitation of liability regarding system errors, data loss, or damages."
                )
            ]
        ),
        ReleaseNoteSection(
            id: "v1.8.1-apple-silicon-performance-and-app-icons",
            semanticVersion: "1.8.1",
            versionLabelES: "Versión 1.8.1 — Optimización Apple Silicon y 5 íconos seleccionables",
            versionLabelEN: "Version 1.8.1 — Apple Silicon Optimization & 5 Selectable App Icons",
            dateLabelES: "24 nov 2026",
            dateLabelEN: "Nov 24, 2026",
            items: [
                ReleaseNoteItem(
                    id: "apple-silicon-idle-cpu-optimization",
                    icon: "bolt.circle.fill",
                    titleES: "Consumo de CPU casi nulo en reposo y mayor eficiencia en procesadores Apple Silicon (M1/M2/M3/M4)",
                    titleEN: "Near-Zero Idle CPU Usage & Higher Efficiency on Apple Silicon (M1/M2/M3/M4)",
                    summaryES: "Se optimizó el consumo en segundo plano para que MacFileExplorer permanezca prácticamente en reposo cuando no estás interactuando: las ventanas de configuración ahora detienen sus vistas previas animadas apenas se cierran, el análisis automático de texto en imágenes corre suavemente en núcleos de eficiencia sin provocar recargas repetidas de carpetas, y la barra de tareas evita redibujos y consultas repetitivas al sistema.",
                    summaryEN: "Background activity has been deeply optimized so MacFileExplorer stays nearly idle when you are not interacting with it: settings windows stop all live preview animations the instant they close, automatic image text indexing runs gently on efficiency cores without triggering folder reload loops, and the taskbar eliminates redundant redraws and system queries."
                ),
                ReleaseNoteItem(
                    id: "selectable-macos-app-icons-5-styles",
                    icon: "app.badge.checkmark",
                    titleES: "4 nuevos íconos para MacFileExplorer y selector de ícono en macOS",
                    titleEN: "4 New MacFileExplorer Icons & macOS App Icon Picker",
                    summaryES: "Ahora podés elegir entre 5 íconos distintos para que MacFileExplorer se muestre en el Dock de macOS, ⌘+Tab, la Barra de tareas y AltTab: Clásico, Estilo macOS (azul nativo), Mono Oscuro, Mono Claro y Capas Cristal. Cambialo al instante desde el menú MacFileExplorer → Ícono de la aplicación, desde Acerca de MacFileExplorer o en Configuración de la barra de tareas → Apariencia.",
                    summaryEN: "Choose from 5 distinct icons for MacFileExplorer across the macOS Dock, ⌘+Tab, Taskbar, and AltTab: Classic, macOS Style (native Apple blue), Dark Mono, Light Mono, and Glass Layers. Switch instantly from MacFileExplorer → App Icon, About MacFileExplorer, or Taskbar Settings → Appearance."
                )
            ]
        ),
        ReleaseNoteSection(
            id: "v1.8.0-windows-style-taskbar",
            semanticVersion: "1.8.0",
            versionLabelES: "Versión 1.8.0 — Barra de tareas estilo Windows, Menú Inicio y Selector AltTab",
            versionLabelEN: "Version 1.8.0 — Windows-Style Taskbar, Start Menu & AltTab Window Switcher",
            dateLabelES: "24 nov 2026",
            dateLabelEN: "Nov 24, 2026",
            items: [
                ReleaseNoteItem(
                    id: "taskbar-hover-preview-4-animations",
                    icon: "dock.arrow.up.rectangle",
                    titleES: "4 animaciones seleccionables para la vista previa de ventanas en la barra",
                    titleEN: "4 Selectable Hover Window Preview Animations on the Taskbar",
                    summaryES: "Ahora podés elegir cómo aparece y se oculta la vista previa al pasar el cursor por un botón de la barra de tareas entre 4 estilos: Suave (fundido y elevación), Desde la barra (emerge directamente desde el borde superior de la barra y vuelve a guardarse dentro de ella), Rebote elástico y Giro 3D. Podés probarlos y elegir el tuyo en vivo desde Configuración de la barra de tareas → Apariencia → Vista previa al pasar el cursor o desde el menú Barra de tareas → Tema y tamaño.",
                    summaryEN: "You can now choose how the hover window preview enters and exits on the taskbar from 4 styles: Smooth Fade, Rise from Bar (slides straight out of the top edge of the taskbar and retracts back into it), Elastic Pop, and 3D Tilt. Preview all 4 styles live and switch anytime from Taskbar Settings → Appearance → Hover Window Previews or the Taskbar → Theme & Size menu."
                ),
                ReleaseNoteItem(
                    id: "taskbar-smooth-hover-preview-fixed-size",
                    icon: "rectangle.on.rectangle.angled",
                    titleES: "Vistas previas de la barra más rápidas, con tamaño fijo y transiciones suaves",
                    titleEN: "Faster Taskbar Hover Previews with Fixed Size & Smooth Transitions",
                    summaryES: "Las miniaturas al pasar el cursor por la barra de tareas ahora calculan su tamaño definitivo antes de abrirse para que la tarjeta nunca salte ni cambie de tamaño al cargarse la imagen. Además precargan la captura apenas apoyás el cursor, mantienen miniaturas listas al cambiar de ventana y aplican aparición suave, deslizamiento entre botones y fundido progresivo al actualizar la imagen.",
                    summaryEN: "Taskbar hover thumbnails now lock their exact final size before appearing so the preview card never jumps or resizes when the screenshot finishes loading. Captures also prefetch the instant your pointer enters a button, pre-warm on focus switches, and animate smoothly with fade-in entrance, gliding between buttons, and crossfade updates."
                ),
                ReleaseNoteItem(
                    id: "taskbar-windowless-apps-and-stable-order",
                    icon: "pin.square.fill",
                    titleES: "Apps abiertas sin ventanas (como VS Code) y orden fijo al minimizar/restaurar",
                    titleEN: "Running Windowless Apps (e.g. VS Code) & Fixed Order on Minimize/Restore",
                    summaryES: "La barra de tareas ahora muestra también las apps que siguen abiertas en macOS aunque hayas cerrado su última ventana (como Visual Studio Code, Terminal o Numbers, al igual que el Dock original), con clic directo para abrir ventana y opción para activar o desactivar esto en Configuración → General. Además se reforzó el orden de botones para que minimizar, restaurar o cambiar pestañas mantenga siempre cada app en su posición original sin mandarla al final.",
                    summaryEN: "The taskbar now also shows macOS apps that remain running even after closing their last window (such as Visual Studio Code, Terminal, or Numbers, just like the native Dock) with one-click window reopen and a toggle in Settings → General. Button ordering was also hardened so minimizing, restoring, or switching tabs always keeps each app in its exact original slot instead of moving it to the end."
                ),
                ReleaseNoteItem(
                    id: "taskbar-notification-badge-animations",
                    icon: "bell.badge.fill",
                    titleES: "6 animaciones configurables y detección mejorada de notificaciones en la barra",
                    titleEN: "6 Configurable Notification Animations & Enhanced Badge Detection",
                    summaryES: "Cuando una app recibe una notificación (como el globo rojo de Slack, WhatsApp, Mail o apps web PWA), ahora se detecta combinando el Dock de macOS, LaunchServices y el contador de título en PWAs/mensajería, y podés elegir entre 6 animaciones desde Configuración → Apariencia o el menú superior: Salto, Campana, Latido, Destello, Onda expansiva y Bamboleo (o dejarlo sin animación). Incluye vista previa en vivo y selector de frecuencia, pausándose al entrar a leer la app.",
                    summaryEN: "When an app receives a notification (such as a red badge on Slack, WhatsApp, Mail, or web PWAs), detection now combines the macOS Dock, LaunchServices, and unread title counters for PWAs/messaging apps. Choose from 6 animations in Taskbar Settings → Appearance or the top menu: Bounce, Bell Shake, Heartbeat, Glow Flash, Ripple Wave, and Swing Float (or None), with live previews and configurable cadence that pauses automatically when you focus the app."
                ),
                ReleaseNoteItem(
                    id: "alttab-window-switcher-full-preview",
                    icon: "rectangle.stack.fill",
                    titleES: "Selector de ventanas AltTab en el nuevo menú superior «AltTab»",
                    titleEN: "AltTab Window Switcher in New Top Menu «AltTab»",
                    summaryES: "Ahora podés activar un selector ultrarrápido estilo Alt+Tab de Windows desde su propio menú superior «AltTab» (desactivado de fábrica). Muestra cada ventana abierta por separado incluso si son de la misma app, incluye minimizadas, ocultas y de otros escritorios (Spaces) con etiquetas claras, ofrece vista previa a tamaño completo encima del resto, 3 estilos (Miniaturas, Íconos o Lista de títulos) con tamaño automático, búsqueda rápida y hasta 5 atajos personalizables (⌥⇥ y ⌥` por defecto).",
                    summaryEN: "Enable an ultra-fast Windows-style Alt+Tab switcher from its own top menu «AltTab» (off by default). Lists every individual open window even within the same app, includes minimized, hidden, and other-Space windows with clear badges, displays a full-size preview above other windows, supports 3 auto-sized styles (Thumbnails, App Icons, or Compact Titles List), instant search, and up to 5 customizable shortcuts (⌥⇥ and ⌥` by default)."
                ),
                ReleaseNoteItem(
                    id: "taskbar-window-buttons-and-start-menu",
                    icon: "dock.rectangle",
                    titleES: "Barra de tareas estilo Windows en el nuevo menú superior «Barra de tareas»",
                    titleEN: "Windows-Style Taskbar in New Top Menu «Taskbar»",
                    summaryES: "Ahora podés activar o desactivar desde el menú superior una barra inferior con un botón individual por cada ventana abierta, apertura y cambio de foco al instante (incluyendo WhatsApp y apps web PWA), miniaturas en vivo al pasar el cursor, aplicaciones fijadas y un Menú Inicio con buscador, recientes y lista alfabética. Viene desactivada de fábrica, podés elegir si arranca encendida por defecto y evita que macOS duerma la app mientras la barra esté activa.",
                    summaryEN: "Turn on an optional Windows-style bottom bar from the new top menu with one button per open window, instant app switching (including WhatsApp and web PWAs), live hover thumbnails, pinned apps, and a searchable alphabetical Start Menu. Starts disabled by default with a setting to enable on launch, and prevents macOS App Nap from pausing the bar."
                ),
                ReleaseNoteItem(
                    id: "taskbar-multimonitor-spaces-mouse-controls",
                    icon: "display.2",
                    titleES: "Multimonitor (hasta 5 pantallas), Spaces, reordenamiento y controles rápidos",
                    titleEN: "Multi-Monitor (up to 5 Displays), Spaces, Reordering & Mouse Controls",
                    summaryES: "Muestra una barra independiente en cada monitor conectado (o unifica todas las ventanas en una sola barra), se actualiza automáticamente al cambiar de escritorio virtual (Spaces), permite arrastrar botones para reordenarlos o agruparlos por app, minimiza al volver a hacer clic en la ventana activa, cierra con clic central y redimensiona ventanas que tapen la barra.",
                    summaryEN: "Displays an independent bar on each connected screen (or unifies all windows into one bar), stays in sync with macOS Spaces, supports drag-to-reorder or grouping by app, minimizes on clicking the active window, closes on middle-click, and auto-resizes overlapping windows."
                ),
                ReleaseNoteItem(
                    id: "taskbar-safe-dock-and-emergency-restore",
                    icon: "arrow.uturn.backward.circle.fill",
                    titleES: "Personalización visual, 12 íconos de Inicio (incluidos monocromáticos nativos) y gestión segura del Dock",
                    titleEN: "Visual Customization, 12 Start Icons (Including Native Monochrome Variants) & Safe Dock Management",
                    summaryES: "Elegí el ícono del botón Inicio entre 12 opciones predefinidas (cuadrícula estilo Windows, Apps de macOS, Apple, MacFileExplorer color y 3 estilos modernos en blanco con espacio negativo, Brain color y 2 estilos monocromáticos tipo macOS, cuadrícula 3×3 y Comando ⌘) con animación táctil de zoom al pasar el cursor, desde Apariencia, el menú superior o con clic derecho sobre el botón. Además podés ajustar tamaño, fuente, transparencia, tema claro/oscuro, solo íconos y apps excluidas, manteniendo tu Dock original intacto con botón de restauración de emergencia.",
                    summaryEN: "Pick your Start button icon from 12 built-in presets (Windows-style grid, official macOS Apps, Apple, MacFileExplorer full color plus 3 modern monochrome negative-space styles, Brain full color plus 2 native-style monochrome variants, 3×3 grid, and Command ⌘) with a subtle hover scale animation, from Settings, the top menu, or by right-clicking the Start button. Also customize height, font, transparency, light/dark theme, icon-only mode, and excluded apps, while keeping your original macOS Dock untouched with Emergency Restore."
                )
            ]
        ),
        ReleaseNoteSection(
            id: "v1.7.0-ocr-cache-manager-help",
            semanticVersion: "1.7.0",
            versionLabelES: "Versión 1.7.0 — Índice OCR en Background, Gestor de Caché y Ayuda",
            versionLabelEN: "Version 1.7.0 — Background OCR Index, Cache Manager & Help Guide",
            dateLabelES: "18 nov 2026",
            dateLabelEN: "Nov 18, 2026",
            items: [
                ReleaseNoteItem(
                    id: "interactive-help-guide",
                    icon: "questionmark.circle.fill",
                    titleES: "Guía completa y Ayuda interactiva en el menú Help",
                    titleEN: "Complete Interactive Help & User Guide in Help Menu",
                    summaryES: "El menú superior Ayuda / Help ahora abre una guía navegable y buscable basada en todos los releases: funciones destacadas, catálogo completo, explicación del menú lateral y del buscador avanzado con OCR, tabla de todos los atajos de teclado y todas las configuraciones disponibles.",
                    summaryEN: "The top Help menu now opens a searchable interactive guide built from all releases, covering highlighted & full features, sidebar & OCR search explanations, complete keyboard/mouse shortcuts, and all available settings."
                ),
                ReleaseNoteItem(
                    id: "hidden-cache-manager-file-menu",
                    icon: "internaldrive.fill",
                    titleES: "Gestor de caché oculta (.macfileexplorer) en el menú Archivo",
                    titleEN: "Hidden Cache Manager (.macfileexplorer) in File Menu",
                    summaryES: "Desde Archivo → Caché oculta (.macfileexplorer)… podés ver cuántos archivos ocultos de caché existen (índices de carpetas, miniaturas e OCR), cuánto espacio ocupan en total y borrarlos todos con un clic para regenerarlos limpios.",
                    summaryEN: "From File → Hidden Cache (.macfileexplorer)… you can see how many hidden cache files exist (folder indexes, thumbnails, and OCR), their total disk usage, and delete all of them in one click to regenerate cleanly."
                ),
                ReleaseNoteItem(
                    id: "ocr-background-folder-cache",
                    icon: "text.viewfinder",
                    titleES: "Indexación OCR automática en segundo plano (máx. 5 MB por carpeta)",
                    titleEN: "Background OCR Image Indexing (max 5 MB per folder)",
                    summaryES: "Al abrir una carpeta, las imágenes se analizan silenciosamente en segundo plano y su texto se guarda comprimido en un índice oculto (tope estricto de 5 MB por carpeta). Así la búsqueda dentro de imágenes del buscador avanzado devuelve coincidencias al instante y muestra resultados en vivo mientras escanea imágenes nuevas.",
                    summaryEN: "When opening a folder, images are quietly indexed in the background and saved in a compressed hidden cache capped at 5 MB per folder. Content search in Advanced Search now returns instant matches and streams live results for new images."
                )
            ]
        ),
        ReleaseNoteSection(
            id: "v1.6.0-address-bar-bg-remove-ocr",
            semanticVersion: "1.6.0",
            versionLabelES: "Versión 1.6.0 — Barra Editable, Eliminar Fondo (PNG) y OCR Preciso",
            versionLabelEN: "Version 1.6.0 — Editable Address Bar, Remove Background & Enhanced OCR",
            dateLabelES: "17 nov 2026",
            dateLabelEN: "Nov 17, 2026",
            items: [
                ReleaseNoteItem(
                    id: "editable-breadcrumb-address-bar",
                    icon: "chevron.right.2",
                    titleES: "Barra de direcciones editable estilo Windows Explorer",
                    titleEN: "Windows Explorer-style Editable Address Bar",
                    summaryES: "Ahora podés hacer clic sobre el último segmento de la ruta o en cualquier espacio de la barra de direcciones (además de ⌘L) para escribir o pegar directamente rutas como ~/Documents/Proyectos con auto-selección, autocompletado con Tab y flechas › para saltar entre subcarpetas.",
                    summaryEN: "Click the current path segment or empty bar area (as well as ⌘L) to type or paste paths like ~/Documents/Projects with auto-selection, Tab folder autocompletion, and clickable › chevron menus."
                ),
                ReleaseNoteItem(
                    id: "quick-actions-remove-background",
                    icon: "person.and.background.dotted",
                    titleES: "Eliminar fondo de imágenes en Quick Actions",
                    titleEN: "Remove Image Background in Quick Actions",
                    summaryES: "Al hacer clic derecho sobre una o varias imágenes (JPG, PNG, HEIC, etc.) y elegir Quick Actions → Eliminar fondo (PNG transparente), se separa automáticamente el sujeto u objeto principal y se guarda una imagen nueva en PNG con fondo transparente sin modificar la original.",
                    summaryEN: "Right-clicking one or more images (JPG, PNG, HEIC, etc.) and selecting Quick Actions → Remove Background (Transparent PNG) automatically isolates the main subject and saves a new PNG with a transparent background without overwriting the original."
                ),
                ReleaseNoteItem(
                    id: "improved-ocr-image-search",
                    icon: "text.viewfinder",
                    titleES: "Búsqueda de texto en imágenes más precisa (OCR mejorado)",
                    titleEN: "More accurate text search inside images (Enhanced OCR)",
                    summaryES: "Se mejoró la búsqueda dentro de imágenes del buscador avanzado para reconocer textos pequeños o sobre fondos complejos (como capturas de videollamadas o pantallas), ignorando mayúsculas y tildes, y acelerando búsquedas repetidas.",
                    summaryEN: "Improved image text search in Advanced Search to recognize small or low-contrast captions (such as video call or UI screenshots), ignoring case and accents, with faster scanning and caching."
                )
            ]
        ),
        ReleaseNoteSection(
            id: "v1.5.1-check-upgrades",
            semanticVersion: "1.5.1",
            versionLabelES: "Versión 1.5.1 — Buscar actualizaciones desde GitHub",
            versionLabelEN: "Version 1.5.1 — Check Upgrades from GitHub",
            dateLabelES: "17 nov 2026",
            dateLabelEN: "Nov 17, 2026",
            items: [
                ReleaseNoteItem(
                    id: "check-upgrades-github",
                    icon: "arrow.down.circle.fill",
                    titleES: "Buscar actualizaciones directamente desde GitHub",
                    titleEN: "Check Upgrades directly from GitHub",
                    summaryES: "Agregamos el botón «Buscar actualizaciones» (en Acerca de MacFileExplorer, menú superior e icono de la barra de menús) para consultar directamente el repositorio en GitHub y descargar automáticamente el nuevo instalador en tu carpeta Descargas cuando haya una versión más reciente.",
                    summaryEN: "Added a «Check Upgrades» button (in About MacFileExplorer, the top menu, and the menu bar tray icon) to check GitHub directly and automatically download the new installer to your Downloads folder whenever a newer version is available."
                )
            ]
        ),
        ReleaseNoteSection(
            id: "v1.5.0-search-duplicates-transfer-queue",
            semanticVersion: "1.5.0",
            versionLabelES: "Versión 1.5.0 — Búsqueda Avanzada, Duplicados y Cola de Transferencias",
            versionLabelEN: "Version 1.5.0 — Advanced Search, Duplicates & Transfer Queue",
            dateLabelES: "17 nov 2026",
            dateLabelEN: "Nov 17, 2026",
            items: [
                ReleaseNoteItem(
                    id: "duplicate-finder",
                    icon: "doc.on.doc.fill",
                    titleES: "Buscador de archivos duplicados",
                    titleEN: "Duplicate File Finder",
                    summaryES: "Desde el menú Archivo → Buscar archivos duplicados… podés escanear la carpeta actual (o subcarpetas) para encontrar archivos repetidos, pre-marcar automáticamente las copias conservando el original y elegir si moverlas a la Papelera, eliminarlas o seleccionarlas.",
                    summaryEN: "From File → Find Duplicate Files… you can scan the current folder (or subfolders) for duplicate files, automatically pre-check copies while keeping the original, and choose to move them to Trash, delete permanently, or select them."
                ),
                ReleaseNoteItem(
                    id: "transfer-queue-1gb",
                    icon: "arrow.up.arrow.down.circle.fill",
                    titleES: "Cola de transferencias con pausa y reanudación (> 1 GB)",
                    titleEN: "Transfer Queue with Pause & Resume (> 1 GB)",
                    summaryES: "Al copiar, cortar o mover archivos o carpetas de más de 1 GB, el progreso aparece centrado directamente en la barra inferior. Al hacer clic sobre la barra podés abrir el subpanel para pausar, reanudar o cancelar, y se limpia y cierra automáticamente al finalizar.",
                    summaryEN: "When copying, cutting, or moving files or folders over 1 GB, progress appears centered in the bottom status bar. Clicking it opens the queue popover to pause, resume, or cancel transfers, and it closes and clears automatically when done."
                ),
                ReleaseNoteItem(
                    id: "advanced-search-popover",
                    icon: "line.3.horizontal.decrease.circle",
                    titleES: "Buscador avanzado en la barra de búsqueda",
                    titleEN: "Advanced Search in the search bar",
                    summaryES: "Ahora puedes hacer clic en el icono de filtros a la derecha de la barra de búsqueda para filtrar por tipo de archivo o extensión, tamaño mínimo/máximo, incluir subcarpetas y buscar texto dentro de archivos de texto, PDFs e imágenes.",
                    summaryEN: "Click the filter icon on the right side of the search bar to filter by file type or extension, minimum/maximum file size, include subfolders, and search inside text files, PDFs, and images."
                ),
                ReleaseNoteItem(
                    id: "ui-navigation-delete-modal-polish",
                    icon: "slider.horizontal.3",
                    titleES: "Mejoras en columnas, menú contextual y confirmación al eliminar",
                    titleEN: "Column cursor, context menu & delete confirmation improvements",
                    summaryES: "Al ajustar el ancho de las columnas en vista Detalles el puntero cambia al cursor de redimensionado, puedes mostrar u ocultar «Modificados hoy (24h)» en Acceso rápido, el menú contextual ordena «Añadir a Gemini» anteúltimo y «Propiedades» siempre último, y el aviso de eliminación permanente luce centrado y más claro.",
                    summaryEN: "Adjusting column widths in Details view now shows the horizontal resize cursor, «Modified Today (24h)» can be shown or hidden in Quick Access, the context menu consistently places «Add to Gemini» second-to-last and «Properties» last, and the permanent delete confirmation modal is centered and cleaner."
                )
            ]
        ),
        ReleaseNoteSection(
            id: "v1.4.0-quick-actions-privacy-quicklook",
            semanticVersion: "1.4.0",
            versionLabelES: "Versión 1.4.0 — Quick Actions, Privacy Stripper, Vista Rápida y Fluidez",
            versionLabelEN: "Version 1.4.0 — Quick Actions, Privacy Stripper, Quick Look & Performance",
            dateLabelES: "16 nov 2026",
            dateLabelEN: "Nov 16, 2026",
            items: [
                ReleaseNoteItem(
                    id: "privacy-stripper-quick-action",
                    icon: "shield.lefthalf.filled",
                    titleES: "Limpiador de metadatos (Privacy Stripper) en Quick Actions",
                    titleEN: "Metadata Privacy Stripper in Quick Actions",
                    summaryES: "Al hacer clic derecho sobre fotos, videos o archivos PDF, ahora puedes elegir Quick Actions → Limpiar metadatos para crear una copia segura sin ubicación GPS, autor, ni datos de cámara o dispositivo antes de compartirla.",
                    summaryEN: "Right-clicking photos, videos, or PDF files now offers Quick Actions → Strip Metadata to create a clean copy free of GPS location, author, and camera or device details before sharing."
                ),
                ReleaseNoteItem(
                    id: "status-bar-linear-progress",
                    icon: "chart.bar.fill",
                    titleES: "Barra de progreso en la barra inferior",
                    titleEN: "Progress bar in the bottom status bar",
                    summaryES: "Cuando copiás, movés, eliminás, comprimís o cargás carpetas pesadas, ahora ves una barra de progreso integrada directamente en la barra inferior junto al conteo y tamaño de archivos.",
                    summaryEN: "When copying, moving, deleting, compressing, or loading large folders, a progress bar now appears directly in the bottom status bar next to the item count and size."
                ),
                ReleaseNoteItem(
                    id: "rich-quicklook-markdown-json-code",
                    icon: "doc.richtext",
                    titleES: "Vista rápida mejorada para Markdown, JSON y código",
                    titleEN: "Enhanced Quick Look for Markdown, JSON & source code",
                    summaryES: "Al presionar Espacio sobre archivos .md, .json o código fuente, la vista rápida renderiza Markdown completo (incluyendo tablas, listas y metadatos), muestra JSON en árbol colapsable o Texto plano limpio y legible, y resalta código con números de línea.",
                    summaryEN: "Pressing Space on .md, .json, or source code files now renders full Markdown (including tables, lists, and frontmatter), displays JSON as a collapsible tree or clean Plain Text, and highlights source code with line numbers."
                ),
                ReleaseNoteItem(
                    id: "multi-format-archive-tool",
                    icon: "archivebox.fill",
                    titleES: "Compresor y descompresor multipropósito (.zip, .7z, .tar.gz, .rar)",
                    titleEN: "Multi-format compressor & extractor (.zip, .7z, .tar.gz, .rar)",
                    summaryES: "Ahora puedes comprimir archivos y carpetas en .zip, .tar.gz o .7z y extraer archivos .zip, .7z, .tar.gz y .rar desde el menú contextual con barra de progreso nativa y sin crear carpetas intermedias innecesarias ni archivos basura.",
                    summaryEN: "You can now compress files and folders into .zip, .tar.gz, or .7z and extract .zip, .7z, .tar.gz, and .rar archives from the context menu with a native progress bar and without leaving junk intermediate folders."
                ),
                ReleaseNoteItem(
                    id: "exif-media-metadata-properties",
                    icon: "camera.aperture",
                    titleES: "Visor de metadatos EXIF y multimedia en Propiedades",
                    titleEN: "EXIF & Media Metadata viewer in Properties",
                    summaryES: "Al abrir Propiedades (⌘I) sobre cualquier imagen o video, ahora se muestran sus datos técnicos: resolución, PPP, cámara, lente, apertura, velocidad, ISO, duración del video, cuadros por segundo y pistas de audio.",
                    summaryEN: "Opening Properties (⌘I) on any image or video now displays its technical metadata: resolution, DPI, camera, lens, aperture, shutter speed, ISO, video duration, frame rate, and audio tracks."
                ),
                ReleaseNoteItem(
                    id: "recent-24h-virtual-folder",
                    icon: "clock.arrow.2.circlepath",
                    titleES: "Carpeta virtual «Modificados hoy (24h)» en Acceso rápido",
                    titleEN: "«Modified Today (24h)» virtual folder in Quick Access",
                    summaryES: "Se agregó el acceso rápido «Modificados hoy (24h)» en el panel lateral izquierdo con escaneo paralelo acelerado para listar al instante todos los archivos modificados, creados o agregados en las últimas 24 horas dentro del árbol de carpetas actual (puedes mostrarlo u ocultarlo desde Ver → Carpetas en Acceso rápido).",
                    summaryEN: "Added a «Modified Today (24h)» virtual folder in the left sidebar with accelerated parallel scanning to instantly list all files modified, created, or added in the last 24 hours within the current folder tree (show or hide it anytime from View → Quick Access Folders)."
                ),
                ReleaseNoteItem(
                    id: "quick-actions-media",
                    icon: "wand.and.stars",
                    titleES: "Quick Actions para imágenes y videos desde el clic derecho",
                    titleEN: "Quick Actions for images and videos from right-click",
                    summaryES: "Al hacer clic derecho sobre imágenes o videos aparece el menú «Quick Actions». En imágenes puedes convertir a JPG o PNG eligiendo calidad, PPP, ancho o peso máximo en MB (o mantener tamaño original) y rotarlas 90°/180°. En videos puedes convertir de MOV a MP4 eligiendo calidad y peso máximo en MB, recortar (Trim) o eliminar el audio.",
                    summaryEN: "Right-clicking images or videos now reveals the «Quick Actions» menu. For images, you can convert to JPG or PNG with custom quality, DPI, target width, or max file size in MB (or keep original size) and rotate 90°/180°. For videos, you can convert MOV to MP4 with custom quality and max MB size, trim clips, or remove audio."
                ),
                ReleaseNoteItem(
                    id: "bulk-rename-regex-exif",
                    icon: "pencil.and.list.clipboard",
                    titleES: "Renombrado masivo con Regex, numeración y fechas EXIF",
                    titleEN: "Bulk Rename with Regex, sequential numbering & EXIF dates",
                    summaryES: "Al seleccionar varios archivos o carpetas y presionar Enter (o F2 / Renombrar), se abre el nuevo panel de Renombrado masivo. Puedes cambiar cientos de nombres a la vez usando expresiones regulares, numeración secuencial o la fecha de metadatos EXIF de tus fotos, con vista previa en tiempo real, detección de conflictos y soporte para deshacer con ⌘Z.",
                    summaryEN: "Selecting multiple files or folders and pressing Enter (or F2 / Rename) opens the new Bulk Rename panel. You can rename hundreds of files at once using regular expressions, sequential numbering, or photo EXIF metadata dates, complete with live preview, conflict detection, and ⌘Z undo support."
                )
            ]
        ),
        ReleaseNoteSection(
            id: "v1.3-clipboard-tray-quicklook-sessions",
            semanticVersion: "1.3.0",
            versionLabelES: "Versión 1.3 — Portapapeles Maccy, Tray Icon, Vista Rápida y Sesiones",
            versionLabelEN: "Version 1.3 — Maccy Clipboard, Tray Icon, Quick Look & Sessions",
            dateLabelES: "16 nov 2026",
            dateLabelEN: "Nov 16, 2026",
            items: [
                ReleaseNoteItem(
                    id: "clipboard-history-maccy",
                    icon: "doc.on.clipboard.fill",
                    titleES: "Historial del Portapapeles estilo Maccy, menú superior Portapapeles y desplegable global (⌃⌘V)",
                    titleEN: "Maccy-style Clipboard History, top Clipboard menu & global paste dropdown (⌃⌘V)",
                    summaryES: "Se sumó un menú específico «Portapapeles» en la barra superior de macOS y una nueva sección debajo de Cuentas de Google que guarda automáticamente todo lo que copies (texto, enlaces, archivos e imágenes). Al presionar ⌃⌘V desde cualquier aplicación de la Mac se abre un menú desplegable estilo Maccy con los últimos 10 elementos copiados (incluyendo miniaturas de imágenes y acceso rápido con ⌘1..9) mientras que el pegado normal sigue usando lo último copiado. Además puedes configurar el tiempo de guardado, la cantidad máxima, personalizar todos los atajos de teclado o activar y desactivar la función cuando quieras.",
                    summaryEN: "Added a dedicated «Clipboard» menu in the top macOS menu bar and a new sidebar section below Google Accounts that automatically saves everything you copy (text, links, files, and images). Pressing ⌃⌘V anywhere on your Mac opens a Maccy-style dropdown menu showing the last 10 copied items (with inline image previews and ⌘1..9 quick shortcuts) while normal paste continues using the latest copied item. You can also configure retention time, maximum item count, customize all keyboard shortcuts, or enable and disable the feature anytime."
                ),
                ReleaseNoteItem(
                    id: "menu-bar-tray-icon",
                    icon: "menubar.rectangle",
                    titleES: "Icono de acceso rápido en la barra de menús de macOS (Tray Icon)",
                    titleEN: "Quick access icon in the macOS menu bar (Tray Icon)",
                    summaryES: "Ahora MacFileExplorer cuenta con su propio icono en la barra superior de macOS (junto al reloj, Wi‑Fi y batería). Al hacer clic sobre él puedes abrir o traer al frente el explorador, abrir una nueva pestaña o ventana, ir directamente a tus carpetas favoritas, cambiar entre tus pestañas abiertas o de Google Workspace, cerrar la pestaña o ventana actual, o salir de la aplicación.",
                    summaryEN: "MacFileExplorer now includes its own icon in the top macOS menu bar (next to the clock, Wi‑Fi, and battery). Clicking it lets you open or bring the explorer to the front, open a new tab or window, jump directly to your favorite folders, switch between open tabs or Google Workspace services, close the current tab or window, or quit the app."
                ),
                ReleaseNoteItem(
                    id: "quicklook-movable-resizable-maximize",
                    icon: "arrow.up.left.and.arrow.down.right",
                    titleES: "Ventana de Vista Rápida movible, redimensionable y maximizable",
                    titleEN: "Movable, resizable & double-click maximizable Quick Look window",
                    summaryES: "La ventana de previsualización rápida (Espacio) ahora funciona como una ventana flotante independiente: puedes moverla libremente arrastrando su barra superior, ajustar su tamaño desde cualquier borde o esquina, y maximizarla o restaurar su tamaño haciendo doble clic en la barra de título (o usando el botón de expandir).",
                    summaryEN: "The Quick Look preview window (Space) now works as an independent floating window: you can move it freely by dragging its top bar, resize it from any edge or corner, and maximize or restore its size by double-clicking the title bar (or clicking the expand button)."
                ),
                ReleaseNoteItem(
                    id: "remember-open-tabs-and-web-sessions",
                    icon: "clock.arrow.circlepath",
                    titleES: "Recordar carpetas, pestañas y sesiones de Google al reabrir",
                    titleEN: "Remember open folders, tabs & Google sessions on relaunch",
                    summaryES: "Ahora MacFileExplorer recuerda automáticamente no solo la carpeta activa, sino también todas las pestañas que tenías abiertas (carpetas, Gmail, Google Drive, Google Calendar y marcadores web) respetando su orden y cuál estabas viendo al cerrar la aplicación. Puedes activar o desactivar esta opción en cualquier momento desde el menú Ver de la barra superior o el menú Ver de la barra de herramientas.",
                    summaryEN: "MacFileExplorer now automatically remembers not only your active folder, but also every tab you had open (folders, Gmail, Google Drive, Google Calendar, and web bookmarks) along with their exact order and active tab when you quit. You can turn this option on or off at any time from the top View menu or the toolbar View menu."
                )
            ]
        ),
        ReleaseNoteSection(
            id: "v1.2-slack-mxmaster-responsive",
            semanticVersion: "1.2.0",
            versionLabelES: "Versión 1.2 — Slack, Ratón MX Master y Barra Adaptable",
            versionLabelEN: "Version 1.2 — Slack, MX Master Mouse & Responsive Toolbar",
            dateLabelES: "13 nov 2026",
            dateLabelEN: "Nov 13, 2026",
            items: [
                ReleaseNoteItem(
                    id: "version-1-2-release",
                    icon: "sparkles",
                    titleES: "Lanzamiento oficial de la versión 1.2",
                    titleEN: "Official Version 1.2 Release",
                    summaryES: "MacFileExplorer llega a la versión 1.2 sumando envío directo de archivos a Slack con búsqueda y autocompletado, compatibilidad completa con botones laterales y gestos de ratones Logitech MX Master 3 (Atrás y Adelante), menú «Ir», barra de herramientas adaptable al tamaño de la ventana e íconos completos en el menú Edición.",
                    summaryEN: "MacFileExplorer reaches version 1.2 with direct file sharing to Slack including search and autocomplete, full out-of-the-box support for Logitech MX Master 3 side buttons and swipe gestures (Back and Forward), a new «Go» menu, a window-responsive toolbar, and complete Edit menu icons."
                ),
                ReleaseNoteItem(
                    id: "mx-master-swipe-navigation",
                    icon: "computermouse.fill",
                    titleES: "Botones laterales Logitech MX Master y gestos Atrás / Adelante",
                    titleEN: "Logitech MX Master side buttons and Back / Forward gestures",
                    summaryES: "Los botones laterales Atrás y Adelante de ratones como Logitech MX Master 3 (y gestos de deslizamiento lateral del trackpad) ahora funcionan de forma automática y sin configuración extra tanto al explorar carpetas como en las pestañas web, igual que en Finder y Chrome, junto con compatibilidad mejorada para teclados en español con ⌘[ y ⌘].",
                    summaryEN: "Side Back and Forward buttons on mice like Logitech MX Master 3 (as well as trackpad horizontal swipe gestures) now work automatically out of the box both when browsing folders and in web tabs, just like in Finder and Chrome, alongside improved ⌘[ and ⌘] support on international keyboards."
                ),
                ReleaseNoteItem(
                    id: "slack-disable-option-refinement",
                    icon: "bubble.left.and.bubble.right",
                    titleES: "Desactivar «Compartir con Slack» desde menús o desde el diálogo",
                    titleEN: "Disable «Share with Slack» from menus or the dialog",
                    summaryES: "Ahora puedes activar o desactivar al instante la opción de compartir archivos con Slack desde el menú Ver de la barra superior, el menú Ver de la barra de herramientas o directamente desde la casilla inferior al abrir «Compartir con Slack», con confirmación inmediata y ocultamiento en todos los menús contextuales.",
                    summaryEN: "You can now instantly turn the «Add to Slack» sharing option on or off from the top View menu, the toolbar View menu, or directly from the checkbox at the bottom of the Share with Slack window, with immediate visual confirmation across all context menus."
                ),
                ReleaseNoteItem(
                    id: "mouse-side-buttons-and-go-menu",
                    icon: "computermouse.fill",
                    titleES: "Navegación completa con ratón (Atrás y Adelante) y menú Ir",
                    titleEN: "Complete mouse navigation (Back & Forward) and Go menu",
                    summaryES: "Se renovó la compatibilidad con los botones laterales de cualquier ratón (Logitech, Razer o genéricos) integrando un gestor global a nivel de aplicación, un nuevo menú «Ir» en la barra superior con los atajos estándar (⌘[ y ⌘]), y la opción de invertir los botones laterales según tu preferencia.",
                    summaryEN: "Restored and perfected compatibility with mouse side buttons for any mouse (Logitech, Razer, or generic) with a global app-level manager, a new «Go» menu in the top bar with standard shortcuts (⌘[ and ⌘]), and an option to swap side buttons if desired."
                ),
                ReleaseNoteItem(
                    id: "slack-search-autocomplete-and-toggle",
                    icon: "magnifyingglass.circle.fill",
                    titleES: "Búsqueda y autocompletado para Slack, y opción para activar o desactivar",
                    titleEN: "Search and autocomplete for Slack, with toggle to show or hide",
                    summaryES: "Al compartir archivos con Slack ahora puedes buscar y autocompletar al instante tanto canales (#) como compañeros de equipo (@) con pestañas de filtro, sugerencias y agregar o eliminar contactos fácilmente. Además, puedes activar o desactivar la opción «Añadir a Slack» en cualquier momento desde el propio diálogo, la barra de herramientas o el menú Ver.",
                    summaryEN: "When sharing files with Slack you can now instantly search and autocomplete channels (#) and teammates (@) with filter tabs, quick suggestions, and simple contact management. You can also easily toggle «Add to Slack» on or off at any time from the share dialog, the toolbar, or the View menu."
                ),
                ReleaseNoteItem(
                    id: "edit-menu-action-icons",
                    icon: "scissors",
                    titleES: "Iconos en todas las opciones del menú Edición",
                    titleEN: "Icons across all Edit menu options",
                    summaryES: "Se agregaron iconos representativos a las acciones de Cortar, Copiar, Pegar, Eliminar y Seleccionar todo en el menú superior de macOS (Edición / Edit), completando el diseño visual de toda la barra de menús.",
                    summaryEN: "Representative icons have been added to Cut, Copy, Paste, Delete, and Select All in the top macOS menu bar (Edit), completing the visual design across all application menus."
                ),
                ReleaseNoteItem(
                    id: "responsive-command-bar-buttons",
                    icon: "menubar.rectangle",
                    titleES: "Botones adaptables en la barra de herramientas",
                    titleEN: "Responsive toolbar action buttons",
                    summaryES: "Al achicar la ventana, los botones de Cortar, Copiar, Pegar, Renombrar y Eliminar ocultan automáticamente su texto y muestran solo sus iconos característicos, evitando textos cortados y manteniendo la barra siempre limpia y ordenada.",
                    summaryEN: "When resizing or narrowing the window, the Cut, Copy, Paste, Rename, and Delete buttons automatically hide their text labels and show only their icons, preventing awkward text wrapping and keeping the toolbar tidy."
                ),
                ReleaseNoteItem(
                    id: "add-to-slack",
                    icon: "bubble.left.and.bubble.right.fill",
                    titleES: "Compartir y enviar a Slack desde el menú contextual",
                    titleEN: "Share and send to Slack from the context menu",
                    summaryES: "Al hacer clic derecho sobre cualquier archivo, ahora puedes elegir «Añadir a Slack» para enviarlo directamente al canal o persona que elijas con un mensaje opcional y sugerencias de conversaciones frecuentes.",
                    summaryEN: "Right-clicking any file now offers «Add to Slack» to directly share it with your chosen channel or teammate, complete with an optional message and quick recipient suggestions."
                )
            ]
        ),
        ReleaseNoteSection(
            id: "v1.1-customization-navigation",
            semanticVersion: "1.1.0",
            versionLabelES: "Versión 1.1 — Personalización, Navegación e Iconos",
            versionLabelEN: "Version 1.1 — Customization, Navigation & Icons",
            dateLabelES: "12 nov 2026",
            dateLabelEN: "Nov 12, 2026",
            items: [
                ReleaseNoteItem(
                    id: "version-1-1-release",
                    icon: "sparkles",
                    titleES: "Lanzamiento oficial de la versión 1.1",
                    titleEN: "Official Version 1.1 Release",
                    summaryES: "MacFileExplorer llega a la versión 1.1 reuniendo iconos en toda la barra de menús superior y menús contextuales, acceso directo a la Papelera desde la barra lateral, control deslizante para agrandar o achicar iconos en cuadrícula, y modos de iconos por app y miniatura.",
                    summaryEN: "MacFileExplorer reaches version 1.1 bringing representative icons across the top Menu Bar and context menus, direct Trash access from the sidebar, icon size slider in Grid view, and app-based icons & thumbnails."
                ),
                ReleaseNoteItem(
                    id: "menu-bar-representative-icons",
                    icon: "menubar.dock.rectangle",
                    titleES: "Iconos en todas las opciones de la barra de menús",
                    titleEN: "Icons across all Menu Bar options",
                    summaryES: "Se agregaron iconos representativos a todos los elementos y submenús de la barra superior de macOS (incluyendo la ventana, archivo, edición, visualización, idioma y ayuda), logrando un diseño visualmente uniforme en toda la app.",
                    summaryEN: "Representative icons have been added to all items and submenus across the macOS Menu Bar (including Window, File, Edit, View, Language, and Help), delivering a visually consistent design throughout the entire app."
                ),
                ReleaseNoteItem(
                    id: "trash-in-quick-access",
                    icon: "trash.fill",
                    titleES: "Papelera en Acceso rápido",
                    titleEN: "Trash in Quick Access",
                    summaryES: "Ahora puedes acceder directamente a la Papelera desde la sección Acceso rápido en la barra lateral izquierda (al igual que en Finder) y elegir mostrarla u ocultarla desde Ver > Carpetas en Acceso rápido.",
                    summaryEN: "You can now access Trash directly from the Quick Access section in the left sidebar (just like in Finder), and show or hide it whenever you want under View > Quick Access Folders."
                ),
                ReleaseNoteItem(
                    id: "grid-icon-size-slider",
                    icon: "slider.horizontal.below.rectangle",
                    titleES: "Control deslizante de tamaño de iconos estilo Finder",
                    titleEN: "Finder-style icon size slider in Grid view",
                    summaryES: "En la vista de Iconos grandes ahora dispones de un control deslizante en la barra inferior (idéntico a Finder) que te permite ajustar de forma fluida el tamaño de los iconos y fotos desde 40 px hasta 192 px.",
                    summaryEN: "In Large icons view, you can now use a slider in the bottom status bar (just like in Finder) to smoothly adjust the size of icons and photo previews from 40 px up to 192 px."
                ),
                ReleaseNoteItem(
                    id: "all-menu-icons",
                    icon: "square.grid.2x2",
                    titleES: "Iconos en todas las opciones de los menús",
                    titleEN: "Icons across all menu options",
                    summaryES: "Se agregaron iconos representativos a todas las opciones de los menús contextuales y menús desplegables (ordenar, dirección, vistas, marcadores y acciones de carpetas), asegurando que ninguna opción quede sin icono.",
                    summaryEN: "Representative icons have been added to all dropdown and context menu options (sorting, direction, views, bookmarks, and folder actions), ensuring no item is left without an icon."
                ),
                ReleaseNoteItem(
                    id: "list-icon-modes",
                    icon: "app.badge.checkmark",
                    titleES: "Iconos por aplicación y miniaturas en modo Lista",
                    titleEN: "App icons and thumbnails in List view",
                    summaryES: "En el menú Ver ahora puedes elegir entre tres formas de ver los iconos en la vista Lista: Básico, Icono de app (muestra el icono de la aplicación que abre cada extensión) o Miniatura (muestra vistas previas visuales en fotos, videos y PDF).",
                    summaryEN: "In the View menu, you can now switch List view icons between three modes: Basic, App Icon (shows the default app icon for each file extension), or Thumbnail (shows visual previews for images, videos, and PDFs)."
                ),
                ReleaseNoteItem(
                    id: "add-to-gemini",
                    icon: "sparkles",
                    titleES: "Añadir a Gemini desde el menú contextual",
                    titleEN: "Add to Gemini from the context menu",
                    summaryES: "Si tienes instalada la app de Gemini, al hacer clic derecho sobre archivos, carpetas o el fondo de una carpeta aparece la opción \"Añadir a Gemini\" con su ícono para adjuntar archivos o vincular la carpeta directamente en el chat de Gemini, igual que en Finder.",
                    summaryEN: "When the Gemini app is installed, right-clicking files, folders, or the empty folder background shows \"Add to Gemini\" with the Gemini icon at the bottom of the menu to attach files or add folders directly to your Gemini chat, just like in Finder."
                ),
                ReleaseNoteItem(
                    id: "open-terminal-here",
                    icon: "terminal",
                    titleES: "Abrir Terminal aquí desde carpetas",
                    titleEN: "Open Terminal here from folders",
                    summaryES: "Al hacer clic derecho sobre una carpeta (en la lista, en la barra lateral o sobre el fondo vacío de la carpeta actual), ahora aparece la opción \"Abrir Terminal aquí...\" para iniciar Terminal directamente en esa ubicación.",
                    summaryEN: "Right-clicking any folder (in the file list, the sidebar, or the empty area of the current folder) now offers \"Open Terminal here...\" to launch Terminal directly at that path."
                ),
                ReleaseNoteItem(
                    id: "quicklook-folder-properties",
                    icon: "info.circle.fill",
                    titleES: "Vista rápida con propiedades completas al tocar Espacio en carpetas",
                    titleEN: "Full folder properties shown in Quick Look on Spacebar",
                    summaryES: "Al presionar la barra espaciadora sobre una carpeta, ahora ves sus propiedades detalladas (tamaño total, cantidad de archivos y subcarpetas, ubicación, fechas y permisos) en lugar de solo su ícono.",
                    summaryEN: "When pressing Spacebar on a folder, Quick Look now shows its detailed properties (total size, file and subfolder counts, location, dates, and permissions) instead of just its icon."
                ),
                ReleaseNoteItem(
                    id: "resizable-details-columns",
                    icon: "arrow.left.and.right.square",
                    titleES: "Columnas redimensionables en la vista Detalles",
                    titleEN: "Resizable columns in Details view",
                    summaryES: "Arrastrá las barras divisorias entre Nombre, Fecha de modificación, Tipo y Tamaño para ajustar el ancho de cada columna a tu gusto (doble clic sobre una barra restablece los anchos).",
                    summaryEN: "Drag the divider bars between Name, Date modified, Type, and Size to resize each column to your liking (double-click any divider to reset column widths)."
                ),
                ReleaseNoteItem(
                    id: "cmd-shift-t-close-tab",
                    icon: "xmark.square",
                    titleES: "Cerrar la pestaña actual con ⇧⌘T",
                    titleEN: "Close the current tab with ⇧⌘T",
                    summaryES: "Presioná ⌘⇧T desde cualquier pestaña (o elegí Archivo → Cerrar pestaña actual) para cerrar la pestaña que estás viendo y volver automáticamente a la anterior.",
                    summaryEN: "Press ⇧⌘T from any tab (or choose File → Close Current Tab) to close the active tab and automatically switch back to an adjacent tab."
                ),
                ReleaseNoteItem(
                    id: "cmd-t-new-folder-tab",
                    icon: "plus.square.on.square",
                    titleES: "Nueva pestaña de carpetas con ⌘T",
                    titleEN: "Open a new folder tab with ⌘T",
                    summaryES: "Presioná ⌘T desde cualquier lugar (o elegí Archivo → Nueva pestaña de carpetas) para abrir al instante otra pestaña de carpetas en la barra superior.",
                    summaryEN: "Press ⌘T anywhere (or choose File → New Folder Tab) to instantly open another folder tab in the top tab bar."
                ),
                ReleaseNoteItem(
                    id: "live-directory-refresh",
                    icon: "arrow.triangle.2.circlepath",
                    titleES: "Refresco automático e instantáneo de archivos nuevos o modificados",
                    titleEN: "Instant automatic refresh for new or updated files",
                    summaryES: "Si agregás, descargás o modificás archivos en la carpeta que estás viendo (como Descargas) desde Finder, el navegador u otra app, la lista ahora se actualiza al instante sin tener que salir y volver.",
                    summaryEN: "When you add, download, or update files in the folder you are viewing (such as Downloads) from Finder, your browser, or another app, the file list now updates right away without needing to navigate away and back."
                ),
                ReleaseNoteItem(
                    id: "cmd-z-undo-redo",
                    icon: "arrow.uturn.backward.circle",
                    titleES: "Deshacer y Rehacer acciones con ⌘Z y ⇧⌘Z",
                    titleEN: "Undo & Redo file actions with ⌘Z and ⇧⌘Z",
                    summaryES: "Presioná ⌘Z (o usá Edición → Deshacer) para revertir acciones como enviar archivos a la Papelera, mover, pegar, copiar, renombrar, crear carpetas/archivos o descomprimir .zip, y ⇧⌘Z para rehacerlas.",
                    summaryEN: "Press ⌘Z (or use Edit → Undo) to undo actions like moving files to Trash, moving, pasting, copying, renaming, creating folders/files, or unzipping archives, and ⇧⌘Z to redo them."
                ),
                ReleaseNoteItem(
                    id: "fast-large-folder-loading",
                    icon: "bolt.fill",
                    titleES: "Carga mucho más rápida en carpetas con miles de archivos",
                    titleEN: "Much faster loading for folders with thousands of files",
                    summaryES: "Las carpetas grandes ahora abren casi al instante guardando un índice temporal oculto dentro de cada carpeta y ordenando en segundo plano. Además, si una carpeta demora un poco en leerse, se muestra un aviso de carga en el centro.",
                    summaryEN: "Large folders now open almost instantly by saving a hidden temporary index inside each folder and sorting in the background. When a folder takes a bit longer to read, a clean centered loading indicator appears."
                ),
                ReleaseNoteItem(
                    id: "about-release-notes",
                    icon: "sparkles.rectangle.stack",
                    titleES: "Historial de novedades en «Acerca de MacFileExplorer»",
                    titleEN: "Release Notes inside “About MacFileExplorer”",
                    summaryES: "Ahora podés consultar aquí todas las funciones y mejoras agregadas desde la creación de la app, explicadas de forma simple.",
                    summaryEN: "You can now browse every feature and improvement added since the app launched, written in plain, everyday language."
                ),
                ReleaseNoteItem(
                    id: "sidebar-double-click-expand",
                    icon: "arrow.up.left.and.arrow.down.right",
                    titleES: "Doble clic para desplegar carpetas en el panel izquierdo",
                    titleEN: "Double-click folders in the sidebar to expand",
                    summaryES: "Al hacer doble clic sobre una carpeta de la barra lateral izquierda se expanden o contraen sus subcarpetas, igual que al tocar la flechita.",
                    summaryEN: "Double-clicking any folder in the left sidebar expands or collapses its subfolders, just like clicking its chevron arrow."
                ),
                ReleaseNoteItem(
                    id: "configurable-new-button",
                    icon: "plus.square",
                    titleES: "Botón «Nuevo» opcional desde el menú Ver",
                    titleEN: "Toggleable “New” button from the View menu",
                    summaryES: "Desde la barra de menú superior (Ver / View) podés elegir si querés mostrar u ocultar el botón «Nuevo» para dejar la barra más limpia.",
                    summaryEN: "From the top View menu you can show or hide the toolbar “New” button to keep the command bar as minimal as you prefer."
                ),
                ReleaseNoteItem(
                    id: "bookmarks-bar-polish",
                    icon: "bookmark.circle",
                    titleES: "Barra de marcadores más limpia y alineada a la derecha",
                    titleEN: "Cleaner, right-aligned Bookmarks Bar",
                    summaryES: "Los accesos directos web se alinean a la derecha sin fondo gris recargado y con una línea divisoria sutil al inicio de la barra.",
                    summaryEN: "Web bookmark links now align neatly to the right without a heavy gray background pill, separated by a subtle starting divider."
                ),
                ReleaseNoteItem(
                    id: "shift-arrow-selection",
                    icon: "keyboard",
                    titleES: "Selección en rango con Shift + Flechas",
                    titleEN: "Range selection with Shift + Arrow keys",
                    summaryES: "Con un archivo seleccionado, mantené presionado Shift y usá las flechas del teclado para ir sumando o ajustando archivos a la selección sin usar el mouse.",
                    summaryEN: "Hold Shift and press the Up/Down (or Left/Right in icon view) arrow keys to extend or adjust your file selection without touching the mouse."
                ),
                ReleaseNoteItem(
                    id: "quick-access-drag-pin",
                    icon: "star.circle",
                    titleES: "Arrastrá carpetas a Acceso rápido y administralas desde Ver",
                    titleEN: "Drag folders into Quick Access & toggle built-in folders",
                    summaryES: "Podés activar o desactivar las carpetas predeterminadas del Mac desde Ver → Carpetas en Acceso rápido, y arrastrar cualquier carpeta propia a la sección izquierda para fijarla como favorita (o quitarla con clic derecho → «Sacar de Favoritos»).",
                    summaryEN: "Show or hide default Mac folders from View → Quick Access Folders, and drag any folder from the file list into Quick Access to pin it as a favorite (remove it anytime via right-click → “Remove from Favorites”)."
                )
            ]
        ),
        ReleaseNoteSection(
            id: "v1.0-google-dragdrop-productivity",
            semanticVersion: "1.0.1",
            versionLabelES: "Actualización — Google en Pestañas, Arrastre y Productividad",
            versionLabelEN: "Update — Integrated Google Tabs, Drag & Drop & Productivity",
            dateLabelES: "11 nov 2026",
            dateLabelEN: "Nov 11, 2026",
            items: [
                ReleaseNoteItem(
                    id: "google-accounts-tabs",
                    icon: "globe",
                    titleES: "Cuentas de Google (Gmail, Drive y Calendar) en pestañas separadas",
                    titleEN: "Google accounts (Gmail, Drive & Calendar) in isolated tabs",
                    summaryES: "Sumá una o más cuentas de Google con sesiones aisladas (sin mezclarse entre sí), foto de perfil real, zoom web (⌘+ / ⌘- / ⌘0) y apertura automática en Chrome para enlaces externos.",
                    summaryEN: "Sign in to one or more Google accounts with fully isolated sessions, real profile avatars, page zoom (⌘+ / ⌘- / ⌘0), and automatic opening in Chrome when clicking external links."
                ),
                ReleaseNoteItem(
                    id: "chrome-bookmarks-favicons",
                    icon: "link.circle",
                    titleES: "Favoritos web con ícono real y apertura configurable",
                    titleEN: "Web bookmarks with real site favicons",
                    summaryES: "Guardá accesos directos a tus páginas favoritas con el ícono real de cada sitio y elegí desde el menú Ver si se abren en Chrome o dentro de MacFileExplorer.",
                    summaryEN: "Save quick web shortcuts showing each website’s real favicon, and choose from the View menu whether links open in Chrome or inside MacFileExplorer."
                ),
                ReleaseNoteItem(
                    id: "drag-and-drop-files",
                    icon: "hand.draw",
                    titleES: "Arrastrar y soltar archivos dentro y fuera de la app",
                    titleEN: "Drag & drop files inside and outside the app",
                    summaryES: "Arrastrá archivos o carpetas desde MacFileExplorer hacia Finder u otras aplicaciones, o movelos directamente entre carpetas y el panel lateral dentro del explorador.",
                    summaryEN: "Drag files or folders from MacFileExplorer into Finder or other apps, or drop them between folders and the sidebar right inside the explorer."
                ),
                ReleaseNoteItem(
                    id: "date-modified-mix",
                    icon: "clock.arrow.circlepath",
                    titleES: "Ordenamiento «Date Modified mix»",
                    titleEN: "“Date Modified mix” sorting option",
                    summaryES: "Permite ordenar por fecha de modificación mezclando archivos y carpetas juntos en orden cronológico, además del modo tradicional que agrupa las carpetas arriba.",
                    summaryEN: "Sort items by modification date interleaving files and folders together chronologically, alongside the classic folders-first mode."
                ),
                ReleaseNoteItem(
                    id: "shift-delete-and-sidebar-delete",
                    icon: "trash.slash",
                    titleES: "Borrado directo (Shift + Delete) y gestión desde el árbol lateral",
                    titleEN: "Permanent delete (Shift + Delete) & sidebar folder deletion",
                    summaryES: "Usá Shift + Delete para eliminar elementos sin pasar por la Papelera (confirmando rápido con Enter), y borrá carpetas directo desde el panel izquierdo con actualización inmediata del árbol.",
                    summaryEN: "Press Shift + Delete to permanently remove items bypassing Trash (confirming with Enter), and delete folders directly from the left tree with instant sidebar refresh."
                ),
                ReleaseNoteItem(
                    id: "zip-extract-and-rename",
                    icon: "doc.zipper",
                    titleES: "Descomprimir archivos .zip y renombrado inteligente",
                    titleEN: "Unzip .zip archives & smart file renaming",
                    summaryES: "Extraé archivos .zip desde el menú contextual y renombrá archivos sin que se seleccione la extensión por accidente.",
                    summaryEN: "Extract .zip files right from the right-click menu, and rename files with only the base name highlighted so extensions stay safe."
                ),
                ReleaseNoteItem(
                    id: "ui-polish-hierarchy",
                    icon: "sidebar.left",
                    titleES: "Mejoras visuales en títulos, pestañas y menús",
                    titleEN: "Visual polish across sidebar hierarchy, tabs & menus",
                    summaryES: "Títulos más claros en el panel izquierdo con sus elementos indentados, flechitas solo donde hay subcarpetas, íconos alineados en pestañas y tildes ordenadas en menús.",
                    summaryEN: "Clearer sidebar section headers with indented items, disclosure arrows shown only on folders with subfolders, aligned tab icons, and tidy menu checkmarks."
                )
            ]
        ),
        ReleaseNoteSection(
            id: "v1.0-initial-foundation",
            semanticVersion: "1.0.0",
            versionLabelES: "Versión 1.0 — Lanzamiento y Funciones Principales",
            versionLabelEN: "Version 1.0 — Initial Launch & Core Features",
            dateLabelES: "10 nov 2026",
            dateLabelEN: "Nov 10, 2026",
            items: [
                ReleaseNoteItem(
                    id: "win11-explorer-base",
                    icon: "macwindow.on.rectangle",
                    titleES: "Explorador estilo Windows 11 con estética nativa de macOS",
                    titleEN: "Windows 11-style Explorer with native macOS look",
                    summaryES: "Navegación con Atrás/Adelante/Subir, barra de ruta clicable y editable (⌘L), buscador rápido, barra de comandos, vistas de Detalles e Iconos Grandes y barra de estado con totales.",
                    summaryEN: "Back/Forward/Up navigation, clickable & editable path bar (⌘L), instant folder search, command bar, Details & Large Icons views, and a status bar with item counts and total size."
                ),
                ReleaseNoteItem(
                    id: "cut-paste-workflow",
                    icon: "scissors",
                    titleES: "Cortar (⌘X), Mover (⌘V) y atajos clásicos",
                    titleEN: "Real Cut (⌘X), Move (⌘V) & classic shortcuts",
                    summaryES: "Portapapeles estilo Windows para mover archivos sin duplicarlos, selección múltiple con mouse y atajos rápidos como F2/Enter para renombrar y Delete para enviar a la Papelera.",
                    summaryEN: "Windows-style Cut & Paste to move files cleanly, mouse multi-selection, and familiar shortcuts like F2/Enter to rename and Delete to move to Trash."
                ),
                ReleaseNoteItem(
                    id: "quicklook-preview",
                    icon: "eye",
                    titleES: "Vista previa rápida con Espacio y «Abrir en Vista Previa»",
                    titleEN: "Spacebar Quick Look & “Open in Preview”",
                    summaryES: "Presioná la barra espaciadora sobre cualquier archivo para previsualizarlo al instante sin salir de la app, con acceso directo a Vista Previa de macOS.",
                    summaryEN: "Press Spacebar on any file to preview it immediately without leaving the explorer, including a button to open it in macOS Preview."
                ),
                ReleaseNoteItem(
                    id: "thumbnails-and-session",
                    icon: "photo.on.rectangle.angled",
                    titleES: "Miniaturas en caché, sesión persistente e ícono claro/oscuro",
                    titleEN: "Cached image thumbnails, saved session & Light/Dark app icon",
                    summaryES: "Las imágenes cargan rápido gracias a miniaturas en caché, la app recuerda tu última carpeta y árbol expandido al volver a abrirla, e incluye ícono transparente adaptable.",
                    summaryEN: "Images display fast cached thumbnails, the app restores your last open folder and expanded sidebar tree on relaunch, and the transparent app icon adapts to Light and Dark mode."
                ),
                ReleaseNoteItem(
                    id: "properties-openwith-language",
                    icon: "info.circle",
                    titleES: "Propiedades, «Abrir con…», cambio de idioma y permisos estables",
                    titleEN: "Properties window, “Open with…”, live ES/EN language & stable permissions",
                    summaryES: "Consultá los detalles completos de archivos y carpetas, elegí con qué programa abrirlos, cambiá entre Español e Inglés desde el menú principal y conservá tus permisos entre actualizaciones.",
                    summaryEN: "Inspect full file or folder properties, pick which app opens a file, switch between English and Spanish from the menu bar, and keep macOS folder permissions across rebuilds."
                )
            ]
        )
    ]
}
