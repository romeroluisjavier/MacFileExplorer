import CoreGraphics
import Foundation
import Observation

/// Modo inicial al abrir documentos de Office (Word, Excel, PowerPoint) en Vista Rápida (`Espacio`).
public enum OfficePreviewOpenMode: String, CaseIterable, Identifiable, Sendable {
    case originalView
    case editor

    public var id: String { rawValue }

    @MainActor
    public func localizedTitle(using loc: LocalizationManager = .shared) -> String {
        switch self {
        case .originalView:
            return loc.text(es: "Vista original (Quick Look)", en: "Original View (Quick Look)")
        case .editor:
            return loc.text(es: "Editor rápido", en: "Quick Editor")
        }
    }

    public var systemImage: String {
        switch self {
        case .originalView: return "eye"
        case .editor: return "pencil.and.outline"
        }
    }
}

/// Estilo visual de la cinta de herramientas unificada en todos los visores y editores rápidos.
public enum OfficeRibbonVisualStyle: String, CaseIterable, Identifiable, Sendable {
    case microsoftOffice
    case googleDrive

    public var id: String { rawValue }

    @MainActor
    public func localizedTitle(using loc: LocalizationManager = .shared) -> String {
        switch self {
        case .microsoftOffice:
            return loc.text(es: "Microsoft Office", en: "Microsoft Office")
        case .googleDrive:
            return loc.text(es: "Google Drive / Docs", en: "Google Drive / Docs")
        }
    }

    @MainActor
    public func localizedShortTitle(using loc: LocalizationManager = .shared) -> String {
        switch self {
        case .microsoftOffice:
            return loc.text(es: "Office", en: "Office")
        case .googleDrive:
            return loc.text(es: "Drive", en: "Drive")
        }
    }

    public var systemImage: String {
        switch self {
        case .microsoftOffice: return "square.grid.2x2.fill"
        case .googleDrive: return "cloud.fill"
        }
    }
}

/// Unidad de medida para la regla horizontal y sangrías del editor de Word.
public enum WordRulerUnit: String, CaseIterable, Identifiable, Sendable {
    case centimeters
    case inches

    public var id: String { rawValue }

    public var shortUnitLabel: String {
        switch self {
        case .centimeters: return "cm"
        case .inches: return "in"
        }
    }

    public var pointsPerUnit: CGFloat {
        switch self {
        case .centimeters: return 72.0 / 2.54
        case .inches: return 72.0
        }
    }

    @MainActor
    public func localizedTitle(using loc: LocalizationManager = .shared) -> String {
        switch self {
        case .centimeters:
            return loc.text(es: "Centímetros (cm)", en: "Centimeters (cm)")
        case .inches:
            return loc.text(es: "Pulgadas (in)", en: "Inches (in)")
        }
    }
}

/// Preferencias persistentes del menú superior **Office** (estilo de cinta, modo edición, formatos activos,
/// regla de Word, planillas y apertura automática en Google Drive).
@MainActor
@Observable
public final class OfficePreferences {
    public static let shared = OfficePreferences()

    private let defaults: UserDefaults
    private var isBootstrapping = false

    private enum Keys {
        static let isOfficeEditingEnabled = "com.macfileexplorer.office.isEditingEnabled.v1"
        static let defaultOpenMode = "com.macfileexplorer.office.defaultOpenMode.v2"
        static let enableWordPreview = "com.macfileexplorer.office.enableWordPreview.v1"
        static let enableExcelPreview = "com.macfileexplorer.office.enableExcelPreview.v1"
        static let enablePowerPointPreview = "com.macfileexplorer.office.enablePowerPointPreview.v1"
        static let isInteractiveCSVEnabled = "com.macfileexplorer.office.isInteractiveCSVEnabled.v1"
        static let csvFirstRowIsHeader = "com.macfileexplorer.office.csvFirstRowIsHeader.v1"
        static let spreadsheetWrapText = "com.macfileexplorer.office.spreadsheetWrapText.v1"
        static let isSendToDriveEnabled = "com.macfileexplorer.office.isSendToDriveEnabled.v1"
        static let ribbonVisualStyle = "com.macfileexplorer.office.ribbonVisualStyle.v1"
        static let doubleClickOpensInGoogleDrive = "com.macfileexplorer.office.doubleClickOpensInDrive.v1"
        static let doubleClickOpensStandaloneOfficeApp = "com.macfileexplorer.office.doubleClickOpensStandaloneApp.v1"
        static let doubleClickDriveWord = "com.macfileexplorer.office.doubleClickDriveWord.v1"
        static let doubleClickDriveExcel = "com.macfileexplorer.office.doubleClickDriveExcel.v1"
        static let doubleClickDrivePowerPoint = "com.macfileexplorer.office.doubleClickDrivePowerPoint.v1"
        static let doubleClickDrivePDF = "com.macfileexplorer.office.doubleClickDrivePDF.v1"
        static let wordShowRuler = "com.macfileexplorer.office.wordShowRuler.v1"
        static let wordRulerUnit = "com.macfileexplorer.office.wordRulerUnit.v1"
    }

    /// Habilita o deshabilita el modo de edición rápida en Vista Rápida (Word, Excel, PowerPoint y CSV).
    public var isOfficeEditingEnabled: Bool = true {
        didSet {
            guard !isBootstrapping else { return }
            defaults.set(isOfficeEditingEnabled, forKey: Keys.isOfficeEditingEnabled)
        }
    }

    /// Modo de apertura inicial en documentos Office (por defecto: Editor rápido con cinta unificada).
    public var defaultOpenMode: OfficePreviewOpenMode = .editor {
        didSet {
            guard !isBootstrapping else { return }
            defaults.set(defaultOpenMode.rawValue, forKey: Keys.defaultOpenMode)
        }
    }

    /// Estilo visual de la barra de herramientas blanca de Vista Rápida (Microsoft Office vs Google Drive / Docs).
    public var ribbonVisualStyle: OfficeRibbonVisualStyle = .microsoftOffice {
        didSet {
            guard !isBootstrapping else { return }
            defaults.set(ribbonVisualStyle.rawValue, forKey: Keys.ribbonVisualStyle)
        }
    }

    /// Activa el visor/editor enriquecido para documentos Word (`.docx`, `.doc`, `.rtf`, `.odt`).
    public var enableWordPreview: Bool = true {
        didSet {
            guard !isBootstrapping else { return }
            defaults.set(enableWordPreview, forKey: Keys.enableWordPreview)
        }
    }

    /// Activa el visor/editor enriquecido para planillas Excel (`.xlsx`, `.xls`, `.ods`).
    public var enableExcelPreview: Bool = true {
        didSet {
            guard !isBootstrapping else { return }
            defaults.set(enableExcelPreview, forKey: Keys.enableExcelPreview)
        }
    }

    /// Activa el visor/editor enriquecido para presentaciones PowerPoint (`.pptx`, `.ppt`, `.odp`).
    public var enablePowerPointPreview: Bool = true {
        didSet {
            guard !isBootstrapping else { return }
            defaults.set(enablePowerPointPreview, forKey: Keys.enablePowerPointPreview)
        }
    }

    /// Activa la planilla interactiva de alto rendimiento para archivos `.csv` y `.tsv`.
    public var isInteractiveCSVEnabled: Bool = true {
        didSet {
            guard !isBootstrapping else { return }
            defaults.set(isInteractiveCSVEnabled, forKey: Keys.isInteractiveCSVEnabled)
        }
    }

    /// Congela la primera fila como encabezado al abrir archivos `.csv` / `.tsv`.
    public var csvFirstRowIsHeaderByDefault: Bool = true {
        didSet {
            guard !isBootstrapping else { return }
            defaults.set(csvFirstRowIsHeaderByDefault, forKey: Keys.csvFirstRowIsHeader)
        }
    }

    /// Activa ajuste de texto en varias líneas por defecto en celdas de CSV y Excel.
    public var spreadsheetWrapTextByDefault: Bool = false {
        didSet {
            guard !isBootstrapping else { return }
            defaults.set(spreadsheetWrapTextByDefault, forKey: Keys.spreadsheetWrapText)
        }
    }

    /// Muestra u oculta las acciones de «Enviar a Drive» en Vista Rápida, menú contextual y pestaña de Drive.
    public var isSendToDriveEnabled: Bool = true {
        didSet {
            guard !isBootstrapping else { return }
            defaults.set(isSendToDriveEnabled, forKey: Keys.isSendToDriveEnabled)
        }
    }

    /// Si está activado, al hacer doble clic en documentos seleccionados se suben/copian y abren directamente en Google Drive.
    public var doubleClickOpensInGoogleDrive: Bool = false {
        didSet {
            guard !isBootstrapping else { return }
            defaults.set(doubleClickOpensInGoogleDrive, forKey: Keys.doubleClickOpensInGoogleDrive)
        }
    }

    /// Si está activado (y el doble clic directo a Google Drive está apagado), los archivos Office abren en MacDocs / MacSheets / MacSlides al hacer doble clic.
    public var doubleClickOpensStandaloneOfficeApp: Bool = true {
        didSet {
            guard !isBootstrapping else { return }
            defaults.set(doubleClickOpensStandaloneOfficeApp, forKey: Keys.doubleClickOpensStandaloneOfficeApp)
        }
    }

    /// Incluir documentos de Word (`.doc`, `.docx`, `.rtf`, `.odt`) al abrir con doble clic en Google Drive.
    public var doubleClickDriveWord: Bool = true {
        didSet {
            guard !isBootstrapping else { return }
            defaults.set(doubleClickDriveWord, forKey: Keys.doubleClickDriveWord)
        }
    }

    /// Incluir planillas de Excel y CSV (`.xls`, `.xlsx`, `.ods`, `.csv`, `.tsv`) al abrir con doble clic en Google Drive.
    public var doubleClickDriveExcel: Bool = true {
        didSet {
            guard !isBootstrapping else { return }
            defaults.set(doubleClickDriveExcel, forKey: Keys.doubleClickDriveExcel)
        }
    }

    /// Incluir presentaciones de PowerPoint (`.ppt`, `.pptx`, `.odp`) al abrir con doble clic en Google Drive.
    public var doubleClickDrivePowerPoint: Bool = true {
        didSet {
            guard !isBootstrapping else { return }
            defaults.set(doubleClickDrivePowerPoint, forKey: Keys.doubleClickDrivePowerPoint)
        }
    }

    /// Incluir archivos PDF (`.pdf`) al abrir con doble clic en Google Drive.
    public var doubleClickDrivePDF: Bool = true {
        didSet {
            guard !isBootstrapping else { return }
            defaults.set(doubleClickDrivePDF, forKey: Keys.doubleClickDrivePDF)
        }
    }

    /// Muestra u oculta la regla interactiva superior en el editor de Word.
    public var wordShowRuler: Bool = true {
        didSet {
            guard !isBootstrapping else { return }
            defaults.set(wordShowRuler, forKey: Keys.wordShowRuler)
        }
    }

    /// Unidad de medida activa en la regla del editor de Word (`cm` o `in`).
    public var wordRulerUnit: WordRulerUnit = .centimeters {
        didSet {
            guard !isBootstrapping else { return }
            defaults.set(wordRulerUnit.rawValue, forKey: Keys.wordRulerUnit)
        }
    }

    public init(defaults: UserDefaults = SharedSuiteDefaults.shared) {
        self.defaults = defaults
        self.isBootstrapping = true
        defer { self.isBootstrapping = false }

        self.isOfficeEditingEnabled = defaults.object(forKey: Keys.isOfficeEditingEnabled) as? Bool ?? true
        if let rawMode = defaults.string(forKey: Keys.defaultOpenMode),
           let parsed = OfficePreviewOpenMode(rawValue: rawMode) {
            self.defaultOpenMode = parsed
        } else {
            self.defaultOpenMode = .editor
        }
        if let rawStyle = defaults.string(forKey: Keys.ribbonVisualStyle),
           let parsedStyle = OfficeRibbonVisualStyle(rawValue: rawStyle) {
            self.ribbonVisualStyle = parsedStyle
        } else {
            self.ribbonVisualStyle = .microsoftOffice
        }
        self.enableWordPreview = defaults.object(forKey: Keys.enableWordPreview) as? Bool ?? true
        self.enableExcelPreview = defaults.object(forKey: Keys.enableExcelPreview) as? Bool ?? true
        self.enablePowerPointPreview = defaults.object(forKey: Keys.enablePowerPointPreview) as? Bool ?? true
        self.isInteractiveCSVEnabled = defaults.object(forKey: Keys.isInteractiveCSVEnabled) as? Bool ?? true
        self.csvFirstRowIsHeaderByDefault = defaults.object(forKey: Keys.csvFirstRowIsHeader) as? Bool ?? true
        self.spreadsheetWrapTextByDefault = defaults.object(forKey: Keys.spreadsheetWrapText) as? Bool ?? false
        self.isSendToDriveEnabled = defaults.object(forKey: Keys.isSendToDriveEnabled) as? Bool ?? true

        self.doubleClickOpensInGoogleDrive = defaults.object(forKey: Keys.doubleClickOpensInGoogleDrive) as? Bool ?? false
        self.doubleClickOpensStandaloneOfficeApp = defaults.object(forKey: Keys.doubleClickOpensStandaloneOfficeApp) as? Bool ?? true
        self.doubleClickDriveWord = defaults.object(forKey: Keys.doubleClickDriveWord) as? Bool ?? true
        self.doubleClickDriveExcel = defaults.object(forKey: Keys.doubleClickDriveExcel) as? Bool ?? true
        self.doubleClickDrivePowerPoint = defaults.object(forKey: Keys.doubleClickDrivePowerPoint) as? Bool ?? true
        self.doubleClickDrivePDF = defaults.object(forKey: Keys.doubleClickDrivePDF) as? Bool ?? true

        self.wordShowRuler = defaults.object(forKey: Keys.wordShowRuler) as? Bool ?? true
        if let rawUnit = defaults.string(forKey: Keys.wordRulerUnit),
           let parsedUnit = WordRulerUnit(rawValue: rawUnit) {
            self.wordRulerUnit = parsedUnit
        } else {
            self.wordRulerUnit = .centimeters
        }
    }

    /// Indica si la categoría de documento indicada tiene habilitado el visor enriquecido de Office/CSV.
    public func isPreviewEnabled(for kind: OfficeDocumentKind) -> Bool {
        switch kind {
        case .csv: return isInteractiveCSVEnabled
        case .word: return enableWordPreview
        case .excel: return enableExcelPreview
        case .powerpoint: return enablePowerPointPreview
        }
    }

    /// Determina si al hacer doble clic en `url` debe subirse/abrirse directamente en Google Drive
    /// según el interruptor maestro y la categoría de archivo habilitada.
    public func shouldOpenInGoogleDriveOnDoubleClick(url: URL) -> Bool {
        guard doubleClickOpensInGoogleDrive else { return false }
        let ext = url.pathExtension.lowercased()
        switch ext {
        case "doc", "docx", "rtf", "odt":
            return doubleClickDriveWord
        case "xls", "xlsx", "ods", "csv", "tsv":
            return doubleClickDriveExcel
        case "ppt", "pptx", "odp":
            return doubleClickDrivePowerPoint
        case "pdf":
            return doubleClickDrivePDF
        default:
            return false
        }
    }

    /// Indica si la vista debe abrir inicialmente en Vista Original (`true`) o en modo Editor (`false`).
    public var shouldOpenInOriginalView: Bool {
        !isOfficeEditingEnabled || defaultOpenMode == .originalView
    }

    public var isDefaultConfiguration: Bool {
        isOfficeEditingEnabled
            && defaultOpenMode == .editor
            && ribbonVisualStyle == .microsoftOffice
            && enableWordPreview
            && enableExcelPreview
            && enablePowerPointPreview
            && isInteractiveCSVEnabled
            && csvFirstRowIsHeaderByDefault
            && !spreadsheetWrapTextByDefault
            && isSendToDriveEnabled
            && !doubleClickOpensInGoogleDrive
            && doubleClickOpensStandaloneOfficeApp
            && doubleClickDriveWord
            && doubleClickDriveExcel
            && doubleClickDrivePowerPoint
            && doubleClickDrivePDF
            && wordShowRuler
            && wordRulerUnit == .centimeters
    }

    public func resetToDefaults() {
        isOfficeEditingEnabled = true
        defaultOpenMode = .editor
        ribbonVisualStyle = .microsoftOffice
        enableWordPreview = true
        enableExcelPreview = true
        enablePowerPointPreview = true
        isInteractiveCSVEnabled = true
        csvFirstRowIsHeaderByDefault = true
        spreadsheetWrapTextByDefault = false
        isSendToDriveEnabled = true
        doubleClickOpensInGoogleDrive = false
        doubleClickOpensStandaloneOfficeApp = true
        doubleClickDriveWord = true
        doubleClickDriveExcel = true
        doubleClickDrivePowerPoint = true
        doubleClickDrivePDF = true
        wordShowRuler = true
        wordRulerUnit = .centimeters
    }
}
